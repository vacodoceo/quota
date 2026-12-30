import Foundation
import Testing
@testable import UsageKit

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private let now = date("2026-12-29T14:00:00Z")

@Test func showsOnlyTheProvidersInUse() {
    #expect(Provider.inUse(choices: [:], missingTools: []) == [.claude, .chatGPT])
    #expect(Provider.inUse(choices: [:], missingTools: [.chatGPT]) == [.claude])
    #expect(Provider.inUse(choices: [:], missingTools: [.claude, .chatGPT]) == [.claude, .chatGPT])
    #expect(Provider.inUse(choices: [.claude: false], missingTools: []) == [.chatGPT])
    #expect(Provider.inUse(choices: [.chatGPT: true], missingTools: [.chatGPT]) == [.claude, .chatGPT])
    #expect(Provider.inUse(choices: [.claude: false], missingTools: [.chatGPT]) == [.chatGPT])
}

@Test func parsesClaudeLimits() throws {
    let text = """
    You are currently using your subscription to power your Claude Code usage

    Current session: 28% used · resets Dec 29 at 3pm (America/Santiago)
    Current week (all models): 30% used · resets Dec 30 at 5am (America/Santiago)
    Current week (Fable): 1% used · resets Dec 30 at 5am (America/Santiago)

      71%  Start fresh when you switch tasks · run /clear
    """
    let limits = try ClaudeUsage.parse(text, now: now).limits

    #expect(limits.map(\.label) == ["Límite de 5 horas", "Límite semanal", "Fable semanal"])
    #expect(limits.map(\.isGeneral) == [true, true, false])
    #expect(limits.map(\.remainingPercent) == [72, 70, 99])
    #expect(limits.map(\.resetsAt) == [
        date("2026-12-29T18:00:00Z"), date("2026-12-30T08:00:00Z"), date("2026-12-30T08:00:00Z"),
    ])
}

@Test func parsesClaudeLimitsWithTheirProgress() throws {
    let text = """
    Warning: this sign-in ends between 2027-01-02 and 2027-01-05 (in 3 days at the earliest).
    You are currently using your subscription to power your Claude Code usage

    Current session: 1% used · 1h 56m of 5h · resets Dec 30 at 7:40pm (America/Santiago)
    Current week (all models): 2% used · day 1 of 7 · resets Jan 5, 2027 at 7pm (America/Santiago) · something new
    Current week (Fable): 0% used · day 1 of 7
    """
    let usage = try ClaudeUsage.parse(text, now: now)

    #expect(usage.limits.map(\.remainingPercent) == [99, 98, 100])
    #expect(usage.limits.map(\.resetsAt) == [date("2026-12-30T22:40:00Z"), date("2027-01-05T22:00:00Z"), nil])
    #expect(usage.keyLimit?.label == "Límite semanal")
}

@Test func failsWhenClaudePrintsNoLimits() {
    #expect(throws: SignedOutError.self) { try ClaudeUsage.parse("Estimated cost:        $0.0000\nTotal duration (API):  0s", now: now) }
    #expect(throws: BusyProviderError.self) {
        try ClaudeUsage.parse("You are currently using your subscription to power your Claude Code usage", now: now)
    }
    #expect(throws: BusyProviderError.self) {
        try ClaudeUsage.parse("You are currently using your overages to power your Claude Code usage.", now: now)
    }
}

@Test(arguments: [
    "",
    "Something else",
    "Current session: 3% left",
    "Session limit 3%\nCurrent week (Fable): 0% used · resets Jan 5, 2027 at 7pm (America/Santiago)",
    "Current session: 3 % used\nCurrent week (all models): 2% used",
])
func noticesClaudeAnswersItCannotRead(text: String) {
    #expect(throws: UnexpectedAnswerError.self) { try ClaudeUsage.parse(text, now: now) }
}

@Test func ignoresNewClaudeLinesNextToTheGeneralLimits() throws {
    let text = """
    Current session: 3% used
    Current week (all models): 2% used
    Extra credits: 5% spent

    What's contributing to your usage?
      71%  Start fresh when you switch tasks · run /clear
    """
    #expect(try ClaudeUsage.parse(text, now: now).limits.count == 2)
}

@Test(arguments: [
    ("Jan 2 at 5am (America/Santiago)", "2027-01-02T08:00:00Z"),
    ("3:59pm (America/Santiago)", "2026-12-29T18:59:00Z"),
    ("5am (America/Santiago)", "2026-12-30T08:00:00Z"),
    ("12am (UTC)", "2026-12-30T00:00:00Z"),
    ("Jan 6, 2027 at 5am (America/Santiago)", "2027-01-06T08:00:00Z"),
])
func parsesClaudeResets(text: String, expected: String) {
    #expect(ClaudeUsage.parseReset(text, now: now) == date(expected))
}

@Test func parsesCodexWindowsAndFreeResets() throws {
    let json = """
    {
      "rateLimits": {
        "limitId": "codex",
        "limitName": null,
        "primary": {"usedPercent": 12, "windowDurationMins": 300, "resetsAt": 1798560000},
        "secondary": {"usedPercent": 40, "windowDurationMins": 10080, "resetsAt": 1799119752}
      },
      "rateLimitsByLimitId": {
        "codex": {"limitId": "codex", "limitName": null, "primary": null, "secondary": null},
        "other": {
          "limitId": "other",
          "limitName": "Otro",
          "primary": {"usedPercent": 5, "windowDurationMins": 10080, "resetsAt": null},
          "secondary": null
        }
      },
      "rateLimitResetCredits": {
        "availableCount": 2,
        "credits": [
          {"status": "available", "expiresAt": 1799500000},
          {"status": "available", "expiresAt": 1799200000},
          {"status": "redeemed", "expiresAt": 1799000000}
        ]
      }
    }
    """
    let usage = CodexUsage.usage(from: try JSONDecoder().decode(CodexUsage.RateLimits.self, from: Data(json.utf8)))

    #expect(usage.limits.map(\.label) == ["Límite de 5 horas", "Límite semanal", "Otro semanal"])
    #expect(usage.limits.map(\.isGeneral) == [true, true, false])
    #expect(usage.freeResets == FreeResets(available: 2, nextExpiresAt: Date(timeIntervalSince1970: 1_799_200_000)))
}

@Test func suggestsTheQuotaThatWouldBeLostFirst() {
    func limit(_ label: String, used: Double, hours: Double, resetsAt: String) -> UsageLimit {
        UsageLimit(label: label, isGeneral: true, usedPercent: used, window: hours * 3600, resetsAt: date(resetsAt))
    }
    let chatGPT = Usage(limits: [limit("Semana", used: 0, hours: 168, resetsAt: "2027-01-04T14:00:00Z")], freeResets: nil)
    let week = limit("Semana", used: 28, hours: 168, resetsAt: "2026-12-30T14:00:00Z")
    let exhausted = limit("Sesión", used: 100, hours: 5, resetsAt: "2026-12-29T16:00:00Z")

    let claude = Usage(limits: [week], freeResets: nil)
    #expect(Suggestion.best(in: [.chatGPT: chatGPT, .claude: claude], now: now)?.provider == .claude)

    let blockedClaude = Usage(limits: [exhausted, week], freeResets: nil)
    #expect(Suggestion.best(in: [.chatGPT: chatGPT, .claude: blockedClaude], now: now)?.provider == .chatGPT)
    #expect(Suggestion.best(in: [:], now: now) == nil)

    let similar = Usage(limits: [limit("Semana", used: 2, hours: 168, resetsAt: "2027-01-04T20:00:00Z")], freeResets: nil)
    #expect(Suggestion.best(in: [.chatGPT: chatGPT, .claude: similar], now: now) == nil)
    #expect(Suggestion.best(in: [.claude: similar], now: now)?.provider == .claude)

    let undated = Usage(limits: [UsageLimit(label: "Semana", isGeneral: true, usedPercent: 2, window: 168 * 3600, resetsAt: nil)], freeResets: nil)
    #expect(Suggestion.best(in: [.chatGPT: chatGPT, .claude: undated], now: now) == nil)
}

@Test(arguments: [
    // (window hours, remaining before, remaining after, expected alert)
    (168.0, 25.0, 20.0, "low"),
    (168.0, 19.0, 18.0, nil),
    (168.0, 6.0, 4.0, nil),
    (168.0, 1.0, 0.0, "exhausted"),
    (168.0, 25.0, 0.0, "exhausted"),
    (168.0, 0.0, 0.0, nil),
    (168.0, 30.0, 100.0, "renewed"),
    (168.0, 97.0, 98.0, nil),
    (5.0, 30.0, 100.0, "renewed"),
    (5.0, 80.0, 100.0, nil),
] as [(Double, Double, Double, String?)])
func alertsWhenQuotaRunsLowOrRenews(hours: Double, before: Double, after: Double, expected: String?) {
    func usage(_ remaining: Double) -> Usage {
        let limit = UsageLimit(
            label: "Cuota", isGeneral: true, usedPercent: 100 - remaining, window: hours * 3600, resetsAt: nil
        )
        return Usage(limits: [limit], freeResets: nil)
    }
    let kinds = QuotaAlert.changes(from: usage(before), to: usage(after), provider: .claude).map(\.kind.rawValue)
    #expect(kinds == [expected].compactMap { $0 })
}

@Test func summarizesWithTheLongestLimitUnlessAShorterOneIsAboutToBlock() {
    func usage(session: Double) -> Usage {
        Usage(limits: [
            UsageLimit(label: "5 horas", isGeneral: true, usedPercent: 100 - session, window: 5 * 3600, resetsAt: nil),
            UsageLimit(label: "Semana", isGeneral: true, usedPercent: 30, window: 7 * 86400, resetsAt: nil),
        ], freeResets: nil)
    }
    #expect(usage(session: 50).keyLimit?.label == "Semana")
    #expect(usage(session: 10).keyLimit?.label == "5 horas")
}

@Test func picksADifferentOptionEachDay() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let picks = (0..<60).map { DailyPick.index(on: now.addingTimeInterval(Double($0) * 86400), count: 5, calendar: calendar) }

    #expect(Set(picks) == [0, 1, 2, 3, 4])
    #expect(zip(picks, picks.dropFirst()).allSatisfy { $0 != $1 })
    #expect(DailyPick.index(on: now.addingTimeInterval(9 * 3600), count: 5, calendar: calendar) == picks[0])
}

@Test func codexFailuresSayWhatToDo() {
    let signedOut = [
        "codex account authentication required to read rate limits",
        "failed to fetch codex rate limits: GET https://chatgpt.com/backend-api/wham/usage failed: 401 Unauthorized; content-type=text/plain; body={\n \"error\": {\n \"message\": \"Could not parse your authentication token. Please try signing in again.\"}}",
    ]
    for message in signedOut { #expect(CodexUsage.failure(message) is SignedOutError) }
    #expect(CodexUsage.failure("GET https://chatgpt.com failed: 429 Too Many Requests") is BusyProviderError)
    #expect(CodexUsage.failure("Invalid request: unknown variant `account/rateLimits/read`, expected one of `initialize`") is UnexpectedAnswerError)
    for message in ["error sending request for url (https://chatgpt.com)", "GET https://chatgpt.com failed: 503 Service Unavailable; body={}"] {
        let error = CodexUsage.failure(message)
        #expect(error is UsageError)
        #expect(!error.localizedDescription.contains("http"))
    }
}

@Test func summarizesAccountsWithOnlyModelLimits() throws {
    let text = """
    You are currently using your subscription to power your Claude Code usage

    Current week (Fable): 40% used · resets Jan 3, 2027 at 1pm (America/Santiago)
    """
    let usage = try ClaudeUsage.parse(text, now: now)
    #expect(usage.keyLimit?.label == "Fable semanal")
    #expect(usage.tightestLimit == nil)
    #expect(Suggestion.best(in: [.claude: usage], now: now) == nil)
}

@Test(arguments: Provider.allCases)
func scriptsAreValidShell(provider: Provider) async throws {
    let install = await provider.installScript()
    let scripts = [install, await provider.loginScript(), await provider.updateScript()]
    for script in scripts {
        #expect(script.hasPrefix("#!/bin/sh\n"))
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-n", "-c", script]
        try shell.run()
        shell.waitUntilExit()
        #expect(shell.terminationStatus == 0)
    }
    // The installer has to see the user's own PATH, or it won't add the CLI to it.
    let installer = try #require(install.range(of: "install.sh"))
    let path = try #require(install.range(of: "export PATH"))
    #expect(installer.lowerBound < path.lowerBound)
}
