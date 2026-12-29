import AppKit
import Observation
import OSLog
import UsageKit
import UserNotifications

@MainActor
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    enum Permission { case unknown, notAsked, blocked, allowed }

    private(set) var permission = Permission.unknown
    /// The user is on their way to allow them, either in the system's question or in System Settings.
    private(set) var isWaiting = false

    var needsPermission: Bool { permission == .notAsked || permission == .blocked }

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private let logger = Logger(subsystem: "com.vernercodoceo.quota", category: "notifications")
    @ObservationIgnored private var waiting: Task<Void, Never>?

    func start() {
        center.delegate = self
        Task { await checkPermission() }
    }

    func checkPermission() async {
        permission = switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .blocked
        default: .allowed
        }
    }

    /// macOS only asks once. After a "no", the only way back is System Settings.
    func askPermission() {
        waiting?.cancel()
        isWaiting = true
        let wasBlocked = permission == .blocked
        if wasBlocked { openSystemSettings() }
        waiting = Task {
            if wasBlocked { await waitForSystemSettings() } else { await askSystem() }
            guard !Task.isCancelled else { return }
            isWaiting = false
            if permission == .allowed { sendWelcome() }
        }
    }

    private func askSystem() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Notifications unavailable: \(error.localizedDescription, privacy: .public)")
        }
        await checkPermission()
    }

    /// Nothing tells the app when the setting changes.
    private func waitForSystemSettings() async {
        let deadline = Date.now + 3 * 60
        while permission != .allowed, .now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            await checkPermission()
        }
    }

    private func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func sendWelcome() {
        send(title: "Avisos activados", body: "Así te va a avisar Quota cuando cambie tu cuota.")
    }

    func send(_ alerts: [QuotaAlert], usages: [Provider: Usage]) {
        for alert in alerts where Preferences.sends(alert.kind) {
            let (title, body) = Copy.notification(for: alert, usages: usages, now: .now)
            send(title: title, body: body)
        }
    }

    private func send(title: String, body: String) {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.sound) = (title, body, .default)
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
