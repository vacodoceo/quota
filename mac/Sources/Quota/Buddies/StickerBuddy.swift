import SwiftUI
import UsageKit

/// A mascot cut out as a sticker: thick ink, cel shading, and arms and legs that act out its mood.
struct StickerBuddy: View {
    let provider: Provider
    let remainingPercent: Double?

    var body: some View { Stage(provider: provider, remainingPercent: remainingPercent, draw: Self.draw) }

    /// Centered on the origin, so it can squash in place.
    nonisolated static func shape(_ provider: Provider, radius: Double) -> Path {
        provider == .claude ? sun(center: .zero, radius: radius, rays: 10, depth: 0.09) : hexagon(center: .zero, radius: radius, sharpness: 11)
    }

    private static func draw(_ context: inout GraphicsContext, _ pose: Pose) {
        // The legs and the shadow weigh down.
        context.translateBy(x: 0, y: -4)
        let colors = pose.palette
        let asleep = pose.mood == .asleep
        let bounce = asleep ? 0 : abs(sin(pose.time * (pose.mood == .thriving ? 3 : 1.6))) * (pose.mood == .thriving ? 2.4 : 1) + pose.hover * 5
        let center = at(50, (asleep ? 53 : 46) - bounce)
        let squash = asleep ? 0.94 + pose.breath * 0.012 : 1 + pose.breath * 0.012
        let shake = pose.mood == .worried ? sin(pose.time * 24) * 0.5 : 0
        let body = shape(pose.provider, radius: 40).applying(CGAffineTransform(translationX: center.x + shake, y: center.y).scaledBy(x: 2 - squash, y: squash))
        let limbs = limbs(pose, center: center)

        // Die-cut border and its shadow.
        var cut = context
        cut.addFilter(.shadow(color: .black.opacity(pose.isDark ? 0.45 : 0.2), radius: 2.2, y: 2))
        cut.drawLayer { layer in
            layer.stroke(body, with: .color(.white), style: round(12))
            layer.fill(body, with: .color(.white))
            for limb in limbs { layer.stroke(limb, with: .color(.white), style: round(15)) }
        }
        for limb in limbs { context.stroke(limb, with: .color(colors.ink), style: round(8.6)) }
        for limb in limbs { context.stroke(limb, with: .color(colors.base), style: round(3.8)) }

        context.fill(body, with: .color(pose.provider == .claude ? Color(red: 1, green: 0.93, blue: 0.87) : Color(red: 0.88, green: 0.98, blue: 0.94)))
        var inside = context
        inside.clip(to: body)
        if pose.level > 0 {
            let front = Wave(level: pose.level, top: center.y - 41, bottom: center.y + 35, amplitude: 2.8 + pose.hover * 3, phase: pose.time * 2.2)
            let back = Wave(level: pose.level, top: center.y - 41, bottom: center.y + 35, amplitude: 2.8 + pose.hover * 3, phase: 2 - pose.time * 1.7)
            inside.fill(back.body, with: .color(colors.light))
            inside.fill(front.body, with: .color(colors.base))
            // Cel shadow: whatever a shifted copy of the body doesn't cover.
            var shade = inside
            shade.clip(to: front.body)
            shade.clip(to: body.applying(CGAffineTransform(translationX: -7, y: -7)), options: .inverse)
            shade.fill(body, with: .color(colors.deep.opacity(0.75)))
        }
        inside.stroke(Path { path in
            path.addArc(center: center, radius: 31, startAngle: .degrees(192), endAngle: .degrees(228), clockwise: false)
        }, with: .color(.white.opacity(0.9)), style: round(4.6))
        context.stroke(body, with: .color(colors.ink), style: round(3.4))

        face(context, pose, center: at(center.x + shake, center.y))
        if asleep { context.snore(from: at(80, 12), time: pose.time, color: pose.isDark ? .white : colors.ink) }
    }

    private static func limbs(_ pose: Pose, center: CGPoint) -> [Path] {
        let x = center.x, y = center.y
        if pose.mood == .asleep {
            return [curve(at(35, 88), at(28, 97), at(17, 96)), curve(at(65, 88), at(72, 97), at(83, 96)), curve(at(14, 58), at(5, 68), at(8, 80)), curve(at(86, 58), at(95, 68), at(92, 80))]
        }
        let feet = 98.0
        let legs = [Path { $0.addLines([at(39, y + 34), at(38, feet), at(33, feet)]) }, Path { $0.addLines([at(61, y + 34), at(62, feet), at(67, feet)]) }]
        let wave = sin(pose.time * 7) * (3 + pose.hover * 4)
        let arms: [Path] = switch pose.mood {
        case .thriving: [curve(at(x - 35, y + 8), at(x - 50, y + 4), at(x - 52, y - 12 - pose.hover * 8)), curve(at(x + 35, y + 8), at(x + 50, y + 2), at(x + 50 + wave, y - 18))]
        case .worried: [curve(at(x - 35, y + 10), at(x - 49, y + 22), at(x - 38, y + 30)), curve(at(x + 35, y + 10), at(x + 49, y + 22), at(x + 38, y + 30))]
        case .unknown: [curve(at(x - 35, y + 10), at(x - 46, y + 20), at(x - 52, y + 8)), curve(at(x + 35, y + 10), at(x + 46, y + 20), at(x + 52, y + 8))]
        default: [curve(at(x - 35, y + 8), at(x - 47, y + 14), at(x - 47, y + 28)), curve(at(x + 35, y + 8), at(x + 48, y + 8 - pose.hover * 10), at(x + 50, y + 26 - pose.hover * 40))]
        }
        return legs + arms
    }

    private static func face(_ context: GraphicsContext, _ pose: Pose, center: CGPoint) {
        let ink = pose.palette.ink, x = center.x, y = center.y
        let gaze = pose.gaze
        for side in [-1.0, 1] {
            let eye = at(x + side * 13.5, y - 3)
            switch pose.mood {
            case .asleep: context.stroke(curve(at(eye.x - 6, eye.y), at(eye.x, eye.y + 7), at(eye.x + 6, eye.y)), with: .color(ink), style: round(3.2))
            case .thriving where pose.hover > 0.4: context.stroke(curve(at(eye.x - 6, eye.y + 3), at(eye.x, eye.y - 8), at(eye.x + 6, eye.y + 3)), with: .color(ink), style: round(3.6))
            default:
                let open = max(0.12, pose.eyeOpenness)
                let look = pose.mood == .unknown ? CGVector(dx: 0.8, dy: -1) : gaze
                context.fill(oval(eye.x + look.dx * 1.6, eye.y + look.dy * 1.4, 9.5, 13 * open), with: .color(ink))
                if open > 0.5 { context.fill(oval(eye.x + look.dx * 1.6 + 1.5, eye.y + look.dy * 1.4 - 3, 3.6, 4), with: .color(.white)) }
                if pose.mood == .worried {
                    context.stroke(Path { $0.move(to: at(eye.x - 5, eye.y - 12 - side * 2.4)); $0.addLine(to: at(eye.x + 5, eye.y - 12 + side * 2.4)) }, with: .color(ink), style: round(3))
                }
            }
        }
        switch pose.mood {
        case .thriving:
            let mouth = Path { path in
                path.move(to: at(x - 8.5, y + 7)); path.addLine(to: at(x + 8.5, y + 7))
                path.addCurve(to: at(x - 8.5, y + 7), control1: at(x + 8, y + 22), control2: at(x - 8, y + 22))
            }
            context.fill(mouth, with: .color(ink))
            var tongue = context
            tongue.clip(to: mouth)
            tongue.fill(oval(x, y + 18, 11, 8), with: .color(Color(red: 1, green: 0.42, blue: 0.46)))
            context.stroke(mouth, with: .color(ink), style: round(2.6))
        case .fine: context.stroke(curve(at(x - 6, y + 9), at(x, y + 15), at(x + 6, y + 9)), with: .color(ink), style: round(3.2))
        case .worried: context.stroke(curve(at(x - 6, y + 15), at(x, y + 8), at(x + 6, y + 15)), with: .color(ink), style: round(3.2))
        case .asleep: context.fill(oval(x, y + 13, 6 + pose.breath, 5.5 + pose.breath), with: .color(ink))
        case .unknown: context.stroke(Path { $0.move(to: at(x - 5, y + 11)); $0.addLine(to: at(x + 5, y + 10)) }, with: .color(ink), style: round(3.2))
        }
    }
}
