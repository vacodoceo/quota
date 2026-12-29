import Foundation
import UsageKit

enum Preferences {
    static let buddyKey = "buddy"

    private static var defaults: UserDefaults { .standard }

    static var sendsAlerts: Bool {
        get { defaults.object(forKey: "sendsAlerts") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "sendsAlerts") }
    }

    static var didSetOpenAtLogin: Bool {
        get { defaults.bool(forKey: "didSetOpenAtLogin") }
        set { defaults.set(newValue, forKey: "didSetOpenAtLogin") }
    }

    /// Survives restarts so a quota renewed while the app was closed still gets its alert.
    static var lastSeen: [String: Usage] {
        get { decode("lastSeen") ?? [:] }
        set { encode(newValue, "lastSeen") }
    }

    private static func decode<Value: Decodable>(_ key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func encode(_ value: (some Encodable)?, _ key: String) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
