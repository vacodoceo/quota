import SwiftUI
import UsageKit

struct PanelView: View {
    let store: UsageStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var showsActions = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Provider.allCases) { ProviderTile(provider: $0, store: store, now: context.date) }
                }
                .padding(14)
                Hairline()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Provider.allCases) { ProviderSection(provider: $0, store: store, now: context.date) }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                ActionBar(store: store, showsActions: $showsActions)
            }
        }
        .frame(width: 360)
        .background(colorScheme == .dark ? Color(white: 0.11) : Color(white: 0.98))
        .overlay {
            if showsActions {
                Color.black.opacity(0.001).onTapGesture { showsActions = false }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if showsActions {
                ActionsMenu(isPresented: $showsActions).padding(.trailing, 8).padding(.bottom, ActionBar.height + 6)
            }
        }
    }
}

private struct ProviderTile: View {
    let provider: Provider
    let store: UsageStore
    let now: Date

    var body: some View {
        let usage = store.usages[provider]
        let suggestion = store.suggestion.flatMap { $0.provider == provider ? $0 : nil }

        Link(destination: provider.usagePage) {
            VStack(alignment: .leading, spacing: 8) {
                BuddyView(provider: provider, remainingPercent: usage?.keyLimit?.remainingPercent)
                    .frame(width: 80, height: 80)
                    .frame(maxWidth: .infinity)
                    .frame(height: 108)
                    .background(provider.tint.opacity(0.13), in: .rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(provider.name).font(.system(size: 13, weight: .semibold)).fixedSize()
                        Spacer(minLength: 0)
                        if let suggestion {
                            Text(Copy.shortRenewal(on: suggestion.resetsAt))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(provider.tint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(provider.tint.opacity(0.17), in: .rect(cornerRadius: 5))
                        }
                    }
                    Text(Copy.summary(
                        usage: usage, error: store.errors[provider], isSuggested: suggestion != nil, now: now
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Abrir la página de uso de \(provider.name)")
    }
}

private struct ProviderSection: View {
    let provider: Provider
    let store: UsageStore
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(provider.name)
                Spacer()
                if store.usages[provider] != nil { Text("Te queda") }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.top, 10)
            .padding(.bottom, 2)

            if let error = store.errors[provider] {
                Text(LocalizedStringKey(error))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 5)
            }
            if let usage = store.usages[provider] {
                ForEach(usage.limits) { limit in
                    Row(symbol: symbol(for: limit), tint: provider.tint, title: limit.label,
                        detail: Copy.renewal(on: limit.resetsAt, now: now)) {
                        QuotaBar(
                            quota: limit.remainingPercent / 100,
                            tint: limit.remainingPercent <= 20 ? .red : provider.tint
                        )
                        Text(Copy.percent(limit.remainingPercent))
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }
            switch provider {
            case .claude: ClaudeResetsRow(store: store, now: now)
            case .chatGPT:
                if let resets = store.freeResets(for: provider, now: now) {
                    let expiration = resets.nextExpiresAt.map(Copy.day)
                    Row(symbol: "ticket.fill", title: "Resets gratis", detail: resets.available == 0 ? nil : expiration.map {
                        resets.available == 1 ? "Vence \($0)" : "El próximo vence \($0)"
                    }) { ResetCount(count: resets.available) }
                }
            }
        }
    }

    private func symbol(for limit: UsageLimit) -> String {
        if !limit.isGeneral { return "sparkles" }
        return (limit.window ?? 0) < 86400 ? "clock" : "calendar"
    }
}

private struct ClaudeResetsRow: View {
    let store: UsageStore
    let now: Date

    @State private var isEditing = false
    @State private var count = 1
    @State private var expiration = Date.now

    var body: some View {
        let resets = store.freeResets(for: .claude, now: now)
        let detail = resets?.nextExpiresAt.map { "\(resets?.available == 1 ? "Vence" : "Vencen") \(Copy.day($0))" }

        Button(action: edit) {
            Row(symbol: "ticket.fill", title: "Resets gratis", detail: detail ?? "Claude no los informa: anótalos aquí") {
                if let resets { ResetCount(count: resets.available) }
                Image(systemName: "pencil").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Editar los resets gratis de Claude")

        if isEditing {
            VStack(alignment: .leading, spacing: 8) {
                Stepper("Tengo \(count)", value: $count, in: 0...20)
                DatePicker("Vencen", selection: $expiration, in: now...).datePickerStyle(.stepperField)
                HStack {
                    Link("Ver cuántos tengo", destination: Provider.claude.usagePage)
                    Spacer()
                    Button("Listo", action: save).keyboardShortcut(.defaultAction)
                }
            }
            .font(.system(size: 12))
            .controlSize(.small)
            .padding(10)
            .background(.primary.opacity(0.06), in: .rect(cornerRadius: 8))
        }
    }

    private func edit() {
        let resets = store.freeResets(for: .claude, now: now)
        count = resets?.available ?? 1
        expiration = resets?.nextExpiresAt ?? now.addingTimeInterval(30 * 86400)
        isEditing.toggle()
    }

    private func save() {
        store.claudeFreeResets = count > 0 ? FreeResets(available: count, nextExpiresAt: expiration) : nil
        isEditing = false
    }
}

private struct ResetCount: View {
    let count: Int

    var body: some View {
        Text(count == 0 ? "Ninguno" : "\(count)")
            .font(.system(size: 13, weight: count == 0 ? .regular : .semibold))
            .foregroundStyle(count == 0 ? .secondary : .primary)
    }
}

private struct Row<Accessory: View>: View {
    let symbol: String
    var tint: Color?
    let title: String
    let detail: String?
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                .frame(width: 26, height: 26)
                .background(
                    tint.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(.primary.opacity(0.09)),
                    in: .rect(cornerRadius: 7)
                )
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            accessory
        }
        .frame(height: 40)
        .accessibilityElement(children: .combine)
    }
}

private struct QuotaBar: View {
    let quota: Double
    let tint: Color

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.primary.opacity(0.11))
            Capsule().fill(tint).frame(width: 64 * quota)
        }
        .frame(width: 64, height: 4)
        .accessibilityHidden(true)
    }
}

private struct Hairline: View {
    var body: some View { Rectangle().fill(.primary.opacity(0.09)).frame(height: 1) }
}
