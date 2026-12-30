import Foundation
import OSLog

enum CodexUsage {
    private struct Envelope: Decodable {
        struct Failure: Decodable { let message: String }

        let id: Int?
        let error: Failure?
    }

    private struct Response: Decodable {
        let result: RateLimits
    }

    struct RateLimits: Decodable {
        struct Window: Decodable {
            let usedPercent: Double
            let windowDurationMins: Int?
            let resetsAt: TimeInterval?
        }

        struct Bucket: Decodable {
            let limitId: String?
            let limitName: String?
            let primary: Window?
            let secondary: Window?
        }

        struct ResetCredits: Decodable {
            struct Credit: Decodable {
                let status: String
                let expiresAt: TimeInterval?
            }

            let availableCount: Int
            let credits: [Credit]?
        }

        let rateLimits: Bucket
        let rateLimitsByLimitId: [String: Bucket]?
        let rateLimitResetCredits: ResetCredits?
    }

    private static let requests = """
    {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"cuota","version":"0.1.0"}}}
    {"jsonrpc":"2.0","method":"initialized"}
    {"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}

    """

    static func read() async throws -> Usage {
        let lines = try await CommandLineTool.run("codex", ["app-server"], input: requests) { line in
            envelope(line).map { $0.id == 2 || $0.error != nil } ?? false
        }
        guard let last = lines.last, let envelope = envelope(last) else {
            throw UnexpectedAnswerError()
        }
        if let error = envelope.error { throw failure(error.message) }
        guard let response = try? JSONDecoder().decode(Response.self, from: Data(last.utf8)) else {
            throw UnexpectedAnswerError()
        }
        return usage(from: response.result)
    }

    /// Codex passes on the server's raw answer, which means nothing to whoever reads it.
    static func failure(_ message: String) -> any Error {
        Logger(subsystem: "com.vernercodoceo.quota", category: "codex").error("\(message, privacy: .public)")
        func mentions(_ signs: String...) -> Bool { signs.contains { message.localizedCaseInsensitiveContains($0) } }
        if mentions("401 Unauthorized", "authentication required", "sign in", "signing in", "log in", "logged out") { return SignedOutError() }
        // This version doesn't have the request.
        if mentions("unknown variant", "method not found") { return UnexpectedAnswerError() }
        if mentions("429 Too Many") { return BusyProviderError() }
        if mentions("error sending request") { return UsageError(message: "No hay conexión con ChatGPT. Quota lo intenta de nuevo sola.") }
        return UsageError(message: "Codex no pudo leer tu cuota. Quota lo intenta de nuevo sola.")
    }

    static func usage(from response: RateLimits) -> Usage {
        let general = response.rateLimits
        let others = (response.rateLimitsByLimitId ?? [:])
            .filter { $0.key != general.limitId }
            .sorted { $0.key < $1.key }
            .map(\.value)

        let limits = ([general] + others).enumerated().flatMap { index, bucket in
            [bucket.primary, bucket.secondary].compactMap { $0 }.map { window in
                let duration = window.windowDurationMins.map { TimeInterval($0 * 60) }
                let name = bucket.limitName ?? bucket.limitId ?? "Otro"
                return UsageLimit(
                    label: UsageLimit.label(for: duration, model: index == 0 ? nil : name),
                    isGeneral: index == 0,
                    usedPercent: window.usedPercent,
                    window: duration,
                    resetsAt: window.resetsAt.map { Date(timeIntervalSince1970: $0) }
                )
            }
        }

        let freeResets = response.rateLimitResetCredits.map { credits in
            FreeResets(
                available: credits.availableCount,
                nextExpiresAt: (credits.credits ?? [])
                    .filter { $0.status == "available" }
                    .compactMap(\.expiresAt)
                    .min()
                    .map { Date(timeIntervalSince1970: $0) }
            )
        }
        return Usage(limits: limits, freeResets: freeResets)
    }

    private static func envelope(_ line: String) -> Envelope? {
        try? JSONDecoder().decode(Envelope.self, from: Data(line.utf8))
    }
}
