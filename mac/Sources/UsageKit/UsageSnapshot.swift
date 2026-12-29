import Foundation

/// What other apps can read about the quotas, in the same format as the dashboard's JSON.
public struct UsageSnapshot: Encodable, Sendable {
    public static let file = URL.applicationSupportDirectory.appending(path: "Cuota/usage.json")

    let fetchedAt: Date
    let suggestion: SuggestedProvider?
    let providers: [ProviderUsage]

    struct SuggestedProvider: Encodable {
        let id: String
        let remainingPercent: Double
        let resetsAt: Date
    }

    struct ProviderUsage: Encodable {
        let id: String
        let name: String
        let url: URL
        let limits: [Limit]
        let freeResets: FreeResets?
        let error: String?
    }

    struct Limit: Encodable {
        let label: String
        let general: Bool
        /// The one that best sums up the subscription.
        let key: Bool
        let usedPercent: Double
        let windowMinutes: Double?
        let resetsAt: Date?
    }

    public init(usages: [Provider: Usage], errors: [Provider: String], fetchedAt: Date) {
        self.fetchedAt = fetchedAt
        suggestion = Suggestion.best(in: usages, now: fetchedAt).map {
            SuggestedProvider(id: $0.provider.snapshotID, remainingPercent: $0.remainingPercent, resetsAt: $0.resetsAt)
        }
        providers = Provider.allCases.map { provider in
            let usage = usages[provider]
            return ProviderUsage(
                id: provider.snapshotID, name: provider.name, url: provider.usagePage,
                limits: (usage?.limits ?? []).map {
                    Limit(
                        label: $0.label, general: $0.isGeneral, key: $0 == usage?.keyLimit,
                        usedPercent: $0.usedPercent, windowMinutes: $0.window.map { $0 / 60 }, resetsAt: $0.resetsAt
                    )
                },
                freeResets: usage?.freeResets, error: errors[provider]
            )
        }
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public func write(to file: URL = Self.file) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try json().write(to: file, options: .atomic)
    }
}

private extension Provider {
    var snapshotID: String { rawValue.lowercased() }
}
