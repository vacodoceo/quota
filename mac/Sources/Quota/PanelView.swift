import SwiftUI
import UsageKit

struct PanelView: View {
    static let width: CGFloat = 360

    let store: UsageStore
    let notifier: Notifier
    let updater: Updater

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Preferences.buddyKey) private var buddy = BuddyChoice(.minimal)
    @State private var showsActions = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let theme = Theme(style: buddy.style(on: context.date), isDark: colorScheme == .dark)
            panel(now: context.date).environment(\.theme, theme).foregroundStyle(theme.ink)
        }
        .frame(width: Self.width)
        // The panel keeps its state while closed.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in showsActions = false }
    }

    private func panel(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelQuotas(store: store, updater: updater, now: now)
            PetsRow()
            AlertsNotice(notifier: notifier)
            ActionBar(store: store, showsActions: $showsActions)
        }
        .background { PanelBackground() }
        .overlay {
            if showsActions {
                Color.black.opacity(0.001).onTapGesture { showsActions = false }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if showsActions {
                ActionsMenu(store: store, notifier: notifier, updater: updater, isPresented: $showsActions).padding(.trailing, 8).padding(.bottom, ActionBar.height + 3)
            }
        }
    }
}

/// The characters and every limit. The welcome window shows it too.
struct PanelQuotas: View {
    let store: UsageStore
    let updater: Updater
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(store.providers) { ProviderTile(provider: $0, store: store, now: now) }
            }
            .padding(14)
            Hairline()
            VStack(alignment: .leading, spacing: 0) {
                ForEach(store.providers) { ProviderSection(provider: $0, store: store, updater: updater, now: now) }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }
}

private struct ProviderTile: View {
    let provider: Provider
    let store: UsageStore
    let now: Date

    @Environment(\.theme) private var theme

    var body: some View {
        let usage = store.usages[provider]
        let suggestion = store.suggestion.flatMap { $0.provider == provider ? $0 : nil }
        let isAlone = store.providers.count == 1

        Button(action: provider.openApp) {
            VStack(alignment: .leading, spacing: 8) {
                BuddyView(
                    style: theme.style, provider: provider, remainingPercent: usage?.keyLimit?.remainingPercent
                )
                    .frame(width: isAlone ? 100 : 80, height: isAlone ? 100 : 80)
                    .frame(maxWidth: .infinity)
                    .frame(height: isAlone ? 132 : 108)
                    .background { TileBackground(tint: provider.tint) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(provider.name).themeFont(13, .semibold).fixedSize()
                        Spacer(minLength: 0)
                        if let suggestion {
                            Text(Copy.shortRenewal(on: suggestion.resetsAt))
                                .themeFont(10, .medium)
                                .foregroundStyle(theme.style == .sticker ? .white : provider.tint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(provider.tint.opacity(theme.style == .sticker ? 1 : 0.17), in: theme.shape(5))
                        }
                    }
                    Text(Copy.summary(
                        usage: usage, problem: store.problems[provider], suggestion: suggestion, now: now
                    ))
                    .themeFont(11.5)
                    .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Abrir \(provider.name)")
        .contextMenu { Link("Ver página de uso", destination: provider.usagePage) }
    }
}

private struct ProviderSection: View {
    let provider: Provider
    let store: UsageStore
    let updater: Updater
    let now: Date

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(provider.name)
                Spacer()
                if store.usages[provider] != nil { Text("Te queda") }
            }
            .themeFont(11, .medium)
            .foregroundStyle(.secondary)
            .padding(.top, 10)
            .padding(.bottom, 2)

            switch store.problems[provider] {
            case .missingTool:
                Row(symbol: .install, provider: provider, title: "Falta \(provider.toolName)", detail: waiting ?? "Se instala en la Terminal") {
                    HStack(spacing: 6) {
                        if waiting == nil { chip("Guía", isMain: false) { NSWorkspace.shared.open(provider.installPage) } }
                        solve("Instalar")
                    }
                }
            case .signedOut:
                Row(symbol: .signIn, provider: provider, title: "Sin sesión", detail: waiting ?? "En \(provider.toolName)") {
                    HStack(spacing: 6) {
                        if waiting == nil { notUsed }
                        solve("Conectar")
                    }
                }
            case .unexpected:
                let update = Copy.update(provider, isQuotaOutdated: updater.hasNewVersion)
                Row(symbol: .install, provider: provider, title: update.title, detail: waiting ?? update.detail) {
                    solve("Actualizar")
                }
            case .busy:
                Text(Copy.busy(provider, readAt: store.readAt[provider]))
                    .themeFont(11)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            case .failed(let error):
                HStack(spacing: 10) {
                    Text(LocalizedStringKey(error))
                        .themeFont(11.5)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    notUsed
                }
                .padding(.vertical, 5)
            case nil: EmptyView()
            }
            if let usage = store.usages[provider] {
                ForEach(usage.limits) { limit in
                    Row(symbol: symbol(for: limit), provider: provider, title: limit.label,
                        detail: Copy.renewal(on: limit.resetsAt, now: now)) {
                        QuotaBar(
                            quota: limit.remainingPercent / 100,
                            tint: limit.remainingPercent <= 20 ? .red : provider.tint
                        )
                        Text(Copy.percent(limit.remainingPercent))
                            .themeFont(13, .semibold)
                            .monospacedDigit()
                            .fixedSize()
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }
            if let limit = store.usages[provider]?.keyLimit, !limit.isGeneral {
                Text("\(provider.name) no informó un límite general para tu cuenta.")
                    .themeFont(11)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            }
            if let resets = store.usages[provider]?.freeResets {
                Row(symbol: .resets, provider: provider, title: "Resets gratis", detail: expiration(of: resets)) {
                    Text(resets.available == 0 ? "Ninguno" : "\(resets.available)")
                        .themeFont(13, resets.available == 0 ? .regular : .semibold)
                        .foregroundStyle(resets.available == 0 ? .secondary : .primary)
                }
            }
        }
    }

    private var waiting: String? { store.isFollowing(provider) ? Copy.waiting : nil }

    private func solve(_ title: String) -> some View {
        chip(title, isMain: waiting == nil) { store.solve(provider, with: updater) }
    }

    @ViewBuilder private var notUsed: some View {
        if store.providers.count > 1 { chip("No lo uso", isMain: false) { store.toggle(provider) } }
    }

    private func chip(_ title: String, isMain: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Chip(title: title, isOn: isMain, inkOpacity: 0.85, isHighlighted: false).contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title): \(provider.name)")
    }

    private func expiration(of resets: FreeResets) -> String? {
        guard resets.available > 0, let date = resets.nextExpiresAt else { return nil }
        return "\(resets.available == 1 ? "Vence" : "El próximo vence") \(Copy.day(date))"
    }

    private func symbol(for limit: UsageLimit) -> RowSymbol {
        if !limit.isGeneral { return .model }
        return (limit.window ?? 0) < 86400 ? .hours : .days
    }
}

struct Row<Accessory: View>: View {
    let symbol: RowSymbol
    var provider: Provider?
    let title: String
    let detail: String?
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 9) {
            RowIcon(symbol: symbol, provider: provider)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).themeFont(13, .medium)
                if let detail { Text(detail).themeFont(11).foregroundStyle(.secondary).minimumScaleFactor(0.8) }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            accessory
        }
        .frame(height: 40)
        .accessibilityElement(children: .combine)
    }
}
