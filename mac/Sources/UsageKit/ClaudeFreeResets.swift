import Foundation
import Security

/// Saved resets ("Reset for free" in Claude's usage page), which the CLI doesn't report.
///
/// Uses Claude Code's session for a single request to Anthropic and never stores it. macOS asks the user first.
public enum ClaudeFreeResets {
    public struct AccessDenied: Error {}

    private struct Keychain: Decodable {
        struct Session: Decodable {
            let accessToken: String
            let expiresAt: Double?
        }

        let claudeAiOauth: Session
    }

    private struct Response: Decodable {
        let cedar_ember: Grants?
    }

    struct Grants: Decodable {
        struct Grant: Decodable {
            let resets_left: Int
            let paused: Bool
            let starts_at: String?
            let ends_at: String?
        }

        let eligible: Bool
        let grants: [Grant]
    }

    public static func read() async throws -> FreeResets {
        let token = try await accessToken()

        // The query item asks the usage endpoint to include the saved resets.
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage?cedar_ember=1")!)
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("Cuota/0.1", forHTTPHeaderField: "User-Agent")

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw UsageError(message: "Anthropic no quiso responder (\(status)).") }
        guard let grants = try? JSONDecoder().decode(Response.self, from: data).cedar_ember else {
            throw UsageError(message: "Anthropic no informó tus resets.")
        }
        return freeResets(from: grants, now: .now)
    }

    static func freeResets(from response: Grants, now: Date) -> FreeResets {
        guard response.eligible else { return FreeResets(available: 0, nextExpiresAt: nil) }
        let usable = response.grants.filter { grant in
            guard !grant.paused, grant.resets_left > 0 else { return false }
            if let start = grant.starts_at.flatMap(date), start > now { return false }
            if let end = grant.ends_at.flatMap(date), end <= now { return false }
            return true
        }
        return FreeResets(
            available: usable.map(\.resets_left).reduce(0, +),
            nextExpiresAt: usable.compactMap { $0.ends_at.flatMap(date) }.min()
        )
    }

    private static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }

    private static func accessToken() async throws -> String {
        // The read blocks while macOS shows its permission dialog.
        let (status, data) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let query: [CFString: Any] = [
                    kSecClass: kSecClassGenericPassword,
                    kSecAttrService: "Claude Code-credentials",
                    kSecReturnData: true,
                ]
                var item: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &item)
                continuation.resume(returning: (status, item as? Data))
            }
        }
        switch status {
        case errSecSuccess: break
        case errSecUserCanceled, errSecAuthFailed, errSecNoAccessForItem: throw AccessDenied()
        case errSecItemNotFound: throw UsageError(message: "No encontré tu sesión de Claude Code.")
        default: throw UsageError(message: "El llavero no respondió (\(status)).")
        }
        guard let data, let session = try? JSONDecoder().decode(Keychain.self, from: data).claudeAiOauth else {
            throw UsageError(message: "No entendí la sesión de Claude Code.")
        }
        if let expiresAt = session.expiresAt, Date(timeIntervalSince1970: expiresAt / 1000) <= .now {
            throw UsageError(message: "La sesión venció. Abre `claude` para renovarla.")
        }
        return session.accessToken
    }
}
