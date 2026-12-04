import AppIntents
import CoreData
import Foundation
import WidgetKit

/// "Ei Siri, registrar 250 mL no Bzn Water"
struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar água no Bzn Water"
    static var description = IntentDescription("Adiciona um volume de água ao seu dia.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Quantidade (mL)", default: 250)
    var amountMl: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$amountMl) mL")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let volume = max(50, min(2000, amountMl))
        await MainActor.run {
            _ = WaterLogService.shared.log(amountMl: volume, source: "siri")
            NotificationCenter.default.post(name: .bznExternalChange, object: nil)
        }
        return .result(dialog: "Registrado \(volume) mL no Bzn Water.")
    }
}

/// "Abrir meu planejamento"
struct OpenPlanningIntent: AppIntent {
    static var title: LocalizedStringResource = "Abrir planejamento de hidratação"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppRouter.handle(.planning)
        }
        return .result()
    }
}

/// "Pausar lembretes por 2 horas"
struct PauseRemindersIntent: AppIntent {
    static var title: LocalizedStringResource = "Pausar lembretes do Bzn Water"
    static var description = IntentDescription("Silencia os lembretes de hidratação por algumas horas.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Horas", default: 2)
    var hours: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Pausar lembretes por \(\.$hours) horas")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let duration = max(1, min(12, hours))
        await MainActor.run {
            let store = SettingsStore()
            store.update {
                $0.notificationsPausedUntil = Date().addingTimeInterval(TimeInterval(duration * 3600))
            }
            NotificationService.shared.cancelAll()
            NotificationService.shared.scheduleResumeIfPaused(settings: store.settings)
            NotificationCenter.default.post(name: .bznExternalChange, object: nil)
        }
        return .result(dialog: "Lembretes pausados por \(duration) horas.")
    }
}

/// "Abrir meu treino"
struct OpenWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Abrir treino no Bzn Water"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppRouter.handle(.workout)
        }
        return .result()
    }
}

struct BznShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "Registrar água no \(.applicationName)",
                "Adicionar água no \(.applicationName)"
            ],
            shortTitle: "Registrar água",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: OpenPlanningIntent(),
            phrases: ["Abrir planejamento no \(.applicationName)"],
            shortTitle: "Planejamento",
            systemImageName: "list.bullet.rectangle"
        )
        AppShortcut(
            intent: PauseRemindersIntent(),
            phrases: ["Pausar lembretes no \(.applicationName)"],
            shortTitle: "Pausar lembretes",
            systemImageName: "bell.slash.fill"
        )
        AppShortcut(
            intent: OpenWorkoutIntent(),
            phrases: ["Abrir treino no \(.applicationName)"],
            shortTitle: "Treino",
            systemImageName: "dumbbell.fill"
        )
    }
}
