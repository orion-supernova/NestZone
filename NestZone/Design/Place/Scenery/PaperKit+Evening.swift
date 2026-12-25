import SwiftUI

/// The cut-paper pieces the evening places share (calendar, movies, money,
/// messages and the empty pictures): tones that dim for dark, a soft contact
/// shadow, steam, a mug and a potted plant. Light is from the upper left, as
/// it is for Nestie, and every object keeps to three tones.

/// One paper colour and what it becomes under dark appearance. Dark is dimmed
/// paper, not the bright sheet on a darker field.
struct EveningTone: Sendable {
    let light: Color
    let dark: Color

    init(_ light: UInt32, _ dark: UInt32) {
        self.light = Self.color(light)
        self.dark = Self.color(dark)
    }

    func callAsFunction(_ isDark: Bool) -> Color { isDark ? dark : light }

    private static func color(_ hex: UInt32) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum EveningPaper {
    static let cream = EveningTone(0xF9EBCF, 0xD9C7A6)
    static let creamShade = EveningTone(0xE9CFA6, 0xB49B76)
    static let yellow = EveningTone(0xF8D775, 0xD6AE4C)
    static let yellowShade = EveningTone(0xE9B440, 0xAB842F)
    static let coral = EveningTone(0xEC8A70, 0xBA6555)
    static let coralShade = EveningTone(0xCF6351, 0x944A41)
    static let blush = EveningTone(0xF6BCAA, 0xC48C82)
    static let red = EveningTone(0xD4492F, 0xA63B2B)
    static let redShade = EveningTone(0xA93220, 0x7D281D)
    static let blue = EveningTone(0x3D62BE, 0x3A549C)
    static let blueShade = EveningTone(0x2B4A9E, 0x2A3D77)
    static let blueLight = EveningTone(0x7592DB, 0x5D73B3)
    static let green = EveningTone(0x2F8063, 0x2A6450)
    static let greenShade = EveningTone(0x1C5747, 0x16463A)
    static let greenLight = EveningTone(0x58A67F, 0x458565)
    static let ink = EveningTone(0x2A1730, 0x1A0E20)

    /// A soft contact shadow: two flat ellipses, no blur.
    static func shadow(_ context: GraphicsContext, x: Double, y: Double, width: Double, strength: Double = 1) {
        var c = context
        c.opacity *= strength
        c.fill(Path(ellipseIn: CGRect(x: x - width / 2, y: y - 2.6, width: width, height: 5.2)), with: .color(.black.opacity(0.13)))
        c.fill(Path(ellipseIn: CGRect(x: x - width * 0.34, y: y - 1.6, width: width * 0.68, height: 3.2)), with: .color(.black.opacity(0.13)))
    }

    /// A slow, slightly irregular swing in about -1...1: two sines that never
    /// quite line up again, so nothing loops like a machine.
    static func drift(_ time: Double, period: Double, phase: Double = 0) -> Double {
        sin(time / period * 2 * .pi + phase) * 0.7
            + sin(time / (period * 0.618) * 2 * .pi + phase * 2.3) * 0.3
    }

    /// Eases out, without overshoot: for anything about money.
    static func ease(_ t: Double) -> Double {
        let u = 1 - min(max(t, 0), 1)
        return 1 - u * u * u
    }

    /// Overshoots once and settles: flags, mugs and popcorn.
    static func pop(_ t: Double) -> Double {
        let u = min(max(t, 0), 1) - 1
        return 1 + 2.4 * u * u * u + 1.4 * u * u
    }

    // MARK: Steam

    private static let wisp = Path { p in
        p.move(to: CGPoint(x: 0, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -7), control1: CGPoint(x: 3.4, y: -2), control2: CGPoint(x: 3, y: -5))
        p.addCurve(to: CGPoint(x: 0, y: -14), control1: CGPoint(x: -3, y: -9), control2: CGPoint(x: -3.4, y: -12))
    }

    /// Three wisps that rise, lean and fade, each on its own clock. White on a
    /// field; a pale ground needs a warmer `color` to show them.
    static func steam(
        _ context: GraphicsContext, x: Double, y: Double, time: Double,
        seed: Double = 0, scale: Double = 1, strength: Double = 1, color: Color = .white
    ) {
        guard strength > 0.01 else { return }
        for index in 0..<3 {
            let i = Double(index)
            let period = 2.9 + i * 0.47
            let t = fraction(time / period + i * 0.37 + seed * 0.21)
            let fade = sin(t * .pi)
            var c = context
            c.opacity *= fade * 0.6 * strength
            c.translateBy(
                x: x + (i - 1) * 7 * scale + drift(time, period: 3.7, phase: seed + i) * 1.6,
                y: y - t * 13 * scale
            )
            c.scaleBy(x: scale, y: scale * (0.65 + t * 0.4))
            c.stroke(wisp, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    static func fraction(_ value: Double) -> Double { value - value.rounded(.down) }

    // MARK: Mug

    private static let mugBody = Path { p in
        p.move(to: CGPoint(x: -13, y: -26))
        p.addLine(to: CGPoint(x: 13, y: -26))
        p.addLine(to: CGPoint(x: 13, y: -8))
        p.addQuadCurve(to: CGPoint(x: 5, y: 0), control: CGPoint(x: 13, y: 0))
        p.addLine(to: CGPoint(x: -5, y: 0))
        p.addQuadCurve(to: CGPoint(x: -13, y: -8), control: CGPoint(x: -13, y: 0))
        p.closeSubpath()
    }
    private static let mugShade = Path { p in
        p.move(to: CGPoint(x: 5, y: -26))
        p.addLine(to: CGPoint(x: 13, y: -26))
        p.addLine(to: CGPoint(x: 13, y: -8))
        p.addQuadCurve(to: CGPoint(x: 5, y: 0), control: CGPoint(x: 13, y: 0))
        p.closeSubpath()
    }
    private static let mugHandle = Path { p in
        p.move(to: CGPoint(x: 12, y: -21))
        p.addCurve(to: CGPoint(x: 12, y: -8), control1: CGPoint(x: 23, y: -22), control2: CGPoint(x: 23, y: -7))
    }
    private static let mugRim = Path(ellipseIn: CGRect(x: -13, y: -29, width: 26, height: 6))
    private static let mugDrink = Path(ellipseIn: CGRect(x: -10.5, y: -27.6, width: 21, height: 3.6))
    private static let mugBand = Path(CGRect(x: -13, y: -17, width: 26, height: 3.5))
    private static let mugShine = Path(roundedRect: CGRect(x: -9.5, y: -21, width: 3, height: 13), cornerRadius: 1.5)

    private static let mugTones: [(body: EveningTone, shade: EveningTone)] = [
        (coral, coralShade), (blue, blueShade), (yellow, yellowShade), (greenLight, green),
    ]

    /// A mug standing on `(x, y)`.
    static func mug(_ context: GraphicsContext, x: Double, y: Double, tone: Int, isDark: Bool, scale: Double = 1) {
        var c = context
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        let pair = mugTones[((tone % mugTones.count) + mugTones.count) % mugTones.count]
        c.stroke(mugHandle, with: .color(pair.shade(isDark)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
        c.fill(mugBody, with: .color(pair.body(isDark)))
        c.fill(mugShade, with: .color(pair.shade(isDark)))
        c.fill(mugBand, with: .color(cream(isDark).opacity(0.85)))
        c.fill(mugShine, with: .color(.white.opacity(0.28)))
        c.fill(mugRim, with: .color(cream(isDark)))
        c.fill(mugDrink, with: .color(ink(isDark).opacity(0.75)))
    }

    // MARK: Plant

    private static let leaf = Path { p in
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 0, y: -26), control1: CGPoint(x: -11, y: -7), control2: CGPoint(x: -9, y: -21))
        p.addCurve(to: .zero, control1: CGPoint(x: 9, y: -21), control2: CGPoint(x: 11, y: -7))
    }
    private static let leafHalf = Path { p in
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: 0, y: -26), control1: CGPoint(x: -11, y: -7), control2: CGPoint(x: -9, y: -21))
        p.closeSubpath()
    }
    private static let pot = Path { p in
        p.move(to: CGPoint(x: -14, y: -20))
        p.addLine(to: CGPoint(x: 14, y: -20))
        p.addLine(to: CGPoint(x: 10, y: -2))
        p.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 9.6, y: 0))
        p.addLine(to: CGPoint(x: -7, y: 0))
        p.addQuadCurve(to: CGPoint(x: -10, y: -2), control: CGPoint(x: -9.6, y: 0))
        p.closeSubpath()
    }
    private static let potShade = Path { p in
        p.move(to: CGPoint(x: 5, y: -20))
        p.addLine(to: CGPoint(x: 14, y: -20))
        p.addLine(to: CGPoint(x: 10, y: -2))
        p.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 9.6, y: 0))
        p.addLine(to: CGPoint(x: 3, y: 0))
        p.closeSubpath()
    }
    private static let potRim = Path(roundedRect: CGRect(x: -16, y: -23, width: 32, height: 6), cornerRadius: 2)

    /// Leaves as (angle in degrees, size, x), back ones first.
    private static let leaves: [(angle: Double, size: Double, x: Double)] = [
        (-58, 0.85, -4), (52, 0.9, 4), (-8, 1.3, -1), (-32, 1.05, -3), (27, 1.12, 3), (6, 0.78, 1),
    ]

    /// A leafy plant in a pot standing on `(x, y)`; the leaves stir.
    static func plant(_ context: GraphicsContext, x: Double, y: Double, time: Double, isDark: Bool, scale: Double = 1) {
        shadow(context, x: x, y: y, width: 34 * scale)
        var c = context
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        for (index, item) in leaves.enumerated() {
            var l = c
            l.translateBy(x: item.x, y: -21)
            l.rotate(by: .degrees(item.angle + drift(time, period: 5.3, phase: Double(index) * 1.7) * 3.2))
            l.scaleBy(x: item.size, y: item.size)
            l.fill(leaf, with: .color(index < 2 ? greenShade(isDark) : green(isDark)))
            l.fill(leafHalf, with: .color(index < 2 ? green(isDark) : greenLight(isDark)))
        }
        c.fill(pot, with: .color(blue(isDark)))
        c.fill(potShade, with: .color(blueShade(isDark)))
        c.fill(potRim, with: .color(blueLight(isDark)))
    }
}

extension EveningPaper {
    private static let room = Path(CGRect(x: 0, y: 0, width: 390, height: 160))
    private static let dusk = Gradient(stops: [
        .init(color: .black.opacity(0), location: 0), .init(color: .black, location: 1),
    ])

    /// The light going out: nothing at the top, where the picture meets the
    /// bar's own colour, so no line is drawn across the place.
    static func darken(_ context: GraphicsContext, by amount: Double) {
        var c = context
        c.opacity *= amount
        c.fill(room, with: .linearGradient(dusk, startPoint: .zero, endPoint: CGPoint(x: 0, y: 46)))
    }
}
