import Foundation
import CoreData
import UserNotifications
import WidgetKit

/// Single entry point for recording water, no matter where the record came
/// from: in-app buttons, Siri, the interactive widget or a notification action.
/// Keeping this logic in one place means the widget always reflects the real
/// stored total and the app never doubles a record.
@MainActor
final class WaterLogService {
    static let shared = WaterLogService()

    private init() {}

    @discardableResult
    func log(
        amountMl: Int,
        date: Date = Date(),
        source: String,
        persistence: PersistenceController = .shared,
        settingsStore: SettingsStore? = nil
    ) -> Int {
        let volume = max(1, min(5000, amountMl))
        _ = persistence.newEntry(amountMl: volume, date: date, source: source)
        persistence.save()
        let settings = settingsStore?.settings ?? SettingsStore().settings
        refreshWidget(persistence: persistence, settings: settings)
        return todayTotal(persistence: persistence)
    }

    func todayTotal(persistence: PersistenceController = .shared) -> Int {
        let context = persistence.container.viewContext
        let request = NSFetchRequest<WaterEntry>(entityName: "WaterEntry")
        let start = Calendar.current.startOfDay(for: Date())
        request.predicate = NSPredicate(format: "date >= %@", start as NSDate)
        return (try? context.fetch(request))?.reduce(0) { $0 + Int($1.amountMl) } ?? 0
    }

    func refreshWidget(
        persistence: PersistenceController = .shared,
        settings: AppSettings,
        nextStep: Date? = nil,
        stepMl: Int? = nil
    ) {
        WidgetBridge.push(
            consumedMl: todayTotal(persistence: persistence),
            targetMl: settings.resolvedTargetMl,
            nextStep: nextStep,
            stepMl: stepMl ?? settings.preferredStepMl,
            style: settings.resolvedWidgetStyle.rawValue
        )
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Drains records queued by the interactive widget while the app was closed.
    @discardableResult
    func drainWidgetQueue(
        persistence: PersistenceController = .shared,
        settingsStore: SettingsStore? = nil
    ) -> Bool {
        let pending = WidgetBridge.pendingLogs()
        guard !pending.isEmpty else { return false }
        WidgetBridge.clearPendingLogs()
        for item in pending {
            _ = persistence.newEntry(
                amountMl: max(1, min(5000, item.amountMl)),
                date: item.date,
                source: item.source
            )
        }
        persistence.save()
        let settings = settingsStore?.settings ?? SettingsStore().settings
        refreshWidget(persistence: persistence, settings: settings)
        return true
    }
}

// MARK: - Notification actions

enum NotificationActionHandler {
    static let categoryIdentifier = "bzn.hydration.actions"
    static let log250 = "bzn.action.log250"
    static let mute2h = "bzn.action.mute2h"
    static let open = "bzn.action.open"

    static func registerCategories() {
        let log = UNNotificationAction(
            identifier: log250,
            title: "Registrar 250 mL",
            options: []
        )
        let mute = UNNotificationAction(
            identifier: mute2h,
            title: "Silenciar por 2 h",
            options: []
        )
        let open = UNNotificationAction(
            identifier: open,
            title: "Abrir o app",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [log, mute, open],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    @MainActor
    static func handle(_ response: UNNotificationResponse) {
        guard response.notification.request.content.categoryIdentifier == categoryIdentifier else { return }
        switch response.actionIdentifier {
        case log250:
            _ = WaterLogService.shared.log(amountMl: 250, source: "notification")
            NotificationCenter.default.post(name: .bznExternalChange, object: nil)
        case mute2h:
            let store = SettingsStore()
            store.update { $0.notificationsPausedUntil = Date().addingTimeInterval(2 * 60 * 60) }
            NotificationService.shared.cancelAll()
            NotificationService.shared.scheduleResumeIfPaused(settings: store.settings)
            NotificationCenter.default.post(name: .bznExternalChange, object: nil)
        case UNNotificationDefaultActionIdentifier, open:
            AppRouter.handle(.dashboard)
            NotificationCenter.default.post(name: .bznExternalChange, object: nil)
        default:
            break
        }
    }
}

extension Notification.Name {
    /// Posted when Siri, a widget or a notification action changed stored data,
    /// so the foreground app can reload instead of showing stale totals.
    static let bznExternalChange = Notification.Name("bzn.externalChange")
}
