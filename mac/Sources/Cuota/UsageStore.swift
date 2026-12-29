import Foundation
import Observation
import UsageKit

@MainActor
@Observable
final class UsageStore {
    private static let refreshInterval: Duration = .seconds(5 * 60)
    private static let staleAfter: TimeInterval = 60

    private(set) var usages: [Provider: Usage]
    private(set) var errors: [Provider: String]
    private(set) var updatedAt: Date?
    private(set) var isRefreshing = false

    init(usages: [Provider: Usage] = [:], errors: [Provider: String] = [:], updatedAt: Date? = nil) {
        self.usages = usages
        self.errors = errors
        self.updatedAt = updatedAt
    }

    var suggestion: Suggestion? { Suggestion.best(in: usages, now: .now) }

    func startPolling() {
        Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: Self.refreshInterval)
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
                    usages[provider] = usage
                    errors[provider] = nil
                case .failure(let error):
                    errors[provider] = error.localizedDescription
                }
            }
        }
        updatedAt = .now
    }
}
