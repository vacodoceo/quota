import SwiftUI
import UsageKit

enum RowSymbol: CaseIterable {
    case hours, days, model, resets, install, signIn, alerts, pets
}

/// A row's icon: an object drawn the way the theme draws its characters.
struct RowIcon: View {
    static let side: CGFloat = 26

    let symbol: RowSymbol
    /// `nil` for rows about the app itself.
    let provider: Provider?
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: Self.bleed, y: Self.bleed)
            switch theme.style {
            case .minimal: drawMinimal(in: context)
            case .doodle: drawDoodle(in: context)
            case .sticker: drawSticker(in: context)
            case .mochi: drawMochi(in: context)
            case .bitbot: drawBitbot(in: context)
            }
        }
        .padding(-Self.bleed)
        .frame(width: Self.side, height: Self.side)
        .accessibilityHidden(true)
    }

    /// Room for outlines and shadows.
    private static let bleed: CGFloat = 5

    private var shape: IconShape { symbol.shape }
    private var tint: Color { provider?.tint ?? Color(hex: theme.isDark ? 0x9A9DA8 : 0x80838E) }
    private var deep: Color { provider.map { Palette($0).deep } ?? Color(hex: 0x4E515C) }
    private var ink: Color { provider.map { Palette($0).ink } ?? Color(hex: 0x1E2028) }

    /// Solid, with the details cut out like the eyes.
    private func drawMinimal(in context: GraphicsContext) {
        context.drawLayer { layer in
            layer.fill(shape.body, with: .color(tint))
            var cut = layer
            cut.blendMode = .destinationOut
            for detail in shape.details { cut.stroke(detail, with: .color(.black), style: round(shape.detailWidth)) }
            for extra in shape.extras {
                cut.stroke(extra, with: .color(.black), style: round(2.5))
                layer.fill(extra, with: .color(tint))
            }
        }
    }

    /// Crayon inside a marker outline.
    private func drawDoodle(in context: GraphicsContext) {
        let ink = theme.ink
        for piece in [shape.body] + shape.extras {
            let bounds = piece.boundingRect
            context.fill(piece, with: .color(theme.surface))
            var inside = context
            inside.clip(to: piece)
            let marks = (0..<16).map { index in
                index.isMultiple(of: 2) ? at(bounds.minX - 6 + Double(index) * 2.1, bounds.maxY + 1) : at(bounds.minX - 1 + Double(index) * 2.1, bounds.minY + 1)
            }
            inside.stroke(Path { $0.addLines(marks) }, with: .color(tint), style: round(2.3))
            context.stroke(piece.wobbled, with: .color(ink), style: round(1.5))
        }
        for detail in shape.details { context.stroke(detail.wobbled, with: .color(ink), style: round(1.7)) }
    }

    /// Thick ink and a cel shadow, cut out with a white border.
    private func drawSticker(in context: GraphicsContext) {
        let pieces = shape.extras + [shape.body]
        var cut = context
        cut.addFilter(.shadow(color: .black.opacity(theme.isDark ? 0.45 : 0.25), radius: 1, y: 1))
        cut.drawLayer { layer in
            for piece in pieces { layer.stroke(piece, with: .color(.white), style: round(5)) }
        }
        for piece in pieces {
            context.fill(piece, with: .color(tint))
            var shade = context
            shade.clip(to: piece)
            shade.clip(to: piece.applying(CGAffineTransform(translationX: -2, y: -2)), options: .inverse)
            shade.fill(piece, with: .color(deep.opacity(0.75)))
            context.stroke(piece, with: .color(ink), style: round(1.6))
        }
        for detail in shape.details { context.stroke(detail, with: .color(ink), style: round(shape.detailWidth)) }
    }

    /// Soft gel with a contour and a shine.
    private func drawMochi(in context: GraphicsContext) {
        let milk = switch provider {
        case .claude: Color(hex: 0xFFDFC5)
        case .chatGPT: Color(hex: 0xBEEFDA)
        case nil: Color(hex: 0xE9DDE0)
        }
        let contour = theme.isDark ? milk : provider == nil ? Color(hex: 0x6B4C54) : deep
        for piece in shape.extras + [shape.body] {
            context.fill(piece, with: .color(provider == nil ? Color(hex: 0xB79BA2) : tint))
            var inside = context
            inside.clip(to: piece)
            // What a lowered copy leaves uncovered is the light on top.
            inside.clip(to: piece.applying(CGAffineTransform(translationX: 0, y: 2.6)), options: .inverse)
            inside.fill(piece, with: .color(milk.opacity(0.75)))
            context.stroke(piece, with: .color(contour), style: round(1.2))
        }
        for detail in shape.details { context.stroke(detail, with: .color(ink), style: round(shape.detailWidth)) }
    }

    private func drawBitbot(in context: GraphicsContext) {
        let cell = 2.0
        let colors: [Character: Color] = [
            "#": theme.isDark ? Color(hex: 0x8E97C2) : theme.ink, "o": tint, "w": Color(hex: provider == .chatGPT ? 0xC9F7E6 : provider == .claude ? 0xFFEBC8 : 0xE4E7F2),
        ]
        for (row, line) in symbol.sprite.enumerated() {
            for (column, pixel) in line.enumerated() {
                guard let color = colors[pixel] else { continue }
                context.fill(Path(CGRect(x: Double(column) * cell, y: Double(row) * cell, width: cell, height: cell)), with: .color(color), style: FillStyle(antialiased: false))
            }
        }
    }
}

/// An object in a 26×26 box.
struct IconShape {
    let body: Path
    /// Loose pieces of the same material.
    var extras: [Path] = []
    /// Lines over the body.
    var details: [Path] = []
    var detailWidth = 2.0
}

private func line(_ points: CGPoint...) -> Path { Path { $0.addLines(points) } }

private extension Path {
    /// Traced by hand.
    var wobbled: Path {
        var index = 0.0
        func off(_ point: CGPoint) -> CGPoint {
            index += 1
            return at(point.x + sin(index * 2.3) * 0.45, point.y + cos(index * 1.7) * 0.45)
        }
        return Path { path in
            forEach { element in
                switch element {
                case .move(let to): path.move(to: off(to))
                case .line(let to): path.addLine(to: off(to))
                case .quadCurve(let to, let control): path.addQuadCurve(to: off(to), control: off(control))
                case .curve(let to, let first, let second): path.addCurve(to: off(to), control1: off(first), control2: off(second))
                case .closeSubpath: path.closeSubpath()
                }
            }
        }
    }
}

extension RowSymbol {
    var shape: IconShape {
        switch self {
        case .hours:
            IconShape(body: oval(13, 13, 23, 23), details: [line(at(13, 7.8), at(13, 13.4), at(16.6, 15.4))])
        case .days:
            // Two eyes, like the characters.
            IconShape(
                body: Path(roundedRect: CGRect(x: 2, y: 3.5, width: 22, height: 21), cornerRadius: 6),
                extras: [8, 18].map { Path(roundedRect: CGRect(x: $0 - 1.25, y: 0.75, width: 2.5, height: 6), cornerRadius: 1.25) },
                details: [line(at(6.5, 11), at(19.5, 11)), line(at(10, 15.6), at(10, 17.8)), line(at(16, 15.6), at(16, 17.8))],
                detailWidth: 1.8
            )
        case .model:
            IconShape(body: Path { path in
                let tips = [at(13, 0.8), at(25.2, 13), at(13, 25.2), at(0.8, 13)]
                let waists = [at(15.6, 10.4), at(15.6, 15.6), at(10.4, 15.6), at(10.4, 10.4)]
                path.move(to: tips[0])
                for index in 0..<4 { path.addQuadCurve(to: tips[(index + 1) % 4], control: waists[index]) }
                path.closeSubpath()
            })
        case .resets:
            IconShape(
                body: Path(roundedRect: CGRect(x: 1, y: 4.5, width: 24, height: 17), cornerRadius: 4.5)
                    .subtracting(oval(1, 13, 5.5, 5.5)).subtracting(oval(25, 13, 5.5, 5.5)),
                details: [line(at(16.5, 9.2), at(16.5, 9.8)), line(at(16.5, 12.7), at(16.5, 13.3)), line(at(16.5, 16.2), at(16.5, 16.8))],
                detailWidth: 1.8
            )
        case .install:
            IconShape(
                body: Path(roundedRect: CGRect(x: 2, y: 2, width: 22, height: 22), cornerRadius: 7),
                details: [line(at(13, 7.8), at(13, 17.4)), line(at(9, 13.8), at(13, 17.8), at(17, 13.8))]
            )
        case .signIn:
            // A key.
            IconShape(
                body: oval(8.5, 13, 15, 15).union(Path(roundedRect: CGRect(x: 12, y: 10.5, width: 13, height: 5), cornerRadius: 2))
                    .union(Path(roundedRect: CGRect(x: 19.5, y: 12, width: 4.5, height: 8), cornerRadius: 1.6)),
                details: [line(at(7, 13), at(7.4, 13))],
                detailWidth: 4
            )
        case .alerts:
            IconShape(
                body: Path { path in
                    path.move(to: at(13, 1.5))
                    path.addCurve(to: at(20.8, 10), control1: at(17.6, 1.5), control2: at(20.8, 5))
                    path.addCurve(to: at(23.6, 18.4), control1: at(20.8, 14.4), control2: at(23.6, 16))
                    path.addQuadCurve(to: at(21.6, 20.2), control: at(23.6, 20.2))
                    path.addLine(to: at(4.4, 20.2))
                    path.addQuadCurve(to: at(2.4, 18.4), control: at(2.4, 20.2))
                    path.addCurve(to: at(5.2, 10), control1: at(2.4, 16), control2: at(5.2, 14.4))
                    path.addCurve(to: at(13, 1.5), control1: at(5.2, 5), control2: at(8.4, 1.5))
                    path.closeSubpath()
                },
                extras: [oval(13, 23, 6.4, 4)]
            )
        case .pets:
            IconShape(
                body: Path { path in
                    path.move(to: at(13, 11.4))
                    path.addCurve(to: at(20.6, 20), control1: at(17, 11.4), control2: at(20.6, 16))
                    path.addCurve(to: at(13, 22.6), control1: at(20.6, 25.6), control2: at(16, 22.6))
                    path.addCurve(to: at(5.4, 20), control1: at(10, 22.6), control2: at(5.4, 25.6))
                    path.addCurve(to: at(13, 11.4), control1: at(5.4, 16), control2: at(9, 11.4))
                    path.closeSubpath()
                },
                extras: [oval(3.6, 11.6, 4.6, 6), oval(9.2, 5.2, 4.8, 6.6), oval(16.8, 5.2, 4.8, 6.6), oval(22.4, 11.6, 4.6, 6)]
            )
        }
    }

    /// 13×13 pixels: `#` outline, `o` color, `w` screen.
    var sprite: [String] {
        switch self {
        case .hours:
            ["....#####....", "..##ooooo##..", ".#oowwwwwoo#.", ".#owww#wwwo#.", "#oowww#wwwoo#", "#owwww#wwwwo#", "#owwww####wo#",
             "#owwwwwwwwwo#", "#oowwwwwwwoo#", ".#owwwwwwwo#.", ".#oowwwwwoo#.", "..##ooooo##..", "....#####...."]
        case .days:
            ["..##.....##..", ".###########.", "#ooooooooooo#", "#ooooooooooo#", "#############", "#wwwwwwwwwww#", "#ww##www##ww#",
             "#ww##www##ww#", "#ww##www##ww#", "#wwwwwwwwwww#", "#wwwwwwwwwww#", ".###########."]
        case .model:
            ["......#......", ".....#o#.....", ".....#o#.....", "....#ooo#....", "..##ooooo##..", ".#oooowoooo#.", "#oooowwwoooo#",
             ".#oooowoooo#.", "..##ooooo##..", "....#ooo#....", ".....#o#.....", ".....#o#.....", "......#......"]
        case .resets:
            [".............", ".............", "#############", "#ooooooo#ooo#", "#ooooooooooo#", ".#oooooo#oo#.", ".#ooooooooo#.",
             ".#oooooo#oo#.", "#ooooooooooo#", "#ooooooo#ooo#", "#############"]
        case .install:
            ["....#####....", "....#ooo#....", "....#ooo#....", "....#ooo#....", ".####ooo####.", ".#ooooooooo#.", "..#ooooooo#..",
             "...#ooooo#...", "....#ooo#....", ".....#o#.....", "......#......", ".............", "..#########.."]
        case .signIn:
            [".............", ".............", "..####.......", ".#oooo#......", "#oooooo######", "#oo##ooooooo#", "#oo##ooooooo#",
             "#oooooo###oo#", ".#oooo#..#oo#", "..####...####"]
        case .alerts:
            ["......#......", "....##o##....", "...#ooooo#...", "..#oowoooo#..", "..#owooooo#..", "..#ooooooo#..", "..#ooooooo#..",
             ".#ooooooooo#.", "#ooooooooooo#", "#############", "....#ooo#....", ".....###....."]
        case .pets:
            [".............", "...##...##...", "..#oo#.#oo#..", "..#oo#.#oo#..", "##.##...##.##", "#o#..###..#o#", "##.#ooooo#.##",
             "..#ooooooo#..", "..#ooooooo#..", "..#ooo#ooo#..", "...###.###..."]
        }
    }
}
