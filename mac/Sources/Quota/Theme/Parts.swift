import SwiftUI
import UsageKit

struct PanelBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        switch theme.style {
        case .minimal, .mochi: theme.background
        case .doodle: texture(every: 12) { Path(ellipseIn: CGRect(x: $0 - 0.6, y: $1 - 0.6, width: 1.2, height: 1.2)) }
        case .sticker: texture(every: 16) { Path(ellipseIn: CGRect(x: $0 - 1.5, y: $1 - 1.5, width: 3, height: 3)) }
        case .bitbot: texture(every: 8) { Path(CGRect(x: $0, y: $1, width: 1, height: 1)) }
        }
    }

    private func texture(every step: Double, mark: @escaping (Double, Double) -> Path) -> some View {
        Canvas { context, size in
            var marks = Path()
            for (row, y) in stride(from: step / 2, to: size.height, by: step).enumerated() {
                let offset = theme.style == .sticker && !row.isMultiple(of: 2) ? step / 2 : 0
                for x in stride(from: step / 2 + offset, to: size.width, by: step) { marks.addPath(mark(x, y)) }
            }
            context.fill(marks, with: .color(theme.ink.opacity(theme.style == .doodle ? 0.2 : theme.style == .sticker ? 0.05 : 0.1)))
        }
        .background(theme.background)
    }
}

/// The stage behind each character.
struct TileBackground: View {
    let tint: Color
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = theme.shape(11)
        switch theme.style {
        case .minimal: shape.fill(tint.opacity(0.13))
        case .doodle:
            shape.fill(tint.opacity(theme.isDark ? 0.14 : 0.12)).overlay { shape.stroke(theme.ink, lineWidth: 1.8) }
        case .sticker:
            Halftone(color: .black.opacity(0.16)).background(tint).clipShape(shape)
                .overlay { shape.stroke(.white, lineWidth: 3.5) }
                .shadow(color: .black.opacity(0.28), radius: 1.5, y: 2)
        case .mochi:
            shape.fill(LinearGradient(colors: [tint.opacity(0.14), tint.opacity(0.34)], startPoint: .top, endPoint: .bottom))
                .overlay { shape.stroke(.white.opacity(theme.isDark ? 0.14 : 0.8), lineWidth: 1.5) }
                .background { shape.fill(theme.surface).shadow(color: tint.opacity(0.35), radius: 7, y: 4) }
        case .bitbot:
            Scanlines(color: theme.ink.opacity(theme.isDark ? 0.14 : 0.05)).background(tint.opacity(0.2)).background(theme.surface)
                .clipShape(shape)
                .padding(2)
                .background { shape.fill(theme.isDark ? Color(hex: 0x5B648F) : theme.ink) }
        }
    }
}

private struct Halftone: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            var dots = Path()
            for (row, y) in stride(from: 0, through: size.height, by: 5).enumerated() {
                let radius = 2.7 * max(0, y / size.height - 0.35) / 0.65
                for x in stride(from: row.isMultiple(of: 2) ? 0 : 5, through: size.width, by: 10) {
                    dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }
            context.fill(dots, with: .color(color))
        }
    }
}

private struct Scanlines: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for y in stride(from: 0, to: size.height, by: 4) { lines.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) }
            context.fill(lines, with: .color(color))
        }
    }
}

struct QuotaBar: View {
    static let width: CGFloat = 64

    let quota: Double
    let tint: Color
    @Environment(\.theme) private var theme

    var body: some View {
        bar.frame(width: Self.width, height: 10).accessibilityHidden(true)
    }

    @ViewBuilder private var bar: some View {
        let filled = Self.width * quota
        switch theme.style {
        case .minimal: capsule(height: 4, filled: filled)
        case .doodle:
            Canvas { context, size in
                func scribble(_ width: Double) -> Path {
                    Path { path in
                        path.addLines(stride(from: 1, through: max(2, width - 1), by: 3).map { at($0, size.height / 2 + sin($0 * 0.45) * 1.1) })
                    }
                }
                context.stroke(scribble(size.width), with: .color(theme.ink.opacity(0.22)), style: round(1.5))
                if quota > 0 { context.stroke(scribble(filled), with: .color(tint), style: round(5)) }
            }
        case .sticker:
            capsule(height: 5, filled: filled, track: .white)
                .padding(1.8)
                .background(Color(hex: 0x14151C), in: .capsule)
                .padding(.horizontal, -1.8)
        case .mochi:
            capsule(height: 8, filled: filled).overlay(alignment: .topLeading) {
                Capsule().fill(.white.opacity(0.5)).frame(width: max(0, filled - 8), height: 1.8).offset(x: 4, y: 1.6)
            }
        case .bitbot:
            HStack(spacing: 1) {
                ForEach(0..<9) { cell in
                    Rectangle().fill(Double(cell) < (quota * 9).rounded(.up) ? AnyShapeStyle(tint) : AnyShapeStyle(theme.ink.opacity(0.16)))
                }
            }
            .frame(height: 8)
        }
    }

    private func capsule(height: CGFloat, filled: CGFloat, track: Color? = nil) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(track ?? theme.ink.opacity(0.11))
            Capsule().fill(tint).frame(width: filled)
        }
        .frame(height: height)
    }
}

struct Hairline: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            switch theme.style {
            case .doodle:
                let line = Path { path in
                    path.addLines(stride(from: 0, through: size.width, by: 6).map { at($0, 1.5 + sin($0 * 0.05) * 0.7 + sin($0 * 0.13) * 0.4) })
                }
                context.stroke(line, with: .color(theme.ink.opacity(0.75)), style: round(1.3))
            case .bitbot:
                let line = Path { path in
                    for x in stride(from: 0, to: size.width, by: 6) { path.addRect(CGRect(x: x, y: 1, width: 3, height: 1.5)) }
                }
                context.fill(line, with: .color(theme.ink.opacity(0.4)))
            case .sticker: context.fill(Path(CGRect(x: 0, y: 1, width: size.width, height: 2)), with: .color(theme.ink.opacity(0.12)))
            case .minimal, .mochi: context.fill(Path(CGRect(x: 0, y: 1, width: size.width, height: 1)), with: .color(theme.ink.opacity(0.09)))
            }
        }
        .frame(height: 3)
        .padding(.vertical, -1)
        .accessibilityHidden(true)
    }
}

struct Keycap: View {
    let symbol: String
    @Environment(\.theme) private var theme

    init(_ symbol: String) { self.symbol = symbol }

    private var cap: Color { theme.isDark ? Color(hex: theme.style == .mochi ? 0x5A464C : 0x464D75) : theme.surface }
    private var edge: Color { Color(hex: theme.isDark ? 0x2B3050 : 0x8288A0) }

    var body: some View {
        let shape = theme.shape(5)
        Text(symbol)
            .font(theme.style == .bitbot && symbol != "⌘" ? theme.font(10.5, .medium) : .system(size: 10.5, weight: .medium))
            .foregroundStyle(theme.ink.opacity(theme.style == .minimal ? 0.6 : 0.8))
            .frame(width: 20, height: 19)
            .background {
                switch theme.style {
                case .minimal: shape.fill(theme.ink.opacity(0.09))
                case .doodle: shape.stroke(theme.ink.opacity(0.7), lineWidth: 1.2)
                case .sticker:
                    shape.fill(theme.surface).overlay { shape.stroke(theme.ink, lineWidth: 1.4) }
                        .background { shape.fill(theme.ink).offset(y: 1.5) }
                case .mochi: shape.fill(cap).shadow(color: theme.ink.opacity(0.22), radius: 1.5, y: 1)
                case .bitbot:
                    shape.fill(cap).background { shape.fill(edge).offset(y: 2) }
                }
            }
            .accessibilityHidden(true)
    }
}
