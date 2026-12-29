import Foundation
import UsageKit

enum Preferences {
    private static var defaults: UserDefaults { .standard }

    static var readsClaudeResets: Bool {
        get { defaults.object(forKey: "readsClaudeResets") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "readsClaudeResets") }
    }

    static var sendsAlerts: Bool {
        get { defaults.object(forKey: "sendsAlerts") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "sendsAlerts") }
    }

    /// Survives restarts so a quota renewed while the app was closed still gets its alert.
    static var lastSeen: [String: Usage] {
        get {
            defaults.data(forKey: "lastSeen").flatMap { try? JSONDecoder().decode([String: Usage].self, from: $0) } ?? [:]
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "lastSeen") }
    }
}
