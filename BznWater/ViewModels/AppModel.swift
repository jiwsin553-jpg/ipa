import Foundation
import CoreData
import SwiftUI
import UIKit
import Combine
import WidgetKit

enum DayPace {
    case ahead, onTrack, behind, idle

    var label: String {
        switch self {
        case .ahead: return "Adiantado"
        case .onTrack: return "No ritmo"
        case .behind: return "Atrasado"
        case .idle: return "Comece o dia"
        }
    }
}

struct WeekReview {
    var records: [DayRecord]
    var completedDays: Int
    var averageMl: Int
    var totalMl: Int
    var bestDay: DayRecord?
    var previousAverageMl: Int

    var hasData: Bool { records.contains { $0.consumedMl > 0 } }
    var trendMl: Int { averageMl - previousAverageMl }
}

struct WorkoutSummary {
    var start: Date
    var end: Date
    var consumedMl: Int
    var plannedMl: Int

    var progress: Double {
        guard plannedMl > 0 else { return 0 }
        return min(1, Double(consumedMl) / Double(plannedMl))
    }

    var message: String {
        if plannedMl == 0 { return "Sem meta específica para a janela do treino." }
        if progress >= 0.99 { return "Você cumpriu a meta de hidratação do treino." }
        if progress >= 0.6 { return "Boa parte da meta do treino foi cumprida. Complete o restante com calma." }
        return "O treino consumiu pouco da meta. Beba com calma nas próximas horas, sem compensar de uma vez."
    }
}

@MainActor
final class AppModel: ObservableObject {
    let persistence: PersistenceController
    @Published var settingsStore: SettingsStore

    @Published private(set) var entries: [WaterEntry] = []
    @Published private(set) var plan: HydrationPlan = .empty
    @Published private(set) var history: [DayRecord] = []
    @Published var toast: String?
    @Published var showOnboarding: Bool = false
    @Published var showSettings: Bool = false
    @Published var selectedTab: Int = 0

    private var lastThreshold = 0
    private var lastThresholdDay = Calendar.current.startOfDay(for: Date())
    private var currentDay = Calendar.current.startOfDay(for: Date())
    private var ticker: AnyCancellable?
    private var settingsObserver: AnyCancellable?
    private var toastWorkItem: DispatchWorkItem?
    private let lastOpenDayKey = "bzn.lastOpenDay"

    var settings: AppSettings { settingsStore.settings }
    var theme: Theme { Theme(scheme: .dark) }

    init(persistence: PersistenceController = .shared, settingsStore: SettingsStore = SettingsStore()) {
        self.persistence = persistence
        self.settingsStore = settingsStore
        // AppSettings lives inside SettingsStore. Forward its changes so every
        // view observing AppModel refreshes immediately (pet, theme, toggles).
        settingsObserver = settingsStore.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        WaterLogService.shared.drainWidgetQueue(persistence: persistence, settingsStore: settingsStore)
        reload()
        showOnboarding = !settings.onboardingDone
        startTicker()
    }

    // MARK: - Derived values

    var consumedToday: Int { entries.reduce(0) { $0 + Int($1.amountMl) } }
    var targetToday: Int { settings.resolvedTargetMl }
    var remainingMl: Int { max(0, targetToday - consumedToday) }
    var progress: Double { targetToday > 0 ? min(1, Double(consumedToday) / Double(targetToday)) : 0 }
    var percent: Int { Int((progress * 100).rounded()) }
    var isGoalReached: Bool { consumedToday >= targetToday }
    var isTrainingDay: Bool { settings.isTrainingDay(Date()) }

    var currentStep: PlanSlot? { plan.activeSlot ?? plan.currentSlot }
    var nextStep: PlanSlot? { plan.nextSlot }

    var statusLabel: String {
        if isGoalReached { return "Meta concluída" }
        if settings.notificationsPaused && settings.notificationsEnabled { return "Lembretes pausados" }
        if let active = plan.activeSlot { return active.progress > 0 ? "Hidratação em andamento" : "Hora de hidratar" }
        if plan.completedSlot != nil { return "Intervalo ativo" }
        if plan.feasibility == .pastDeadline { return "Horário limite encerrado" }
        return remainingMl > 0 ? "Planejamento ativo" : "Tudo em dia"
    }

    var statusColor: Color {
        if isGoalReached { return Brand.cyan }
        if plan.activeSlot != nil { return Brand.blue }
        if plan.completedSlot != nil { return Brand.cyan.opacity(0.8) }
        return Brand.blue.opacity(0.75)
    }

    var greetingName: String {
        let name = settings.name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "" : ", \(name)"
    }

    var bottleMl: Int { max(100, settings.bottleMl) }

    // MARK: - Rhythm of the day

    /// Share of the waking window that has already elapsed.
    var expectedProgress: Double {
        let now = Date()
        let start = min(settings.wakeDate, now)
        let deadline = settings.deadlineDate(on: now)
        let total = deadline.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    var expectedConsumedMl: Int { Int(Double(targetToday) * expectedProgress) }
    var paceDeltaMl: Int { consumedToday - expectedConsumedMl }

    var dayPace: DayPace {
        if isGoalReached { return .ahead }
        guard consumedToday > 0 else { return .idle }
        let tolerance = max(150, targetToday / 20)
        if paceDeltaMl > tolerance { return .ahead }
        if paceDeltaMl < -tolerance { return .behind }
        return .onTrack
    }

    var paceLabel: String { dayPace.label }

    var paceDetail: String {
        let delta = paceDeltaMl
        let sign = delta >= 0 ? "+" : "−"
        return "Esperado \(Fmt.volume(expectedConsumedMl)) até agora · \(sign)\(Fmt.volume(abs(delta)))"
    }

    var paceColor: Color {
        switch dayPace {
        case .ahead: return Brand.cyan
        case .onTrack: return Brand.blue
        case .behind: return .orange
        case .idle: return Brand.textDim
        }
    }

    // MARK: - Training

    var isWorkoutWindow: Bool {
        guard let range = settings.workoutRange(on: Date()) else { return false }
        return range.contains(Date())
    }

    var postWorkoutSummary: WorkoutSummary? {
        guard let range = settings.workoutRange(on: Date()), Date() >= range.upperBound else { return nil }
        let consumed = entries
            .filter { range.contains($0.date) }
            .reduce(0) { $0 + Int($1.amountMl) }
        return WorkoutSummary(
            start: range.lowerBound,
            end: range.upperBound,
            consumedMl: consumed,
            plannedMl: Int(Double(targetToday) * 0.2)
        )
    }

    // MARK: - Week in review

    var weekReview: WeekReview {
        let calendar = Calendar.current
        var byDay: [Date: DayRecord] = [:]
        for record in history {
            byDay[calendar.startOfDay(for: record.day)] = record
        }
        let today = calendar.startOfDay(for: Date())

        let currentDays: [Date] = (0..<7).compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }
        let previousDays: [Date] = (7..<14).compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }

        let records = currentDays.compactMap { byDay[$0] }
        let total = records.reduce(0) { $0 + Int($1.consumedMl) }
        let average = total / 7
        let previousTotal = previousDays.compactMap { byDay[$0] }.reduce(0) { $0 + Int($1.consumedMl) }
        let best = records.max { $0.consumedMl < $1.consumedMl }

        return WeekReview(
            records: records,
            completedDays: records.filter { $0.completed }.count,
            averageMl: average,
            totalMl: total,
            bestDay: best,
            previousAverageMl: previousTotal / 7
        )
    }

    /// Consecutive days that reached the goal, ending today or yesterday.
    var currentStreak: Int {
        let calendar = Calendar.current
        var byDay: [Date: DayRecord] = [:]
        for record in history {
            byDay[calendar.startOfDay(for: record.day)] = record
        }

        var day = calendar.startOfDay(for: Date())
        if byDay[day]?.completed != true {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  byDay[yesterday]?.completed == true else { return 0 }
            day = yesterday
        }

        var count = 0
        while let record = byDay[day], record.completed {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    // MARK: - Loading

    func reload() {
        finalizeElapsedDays()
        fetchTodayEntries()
        fetchHistory()
        currentDay = Calendar.current.startOfDay(for: Date())
        rebuildPlan(anchor: settings.planGenerated ? nil : settings.wakeDate, silent: true)
        analyticsReset()
    }

    /// Called after Siri, the widget or a notification action wrote data.
    func handleExternalChange() {
        let refreshed = SettingsStore()
        if refreshed.settings != settings {
            settingsStore.settings = refreshed.settings
        }
        WaterLogService.shared.drainWidgetQueue(persistence: persistence, settingsStore: settingsStore)
        reload()
    }

    private func fetchTodayEntries() {
        let context = persistence.container.viewContext
        let request = NSFetchRequest<WaterEntry>(entityName: "WaterEntry")
        let start = Calendar.current.startOfDay(for: Date())
        request.predicate = NSPredicate(format: "date >= %@", start as NSDate)
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: true)]
        entries = (try? context.fetch(request)) ?? []
    }

    func fetchHistory() {
        let context = persistence.container.viewContext
        let request = NSFetchRequest<DayRecord>(entityName: "DayRecord")
        request.sortDescriptors = [NSSortDescriptor(key: "day", ascending: false)]
        history = (try? context.fetch(request)) ?? []
    }

    func allEntries() -> [WaterEntry] {
        let context = persistence.container.viewContext
        let request = NSFetchRequest<WaterEntry>(entityName: "WaterEntry")
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: true)]
        return (try? context.fetch(request)) ?? []
    }

    // MARK: - Day rollover

    /// Snapshots every day that elapsed while the app was closed, then marks
    /// today as the new reference. Empty days without a record are skipped.
    private func finalizeElapsedDays() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let stored = UserDefaults.standard.object(forKey: lastOpenDayKey) as? Date
        let previous = calendar.startOfDay(for: stored ?? today)

        if previous < today {
            var day = previous
            var safety = 0
            while day < today && safety < 90 {
                finalizeDay(day)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
                safety += 1
            }
        }
        UserDefaults.standard.set(today, forKey: lastOpenDayKey)
    }

    private func finalizeDay(_ day: Date) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        let context = persistence.container.viewContext

        let entriesRequest = NSFetchRequest<WaterEntry>(entityName: "WaterEntry")
        entriesRequest.predicate = NSPredicate(
            format: "date >= %@ AND date < %@",
            start as NSDate,
            end as NSDate
        )
        let total = (try? context.fetch(entriesRequest))?.reduce(0) { $0 + Int($1.amountMl) } ?? 0

        let recordRequest = NSFetchRequest<DayRecord>(entityName: "DayRecord")
        recordRequest.predicate = NSPredicate(format: "day == %@", start as NSDate)
        recordRequest.fetchLimit = 1
        let existing = (try? context.fetch(recordRequest))?.first
        guard total > 0 || existing != nil else { return }

        let record = existing ?? DayRecord(context: context)
        if existing == nil {
            record.id = UUID()
            record.wasTrainingDay = settings.isTrainingDay(start)
            record.wakeDate = settings.routineWake(on: start)
        }
        record.day = start
        record.targetMl = existing?.targetMl ?? Int32(settings.resolvedTargetMl)
        record.consumedMl = Int32(total)
        record.completed = total >= Int(record.targetMl)
        persistence.save()
    }

    // MARK: - Planning

    /// Rebuilds the plan from the current instant. History is untouched:
    /// only the remaining volume is redistributed.
    func rebuildPlan(anchor: Date? = nil, silent: Bool = false) {
        settingsStore.resetForNewDayIfNeeded()

        let today = Date()
        let todayStart = Calendar.current.startOfDay(for: today)
        if todayStart != lastThresholdDay {
            lastThresholdDay = todayStart
            lastThreshold = 0
        }

        let wake = anchor ?? settings.wakeDate
        let deadline = settings.deadlineDate(on: today)
        let target = settings.target(for: today)
        let trainingRange = settings.workoutRange(on: today)

        // Build the full-day schedule from the wake time, then apply what was
        // already logged and redistribute only the volume still needed. This
        // keeps the same step windows across logs and launches, so a completed
        // step is followed by its real rest instead of a new one starting now.
        let baseline = HydrationPlanner.Input(
            targetMl: target,
            consumedMl: 0,
            wakeDate: wake,
            deadline: deadline,
            bottleMl: settings.bottleMl,
            preferredStepMl: settings.preferredStepMl,
            restMinutes: settings.restIntervalMinutes,
            trainingRange: trainingRange,
            now: wake
        )

        var newPlan = HydrationPlanner.makePlan(baseline)
        newPlan = HydrationPlanner.apply(
            entries: entries.map { (date: $0.date, amountMl: Int($0.amountMl)) },
            to: newPlan,
            now: today
        )
        newPlan = HydrationPlanner.redistribute(
            newPlan,
            targetMl: target,
            consumedMl: consumedToday,
            now: today
        )
        newPlan.generatedAt = today

        if anchor != nil {
            settingsStore.update {
                $0.wakeDate = anchor!
                $0.planGenerated = true
            }
        }

        commitPlan(newPlan)

        if !silent, let warning = newPlan.feasibility.message {
            showToast(warning)
        }
    }

    /// Re-applies today's entries to the existing schedule and redistributes only
    /// the volume still needed. Step windows never move, so completing a step is
    /// followed by the scheduled rest instead of a brand-new step starting now.
    private func refreshPlan(now: Date = Date()) {
        guard !plan.slots.isEmpty else {
            rebuildPlan(anchor: nil, silent: true)
            return
        }

        let target = settings.target(for: now)
        var newPlan = HydrationPlanner.apply(
            entries: entries.map { (date: $0.date, amountMl: Int($0.amountMl)) },
            to: plan,
            now: now
        )
        newPlan = HydrationPlanner.redistribute(
            newPlan,
            targetMl: target,
            consumedMl: consumedToday,
            now: now
        )
        newPlan.generatedAt = now
        commitPlan(newPlan)
    }

    /// Persists the plan and refreshes everything that depends on it.
    private func commitPlan(_ newPlan: HydrationPlan) {
        plan = newPlan
        persistTodayRecord()
        syncWidget()
        NotificationService.shared.reschedule(plan: newPlan, settings: settings, consumedMl: consumedToday)

        if #available(iOS 16.1, *) {
            if newPlan.activeSlot != nil {
                LiveActivityService.shared.start(plan: newPlan, settings: settings, consumedMl: consumedToday)
            } else {
                LiveActivityService.shared.update(plan: newPlan, consumedMl: consumedToday)
            }
        }
    }

    func setWakeNow() {
        rebuildPlan(anchor: Date())
        Haptics.success(settings.hapticsEnabled)
        if plan.feasibility == .pastDeadline {
            showToast(PlanFeasibility.pastDeadline.message ?? "")
        }
    }

    /// Anchors today's plan to the moment the person actually woke up.
    /// A time later than now is allowed: the plan simply starts then.
    func setWake(_ date: Date) {
        let calendar = Calendar.current
        let combined = calendar.date(
            bySettingHour: calendar.component(.hour, from: date),
            minute: calendar.component(.minute, from: date),
            second: 0,
            of: Date()
        ) ?? date
        rebuildPlan(anchor: combined)
    }

    /// Changes the habitual wake time (a preference, not a wake-up event).
    func setWakeRoutine(_ date: Date) {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        settingsStore.update {
            $0.wakeHour = hour
            $0.wakeMinute = minute
        }
        setWake(date)
    }

    // MARK: - Logging

    func log(amountMl: Int, source: String = "quick", date: Date = Date()) {
        guard amountMl > 0 else { return }
        let before = isGoalReached
        _ = WaterLogService.shared.log(
            amountMl: amountMl,
            date: date,
            source: source,
            persistence: persistence,
            settingsStore: settingsStore
        )
        fetchTodayEntries()

        Haptics.success(settings.hapticsEnabled)

        refreshPlan()
        handleMilestones(reachedGoalBefore: before)
        if isGoalReached {
            NotificationService.shared.notifyCompletion(targetMl: targetToday, settings: settings)
            showToast("Meta de \(Fmt.volume(targetToday)) concluída. Excelente.")
        } else if amountMl >= 1000 {
            showToast("Registro alto. Beba em intervalos — o restante do dia foi redistribuído com segurança.")
        } else if let warning = plan.feasibility.message {
            showToast(warning)
        } else {
            showToast("+\(amountMl) mL registrados")
        }
    }

    func logBottle() {
        log(amountMl: bottleMl, source: "bottle")
    }

    func delete(_ entry: WaterEntry) {
        persistence.container.viewContext.delete(entry)
        persistence.save()
        fetchTodayEntries()
        refreshPlan()
        Haptics.tap(settings.hapticsEnabled)
        showToast("Registro removido")
    }

    func undoLast() {
        guard let last = entries.last else {
            showToast("Nenhum registro para desfazer")
            return
        }
        delete(last)
        showToast("Último registro desfeito")
    }

    func update(entry: WaterEntry, amountMl: Int, date: Date) {
        guard amountMl > 0 else { return }
        entry.amountMl = Int32(amountMl)
        entry.date = date
        persistence.save()
        fetchTodayEntries()
        refreshPlan()
        showToast("Registro atualizado")
    }

    func skipCurrentStep() {
        guard let slot = plan.activeSlot ?? plan.nextSlot else {
            showToast("Nenhuma etapa disponível para pular")
            return
        }
        let now = Date()
        var newPlan = plan
        newPlan.slots.removeAll { $0.id == slot.id }
        newPlan = HydrationPlanner.apply(
            entries: entries.map { (date: $0.date, amountMl: Int($0.amountMl)) },
            to: newPlan,
            now: now
        )
        newPlan = HydrationPlanner.redistribute(
            newPlan,
            targetMl: settings.target(for: now),
            consumedMl: consumedToday,
            now: now
        )
        newPlan.generatedAt = now
        commitPlan(newPlan)
        Haptics.warning(settings.hapticsEnabled)
        showToast("Etapa das \(Fmt.time(slot.start)) pulada. O restante foi redistribuído.")
    }

    private func handleMilestones(reachedGoalBefore: Bool) {
        guard settings.notificationsEnabled, !settings.notificationsPaused else { return }
        let thresholds = [25, 50, 75, 100]
        guard let crossed = thresholds.last(where: { percent >= $0 }),
              crossed > lastThreshold else { return }
        lastThreshold = crossed
        NotificationService.shared.notifyThreshold(crossed, remainingMl: remainingMl)
        if crossed >= 100 && !reachedGoalBefore {
            Haptics.success(settings.hapticsEnabled)
        }
    }

    // MARK: - Notifications

    func requestNotifications() async -> Bool {
        let granted = await NotificationService.shared.requestAuthorization()
        if granted {
            updateSettings {
                $0.notificationsEnabled = true
                $0.notificationsPausedUntil = nil
            }
        } else {
            updateSettings { $0.notificationsEnabled = false }
        }
        return granted
    }

    func pauseNotifications(hours: Int) {
        let until = Date().addingTimeInterval(TimeInterval(max(1, hours) * 3600))
        // updateSettings -> rebuildPlan -> reschedule already clears the old
        // queue and keeps the reminders scheduled after the pause.
        updateSettings { $0.notificationsPausedUntil = until }
        showToast("Lembretes pausados por \(hours) h")
    }

    func resumeNotifications() {
        guard settings.notificationsPausedUntil != nil else { return }
        updateSettings { $0.notificationsPausedUntil = nil }
        showToast("Lembretes reativados")
    }

    // MARK: - Persistence of the day

    private func persistTodayRecord() {
        let context = persistence.container.viewContext
        let start = Calendar.current.startOfDay(for: Date())
        let request = NSFetchRequest<DayRecord>(entityName: "DayRecord")
        request.predicate = NSPredicate(format: "day == %@", start as NSDate)
        request.fetchLimit = 1

        let existing = (try? context.fetch(request))?.first
        let record = existing ?? DayRecord(context: context)
        if existing == nil { record.id = UUID() }
        record.day = start
        record.targetMl = Int32(targetToday)
        record.consumedMl = Int32(consumedToday)
        record.wasTrainingDay = isTrainingDay
        record.wakeDate = settings.wakeDate
        record.completed = isGoalReached
        persistence.save()
        fetchHistory()
    }

    // MARK: - Settings mutations

    func updateSettings(_ block: (inout AppSettings) -> Void) {
        settingsStore.update(block)
        rebuildPlan(anchor: settings.planGenerated ? nil : settings.wakeDate, silent: true)
    }

    /// Cosmetic changes (pet, theme, widget style) do not need a full replan.
    func updateAppearance(_ block: (inout AppSettings) -> Void) {
        settingsStore.update(block)
    }

    private func analyticsReset() {
        lastThreshold = [0, 25, 50, 75, 100].last { percent >= $0 } ?? 0
    }

    // MARK: - Toast

    /// Serialized toast: a newer message always wins, and the pending dismissal
    /// of an older one can never erase it.
    func showToast(_ text: String) {
        guard !text.isEmpty else { return }
        toastWorkItem?.cancel()
        toast = text
        UIAccessibility.post(notification: .announcement, argument: text)
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.25)) { self.toast = nil }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: item)
    }

    // MARK: - Widget

    private func syncWidget() {
        WidgetBridge.push(
            consumedMl: consumedToday,
            targetMl: targetToday,
            nextStep: plan.nextSlot?.start ?? plan.currentSlot?.start,
            stepMl: plan.nextSlot?.dueMl ?? settings.preferredStepMl,
            style: settings.resolvedWidgetStyle.rawValue
        )
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Ticker

    private func startTicker() {
        ticker = Timer.publish(every: 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                let now = Date()
                let today = Calendar.current.startOfDay(for: now)
                if today != self.currentDay {
                    self.currentDay = today
                    self.reload()
                    return
                }
                if let until = self.settings.notificationsPausedUntil, until <= now {
                    self.updateSettings { $0.notificationsPausedUntil = nil }
                }
                var newPlan = HydrationPlanner.apply(
                    entries: self.entries.map { (date: $0.date, amountMl: Int($0.amountMl)) },
                    to: self.plan,
                    now: now
                )
                newPlan = HydrationPlanner.redistribute(
                    newPlan,
                    targetMl: self.settings.target(for: now),
                    consumedMl: self.consumedToday,
                    now: now
                )
                newPlan.generatedAt = now
                self.plan = newPlan
            }
    }

    // MARK: - Export

    func exportCSV() -> URL? {
        var csv = "data,hora,volume_ml,origem\n"
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"
        for entry in allEntries() {
            csv += "\(df.string(from: entry.date)),\(tf.string(from: entry.date)),\(entry.amountMl),\(entry.source)\n"
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bzn-water-historico.csv")
        try? csv.data(using: .utf8)?.write(to: url)
        return url
    }

    // MARK: - Backup

    /// Full backup: settings + every water entry + daily records.
    func exportBackup() -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let file = BackupFile(
            exportedAt: Date(),
            settings: settings,
            entries: allEntries().map {
                BackupFile.Entry(
                    date: $0.date,
                    amountMl: Int($0.amountMl),
                    source: $0.source,
                    note: $0.note
                )
            },
            days: history.map {
                BackupFile.Day(
                    day: $0.day,
                    targetMl: Int($0.targetMl),
                    consumedMl: Int($0.consumedMl),
                    wasTrainingDay: $0.wasTrainingDay,
                    wakeDate: $0.wakeDate,
                    completed: $0.completed
                )
            }
        )

        guard let data = try? encoder.encode(file) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BznWater-backup.json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Restores a backup produced by `exportBackup()`, replacing local data.
    func importBackup(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            showToast("Não foi possível ler o arquivo.")
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let file = try? decoder.decode(BackupFile.self, from: data),
              file.format == BackupFile.formatIdentifier,
              file.version <= BackupFile.currentVersion else {
            showToast("Arquivo de backup inválido.")
            return
        }

        let context = persistence.container.viewContext
        for entity in ["WaterEntry", "DayRecord"] {
            let request = NSFetchRequest<NSFetchRequestResult>(entityName: entity)
            let delete = NSBatchDeleteRequest(fetchRequest: request)
            _ = try? context.execute(delete)
        }
        context.reset()

        for item in file.entries {
            let entry = WaterEntry(context: context)
            entry.id = UUID()
            entry.amountMl = Int32(max(1, min(5000, item.amountMl)))
            entry.date = item.date
            entry.source = item.source
            entry.note = item.note
        }

        for item in file.days {
            let day = DayRecord(context: context)
            day.id = UUID()
            day.day = item.day
            day.targetMl = Int32(max(0, item.targetMl))
            day.consumedMl = Int32(max(0, item.consumedMl))
            day.wasTrainingDay = item.wasTrainingDay
            day.wakeDate = item.wakeDate
            day.completed = item.completed
        }

        try? context.save()
        var imported = file.settings
        imported.sanitize()
        settingsStore.settings = imported
        showOnboarding = !imported.onboardingDone
        UserDefaults.standard.set(Calendar.current.startOfDay(for: Date()), forKey: lastOpenDayKey)

        fetchTodayEntries()
        fetchHistory()
        rebuildPlan(anchor: nil, silent: true)
        showToast("Backup restaurado: \(file.entries.count) registros.")
    }

    func deleteAllData() {
        let context = persistence.container.viewContext
        for entity in ["WaterEntry", "DayRecord"] {
            let request = NSFetchRequest<NSFetchRequestResult>(entityName: entity)
            let delete = NSBatchDeleteRequest(fetchRequest: request)
            _ = try? context.execute(delete)
        }
        context.reset()
        entries = []
        history = []
        rebuildPlan(anchor: Date(), silent: true)
        showToast("Todos os dados foram apagados")
    }
}

// MARK: - Backup file format

struct BackupFile: Codable {
    static let formatIdentifier = "bzn.water.backup"
    static let currentVersion = 1

    var format: String = BackupFile.formatIdentifier
    var version: Int = BackupFile.currentVersion
    var exportedAt: Date
    var settings: AppSettings
    var entries: [Entry]
    var days: [Day]

    struct Entry: Codable {
        var date: Date
        var amountMl: Int
        var source: String
        var note: String?
    }

    struct Day: Codable {
        var day: Date
        var targetMl: Int
        var consumedMl: Int
        var wasTrainingDay: Bool
        var wakeDate: Date?
        var completed: Bool
    }
}
