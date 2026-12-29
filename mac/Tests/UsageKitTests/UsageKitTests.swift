import Foundation
import Testing
@testable import UsageKit

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private let now = date("2026-12-29T14:00:00Z")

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

@Test func failsWhenClaudePrintsNoLimits() {
    #expect(throws: UsageError.self) { try ClaudeUsage.parse("You are using an API key", now: now) }
}

@Test(arguments: [
    ("Jan 2 at 5am (America/Santiago)", "2027-01-02T08:00:00Z"),
    ("3:59pm (America/Santiago)", "2026-12-29T18:59:00Z"),
    ("5am (America/Santiago)", "2026-12-30T08:00:00Z"),
    ("12am (UTC)", "2026-12-30T00:00:00Z"),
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
}

@Test(arguments: [
    // (window hours, remaining before, remaining after, expected alert)
    (168.0, 25.0, 19.0, "low"),
    (168.0, 19.0, 18.0, nil),
    (168.0, 6.0, 4.0, "low"),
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
    let kinds = QuotaAlert.changes(from: usage(before), to: usage(after), provider: .claude).map { alert in
        switch alert {
        case .low: "low"
        case .renewed: "renewed"
        }
    }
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

@Test func snapshotSharesUsageAndErrors() throws {
    let reset = date("2026-12-30T08:00:00Z")
    let usage = Usage(limits: [
        UsageLimit(label: "Límite de 5 horas", isGeneral: true, usedPercent: 28, window: 5 * 3600, resetsAt: date("2026-12-29T18:00:00Z")),
        UsageLimit(label: "Límite semanal", isGeneral: true, usedPercent: 30, window: 168 * 3600, resetsAt: reset),
    ], freeResets: nil)
    let data = try UsageSnapshot(usages: [.claude: usage], errors: [.chatGPT: "Sin sesión"], fetchedAt: now).json()
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let providers = try #require(json["providers"] as? [[String: Any]])
    let limits = try #require(providers[0]["limits"] as? [[String: Any]])

    #expect(json["fetchedAt"] as? String == "2026-12-29T14:00:00Z")
    #expect((json["suggestion"] as? [String: Any])?["id"] as? String == "claude")
    #expect(providers.map { $0["id"] as? String } == ["claude", "chatgpt"])
    #expect(limits.map { $0["key"] as? Bool } == [false, true])
    #expect(limits[1]["windowMinutes"] as? Double == 10080)
    #expect(limits[1]["resetsAt"] as? String == "2026-12-30T08:00:00Z")
    #expect(providers[1]["error"] as? String == "Sin sesión")
}
