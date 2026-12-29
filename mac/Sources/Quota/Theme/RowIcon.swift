import SwiftUI

enum RowSymbol {
    case hours, days, model, resets, install, alerts, pets

    var systemName: String {
        switch self {
        case .hours: "clock"
        case .days: "calendar"
        case .model: "sparkle"
        case .resets: "ticket.fill"
        case .install: "arrow.down.to.line"
        case .alerts: "bell.fill"
        case .pets: "pawprint.fill"
        }
    }

    /// 9×9 sprites.
    var pixels: [String] {
        switch self {
        case .hours: ["..#####..", ".#.....#.", "#...#...#", "#...#...#", "#...###.#", "#.......#", "#.......#", ".#.....#.", "..#####.."]
        case .days: [".#.....#.", "#########", "#########", "#.......#", "#.#.#.#.#", "#.......#", "#.#.#.#.#", "#.......#", "#########"]
        case .model: ["....#....", "....#....", "...###...", "..#####..", "#########", "..#####..", "...###...", "....#....", "....#...."]
        case .resets: [".........", "#########", "#....#..#", ".#.....#.", ".#...#.#.", ".#.....#.", "#....#..#", "#########", "........."]
        case .install: ["...###...", "...###...", "...###...", "#########", ".#######.", "..#####..", "...###...", "....#....", "#########"]
        case .alerts: ["....#....", "...###...", "..#####..", "..#####..", "..#####..", "..#####..", ".#######.", "#########", "...###..."]
        case .pets: ["..#...#..", "..#...#..", "#.......#", "#..###..#", "..#####..", ".#######.", ".#######.", ".##...##.", "........."]
        }
    }

    /// Pen strokes in a 26×26 box.
    var strokes: [[CGPoint]] {
        switch self {
        case .hours:
            [(0...22).map { at(13 + sin(Double($0) * 0.3) * (8.6 + sin(Double($0)) * 0.4), 13 - cos(Double($0) * 0.3) * 8.8) },
             [at(13, 8), at(13.3, 13.4), at(17, 15)]]
        case .days:
            [[at(4.6, 7), at(21.6, 6.4), at(21, 21.4), at(5.2, 21.8), at(4.6, 6.4)], [at(5, 11.2), at(21, 10.8)],
             [at(9, 4), at(9.2, 8)], [at(17, 3.8), at(16.8, 7.8)], [at(9, 16.4), at(11.6, 18.6), at(16.8, 13.8)]]
        case .model:
            [[at(7, 21.4), at(13.2, 4), at(18.8, 21.6), at(4.2, 10.8), at(22, 10.2), at(6.6, 21.8)]]
        case .resets:
            [[at(3.6, 8), at(22.4, 7.4), at(22, 11), at(19.8, 13), at(22.2, 15.2), at(22, 19), at(4, 19.4), at(4, 15.4), at(6.2, 13.4), at(3.8, 11.2), at(3.6, 7.6)],
             [at(15.6, 10), at(15.6, 11.6)], [at(15.6, 14.6), at(15.6, 16.4)]]
        case .install:
            [[at(13, 4), at(13.2, 16)], [at(8, 11.4), at(13, 16.8), at(18.2, 11)], [at(5, 21), at(21.4, 20.6)]]
        case .alerts:
            [[at(4.4, 19), at(7, 16), at(7.6, 10.6), at(10, 7), at(13, 6), at(16.2, 7), at(18.4, 10.8), at(19, 16), at(21.8, 18.8), at(4, 19.4)],
             [at(13, 3.4), at(13.1, 5.6)], [at(10.8, 22), at(13, 23), at(15.4, 21.8)]]
        case .pets:
            [[at(7.8, 19.4), at(9.4, 15), at(13, 12.8), at(16.6, 15), at(18.2, 19.2), at(15.6, 21), at(13, 19.8), at(10.4, 21.2), at(7.6, 18.8)],
             [at(5.4, 11.8), at(5.8, 13.6)], [at(10, 6), at(10.2, 8.2)], [at(16, 5.8), at(15.9, 8)], [at(20.6, 11.6), at(20.2, 13.4)]]
        }
    }
}

struct RowIcon: View {
    /// The shaded edge under pixel buttons.
    private static let pixelDepth = 3.0

    let symbol: RowSymbol
    let tint: Color?
    @Environment(\.theme) private var theme

    var body: some View {
        icon.frame(width: 26, height: 26).accessibilityHidden(true)
    }

    @ViewBuilder private var icon: some View {
        let shape = theme.shape(7)
        switch theme.style {
        case .minimal:
            glyph(tint == nil ? theme.ink.opacity(0.6) : .white)
                .background(tint.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(theme.ink.opacity(0.09)), in: shape)
        case .doodle:
            Canvas { context, _ in
                for stroke in symbol.strokes {
                    context.stroke(Path { $0.addLines(stroke) }, with: .color(tint ?? theme.ink.opacity(0.75)), style: round(2.1))
                }
            }
        case .sticker:
            glyph(.white)
                .background(tint ?? Color(hex: 0x6B7080), in: shape)
                .overlay { shape.stroke(Color(hex: 0x14151C), lineWidth: 1.6) }
                .padding(1)
                .background { shape.stroke(.white, lineWidth: 4) }
                .compositingGroup()
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1.2)
        case .mochi:
            glyph(tint == nil ? theme.ink.opacity(0.7) : .white)
                .background {
                    Circle().fill(tint ?? theme.surface).overlay(alignment: .top) {
                        Ellipse().fill(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 17, height: 9).offset(y: 1.5)
                    }
                }
                .shadow(color: (tint ?? theme.ink).opacity(0.35), radius: 2.5, y: 1.5)
        case .bitbot:
            Canvas { context, size in
                let cell = 1.5, origin = (size.width - cell * 9) / 2, top = (size.height - Self.pixelDepth - cell * 9) / 2
                var sprite = Path()
                for (row, line) in symbol.pixels.enumerated() {
                    for (column, pixel) in line.enumerated() where pixel == "#" {
                        sprite.addRect(CGRect(x: origin + Double(column) * cell, y: top + Double(row) * cell, width: cell, height: cell))
                    }
                }
                context.fill(sprite, with: .color(tint == nil ? theme.background : .white), style: FillStyle(antialiased: false))
            }
            .background(alignment: .bottom) { Rectangle().fill(.black.opacity(0.25)).frame(height: Self.pixelDepth) }
            .background(tint ?? theme.ink.opacity(0.7))
            .clipShape(shape)
        }
    }

    private func glyph(_ color: Color) -> some View {
        CenteredSymbol(name: symbol.systemName, size: 12, weight: theme.style == .sticker ? .heavy : .medium, color: color)
            .frame(width: 26, height: 26)
    }
}
