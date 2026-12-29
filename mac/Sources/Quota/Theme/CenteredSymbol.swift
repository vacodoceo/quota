import SwiftUI

/// An SF Symbol centered by what it draws. Symbols align like text, which leaves them up to a point off in small boxes.
struct CenteredSymbol: View {
    let name: String
    let size: CGFloat
    var weight = NSFont.Weight.medium
    let color: Color

    var body: some View {
        if let drawing = SymbolDrawing.of(name, size: size, weight: weight) {
            Image(decorative: drawing, scale: SymbolDrawing.scale)
                .renderingMode(.template)
                .interpolation(.high)
                .foregroundStyle(color)
        }
    }
}

@MainActor
private enum SymbolDrawing {
    static let scale: CGFloat = 8
    private static var known: [String: CGImage] = [:]

    static func of(_ name: String, size: CGFloat, weight: NSFont.Weight) -> CGImage? {
        let key = "\(name) \(size) \(weight.rawValue)"
        if let drawing = known[key] { return drawing }
        let style = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let drawing = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(style).flatMap(centered)
        known[key] = drawing
        return drawing
    }

    private static func centered(_ image: NSImage) -> CGImage? {
        let (width, height) = (Int(image.size.width * scale), Int(image.size.height * scale))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32
        ), let pixels = bitmap.bitmapData else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        var visible = CGRect.null
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 100 {
                visible = visible.union(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        guard !visible.isNull, let drawing = bitmap.cgImage?.cropping(to: visible) else { return nil }

        // In an even box, a side of even points never lands between pixels, not even on 1x screens.
        let side = Int((max(visible.width, visible.height) / scale / 2).rounded(.up) * 2 * scale)
        let canvas = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        canvas?.draw(drawing, in: CGRect(
            x: (CGFloat(side) - visible.width) / 2, y: (CGFloat(side) - visible.height) / 2,
            width: visible.width, height: visible.height
        ))
        return canvas?.makeImage()
    }
}
