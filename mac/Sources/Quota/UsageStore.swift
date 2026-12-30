import Foundation
import Observation
import UsageKit

enum ReadProblem: Equatable {
    case missingTool, signedOut, busy
    /// The CLI and Quota don't understand each other.
    case unexpected
    case failed(String)

    init(_ error: any Error) {
        self = switch error {
        case is MissingToolError: .missingTool
        case is SignedOutError: .signedOut
        case is BusyProviderError: .busy
        case is UnexpectedAnswerError: .unexpected
        default: .failed(error.localizedDescription)
        }
    }
}

@MainActor
@Observable
final class UsageStore {
    private static let refreshInterval: TimeInterval = 10 * 60
    private static let staleAfter: TimeInterval = 5 * 60
    /// How long to leave a provider alone after it says it is being asked too often.
    private static let busyPause: TimeInterval = 20 * 60
    private static let followsFor: TimeInterval = 10 * 60

    private(set) var usages: [Provider: Usage]
    /// Why the last read failed. The previous usage stays.
    private(set) var problems: [Provider: ReadProblem]
    private(set) var readAt: [Provider: Date]
    private(set) var updatedAt: Date?
    private(set) var isRefreshing = false
    private var choices: [Provider: Bool] = [:]
    /// The ones the user is fixing in the Terminal.
    private var followed: [Provider: Date] = [:]

    @ObservationIgnored var onAlerts: ([QuotaAlert]) -> Void = { _ in }
    @ObservationIgnored var onUnexpectedAnswer: () -> Void = {}
    @ObservationIgnored private var lastSeen = Preferences.lastSeen
    @ObservationIgnored private var pausedUntil: [Provider: Date] = [:]

    init(
        usages: [Provider: Usage] = [:],
        problems: [Provider: ReadProblem] = [:],
        readAt: [Provider: Date] = [:],
        updatedAt: Date? = nil
    ) {
        self.usages = usages
        self.problems = problems
        self.readAt = readAt
        self.updatedAt = updatedAt
    }

    var suggestion: Suggestion? { Suggestion.best(in: usages, now: .now) }

    var providers: [Provider] {
        Provider.inUse(choices: choices, missingTools: Set(problems.filter { $0.value == .missingTool }.keys))
    }

    /// The user said they don't use it.
    func isHidden(_ provider: Provider) -> Bool { choices[provider] == false }

    func isConnected(_ provider: Provider) -> Bool {
        switch problems[provider] {
        case nil: usages[provider] != nil
        case .busy: true
        case .missingTool, .signedOut, .unexpected, .failed: false
        }
    }

    /// The last one always stays.
    func toggle(_ provider: Provider) {
        let isShown = providers.contains(provider)
        guard !isShown || providers.count > 1 else { return }
        choices[provider] = !isShown
        if isShown {
            usages[provider] = nil
            problems[provider] = nil
        } else {
            usages[provider] = lastSeen[provider.rawValue]
            Task {
                while isRefreshing { try? await Task.sleep(for: .seconds(0.5)) }
                await refresh(only: [provider])
            }
        }
        Preferences.providerChoices = Dictionary(uniqueKeysWithValues: choices.map { ($0.rawValue, $1) })
    }

    func startPolling() {
        for provider in Provider.allCases {
            choices[provider] = Preferences.providerChoices[provider.rawValue]
            if Preferences.missingTools.contains(provider.rawValue) { problems[provider] = .missingTool }
            guard choices[provider] != false, problems[provider] == nil else { continue }
            usages[provider] = lastSeen[provider.rawValue]
            readAt[provider] = Preferences.readAt[provider.rawValue]
        }
        Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(untilNextRefresh))
            }
        }
    }

    func refreshIfStale() async {
        if let updatedAt, Date.now.timeIntervalSince(updatedAt) < Self.staleAfter {
            return await refreshBroken()
        }
        await refresh()
    }

    /// Whoever just fixed a problem comes back to see it gone.
    func refreshBroken() async {
        let broken = problems.filter { $0.value != .busy }.keys
        if !broken.isEmpty { await refresh(only: Set(broken)) }
    }

    func isFollowing(_ provider: Provider) -> Bool { followed[provider] != nil }

    /// Reads a provider every few seconds until it works, or until the user seems to have given up.
    func follow(_ provider: Provider) {
        let isFollowed = isFollowing(provider)
        followed[provider] = .now + Self.followsFor
        guard !isFollowed else { return }
        Task {
            while let end = followed[provider], end > .now, !isHidden(provider), !isConnected(provider) {
                try? await Task.sleep(for: retryPause)
                await refresh(only: [provider])
            }
            followed[provider] = nil
        }
    }

    /// An answer that can't be read did reach the provider, which limits how often it can be asked.
    var retryPause: Duration { .seconds(problems.values.contains(.unexpected) ? 20 : 4) }

    /// `isForced` also asks the providers that wanted a pause.
    func refresh(isForced: Bool = false, only chosen: Set<Provider>? = nil) async {
        let providers = Provider.allCases.filter {
            choices[$0] != false && (chosen?.contains($0) ?? true) && (isForced || pausedUntil[$0, default: .distantPast] <= .now)
        }
        guard !isRefreshing, !providers.isEmpty else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var alerts: [QuotaAlert] = []
        await withTaskGroup(of: (Provider, Result<Usage, any Error>).self) { group in
            for provider in providers {
                group.addTask {
                    do {
                        return (provider, .success(try await provider.readUsage()))
                    } catch {
                        return (provider, .failure(error))
                    }
                }
            }
            // Hidden while it was being read.
            for await (provider, result) in group where choices[provider] != false {
                switch result {
                case .success(let usage):
                    if let old = lastSeen[provider.rawValue] {
                        alerts += QuotaAlert.changes(from: old, to: usage, provider: provider)
                    }
                    lastSeen[provider.rawValue] = usage
                    usages[provider] = usage
                    problems[provider] = nil
                    pausedUntil[provider] = nil
                    readAt[provider] = .now
                    updatedAt = .now
                case .failure(let error):
                    let problem = ReadProblem(error)
                    if problem == .unexpected, problems[provider] != .unexpected { onUnexpectedAnswer() }
                    problems[provider] = problem
                    if problem == .missingTool { usages[provider] = nil }
                    pausedUntil[provider] = problem == .busy ? .now + Self.busyPause : nil
                }
            }
        }
        Preferences.lastSeen = lastSeen
        Preferences.missingTools = problems.filter { $0.value == .missingTool }.map(\.key.rawValue).sorted()
        Preferences.readAt = Dictionary(uniqueKeysWithValues: readAt.map { ($0.rawValue, $1) })
        if !alerts.isEmpty { onAlerts(alerts) }
    }

    private var untilNextRefresh: TimeInterval {
        let nextReset = usages.values.flatMap(\.limits).compactMap(\.resetsAt).filter { $0 > .now }.min()
        guard let nextReset else { return Self.refreshInterval }
        return min(Self.refreshInterval, nextReset.timeIntervalSinceNow + 10)
    }
}
