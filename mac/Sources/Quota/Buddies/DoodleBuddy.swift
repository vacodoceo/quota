import SwiftUI
import UsageKit

/// Drawn by hand with a marker: the line wobbles as if every frame were a new drawing.
struct DoodleBuddy: View {
    let provider: Provider
    let remainingPercent: Double?

    var body: some View { Stage(provider: provider, remainingPercent: remainingPercent, framesPerSecond: 12, draw: Self.draw) }

    /// A hand never repeats itself: a small, smooth error that depends on the drawing and the stroke.
    private struct Hand {
        let frame: Double

        func error(_ position: Double, _ stroke: Double) -> Double {
            let seed = frame * 2.7 + stroke * 5.3
            return (sin(position * 0.13 + seed) + sin(position * 0.31 + seed * 1.9) * 0.6) * 0.75
        }

        func line(_ points: [CGPoint], _ stroke: Double) -> Path {
            Path { path in
                path.addLines(points.enumerated().map { index, point in
                    let position = Double(index) * 7
                    return at(point.x + error(position, stroke), point.y + error(position + 40, stroke + 1))
                })
            }
        }
    }

    nonisolated static func silhouette(_ provider: Provider) -> Path {
        provider == .claude ? sun(center: at(50, 50), radius: 50, rays: 9, depth: 0.14) : Path(roundedRect: CGRect(x: 6, y: 6, width: 88, height: 88), cornerRadius: 20)
    }

    private static func draw(_ context: inout GraphicsContext, _ pose: Pose) {
        context.translateBy(x: 0, y: 2)
        // Three drawings on a loop, the way hand-drawn animation "boils".
        let hand = Hand(frame: (pose.time * 6).rounded(.down).truncatingRemainder(dividingBy: 3))
        let ink = Color(white: pose.isDark ? 0.94 : 0.13)
        let center = at(50, 48 - pose.hover * 3 + (pose.mood == .asleep ? 3 : 0))
        let isClaude = pose.provider == .claude

        let outline: [CGPoint] = (0...60).map { step in
            // A bit more than a full turn, so the ends overlap like a real stroke.
            let angle: Double = Double(step) / 60 * 2.06 * .pi + 0.4
            let squareness: Double = pow(pow(abs(sin(angle)), 5) + pow(abs(cos(angle)), 5), 0.2)
            let radius: Double = (isClaude ? 33 + sin(angle * 2) * 0.8 : 33 / squareness) + hand.error(Double(step) * 3, 0)
            return at(center.x + radius * sin(angle), center.y - radius * cos(angle))
        }
        let body = Path { $0.addLines(outline); $0.closeSubpath() }
        context.fill(body, with: .color(pose.isDark ? Color(white: 0.16) : .white))

        if pose.level > 0 {
            let bounds = body.boundingRect
            let surface = bounds.maxY - bounds.height * (0.06 + pose.level * 0.84)
            var inside = context
            inside.clip(to: body)
            // Crayon: one long zigzag from corner to corner.
            let lean = (bounds.maxY - surface) * 0.28
            let marks = (0..<34).map { index -> CGPoint in
                let x = bounds.minX + Double(index) * 4.6 - 20
                guard index.isMultiple(of: 2) else { return at(x - lean, bounds.maxY + 3) }
                return at(x, surface + sin(x * 0.09 + pose.time * 2.4) * (2.2 + pose.hover * 2.5))
            }
            inside.stroke(hand.line(marks, 3), with: .color(pose.provider.tint), style: round(5.6))
        }
        context.stroke(Path { $0.addLines(outline) }, with: .color(ink), style: round(3))

        let strokes = context
        let draw = { (points: [CGPoint], stroke: Double) in
            strokes.stroke(hand.line(points, stroke), with: .color(ink), style: round(3))
        }
        extras(pose, center: center, draw: draw)
        face(context, pose, center: center, ink: ink, draw: draw)
        if pose.mood == .asleep { context.snore(from: at(82, 14), time: pose.time, color: ink) }
    }

    /// Claude has rays and ChatGPT a curl. Both droop when the quota runs low.
    private static func extras(_ pose: Pose, center: CGPoint, draw: ([CGPoint], Double) -> Void) {
        let energy = switch pose.mood {
        case .thriving: 1.0
        case .fine: 0.75
        case .unknown: 0.6
        case .worried: 0.35
        case .asleep: 0.15
        }
        if pose.provider == .claude {
            for ray in 0..<11 {
                let angle = Double(ray) / 11 * 2 * .pi + 0.1
                let shimmer = sin(pose.time * 5 + Double(ray) * 2) * (0.6 + pose.hover * 2)
                let tip = 41.5 + 7 * energy + shimmer
                let points = [38.5, tip].map { (radius: Double) in at(center.x + radius * sin(angle), center.y - radius * cos(angle)) }
                draw(points, 10 + Double(ray))
            }
        } else {
            let top = center.y - 33
            let sway = sin(pose.time * 2) * 1.5
            draw((0...10).map { step in
                let turn = Double(step) / 10
                let angle = turn * 1.7 * .pi
                let x = 50 + sway * turn + sin(angle) * 7 * turn
                let y = top - energy * (13 * min(1, turn * 1.6) + (1 - cos(angle)) * 2)
                return at(x, y)
            }, 9)
            let floor = 97.0
            for side in [-1.0, 1] {
                draw([at(50 + side * 13, center.y + 34), at(50 + side * 13.5, floor - 1), at(50 + side * 20, floor)], 20 + side)
            }
        }
    }

    private static func face(
        _ context: GraphicsContext, _ pose: Pose, center: CGPoint, ink: Color, draw: ([CGPoint], Double) -> Void
    ) {
        let look = pose.mood == .asleep || pose.mood == .unknown ? CGVector.zero : pose.gaze
        for side in [-1.0, 1] {
            let x = 50 + side * 11 + look.dx * 2, y = center.y - 4 + look.dy * 2
            switch pose.mood {
            case .asleep: draw([at(x - 5, y + 1), at(x, y + 4), at(x + 5, y + 1)], 30 + side)
            case .thriving where pose.hover > 0.4: draw([at(x - 5, y + 3), at(x, y - 4), at(x + 5, y + 3)], 30 + side)
            case .unknown: draw([at(x - 3, y - 3), at(x + 3, y + 3)], 30 + side); draw([at(x + 3, y - 3), at(x - 3, y + 3)], 33 + side)
            default:
                context.fill(oval(x, y, 11.5, 14 * max(0.2, pose.eyeOpenness)), with: .color(.white))
                context.stroke(oval(x, y, 11.5, 14 * max(0.2, pose.eyeOpenness)), with: .color(ink), lineWidth: pose.isDark ? 0 : 2.4)
                if pose.eyeOpenness > 0.4 { context.fill(oval(x + look.dx * 2, y + look.dy * 2 + 1, 5, 6), with: .color(Color(white: 0.1))) }
                if pose.mood == .worried { draw([at(x - 5, y - 10 - side * 2), at(x + 5, y - 10 + side * 2)], 36 + side) }
            }
        }
        let y = center.y + 13
        switch pose.mood {
        case .thriving: draw(smile(width: 18, depth: 7, y: y), 40)
        case .fine: draw(smile(width: 12, depth: 3, y: y), 40)
        case .worried: draw((0...4).map { at(42 + Double($0) * 4, y + ($0.isMultiple(of: 2) ? 4 : 0)) }, 40)
        case .asleep: draw([at(47, y + 1), at(50, y - 1), at(53, y + 1), at(50, y + 3), at(47, y + 1)], 40)
        case .unknown: draw([at(44, y + 1), at(56, y)], 40)
        }
    }

    private static func smile(width: Double, depth: Double, y: Double) -> [CGPoint] {
        (0...6).map { step in
            let along = Double(step) / 6
            return at(50 + (along - 0.5) * width, y + sin(along * .pi) * depth)
        }
    }
}
