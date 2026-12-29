import SwiftUI

@main
struct CuotaApp: App {
    @State private var store: UsageStore

    init() {
        let store = UsageStore()
        store.startPolling()
        _store = State(initialValue: store)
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
