import Foundation
import CoreData
import SwiftUI
import Combine
import WidgetKit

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
    private var ticker: AnyCancellable?

    var settings: AppSettings { settingsStore.settings }
    var theme: Theme { Theme(scheme: .dark) }

    init(persistence: PersistenceController = .shared, settingsStore: SettingsStore = SettingsStore()) {
        self.persistence = persistence
        self.settingsStore = settingsStore
        reload()
        showOnboarding = !settings.onboardingDone
        startTicker()
    }

    // MARK: - Derived values

    var consumedToday: Int { entries.reduce(0) { $0 + Int($1.amountMl) } }
    var targetToday: Int { plan.targetMl > 0 ? plan.targetMl : settings.target(for: Date()) }
    var remainingMl: Int { max(0, targetToday - consumedToday) }
    var progress: Double { targetToday > 0 ? min(1, Double(consumedToday) / Double(targetToday)) : 0 }
    var percent: Int { Int((progress * 100).rounded()) }
    var isGoalReached: Bool { consumedToday >= targetToday }
    var isTrainingDay: Bool { settings.isTrainingDay(Date()) }

    var currentStep: PlanSlot? { plan.activeSlot ?? plan.currentSlot }
    var nextStep: PlanSlot? { plan.nextSlot }

    var statusLabel: String {
        if isGoalReached { return "Meta concluída" }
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
        fetchTodayEntries()
        fetchHistory()
        rebuildPlan(anchor: settings.planGenerated ? nil : settings.wakeDate, silent: true)
        analyticsReset()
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
        let trainingRange: ClosedRange<Date>? = settings.workoutStart(on: today).map {
            $0...$0.addingTimeInterval(TimeInterval(settings.trainingDurationMinutes * 60))
        }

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
            toast = warning
        }
    }

    /// Re-applies today's entries to the existing schedule and redistributes only
    /// the volume still needed. Step windows never move, so completing a step is
    /// followed by the scheduled rest instead of a brand-new step starting now.
    private func refreshPlan(now: Date = Date()) {
        // Once the goal is reached the plan is empty; if the person deletes an
        // entry (or a new day starts), rebuild the schedule instead of trying to
        // redistribute over zero windows.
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
            toast = PlanFeasibility.pastDeadline.message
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
        _ = persistence.newEntry(amountMl: amountMl, date: date, source: source)
        persistence.save()
        fetchTodayEntries()

        Haptics.success(settings.hapticsEnabled)
        if settings.healthKitEnabled {
            Task { await HealthKitService.shared.save(amountMl: amountMl, at: date) }
        }

        refreshPlan()
        handleMilestones(reachedGoalBefore: before)
        if isGoalReached {
            NotificationService.shared.notifyCompletion(targetMl: targetToday, settings: settings)
            toast = "Meta de \(Fmt.volume(targetToday)) concluída. Excelente."
        } else if amountMl >= 1000 {
            toast = "Registro alto. Beba em intervalos — o restante do dia foi redistribuído com segurança."
        } else if let warning = plan.feasibility.message {
            toast = warning
        } else {
            toast = "+\(amountMl) mL registrados"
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
        toast = "Registro removido"
    }

    func undoLast() {
        guard let last = entries.last else {
            toast = "Nenhum registro para desfazer"
            return
        }
        delete(last)
        toast = "Último registro desfeito"
    }

    func update(entry: WaterEntry, amountMl: Int, date: Date) {
        entry.amountMl = Int32(amountMl)
        entry.date = date
        persistence.save()
        fetchTodayEntries()
        refreshPlan()
        toast = "Registro atualizado"
    }

    func skipCurrentStep() {
        guard let slot = plan.currentSlot else { return }
        let now = Date()
        // Drop the current step and let the remaining windows absorb its volume.
        // The rest of the schedule (including the next rest) stays exactly as is.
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
        toast = "Etapa das \(Fmt.time(slot.start)) pulada. O restante foi redistribuído."
    }

    private func handleMilestones(reachedGoalBefore: Bool) {
        guard settings.notificationsEnabled else { return }
        let thresholds = [25, 50, 75, 100]
        guard let crossed = thresholds.last(where: { percent >= $0 }),
              crossed > lastThreshold else { return }
        lastThreshold = crossed
        NotificationService.shared.notifyThreshold(crossed, remainingMl: remainingMl)
        if crossed >= 100 && !reachedGoalBefore {
            Haptics.success(settings.hapticsEnabled)
        }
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

    func completeOnboarding() {
        settingsStore.update { $0.onboardingDone = true }
        analyticsReset()
        rebuildPlan(anchor: settings.wakeDate)
        showOnboarding = false
    }

    private func analyticsReset() {
        lastThreshold = [0, 25, 50, 75, 100].last { percent >= $0 } ?? 0
    }

    func requestNotifications() async -> Bool {
        let granted = await NotificationService.shared.requestAuthorization()
        updateSettings { $0.notificationsEnabled = granted }
        return granted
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
            toast = "Não foi possível ler o arquivo."
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let file = try? decoder.decode(BackupFile.self, from: data),
              file.format == BackupFile.formatIdentifier,
              file.version <= BackupFile.currentVersion else {
            toast = "Arquivo de backup inválido."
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
        settingsStore.settings = file.settings

        fetchTodayEntries()
        fetchHistory()
        rebuildPlan(anchor: nil, silent: true)
        toast = "Backup restaurado: \(file.entries.count) registros."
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
        toast = "Todos os dados foram apagados"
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
