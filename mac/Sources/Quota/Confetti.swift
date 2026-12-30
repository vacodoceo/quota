import SwiftUI
import UsageKit

/// A burst of paper in the characters' colors, cut in the shape of each theme.
struct Confetti: View {
    static let duration = 4.0

    /// Where it comes out, falling from there.
    let origin: CGPoint

    @Environment(\.theme) private var theme
    @State private var start = Date.now
    @State private var pieces = (0..<220).map { _ in Piece() }

    private struct Piece {
        let angle = Double.random(in: 0.02...0.98) * .pi
        let speed = Double.random(in: 250...1500)
        let fall = Double.random(in: 90...230)
        let size = Double.random(in: 10...18)
        let spin = Double.random(in: -7...7)
        let sway = Double.random(in: 0...(2 * .pi))
        let color = Int.random(in: 0..<4)
    }

    var body: some View {
        let colors = Provider.allCases.flatMap { [Palette($0).base, Palette($0).light] }
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let time = timeline.date.timeIntervalSince(start)
                context.opacity = min(1, max(0, (Self.duration - time) / 0.8))
                for piece in pieces {
                    // Air stops the burst, and then it drifts down.
                    let reach = piece.speed * (1 - exp(-2.6 * time)) / 2.6
                    var paper = context
                    paper.translateBy(
                        x: origin.x + cos(piece.angle) * reach + sin(time * 3 + piece.sway) * 10,
                        y: origin.y + sin(piece.angle) * reach + piece.fall * time
                    )
                    draw(piece, turn: time * piece.spin + piece.sway, color: colors[piece.color], in: &paper)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ piece: Piece, turn: Double, color: Color, in context: inout GraphicsContext) {
        let size = piece.size
        let square = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        switch theme.style {
        case .minimal:
            context.rotate(by: .radians(turn))
            context.scaleBy(x: 1, y: max(0.15, abs(cos(turn * 1.7))))
            context.fill(Path(roundedRect: square.insetBy(dx: 0, dy: size * 0.22), cornerRadius: 1.5), with: .color(color))
        case .doodle:
            context.rotate(by: .radians(turn))
            let scribble = Path { $0.addLines((0..<5).map { at(Double($0) * 5 - 10, $0.isMultiple(of: 2) ? -4 : 4) }) }
            context.stroke(scribble, with: .color(color), style: round(3))
        case .sticker:
            let dot = Path(ellipseIn: square)
            context.stroke(dot, with: .color(.white), lineWidth: 4)
            context.fill(dot, with: .color(color))
        case .mochi: context.fill(Path(ellipseIn: square.insetBy(dx: -1, dy: -1)), with: .color(color))
        case .bitbot: context.fill(Path(square), with: .color(color), style: FillStyle(antialiased: false))
        }
    }
}
