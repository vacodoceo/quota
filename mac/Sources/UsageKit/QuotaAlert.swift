import Foundation

public enum QuotaAlert: Equatable, Sendable {
    case low(Provider, UsageLimit)
    case renewed(Provider, UsageLimit)

    private static let lowThresholds: [Double] = [20, 5]
    /// Small drops in usage are rounding, not a renewed quota.
    private static let minimumRefill: Double = 5

    public static func changes(from old: Usage, to new: Usage, provider: Provider) -> [QuotaAlert] {
        new.limits.filter(\.isGeneral).compactMap { limit in
            guard let previous = old.limits.first(where: { $0.isGeneral && $0.label == limit.label }) else { return nil }
            let (before, after) = (previous.remainingPercent, limit.remainingPercent)

            if lowThresholds.contains(where: { before > $0 && after <= $0 }) { return .low(provider, limit) }

            // Sessions renew all day long, so they are only news when they were running out.
            let isSession = (limit.window ?? 0) < 86400
            if after - before >= minimumRefill, !isSession || before <= 50 { return .renewed(provider, limit) }
            return nil
        }
    }
}
