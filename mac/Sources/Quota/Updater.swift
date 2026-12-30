import AppKit
import Observation
import Sparkle
import UsageKit

/// Installs new releases by itself. Each one is signed with a key that only its author has.
@MainActor
@Observable
final class Updater: NSObject, SPUUpdaterDelegate {
    @ObservationIgnored private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil
    )

    private(set) var isAutomatic = false
    private(set) var hasNewVersion = false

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

    /// Finds out about a new version without opening any window. When updates are automatic, it also installs it.
    func look() async {
        // It ignores anyone who asks while it is busy, as it is right after opening.
        while controller.updater.sessionInProgress { try? await Task.sleep(for: .seconds(1)) }
        if isAutomatic { controller.updater.checkForUpdatesInBackground() } else { controller.updater.checkForUpdateInformation() }
    }

    /// Updates whichever is behind when Quota can't read a CLI.
    func fix(_ provider: Provider) {
        if hasNewVersion { check() } else { Task { await provider.updateTool() } }
    }

    // Sparkle calls its delegate on the main thread.
    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        MainActor.assumeIsolated { hasNewVersion = true }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        MainActor.assumeIsolated { hasNewVersion = false }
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
