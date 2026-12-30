import Foundation

public enum Provider: String, CaseIterable, Identifiable, Sendable {
    case claude
    case chatGPT

    public var id: Self { self }

    public var name: String {
        switch self {
        case .chatGPT: "ChatGPT"
        case .claude: "Claude"
        }
    }

    public var usagePage: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/settings/usage")!
        case .claude: URL(string: "https://claude.ai/settings/usage")!
        }
    }

    public var homePage: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com")!
        case .claude: URL(string: "https://claude.ai")!
        }
    }

    /// Bundle identifiers of the desktop apps, the preferred one first.
    public var desktopApps: [String] {
        switch self {
        // ChatGPT with Codex, and the older ChatGPT.
        case .chatGPT: ["com.openai.codex", "com.openai.chat"]
        case .claude: ["com.anthropic.claudefordesktop"]
        }
    }

    /// The CLI that reports the usage.
    public var toolName: String {
        switch self {
        case .chatGPT: "Codex CLI"
        case .claude: "Claude Code"
        }
    }

    public var loginCommand: String {
        switch self {
        case .chatGPT: "codex login"
        case .claude: "claude auth login"
        }
    }

    public var updateCommand: String {
        switch self {
        case .chatGPT: "codex update"
        case .claude: "claude update"
        }
    }

    /// The official installer. Codex's would stop to ask whether to open it.
    private var installer: (url: String, run: String, maker: String) {
        switch self {
        case .chatGPT: ("https://chatgpt.com/codex/install.sh", "CODEX_NON_INTERACTIVE=1 sh", "OpenAI")
        case .claude: ("https://claude.ai/install.sh", "bash", "Anthropic")
        }
    }

    public func loginScript() async -> String {
        "#!/bin/sh\nclear\n" + (await usingTool(loginCommand, ending: Self.loginEnding))
    }

    public func updateScript() async -> String {
        "#!/bin/sh\nclear\n" + (await usingTool(updateCommand, ending: "Listo. Vuelve a Quota. Si sigue sin leer tu cuota, espera su próxima versión."))
    }

    /// Installs the CLI and signs in. The installer runs with the user's own PATH, which it fixes when it has to.
    public func installScript() async -> String {
        """
        #!/bin/sh
        clear
        printf 'Instalando \(toolName) con el instalador oficial de \(installer.maker).\\nGuía: \(installPage.absoluteString)\\n\\n'
        installer=$(curl -fsSL \(installer.url)) && \(installer.run) -c "$installer" || {
          printf '\\nNo se pudo instalar. Revisa tu conexión y prueba de nuevo desde Quota.\\n'
          exit 1
        }
        printf '\\nAhora inicia sesión con tu cuenta de \(name).\\n\\n'

        """ + (await usingTool(loginCommand, ending: Self.loginEnding))
    }

    private static let loginEnding = "Listo. Vuelve a Quota para ver tu cuota."

    /// Runs a command of the CLI with the same PATH that finds it.
    private func usingTool(_ command: String, ending: String) async -> String {
        let path = await CommandLineTool.searchPath.value.replacingOccurrences(of: "'", with: "'\\''")
        return """
        export PATH='\(path)'
        if \(command); then printf '\\n\(ending)\\n'; fi

        """
    }

    public var installPage: URL {
        switch self {
        case .chatGPT: URL(string: "https://developers.openai.com/codex/cli")!
        case .claude: URL(string: "https://code.claude.com/docs/es/setup")!
        }
    }

    /// The providers someone uses: the ones they picked or, until they do, the ones whose CLI is installed. Never empty.
    public static func inUse(choices: [Provider: Bool], missingTools: Set<Provider>) -> [Provider] {
        let used = allCases.filter { choices[$0] ?? !missingTools.contains($0) }
        guard used.isEmpty else { return used }
        let notHidden = allCases.filter { choices[$0] != false }
        return notHidden.isEmpty ? allCases : notHidden
    }

    public func readUsage() async throws -> Usage {
        switch self {
        case .chatGPT: try await CodexUsage.read()
        case .claude: try await ClaudeUsage.read()
        }
    }
}

public struct UsageLimit: Codable, Equatable, Identifiable, Sendable {
    public let label: String
    /// Applies to the whole subscription, not to a single model.
    public let isGeneral: Bool
    public let usedPercent: Double
    public let window: TimeInterval?
    public let resetsAt: Date?

    public init(label: String, isGeneral: Bool, usedPercent: Double, window: TimeInterval?, resetsAt: Date?) {
        self.label = label
        self.isGeneral = isGeneral
        self.usedPercent = usedPercent
        self.window = window
        self.resetsAt = resetsAt
    }

    public var id: String { label }

    static func label(for window: TimeInterval?, model: String? = nil) -> String {
        let subject = model ?? "Límite"
        guard let window else { return subject }
        let hours = Int(window / 3600)
        if hours == 168 { return "\(subject) semanal" }
        return hours < 24 ? "\(subject) de \(hours) horas" : "\(subject) de \(hours / 24) días"
    }

    public var remainingPercent: Double { min(100, max(0, 100 - usedPercent)) }

    public func remainingTimeFraction(at now: Date) -> Double? {
        guard let window, let resetsAt else { return nil }
        let fraction = resetsAt.timeIntervalSince(now) / window
        return (0...1).contains(fraction) ? fraction : nil
    }
}

public struct FreeResets: Codable, Equatable, Sendable {
    public let available: Int
    public let nextExpiresAt: Date?

    public init(available: Int, nextExpiresAt: Date?) {
        self.available = available
        self.nextExpiresAt = nextExpiresAt
    }
}

public struct Usage: Codable, Equatable, Sendable {
    public let limits: [UsageLimit]
    /// `nil` when the provider doesn't report them.
    public let freeResets: FreeResets?

    public init(limits: [UsageLimit], freeResets: FreeResets?) {
        self.limits = limits
        self.freeResets = freeResets
    }

    public var tightestLimit: UsageLimit? {
        limits.filter(\.isGeneral).min { $0.remainingPercent < $1.remainingPercent }
    }

    public var longestLimit: UsageLimit? {
        limits.filter(\.isGeneral).max { ($0.window ?? 0) < ($1.window ?? 0) }
    }

    /// The limit that best sums up the subscription: the longest one, unless a shorter one is about to block it. Some
    /// accounts only have limits for single models.
    public var keyLimit: UsageLimit? {
        tightestLimit.flatMap { $0.remainingPercent <= 20 ? $0 : longestLimit }
            ?? limits.min { $0.remainingPercent < $1.remainingPercent }
    }
}

public struct UsageError: LocalizedError, Sendable {
    let message: String

    public var errorDescription: String? { message }
}

public struct MissingToolError: LocalizedError, Sendable {
    let name: String

    public var errorDescription: String? { "No encontré la CLI `\(name)`. Instálala e inicia sesión." }
}

/// The CLI has no valid session for the subscription, and only the user can start one.
public struct SignedOutError: LocalizedError, Sendable {
    public var errorDescription: String? { "La sesión se cerró." }
}

/// The CLI answered something Quota doesn't know how to read, so one of the two is outdated.
public struct UnexpectedAnswerError: LocalizedError, Sendable {
    public var errorDescription: String? { "No entendí la respuesta." }
}

/// The provider is limiting how often it can be asked. Nothing is wrong with the user's session.
public struct BusyProviderError: LocalizedError, Sendable {
    public var errorDescription: String? { "El servicio no entrega el dato por ahora." }
}

public struct Suggestion: Equatable, Sendable {
    public let provider: Provider
    public let remainingPercent: Double
    public let resetsAt: Date

    /// How many times more quota per hour the first needs over the second. Below that, either is fine.
    private static let clearAdvantage: Double = 1.25

    /// Unused quota is lost at the reset, so the provider with the most quota left per hour goes first. `nil` when none
    /// clearly does.
    public static func best(in usages: [Provider: Usage], now: Date) -> Suggestion? {
        let available = usages.filter { ($0.value.tightestLimit?.remainingPercent ?? 0) > 5 }
        let candidates = available.compactMap { provider, usage -> (suggestion: Suggestion, rate: Double)? in
            guard let longest = usage.longestLimit, let resetsAt = longest.resetsAt else { return nil }

            let hoursLeft = max(resetsAt.timeIntervalSince(now) / 3600, 1)
            return (
                Suggestion(provider: provider, remainingPercent: longest.remainingPercent, resetsAt: resetsAt),
                longest.remainingPercent / hoursLeft
            )
        }
        // Without a reset date there is nothing to compare, so the other one wouldn't win fairly.
        guard candidates.count == available.count else { return nil }
        let ranked = candidates.sorted { $0.rate > $1.rate }
        guard let first = ranked.first else { return nil }
        if ranked.count > 1, first.rate < ranked[1].rate * clearAdvantage { return nil }
        return first.suggestion
    }
}
