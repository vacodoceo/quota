import AppKit
import SwiftUI
import UsageKit

/// The window that greets whoever opens Quota for the first time.
@MainActor
final class Welcome: NSObject, NSWindowDelegate {
    private let store: UsageStore
    private let notifier: Notifier
    private let updater: Updater
    private let pets: Pets
    private let progress = WelcomeProgress()
    private var window: NSWindow?
    private var pointer: NSPanel?
    private var panelOpening: (any NSObjectProtocol)?

    init(store: UsageStore, notifier: Notifier, updater: Updater, pets: Pets) {
        self.store = store
        self.pets = pets
        self.notifier = notifier
        self.updater = updater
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
            store: store,
            notifier: notifier,
            updater: updater,
            progress: progress,
            onStep: { [weak self] in self?.arrive(at: $0) },
            onPets: { [weak self] in await self?.movePets(out: $0, spot: $1) }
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

    /// They jump between their picture, at `spot` in the window, and the desktop.
    private func movePets(out: Bool, spot: CGRect) async {
        guard let window, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return Preferences.showsPets = out }
        let onScreen = NSRect(x: window.frame.minX + spot.minX, y: window.frame.maxY - spot.maxY, width: spot.width, height: spot.height)
        if out { await pets.show(from: onScreen) } else { await pets.hide(into: onScreen) }
    }

    // MARK: - Pointing at the menu bar

    private func arrive(at step: WelcomeStep) {
        stopPointing()
        switch step {
        case .style, .accounts, .pets, .alerts: break
        case .home:
            point()
            // Opening the panel is what this step teaches.
            panelOpening = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] notification in
                let opened = (notification.object as? NSWindow).map(ObjectIdentifier.init)
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, opened != ObjectIdentifier(window) else { return }
                    self.progress.step = .done
                }
            }
        case .done:
            Preferences.needsWelcome = false
            celebrate()
            // Nothing left to decide, so it leaves by itself.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(7))
                self?.window?.close()
            }
        }
    }

    private var menuBarIcon: NSWindow? {
        // There is one per screen, plus some that macOS keeps out of sight.
        let icons = NSApp.windows.filter {
            $0.className.contains("StatusBar") && $0.occlusionState.contains(.visible) && $0.screen != nil
        }
        return icons.first { $0.screen == window?.screen } ?? icons.first
    }

    private func point() {
        guard let icon = menuBarIcon, let screen = icon.screen else { return }
        let pointer = Pets.overlay(MenuBarPointer())
        pointer.ignoresMouseEvents = true
        let size = pointer.frame.size
        pointer.setFrameOrigin(NSPoint(
            x: min(icon.frame.midX - size.width / 2, screen.frame.maxX - size.width), y: icon.frame.minY - size.height
        ))
        pointer.orderFrontRegardless()
        self.pointer = pointer
    }

    /// Bursts out of the icon, where whoever just clicked it is looking.
    private func celebrate() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let source = menuBarIcon ?? window, let area = source.screen?.frame
        else { return }
        let origin = CGPoint(x: source.frame.midX - area.minX, y: max(0, area.maxY - source.frame.midY))
        let confetti = Pets.overlay(ThemedConfetti(origin: origin).frame(width: area.width, height: area.height))
        confetti.ignoresMouseEvents = true
        confetti.setFrameOrigin(area.origin)
        confetti.orderFrontRegardless()
        Task {
            try? await Task.sleep(for: .seconds(Confetti.duration))
            confetti.orderOut(nil)
        }
    }

    private func stopPointing() {
        panelOpening.map(NotificationCenter.default.removeObserver)
        panelOpening = nil
        pointer?.orderOut(nil)
        pointer = nil
    }
}

enum WelcomeStep: Int, CaseIterable {
    case style, accounts, pets, alerts, home, done

    /// The last one is the reward, not a step.
    static let counted = allCases.dropLast()
}

@MainActor
@Observable
final class WelcomeProgress {
    var step = WelcomeStep.style
}

struct WelcomeView: View {
    static let size = NSSize(width: 420, height: 500)

    let store: UsageStore
    let notifier: Notifier
    let updater: Updater
    let progress: WelcomeProgress
    let onStep: (WelcomeStep) -> Void
    let onPets: (Bool, CGRect) async -> Void

    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @State private var wantsPets = Preferences.showsPets
    /// They are either in the picture or on the desktop.
    @State private var arePetsOut = Preferences.showsPets
    @State private var arePetsMoving = false
    @State private var petsSpot = CGRect.zero
    @AppStorage(Preferences.hidesAlertsNoticeKey) private var hidesAlertsNotice = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The style the roulette is passing by.
    @State private var rolling: BuddyStyle?
    @State private var roulette: Task<Void, Never>?

    private var step: WelcomeStep { progress.step }
    private var style: BuddyStyle { buddy.style(on: .now) }
    private var connected: [Provider] { Provider.allCases.filter { !store.isHidden($0) && store.isConnected($0) } }
    private var pending: [Provider] { Provider.allCases.filter { !store.isHidden($0) && !store.isConnected($0) } }
    /// Without any account there is nothing to show. A failed read doesn't count, since the user may not be able to fix it.
    private var canContinue: Bool {
        step != .accounts || !connected.isEmpty || pending.contains {
            switch store.problems[$0] {
            case .unexpected, .failed: true
            case .missingTool, .signedOut, .busy, nil: false
            }
        }
    }

    private var accountsHint: String? {
        if pending.isEmpty { return nil }
        if canContinue { return "¿Usas solo una? Sigue con esa. La otra la puedes conectar después." }
        return pending.contains { store.problems[$0] == nil } ? nil : "Conecta al menos una para seguir."
    }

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
        .animation(.snappy(duration: 0.25), value: step)
        .onChange(of: step, initial: true) { onStep(step) }
        .task(id: step) {
            // Notices by itself what gets installed or signed in meanwhile.
            while step == .accounts, !Task.isCancelled {
                await store.refreshBroken()
                try? await Task.sleep(for: store.retryPause)
            }
        }
    }

    private var title: String {
        switch step {
        case .style: "Hola, esto es Quota"
        case .accounts: !pending.isEmpty ? "Conecta tus cuentas" : connected.count == 1 ? "Tu cuenta está conectada" : "Tus cuentas están conectadas"
        case .pets: "¿Quieres mascotas en la pantalla?"
        case .alerts: "¿Quieres que te avise?"
        case .home: "Quota vive aquí arriba"
        case .done: "¡Todo listo!"
        }
    }

    private var detail: String {
        switch step {
        case .style where rolling != nil: "Eligiendo el de hoy…\nMañana te toca otro."
        case .style where buddy == .daily: "Hoy te tocó \(Copy.name(of: style)).\nMañana te toca otro."
        case .style: "Te muestra cuánto te queda en Claude y ChatGPT.\nElige el estilo que más te guste."
        case .accounts: "Solo lee cuánto te queda y cuándo se renueva.\nNo ve tus chats ni tus claves."
        case .pets: "Flotan sobre tus apps y te muestran tu cuota.\nCon un clic abren Claude o ChatGPT."
        case .alerts: "Cuando te quede 20%, cuando se acabe\ny cuando se renueve."
        case .home: "Haz clic en los personajes de la barra de menú\npara ver tu cuota. Pruébalo ahora."
        case .done: "Desde ahora tienes tu cuota a un clic.\nLos personajes también abren Claude y ChatGPT."
        }
    }

    @ViewBuilder private var scene: some View {
        switch step {
        case .style, .done:
            HStack(spacing: 12) {
                ForEach(Provider.allCases) { provider in
                    BuddyView(style: rolling ?? style, provider: provider, remainingPercent: step == .done ? 100 : provider == .claude ? 80 : 55)
                        .environment(\.isStill, rolling != nil)
                        .environment(\.isExcited, step == .done)
                        .frame(width: 104, height: 104)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { TileBackground(tint: provider.tint) }
                }
            }
        case .accounts:
            HStack(spacing: 12) {
                ForEach(Provider.allCases) { provider in
                    BuddyView(style: style, provider: provider, remainingPercent: store.usages[provider]?.keyLimit?.remainingPercent)
                        .frame(width: 104, height: 104)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { TileBackground(tint: provider.tint) }
                        .opacity(store.isHidden(provider) ? 0.35 : 1)
                }
            }
        case .pets: PetsScene(style: style, providers: store.providers, arePetsOut: arePetsOut, spot: $petsSpot)
        case .alerts: AlertScene()
        case .home: MenuBarScene(style: style, store: store, updater: updater)
        }
    }

    @ViewBuilder private var controls: some View {
        switch step {
        case .style:
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: 3), spacing: 4) {
                ForEach(BuddyStyle.allCases.map { Optional($0) } + [nil], id: \.self) { style in
                    let isPicked = buddy == .daily && style == self.style
                    StyleButton(
                        style: style, isSelected: rolling == nil ? buddy == choice(of: style) : style == nil,
                        isPointed: style != nil && (rolling == nil ? isPicked : style == rolling)
                    ) { choose(choice(of: style)) }
                }
            }
        case .accounts:
            VStack(spacing: 8) {
                ForEach(Provider.allCases) { AccountRow(provider: $0, store: store, updater: updater) }
                Text(accountsHint ?? " ")
                    .themeFont(11).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
                    .accessibilityHidden(accountsHint == nil)
            }
        case .pets:
            Button(action: togglePets) {
                Row(symbol: .pets, title: "Mostrar mascotas", detail: wantsPets ? "Arrástralas adonde quieras" : "Puedes cambiarlo después") { Switch(isOn: wantsPets) }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .card()
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(wantsPets ? [.isToggle, .isSelected] : .isToggle)
        case .alerts: alertControls
        case .home:
            Text("Si no ves la barra, lleva el mouse al borde de arriba.\nQuota se abre sola con tu Mac. Puedes cambiarlo en **Más**.")
                .themeFont(11.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
        case .done:
            HStack(spacing: 4) {
                Text("En el panel, cambia todo con").padding(.trailing, 2)
                Keycap("⌘")
                Keycap("K")
            }
            .fixedSize()
            .themeFont(12)
            .foregroundStyle(.secondary)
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

    @ViewBuilder private var footer: some View {
        let isSkipping = step == .alerts && notifier.permission != .allowed
        if step != .done {
            HStack {
                Button("Atrás") { move(-1) }.buttonStyle(ThemedButton(isMain: false)).opacity(step == .style ? 0 : 1).disabled(step == .style)
                    .accessibilityHidden(step == .style)
                Spacer()
                Button(isSkipping ? "Ahora no" : "Siguiente") {
                    // Already answered here, so the panel doesn't ask again.
                    if step == .alerts { hidesAlertsNotice = isSkipping }
                    move(1)
                }
                .buttonStyle(ThemedButton(isMain: !isSkipping))
                .keyboardShortcut(isSkipping ? nil : .defaultAction)
                .disabled(!canContinue)
            }
            .overlay {
                HStack(spacing: 6) {
                    ForEach(WelcomeStep.counted, id: \.self) { Circle().fill(.primary.opacity($0 == step ? 0.8 : 0.18)).frame(width: 6, height: 6) }
                }
                .accessibilityElement()
                .accessibilityLabel("Paso \(step.rawValue + 1) de \(WelcomeStep.counted.count)")
            }
        }
    }

    private func togglePets() {
        guard !arePetsMoving else { return }
        arePetsMoving = true
        wantsPets.toggle()
        Task {
            if wantsPets { arePetsOut = true }
            await onPets(wantsPets, petsSpot)
            arePetsOut = wantsPets
            arePetsMoving = false
        }
    }

    private func choice(of style: BuddyStyle?) -> BuddyChoice { style.map(BuddyChoice.init) ?? .daily }

    private func choose(_ choice: BuddyChoice) {
        roulette?.cancel()
        rolling = nil
        guard choice == .daily, !reduceMotion else { return buddy = choice }
        let styles = BuddyStyle.allCases
        let stops = 2 * styles.count + styles.firstIndex(of: choice.style(on: .now))!
        rolling = styles[0]
        roulette = Task {
            for stop in 0...stops {
                rolling = styles[stop % styles.count]
                // Slower and slower until it lands.
                try? await Task.sleep(for: .seconds(0.06 + 0.3 * pow(Double(stop) / Double(stops), 3)))
                if Task.isCancelled { return }
            }
            buddy = .daily
            rolling = nil
        }
    }

    private func move(_ steps: Int) {
        if rolling != nil {
            roulette?.cancel()
            rolling = nil
            buddy = .daily
        }
        guard let next = WelcomeStep(rawValue: step.rawValue + steps) else { return }
        progress.step = next
    }
}

private struct StyleButton: View {
    let style: BuddyStyle?
    let isSelected: Bool
    let isPointed: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            BuddyOption(style: style, dailyTitle: "Al azar cada día", isSelected: isSelected, isHighlighted: isPointed || isHovered).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// Whether Quota can read a provider, and what to do when it can't.
private struct AccountRow: View {
    let provider: Provider
    let store: UsageStore
    let updater: Updater

    var body: some View {
        let usage = store.usages[provider]
        let problem = store.problems[provider]
        let isHidden = store.isHidden(provider)
        Row(symbol: problem == .missingTool ? .install : .signIn, provider: provider, title: provider.name, detail: detail(isHidden: isHidden)) {
            HStack(spacing: 6) {
                if isHidden {
                    chip("Sí lo uso", isMain: false) { store.toggle(provider) }
                } else {
                    switch problem {
                    case .missingTool: solve("Instalar")
                    case .signedOut: solve("Conectar")
                    case .unexpected: solve("Actualizar")
                    case .failed: notUsed
                    case .busy, nil:
                        if let limit = usage?.keyLimit { Text(Copy.percent(limit.remainingPercent)).themeFont(13, .semibold).monospacedDigit() }
                        if usage != nil { CenteredSymbol(name: "checkmark", size: 12, weight: .bold, color: provider.tint).frame(width: 14, height: 14) }
                    }
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .card()
    }

    private func detail(isHidden: Bool) -> String {
        if isHidden { return "No lo usas" }
        if store.isFollowing(provider) { return Copy.waiting }
        return switch store.problems[provider] {
        case .missingTool: "Falta \(provider.toolName)"
        case .signedOut: "Falta iniciar sesión"
        case .unexpected: Copy.update(provider, isQuotaOutdated: updater.hasNewVersion).title
        case .failed: "No pude leerlo. Reintentando…"
        case .busy, nil: store.usages[provider] != nil ? "Conectado con \(provider.toolName)" : store.problems[provider] == nil ? "Revisando…" : "El dato llega en unos minutos"
        }
    }

    @ViewBuilder private func solve(_ title: String) -> some View {
        let isFollowing = store.isFollowing(provider)
        if !isFollowing { notUsed }
        chip(title, isMain: !isFollowing) { store.solve(provider, with: updater) }
    }

    /// The last one always stays, and a missing one already hides by itself.
    @ViewBuilder private var notUsed: some View {
        if store.providers.count > 1 { chip("No lo uso", isMain: false) { store.toggle(provider) } }
    }

    private func chip(_ title: String, isMain: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Chip(title: title, isOn: isMain, inkOpacity: 0.85, isHighlighted: false).contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title): \(provider.name)")
    }
}

private struct ThemedButton: ButtonStyle {
    let isMain: Bool
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeFont(13, .medium)
            .foregroundStyle(isMain ? theme.surface : theme.ink)
            .padding(.horizontal, 16)
            .frame(minWidth: 84)
            .frame(height: 32)
            .background(theme.ink.opacity((isMain ? 0.88 : 0.08) * (configuration.isPressed ? 0.8 : 1)), in: theme.shape(8))
            .opacity(isEnabled ? 1 : 0.3)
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
    let providers: [Provider]
    let arePetsOut: Bool
    @Binding var spot: CGRect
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
                    ForEach(providers) { provider in
                        BuddyView(style: style, provider: provider, remainingPercent: provider == .claude ? 80 : 55).frame(width: 60, height: 60)
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spot = $0 }
                .opacity(arePetsOut ? 0 : 1)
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

/// The real panel, open and smaller. The arrow is outside, under the real icon.
private struct MenuBarScene: View {
    private static let scale = 0.6

    let style: BuddyStyle
    let store: UsageStore
    let updater: Updater
    @Environment(\.theme) private var theme

    var body: some View {
        Desktop {
            Image(nsImage: MenuBarIcon.image(style: style, providers: store.providers, usages: store.usages)).renderingMode(.template)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(theme.ink.opacity(0.14), in: .rect(cornerRadius: 5))
        } content: {
            Color.clear.overlay(alignment: .topTrailing) {
                PanelQuotas(store: store, updater: updater, now: .now)
                    .frame(width: PanelView.width)
                    .fixedSize()
                    .background { PanelBackground() }
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).stroke(theme.ink.opacity(0.15)) }
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                    .scaleEffect(Self.scale, anchor: .topTrailing)
                    .padding(.top, 4)
                    .padding(.trailing, 10)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct BouncingArrow: View {
    @State private var isUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    var body: some View {
        CenteredSymbol(name: "arrow.up", size: 34, weight: .bold, color: Provider.claude.tint)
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
            BouncingArrow()
            Text("Haz clic aquí").themeFont(13, .semibold).padding(.horizontal, 12).padding(.vertical, 7).card()
        }
        .padding(10)
        .foregroundStyle(theme.ink)
        .environment(\.theme, theme)
    }
}

private struct ThemedConfetti: View {
    let origin: CGPoint
    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)

    var body: some View { Confetti(origin: origin).environment(\.theme, Theme(style: buddy.style(on: .now))) }
}
