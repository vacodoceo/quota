import AppKit
import SwiftUI
import UsageKit

/// Both characters, filled with the quota left. The one to use first is awake.
enum MenuBarIcon {
    private static let side: CGFloat = 16
    private static let gap: CGFloat = 4

    static func image(style: BuddyStyle, usages: [Provider: Usage], suggested: Provider?) -> NSImage {
        let count = CGFloat(Provider.allCases.count)
        let size = NSSize(width: count * side + (count - 1) * gap, height: side)

        let image = NSImage(size: size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            for (index, provider) in Provider.allCases.enumerated() {
                let rect = CGRect(x: CGFloat(index) * (side + gap), y: 0, width: side, height: side)
                let remaining = usages[provider]?.keyLimit?.remainingPercent ?? 0
                draw(style.silhouette(provider), in: rect, level: remaining / 100, isAwake: provider == suggested, context: context)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Provider.allCases.map { provider in
            let remaining = usages[provider]?.keyLimit.map { Copy.percent($0.remainingPercent) }
            return "\(provider.name): \(remaining ?? "sin datos")"
        }.joined(separator: ", ")
        return image
    }

    private static func draw(
        _ silhouette: Path, in rect: CGRect, level: Double, isAwake: Bool, context: CGContext
    ) {
        let bounds = silhouette.boundingRect
        let scale = rect.width / max(bounds.width, bounds.height)
        let body = silhouette
            .offsetBy(dx: -bounds.midX, dy: -bounds.midY)
            .applying(CGAffineTransform(scaleX: scale, y: scale))
            .offsetBy(dx: rect.midX, dy: rect.midY).cgPath
        context.saveGState()
        context.addPath(body)
        context.clip()
        context.setFillColor(NSColor.black.withAlphaComponent(0.3).cgColor)
        context.fill(rect)
        context.setFillColor(NSColor.black.cgColor)
        let filled = body.boundingBoxOfPath.height * level
        context.fill(CGRect(x: rect.minX, y: body.boundingBoxOfPath.maxY - filled, width: rect.width, height: filled))
        context.restoreGState()

        // Eyes are cut out of the liquid, or drawn solid when the liquid doesn't reach them.
        context.saveGState()
        context.setBlendMode(level > 0.5 ? .destinationOut : .normal)
        for x in [0.33, 0.67] {
            let center = CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * 0.48)
            if isAwake {
                context.fillEllipse(in: CGRect(x: center.x - 1.25, y: center.y - 1.75, width: 2.5, height: 3.5))
            } else {
                context.fill(CGRect(x: center.x - 1.5, y: center.y - 0.5, width: 3, height: 1))
            }
        }
        context.restoreGState()
    }
}
