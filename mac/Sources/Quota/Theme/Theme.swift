import SwiftUI
import UsageKit

/// How the panel looks with each character.
struct Theme {
    var style = BuddyStyle.minimal
    var isDark = false

    var ink: Color {
        switch style {
        case .minimal: isDark ? .white : Color(white: 0.1)
        case .doodle: isDark ? Color(hex: 0xF1EFE7) : Color(hex: 0x23211E)
        case .sticker: isDark ? Color(hex: 0xF5F6FA) : Color(hex: 0x14151C)
        case .mochi: isDark ? Color(hex: 0xFBEDE8) : Color(hex: 0x4B2F35)
        case .bitbot: isDark ? Color(hex: 0xDCE3FF) : Color(hex: 0x212236)
        }
    }

    var background: Color {
        switch style {
        case .minimal: Color(white: isDark ? 0.11 : 0.98)
        case .doodle: isDark ? Color(hex: 0x1D211F) : Color(hex: 0xFCFBF7)
        case .sticker: isDark ? Color(hex: 0x20222D) : Color(hex: 0xE4E8F0)
        case .mochi: isDark ? Color(hex: 0x2B2024) : Color(hex: 0xFFF4F0)
        case .bitbot: isDark ? Color(hex: 0x15172A) : Color(hex: 0xD6DAE6)
        }
    }

    /// Menus and other pieces that sit over the background.
    var surface: Color {
        switch style {
        case .minimal: Color(white: isDark ? 0.16 : 1)
        case .doodle: isDark ? Color(hex: 0x282D2A) : .white
        case .sticker: isDark ? Color(hex: 0x2C2F3D) : .white
        case .mochi: isDark ? Color(hex: 0x3A2C31) : .white
        case .bitbot: isDark ? Color(hex: 0x212439) : Color(hex: 0xEDEFF6)
        }
    }

    /// Room for outlines and shadows drawn around a piece.
    var outline: CGFloat { style == .minimal || style == .mochi ? 1 : 2 }

    func font(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        let isStrong = [.medium, .semibold, .bold].contains(weight)
        return switch style {
        case .minimal: .system(size: size, weight: weight)
        case .doodle: .custom(isStrong ? "ChalkboardSE-Bold" : "ChalkboardSE-Regular", fixedSize: size)
        case .sticker: .custom(isStrong ? "AvenirNext-Heavy" : "AvenirNext-DemiBold", fixedSize: size)
        case .mochi: .custom(isStrong ? "AvenirNext-DemiBold" : "AvenirNext-Medium", fixedSize: size)
        case .bitbot: .custom(isStrong ? "PTMono-Bold" : "PTMono-Regular", fixedSize: size - 0.5)
        }
    }

    /// `radius` is the minimal look's; the others bend it to their own geometry.
    func shape(_ radius: CGFloat) -> AnyShape {
        switch style {
        case .minimal: AnyShape(RoundedRectangle(cornerRadius: radius))
        case .doodle: AnyShape(RoughRectangle())
        case .sticker: AnyShape(RoundedRectangle(cornerRadius: radius * 1.15))
        case .mochi: AnyShape(RoundedRectangle(cornerRadius: radius * 1.9))
        case .bitbot: AnyShape(PixelRectangle(step: radius > 8 ? 3 : 1.5))
        }
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme()
}

private struct ThemeFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View { content.font(theme.font(size, weight)) }
}

extension View {
    func themeFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(ThemeFont(size: size, weight: weight))
    }
}

/// A rectangle traced by hand.
struct RoughRectangle: Shape {
    func path(in rect: CGRect) -> Path {
        let corner = min(8, rect.height * 0.25)
        let base = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: corner)
        let steps = max(24, Int((rect.width + rect.height) / 5))
        return Path { path in
            for step in 0..<steps {
                guard let point = base.trimmedPath(from: 0, to: max(0.0001, Double(step) / Double(steps))).currentPoint else { continue }
                let position = Double(step) * 5 + rect.width
                let error = CGPoint(x: sin(position * 0.21) * 0.8, y: sin(position * 0.17 + 2) * 0.8)
                let next = CGPoint(x: point.x + error.x, y: point.y + error.y)
                step == 0 ? path.move(to: next) : path.addLine(to: next)
            }
            path.closeSubpath()
        }
    }
}

/// A small pill traced by hand in one stroke. `RoughRectangle` turns into a stain at this size.
struct RoughCapsule: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        return Path { path in
            path.move(to: at(0.27, 0.07))
            path.addQuadCurve(to: at(0.74, 0.04), control: at(0.5, 0.02))
            path.addCurve(to: at(0.98, 0.52), control1: at(0.9, 0.05), control2: at(0.985, 0.24))
            path.addCurve(to: at(0.72, 0.96), control1: at(0.975, 0.8), control2: at(0.88, 0.95))
            path.addQuadCurve(to: at(0.28, 0.95), control: at(0.5, 0.99))
            path.addCurve(to: at(0.02, 0.5), control1: at(0.11, 0.95), control2: at(0.02, 0.76))
            path.addCurve(to: at(0.27, 0.07), control1: at(0.02, 0.23), control2: at(0.12, 0.08))
            path.closeSubpath()
        }
    }
}

/// A rectangle whose corners are cut in steps, like a sprite.
struct PixelRectangle: Shape {
    let step: CGFloat

    func path(in rect: CGRect) -> Path {
        let corner = [CGPoint(x: 0, y: 2), CGPoint(x: 1, y: 2), CGPoint(x: 1, y: 1), CGPoint(x: 2, y: 1), CGPoint(x: 2, y: 0)]
        let topLeft = corner.map { CGPoint(x: rect.minX + $0.x * step, y: rect.minY + $0.y * step) }
        let topRight = topLeft.reversed().map { CGPoint(x: rect.minX + rect.maxX - $0.x, y: $0.y) }
        let bottom = (topLeft + topRight).reversed().map { CGPoint(x: $0.x, y: rect.minY + rect.maxY - $0.y) }
        return Path { path in
            path.addLines(topLeft + topRight + bottom)
            path.closeSubpath()
        }
    }
}
