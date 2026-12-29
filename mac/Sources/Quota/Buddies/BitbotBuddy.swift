import SwiftUI
import UsageKit

/// Pixel-art robots whose antennas and thrusters show how much energy they have.
struct BitbotBuddy: View {
    let provider: Provider
    let remainingPercent: Double?

    nonisolated static func silhouette(_ provider: Provider) -> Path { Bitbot.silhouette(provider) }

    var body: some View {
        Stage(provider: provider, remainingPercent: remainingPercent, framesPerSecond: 10) { context, pose in
            context.scaleBy(x: 2.5, y: 2.5)
            Bitbot(pose: pose).draw(in: &context)
        }
    }
}

/// Every part, including the surface of the water, uses whole cells on a 40 × 40 grid.
private struct Bitbot {
    let pose: Pose
    private var warm: Bool { pose.provider == .claude }
    private let ink = Color(hex: 0x212236)
    private let enamel = Color(hex: 0xFFF9E9)
    private var steel: Color { Color(hex: pose.isDark ? 0x9CA5BE : 0x858CA6) }
    private var screen: Color { Color(hex: warm ? 0xFFEAC7 : 0xC5F6E6) }
    private var highlight: Color { Color(hex: warm ? 0xFFBF5C : 0x72EED4) }
    private var listening: Bool { pose.hover > 0.5 }
    private var tick: Int { Int(pose.time * 8) }

    func draw(in c: inout GraphicsContext) {
        let lift: Int =
            switch pose.mood {
            case .thriving: Int(sin(pose.time * 3).rounded())
            case .fine: sin(pose.time * 2.3) > 0 ? 1 : 0
            case .worried: tick % 10 == 0 ? 2 : 1
            case .asleep, .unknown: 2
            }
        let y = max(-1, lift - (listening && pose.mood != .asleep ? 1 : 0))
        c.translateBy(x: 0, y: CGFloat(y))
        antenna(in: &c)
        for mirrored in [false, true] {
            var side = c
            if mirrored {
                side.translateBy(x: 40, y: 0)
                side.scaleBy(x: -1, y: 1)
            }
            let ear = (warm ? 15 : 17) - Int((3 * pose.hover).rounded())
            side.cells(1, ear + 1, 5, 8, ink)
            side.cells(2, ear, 4, 10, ink)
            side.cells(2, ear + 1, 3, 8, pose.provider.tint)
            side.cells(2, ear + 1, 3, 2, highlight)
            engine(in: &side, offset: mirrored ? 1 : 0)
        }
        chassis(in: &c)
        var display = c
        display.translateBy(x: 0, y: listening ? -1 : 0)
        face(in: &display)
    }

    private func antenna(in c: inout GraphicsContext) {
        let power: Color =
            switch pose.mood {
            case .thriving: tick % 8 < 2 || listening ? enamel : highlight
            case .fine: listening ? highlight : pose.provider.tint
            case .worried: tick % 6 < 2 ? pose.provider.tint : steel
            case .asleep: ink
            case .unknown: tick % 12 < 2 ? enamel : steel
            }
        let down = pose.mood == .asleep ? 2 : (pose.mood == .worried && !listening ? 1 : 0)
        let border = pose.isDark && pose.mood == .asleep ? steel : ink
        if warm {
            c.cells(19, 4, 2, 3, pose.isDark ? steel : ink)
            c.cells(17, 1 + down, 6, 4, border)
            c.cells(18, 2 + down, 4, 2, power)
        } else {
            for x in [7, 28] {
                let root = x < 20 ? 11 : 26
                c.cells(root, 5 + down, 3, 4, pose.isDark ? steel : ink)
                c.cells(x, 2 + down, 5, 4, border)
                c.cells(x + 1, 3 + down, 3, 2, power)
            }
        }
    }

    private func engine(in c: inout GraphicsContext, offset: Int) {
        c.cells(10, 31, 7, 4, ink)
        c.cells(11, 32, 5, 2, steel)
        let phase = tick + offset
        let thrust: Int =
            switch pose.mood {
            case .thriving: 3 + phase % 2
            case .fine: 2 + phase % 2
            case .worried: phase % 4 < 2 ? 1 : 0
            case .asleep, .unknown: 0
            }
        if thrust > 0 { c.cells(11, 35, 5, 1, pose.provider.tint) }
        if thrust > 1 { c.cells(12, 36, 3, 1, highlight) }
        if thrust > 2 { c.cells(13, 37, 1, thrust - 2, pose.provider.tint) }
    }

    private func chassis(in c: inout GraphicsContext) {
        // Each band starts where the preceding one ends. No stroked paths or half pixels.
        let casing = warm ? Self.box : Self.dome
        let panel = warm ? Self.square : Self.round
        c.blit(casing, ink)
        c.blit(warm ? Self.boxTrim : Self.domeTrim, steel)
        c.cells(warm ? 9 : 14, 7, warm ? 22 : 12, 1, enamel)
        c.cells(12, 31, 5, 1, ink)
        c.cells(24, 31, 3, 1, pose.mood == .asleep ? ink : pose.provider.tint)
        c.blit(warm ? Self.squareRim : Self.roundRim, ink)
        c.blit(panel, screen)
        if pose.level > 0 {
            var liquid = c
            liquid.clip(to: panel, style: .init(antialiased: false))
            let surface = 28.5 - 18.5 * pose.level
            var fill = Path()
            var crest = Path()
            for column in 7..<33 {
                let height = (1.1 + pose.hover) * sin(Double(column) * 0.3 + pose.time * 3.2)
                let row = min(28, Int((surface + height).rounded()))
                fill.addRect(.init(x: column, y: row, width: 1, height: 30 - row))
                if row < 28 { crest.addRect(.init(x: column, y: row, width: 1, height: 1)) }
            }
            liquid.blit(fill, pose.provider.tint)
            liquid.blit(crest, highlight)
        }
    }

    private func face(in c: inout GraphicsContext) {
        for x in [12, 23] {
            switch pose.mood {
            case .thriving:
                c.cells(x, 16, 2, 3, ink)
                c.cells(x + 1, 15, 3, 2, ink)
                c.cells(x + 3, 16, 2, 3, ink)
            case .fine:
                let blink = pose.eyeOpenness < 0.55 || (listening && x == 23)
                c.cells(x + 1, blink ? 18 : 15, 3, blink ? 1 : 5, ink)
            case .worried:
                c.cells(x + (x == 12 ? 0 : 2), 15, 3, 1, ink)
                c.cells(x + (x == 12 ? 3 : 0), 14, 2, 1, ink)
                c.cells(x + 1, 17, 3, 3, ink)
            case .asleep:
                c.cells(x, 18, 5, 1, ink)
                c.cells(x + 1, 19, 3, 1, ink)
            case .unknown:
                c.cells(x, 16, 5, 2, ink)
            }
        }
        switch pose.mood {
        case .thriving:
            c.cells(17, 20, 6, 2, ink)
            c.cells(18, 22, 4, 2, ink)
        case .fine:
            c.cells(17, 21, 1, 1, ink)
            c.cells(18, 22, 4, 1, ink)
            c.cells(22, 21, 1, 1, ink)
        case .worried:
            c.cells(17, 23, 2, 1, ink)
            c.cells(18, 22, 4, 1, ink)
            c.cells(21, 23, 2, 1, ink)
        case .asleep: c.cells(19, 22, 2, 2, ink)
        case .unknown:
            for i in 0..<3 { c.cells(16 + 3 * i, tick / 3 % 3 == i ? 21 : 22, 2, 2, ink) }
        }
    }

    /// Each tuple is a left/right inset and a row count.
    private nonisolated static func bands(_ y: Int, _ rows: [(Int, Int)]) -> Path {
        Path { path in
            var top = y
            for (inset, height) in rows {
                path.addRect(.init(x: inset, y: top, width: 40 - 2 * inset, height: height))
                top += height
            }
        }
    }

    nonisolated static func silhouette(_ provider: Provider) -> Path { provider == .claude ? box : dome }

    private nonisolated static let box = bands(6, [(8, 1), (6, 1), (5, 23), (6, 1), (8, 1)])
    private static let boxTrim = bands(7, [(8, 1), (6, 23), (8, 1)])
    private static let squareRim = bands(8, [(9, 1), (7, 20), (9, 1)])
    private static let square = bands(9, [(10, 1), (8, 18), (10, 1)])
    private nonisolated static let dome = bands(
        6, [(14, 1), (11, 1), (9, 1), (7, 2), (6, 2), (5, 2), (4, 12), (5, 2), (7, 2), (10, 1), (12, 1)])
    private static let domeTrim = bands(
        7, [(14, 1), (11, 1), (9, 1), (8, 2), (7, 2), (6, 2), (5, 11), (6, 1), (8, 2), (10, 1), (12, 1)])
    private static let roundRim = bands(9, [(13, 1), (10, 2), (8, 3), (7, 2), (6, 9), (8, 2), (10, 1), (12, 1)])
    private static let round = bands(10, [(13, 1), (11, 2), (9, 2), (8, 2), (7, 9), (9, 1), (10, 1), (12, 1)])
}

extension GraphicsContext {
    fileprivate mutating func blit(_ path: Path, _ color: Color) {
        fill(path, with: .color(color), style: .init(antialiased: false))
    }

    fileprivate mutating func cells(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: Color) {
        blit(Path(CGRect(x: x, y: y, width: width, height: height)), color)
    }
}
