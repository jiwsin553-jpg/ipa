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
            let context = PersistenceController.shared.container.viewContext
            let entry = WaterEntry(context: context)
            entry.id = UUID()
            entry.amountMl = Int32(volume)
            entry.date = Date()
            entry.source = "siri"
            try? context.save()

            // Keep the widget honest by pushing the real total for today.
            let settings = SettingsStore().settings
            let start = Calendar.current.startOfDay(for: Date())
            let request = NSFetchRequest<WaterEntry>(entityName: "WaterEntry")
            request.predicate = NSPredicate(format: "date >= %@", start as NSDate)
            let total = (try? context.fetch(request))?.reduce(0) { $0 + Int($1.amountMl) } ?? volume
            WidgetBridge.push(
                consumedMl: total,
                targetMl: settings.target(for: Date()),
                nextStep: nil,
                stepMl: max(25, settings.preferredStepMl)
            )
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result(dialog: "Registrado \(volume) mL no Bzn Water.")
    }
}

/// Exposes the intent to Siri and the Shortcuts app without opening the app.
struct BznAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "Registrar água no \(.applicationName)",
                "Anotar água no \(.applicationName)"
            ],
            shortTitle: "Registrar água",
            systemImageName: "drop.fill"
        )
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
    }
}
