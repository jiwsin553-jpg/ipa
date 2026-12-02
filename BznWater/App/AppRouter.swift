import SwiftUI

/// Shared deep-link/tab selection bridge used by App Intents.
enum AppRouter {
    enum Destination: String {
        case dashboard, planning, workout, history, profile
    }

    static func handle(_ destination: Destination) {
        NotificationCenter.default.post(name: .bznNavigate, object: destination.rawValue)
    }
}

extension Notification.Name {
    static let bznNavigate = Notification.Name("bzn.navigate")
}
