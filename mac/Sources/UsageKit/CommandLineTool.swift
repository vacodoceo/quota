import Foundation

enum CommandLineTool {
    /// Runs a CLI and returns its output lines, stopping early at the first line accepted by `isLast`.
    static func run(
        _ name: String,
        _ arguments: [String],
        input: String? = nil,
        timeout: Duration = .seconds(30),
        until isLast: (String) -> Bool = { _ in false }
    ) async throws -> [String] {
        let path = await searchPath.value
        guard let executable = locate(name, in: path) else {
            throw UsageError(message: "No encontré la CLI `\(name)`. Instálala e inicia sesión.")
        }

        var environment = ProcessInfo.processInfo.environment
        // With any of these set, Claude reports on an API key or proxy instead of the subscription.
        for variable in ["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL"] {
            environment[variable] = nil
        }
        environment["PATH"] = path
        return try await launch(
            executable, arguments, environment: environment, input: input, timeout: timeout, until: isLast
        )
    }

    /// Apps opened from Finder get a minimal PATH, so the login shell provides the real one.
    private static let searchPath = Task<String, Never> {
        let environment = ProcessInfo.processInfo.environment
        let marker = "__CUOTA_PATH__"
        let output = try? await launch(
            URL(filePath: environment["SHELL"] ?? "/bin/zsh"),
            ["-lic", "printf '\\n\(marker)%s\\n' \"$PATH\""],
            environment: environment,
            input: nil,
            timeout: .seconds(10),
            until: { $0.hasPrefix(marker) }
        )
        let shellPath = output?.last { $0.hasPrefix(marker) }?.dropFirst(marker.count)
        let home = NSHomeDirectory()
        let fallbacks = [
            "\(home)/.local/bin", "\(home)/.bun/bin", "\(home)/.volta/bin",
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ]
        return ([shellPath.map(String.init)].compactMap { $0 } + fallbacks).joined(separator: ":")
    }

    private static func locate(_ name: String, in path: String) -> URL? {
        path.split(separator: ":")
            .map { URL(filePath: String($0)).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func launch(
        _ executable: URL,
        _ arguments: [String],
        environment: [String: String],
        input: String?,
        timeout: Duration,
        until isLast: (String) -> Bool
    ) async throws -> [String] {
        let process = Process()
        let stdin = Pipe()
        let stdout = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        let (chunks, continuation) = AsyncStream.makeStream(of: Data.self)
        stdout.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                continuation.finish()
            } else {
                continuation.yield(data)
            }
        }
        defer {
            stdout.fileHandleForReading.readabilityHandler = nil
            if process.isRunning { process.terminate() }
        }
        try process.run()

        let writer = stdin.fileHandleForWriting
        // Without this, a CLI that exits early would kill the app with SIGPIPE.
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        if let input {
            try? writer.write(contentsOf: Data(input.utf8))
        } else {
            try? writer.close()
        }

        let timer = Task {
            do { try await Task.sleep(for: timeout) } catch { return false }
            continuation.finish()
            return true
        }

        var lines: [String] = []
        var buffer = Data()
        reading: for await chunk in chunks {
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[..<newline], as: UTF8.self)
                buffer = Data(buffer[(newline + 1)...])
                lines.append(line)
                if isLast(line) { break reading }
            }
        }
        if !buffer.isEmpty { lines.append(String(decoding: buffer, as: UTF8.self)) }

        timer.cancel()
        if await timer.value {
            throw UsageError(message: "`\(executable.lastPathComponent)` no respondió a tiempo.")
        }
        return lines
    }
}
