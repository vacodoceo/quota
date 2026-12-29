// Draws AppIcon.icns. Run `swift make-icon.swift` after changing it.
import SwiftUI

/// The app is one more character: a tank with the quota of both providers.
struct AppIcon: View {
    /// macOS leaves a margin around the tile: 824 of 1024.
    private static let tile = 824.0

    var body: some View {
        Canvas { context, _ in
            context.fill(Self.liquid(level: 285, phase: 2.6), with: .color(Color(red: 0.10, green: 0.70, blue: 0.55)))
            context.fill(Self.liquid(level: 495, phase: 0.2), with: .color(Color(red: 0.91, green: 0.49, blue: 0.34)))
            for x in [282.0, 542] {
                let eye = CGRect(x: x - 47, y: 345, width: 94, height: 214)
                context.fill(Path(roundedRect: eye, cornerRadius: 47), with: .color(.white))
            }
        }
        .background(Color(red: 0.98, green: 0.94, blue: 0.90))
        .frame(width: Self.tile, height: Self.tile)
        .clipShape(.rect(cornerRadius: 186, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
        .frame(width: 1024, height: 1024)
    }

    private static func liquid(level: Double, phase: Double) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: tile))
            for x in stride(from: 0, through: tile, by: 4) {
                path.addLine(to: CGPoint(x: x, y: level + sin(x / tile * 2.2 * .pi + phase) * 32))
            }
            path.addLine(to: CGPoint(x: tile, y: tile))
        }
    }
}

@MainActor
func png(pixels: Double) -> Data {
    let renderer = ImageRenderer(content: AppIcon().scaleEffect(pixels / 1024).frame(width: pixels, height: pixels))
    return NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
}

let folder = URL.temporaryDirectory.appending(path: "Quota.iconset")
try? FileManager.default.removeItem(at: folder)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let image = MainActor.assumeIsolated { png(pixels: Double(side * scale)) }
        try image.write(to: folder.appending(path: "icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"))
    }
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", folder.path, "-o", "AppIcon.icns"]
)
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: folder)
