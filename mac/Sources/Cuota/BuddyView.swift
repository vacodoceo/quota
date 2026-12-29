import SwiftUI
import UsageKit

enum Mood {
    case thriving, fine, worried, asleep, unknown

    init(remainingPercent: Double?) {
        switch remainingPercent {
        case nil: self = .unknown
        case let percent? where percent > 60: self = .thriving
        case let percent? where percent > 20: self = .fine
        case let percent? where percent > 5: self = .worried
        default: self = .asleep
        }
    }
}

/// A provider's character: its body fills up with the quota left and its face shows how it's doing.
struct BuddyView: View {
    let provider: Provider
    let remainingPercent: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var level: Double = 0
    @State private var isTickled = false
    @State private var isOnScreen = false

    var body: some View {
        let shape = BuddyShape(provider: provider)
        let agitation = isTickled ? 2.0 : 1.0
        ZStack {
            shape.fill(provider.tint.opacity(0.22))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !isOnScreen || reduceMotion)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    Liquid(level: level, agitation: agitation, phase: 2 - time * 1.7).fill(provider.tint.opacity(0.45))
                    Liquid(level: level, agitation: agitation, phase: time * 2.4).fill(provider.tint.gradient)
                }
            }
            .clipShape(shape)
            Face(mood: Mood(remainingPercent: remainingPercent))
        }
        .background(ScreenVisibilityReader(isOnScreen: $isOnScreen))
        .rotationEffect(.degrees(isTickled ? 10 : 0))
        .scaleEffect(isTickled ? 1.08 : 1)
        .onHover { hovering in
            guard !reduceMotion else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.6)) { isTickled = hovering }
        }
        .onAppear { fill() }
        .onChange(of: remainingPercent) { fill() }
        .accessibilityHidden(true)
    }

    private func fill() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.3)) {
            level = (remainingPercent ?? 0) / 100
        }
    }
}

struct BuddyShape: Shape {
    let provider: Provider

    func path(in rect: CGRect) -> Path {
        let (bumps, depth): (Double, Double) = switch provider {
        case .chatGPT: (6, 0.05)
        case .claude: (11, 0.06)
        }
        let radius = min(rect.width, rect.height) / 2 / (1 + depth)
        return Path { path in
            path.addLines((0..<180).map { step in
                let angle = Double(step) / 180 * 2 * .pi
                let distance = radius * (1 + depth * cos(bumps * angle))
                return CGPoint(x: rect.midX + distance * sin(angle), y: rect.midY - distance * cos(angle))
            })
            path.closeSubpath()
        }
    }
}

private struct Liquid: Shape {
    /// Even a full body leaves some room at the top, so the waves always show.
    private static let fullHeight = 0.88

    var level: Double
    var agitation: Double
    let phase: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, agitation) }
        set { (level, agitation) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        guard level > 0 else { return Path() }
        let surface = rect.maxY - rect.height * level * Self.fullHeight
        let wave = rect.height * 0.05 * agitation * min(1, level * 8)
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            for step in 0...32 {
                let x = Double(step) / 32
                let y = surface + wave * sin(x * 2.4 * .pi + phase)
                path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: y))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// The panel's views stay alive while it is closed, so the waves need to know when to stop.
private struct ScreenVisibilityReader: NSViewRepresentable {
    @Binding var isOnScreen: Bool

    func makeNSView(context: Context) -> ReaderView {
        ReaderView { isOnScreen = $0 }
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        private let onChange: (Bool) -> Void

        init(onChange: @escaping (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window else { return onChange(false) }
            center.addObserver(
                self, selector: #selector(report), name: NSWindow.didChangeOcclusionStateNotification, object: window
            )
            report()
        }

        @objc private func report() {
            let isVisible = window?.occlusionState.contains(.visible) ?? false
            DispatchQueue.main.async { [onChange] in onChange(isVisible) }
        }
    }
}

private struct Face: View {
    let mood: Mood
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // The panel's translucent background hides anything drawn here with the hierarchical styles.
        let ink = GraphicsContext.Shading.color(colorScheme == .dark ? .white : Color(white: 0.12))
        Canvas { context, size in
            let unit = size.width / 100
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            func stroke(_ build: (inout Path) -> Void) {
                context.stroke(
                    Path(build), with: ink, style: StrokeStyle(lineWidth: 5 * unit, lineCap: .round)
                )
            }

            for x in [34.0, 66.0] {
                switch mood {
                case .asleep:
                    stroke { $0.move(to: point(x - 7, 45)); $0.addQuadCurve(to: point(x + 7, 45), control: point(x, 53)) }
                case .unknown:
                    stroke { $0.move(to: point(x - 5, 46)); $0.addLine(to: point(x + 5, 46)) }
                default:
                    let eye = CGRect(x: (x - 5) * unit, y: 38 * unit, width: 10 * unit, height: 14 * unit)
                    context.fill(Path(ellipseIn: eye), with: ink)
                }
            }

            switch mood {
            case .thriving:
                var mouth = Path()
                mouth.move(to: point(38, 60))
                mouth.addQuadCurve(to: point(62, 60), control: point(50, 82))
                mouth.closeSubpath()
                context.fill(mouth, with: ink)
            case .fine:
                stroke { $0.move(to: point(41, 62)); $0.addQuadCurve(to: point(59, 62), control: point(50, 71)) }
            case .worried:
                stroke { $0.move(to: point(41, 68)); $0.addQuadCurve(to: point(59, 68), control: point(50, 58)) }
            case .asleep:
                let mouth = CGRect(x: 46 * unit, y: 60 * unit, width: 8 * unit, height: 9 * unit)
                context.fill(Path(ellipseIn: mouth), with: ink)
            case .unknown:
                stroke { $0.move(to: point(43, 64)); $0.addLine(to: point(57, 64)) }
            }
        }
    }
}

extension Provider {
    var tint: Color {
        switch self {
        case .chatGPT: Color(red: 0.10, green: 0.70, blue: 0.55)
        case .claude: Color(red: 0.91, green: 0.49, blue: 0.34)
        }
    }
}
