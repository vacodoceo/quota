import Foundation

public struct QuotaAlert: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case low, exhausted, renewed

        public var id: Self { self }
    }

    public let kind: Kind
    public let provider: Provider
    public let limit: UsageLimit

    private static let lowThreshold: Double = 20
    /// Less than this shows as 0%.
    private static let exhaustedThreshold: Double = 0.5
    /// Small drops in usage are rounding, not a renewed quota.
    private static let minimumRefill: Double = 5

    public static func changes(from old: Usage, to new: Usage, provider: Provider) -> [QuotaAlert] {
        new.limits.filter(\.isGeneral).compactMap { limit in
            guard let previous = old.limits.first(where: { $0.isGeneral && $0.label == limit.label }) else { return nil }
            return kind(from: previous.remainingPercent, to: limit.remainingPercent, window: limit.window)
                .map { QuotaAlert(kind: $0, provider: provider, limit: limit) }
        }
    }

    private static func kind(from before: Double, to after: Double, window: TimeInterval?) -> Kind? {
        if before >= exhaustedThreshold, after < exhaustedThreshold { return .exhausted }
        if before > lowThreshold, after <= lowThreshold { return .low }

        // Sessions renew all day long, so they are only news when they were running out.
        let isSession = (window ?? 0) < 86400
        return after - before >= minimumRefill && (!isSession || before <= 50) ? .renewed : nil
    }
}
