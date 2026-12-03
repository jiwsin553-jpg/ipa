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

enum TrainingIntensity: String, CaseIterable, Codable, Identifiable {
    case light, moderate, intense
    var id: String { rawValue }
    var label: String {
        switch self {
        case .light: return "Leve"
        case .moderate: return "Moderada"
        case .intense: return "Intensa"
        }
    }
    /// Guidance only. Never applied automatically to the target.
    var guidance: String {
        switch self {
        case .light: return "Sessões curtas, pouca sudorese."
        case .moderate: return "Treino com esforço constante."
        case .intense: return "Alta sudorese e séries longas."
        }
    }
}

struct AppSettings: Codable, Equatable {
    var name: String = ""
    var weightKg: Double = 0
    var dailyTargetMl: Int = 4000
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
    var healthKitEnabled: Bool = false
    var widgetStyle: WidgetStyle? = nil

    // Musculação
    var trainingEnabled: Bool = true
    var trainingDays: Set<Int> = [2, 3, 4, 5, 6, 7] // Calendar weekday (1 = domingo)
    var trainingHour: Int = 18
    var trainingMinute: Int = 0
    var trainingDurationMinutes: Int = 60
    var trainingIntensity: TrainingIntensity = .moderate
    var trainingDayTargetMl: Int = 4500
    var restDayTargetMl: Int = 3500
    /// Opt-in. When off (the default), training days keep the daily goal; the
    /// workout screen still plans the pre/during/post split around training.
    var trainingTargetEnabled: Bool? = nil

    // Planejamento do dia
    var wakeDate: Date = Date()
    var planGenerated: Bool = false
    var onboardingDone: Bool = false
    var didMigrate = false

    var quickAmounts: [Int] = [100, 250, 500]

    /// Defaults to progress for settings saved before the option existed.
    var resolvedWidgetStyle: WidgetStyle { widgetStyle ?? .progress }

    /// Defaults to off so old installs never get a hidden 500 mL increase.
    var resolvedTrainingTargetEnabled: Bool { trainingTargetEnabled ?? false }

    func deadlineDate(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: deadlineHour, minute: deadlineMinute, second: 0, of: day) ?? day
    }

    /// Horário habitual de acordar aplicado a um dia (não é o instante em que a pessoa acordou).
    func routineWake(on day: Date) -> Date {
        Calendar.current.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: day) ?? day
    }

    func target(for day: Date) -> Int {
        guard trainingEnabled, resolvedTrainingTargetEnabled else { return dailyTargetMl }
        let weekday = Calendar.current.component(.weekday, from: day)
        if trainingDays.contains(weekday) {
            return max(dailyTargetMl, trainingDayTargetMl)
        }
        return max(dailyTargetMl, restDayTargetMl)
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
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = decoded
        } else {
            var base = AppSettings()
            base.wakeDate = base.routineWake(on: Date())
            self.settings = base
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func update(_ block: (inout AppSettings) -> Void) {
        var copy = settings
        block(&copy)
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
