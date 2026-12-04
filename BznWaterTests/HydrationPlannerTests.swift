import XCTest
@testable import BznWater

final class HydrationPlannerTests: XCTestCase {
    private func date(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        let base = calendar.date(from: components) ?? Date()
        return calendar.date(byAdding: .day, value: dayOffset, to: base) ?? base
    }

    private func input(
        target: Int = 4000,
        consumed: Int = 0,
        wake: Date,
        deadline: Date,
        now: Date,
        step: Int = 500,
        rest: Int = 30
    ) -> HydrationPlanner.Input {
        HydrationPlanner.Input(
            targetMl: target,
            consumedMl: consumed,
            wakeDate: wake,
            deadline: deadline,
            bottleMl: 1000,
            preferredStepMl: step,
            restMinutes: rest,
            trainingRange: nil,
            now: now
        )
    }

    func testWakingAtElevenProducesEightSteps() {
        let plan = HydrationPlanner.makePlan(
            input(wake: date(11, 0), deadline: date(23, 0), now: date(11, 0))
        )
        XCTAssertEqual(plan.feasibility, .ok)
        XCTAssertEqual(plan.slots.count, 8)
        XCTAssertEqual(plan.plannedMl, 4000)
        XCTAssertEqual(plan.slots.first?.dueMl, 500)
        XCTAssertEqual(plan.slots.first?.start, date(11, 0))
        XCTAssertLessThanOrEqual(plan.slots.last?.drinkEnd ?? .distantPast, date(23, 0))
    }

    func testEarlyWakerSpacesStepsWider() {
        let plan = HydrationPlanner.makePlan(
            input(wake: date(6, 0), deadline: date(22, 0), now: date(6, 0))
        )
        XCTAssertEqual(plan.slots.count, 8)
        let gap = plan.slots[1].start.timeIntervalSince(plan.slots[0].start)
        XCTAssertGreaterThanOrEqual(gap, 60 * 60)
        XCTAssertLessThanOrEqual(plan.plannedMl, 4000)
    }

    func testLateWakeCompressesButStaysSafe() {
        let plan = HydrationPlanner.makePlan(
            input(wake: date(18, 0), deadline: date(23, 0), now: date(18, 0))
        )
        XCTAssertLessThanOrEqual(plan.plannedMl, 4000)
        XCTAssertTrue(plan.slots.allSatisfy { $0.dueMl <= HydrationPlanner.maxStepMl })
        let duration = plan.slots[0].drinkEnd.timeIntervalSince(plan.slots[0].start) / 3600
        let rate = Double(plan.slots[0].dueMl) / max(duration, 0.01)
        XCTAssertLessThanOrEqual(rate, 901)
    }

    func testInsufficientTimeDoesNotEncourageOverdrinking() {
        let plan = HydrationPlanner.makePlan(
            input(wake: date(22, 0), deadline: date(23, 0), now: date(22, 0))
        )
        if case .unsafe = plan.feasibility {
            XCTAssertLessThan(plan.plannedMl, 4000)
        } else {
            XCTAssertEqual(plan.feasibility, .pastDeadline)
        }
        XCTAssertLessThanOrEqual(plan.plannedMl, 900)
    }

    func testConsumedVolumeIsNeverRescheduled() {
        let plan = HydrationPlanner.makePlan(
            input(consumed: 1500, wake: date(11, 0), deadline: date(23, 0), now: date(14, 0))
        )
        XCTAssertEqual(plan.alreadyConsumedMl, 1500)
        XCTAssertLessThanOrEqual(plan.plannedMl, 2500)
        XCTAssertEqual(plan.slots.first?.start, date(14, 0))
        XCTAssertTrue(plan.slots.allSatisfy { $0.start >= Date(timeIntervalSince1970: 0) })
    }

    func testCompletedTargetProducesEmptyPlan() {
        let plan = HydrationPlanner.makePlan(
            input(target: 3000, consumed: 3000, wake: date(8, 0), deadline: date(22, 0), now: date(15, 0))
        )
        XCTAssertTrue(plan.slots.isEmpty)
        XCTAssertEqual(plan.feasibility, .ok)
    }

    func testPastDeadlineReturnsFlag() {
        let plan = HydrationPlanner.makePlan(
            input(wake: date(8, 0), deadline: date(12, 0), now: date(13, 0))
        )
        XCTAssertEqual(plan.feasibility, .pastDeadline)
        XCTAssertTrue(plan.slots.isEmpty)
    }

    func testHighPreferredStepRespectsPerStepCap() {
        let plan = HydrationPlanner.makePlan(
            input(target: 5800, wake: date(8, 0), deadline: date(20, 0), now: date(8, 0), step: 1000)
        )
        XCTAssertEqual(plan.plannedMl, 5800)
        XCTAssertTrue(plan.slots.allSatisfy { $0.dueMl <= HydrationPlanner.maxStepMl })
    }

    func testApplyAttributesEntriesToSlots() {        let base = HydrationPlanner.makePlan(
            input(wake: date(8, 0), deadline: date(20, 0), now: date(8, 0))
        )
        guard let first = base.slots.first else { return XCTFail("expected slots") }
        let applied = HydrationPlanner.apply(
            entries: [(date: first.start.addingTimeInterval(60), amountMl: first.dueMl)],
            to: base,
            now: first.start.addingTimeInterval(90)
        )
        XCTAssertEqual(applied.slots.first?.status, .completed)
        XCTAssertEqual(applied.slots.first?.consumedMl, first.dueMl)
    }

    func testSingleTargetIsIndependentOfTrainingDay() {
        var settings = AppSettings()
        settings.trainingEnabled = true
        settings.trainingDays = Set(1...7)
        settings.dailyTargetMl = 4500
        XCTAssertEqual(settings.target(for: Date()), 4500)

        settings.trainingDays = []
        XCTAssertEqual(settings.target(for: Date()), 4500)
    }

    func testLegacyGoalsMigrateToHighestEffectiveTarget() throws {
        let json = #"{"dailyTargetMl":3500,"trainingTargetEnabled":true,"trainingDayTargetMl":4500,"restDayTargetMl":4000}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.dailyTargetMl, 4500)
        XCTAssertEqual(decoded.target(for: Date()), 4500)
    }

    func testGoalNeverDropsBelowFourLitres() throws {
        let json = #"{"dailyTargetMl":2000}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertGreaterThanOrEqual(decoded.dailyTargetMl, AppSettings.minimumTargetMl)
        XCTAssertEqual(decoded.target(for: Date()), 4000)
    }

    func testPetChoiceRoundTrips() throws {
        var settings = AppSettings()
        settings.selectedPet = .fox
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.selectedPet, .fox)
        XCTAssertEqual(decoded.selectedPet.name, "Raposa")
    }

    func testNotificationsPauseExpires() {
        var settings = AppSettings()
        settings.notificationsPausedUntil = Date().addingTimeInterval(3600)
        XCTAssertTrue(settings.notificationsPaused)

        settings.notificationsPausedUntil = Date().addingTimeInterval(-60)
        settings.sanitize()
        XCTAssertNil(settings.notificationsPausedUntil)
        XCTAssertFalse(settings.notificationsPaused)
    }

    func testCompletingAStepKeepsTheRestWindow() {
        let wake = date(7, 0)
        let deadline = date(23, 0)
        let base = HydrationPlanner.makePlan(
            input(target: 4000, wake: wake, deadline: deadline, now: wake)
        )
        guard let first = base.slots.first else { return XCTFail("expected slots") }
        let now = first.start.addingTimeInterval(120)
        let applied = HydrationPlanner.apply(
            entries: [(date: first.start.addingTimeInterval(60), amountMl: first.dueMl)],
            to: base,
            now: now
        )
        let redistributed = HydrationPlanner.redistribute(
            applied,
            targetMl: 4000,
            consumedMl: first.dueMl,
            now: now
        )

        XCTAssertEqual(redistributed.slots.first?.status, .completed)
        XCTAssertEqual(redistributed.slots.first?.start, first.start)
        XCTAssertEqual(redistributed.slots.dropFirst().first?.start, first.restEnd)
        XCTAssertEqual(redistributed.plannedMl, 4000)
    }

    func testPartialLogKeepsTheStepWindow() {
        let wake = date(7, 0)
        let deadline = date(23, 0)
        let base = HydrationPlanner.makePlan(
            input(target: 4000, wake: wake, deadline: deadline, now: wake)
        )
        guard let first = base.slots.first else { return XCTFail("expected slots") }
        let now = first.start.addingTimeInterval(120)
        let applied = HydrationPlanner.apply(
            entries: [(date: first.start.addingTimeInterval(60), amountMl: 250)],
            to: base,
            now: now
        )
        let redistributed = HydrationPlanner.redistribute(
            applied,
            targetMl: 4000,
            consumedMl: 250,
            now: now
        )

        XCTAssertEqual(redistributed.slots.first?.start, first.start)
        XCTAssertEqual(redistributed.slots.first?.consumedMl, 250)
        XCTAssertEqual(redistributed.slots.first?.remainingMl, 250)
        XCTAssertEqual(redistributed.slots.first?.dueMl, 500)
        XCTAssertEqual(redistributed.plannedMl, 4000)
    }

    func testOverDrinkingReducesFutureSteps() {
        let wake = date(7, 0)
        let deadline = date(23, 0)
        let base = HydrationPlanner.makePlan(
            input(target: 4000, wake: wake, deadline: deadline, now: wake)
        )
        guard let first = base.slots.first else { return XCTFail("expected slots") }
        let now = first.start.addingTimeInterval(120)
        let applied = HydrationPlanner.apply(
            entries: [(date: first.start.addingTimeInterval(60), amountMl: 1500)],
            to: base,
            now: now
        )
        let redistributed = HydrationPlanner.redistribute(
            applied,
            targetMl: 4000,
            consumedMl: 1500,
            now: now
        )

        XCTAssertEqual(redistributed.slots.first?.dueMl, 1500)
        let futureDue = redistributed.slots.dropFirst().reduce(0) { $0 + $1.dueMl }
        XCTAssertEqual(futureDue, 2500)
    }

    func testMissedWindowMovesVolumeForwardWithoutLosingTheTarget() {
        let wake = date(7, 0)
        let deadline = date(23, 0)
        let base = HydrationPlanner.makePlan(
            input(target: 4000, wake: wake, deadline: deadline, now: wake)
        )
        guard let first = base.slots.first else { return XCTFail("expected slots") }
        let now = first.restEnd.addingTimeInterval(60)
        let applied = HydrationPlanner.apply(entries: [], to: base, now: now)
        let redistributed = HydrationPlanner.redistribute(
            applied,
            targetMl: 4000,
            consumedMl: 0,
            now: now
        )

        XCTAssertEqual(redistributed.slots.first?.status, .missed)
        XCTAssertEqual(redistributed.plannedMl, 4000)
        let futureDue = redistributed.slots.dropFirst().reduce(0) { $0 + $1.dueMl }
        XCTAssertEqual(futureDue, 4000)
    }

    func testRoutineWakeUsesConfiguredTime() {
        var settings = AppSettings()
        settings.wakeHour = 6
        settings.wakeMinute = 45
        let wake = settings.routineWake(on: Date())
        XCTAssertEqual(Calendar.current.component(.hour, from: wake), 6)
        XCTAssertEqual(Calendar.current.component(.minute, from: wake), 45)

        settings.wakeHour = 0
        settings.wakeMinute = 0
        let midnight = settings.routineWake(on: Date())
        XCTAssertEqual(Calendar.current.component(.hour, from: midnight), 0)
        XCTAssertEqual(Calendar.current.component(.minute, from: midnight), 0)
    }

    func testBackupFileRoundTrip() throws {
        let file = BackupFile(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            settings: AppSettings(),
            entries: [
                BackupFile.Entry(
                    date: Date(timeIntervalSince1970: 1_700_000_100),
                    amountMl: 250,
                    source: "quick",
                    note: nil
                )
            ],
            days: []
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let data = try encoder.encode(file)
        let restored = try decoder.decode(BackupFile.self, from: data)

        XCTAssertEqual(restored.format, BackupFile.formatIdentifier)
        XCTAssertEqual(restored.entries.count, 1)
        XCTAssertEqual(restored.entries.first?.amountMl, 250)
    }

    func testWidgetStyleDefaultsToProgressWhenMissing() throws {
        var settings = AppSettings()
        settings.widgetStyle = nil

        let data = try JSONEncoder().encode(settings)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("widgetStyle"))

        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.resolvedWidgetStyle, .progress)

        settings.widgetStyle = .nextSip
        let data2 = try JSONEncoder().encode(settings)
        let decoded2 = try JSONDecoder().decode(AppSettings.self, from: data2)
        XCTAssertEqual(decoded2.resolvedWidgetStyle, .nextSip)
    }

    func testTrainingWindowTagsPhases() {
        let plan = HydrationPlanner.makePlan(
            HydrationPlanner.Input(
                targetMl: 6000,
                consumedMl: 0,
                wakeDate: date(8, 0),
                deadline: date(23, 0),
                bottleMl: 1000,
                preferredStepMl: 300,
                restMinutes: 30,
                trainingRange: date(18, 0)...date(19, 0),
                now: date(8, 0)
            )
        )
        XCTAssertEqual(plan.plannedMl, 6000)
        XCTAssertTrue(plan.slots.contains { $0.phase == .preWorkout })
        XCTAssertTrue(plan.slots.contains { $0.phase == .workout })
        XCTAssertTrue(plan.slots.contains { $0.phase == .postWorkout })
    }

    func testQuickGoalChangeKeepDates() {
        var settings = AppSettings()
        settings.deadlineHour = 23
        settings.deadlineMinute = 30
        let deadline = settings.deadlineDate(on: Date())
        XCTAssertEqual(Calendar.current.component(.hour, from: deadline), 23)
        XCTAssertEqual(Calendar.current.component(.minute, from: deadline), 30)
    }
}
