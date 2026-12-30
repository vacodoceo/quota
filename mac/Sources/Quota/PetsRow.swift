import SwiftUI

/// Shows or hides the characters floating over every app.
struct PetsRow: View {
    @AppStorage(Preferences.showsPetsKey) private var showsPets = false

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Button { showsPets.toggle() } label: {
                Row(symbol: .pets, title: "Mascotas en la pantalla", detail: "Haz clic en una para abrir su app") {
                    Switch(isOn: showsPets)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(showsPets ? [.isToggle, .isSelected] : .isToggle)
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
        }
    }
}

private struct Switch: View {
    let isOn: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        // Pixel and hand-drawn corners need straight sides to hold the knob.
        let isRound = theme.style != .bitbot && theme.style != .doodle
        theme.shape(isRound ? 9 : 4).fill(theme.ink.opacity(isOn ? 0.85 : 0.18))
            .frame(width: 32, height: 18)
            .overlay(alignment: isOn ? .trailing : .leading) {
                theme.shape(isRound ? 6 : 2).fill(theme.surface).frame(width: 12, height: 12).padding(3)
            }
            .animation(.snappy(duration: 0.2), value: isOn)
            .accessibilityHidden(true)
    }
}
