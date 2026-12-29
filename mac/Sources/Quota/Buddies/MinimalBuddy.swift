import SwiftUI
import UsageKit

/// One color, one outline and two eyes, which change color where the liquid covers them.
struct MinimalBuddy: View {
    let provider: Provider
    let remainingPercent: Double?

    var body: some View { Stage(provider: provider, remainingPercent: remainingPercent, draw: Self.draw) }

    nonisolated static func shape(_ provider: Provider, radius: Double) -> Path {
        provider == .claude ? sun(center: at(50, 50), radius: radius, rays: 8, depth: 0.045) : hexagon(center: at(50, 50), radius: radius, sharpness: 11)
    }

    private static func draw(_ context: inout GraphicsContext, _ pose: Pose) {
        let tint = GraphicsContext.Shading.color(pose.provider.tint)
        context.translateBy(x: 50, y: 50)
        context.scaleBy(x: 1 + pose.hover * 0.05, y: 1 + pose.hover * 0.05)
        context.translateBy(x: -50, y: -50)
        context.stroke(shape(pose.provider, radius: 46), with: tint, lineWidth: 3.5)

        let tank = shape(pose.provider, radius: 39.5)
        context.fill(tank, with: .color(pose.provider.tint.opacity(0.14)))
        let eyes = eyes(pose)
        context.fill(eyes, with: tint)
        guard pose.level > 0 else { return }
        context.clip(to: tank)
        context.clip(to: Wave(level: pose.level, top: 10, bottom: 88, amplitude: 1.8 + pose.hover * 2, phase: pose.time * 1.8, cycles: 1.3).body)
        context.fill(tank, with: tint)
        context.fill(eyes, with: .color(pose.isDark ? Color(white: 0.1) : .white))
    }

    private static func eyes(_ pose: Pose) -> Path {
        let look = pose.mood == .asleep || pose.mood == .unknown ? CGVector.zero : pose.gaze
        return Path { path in
            for side in [-1.0, 1] {
                let x = 50 + side * 13 + look.dx * 3.5, y = 47 + look.dy * 3
                switch pose.mood {
                case .asleep:
                    path.addPath(curve(at(x - 6.5, 50), at(x, 56), at(x + 6.5, 50)).strokedPath(round(4)))
                case .unknown:
                    path.addPath(oval(x, 50, 6.5, 6.5))
                case .worried:
                    let lid = Path { $0.move(to: at(x - 5, y - 9 - side * 2.2)); $0.addLine(to: at(x + 5, y - 9 + side * 2.2)) }
                    path.addPath(lid.strokedPath(round(3.6)))
                    path.addPath(oval(x, y + 3, 7.5, 9.5 * max(0.25, pose.eyeOpenness)))
                case .thriving where pose.hover > 0.4:
                    path.addPath(curve(at(x - 6.5, y + 3), at(x, y - 8), at(x + 6.5, y + 3)).strokedPath(round(4.6)))
                case .thriving, .fine:
                    let height = (pose.mood == .thriving ? 19 : 14) * max(0.22, pose.eyeOpenness)
                    path.addRoundedRect(in: CGRect(x: x - 4.2, y: y - height / 2, width: 8.4, height: height), cornerSize: CGSize(width: 4.2, height: min(4.2, height / 2)))
                }
            }
        }
    }
}
