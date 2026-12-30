import AppKit
import SwiftUI
import UsageKit

/// The window that greets whoever opens Quota for the first time.
@MainActor
final class Welcome: NSObject, NSWindowDelegate {
    private let notifier: Notifier
    private var window: NSWindow?
    private var pointer: NSPanel?
    private var panelOpening: (any NSObjectProtocol)?

    init(notifier: Notifier) {
        self.notifier = notifier
        super.init()
        Task { if Preferences.needsWelcome { show() } }
    }

    private func show() {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Te damos la bienvenida a Quota"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        let content = NSHostingView(rootView: WelcomeView(
            notifier: notifier,
            onStep: { [weak self] in self?.arrive(at: $0) },
            onFinish: { [weak self] in self?.window?.close() }
        ))
        // It draws under the title bar.
        content.safeAreaRegions = []
        window.contentView = content
        window.setContentSize(WelcomeView.size)
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // The Terminal that installed it may keep the focus.
        window.orderFrontRegardless()
    }

    /// Closing it halfway counts as done.
    func windowWillClose(_ notification: Notification) {
        Preferences.needsWelcome = false
        stopPointing()
        window = nil
    }

    // MARK: - Pointing at the menu bar

    private func arrive(at step: WelcomeStep) {
        guard step == .home else { return stopPointing() }
        point()
        // Opening the panel is what this step teaches.
        panelOpening = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] notification in
            let opened = (notification.object as? NSWindow).map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let window = self?.window, opened != ObjectIdentifier(window) else { return }
                window.close()
            }
        }
    }

    private func point() {
        // There is one per screen, plus some that macOS keeps out of sight.
        let icons = NSApp.windows.filter {
            $0.className.contains("StatusBar") && $0.occlusionState.contains(.visible) && $0.screen != nil
        }
        guard let icon = icons.first(where: { $0.screen == window?.screen }) ?? icons.first, let screen = icon.screen else { return }
        let pointer = Pets.overlay(MenuBarPointer())
        pointer.ignoresMouseEvents = true
        let size = pointer.frame.size
        pointer.setFrameOrigin(NSPoint(
            x: min(icon.frame.midX - size.width / 2, screen.frame.maxX - size.width), y: icon.frame.minY - size.height
        ))
        pointer.orderFrontRegardless()
        self.pointer = pointer
    }

    private func stopPointing() {
        panelOpening.map(NotificationCenter.default.removeObserver)
        panelOpening = nil
        pointer?.orderOut(nil)
        pointer = nil
    }
}

enum WelcomeStep: Int, CaseIterable {
    case style, pets, alerts, home
}

struct WelcomeView: View {
    static let size = NSSize(width: 420, height: 500)

    let notifier: Notifier
    var onStep: (WelcomeStep) -> Void = { _ in }
    var onFinish: () -> Void = {}

    @State var step = WelcomeStep.style
    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @AppStorage(Preferences.showsPetsKey) private var showsPets = false
    @AppStorage(Preferences.hidesAlertsNoticeKey) private var hidesAlertsNotice = false
    @Environment(\.colorScheme) private var colorScheme

    private var style: BuddyStyle { buddy.style(on: .now) }

    var body: some View {
        let theme = Theme(style: style, isDark: colorScheme == .dark)
        VStack(spacing: 0) {
            scene.frame(height: 150)
            VStack(spacing: 6) {
                Text(title).themeFont(20, .bold)
                Text(detail).themeFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 20)
            controls.frame(maxHeight: .infinity)
            footer
        }
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .padding(.bottom, 20)
        .frame(width: Self.size.width, height: Self.size.height)
        .background { PanelBackground() }
        .foregroundStyle(theme.ink)
        .environment(\.theme, theme)
        .onChange(of: step, initial: true) { onStep(step) }
    }

    private var title: String {
        switch step {
        case .style: "Hola, esto es Quota"
        case .pets: "¿Quieres mascotas en la pantalla?"
        case .alerts: "¿Quieres que te avise?"
        case .home: "Quota vive aquí arriba"
        }
    }

    private var detail: String {
        switch step {
        case .style: "Te muestra cuánto te queda en Claude y ChatGPT.\nElige el estilo que más te guste."
        case .pets: "Flotan sobre tus apps y te muestran tu cuota.\nCon un clic abren Claude o ChatGPT."
        case .alerts: "Cuando te quede 20%, cuando se acabe\ny cuando se renueve."
        case .home: "Haz clic en los personajes de la barra de menú\npara ver tu cuota. Pruébalo ahora."
        }
    }

    @ViewBuilder private var scene: some View {
        switch step {
        case .style:
            HStack(spacing: 12) {
                ForEach(Provider.allCases) { provider in
                    BuddyView(style: style, provider: provider, remainingPercent: provider == .claude ? 80 : 55)
                        .frame(width: 104, height: 104)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { TileBackground(tint: provider.tint) }
                }
            }
        case .pets: PetsScene(style: style)
        case .alerts: AlertScene()
        case .home: MenuBarScene(style: style)
        }
    }

    @ViewBuilder private var controls: some View {
        switch step {
        case .style:
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: 3), spacing: 4) {
                ForEach(BuddyStyle.allCases.map { Optional($0) } + [nil], id: \.self) { StyleButton(style: $0, buddy: $buddy) }
            }
        case .pets:
            Button { showsPets.toggle() } label: {
                Row(symbol: .pets, title: "Mostrar mascotas", detail: showsPets ? "Arrástralas adonde quieras" : "Puedes cambiarlo después") { Switch(isOn: showsPets) }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .card()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(showsPets ? [.isToggle, .isSelected] : .isToggle)
        case .alerts: alertControls
        case .home:
            Text("Si no ves la barra, lleva el mouse al borde de arriba.\nQuota se abre sola con tu Mac. Puedes cambiarlo en **Más**.")
                .themeFont(11.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var alertControls: some View {
        switch (notifier.permission, notifier.isWaiting) {
        case (.allowed, _):
            HStack(spacing: 6) {
                CenteredSymbol(name: "checkmark", size: 12, weight: .bold, color: Provider.chatGPT.tint)
                Text("Avisos activados").themeFont(13, .semibold)
            }
        case (.blocked, _):
            VStack(spacing: 10) {
                Button("Abrir Ajustes") { notifier.askPermission() }.buttonStyle(ThemedButton(isMain: true)).keyboardShortcut(.defaultAction)
                Text("macOS los tiene apagados. Prende «Permitir notificaciones».").themeFont(11.5).foregroundStyle(.secondary)
            }
        case (_, true): Text("Elige «Permitir» arriba a la derecha").themeFont(13, .semibold)
        case (_, false): Button("Activar avisos") { notifier.askPermission() }.buttonStyle(ThemedButton(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }

    private var footer: some View {
        let isSkipping = step == .alerts && notifier.permission != .allowed
        return HStack {
            Button("Atrás") { move(-1) }.buttonStyle(ThemedButton(isMain: false)).opacity(step == .style ? 0 : 1).disabled(step == .style)
                .accessibilityHidden(step == .style)
            Spacer()
            Button(step == .home ? "Listo" : isSkipping ? "Ahora no" : "Siguiente") {
                // Already answered here, so the panel doesn't ask again.
                if step == .alerts { hidesAlertsNotice = isSkipping }
                step == .home ? onFinish() : move(1)
            }
            .buttonStyle(ThemedButton(isMain: !isSkipping))
            .keyboardShortcut(isSkipping ? nil : .defaultAction)
        }
        .overlay {
            HStack(spacing: 6) {
                ForEach(WelcomeStep.allCases, id: \.self) { Circle().fill(.primary.opacity($0 == step ? 0.8 : 0.18)).frame(width: 6, height: 6) }
            }
            .accessibilityElement()
            .accessibilityLabel("Paso \(step.rawValue + 1) de \(WelcomeStep.allCases.count)")
        }
    }

    private func move(_ steps: Int) {
        guard let next = WelcomeStep(rawValue: step.rawValue + steps) else { return }
        withAnimation(.snappy(duration: 0.25)) { step = next }
    }
}

private struct StyleButton: View {
    let style: BuddyStyle?
    @Binding var buddy: BuddyChoice
    @State private var isHovered = false

    var body: some View {
        let choice = style.map(BuddyChoice.init) ?? .daily
        Button { buddy = choice } label: {
            BuddyOption(style: style, isSelected: buddy == choice, isHighlighted: isHovered).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(style == nil ? "Cambia todos los días" : "")
    }
}

private struct ThemedButton: ButtonStyle {
    let isMain: Bool
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeFont(13, .medium)
            .foregroundStyle(isMain ? theme.surface : theme.ink)
            .padding(.horizontal, 16)
            .frame(minWidth: 84)
            .frame(height: 32)
            .background(theme.ink.opacity((isMain ? 0.88 : 0.08) * (configuration.isPressed ? 0.8 : 1)), in: theme.shape(8))
            .contentShape(.rect)
    }
}

private extension View {
    /// A piece that floats over the background.
    func card() -> some View { modifier(Card()) }
}

private struct Card: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = theme.shape(10)
        content.background {
            shape.fill(theme.surface)
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .overlay { shape.stroke(theme.ink.opacity(theme.outline > 1 ? 0.85 : 0.1), lineWidth: theme.outline) }
        }
    }
}

// MARK: - Scenes

/// A tiny desktop with its menu bar.
private struct Desktop<Bar: View, Content: View>: View {
    @ViewBuilder let bar: Bar
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Spacer()
                bar
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(Copy.time(.now)).monospacedDigit()
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(theme.ink.opacity(0.08))
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(LinearGradient(colors: [Provider.claude.tint.opacity(0.22), Provider.chatGPT.tint.opacity(0.22)], startPoint: .leading, endPoint: .trailing))
        .clipShape(theme.shape(11))
        .overlay { theme.shape(11).stroke(theme.ink.opacity(theme.outline > 1 ? 0.85 : 0.1), lineWidth: theme.outline) }
        .accessibilityHidden(true)
    }
}

private struct PetsScene: View {
    let style: BuddyStyle
    @Environment(\.theme) private var theme

    var body: some View {
        Desktop {} content: {
            VStack(alignment: .leading, spacing: 7) {
                ForEach([110, 150, 130, 70], id: \.self) { Capsule().fill(theme.ink.opacity(0.12)).frame(width: $0, height: 6) }
            }
            .padding(16)
            .frame(width: 200, height: 90, alignment: .topLeading)
            .card()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.leading, 22)
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 6) {
                    ForEach(Provider.allCases) { provider in
                        BuddyView(style: style, provider: provider, remainingPercent: provider == .claude ? 80 : 55).frame(width: 56, height: 56)
                    }
                }
                .padding(16)
            }
        }
    }
}

private struct AlertScene: View {
    var body: some View {
        Desktop {} content: {
            Row(symbol: .alerts, title: "A Claude le queda 20%", detail: "Su límite semanal se renueva mañana") {}
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(width: 270)
                .card()
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }
}

private struct MenuBarScene: View {
    let style: BuddyStyle
    @Environment(\.theme) private var theme

    var body: some View {
        let usage = [Provider.claude: 80.0, .chatGPT: 55].mapValues { left in
            Usage(limits: [UsageLimit(label: "", isGeneral: true, usedPercent: 100 - left, window: nil, resetsAt: nil)], freeResets: nil)
        }
        Desktop {
            Image(nsImage: MenuBarIcon.image(style: style, providers: Provider.allCases, usages: usage)).renderingMode(.template)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.ink.opacity(0.14), in: .rect(cornerRadius: 5))
                .anchorPreference(key: IconCenter.self, value: .bottom) { $0 }
        } content: {
            Color.clear
        }
        .overlayPreferenceValue(IconCenter.self) { center in
            GeometryReader { geometry in
                if let center { BouncingArrow(size: 44).position(x: geometry[center].x, y: geometry[center].y + 42) }
            }
        }
    }
}

private struct IconCenter: PreferenceKey {
    static var defaultValue: Anchor<CGPoint>? { nil }
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}

private struct BouncingArrow: View {
    let size: CGFloat
    @State private var isUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    var body: some View {
        CenteredSymbol(name: "arrow.up", size: size, weight: .bold, color: Provider.claude.tint)
            .offset(y: isUp ? -3 : 4)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.5).repeatForever(), value: isUp)
            .onAppear { isUp = true }
    }
}

/// Floats under the real icon.
private struct MenuBarPointer: View {
    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = Theme(style: buddy.style(on: .now), isDark: colorScheme == .dark)
        VStack(spacing: 6) {
            BouncingArrow(size: 34)
            Text("Haz clic aquí").themeFont(13, .semibold).padding(.horizontal, 12).padding(.vertical, 7).card()
        }
        .padding(10)
        .foregroundStyle(theme.ink)
        .environment(\.theme, theme)
    }
}
