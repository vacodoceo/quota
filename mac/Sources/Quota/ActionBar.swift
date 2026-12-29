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

struct ActionsMenu: View {
    @Binding var isPresented: Bool
    @Environment(\.theme) private var theme

    @AppStorage(Preferences.showsPetsKey) private var showsPets = false
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 0) {
            BuddyPicker()
            Hairline().padding(.vertical, 5)
            ActionRow(title: "Mascotas en la pantalla", symbol: "pin", isOn: showsPets) { showsPets.toggle() }
            AlertsRow()
            ActionRow(title: "Abrir al iniciar sesión", symbol: "power", isOn: opensAtLogin) {
                try? opensAtLogin ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register()
                opensAtLogin = SMAppService.mainApp.status == .enabled
            }
            ActionRow(title: "Salir de Quota", symbol: "xmark.circle", key: "Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(5)
        .frame(width: 250)
        .background {
            let shape = theme.shape(10)
            shape.fill(theme.surface)
                .shadow(color: .black.opacity(0.3), radius: 14, y: 5)
                .overlay { shape.stroke(theme.ink.opacity(theme.outline > 1 ? 0.85 : 0.14), lineWidth: theme.outline) }
        }
        .onExitCommand { isPresented = false }
    }
}

/// Which quota changes send a notification.
private struct AlertsRow: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            CenteredSymbol(name: "bell", size: 12.5, weight: .regular, color: theme.ink.opacity(0.6))
                .frame(width: 18, height: 18)
                .padding(.trailing, 3)
            Text("Avisar").themeFont(12.5)
            Spacer(minLength: 0)
            ForEach(QuotaAlert.Kind.allCases) { AlertToggle(kind: $0) }
        }
        .padding(.horizontal, 8)
        .frame(height: 32)
    }
}

private struct AlertToggle: View {
    let kind: QuotaAlert.Kind

    @AppStorage private var isOn: Bool
    @Environment(\.theme) private var theme

    init(kind: QuotaAlert.Kind) {
        self.kind = kind
        _isOn = AppStorage(wrappedValue: true, Preferences.alertKey(kind))
    }

    var body: some View {
        let (title, help) = switch kind {
        case .low: ("20%", "Avisar cuando quede 20%")
        case .exhausted: ("0%", "Avisar cuando se acabe")
        case .renewed: ("Al renovar", "Avisar cuando se renueve")
        }
        Button { isOn.toggle() } label: {
            Text(title)
                .themeFont(11, .medium)
                .fixedSize()
                .foregroundStyle(isOn ? theme.surface : theme.ink.opacity(0.55))
                .padding(.horizontal, 7)
                .frame(height: 21)
                .background(theme.ink.opacity(isOn ? 0.85 : 0.08), in: theme.shape(5))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct BuddyPicker: View {
    @Environment(\.theme) private var theme
    @AppStorage(Preferences.buddyKey) private var choice = BuddyChoice(.minimal)

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: 3), spacing: 4) {
            ForEach(BuddyStyle.allCases) { style in
                BuddyOption(title: Copy.name(of: style), isSelected: choice == BuddyChoice(style)) {
                    choice = BuddyChoice(style)
                } preview: {
                    HStack(spacing: 4) {
                        ForEach(Provider.allCases) { provider in
                            BuddyView(style: style, provider: provider, remainingPercent: 70).frame(width: 30, height: 30)
                        }
                    }
                    .environment(\.isStill, true)
                }
            }
            BuddyOption(title: "Al azar", isSelected: choice == .daily) { choice = .daily } preview: {
                CenteredSymbol(name: "dice", size: 20, weight: .regular, color: theme.ink.opacity(0.6))
            }
            .help("Cambia todos los días")
        }
    }
}

private struct BuddyOption<Preview: View>: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let preview: Preview

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                preview.frame(height: 34).allowsHitTesting(false)
                Text(title).themeFont(11, isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(.primary.opacity(isSelected ? 0.11 : isHovered ? 0.06 : 0), in: theme.shape(7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ActionRow: View {
    let title: String
    let symbol: String
    var isOn: Bool?
    var key: String?
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CenteredSymbol(name: symbol, size: 12.5, weight: .regular, color: theme.ink.opacity(0.6)).frame(width: 18, height: 18)
                Text(title)
                Spacer()
                if isOn == true { CenteredSymbol(name: "checkmark", size: 10, weight: .semibold, color: theme.ink).frame(width: 14, height: 14) }
                if let key {
                    Keycap("⌘")
                    Keycap(key)
                }
            }
            .themeFont(12.5)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(.primary.opacity(isHovered ? 0.09 : 0), in: theme.shape(7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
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
