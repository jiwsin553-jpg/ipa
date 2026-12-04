import SwiftUI
import UIKit
import UserNotifications

@main
@MainActor
struct BznWaterApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel

    init() {
        let settings = SettingsStore()
        let persistence = PersistenceController.shared
        _model = StateObject(wrappedValue: AppModel(persistence: persistence, settingsStore: settings))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(preferredScheme)
                .onAppear {
                    if model.settings.onboardingDone {
                        Task { _ = await NotificationService.shared.requestAuthorization() }
                    }
                    UIApplication.shared.applicationIconBadgeNumber = 0
                }
        }
    }

    private var preferredScheme: ColorScheme? {
        switch model.settings.theme {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationActionHandler.registerCategories()
        return true
    }

    /// Banner + sound while the app is in the foreground.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    /// Handles "Registrar 250 mL" and "Silenciar 2 h" from the notification.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            NotificationActionHandler.handle(response)
            completionHandler()
        }
    }
}
