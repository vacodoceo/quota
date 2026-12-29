import ServiceManagement
import SwiftUI
import UsageKit

struct PanelView: View {
    let store: UsageStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 14) {
                HeadlineView(suggestion: store.suggestion, isLoading: store.updatedAt == nil, now: context.date)
                ForEach(Provider.allCases) { provider in
                    ProviderCard(
                        provider: provider,
                        usage: store.usages[provider],
                        error: store.errors[provider],
                        isSuggested: store.suggestion?.provider == provider,
                        now: context.date
                    )
                }
                FooterView(store: store)
            }
            .padding(16)
        }
        .frame(width: 320)
        .task { await store.refreshIfStale() }
    }
}

private struct HeadlineView: View {
    let suggestion: Suggestion?
    let isLoading: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        if let suggestion { return "Usa \(suggestion.provider.name) primero" }
        return isLoading ? "Leyendo tu uso…" : "Sin cuota a mano"
    }

    private var detail: String {
        if let suggestion {
            let percent = Int(suggestion.remainingPercent.rounded())
            return "Te queda \(percent)% y se renueva en \(Countdown.text(until: suggestion.resetsAt, from: now))."
        }
        return isLoading ? "Son unos segundos." : "No queda cuota disponible o no se pudo leer."
    }
}

private struct ProviderCard: View {
    let provider: Provider
    let usage: Usage?
    let error: String?
    let isSuggested: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Circle().fill(provider.tint).frame(width: 9, height: 9)
                Text(provider.name).font(.system(.headline, design: .rounded))
                Spacer()
                Link(destination: provider.usagePage) { Image(systemName: "arrow.up.right") }
                    .foregroundStyle(.secondary)
                    .help("Abrir la página de uso")
            }
            if let error {
                Text(LocalizedStringKey(error))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let usage {
                ForEach(usage.limits) { LimitRow(limit: $0, tint: provider.tint, now: now) }
                if let resets = usage.freeResets, resets.available > 0 {
                    Label(freeResetsText(resets), systemImage: "gift.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(provider.tint)
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSuggested ? AnyShapeStyle(provider.tint.opacity(0.13)) : AnyShapeStyle(.quaternary.opacity(0.5)),
            in: .rect(cornerRadius: 14)
        )
    }

    private func freeResetsText(_ resets: FreeResets) -> String {
        let isSingle = resets.available == 1
        let count = isSingle ? "1 reset gratis" : "\(resets.available) resets gratis"
        guard let expiration = resets.nextExpiresAt else { return count }
        return "\(count) · \(isSingle ? "" : "el próximo ")vence en \(Countdown.text(until: expiration, from: now))"
    }
}

private struct LimitRow: View {
    let limit: UsageLimit
    let tint: Color
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.label).font(.callout)
                Spacer()
                Text("\(Int(limit.remainingPercent.rounded()))%")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
            }
            QuotaBar(
                quota: limit.remainingPercent / 100,
                time: limit.remainingTimeFraction(at: now),
                tint: limit.remainingPercent <= 10 ? .red : tint
            )
            Text(resetText).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var resetText: String {
        guard let resetsAt = limit.resetsAt else { return "Sin fecha de renovación" }
        guard resetsAt > now else { return "Ya se renovó" }
        return "Se renueva en \(Countdown.text(until: resetsAt, from: now)) · \(Countdown.moment(resetsAt))"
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
                Capsule().fill(.quaternary).frame(height: 6)
                Capsule().fill(tint).frame(width: geometry.size.width * quota, height: 6)
                if let time {
                    Capsule()
                        .fill(.primary)
                        .frame(width: 2)
                        .offset(x: geometry.size.width * time - 1)
                }
            }
        }
        .frame(height: 12)
        .help("La marca es el tiempo que queda. Si la barra la pasa, te sobra cuota.")
    }
}

private struct FooterView: View {
    let store: UsageStore
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        HStack {
            if let updatedAt = store.updatedAt {
                Text("Actualizado \(Countdown.time(updatedAt))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            } else {
                Button("Actualizar", systemImage: "arrow.clockwise") { Task { await store.refresh() } }
                    .keyboardShortcut("r")
            }
            Menu {
                Toggle("Abrir al iniciar sesión", isOn: $opensAtLogin)
                Divider()
                Button("Salir de Cuota") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .menuStyle(.borderlessButton)
        .onChange(of: opensAtLogin) { _, enabled in
            try? enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private enum Countdown {
    private static let locale = Locale(identifier: "es_CL")

    static func text(until date: Date, from now: Date) -> String {
        let minutes = max(0, Int((date.timeIntervalSince(now) / 60).rounded()))
        let (days, hours) = (minutes / 1440, minutes % 1440 / 60)
        if days > 0 { return "\(days) d \(hours) h" }
        if hours > 0 { return "\(hours) h \(minutes % 60) min" }
        return "\(minutes) min"
    }

    static func moment(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "hoy \(time(date))" }
        if Calendar.current.isDateInTomorrow(date) { return "mañana \(time(date))" }
        return "\(format(date, "EEE d MMM")) \(time(date))"
    }

    static func time(_ date: Date) -> String { format(date, "HH:mm") }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

private extension Provider {
    var tint: Color {
        switch self {
        case .chatGPT: Color(red: 0.06, green: 0.64, blue: 0.50)
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        }
    }
}
