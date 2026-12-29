import AppKit
import Observation
import Sparkle

/// Installs new releases by itself. Each one is signed with a key that only its author has.
@MainActor
@Observable
final class Updater: NSObject, SPUUpdaterDelegate {
    @ObservationIgnored private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil
    )

    private(set) var isAutomatic = false

    func start() {
        isAutomatic = controller.updater.automaticallyDownloadsUpdates
    }

    func toggleAutomatic() {
        isAutomatic.toggle()
        controller.updater.automaticallyChecksForUpdates = isAutomatic
        controller.updater.automaticallyDownloadsUpdates = isAutomatic
    }

    func check() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    /// Sparkle waits for the app to quit, which a menu bar app hardly ever does. This one restarts as soon as nobody is
    /// looking at the panel.
    nonisolated func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock install: @escaping () -> Void
    ) -> Bool {
        // Sparkle calls this on the main thread.
        nonisolated(unsafe) let install = install
        Task { @MainActor in
            while NSApp.keyWindow != nil { try? await Task.sleep(for: .seconds(5)) }
            install()
        }
        return true
    }
}
