import Foundation

enum SlotStatus: String {
    case completed
    case active
    case resting
    case upcoming
    case rescheduled
    case missed
    case skipped

    var label: String {
        switch self {
        case .completed: return "Concluída"
        case .active: return "Em andamento"
        case .resting: return "Em intervalo"
        case .upcoming: return "Pendente"
        case .rescheduled: return "Reprogramada"
        case .missed: return "Não concluída"
        case .skipped: return "Pulada"
        }
    }
}

enum PlanPhase: String {
    case preWorkout
    case workout
    case postWorkout
    case day

    var label: String {
        switch self {
        case .preWorkout: return "Pré-treino"
        case .workout: return "Durante o treino"
        case .postWorkout: return "Pós-treino"
        case .day: return "Ao longo do dia"
        }
    }
}

struct PlanSlot: Identifiable, Equatable {
    let id: String
    let index: Int
    let start: Date
    let drinkEnd: Date
    let restEnd: Date
    var dueMl: Int
    var consumedMl: Int
    var phase: PlanPhase
    var status: SlotStatus = .upcoming
    var wasRescheduled = false

    var progress: Double {
        guard dueMl > 0 else { return 0 }
        return min(1, Double(consumedMl) / Double(dueMl))
    }

    var remainingMl: Int { max(0, dueMl - consumedMl) }

    func overlaps(_ range: ClosedRange<Date>?) -> Bool {
        guard let range else { return false }
        return start < range.upperBound && drinkEnd > range.lowerBound
    }
}

enum PlanFeasibility: Equatable {
    case ok
    case tight
    case unsafe(requiredRate: Int, safeRate: Int)
    case pastDeadline

    var message: String? {
        switch self {
        case .ok:
            return nil
        case .tight:
            return nil
        case .unsafe(let required, let safe):
            return "O tempo restante não permite concluir \(Fmt.volume(required)) com segurança. Ajustamos para no máximo \(Fmt.volume(safe)) até o horário limite. Não tente compensar o volume atrasado de uma vez."
        case .pastDeadline:
            return "O horário limite já passou. A meta de hoje fica registrada como parcial — sem penalidades."
        }
    }
}

struct HydrationPlan {
    var generatedAt: Date
    var wakeDate: Date
    var deadline: Date
    var targetMl: Int
    var alreadyConsumedMl: Int
    var slots: [PlanSlot]
    var feasibility: PlanFeasibility
    var safeTotalMl: Int
    var ratePerHour: Int
    var trainingRange: ClosedRange<Date>?

    /// Volume still planned. Windows that already closed without reaching their
    /// target only count what was actually drunk, since their share moved on to
    /// the following windows.
    var plannedMl: Int {
        slots.reduce(0) { total, slot in
            let closedIncomplete = slot.status == .missed || slot.status == .resting
            return total + (closedIncomplete ? min(slot.dueMl, slot.consumedMl) : slot.dueMl)
        }
    }
    var lastEnd: Date? { slots.last?.restEnd }

    static var empty: HydrationPlan {
        HydrationPlan(
            generatedAt: Date(), wakeDate: Date(), deadline: Date(),
            targetMl: 0, alreadyConsumedMl: 0, slots: [],
            feasibility: .ok, safeTotalMl: 0, ratePerHour: 0, trainingRange: nil
        )
    }

    var currentSlot: PlanSlot? {
        let now = Date()
        return slots.first { now >= $0.start && now < $0.restEnd }
    }

    var nextSlot: PlanSlot? {
        let now = Date()
        return slots.first { $0.start > now && $0.status != .completed }
    }

    var activeSlot: PlanSlot? {
        let now = Date()
        return slots.first {
            now >= $0.start && now < $0.drinkEnd && $0.status != .completed && $0.remainingMl > 0
        }
    }

    /// A completed step whose rest window is still open, including early completions.
    var completedSlot: PlanSlot? {
        let now = Date()
        return slots.first {
            now >= $0.start && now < $0.restEnd && $0.status == .completed
        }
    }

    var restingSlot: PlanSlot? {
        let now = Date()
        return slots.first {
            now >= $0.drinkEnd && now < $0.restEnd && $0.status == .completed
        }
    }

    func projectedCompletion(consumedMl: Int) -> Date? {
        guard let current = currentSlot else { return slots.last?.drinkEnd }
        if consumedMl >= targetMl { return Date() }
        return current.drinkEnd
    }
}
