import ServiceManagement
import SwiftUI
import UsageKit

struct PanelView: View {
    let store: UsageStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 12) {
                headline(now: context.date)
                ForEach(Provider.allCases) { ProviderCard(provider: $0, store: store, now: context.date) }
                FooterView(store: store)
            }
            .padding(16)
        }
        .frame(width: 340)
        .fontDesign(.rounded)
    }

    private func headline(now: Date) -> some View {
        let (title, detail) = Copy.headline(for: store, now: now)
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 26, weight: .heavy))
            Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 2)
    }
}

private struct ProviderCard: View {
    let provider: Provider
    let store: UsageStore
    let now: Date

    var body: some View {
        let usage = store.usages[provider]
        let remaining = usage?.tightestLimit?.remainingPercent

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BuddyView(provider: provider, remainingPercent: remaining).frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 0) {
                    Text(provider.name).font(.title3.weight(.bold))
                    Text(Copy.mood(Mood(remainingPercent: remaining))).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Link(destination: provider.usagePage) { Image(systemName: "arrow.up.right").fontWeight(.semibold) }
                    .foregroundStyle(.secondary)
                    .help("Abrir la página de uso")
                    .accessibilityLabel("Abrir la página de uso de \(provider.name)")
            }
            if let error = store.errors[provider] {
                Text(LocalizedStringKey(error))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let usage {
                ForEach(usage.limits) { LimitRow(limit: $0, tint: provider.tint, now: now) }
                if let resets = usage.freeResets { FreeResetsRow(resets: resets, tint: provider.tint, now: now) }
            }
            if provider == .claude { claudeResets }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(provider.tint.opacity(isSuggested ? 0.18 : 0.07), in: .rect(cornerRadius: 20))
        .overlay {
            if isSuggested { RoundedRectangle(cornerRadius: 20).strokeBorder(provider.tint, lineWidth: 2) }
        }
    }

    private var isSuggested: Bool { store.suggestion?.provider == provider }

    @ViewBuilder private var claudeResets: some View {
        switch store.claudeResets {
        case .known(let resets):
            FreeResetsRow(resets: resets, tint: provider.tint, now: now)
        case .unread, .asking:
            note("Buscando resets gratis. macOS puede pedirte permiso.")
        case .failed(let reason):
            note("Resets gratis: \(reason)")
        case .off:
            HStack {
                note("Resets gratis apagados")
                Spacer()
                Button("Prender") { store.readsClaudeResets = true }.controlSize(.small)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(LocalizedStringKey(text))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FreeResetsRow: View {
    let resets: FreeResets
    let tint: Color
    let now: Date

    var body: some View {
        if resets.available > 0 {
            HStack(spacing: 7) {
                HStack(spacing: -5) {
                    ForEach(0..<min(resets.available, 4), id: \.self) { index in
                        Image(systemName: "ticket.fill").rotationEffect(.degrees(index.isMultiple(of: 2) ? -14 : 8))
                    }
                }
                Text(Copy.freeResets(resets, now: now))
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
        } else {
            Label(Copy.freeResets(resets, now: now), systemImage: "ticket").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct LimitRow: View {
    let limit: UsageLimit
    let tint: Color
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.label).font(.callout.weight(.medium))
                Spacer()
                Text(Copy.percent(limit.remainingPercent)).font(.title3.weight(.bold)).monospacedDigit()
            }
            QuotaBar(
                quota: limit.remainingPercent / 100,
                time: limit.remainingTimeFraction(at: now),
                tint: limit.remainingPercent <= 20 ? .red : tint
            )
            Text(Copy.renewal(of: limit, now: now)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar is the quota left and the tick is the time left: a bar past the tick means there is quota to spare.
private struct QuotaBar: View {
    let quota: Double
    let time: Double?
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: 8)
                Capsule().fill(tint).frame(width: geometry.size.width * quota, height: 8)
                if let time {
                    Capsule()
                        .fill(.primary)
                        .frame(width: 3)
                        .offset(x: geometry.size.width * time - 1.5)
                }
            }
        }
        .frame(height: 14)
        .help("La marca es el tiempo que queda. Si la barra la pasa, te sobra cuota.")
    }
}

private struct FooterView: View {
    @Bindable var store: UsageStore
    @State private var sendsAlerts = Preferences.sendsAlerts
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        HStack {
            if let updatedAt = store.updatedAt {
                Text("Actualizado \(Copy.time(updatedAt))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            } else {
                Button("Actualizar", systemImage: "arrow.clockwise") { Task { await store.refreshAll() } }
                    .keyboardShortcut("r")
            }
            Menu {
                Toggle("Avisarme de la cuota", isOn: $sendsAlerts)
                Toggle("Ver resets gratis de Claude", isOn: $store.readsClaudeResets)
                Toggle("Abrir al iniciar sesión", isOn: $opensAtLogin)
                Divider()
                Button("Salir de Cuota") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Opciones")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .menuStyle(.borderlessButton)
        .onChange(of: sendsAlerts) { _, enabled in Preferences.sendsAlerts = enabled }
        .onChange(of: opensAtLogin) { _, enabled in
            try? enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
