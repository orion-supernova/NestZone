import SwiftUI

/// One colour of cut paper and its dusk. In dark appearance paper is the same
/// paper in less light, so the pair is derived once rather than picked by eye
/// for every object.
struct HomeTone: Sendable {
    let light: Color
    let dark: Color

    init(_ hex: UInt32, dim: Double = 0.76) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        light = Color(.sRGB, red: red, green: green, blue: blue)
        // Blue loses least, as it does at dusk.
        dark = Color(.sRGB, red: red * dim * 0.97, green: green * dim * 0.97, blue: blue * (dim + 0.05))
    }

    func callAsFunction(_ isDark: Bool) -> GraphicsContext.Shading {
        .color(isDark ? dark : light)
    }
}

/// The paper the home places share.
enum HomePaper {
    static let ink = HomeTone(0x2A1730)
    static let cream = HomeTone(0xF7E6C8)
    static let creamShade = HomeTone(0xE2CBA4)
    static let white = HomeTone(0xFFF8EC, dim: 0.8)
    static let coral = HomeTone(0xE9836B)
    static let coralShade = HomeTone(0xCF6650)
    static let pink = HomeTone(0xF4B9A7)
    static let pinkShade = HomeTone(0xDF9A87)
    static let yellow = HomeTone(0xF7D774, dim: 0.82)
    static let yellowShade = HomeTone(0xE0B246)
    static let orange = HomeTone(0xF28C28)
    static let orangeShade = HomeTone(0xD36F14)
    static let red = HomeTone(0xC93F29)
    static let redShade = HomeTone(0x9C2C17)
    static let plum = HomeTone(0x8E3A6C)
    static let plumShade = HomeTone(0x6C2750)
    static let green = HomeTone(0x2E7A62)
    static let greenShade = HomeTone(0x1C5747)
    static let sage = HomeTone(0x7FBF9C)
    static let sageShade = HomeTone(0x5C9C7A)
    static let blue = HomeTone(0x3A5FBE)
    static let blueShade = HomeTone(0x25408C)
    static let sky = HomeTone(0xA9C8F0)
    static let skyShade = HomeTone(0x83A5D8)
    static let lime = HomeTone(0xA6C957)
    static let limeShade = HomeTone(0x82A63C)
    static let wood = HomeTone(0xD9A862)
    static let woodShade = HomeTone(0xA8743C)
    static let bark = HomeTone(0x6B3A2A)

    /// The one soft contact shadow.
    static let shadow = Color.black.opacity(0.17)
    static let glint = Color.white.opacity(0.55)

    /// A steady number between 0 and 1 for a thing, so two things differ and
    /// one thing is the same every frame and every launch.
    static func chance(_ seed: UInt32, _ salt: UInt32 = 0) -> Double {
        var x = seed &* 2_654_435_761 &+ salt &* 40_503
        x ^= x >> 15
        x = x &* 2_246_822_519
        x ^= x >> 13
        return Double(x % 10_000) / 10_000
    }

    /// The same number for the same words. `hashValue` changes every launch.
    static func seed(_ text: String) -> UInt32 {
        text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }

    /// Two swings that never quite line up, between -1 and 1.
    static func breeze(_ time: Double, _ phase: Double, speed: Double = 1) -> Double {
        sin(time * speed * 1.31 + phase) * 0.65 + sin(time * speed * 2.23 + phase * 1.7) * 0.35
    }

    /// 0 to 1 with a small overshoot, for things that land.
    static func settle(_ x: Double) -> Double {
        let t = x - 1
        return 1 + t * t * (2.7 * t + 1.7)
    }

    static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    static func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }

    /// A wisp of steam, drawn once and moved.
    static let wisp = Path { p in
        p.move(to: CGPoint(x: 0, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -9), control1: CGPoint(x: -6, y: -3), control2: CGPoint(x: -5, y: -6))
        p.addCurve(to: CGPoint(x: 0, y: -18), control1: CGPoint(x: 5, y: -12), control2: CGPoint(x: 6, y: -15))
    }

    static let leaf = Path { p in
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -16), control: CGPoint(x: -9, y: -9))
        p.addQuadCurve(to: .zero, control: CGPoint(x: 9, y: -9))
    }

    static let star = Path { p in
        p.move(to: CGPoint(x: 0, y: -4))
        p.addQuadCurve(to: CGPoint(x: 4, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: 4), control: .zero)
        p.addQuadCurve(to: CGPoint(x: -4, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -4), control: .zero)
    }
}

extension GraphicsContext {
    /// A copy of the context moved, turned and scaled, so a static shape can be
    /// put anywhere without being rebuilt.
    func homeAt(
        _ x: CGFloat,
        _ y: CGFloat,
        turn: Double = 0,
        scale: CGFloat = 1,
        stretch: CGFloat = 1
    ) -> GraphicsContext {
        var copy = self
        copy.translateBy(x: x, y: y)
        if turn != 0 { copy.rotate(by: .radians(turn)) }
        if scale != 1 || stretch != 1 { copy.scaleBy(x: scale, y: scale * stretch) }
        return copy
    }

    func homeShadow(_ x: CGFloat, _ y: CGFloat, width: CGFloat, height: CGFloat = 5) {
        fill(
            Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)),
            with: .color(HomePaper.shadow)
        )
    }

    func homeDot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ shading: Shading) {
        fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: shading)
    }

    /// Three wisps rising and fading, each a third of a turn behind the last.
    func homeSteam(_ x: CGFloat, _ y: CGFloat, time: Double, rise: CGFloat = 16, spread: CGFloat = 9, isDark: Bool) {
        for index in 0..<3 {
            let turn = time / 3.1 + Double(index) / 3 + Double(index) * 0.07
            let age = turn - turn.rounded(.down)
            var copy = homeAt(
                x + CGFloat(index - 1) * spread + CGFloat(HomePaper.breeze(time, Double(index) * 2)) * 2.5,
                y - CGFloat(age) * rise,
                scale: 0.6 + CGFloat(age) * 0.5
            )
            copy.opacity = sin(age * .pi) * (isDark ? 0.55 : 0.75)
            copy.stroke(HomePaper.wisp, with: HomePaper.white(isDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }
}
