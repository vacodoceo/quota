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

struct Switch: View {
    let isOn: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        track
            .frame(width: 32, height: 18)
            .overlay(alignment: isOn ? .trailing : .leading) { knob.frame(width: 12, height: 12).padding(3) }
            .animation(.snappy(duration: 0.2), value: isOn)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var track: some View {
        if theme.style == .doodle {
            RoughCapsule().fill(isOn ? theme.ink : theme.surface)
                .overlay { RoughCapsule().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)) }
        } else {
            // Pixel corners need straight sides to hold the knob.
            theme.shape(theme.style == .bitbot ? 4 : 9).fill(theme.ink.opacity(isOn ? 0.85 : 0.18))
        }
    }

    @ViewBuilder private var knob: some View {
        if theme.style == .doodle {
            Ellipse().fill(isOn ? theme.surface : theme.ink).frame(width: 10.5, height: 9.5).rotationEffect(.degrees(-25))
        } else {
            theme.shape(theme.style == .bitbot ? 2 : 6).fill(theme.surface)
        }
    }
}
