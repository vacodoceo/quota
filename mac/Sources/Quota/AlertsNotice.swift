import SwiftUI
import UsageKit

/// Shown while macOS keeps Quota from sending alerts, which would otherwise get lost in silence.
struct AlertsNotice: View {
    let notifier: Notifier

    @AppStorage(Preferences.hidesAlertsNoticeKey) private var isHidden = false
    @Environment(\.theme) private var theme

    var body: some View {
        if notifier.needsPermission, !isHidden, QuotaAlert.Kind.allCases.contains(where: Preferences.sends) {
            let (title, detail) = switch (notifier.isWaiting, notifier.permission) {
            case (false, _): ("Activa los avisos", "Para saber si te queda poco")
            case (true, .blocked): ("Falta un paso en Ajustes", "Prende «Permitir notificaciones»")
            case (true, _): ("macOS te está preguntando", "Elige «Permitir» arriba a la derecha")
            }
            VStack(spacing: 0) {
                Hairline()
                Row(symbol: .alerts, tint: nil, title: title, detail: detail) {
                    HStack(spacing: 6) {
                        if !notifier.isWaiting || notifier.permission == .blocked {
                            Button { notifier.askPermission() } label: {
                                Chip(title: notifier.isWaiting ? "Abrir" : "Activar", isOn: true, isHighlighted: false)
                            }
                        }
                        Button { isHidden = true } label: {
                            CenteredSymbol(name: "xmark", size: 9, color: theme.ink.opacity(0.5)).frame(width: 18, height: 21).contentShape(.rect)
                        }
                        .help("No mostrar más. Puedes activarlos en Más")
                        .accessibilityLabel("No mostrar más")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
            }
        }
    }
}
