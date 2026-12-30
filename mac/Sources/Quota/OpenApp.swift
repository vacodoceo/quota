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

    /// Signs in to the CLI in a Terminal window, where the user can follow it.
    @MainActor
    func signIn() async {
        let script = URL.temporaryDirectory.appending(path: "Iniciar sesión en \(name).command")
        do {
            try await loginScript().write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            NSWorkspace.shared.open(script)
        } catch {
            NSWorkspace.shared.open(installPage)
        }
    }
}
