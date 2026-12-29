import OSLog
import UsageKit
import UserNotifications

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "com.vernercodoceo.quota", category: "notifications")

    func start() {
        center.delegate = self
        Task {
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                logger.notice("Notifications allowed: \(granted)")
            } catch {
                logger.error("Notifications unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func send(_ alerts: [QuotaAlert], usages: [Provider: Usage]) {
        guard Preferences.sendsAlerts else { return }
        for alert in alerts {
            let content = UNMutableNotificationContent()
            (content.title, content.body) = Copy.notification(for: alert, usages: usages, now: .now)
            content.sound = .default
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
