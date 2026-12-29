import SwiftUI

@main
struct CuotaApp: App {
    @State private var store: UsageStore
    private let notifier: Notifier

    init() {
        let store = UsageStore()
        let notifier = Notifier()
        store.onAlerts = { [unowned store] in notifier.send($0, usages: store.usages) }
        notifier.start()
        store.startPolling()

        // The panel is the app's only window, and its view doesn't reliably reappear each time it opens.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in await store.refreshIfStale() }
        }

        _store = State(initialValue: store)
        self.notifier = notifier
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store)
        } label: {
            Image(nsImage: MenuBarIcon.image(usages: store.usages, suggested: store.suggestion?.provider))
        }
        .menuBarExtraStyle(.window)
    }
}
