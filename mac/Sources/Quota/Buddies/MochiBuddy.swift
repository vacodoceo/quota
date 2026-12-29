import SwiftUI
import UsageKit

/// Soft gel: a kitten and a seedling whose ears and leaves droop when the quota runs low.
struct MochiBuddy: View {
    let provider: Provider
    let remainingPercent: Double?

    nonisolated static func silhouette(_ provider: Provider) -> Path { Mochi.silhouette(provider) }

    var body: some View {
        Stage(provider: provider, remainingPercent: remainingPercent, framesPerSecond: 20) { context, pose in
            context.scaleBy(x: 1.25, y: 1.25)
            Mochi(pose: pose).draw(in: &context)
        }
    }
}

/// Drawn in an 80×80 space.
private struct Mochi {
    let pose: Pose
    private var cat: Bool { pose.provider == .claude }
    private var ink: Color { Color(hex: cat ? 0x37202A : 0x102F32) }
    private var milk: Color { Color(hex: cat ? 0xFFDFC5 : 0xBEEFDA) }
    private var edge: Color { Color(hex: cat ? 0xAC4A31 : 0x116B59) }
    private var contour: Color { pose.isDark ? milk : edge }

    func draw(in c: inout GraphicsContext) {
        let sleep = pose.mood == .asleep
        let breath = sin(pose.time * (sleep ? 1.6 : 2.45))
        let lift = pose.mood == .thriving ? 1.3 + 1.3 * breath : 0
        let stretch = (sleep ? 0.84 : 1.0) + 0.014 * breath + 0.028 * pose.hover
        c.fill(oval(40, 73, 50 - 2 * lift, 5.2), with: .color(pose.isDark ? .black.opacity(0.32) : edge.opacity(0.13)))
        c.translateBy(x: 40, y: 72 - lift)
        c.scaleBy(x: 1 + (1 - stretch) * 0.2, y: stretch)
        c.translateBy(x: -40, y: -72)

        if !sleep {
            for x in [23.0, 57.0] {
                c.fill(oval(x, 68, 15, 10.8), with: .color(pose.isDark ? pose.provider.tint : edge))
            }
        }
        let shell = cat ? kitten : Self.seed
        c.fill(shell, with: .color(milk))
        if pose.level > 0 {
            var liquid = c
            liquid.clip(to: shell)
            liquid.fill(wave, with: .color(pose.provider.tint))
        }
        c.stroke(shell, with: .color(contour), lineWidth: 1.7)
        if cat {
            for side in [-1.0, 1.0] {
                let fold = droop(side)
                var ear = c
                ear.translateBy(x: 40, y: 0)
                ear.scaleBy(x: side, y: 1)
                let inside = Path { p in
                    p.move(to: at(15 + fold * 4, 19 + 4 * fold))
                    p.addQuadCurve(to: at(25 + 2 * fold, 24 + 5 * fold), control: at(25 + 11 * fold, 5 + 14 * fold))
                    p.closeSubpath()
                }
                ear.fill(inside, with: .color(edge.opacity(0.54)))
            }
        } else {
            leaves(in: &c)
        }
        let shine = cat ? curve(at(12, 42), at(13, 37), at(16, 34)) : curve(at(15, 37), at(18, 31), at(24, 28))
        c.stroke(shine, with: .color(.white.opacity(0.78)), style: .init(lineWidth: 3.4, lineCap: .round))

        var face = c
        face.translateBy(x: 40, y: (cat ? 42 : 44) + (sleep ? 4 : 0) - 2.5 * pose.hover)
        face.rotate(by: .degrees((pose.mood == .unknown ? -10 : 0) + 5 * pose.hover))
        expression(in: &face)
        if pose.mood == .unknown {
            let mark = Text("?").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(contour)
            c.draw(mark, at: at(75, 9))
        }
    }

    nonisolated static func silhouette(_ provider: Provider) -> Path {
        provider == .claude ? kitten(left: 0, right: 0) : seed
    }

    // Zero is upright, one is folded. The curious pose raises just one side.
    private func droop(_ side: Double) -> Double {
        let rest: Double =
            switch pose.mood {
            case .thriving: 0.05
            case .fine: 0.26
            case .worried: 0.82
            case .asleep: 1
            case .unknown: side > 0 ? 0.08 : 0.7
            }
        let sway = (pose.mood == .asleep ? 0.015 : 0.055) * sin(pose.time * 2.45 + side)
        let perk = pose.mood == .asleep ? 0.14 : 0.47
        return min(1, max(0, rest + sway - perk * pose.hover))
    }

    private var kitten: Path { Self.kitten(left: droop(-1), right: droop(1)) }

    /// The ear tips slide outward and down without moving the liquid's bounds.
    private nonisolated static func kitten(left: Double, right: Double) -> Path {
        Path { p in
            p.move(to: at(31, 18))
            p.addCurve(
                to: at(13 - 9 * left, 10 + 14 * left),
                control1: at(20, 9 + 7 * left), control2: at(15 - 9 * left, 4 + 13 * left))
            p.addCurve(
                to: at(11, 31 + 2 * left),
                control1: at(11 - 9 * left, 16 + 14 * left), control2: at(11 - 5 * left, 23 + 11 * left))
            p.addCurve(to: at(5, 49), control1: at(7, 37), control2: at(5, 42))
            p.addCurve(to: at(40, 70), control1: at(5, 66), control2: at(20, 70))
            p.addCurve(to: at(75, 49), control1: at(60, 70), control2: at(75, 66))
            p.addCurve(to: at(69, 31 + 2 * right), control1: at(75, 42), control2: at(73, 37))
            p.addCurve(
                to: at(67 + 9 * right, 10 + 14 * right),
                control1: at(69 + 5 * right, 23 + 11 * right), control2: at(69 + 9 * right, 16 + 14 * right))
            p.addCurve(to: at(49, 18), control1: at(65 + 9 * right, 4 + 13 * right), control2: at(60, 9 + 7 * right))
            p.addQuadCurve(to: at(31, 18), control: at(40, 16))
            p.closeSubpath()
        }
    }

    private nonisolated static let seed = Path { p in
        p.move(to: at(40, 19))
        p.addCurve(to: at(6, 49), control1: at(20, 19), control2: at(6, 32))
        p.addCurve(to: at(40, 70), control1: at(6, 65), control2: at(21, 70))
        p.addCurve(to: at(74, 49), control1: at(59, 70), control2: at(74, 65))
        p.addCurve(to: at(40, 19), control1: at(74, 32), control2: at(60, 19))
        p.closeSubpath()
    }

    private func leaves(in c: inout GraphicsContext) {
        for side in [-1.0, 1.0] {
            let fold = droop(side)
            var leaf = c
            leaf.translateBy(x: 40, y: 19)
            leaf.scaleBy(x: side * (side < 0 ? 0.85 : 1), y: side < 0 ? 0.77 : 1)
            let blade = Path { p in
                p.move(to: .zero)
                p.addCurve(
                    to: at(18 + 9 * fold, -14 + 24 * fold),
                    control1: at(1, -11), control2: at(9 + 14 * fold, -16 + 3 * fold))
                p.addCurve(to: .zero, control1: at(18, -4 + 5 * fold), control2: at(9, 2 - 5 * fold))
                p.closeSubpath()
            }
            leaf.fill(blade, with: .color(side > 0 ? pose.provider.tint : edge))
            leaf.stroke(blade, with: .color(contour), style: .init(lineWidth: 1.4, lineJoin: .round))
        }
    }

    private var wave: Path {
        let surface = 68 - (cat ? 49 : 47) * pose.level
        let height = (2.6 + 1.3 * pose.hover) * min(1, pose.level * 9)
        return Path { p in
            p.move(to: at(0, 72))
            for i in 0...32 {
                let x = Double(i) * 2.5
                p.addLine(to: at(x, surface + height * sin(x * 0.095 + pose.time * 2.5)))
            }
            p.addLine(to: at(80, 72))
            p.closeSubpath()
        }
    }

    private func expression(in c: inout GraphicsContext) {
        func stroke(_ path: Path, _ width: Double = 2.6) {
            c.stroke(path, with: .color(ink), style: .init(lineWidth: width, lineCap: .round))
        }
        for side in [-1.0, 1.0] {
            let x = side * 13.5
            if pose.mood == .asleep {
                stroke(curve(at(x - 4.5, 0), at(x, 5), at(x + 4.5, 0)))
            } else if pose.mood == .thriving && side > 0 && pose.hover > 0.5 {
                stroke(curve(at(x - 4, 1), at(x, -5), at(x + 4, 1)), 3)
            } else {
                if pose.mood == .worried {
                    stroke(curve(at(x - side * 3, -8), at(x, -5), at(x + side * 4, -5.5)), 2)
                }
                let radius = (pose.mood == .worried ? 3.4 : 4.9) * (0.24 + pose.eyeOpenness * 0.76)
                c.fill(oval(x, 0, 7.2, 2 * radius), with: .color(ink))
            }
        }
        switch pose.mood {
        case .thriving:
            let smile = Path { p in
                p.move(to: at(-6, 3))
                p.addQuadCurve(to: at(6, 3), control: at(0, 5))
                p.addCurve(to: at(-6, 3), control1: at(6, 15), control2: at(-6, 15))
            }
            c.fill(smile, with: .color(ink))
            c.clip(to: smile)
            c.fill(oval(1, 13, 10, 9.2), with: .color(Color(hex: 0xFF978A)))
        case .fine:
            if cat {
                stroke(curve(at(-5, 5), at(-2.5, 9), at(0, 5)))
                stroke(curve(at(0, 5), at(2.5, 9), at(5, 5)))
            } else {
                stroke(curve(at(-4.5, 4), at(0, 9), at(4.5, 4)))
            }
        case .worried: stroke(curve(at(-4, 9), at(0, 3), at(4, 9)))
        case .asleep: c.fill(oval(0, 7, 4, 4 + sin(pose.time * 1.6)), with: .color(ink))
        case .unknown: stroke(curve(at(-3, 5), at(0, 5), at(3, 5)))
        }
    }
}
