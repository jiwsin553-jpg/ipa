import Foundation

/// Deterministic, testable planning engine.
///
/// Invariants:
///  - never schedules more than `maxRatePerHour` in any drinking window
///  - already logged volume is subtracted, never erased
///  - every recalculation is anchored to the current instant, never a fixed clock
///  - when the remaining time cannot hold the remaining volume safely, the plan
///    is capped and a non-punitive warning is returned
struct HydrationPlanner {
    struct Input {
        var targetMl: Int
        var consumedMl: Int
        var wakeDate: Date
        var deadline: Date
        var bottleMl: Int
        var preferredStepMl: Int
        var restMinutes: Int
        var trainingRange: ClosedRange<Date>?
        var now: Date
        var maxRatePerHour: Int = 900
    }

    static let minStepMl = 75
    static let maxStepMl = 1000
    static let minimumDrinkMinutes = 10
    static let maximumDrinkMinutes = 90

    static func makePlan(_ input: Input) -> HydrationPlan {
        let now = input.now
        let start = max(now, input.wakeDate)
        let remaining = max(0, input.targetMl - input.consumedMl)
        let rate = max(200, input.maxRatePerHour)

        func empty(_ feasibility: PlanFeasibility, safe: Int = 0) -> HydrationPlan {
            HydrationPlan(
                generatedAt: now, wakeDate: input.wakeDate, deadline: input.deadline,
                targetMl: input.targetMl, alreadyConsumedMl: input.consumedMl,
                slots: [], feasibility: feasibility, safeTotalMl: safe,
                ratePerHour: rate, trainingRange: input.trainingRange
            )
        }

        guard remaining > 0 else { return empty(.ok) }

        let availableMinutes = Int(input.deadline.timeIntervalSince(start) / 60)
        guard availableMinutes >= minimumDrinkMinutes else {
            return empty(.pastDeadline)
        }

        // Volume that can still be absorbed safely inside the remaining window.
        let safeVolume = Int(Double(availableMinutes) / 60.0 * Double(rate))
        let capacity = min(remaining, safeVolume)
        let feasibility: PlanFeasibility
        if capacity < remaining {
            feasibility = .unsafe(requiredRate: remaining, safeRate: capacity)
        } else if Double(capacity) / Double(rate) * 60 > Double(availableMinutes) * 0.85 {
            feasibility = .tight
        } else {
            feasibility = .ok
        }

        // How many windows? Enough that no window exceeds maxStepMl,
        // close to the user's preferred step, and never shorter than 10 minutes each.
        let stepTarget = min(max(input.preferredStepMl, minStepMl), maxStepMl)
        let minimumWindows = max(1, Int(ceil(Double(capacity) / Double(maxStepMl))))
        let preferredWindows = max(1, Int(ceil(Double(capacity) / Double(stepTarget))))
        let timeLimitedWindows = max(1, availableMinutes / minimumDrinkMinutes)
        let windows = max(minimumWindows, min(preferredWindows, min(24, timeLimitedWindows)))

        let targetCycle = availableMinutes / windows
        let rest = max(0, min(input.restMinutes, 120))

        // Distribute the volume across windows, rounding to 25 mL without losing a drop.
        var amounts: [Int] = []
        let base = capacity / windows
        var allocated = 0
        for index in 0..<windows {
            if index == windows - 1 {
                amounts.append(capacity - allocated)
            } else {
                let rounded = max(25, (base / 25) * 25)
                amounts.append(rounded)
                allocated += rounded
            }
        }

        // The last window absorbs the rounding remainder. If that pushes it
        // past the per-step ceiling, move 25 mL chunks back to earlier windows
        // that still have room, preserving the exact total.
        var cursorIndex = 0
        let lastIndex = amounts.count - 1
        while amounts[lastIndex] > maxStepMl && cursorIndex < lastIndex {
            let room = maxStepMl - amounts[cursorIndex]
            if room >= 25 {
                amounts[cursorIndex] += 25
                amounts[lastIndex] -= 25
            }
            cursorIndex += 1
        }

        var slots: [PlanSlot] = []
        var cursor = start
        for index in 0..<windows {
            let amount = max(25, amounts[index])
            let requiredMinutes = Int(ceil(Double(amount) / Double(rate) * 60.0))
            let drinkMinutes = min(
                maximumDrinkMinutes,
                max(minimumDrinkMinutes, requiredMinutes, min(targetCycle - rest, maximumDrinkMinutes))
            )
            let drinkEnd = min(cursor.addingTimeInterval(TimeInterval(drinkMinutes * 60)), input.deadline)
            let isLast = index == windows - 1
            let restEnd = isLast
                ? drinkEnd
                : min(cursor.addingTimeInterval(TimeInterval(max(targetCycle, drinkMinutes) * 60)), input.deadline)

            slots.append(
                PlanSlot(
                    id: "\(Int(cursor.timeIntervalSince1970))-\(index)",
                    index: index,
                    start: cursor,
                    drinkEnd: drinkEnd,
                    restEnd: restEnd,
                    dueMl: amount,
                    consumedMl: 0,
                    phase: phaseFor(start: cursor, end: drinkEnd, training: input.trainingRange)
                )
            )
            cursor = restEnd
        }

        return HydrationPlan(
            generatedAt: now, wakeDate: input.wakeDate, deadline: input.deadline,
            targetMl: input.targetMl, alreadyConsumedMl: input.consumedMl,
            slots: slots, feasibility: feasibility, safeTotalMl: capacity,
            ratePerHour: rate, trainingRange: input.trainingRange
        )
    }

    private static func phaseFor(start: Date, end: Date, training: ClosedRange<Date>?) -> PlanPhase {
        guard let training else { return .day }
        let preStart = training.lowerBound.addingTimeInterval(-60 * 60)
        if start >= preStart && end <= training.lowerBound { return .preWorkout }
        if start < training.upperBound && end > training.lowerBound { return .workout }
        if start >= training.upperBound && start < training.upperBound.addingTimeInterval(90 * 60) { return .postWorkout }
        return .day
    }

    /// Applies live consumption records to the plan and derives each slot status.
    /// Consumption is assigned to the window it happened in, so edits never rewrite history.
    static func apply(entries: [(date: Date, amountMl: Int)], to plan: HydrationPlan, now: Date = Date()) -> HydrationPlan {
        var updated = plan
        updated.slots = plan.slots.map { slot in
            var s = slot
            let windowEnd = max(slot.restEnd, slot.drinkEnd)
            let inWindow = entries
                .filter { $0.date >= slot.start && $0.date < windowEnd }
                .reduce(0) { $0 + $1.amountMl }
            s.consumedMl = inWindow

            if s.dueMl > 0 && s.consumedMl >= s.dueMl {
                s.status = .completed
            } else if now >= s.start && now < s.drinkEnd {
                s.status = .active
            } else if now >= s.drinkEnd && now < s.restEnd {
                s.status = s.remainingMl == 0 ? .completed : .resting
            } else if now >= s.restEnd {
                s.status = .missed
            } else {
                s.status = .upcoming
            }
            return s
        }
        return updated
    }
}
