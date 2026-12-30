import AppKit
import UsageKit

extension Provider {
    /// Opens the desktop app or, without it, the web.
    @MainActor
    func openApp() {
        let workspace = NSWorkspace.shared
        if let app = desktopApps.lazy.compactMap({ workspace.urlForApplication(withBundleIdentifier: $0) }).first {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(homePage)
        }
    }

    // These run in a Terminal window, where the user can follow them.

    @MainActor
    fileprivate func installTool() async { openInTerminal(await installScript(), title: "Instalar \(toolName)") }

    @MainActor
    fileprivate func signIn() async { openInTerminal(await loginScript(), title: "Iniciar sesión en \(name)") }

    @MainActor
    fileprivate func updateTool() async { openInTerminal(await updateScript(), title: "Actualizar \(toolName)") }

    @MainActor
    private func openInTerminal(_ content: String, title: String) {
        let script = URL.temporaryDirectory.appending(path: "\(title).command")
        do {
            try content.write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            NSWorkspace.shared.open(script)
        } catch {
            NSWorkspace.shared.open(installPage)
        }
    }
}

extension UsageStore {
    /// Starts what the user has to finish for Quota to read a provider, and stays alert to it.
    func solve(_ provider: Provider, with updater: Updater) {
        switch problems[provider] {
        case .missingTool: Task { await provider.installTool() }
        case .signedOut: Task { await provider.signIn() }
        case .unexpected:
            if updater.hasNewVersion { return updater.check() }
            Task { await provider.updateTool() }
        case .busy, .failed, nil: return
        }
        follow(provider)
    }
}
