import AppKit
import UsageKit

/// One ring per provider with the quota left; the dot marks the one to use first.
enum MenuBarIcon {
    private static let diameter: CGFloat = 13
    private static let gap: CGFloat = 5
    private static let lineWidth: CGFloat = 2.5

    static func image(usages: [Provider: Usage], suggested: Provider?) -> NSImage {
        let count = CGFloat(Provider.allCases.count)
        let size = NSSize(width: count * diameter + (count - 1) * gap, height: 16)

        let image = NSImage(size: size, flipped: false) { bounds in
            for (index, provider) in Provider.allCases.enumerated() {
                let center = NSPoint(x: diameter / 2 + CGFloat(index) * (diameter + gap), y: bounds.midY)
                let remaining = usages[provider]?.tightestLimit?.remainingPercent
                drawRing(center: center, fraction: (remaining ?? 0) / 100, hasDot: provider == suggested)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Provider.allCases.map { provider in
            let remaining = usages[provider]?.tightestLimit.map { "\(Int($0.remainingPercent.rounded()))%" }
            return "\(provider.name): \(remaining ?? "sin datos")"
        }.joined(separator: ", ")
        return image
    }

    private static func drawRing(center: NSPoint, fraction: Double, hasDot: Bool) {
        let radius = (diameter - lineWidth) / 2

        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = lineWidth
        NSColor.black.withAlphaComponent(0.25).setStroke()
        track.stroke()

        if fraction > 0 {
            let arc = NSBezierPath()
            arc.appendArc(
                withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true
            )
            arc.lineWidth = lineWidth
            NSColor.black.setStroke()
            arc.stroke()
        }
        if hasDot {
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - 1.75, y: center.y - 1.75, width: 3.5, height: 3.5)).fill()
        }
    }
}
