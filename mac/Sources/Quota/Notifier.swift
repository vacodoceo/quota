import AppKit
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

    /// macOS only asks once. After a "no", alerts are lost until the user allows them in System Settings.
    static func isBlocked() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    static func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)").map { _ = NSWorkspace.shared.open($0) }
    }

    func send(_ alerts: [QuotaAlert], usages: [Provider: Usage]) {
        for alert in alerts where Preferences.sends(alert.kind) {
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
