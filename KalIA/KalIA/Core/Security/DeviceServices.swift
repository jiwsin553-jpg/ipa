import Foundation
import LocalAuthentication
import UserNotifications

enum DeviceLock {
    static func verify() async throws -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? NSError(domain: "KalIA", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Configure um código do dispositivo para usar o bloqueio."
            ])
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Acesse seus registros no Kal IA.")
    }
}

enum ReminderError: LocalizedError {
    case permission
    var errorDescription: String? { "Permita notificações nos Ajustes do iPhone para receber lembretes." }
}

enum ReminderService {
    static func apply(_ settings: Preferences, center: UNUserNotificationCenter = .current()) async throws {
        let requests = settings.reminders.compactMap { request(for: $0, settings: settings) }
        if !requests.isEmpty {
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { throw ReminderError.permission }
        }
        for request in requests { try await center.add(request) }
        let active = Set(requests.map(\.identifier))
        let old = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { $0.hasPrefix("kalia-reminder-") && !active.contains($0) })
    }

    static func request(for reminder: Reminder, settings: Preferences) -> UNNotificationRequest? {
        guard reminder.enabled, (0..<1440).contains(reminder.minute), (0...7).contains(reminder.weekday) else { return nil }
        if settings.silent {
            let start = settings.silentStart, end = settings.silentEnd, minute = reminder.minute
            let quiet = start <= end ? (start..<end).contains(minute) : minute >= start || minute < end
            if quiet { return nil }
        }
        let content = UNMutableNotificationContent()
        content.title = "Kal IA"
        content.body = reminder.title
        content.sound = .default
        var date = DateComponents(hour: reminder.minute / 60, minute: reminder.minute % 60)
        if reminder.weekday > 0 { date.weekday = reminder.weekday }
        return UNNotificationRequest(identifier: "kalia-reminder-\(reminder.id.uuidString)", content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: true))
    }
}

protocol WellnessImportSource {
    func authorizedRecords(from date: Date) async throws -> [WellnessRecord]
}

struct WellnessRecord {
    enum Kind { case waterMilliliters, weightKilograms, wakingTime, workout }
    var kind: Kind
    var date: Date
    var value: Double
}
