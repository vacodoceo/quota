import AppKit
import OSLog
import SwiftUI
import UsageKit

/// Where the pets sit, as fractions of the free space, so they stay on their edge if the screen changes.
struct PetsPlace: Codable, Equatable {
    var x, y: Double
    var screen: String?
}

/// The characters floating over every app. Drag them anywhere: near an edge, they stick to it.
@MainActor
final class Pets {
    private static let edge: CGFloat = 10
    private static let snapDistance: CGFloat = 70
    /// Longer than the animation between two desktops, which also covers them.
    private static let vanishedAfter: Duration = .seconds(2)
    private static let log = Logger(subsystem: "com.vernercodoceo.quota", category: "pets")

    private let store: UsageStore
    private let notifier: Notifier
    private let updater: Updater
    private let state = PetsState()
    private var window: NSPanel?
    private var bubble: NSPanel?
    private var popover: NSPopover?
    private var vanishing: Task<Void, Never>?
    /// Already replaced without being seen since, so something else hides them, like the lock screen.
    private var didReplace = false

    init(store: UsageStore, notifier: Notifier, updater: Updater) {
        self.store = store
        self.notifier = notifier
        self.updater = updater
        let center = NotificationCenter.default
        for name in [UserDefaults.didChangeNotification, NSApplication.didChangeScreenParametersNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.update() }
            }
        }
        center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.watch() }
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.didReplace = false
                    self?.watch()
                }
            }
        }
        Task { update() }
    }

    /// Sometimes macOS stops drawing their window when changing desktops, though it says the window is there. Only a new
    /// window comes back.
    private func watch() {
        guard let window, !window.occlusionState.contains(.visible) else {
            vanishing?.cancel()
            vanishing = nil
            didReplace = false
            return
        }
        guard vanishing == nil, !didReplace else { return }
        vanishing = Task {
            try? await Task.sleep(for: Self.vanishedAfter)
            guard !Task.isCancelled else { return }
            vanishing = nil
            guard self.window === window, !state.isJumping, popover?.isShown != true else { return }
            Self.log.notice("Replacing a window that vanished")
            didReplace = true
            hideBubble()
            window.orderOut(nil)
            self.window = nil
            update()
        }
    }

    /// `isJumping` leaves them ready to come out of somewhere else.
    private func update(isJumping: Bool = false) {
        guard Preferences.showsPets else {
            hideBubble()
            window?.orderOut(nil)
            window = nil
            return
        }
        guard !state.isJumping else { return }
        if let window {
            (window.contentView as? PetsHandle)?.providers = store.providers
            window.setContentSize(PetsView.size(count: store.providers.count))
            return settle(animated: false)
        }
        let window = Self.overlay(PetsView(store: store, state: state))
        let handle = PetsHandle(content: window.contentView!)
        handle.providers = store.providers
        handle.onHover = { [weak self] in self?.hover($0) }
        handle.onDrag = { [weak self] in self?.hideBubble() }
        handle.onDrop = { [weak self] in self?.drop() }
        handle.onClick = { [weak self] provider in
            self?.hideBubble()
            provider.openApp()
        }
        handle.onOpenPanel = { [weak self] in self?.openPanel(from: $0) }
        window.contentView = handle
        self.window = window
        settle(animated: false)
        if !isJumping { window.orderFrontRegardless() }
    }

    // MARK: - Jumps

    /// Points per second squared. The same for every hop, which is what makes them look heavy.
    private static let gravity = 9000.0
    private static let hopLength = 300.0
    /// Nobody wants to wait for them, however wide the screen is.
    private static let mostHops = 2.0

    /// Shows them jumping out of a spot on the screen, down to where they live.
    func show(from spot: NSRect) async {
        Preferences.showsPets = true
        update(isJumping: true)
        guard let window else { return }
        let end = window.frame.origin
        let start = Self.origin(of: window, over: spot)
        window.setFrameOrigin(start)
        window.orderFrontRegardless()
        // Down to the floor first, and from there hopping.
        let step = end.x < start.x ? -160.0 : 160
        let landing = NSPoint(x: abs(end.x - start.x) < Self.hopLength ? end.x : start.x + step, y: end.y)
        await jump(through: [landing] + Self.hops(from: landing, to: end))
        settle(animated: false)
    }

    /// Hides them hopping back until they can jump into a spot on the screen.
    func hide(into spot: NSRect) async {
        if let window {
            let start = window.frame.origin
            let end = Self.origin(of: window, over: spot)
            let step = end.x < start.x ? 160.0 : -160
            let takeoff = NSPoint(x: abs(end.x - start.x) < Self.hopLength ? start.x : end.x + step, y: start.y)
            await jump(through: Self.hops(from: start, to: takeoff) + [end])
        }
        Preferences.showsPets = false
        update()
    }

    private static func hops(from start: NSPoint, to end: NSPoint) -> [NSPoint] {
        let count = Int(min(mostHops, (abs(end.x - start.x) / hopLength).rounded(.up)))
        guard count > 0 else { return [] }
        return (1...count).map { NSPoint(x: start.x + (end.x - start.x) * Double($0) / Double(count), y: end.y) }
    }

    private func jump(through points: [NSPoint]) async {
        guard let window else { return }
        hideBubble()
        popover?.close()
        state.isJumping = true
        window.ignoresMouseEvents = true
        withAnimation(.easeOut(duration: 0.09)) { state.squash = 1 }
        try? await Task.sleep(for: .seconds(0.1))
        for point in points {
            withAnimation(.easeOut(duration: 0.08)) { state.squash = -0.6 }
            await hop(window, to: point)
            // Each landing is the crouch of the next hop.
            withAnimation(.easeOut(duration: 0.04)) { state.squash = 1 }
            try? await Task.sleep(for: .seconds(0.05))
        }
        withAnimation(.spring(duration: 0.45, bounce: 0.6)) { state.squash = 0 }
        window.ignoresMouseEvents = false
        state.isJumping = false
    }

    private func hop(_ window: NSWindow, to end: NSPoint) async {
        let start = window.frame.origin
        let top = max(start.y, end.y) + 100
        let rising = (2 * (top - start.y) / Self.gravity).squareRoot()
        let duration = rising + (2 * (top - end.y) / Self.gravity).squareRoot()
        let clock = ContinuousClock()
        let beginning = clock.now
        var time = 0.0
        while time < duration {
            time = min(duration, (clock.now - beginning) / .seconds(1))
            window.setFrameOrigin(NSPoint(
                x: start.x + (end.x - start.x) * time / duration,
                y: top - Self.gravity * (time - rising) * (time - rising) / 2
            ))
            try? await Task.sleep(for: .seconds(1.0 / 120), tolerance: .zero)
        }
    }

    private static func origin(of window: NSWindow, over spot: NSRect) -> NSPoint {
        NSPoint(x: spot.midX - window.frame.width / 2, y: spot.midY - window.frame.height / 2)
    }

    // MARK: - Place

    private func settle(animated: Bool) {
        guard let window else { return }
        let place = Preferences.petsPlace
        let screen = NSScreen.screens.first { $0.localizedName == place.screen } ?? NSScreen.main ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame.insetBy(dx: Self.edge, dy: Self.edge) else { return }
        let origin = NSPoint(
            x: area.minX + (area.width - window.frame.width) * place.x,
            y: area.minY + (area.height - window.frame.height) * place.y
        )
        guard origin != window.frame.origin else { return }
        window.setFrame(NSRect(origin: origin, size: window.frame.size), display: true, animate: animated)
    }

    private func drop() {
        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: Self.edge, dy: Self.edge)
        func fraction(_ position: CGFloat, _ start: CGFloat, _ free: CGFloat) -> Double {
            let offset = position - start
            if offset < Self.snapDistance { return 0 }
            if free - offset < Self.snapDistance { return 1 }
            return offset / free
        }
        Preferences.petsPlace = PetsPlace(
            x: fraction(window.frame.minX, area.minX, area.width - window.frame.width),
            y: fraction(window.frame.minY, area.minY, area.height - window.frame.height),
            screen: screen.localizedName
        )
        settle(animated: true)
    }

    // MARK: - Reactions

    private func hover(_ provider: Provider?) {
        guard state.hovered != provider else { return }
        state.hovered = provider
        hideBubble()
        guard let provider, let index = store.providers.firstIndex(of: provider), let window, popover?.isShown != true else { return }
        let bubble = Self.overlay(PetBubble(provider: provider, store: store))
        bubble.ignoresMouseEvents = true
        let area = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        let size = bubble.frame.size
        let center = window.frame.minX + window.frame.width * (CGFloat(index) + 0.5) / CGFloat(store.providers.count)
        let isAbove = window.frame.maxY + size.height < area.maxY
        bubble.setFrameOrigin(NSPoint(
            x: min(max(center - size.width / 2, area.minX), area.maxX - size.width),
            y: isAbove ? window.frame.maxY : window.frame.minY - size.height
        ))
        bubble.orderFrontRegardless()
        self.bubble = bubble
    }

    private func hideBubble() {
        bubble?.orderOut(nil)
        bubble = nil
    }

    private func openPanel(from view: NSView) {
        hideBubble()
        if let popover, popover.isShown { return popover.close() }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: PanelView(store: store, notifier: notifier, updater: updater))
        NSApp.activate()
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: Preferences.petsPlace.y > 0.5 ? .minY : .maxY)
        self.popover = popover
        Task { await store.refreshIfStale() }
    }

    /// Floats over full-screen apps too, and never takes the focus.
    static func overlay(_ view: some View) -> NSPanel {
        let host = NSHostingView(rootView: view)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.contentView = host
        return panel
    }
}

@MainActor
@Observable
private final class PetsState {
    var hovered: Provider?
    var isJumping = false
    /// 1 is flat against the floor and -1 stretched in the air.
    var squash = 0.0
}

/// Tells clicks from drags and follows the pointer, even when another app is active.
private final class PetsHandle: NSView {
    var providers: [Provider] = [] {
        didSet {
            setAccessibilityCustomActions(providers.map { provider in
                NSAccessibilityCustomAction(name: "Abrir \(provider.name)") { [weak self] in
                    self?.onClick(provider)
                    return true
                }
            })
        }
    }
    var onHover: (Provider?) -> Void = { _ in }
    var onDrag: () -> Void = {}
    var onDrop: () -> Void = {}
    var onClick: (Provider) -> Void = { _ in }
    var onOpenPanel: (NSView) -> Void = { _ in }

    private struct Press {
        let pointer, origin: NSPoint
        var isDragging = false
    }

    private var press: Press?

    init(content: NSView) {
        super.init(frame: content.frame)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Mascotas de Quota")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func accessibilityPerformPress() -> Bool {
        onOpenPanel(self)
        return true
    }

    private func provider(at event: NSEvent) -> Provider? {
        let position = convert(event.locationInWindow, from: nil).x / bounds.width
        let index = Int(position * CGFloat(providers.count))
        return providers.indices.contains(index) ? providers[index] : nil
    }

    override func mouseMoved(with event: NSEvent) { onHover(provider(at: event)) }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { onHover(nil) }

    // Separate events instead of a tracking loop, which would hold the animation while dragging.
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        press = Press(pointer: NSEvent.mouseLocation, origin: window.frame.origin)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let press else { return }
        let pointer = NSEvent.mouseLocation
        let offset = NSPoint(x: pointer.x - press.pointer.x, y: pointer.y - press.pointer.y)
        // A shaky click is still a click.
        guard press.isDragging || hypot(offset.x, offset.y) > 4 else { return }
        if !press.isDragging { onDrag() }
        self.press?.isDragging = true
        window.setFrameOrigin(NSPoint(x: press.origin.x + offset.x, y: press.origin.y + offset.y))
    }

    override func mouseUp(with event: NSEvent) {
        guard let press else { return }
        self.press = nil
        if press.isDragging {
            onDrop()
        } else if let provider = provider(at: event) {
            onClick(provider)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Ver cuota", action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Esconder mascotas", action: #selector(hidePets), keyEquivalent: "").target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func openPanel() { onOpenPanel(self) }
    @objc private func hidePets() { Preferences.showsPets = false }
}

private struct PetsView: View {
    private static let side: CGFloat = 60
    private static let gap: CGFloat = 6
    private static let margin: CGFloat = 12

    let store: UsageStore
    let state: PetsState

    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = buddy.style(on: store.updatedAt ?? .now)
        HStack(spacing: Self.gap) {
            ForEach(store.providers) { provider in
                BuddyView(
                    style: style, provider: provider,
                    remainingPercent: store.usages[provider]?.keyLimit?.remainingPercent
                )
                .frame(width: Self.side, height: Self.side)
                .background {
                    // The minimal body is see-through, and the desktop would show behind it.
                    if style == .minimal {
                        MinimalBuddy.shape(provider, radius: 46).applying(CGAffineTransform(scaleX: 0.6, y: 0.6))
                            .fill(Theme(isDark: colorScheme == .dark).surface)
                    }
                }
                .scaleEffect(x: 1 + 0.2 * state.squash, y: 1 - 0.26 * state.squash, anchor: .bottom)
                .environment(\.isExcited, state.isJumping || state.hovered == provider)
            }
        }
        .padding(Self.margin)
    }

    static func size(count: Int) -> NSSize {
        let count = CGFloat(count)
        return NSSize(width: count * side + (count - 1) * gap + 2 * margin, height: side + 2 * margin)
    }
}

private struct PetBubble: View {
    let provider: Provider
    let store: UsageStore

    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = Theme(style: buddy.style(on: store.updatedAt ?? .now), isDark: colorScheme == .dark)
        let shape = theme.shape(9)
        let limit = store.usages[provider]?.keyLimit
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Text(provider.name)
                if let limit {
                    Text(Copy.percent(limit.remainingPercent)).foregroundStyle(limit.remainingPercent <= 20 ? .red : provider.tint)
                }
            }
            .themeFont(12.5, .semibold)
            Text(limit.map { Copy.renewal(on: $0.resetsAt, now: .now) } ?? "Sin conectar").themeFont(11).foregroundStyle(.secondary)
        }
        .fixedSize()
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background {
            shape.fill(theme.surface)
                .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                .overlay { shape.stroke(theme.ink.opacity(theme.outline > 1 ? 0.85 : 0.12), lineWidth: theme.outline) }
        }
        .padding(8)
        .environment(\.theme, theme)
    }
}
