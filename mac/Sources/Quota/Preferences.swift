import Foundation
import UsageKit

enum Preferences {
    static let buddyKey = "buddy"
    static let showsPetsKey = "showsPets"
    static let hidesAlertsNoticeKey = "hidesAlertsNotice"

    private static var defaults: UserDefaults { .standard }

    static var showsPets: Bool {
        get { defaults.bool(forKey: showsPetsKey) }
        set { defaults.set(newValue, forKey: showsPetsKey) }
    }

    static var petsPlace: PetsPlace {
        get { decode("petsPlace") ?? PetsPlace(x: 1, y: 0.08, screen: nil) }
        set { encode(newValue, "petsPlace") }
    }

    static func alertKey(_ kind: QuotaAlert.Kind) -> String { "alert.\(kind.rawValue)" }

    static func sends(_ kind: QuotaAlert.Kind) -> Bool {
        defaults.object(forKey: alertKey(kind)) as? Bool ?? true
    }

    static func toggle(_ kind: QuotaAlert.Kind) { defaults.set(!sends(kind), forKey: alertKey(kind)) }

    static var didSetOpenAtLogin: Bool {
        get { defaults.bool(forKey: "didSetOpenAtLogin") }
        set { defaults.set(newValue, forKey: "didSetOpenAtLogin") }
    }

    /// Only for new installs: whoever had Quota before already knows it. Survives restarts until it is closed.
    static var needsWelcome: Bool {
        get { defaults.object(forKey: "needsWelcome") as? Bool ?? !didSetOpenAtLogin }
        set { defaults.set(newValue, forKey: "needsWelcome") }
    }

    /// Survives restarts so a quota renewed while the app was closed still gets its alert.
    static var lastSeen: [String: Usage] {
        get { decode("lastSeen") ?? [:] }
        set { encode(newValue, "lastSeen") }
    }

    static var readAt: [String: Date] {
        get { decode("readAt") ?? [:] }
        set { encode(newValue, "readAt") }
    }

    /// Whether to show each provider, once the user picks. See `Provider.inUse`.
    static var providerChoices: [String: Bool] {
        get { decode("providerChoices") ?? [:] }
        set { encode(newValue, "providerChoices") }
    }

    /// Remembered so the app opens showing only the providers in use.
    static var missingTools: [String] {
        get { decode("missingTools") ?? [] }
        set { encode(newValue, "missingTools") }
    }

    private static func decode<Value: Decodable>(_ key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func encode(_ value: (some Encodable)?, _ key: String) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
