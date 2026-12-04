import Foundation
import Combine

enum AppTheme: String, CaseIterable, Codable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Automático"
        case .dark: return "Escuro"
        case .light: return "Claro"
        }
    }
}

enum WidgetStyle: String, CaseIterable, Codable, Identifiable {
    case progress, nextSip
    var id: String { rawValue }
    var label: String {
        switch self {
        case .progress: return "Progresso"
        case .nextSip: return "Próximo gole"
        }
    }
    var detail: String {
        switch self {
        case .progress: return "Anel com o percentual do dia"
        case .nextSip: return "Horário e volume da próxima etapa"
        }
    }
}

/// The eight animated companions available in the profile.
/// Pairs (panda, rabbit, cat, dog) have a light and a dark scene; the others
/// use the same artwork in both appearances.
enum PetID: String, CaseIterable, Codable, Identifiable {
    case panda, rabbit, cat, dog, bear, penguin, blueFox = "blue_fox", fox

    var id: String { rawValue }

    var name: String {
        switch self {
        case .panda: return "Panda"
        case .rabbit: return "Coelhinho"
        case .cat: return "Gatinho"
        case .dog: return "Cachorrinho"
        case .bear: return "Urso polar"
        case .penguin: return "Pinguim"
        case .blueFox: return "Raposa azul"
        case .fox: return "Raposa"
        }
    }

    var hasDarkVariant: Bool {
        switch self {
        case .panda, .rabbit, .cat, .dog: return true
        default: return false
        }
    }

    /// File name (without extension) inside the bundled `Pets` folder.
    func assetName(dark: Bool) -> String {
        let base: String
        switch self {
        case .panda: base = "panda"
        case .rabbit: base = "rabbit"
        case .cat: base = "cat"
        case .dog: base = "dog"
        case .bear: base = "bear"
        case .penguin: base = "penguin"
        case .blueFox: base = "bluefox"
        case .fox: base = "fox"
        }
        guard hasDarkVariant else { return "\(base)_light" }
        return "\(base)_\(dark ? "dark" : "light")"
    }

    var accessibilityName: String { "Pet \(name)" }
}

struct AppSettings: Codable, Equatable {
    /// The app is built around a single goal above 4 L. The value is never
    /// derived from weight and never changes automatically on training days.
    static let minimumTargetMl = 4000
    static let maximumTargetMl = 8000
    static let defaultTargetMl = 4000

    var name: String = ""
    var dailyTargetMl: Int = AppSettings.defaultTargetMl
    var bottleMl: Int = 1000
    var preferredStepMl: Int = 500
    var restIntervalMinutes: Int = 30
    var wakeHour: Int = 7
    var wakeMinute: Int = 0
    var deadlineHour: Int = 23
    var deadlineMinute: Int = 0
    var theme: AppTheme = .system
    var notificationsEnabled: Bool = true
    var hapticsEnabled: Bool = true
    var quietHoursEnabled: Bool = false
    var quietStartHour: Int = 22
    var quietEndHour: Int = 7
    var notificationLeadMinutes: Int = 20
    var soundEnabled: Bool = true
    var widgetStyle: WidgetStyle? = nil
    var selectedPet: PetID = .panda
    /// When set to a future date, reminders are paused until then.
    var notificationsPausedUntil: Date? = nil

    // Musculação — a single fixed goal; training only changes the schedule shape.
    var trainingEnabled: Bool = true
    var trainingDays: Set<Int> = [2, 3, 4, 5, 6, 7] // Calendar weekday (1 = domingo)
    var trainingHour: Int = 18
    var trainingMinute: Int = 0
    var trainingDurationMinutes: Int = 60

    // Planejamento do dia
    var wakeDate: Date = Date()
    var planGenerated: Bool = false
    var onboardingDone: Bool = false

    var quickAmounts: [Int] = [100, 250, 500]

    /// Defaults to progress for settings saved before the option existed.
    var resolvedWidgetStyle: WidgetStyle { widgetStyle ?? .progress }

    /// Stored goal, clamped to the product's fixed range.
    var resolvedTargetMl: Int {
        min(max(dailyTargetMl, Self.minimumTargetMl), Self.maximumTargetMl)
    }

    var notificationsPaused: Bool {
        guard let until = notificationsPausedUntil else { return false }
        return until > Date()
    }

    func deadlineDate(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: deadlineHour, minute: deadlineMinute, second: 0, of: day) ?? day
    }

    /// Horário habitual de acordar aplicado a um dia (não é o instante em que a pessoa acordou).
    func routineWake(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: day) ?? day
    }

    /// One goal for every day. Kept as a function so callers stay readable and
    /// old backups keep working.
    func target(for day: Date) -> Int {
        _ = day
        return resolvedTargetMl
    }

    func isTrainingDay(_ day: Date) -> Bool {
        guard trainingEnabled else { return false }
        let weekday = Calendar.current.component(.weekday, from: day)
        return trainingDays.contains(weekday)
    }

    func workoutStart(on day: Date) -> Date? {
        guard isTrainingDay(day) else { return nil }
        return Calendar.current.date(bySettingHour: trainingHour, minute: trainingMinute, second: 0, of: day)
    }

    func workoutRange(on day: Date) -> ClosedRange<Date>? {
        guard let start = workoutStart(on: day) else { return nil }
        return start...start.addingTimeInterval(TimeInterval(trainingDurationMinutes * 60))
    }

    /// Cleans values that could arrive from an old build or a hand-edited backup.
    mutating func sanitize() {
        dailyTargetMl = resolvedTargetMl
        bottleMl = min(max(bottleMl, 200), 3000)
        preferredStepMl = min(max(preferredStepMl, 100), 1000)
        restIntervalMinutes = min(max(restIntervalMinutes, 0), 120)
        notificationLeadMinutes = min(max(notificationLeadMinutes, 5), 60)
        trainingDurationMinutes = min(max(trainingDurationMinutes, 20), 180)
        trainingDays = trainingDays.filter { (1...7).contains($0) }
        if quickAmounts.count < 3 {
            quickAmounts = [100, 250, 500]
        }
        quickAmounts = Array(quickAmounts.prefix(3)).map { min(max($0, 50), 1000) }
        if let until = notificationsPausedUntil, until <= Date() {
            notificationsPausedUntil = nil
        }
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case name
        case dailyTargetMl
        case bottleMl
        case preferredStepMl
        case restIntervalMinutes
        case wakeHour
        case wakeMinute
        case deadlineHour
        case deadlineMinute
        case theme
        case notificationsEnabled
        case hapticsEnabled
        case quietHoursEnabled
        case quietStartHour
        case quietEndHour
        case notificationLeadMinutes
        case soundEnabled
        case widgetStyle
        case selectedPet
        case notificationsPausedUntil
        case trainingEnabled
        case trainingDays
        case trainingHour
        case trainingMinute
        case trainingDurationMinutes
        case wakeDate
        case planGenerated
        case onboardingDone
        case quickAmounts
    }

    private enum LegacyKeys: String, CodingKey {
        case trainingDayTargetMl
        case restDayTargetMl
        case trainingTargetEnabled
    }

    init() {}

    /// Manual decoding so older JSON (with weight, intensity and per-day goals)
    /// loads without ever lowering the person's goal.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try? decoder.container(keyedBy: LegacyKeys.self)

        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        bottleMl = try c.decodeIfPresent(Int.self, forKey: .bottleMl) ?? 1000
        preferredStepMl = try c.decodeIfPresent(Int.self, forKey: .preferredStepMl) ?? 500
        restIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .restIntervalMinutes) ?? 30
        wakeHour = try c.decodeIfPresent(Int.self, forKey: .wakeHour) ?? 7
        wakeMinute = try c.decodeIfPresent(Int.self, forKey: .wakeMinute) ?? 0
        deadlineHour = try c.decodeIfPresent(Int.self, forKey: .deadlineHour) ?? 23
        deadlineMinute = try c.decodeIfPresent(Int.self, forKey: .deadlineMinute) ?? 0
        theme = try c.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .system
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        quietHoursEnabled = try c.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? false
        quietStartHour = try c.decodeIfPresent(Int.self, forKey: .quietStartHour) ?? 22
        quietEndHour = try c.decodeIfPresent(Int.self, forKey: .quietEndHour) ?? 7
        notificationLeadMinutes = try c.decodeIfPresent(Int.self, forKey: .notificationLeadMinutes) ?? 20
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        widgetStyle = try c.decodeIfPresent(WidgetStyle.self, forKey: .widgetStyle)
        let petRaw = try c.decodeIfPresent(String.self, forKey: .selectedPet)
        selectedPet = PetID(rawValue: petRaw ?? "") ?? .panda
        notificationsPausedUntil = try c.decodeIfPresent(Date.self, forKey: .notificationsPausedUntil)
        trainingEnabled = try c.decodeIfPresent(Bool.self, forKey: .trainingEnabled) ?? true
        trainingDays = try c.decodeIfPresent(Set<Int>.self, forKey: .trainingDays) ?? [2, 3, 4, 5, 6, 7]
        trainingHour = try c.decodeIfPresent(Int.self, forKey: .trainingHour) ?? 18
        trainingMinute = try c.decodeIfPresent(Int.self, forKey: .trainingMinute) ?? 0
        trainingDurationMinutes = try c.decodeIfPresent(Int.self, forKey: .trainingDurationMinutes) ?? 60
        wakeDate = try c.decodeIfPresent(Date.self, forKey: .wakeDate) ?? Date()
        planGenerated = try c.decodeIfPresent(Bool.self, forKey: .planGenerated) ?? false
        onboardingDone = try c.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? false
        quickAmounts = try c.decodeIfPresent([Int].self, forKey: .quickAmounts) ?? [100, 250, 500]

        // Migration: old builds could offer separate training/rest goals behind
        // an opt-in switch. Promote the largest goal that was actually in use.
        let storedTarget = try c.decodeIfPresent(Int.self, forKey: .dailyTargetMl) ?? Self.defaultTargetMl
        var legacyEnabled: Bool?
        var legacyTraining: Int?
        var legacyRest: Int?
        if let legacy {
            legacyEnabled = try? legacy.decodeIfPresent(Bool.self, forKey: .trainingTargetEnabled)
            legacyTraining = try? legacy.decodeIfPresent(Int.self, forKey: .trainingDayTargetMl)
            legacyRest = try? legacy.decodeIfPresent(Int.self, forKey: .restDayTargetMl)
        }
        var migrated = storedTarget
        if legacyEnabled == true {
            migrated = max(migrated, legacyTraining ?? 0, legacyRest ?? 0)
        }
        dailyTargetMl = min(max(migrated, Self.minimumTargetMl), Self.maximumTargetMl)

        sanitize()
    }
}

// MARK: - Store

final class SettingsStore: ObservableObject {
    private static let key = "bzn.settings.v1"
    private let defaults: UserDefaults

    @Published var settings: AppSettings {
        didSet { save() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loaded: AppSettings
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            loaded = decoded
        } else {
            loaded = AppSettings()
            loaded.wakeDate = loaded.routineWake(on: Date())
        }
        loaded.sanitize()
        self.settings = loaded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func update(_ block: (inout AppSettings) -> Void) {
        var copy = settings
        block(&copy)
        copy.sanitize()
        settings = copy
    }

    func resetForNewDayIfNeeded() {
        let calendar = Calendar.current
        if !calendar.isDateInToday(settings.wakeDate) && settings.onboardingDone {
            var copy = settings
            copy.planGenerated = true
            copy.wakeDate = copy.routineWake(on: Date())
            settings = copy
        }
    }
}
