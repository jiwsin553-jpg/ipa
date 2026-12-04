import AppIntents
import Foundation
import WidgetKit

/// iOS 17 interactive-widget button. It does not open the app: the volume is
/// queued in the App Group and imported the next time the app becomes active.
struct WidgetQuickLogIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar água no Bzn Water"
    static var description = IntentDescription("Adiciona 250 mL sem abrir o app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Quantidade (mL)", default: 250)
    var amountMl: Int

    init() {}

    init(amountMl: Int) {
        self.amountMl = amountMl
    }

    func perform() async throws -> some IntentResult {
        let volume = max(50, min(1000, amountMl))
        WidgetBridge.enqueueLog(amountMl: volume)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
