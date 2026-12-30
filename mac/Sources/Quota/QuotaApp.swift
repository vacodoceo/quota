import ServiceManagement
import SwiftUI

@main
struct QuotaApp: App {
    @State private var store: UsageStore
    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    private let notifier: Notifier
    private let updater: Updater
    private let pets: Pets
    private let welcome: Welcome

    init() {
        let store = UsageStore()
        let notifier = Notifier()
        let updater = Updater()
        store.onAlerts = { [unowned store] in notifier.send($0, usages: store.usages) }
        store.onUnexpectedAnswer = { Task { await updater.look() } }
        notifier.start()
        store.startPolling()
        updater.start()
        // Before opening at login, which is how it knows this is the first time.
        Preferences.needsWelcome = Preferences.needsWelcome
        Self.openAtLoginByDefault()

        // The panel is the app's only window, and its view doesn't reliably reappear each time it opens.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                await notifier.checkPermission()
                await store.refreshIfStale()
            }
        }

        _store = State(initialValue: store)
        self.notifier = notifier
        self.updater = updater
        let pets = Pets(store: store, notifier: notifier, updater: updater)
        self.pets = pets
        welcome = Welcome(store: store, notifier: notifier, updater: updater, pets: pets)
    }

    /// Only once, so turning it off in the menu sticks.
    private static func openAtLoginByDefault() {
        guard !Preferences.didSetOpenAtLogin else { return }
        Preferences.didSetOpenAtLogin = (try? SMAppService.mainApp.register()) != nil
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store, notifier: notifier, updater: updater)
        } label: {
            Image(nsImage: MenuBarIcon.image(
                style: buddy.style(on: store.updatedAt ?? .now), providers: store.providers, usages: store.usages
            ))
        }
        .menuBarExtraStyle(.window)
    }
}
