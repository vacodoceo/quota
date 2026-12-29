import Foundation
import Observation
import UsageKit

@MainActor
@Observable
final class UsageStore {
    private static let refreshInterval: TimeInterval = 5 * 60
    private static let staleAfter: TimeInterval = 60
    private(set) var usages: [Provider: Usage]
    private(set) var errors: [Provider: String]
    private(set) var updatedAt: Date?
    private(set) var isRefreshing = false

    @ObservationIgnored var onAlerts: ([QuotaAlert]) -> Void = { _ in }
    @ObservationIgnored private var lastSeen = Preferences.lastSeen

    init(
        usages: [Provider: Usage] = [:],
        errors: [Provider: String] = [:],
        updatedAt: Date? = nil
    ) {
        self.usages = usages
        self.errors = errors
        self.updatedAt = updatedAt
    }

    var suggestion: Suggestion? { Suggestion.best(in: usages, now: .now) }

    func startPolling() {
        Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(untilNextRefresh))
            }
        }
    }

    func refreshIfStale() async {
        guard let updatedAt, Date.now.timeIntervalSince(updatedAt) > Self.staleAfter else { return }
        await refresh()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var alerts: [QuotaAlert] = []
        await withTaskGroup(of: (Provider, Result<Usage, any Error>).self) { group in
            for provider in Provider.allCases {
                group.addTask {
                    do {
                        return (provider, .success(try await provider.readUsage()))
                    } catch {
                        return (provider, .failure(error))
                    }
                }
            }
            for await (provider, result) in group {
                switch result {
                case .success(let usage):
                    if let old = lastSeen[provider.rawValue] {
                        alerts += QuotaAlert.changes(from: old, to: usage, provider: provider)
                    }
                    lastSeen[provider.rawValue] = usage
                    usages[provider] = usage
                    errors[provider] = nil
                case .failure(let error):
                    errors[provider] = error.localizedDescription
                }
            }
        }
        let now = Date.now
        updatedAt = now
        Preferences.lastSeen = lastSeen
        try? UsageSnapshot(usages: usages, errors: errors, fetchedAt: now).write()
        if !alerts.isEmpty { onAlerts(alerts) }
    }

    private var untilNextRefresh: TimeInterval {
        let nextReset = usages.values.flatMap(\.limits).compactMap(\.resetsAt).filter { $0 > .now }.min()
        guard let nextReset else { return Self.refreshInterval }
        return min(Self.refreshInterval, nextReset.timeIntervalSinceNow + 10)
    }
}
