import SwiftUI

func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

func oval(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
}

func curve(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint) -> Path {
    Path { $0.move(to: from); $0.addQuadCurve(to: to, control: control) }
}

func round(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

func polar(center: CGPoint, _ radius: (Double) -> Double) -> Path {
    Path { path in
        path.addLines((0..<144).map { step in
            let angle = Double(step) / 144 * 2 * .pi
            let distance = radius(angle)
            return CGPoint(x: center.x + distance * sin(angle), y: center.y - distance * cos(angle))
        })
        path.closeSubpath()
    }
}

func sun(center: CGPoint, radius: Double, rays: Double, depth: Double) -> Path {
    polar(center: center) { radius * (1 - depth + depth * cos(rays * $0)) }
}

/// Higher `sharpness` brings the corners closer to a real hexagon.
func hexagon(center: CGPoint, radius: Double, sharpness: Double) -> Path {
    func norm(_ angle: Double) -> Double {
        pow([0.0, 1, 2].reduce(0) { $0 + pow(abs(cos(angle - .pi / 6 - $1 * .pi / 3)), sharpness) }, 1 / sharpness)
    }
    let corner = norm(0)
    return polar(center: center) { radius * corner / norm($0) }
}

struct Wave {
    let surface: Path
    let body: Path

    init(level: Double, top: Double, bottom: Double, amplitude: Double, phase: Double, cycles: Double = 1.15) {
        let y = bottom - (bottom - top) * min(1, level) * 0.9
        let height = amplitude * min(1, level * 7)
        let line = Path { path in
            path.addLines((0...36).map { step in
                let x = Double(step) / 36
                return CGPoint(x: x * 120 - 10, y: y + height * sin(x * cycles * 2 * .pi + phase))
            })
        }
        surface = line
        body = Path { path in
            path.addPath(line)
            path.addLine(to: at(110, 115))
            path.addLine(to: at(-10, 115))
            path.closeSubpath()
        }
    }
}

extension GraphicsContext {
    func snore(from origin: CGPoint, time: Double, color: Color) {
        for index in 0..<2 {
            let progress = (time / 3.2 + Double(index) / 2).truncatingRemainder(dividingBy: 1)
            let size = 4 + progress * 5
            let x = origin.x + progress * 15 + sin(progress * 7) * 2, y = origin.y - progress * 25
            let letter = Path { $0.addLines([at(x, y), at(x + size, y), at(x, y + size), at(x + size, y + size)]) }
            stroke(letter, with: .color(color.opacity(sin(progress * .pi))), style: round(2.2))
        }
    }

    func drop(at point: CGPoint, size: Double, colors: [Color]) {
        let path = Path { path in
            path.move(to: at(point.x, point.y - size))
            path.addCurve(to: at(point.x, point.y + size * 0.7), control1: at(point.x + size * 1.1, point.y + size * 0.1), control2: at(point.x + size * 0.7, point.y + size * 0.7))
            path.addCurve(to: at(point.x, point.y - size), control1: at(point.x - size * 0.7, point.y + size * 0.7), control2: at(point.x - size * 1.1, point.y + size * 0.1))
        }
        fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: at(point.x, point.y - size), endPoint: at(point.x, point.y + size)))
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}
