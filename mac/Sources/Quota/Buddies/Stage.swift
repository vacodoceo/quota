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

/// What a character needs to draw one frame. Drawings use a 100×100 space centered on the body.
struct Pose {
    let provider: Provider
    let mood: Mood
    let isDark: Bool
    let time: Double
    /// 0...1, the quota left.
    let level: Double
    /// 0...1, how much the pointer is exciting it.
    let hover: Double

    var palette: Palette { Palette(provider) }
    private var seed: Double { provider == .claude ? 0 : 1.7 }

    /// 1 is open, 0 is closed. Blinks every few seconds, sometimes twice.
    var eyeOpenness: Double {
        let cycle = (time + seed).truncatingRemainder(dividingBy: 4.6)
        return [0.0, 0.32].reduce(1.0) { open, start in
            let progress = (cycle - start) / 0.2
            return (0...1).contains(progress) ? min(open, abs(progress * 2 - 1)) : open
        }
    }

    /// Where it looks: rests on a point, then glances at the next one.
    var gaze: CGVector {
        let spots: [CGVector] = [.init(dx: 0, dy: 0), .init(dx: 0.9, dy: -0.2), .init(dx: 0.2, dy: 0.3), .init(dx: -0.9, dy: 0), .init(dx: 0, dy: -0.5)]
        let position = (time + seed * 3) / 2.3
        let index = Int(position.rounded(.down))
        let eased = min(1, position.truncatingRemainder(dividingBy: 1) * 9)
        let from = spots[index % spots.count], to = spots[(index + 1) % spots.count]
        let blend = eased * eased * (3 - 2 * eased)
        return CGVector(dx: from.dx + (to.dx - from.dx) * blend, dy: from.dy + (to.dy - from.dy) * blend)
    }

    var breath: Double { sin(time * (mood == .asleep ? 1.3 : 2.2) + seed) }
}

struct Palette {
    let light, base, deep, ink: Color

    init(_ provider: Provider) {
        switch provider {
        case .claude:
            light = Color(red: 1.00, green: 0.73, blue: 0.55)
            base = Color(red: 0.93, green: 0.48, blue: 0.32)
            deep = Color(red: 0.73, green: 0.27, blue: 0.16)
            ink = Color(red: 0.25, green: 0.08, blue: 0.05)
        case .chatGPT:
            light = Color(red: 0.50, green: 0.94, blue: 0.78)
            base = Color(red: 0.09, green: 0.70, blue: 0.55)
            deep = Color(red: 0.02, green: 0.44, blue: 0.37)
            ink = Color(red: 0.01, green: 0.18, blue: 0.16)
        }
    }
}

/// Runs the clock, the liquid and the hover reaction, and hands each frame to `draw`.
struct Stage: View {
    let provider: Provider
    let remainingPercent: Double?
    var framesPerSecond: Double = 24
    let draw: (inout GraphicsContext, Pose) -> Void

    @Environment(\.isStill) private var isStill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var level: Double = 0
    @State private var hover: Double = 0
    @State private var isOnScreen = false
    @State private var clock = PausableClock()
    @Environment(\.isResting) private var isResting
    @Environment(\.isExcited) private var isExcited

    private var holdsStill: Bool { isStill || reduceMotion }
    private var isPaused: Bool { !isOnScreen || holdsStill || isResting }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: isPaused)) { context in
            FrameCanvas(level: level, hover: hover, draw: { canvas, level, hover in
                draw(&canvas, Pose(
                    provider: provider, mood: Mood(remainingPercent: remainingPercent), isDark: colorScheme == .dark,
                    time: holdsStill ? 1.5 : clock.time(at: context.date),
                    level: level, hover: hover
                ))
            })
        }
        .background(ScreenVisibilityReader(isOnScreen: $isOnScreen))
        .contentShape(.rect)
        .onHover(perform: excite)
        .onChange(of: isExcited) { excite(isExcited) }
        .onChange(of: isPaused, initial: true) { clock.setPaused(isPaused, at: .now) }
        .onAppear(perform: fill)
        .onChange(of: remainingPercent, fill)
        .accessibilityHidden(true)
    }

    private func excite(_ isExcited: Bool) {
        withAnimation(holdsStill ? nil : .spring(duration: 0.45, bounce: 0.55)) { hover = isExcited ? 1 : 0 }
    }

    private func fill() {
        withAnimation(holdsStill ? nil : .spring(duration: 0.9, bounce: 0.3)) { level = (remainingPercent ?? 0) / 100 }
    }
}

extension EnvironmentValues {
    /// Draws characters without motion, for thumbnails.
    @Entry var isStill = false
    /// Freezes characters where they are.
    @Entry var isResting = false
    /// Makes characters react as if the pointer were over them.
    @Entry var isExcited = false
}

/// Time that only advances while running, so characters resume from the pose they stopped at.
private struct PausableClock {
    private var elapsed = Double.random(in: 0..<60)
    private var startedAt: Date?

    func time(at date: Date) -> Double { elapsed + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0) }

    mutating func setPaused(_ isPaused: Bool, at date: Date) {
        if isPaused {
            elapsed = time(at: date)
            startedAt = nil
        } else if startedAt == nil {
            startedAt = date
        }
    }
}

private struct FrameCanvas: View, Animatable {
    /// Room around the body for shadows, limbs and floating details.
    private static let bleed: CGFloat = 14

    var level: Double
    var hover: Double
    let draw: (inout GraphicsContext, Double, Double) -> Void

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, hover) }
        set { (level, hover) = (newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { context, size in
            var context = context
            context.translateBy(x: Self.bleed, y: Self.bleed)
            let unit = (size.width - Self.bleed * 2) / 100
            context.scaleBy(x: unit, y: unit)
            draw(&context, max(0, level), hover)
        }
        .padding(-Self.bleed)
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
