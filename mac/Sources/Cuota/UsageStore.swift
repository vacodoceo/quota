import Foundation
import Observation
import UsageKit

@MainActor
@Observable
final class UsageStore {
    enum ClaudeResets {
        case off
        case unread
        case asking
        case known(FreeResets)
        case failed(String)
    }

    private static let refreshInterval: TimeInterval = 5 * 60
    private static let staleAfter: TimeInterval = 60
    /// Claude Code rewrites its session often and macOS may ask for permission again each time.
    private static let claudeResetsInterval: TimeInterval = 12 * 3600

    private(set) var usages: [Provider: Usage]
    private(set) var errors: [Provider: String]
    private(set) var claudeResets: ClaudeResets
    private(set) var updatedAt: Date?
    private(set) var isRefreshing = false

    var readsClaudeResets: Bool {
        didSet {
            Preferences.readsClaudeResets = readsClaudeResets
            claudeResets = readsClaudeResets ? .unread : .off
            claudeResetsReadAt = nil
            if readsClaudeResets { Task { await refreshClaudeResets() } }
        }
    }

    @ObservationIgnored var onAlerts: ([QuotaAlert]) -> Void = { _ in }
    @ObservationIgnored private var claudeResetsReadAt: Date?
    @ObservationIgnored private var lastSeen = Preferences.lastSeen

    init(
        usages: [Provider: Usage] = [:],
        errors: [Provider: String] = [:],
        claudeResets: ClaudeResets? = nil,
        updatedAt: Date? = nil
    ) {
        self.usages = usages
        self.errors = errors
        self.updatedAt = updatedAt
        readsClaudeResets = Preferences.readsClaudeResets
        self.claudeResets = claudeResets ?? (Preferences.readsClaudeResets ? .unread : .off)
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

    /// Claude's saved resets are only read from here, so macOS never asks for permission out of the blue.
    func panelOpened() async {
        if let updatedAt, Date.now.timeIntervalSince(updatedAt) > Self.staleAfter {
            Task { await refresh() }
        }
        if claudeResetsReadAt.map({ Date.now.timeIntervalSince($0) > Self.claudeResetsInterval }) ?? true {
            await refreshClaudeResets()
        }
    }

    func refreshAll() async {
        async let usage: Void = refresh()
        async let resets: Void = refreshClaudeResets()
        _ = await (usage, resets)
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
        updatedAt = .now
        Preferences.lastSeen = lastSeen
        if !alerts.isEmpty { onAlerts(alerts) }
    }

    private func refreshClaudeResets() async {
        guard readsClaudeResets else { return }
        if case .asking = claudeResets { return }
        claudeResets = .asking
        claudeResetsReadAt = .now
        do {
            claudeResets = .known(try await ClaudeFreeResets.read())
        } catch is ClaudeFreeResets.AccessDenied {
            readsClaudeResets = false
        } catch {
            claudeResets = .failed(error.localizedDescription)
        }
    }

    private var untilNextRefresh: TimeInterval {
        let nextReset = usages.values.flatMap(\.limits).compactMap(\.resetsAt).filter { $0 > .now }.min()
        guard let nextReset else { return Self.refreshInterval }
        return min(Self.refreshInterval, nextReset.timeIntervalSinceNow + 10)
    }
}
