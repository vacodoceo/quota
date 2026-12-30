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
}
