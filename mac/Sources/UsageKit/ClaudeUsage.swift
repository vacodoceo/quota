import Foundation

enum ClaudeUsage {
    private struct Output: Decodable {
        let result: String?
    }

    static func read() async throws -> Usage {
        let lines = try await CommandLineTool.run(
            "claude",
            ["-p", "/usage", "--output-format", "json", "--no-session-persistence", "--strict-mcp-config"]
        )
        let output = try? JSONDecoder().decode(Output.self, from: Data(lines.joined(separator: "\n").utf8))
        return try parse(output?.result ?? "", now: .now)
    }

    static func parse(_ text: String, now: Date) throws -> Usage {
        // Some versions add how far the window is: "1% used · 1h 56m of 5h · resets …".
        let pattern = /Current (session|week)(?: \((.+?)\))?: (\d+(?:\.\d+)?)% used(?:.* · resets ([^·]+?))?(?: · .+)?/

        // What follows are tips, with percentages of their own.
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .prefix { !$0.hasPrefix("What's contributing") }
        var unread: [String] = []
        let limits = lines.compactMap { line -> UsageLimit? in
            guard let match = line.wholeMatch(of: pattern), let usedPercent = Double(match.3) else {
                if line.contains("%") { unread.append(line) }
                return nil
            }

            let isSession = match.1 == "session"
            let window: TimeInterval = isSession ? 5 * 3600 : 7 * 86400
            let model = match.2.flatMap { $0 == "all models" ? nil : String($0) }
            return UsageLimit(
                label: UsageLimit.label(for: window, model: model),
                isGeneral: model == nil,
                usedPercent: usedPercent,
                window: window,
                resetsAt: match.4.flatMap { parseReset(String($0), now: now) }
            )
        }
        // Missing a general limit would show the wrong quota. Anything else new can wait.
        let missesGeneral = unread.contains { $0.hasPrefix("Current session") || $0.hasPrefix("Current week (all models)") }
        if missesGeneral || (!unread.isEmpty && !limits.contains(where: \.isGeneral)) { throw UnexpectedAnswerError() }
        guard !limits.isEmpty else {
            // The CLI leaves the limits out, without an error, when Anthropic rejects the request for asking too often.
            if text.contains("using your subscription") || text.contains("using your overages") { throw BusyProviderError() }
            // Without a subscription it sums up what the session cost.
            throw text.contains("cost:") ? SignedOutError() : UnexpectedAnswerError()
        }
        return Usage(limits: limits, freeResets: nil)
    }

    /// The CLI prints the year only when it isn't the current one ("Dec 29 at 3pm", "Jan 6, 2027 at 5am") and, sometimes,
    /// no date at all ("3pm").
    static func parseReset(_ text: String, now: Date) -> Date? {
        let pattern = /(?:([A-Z][a-z]{2}) (\d{1,2})(?:, (\d{4}))?(?:,? at|,) )?(\d{1,2})(?::(\d{2}))?(am|pm) \((.+)\)/
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

        guard let match = text.wholeMatch(of: pattern),
              let hour = Int(match.4),
              let timeZone = TimeZone(identifier: String(match.7))
        else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = hour % 12 + (match.6 == "pm" ? 12 : 0)
        components.minute = match.5.flatMap { Int($0) } ?? 0

        if let monthName = match.1, let day = match.2.flatMap({ Int($0) }) {
            guard let month = months.firstIndex(of: String(monthName)) else { return nil }
            components.month = month + 1
            components.day = day
            if let year = match.3.flatMap({ Int($0) }) {
                components.year = year
                return calendar.date(from: components)
            }
            guard let date = calendar.date(from: components) else { return nil }
            return date >= now.addingTimeInterval(-86400) ? date : calendar.date(byAdding: .year, value: 1, to: date)
        }
        guard let date = calendar.date(from: components) else { return nil }
        return date >= now ? date : calendar.date(byAdding: .day, value: 1, to: date)
    }
}
