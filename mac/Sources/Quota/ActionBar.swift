import ServiceManagement
import SwiftUI
import UsageKit

struct ActionBar: View {
    static let height: CGFloat = 38

    let store: UsageStore
    @Binding var showsActions: Bool

    var body: some View {
        HStack(spacing: 12) {
            if store.isRefreshing {
                ProgressView().controlSize(.mini)
                Text("Actualizando…").foregroundStyle(.secondary)
            } else if let updatedAt = store.updatedAt {
                Text("Leído \(Copy.time(updatedAt))").foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
            Button { Task { await store.refresh() } } label: { ShortcutLabel(title: "Actualizar", key: "R") }
                .keyboardShortcut("r")
                .disabled(store.isRefreshing)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 14)
            Button { showsActions.toggle() } label: { ShortcutLabel(title: "Más", key: "K") }
                .keyboardShortcut("k")
        }
        .font(.system(size: 11.5))
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: Self.height)
        .background(.primary.opacity(0.045))
        .overlay(alignment: .top) { Rectangle().fill(.primary.opacity(0.09)).frame(height: 1) }
    }
}

struct ActionsMenu: View {
    @Binding var isPresented: Bool

    @State private var sendsAlerts = Preferences.sendsAlerts
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 0) {
            BuddyPicker()
            Rectangle().fill(.primary.opacity(0.09)).frame(height: 1).padding(.vertical, 5)
            ActionRow(title: "Avisarme de la cuota", symbol: "bell", isOn: sendsAlerts) {
                sendsAlerts.toggle()
                Preferences.sendsAlerts = sendsAlerts
            }
            ActionRow(title: "Abrir al iniciar sesión", symbol: "power", isOn: opensAtLogin) {
                try? opensAtLogin ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register()
                opensAtLogin = SMAppService.mainApp.status == .enabled
            }
            ActionRow(title: "Salir de Quota", symbol: "xmark.circle", key: "Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(5)
        .frame(width: 250)
        .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.14)) }
        .shadow(color: .black.opacity(0.3), radius: 14, y: 5)
        .onExitCommand { isPresented = false }
    }
}

private struct BuddyPicker: View {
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
                Image(systemName: "dice").font(.system(size: 20)).foregroundStyle(.secondary)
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

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                preview.frame(height: 34).allowsHitTesting(false)
                Text(title).font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(.primary.opacity(isSelected ? 0.11 : isHovered ? 0.06 : 0), in: .rect(cornerRadius: 7))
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

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
                Text(title)
                Spacer()
                if isOn == true { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)) }
                if let key {
                    Keycap("⌘")
                    Keycap(key)
                }
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(.primary.opacity(isHovered ? 0.09 : 0), in: .rect(cornerRadius: 7))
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

private struct Keycap: View {
    let symbol: String

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        Text(symbol)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 20, height: 19)
            .background(.primary.opacity(0.09), in: .rect(cornerRadius: 5))
            .accessibilityHidden(true)
    }
}
