import Foundation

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
            throw UsageError(message: "Codex se cerró antes de responder. Prueba actualizando la CLI.")
        }
        if let error = envelope.error { throw UsageError(message: "Codex: \(error.message)") }
        guard let response = try? JSONDecoder().decode(Response.self, from: Data(last.utf8)) else {
            throw UsageError(message: "No entendí la respuesta de Codex. Quizás cambió con una actualización.")
        }
        return usage(from: response.result)
    }

    static func usage(from response: RateLimits) -> Usage {
        let general = response.rateLimits
        let others = (response.rateLimitsByLimitId ?? [:])
            .filter { $0.key != general.limitId }
            .sorted { $0.key < $1.key }
            .map(\.value)

        let limits = ([general] + others).enumerated().flatMap { index, bucket in
            [bucket.primary, bucket.secondary].compactMap { $0 }.map { window in
                let label = label(forMinutes: window.windowDurationMins)
                let name = bucket.limitName ?? bucket.limitId ?? "Otro"
                return UsageLimit(
                    label: index == 0 ? label : "\(label) · \(name)",
                    isGeneral: index == 0,
                    usedPercent: window.usedPercent,
                    window: window.windowDurationMins.map { TimeInterval($0 * 60) },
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

    private static func label(forMinutes minutes: Int?) -> String {
        switch minutes {
        case nil: "Límite"
        case 10080: "Semana"
        case let minutes? where minutes < 1440: "Sesión"
        case let minutes?: "\(minutes / 1440) días"
        }
    }
}
