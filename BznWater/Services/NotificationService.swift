import Foundation
import UserNotifications

/// Schedules every reminder as an absolute local notification.
/// Nothing depends on the app staying open, and every replan cancels the old
/// queue first — so the person never receives the same reminder twice.
final class NotificationService {
    static let shared = NotificationService()
    private let center = UNUserNotificationCenter.current()
    private let prefix = "bzn.step."
    private var scheduledIDs: [String] = []
    private var quietEnabled = false
    private var quietStartHour = 22
    private var quietEndHour = 7
    private var premiumSound: UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName("BznDrop.wav"))
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge, .provisional])
        } catch {
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Clears the whole hydration queue, then schedules the fresh plan.
    func reschedule(plan: HydrationPlan, settings: AppSettings, consumedMl: Int) {
        cancelAll()
        quietEnabled = settings.quietHoursEnabled
        quietStartHour = settings.quietStartHour
        quietEndHour = settings.quietEndHour
        guard settings.notificationsEnabled else { return }

        // A pause silences the reminders that would fire before it ends, but
        // everything scheduled afterwards is kept. That way the plan resumes
        // on its own even if the app is never reopened.
        let now = Date()
        let pauseEnd = settings.notificationsPausedUntil.flatMap { $0 > now ? $0 : nil }
        if let pauseEnd {
            scheduleResume(at: pauseEnd, settings: settings)
        }
        guard !plan.slots.isEmpty else { return }

        func content(_ title: String, _ body: String, sound: Bool) -> UNMutableNotificationContent {
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = body
            c.sound = sound ? premiumSound : nil
            c.interruptionLevel = .timeSensitive
            c.threadIdentifier = "bzn.hydration"
            c.categoryIdentifier = NotificationActionHandler.categoryIdentifier
            return c
        }

        for slot in plan.slots where slot.start > Date() {
            let body = "Beba \(Fmt.volume(slot.dueMl)) gradualmente até \(Fmt.time(slot.drinkEnd))."
            schedule(
                id: "\(prefix)start.\(slot.id)",
                at: slot.start,
                content: content("Hora de se hidratar", "Sua próxima etapa começou. \(body)", sound: settings.soundEnabled),
                notBefore: pauseEnd
            )

            if slot.drinkEnd.timeIntervalSince(slot.start) > 20 * 60 {
                let remindAt = slot.drinkEnd.addingTimeInterval(TimeInterval(-settings.notificationLeadMinutes * 60))
                schedule(
                    id: "\(prefix)lead.\(slot.id)",
                    at: remindAt,
                    content: content(
                        "Faltam \(settings.notificationLeadMinutes) minutos",
                        "Conclua \(Fmt.volume(slot.remainingMl)) para fechar a etapa.",
                        sound: settings.soundEnabled
                    ),
                    notBefore: pauseEnd
                )
            }

            if slot.restEnd > slot.drinkEnd {
                schedule(
                    id: "\(prefix)rest.\(slot.id)",
                    at: slot.drinkEnd,
                    content: content("Fim da janela", "Intervalo até \(Fmt.time(slot.restEnd)). Se ainda faltar um pouco, o app redistribui o restante.", sound: false),
                    notBefore: pauseEnd
                )
                schedule(
                    id: "\(prefix)next.\(slot.id)",
                    at: slot.restEnd.addingTimeInterval(-60),
                    content: content("Intervalo terminando", "Sua próxima meta começa em 1 minuto.", sound: settings.soundEnabled),
                    notBefore: pauseEnd
                )
            }
        }

        // Milestone nudges anchored to the plan, not to a wall clock.
        var cumulative = consumedMl
        var scheduledMilestones: Set<Int> = []
        for slot in plan.slots {
            cumulative += slot.dueMl
            for milestone in [50, 75] {
                let id = "\(prefix)milestone.\(milestone)"
                guard !scheduledMilestones.contains(milestone) else { continue }
                guard Double(cumulative) >= Double(plan.targetMl) * Double(milestone) / 100 else { continue }
                scheduledMilestones.insert(milestone)
                // 90 s after the step reminder, so the two never stack up.
                schedule(
                    id: id,
                    at: slot.start.addingTimeInterval(90),
                    content: content("Você está em \(milestone)%", "Continue no seu ritmo. Meta restante: \(Fmt.volume(plan.targetMl - consumedMl)).", sound: false),
                    notBefore: pauseEnd
                )
            }
        }
    }

    func notifyCompletion(targetMl: Int, settings: AppSettings) {
        guard settings.notificationsEnabled, !settings.notificationsPaused else { return }
        let c = UNMutableNotificationContent()
        c.title = "Meta diária concluída"
        c.body = "Você atingiu \(Fmt.volume(targetMl)). Hidratação de hoje concluída."
        c.sound = settings.soundEnabled ? premiumSound : nil
        c.interruptionLevel = .timeSensitive
        c.categoryIdentifier = NotificationActionHandler.categoryIdentifier
        center.add(UNNotificationRequest(identifier: "\(prefix)complete", content: c, trigger: nil))
    }

    func notifyThreshold(_ percent: Int, remainingMl: Int) {
        let c = UNMutableNotificationContent()
        c.title = "\(percent)% da meta"
        c.body = percent >= 100 ? "Meta diária concluída. Excelente ritmo." : "Restam \(Fmt.volume(remainingMl)). Continue no seu ritmo."
        c.sound = nil
        c.categoryIdentifier = NotificationActionHandler.categoryIdentifier
        center.add(UNNotificationRequest(identifier: "\(prefix)now.\(percent)", content: c, trigger: nil))
    }

    func cancelAll() {
        // All pending requests belong to this app; clearing them also removes
        // stale steps left from a previous launch, whose IDs we no longer know.
        center.removeAllPendingNotificationRequests()
        center.removeDeliveredNotifications(withIdentifiers: scheduledIDs)
        scheduledIDs.removeAll()
    }

    /// Used by the Siri shortcut and notification actions, which have no plan
    /// at hand. The next app activation reschedules the full day.
    func scheduleResumeIfPaused(settings: AppSettings) {
        guard settings.notificationsEnabled,
              let until = settings.notificationsPausedUntil, until > Date() else { return }
        scheduleResume(at: until, settings: settings)
    }

    private func scheduleResume(at date: Date, settings: AppSettings) {
        let c = UNMutableNotificationContent()
        c.title = "Lembretes reativados"
        c.body = "Sua pausa terminou. Vamos retomar o plano de hoje."
        c.sound = settings.soundEnabled ? premiumSound : nil
        c.interruptionLevel = .timeSensitive
        c.categoryIdentifier = NotificationActionHandler.categoryIdentifier
        schedule(id: "\(prefix)resume", at: date, content: c)
    }

    private func schedule(id: String, at date: Date, content: UNMutableNotificationContent, notBefore: Date? = nil) {
        let fireDate = adjustedForQuietHours(date)
        let floor = max(Date(), notBefore ?? Date())
        guard fireDate > floor else { return }
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        scheduledIDs.append(id)
    }

    /// Reminders that fall inside the quiet window move to the end of it.
    private func adjustedForQuietHours(_ date: Date) -> Date {
        guard quietEnabled else { return date }
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let inside: Bool
        if quietStartHour <= quietEndHour {
            inside = hour >= quietStartHour && hour < quietEndHour
        } else {
            inside = hour >= quietStartHour || hour < quietEndHour
        }
        guard inside else { return date }

        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = quietEndHour
        components.minute = 0
        components.second = 0
        var target = calendar.date(from: components) ?? date
        if target <= date {
            target = calendar.date(byAdding: .day, value: 1, to: target) ?? date
        }
        return target
    }
}
