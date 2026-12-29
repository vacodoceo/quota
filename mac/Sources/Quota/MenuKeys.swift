import SwiftUI

enum MenuKey {
    case up, down, left, right, choose, close

    init?(keyCode: UInt16) {
        switch keyCode {
        case 126: self = .up
        case 125: self = .down
        case 123: self = .left
        case 124: self = .right
        case 36, 49, 76: self = .choose
        case 53: self = .close
        default: return nil
        }
    }
}

/// Reads the keyboard while it is on screen. SwiftUI only sends keys to focused views, and nothing in the panel takes
/// the focus when it opens.
struct MenuKeyReader: NSViewRepresentable {
    let onKey: (MenuKey) -> Void

    func makeNSView(context: Context) -> ReaderView { ReaderView() }
    func updateNSView(_ view: ReaderView, context: Context) { view.onKey = onKey }
    static func dismantleNSView(_ view: ReaderView, coordinator: ()) { view.stop() }

    final class ReaderView: NSView {
        var onKey: (MenuKey) -> Void = { _ in }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let (code, flags, number) = (event.keyCode, event.modifierFlags, event.windowNumber)
                let isHandled = MainActor.assumeIsolated { self?.handle(code, flags, windowNumber: number) ?? false }
                return isHandled ? nil : event
            }
        }

        func stop() {
            monitor.map(NSEvent.removeMonitor)
            monitor = nil
        }

        private func handle(_ code: UInt16, _ flags: NSEvent.ModifierFlags, windowNumber: Int) -> Bool {
            guard windowNumber == window?.windowNumber, flags.isDisjoint(with: [.command, .option, .control]),
                  let key = MenuKey(keyCode: code)
            else { return false }
            onKey(key)
            return true
        }
    }
}
