import ServiceManagement
import SwiftUI
import UsageKit

struct ActionBar: View {
    static let height: CGFloat = 38

    let store: UsageStore
    @Binding var showsActions: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            if store.isRefreshing {
                ProgressView().controlSize(.mini)
                Text("Actualizando…").foregroundStyle(.secondary)
            } else if let updatedAt = store.updatedAt {
                Text("Leído \(Copy.time(updatedAt))").foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
            Button { Task { await store.refresh(isForced: true) } } label: { ShortcutLabel(title: "Actualizar", key: "R") }
                .keyboardShortcut("r")
                .disabled(store.isRefreshing)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 14)
            Button { showsActions.toggle() } label: { ShortcutLabel(title: "Más", key: "K") }
                .keyboardShortcut("k")
        }
        .themeFont(11.5)
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: Self.height)
        .background(theme.ink.opacity(0.045))
        .overlay(alignment: .top) { Hairline() }
    }
}

private enum MenuItem: Hashable {
    case buddy(BuddyChoice), provider(Provider), alert(QuotaAlert.Kind), allowAlerts, openAtLogin, updateByItself, checkForUpdates, quit

    static let buddies = BuddyStyle.allCases.map { MenuItem.buddy(BuddyChoice($0)) } + [.buddy(.daily)]
    static let buddyColumns = 3

    /// As they are laid out, for the arrow keys.
    static func rows(canAlert: Bool) -> [[MenuItem]] {
        stride(from: 0, to: buddies.count, by: buddyColumns).map {
            Array(buddies[$0..<min($0 + buddyColumns, buddies.count)])
        } + [Provider.allCases.map(MenuItem.provider), canAlert ? QuotaAlert.Kind.allCases.map(MenuItem.alert) : [.allowAlerts], [.openAtLogin], [.updateByItself, .checkForUpdates], [.quit]]
    }
}

/// The item under the pointer or the arrow keys, whichever moved last.
private struct MenuCursor {
    private(set) var item: MenuItem
    var rows = MenuItem.rows(canAlert: true) {
        didSet { if !rows.joined().contains(item) { point(at: rows[0][0]) } }
    }
    /// Survives rows with a single item, so going down and back up returns to the same place.
    private var column = 0

    init(_ item: MenuItem) {
        self.item = item
        point(at: item)
    }

    mutating func point(at item: MenuItem) {
        self.item = item
        if let row = rows.first(where: { $0.contains(item) }), row.count > 1 { column = row.firstIndex(of: item)! }
    }

    mutating func move(rows: Int = 0, columns: Int = 0) {
        let all = self.rows
        let row = all.firstIndex { $0.contains(item) }!
        if columns != 0 {
            let next = all[row].firstIndex(of: item)! + columns
            if all[row].indices.contains(next) { point(at: all[row][next]) }
        } else {
            let target = all[(row + rows + all.count) % all.count]
            item = target[min(column, target.count - 1)]
        }
    }
}

struct ActionsMenu: View {
    let store: UsageStore
    let notifier: Notifier
    let updater: Updater
    @Binding var isPresented: Bool
    @Environment(\.theme) private var theme

    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var cursor = MenuCursor(MenuItem.buddies[0])

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: MenuItem.buddyColumns), spacing: 4) {
                ForEach(BuddyStyle.allCases) { style in
                    item(.buddy(BuddyChoice(style))) { BuddyOption(style: style, isSelected: buddy == BuddyChoice(style), isHighlighted: $0) }
                }
                item(.buddy(.daily)) { BuddyOption(style: nil, isSelected: buddy == .daily, isHighlighted: $0) }
                    .help("Cambia todos los días")
            }
            Hairline().padding(.vertical, 5)
            ChipRow(title: "Mostrar", symbol: "eye") {
                ForEach(Provider.allCases) { provider in
                    let isShown = store.providers.contains(provider)
                    item(.provider(provider)) { Chip(title: provider.name, isOn: isShown, isHighlighted: $0) }
                        .help(isShown ? "Esconder \(provider.name)" : "Mostrar \(provider.name)")
                        .accessibilityAddTraits(isShown ? .isSelected : [])
                }
            }
            ChipRow(title: "Avisar", symbol: "bell") {
                if notifier.needsPermission {
                    item(.allowAlerts) { Chip(title: "Activar…", isOn: true, isHighlighted: $0) }
                        .help("macOS todavía no deja que Quota te avise")
                } else {
                    ForEach(QuotaAlert.Kind.allCases) { kind in
                        item(.alert(kind)) { AlertToggle(kind: kind, isHighlighted: $0) }
                    }
                }
            }
            item(.openAtLogin) { ActionRow(title: "Abrir al iniciar sesión", symbol: "power", isOn: opensAtLogin, isHighlighted: $0) }
            ChipRow(title: "Versión \(Bundle.main.version ?? "")", symbol: "arrow.down.circle") {
                item(.updateByItself) { Chip(title: "Automática", isOn: updater.isAutomatic, isHighlighted: $0) }
                    .help("Instalar las versiones nuevas sin preguntar")
                    .accessibilityAddTraits(updater.isAutomatic ? .isSelected : [])
                item(.checkForUpdates) { Chip(title: "Buscar", isOn: false, inkOpacity: 0.85, isHighlighted: $0) }
                    .help("Buscar una versión nueva ahora")
            }
            item(.quit) { ActionRow(title: "Salir de Quota", symbol: "xmark.circle", key: "Q", isHighlighted: $0) }
                .keyboardShortcut("q")
        }
        .padding(5)
        .frame(width: 280)
        .background {
            let shape = theme.shape(10)
            shape.fill(theme.surface)
                .shadow(color: .black.opacity(0.3), radius: 14, y: 5)
                .overlay { shape.stroke(theme.ink.opacity(theme.outline > 1 ? 0.85 : 0.14), lineWidth: theme.outline) }
        }
        .background { MenuKeyReader(onKey: press) }
        .onAppear { cursor.point(at: .buddy(buddy)) }
        .onChange(of: notifier.needsPermission, initial: true) { cursor.rows = MenuItem.rows(canAlert: !notifier.needsPermission) }
    }

    private func item(_ item: MenuItem, @ViewBuilder label: (Bool) -> some View) -> some View {
        Button { choose(item) } label: { label(cursor.item == item).contentShape(.rect) }
            .buttonStyle(.plain)
            .onHover { if $0 { cursor.point(at: item) } }
    }

    private func press(_ key: MenuKey) {
        switch key {
        case .up: cursor.move(rows: -1)
        case .down: cursor.move(rows: 1)
        case .left: cursor.move(columns: -1)
        case .right: cursor.move(columns: 1)
        case .choose: choose(cursor.item)
        case .close: isPresented = false
        }
    }

    private func choose(_ item: MenuItem) {
        switch item {
        case .buddy(let choice): buddy = choice
        case .provider(let provider): store.toggle(provider)
        case .alert(let kind): Preferences.toggle(kind)
        case .allowAlerts: notifier.askPermission()
        case .openAtLogin:
            try? opensAtLogin ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register()
            opensAtLogin = SMAppService.mainApp.status == .enabled
        case .updateByItself: updater.toggleAutomatic()
        case .checkForUpdates:
            isPresented = false
            updater.check()
        case .quit: NSApp.terminate(nil)
        }
    }
}

/// Turns one kind of notification on or off.
private struct AlertToggle: View {
    let kind: QuotaAlert.Kind
    let isHighlighted: Bool

    @AppStorage private var isOn: Bool

    init(kind: QuotaAlert.Kind, isHighlighted: Bool) {
        self.kind = kind
        self.isHighlighted = isHighlighted
        _isOn = AppStorage(wrappedValue: true, Preferences.alertKey(kind))
    }

    var body: some View {
        let (title, help) = switch kind {
        case .low: ("20%", "Avisar cuando quede 20%")
        case .exhausted: ("0%", "Avisar cuando se acabe")
        case .renewed: ("Al renovar", "Avisar cuando se renueve")
        }
        Chip(title: title, isOn: isOn, isHighlighted: isHighlighted)
            .help(help)
            .accessibilityLabel(help)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct Chip: View {
    let title: String
    let isOn: Bool
    var inkOpacity = 0.55
    let isHighlighted: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        Text(title)
            .themeFont(11, .medium)
            .fixedSize()
            .foregroundStyle(isOn ? theme.surface : theme.ink.opacity(inkOpacity))
            .padding(.horizontal, 7)
            .frame(height: 21)
            .background(theme.ink.opacity(isOn ? 0.85 : 0.08), in: theme.shape(5))
            .overlay {
                if isHighlighted { theme.shape(7).stroke(theme.ink.opacity(0.6), lineWidth: 1.5).padding(-2.5) }
            }
    }
}

struct BuddyOption: View {
    /// `nil` is a different one each day.
    let style: BuddyStyle?
    var dailyTitle = "Al azar"
    let isSelected: Bool
    let isHighlighted: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        let title = style.map(Copy.name) ?? dailyTitle
        VStack(spacing: 5) {
            preview.frame(height: 34).allowsHitTesting(false)
            Text(title).themeFont(11, isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(.primary.opacity(isSelected ? 0.11 : isHighlighted ? 0.06 : 0), in: theme.shape(7))
        .overlay {
            if isHighlighted { theme.shape(7).stroke(theme.ink.opacity(0.6), lineWidth: 1.5).padding(0.75) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var preview: some View {
        if let style {
            HStack(spacing: 4) {
                ForEach(Provider.allCases) { provider in
                    BuddyView(style: style, provider: provider, remainingPercent: 70).frame(width: 30, height: 30)
                }
            }
            .environment(\.isStill, true)
        } else {
            CenteredSymbol(name: "dice", size: 20, weight: .regular, color: theme.ink.opacity(0.6))
        }
    }
}

/// The menu has to fit over the shortest panel, the one without any CLI connected.
private let actionHeight: CGFloat = 29

/// A row whose choices are chips.
private struct ChipRow<Chips: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let chips: Chips

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            CenteredSymbol(name: symbol, size: 12.5, weight: .regular, color: theme.ink.opacity(0.6))
                .frame(width: 18, height: 18)
                .padding(.trailing, 3)
            Text(title).themeFont(12.5).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            chips
        }
        .padding(.horizontal, 8)
        .frame(height: actionHeight)
    }
}

private struct ActionRow: View {
    let title: String
    let symbol: String
    var isOn: Bool?
    var key: String?
    let isHighlighted: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            CenteredSymbol(name: symbol, size: 12.5, weight: .regular, color: theme.ink.opacity(0.6)).frame(width: 18, height: 18)
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if isOn == true { CenteredSymbol(name: "checkmark", size: 10, weight: .semibold, color: theme.ink).frame(width: 14, height: 14) }
            if let key {
                Keycap("⌘")
                Keycap(key)
            }
        }
        .themeFont(12.5)
        .padding(.horizontal, 8)
        .frame(height: actionHeight)
        .background(.primary.opacity(isHighlighted ? 0.11 : 0), in: theme.shape(7))
        .accessibilityAddTraits(isOn == true ? .isSelected : [])
    }
}

private struct ShortcutLabel: View {
    let title: String
    let key: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title).fontWeight(.medium).padding(.trailing, 2)
            Keycap("⌘")
            Keycap(key)
        }
        .fixedSize()
        .contentShape(.rect)
    }
}

private extension Bundle {
    var version: String? { infoDictionary?["CFBundleShortVersionString"] as? String }
}
