import SwiftUI

/// Problems: house fronts at dusk. A window is lit for every room with
/// something open in it, and goes calm once that is fixed.
enum RooftopScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        struct Window: Equatable, Sendable {
            var seed: UInt32
            var isUrgent: Bool
        }

        var windows: [Window] = []
        var isLoaded = false

        static let capacity = 6
    }

    static var height: CGFloat { 104 }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        context.fill(
            Path(CGRect(x: 0, y: 36, width: 390, height: 68)),
            with: .linearGradient(dusk, startPoint: CGPoint(x: 0, y: 36), endPoint: CGPoint(x: 0, y: 104))
        )
        sky(context, time: time, isDark: dark)
        // The street stands a little above the page's wave.
        context.translateBy(x: 0, y: -4)
        context.fill(skyline, with: HomePaper.blueShade(dark))
        tree(context, x: 20, scale: 0.9, phase: 1.3, time: time, isDark: dark)
        houses(context, time: time, isDark: dark)

        let now = taken(moment.model.windows)
        let before = moment.previous.isLoaded ? taken(moment.previous.windows) : now
        let television = now.keys.filter { now[$0]?.isUrgent == false }.min() ?? now.keys.min()
        let catSlot: Int? = moment.model.isLoaded && now.isEmpty ? 0 : nil
        for (slot, place) in places.enumerated() {
            calm(context, at: place, hasCat: slot == catSlot, time: time, isDark: dark)
            if let window = now[slot] {
                let isNew = before[slot] == nil
                let on = isNew ? moment.progress(0.7) : 1
                // A bulb catches twice before it stays on.
                var light = context
                light.opacity = isNew && on > 0.25 && on < 0.45 ? 0.15 : on
                lit(light, at: place, flicker: slot == television ? time : 0, isDark: dark)
                if window.isUrgent { mark(context, at: place, pop: isNew ? on : 1, time: time, isDark: dark) }
            } else if before[slot] != nil {
                let off = moment.progress(1.0)
                if off < 1 {
                    var light = context
                    light.opacity = 1 - off
                    lit(light, at: place, flicker: 0, isDark: dark)
                }
                sigh(context, at: place, progress: moment.progress(1.2, delay: 0.3), isDark: dark)
            }
        }

        context.fill(ground, with: HomePaper.greenShade(dark))
        tree(context, x: 374, scale: 1.15, phase: 0, time: time, isDark: dark)
        for (x, phase) in [(116.0, 0.4), (188, 2.2), (288, 4.1)] {
            bush(context, x: x, time: time, phase: phase, isDark: dark)
        }
    }

    // MARK: - Windows

    /// Where each window is, in the order slots are numbered. Neighbouring
    /// numbers are on different houses.
    private static let places: [CGPoint] = [
        CGPoint(x: 62, y: 68), CGPoint(x: 220, y: 65), CGPoint(x: 144, y: 57),
        CGPoint(x: 94, y: 68), CGPoint(x: 327, y: 67), CGPoint(x: 256, y: 65),
    ]

    /// The same room keeps the same window while others come and go.
    private static func taken(_ windows: [Model.Window]) -> [Int: Model.Window] {
        var result: [Int: Model.Window] = [:]
        for window in windows.prefix(Model.capacity).sorted(by: { $0.seed < $1.seed }) {
            var slot = Int(window.seed % UInt32(Model.capacity))
            while result[slot] != nil { slot = (slot + 1) % Model.capacity }
            result[slot] = window
        }
        return result
    }

    private static let slate = HomeTone(0x46598F, dim: 0.66)
    private static let slateLight = HomeTone(0x6E82B8, dim: 0.66)
    private static let amber = HomeTone(0xFFD66B, dim: 0.94)
    private static let amberShade = HomeTone(0xF2A93B, dim: 0.92)

    private static func frame(_ at: CGPoint) -> CGRect {
        CGRect(x: at.x - 9, y: at.y - 11, width: 18, height: 22)
    }

    private static func calm(_ context: GraphicsContext, at: CGPoint, hasCat: Bool, time: Double, isDark: Bool) {
        let rect = frame(at)
        context.fill(Path(roundedRect: rect.insetBy(dx: -2.5, dy: -2.5), cornerRadius: 4), with: HomePaper.white(isDark))
        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: slate(isDark))
        context.homeAt(at.x, at.y).fill(curtains, with: slateLight(isDark))
        if hasCat {
            let cat = context.homeAt(at.x, at.y + 11)
            let flick = HomePaper.breeze(time, 0, speed: 1.6)
            cat.homeAt(5, -2, turn: flick * 0.35 + 0.3).stroke(tail, with: HomePaper.ink(isDark), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            cat.fill(catShape, with: HomePaper.ink(isDark))
        }
        context.fill(Path(CGRect(x: at.x - 11.5, y: rect.maxY + 2, width: 23, height: 2.5)), with: HomePaper.creamShade(isDark))
    }

    private static let curtains = Path { p in
        p.move(to: CGPoint(x: -9, y: -11))
        p.addLine(to: CGPoint(x: -2, y: -11))
        p.addQuadCurve(to: CGPoint(x: -9, y: 6), control: CGPoint(x: -3, y: -1))
        p.closeSubpath()
        p.move(to: CGPoint(x: 9, y: -11))
        p.addLine(to: CGPoint(x: 2, y: -11))
        p.addQuadCurve(to: CGPoint(x: 9, y: 6), control: CGPoint(x: 3, y: -1))
        p.closeSubpath()
    }

    private static let catShape = Path { p in
        p.addEllipse(in: CGRect(x: -6, y: -9, width: 12, height: 10))
        p.addEllipse(in: CGRect(x: -5, y: -14, width: 9, height: 8))
        p.addLines([CGPoint(x: -5, y: -11), CGPoint(x: -4.5, y: -17), CGPoint(x: -1, y: -13)])
        p.closeSubpath()
        p.addLines([CGPoint(x: 4, y: -11), CGPoint(x: 3.5, y: -17), CGPoint(x: 0, y: -13)])
        p.closeSubpath()
    }

    private static let tail = Path { p in
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 4, y: -8), control: CGPoint(x: 6, y: 1))
    }

    private static func lit(_ context: GraphicsContext, at: CGPoint, flicker time: Double, isDark: Bool) {
        let rect = frame(at)
        context.homeDot(at.x, at.y, 17, .color(Color(.sRGB, red: 1, green: 0.8, blue: 0.35, opacity: isDark ? 0.15 : 0.22)))
        context.fill(Path(roundedRect: rect.insetBy(dx: -2.5, dy: -2.5), cornerRadius: 4), with: HomePaper.white(isDark))
        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: amber(isDark))
        context.fill(Path(CGRect(x: rect.minX, y: at.y + 3, width: rect.width, height: 8)), with: amberShade(isDark))
        if time > 0 {
            // A television: the light jumps at every cut.
            let cut = UInt32(truncatingIfNeeded: Int(time * 2.4))
            var glow = context
            glow.opacity = context.opacity * (HomePaper.chance(cut, 11) * 0.3 + abs(sin(time * 9)) * 0.05)
            glow.fill(Path(roundedRect: rect, cornerRadius: 2), with: HomePaper.sky(isDark))
        }
        context.fill(Path(CGRect(x: at.x - 0.9, y: rect.minY, width: 1.8, height: rect.height)), with: HomePaper.white(isDark))
        context.fill(Path(CGRect(x: rect.minX, y: at.y - 1.4, width: rect.width, height: 1.8)), with: HomePaper.white(isDark))
        context.fill(Path(CGRect(x: at.x - 11.5, y: rect.maxY + 2, width: 23, height: 2.5)), with: HomePaper.creamShade(isDark))
    }

    /// The urgent one carries a little tag that swings.
    private static func mark(_ context: GraphicsContext, at: CGPoint, pop: Double, time: Double, isDark: Bool) {
        let swing = HomePaper.breeze(time, Double(at.x), speed: 1.7) * 0.16
        let tag = context.homeAt(at.x + 11, at.y - 13, turn: swing, scale: CGFloat(HomePaper.settle(pop)))
        tag.homeDot(0, 0, 8.4, HomePaper.white(isDark))
        tag.homeDot(0, 0, 6.6, HomePaper.red(isDark))
        tag.fill(Path(roundedRect: CGRect(x: -1.3, y: -4.4, width: 2.6, height: 5.6), cornerRadius: 1.3), with: HomePaper.white(isDark))
        tag.homeDot(0, 3.4, 1.4, HomePaper.white(isDark))
    }

    /// A small sparkle as the window goes quiet.
    private static func sigh(_ context: GraphicsContext, at: CGPoint, progress: Double, isDark: Bool) {
        guard progress > 0, progress < 1 else { return }
        for (index, offset) in [(-13.0, -9.0), (13, -13), (9, 12)].enumerated() {
            var star = context.homeAt(
                at.x + offset.0 * (1 + progress * 0.3), at.y + offset.1 - progress * 6,
                turn: progress * 2,
                scale: CGFloat(sin(progress * .pi)) * (index == 1 ? 1.6 : 1.2)
            )
            star.opacity = 1 - progress * 0.4
            star.fill(HomePaper.star, with: HomePaper.yellow(isDark))
        }
    }

    // MARK: - The street

    private static let dusk = Gradient(colors: [
        Color(.sRGB, red: 0.91, green: 0.51, blue: 0.42, opacity: 0),
        Color(.sRGB, red: 0.91, green: 0.51, blue: 0.42, opacity: 0.55),
    ])

    private static let crescent = Path { p in
        p.move(to: CGPoint(x: 0, y: -10))
        p.addCurve(to: CGPoint(x: 0, y: 10), control1: CGPoint(x: -14, y: -9), control2: CGPoint(x: -14, y: 9))
        p.addCurve(to: CGPoint(x: 0, y: -10), control1: CGPoint(x: -6, y: 5), control2: CGPoint(x: -6, y: -5))
    }

    private static let stars: [(CGFloat, CGFloat, CGFloat)] = [
        (28, 16, 1), (70, 28, 0.6), (112, 10, 0.8), (186, 22, 0.7), (214, 7, 1.0),
        (286, 17, 0.6), (320, 30, 0.9), (384, 40, 0.6),
    ]

    private static func sky(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeAt(356, 18, turn: 0.45).fill(crescent, with: HomePaper.yellow(isDark))
        for (index, star) in stars.enumerated() {
            let twinkle = HomePaper.breeze(time, Double(index) * 2.3, speed: 1.4)
            var copy = context.homeAt(star.0, star.1, scale: star.2 * (1 + CGFloat(twinkle) * 0.22))
            copy.opacity = 0.65 + twinkle * 0.35
            copy.fill(HomePaper.star, with: HomePaper.cream(isDark))
        }
    }

    private static let skyline = Path { p in
        p.addLines([(0, 104), (0, 70), (26, 70), (26, 58), (40, 50), (54, 58), (54, 74), (172, 74), (172, 48), (196, 48),
                    (196, 70), (290, 70), (290, 56), (306, 44), (322, 56), (322, 66), (350, 66), (350, 60), (390, 60), (390, 104)]
            .map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
    }

    private static let ground = Path { p in
        p.move(to: CGPoint(x: 0, y: 92))
        p.addQuadCurve(to: CGPoint(x: 204, y: 90), control: CGPoint(x: 100, y: 86))
        p.addQuadCurve(to: CGPoint(x: 390, y: 90), control: CGPoint(x: 300, y: 95))
        p.addLine(to: CGPoint(x: 390, y: 110))
        p.addLine(to: CGPoint(x: 0, y: 110))
        p.closeSubpath()
    }

    private struct House: Sendable {
        var wall: CGRect
        var roof: Path
        var roofShade: Path
        var door: CGRect
        var wallTone: HomeTone
        var shadeTone: HomeTone
        var roofTone: HomeTone
        var chimney: CGPoint?
    }

    private static func gable(_ wall: CGRect, rise: CGFloat, over: CGFloat) -> (Path, Path) {
        let peak = CGPoint(x: wall.midX, y: wall.minY - rise)
        let roof = Path { p in
            p.addLines([CGPoint(x: wall.minX - over, y: wall.minY + 3), peak, CGPoint(x: wall.maxX + over, y: wall.minY + 3)])
            p.closeSubpath()
        }
        let shade = Path { p in
            p.addLines([peak, CGPoint(x: wall.maxX + over, y: wall.minY + 3), CGPoint(x: wall.midX + 6, y: wall.minY + 3)])
            p.closeSubpath()
        }
        return (roof, shade)
    }

    private static let street: [House] = {
        let a = CGRect(x: 44, y: 51, width: 68, height: 43)
        let b = CGRect(x: 123, y: 40, width: 42, height: 54)
        let c = CGRect(x: 202, y: 48, width: 72, height: 46)
        let d = CGRect(x: 298, y: 50, width: 48, height: 44)
        let ra = gable(a, rise: 24, over: 6)
        let rb = gable(b, rise: 22, over: 5)
        let rc = gable(c, rise: 20, over: 8)
        let rd = gable(d, rise: 24, over: 6)
        return [
            House(wall: a, roof: ra.0, roofShade: ra.1, door: CGRect(x: 72.5, y: 80, width: 11, height: 14),
                  wallTone: HomePaper.cream, shadeTone: HomePaper.creamShade, roofTone: HomePaper.red, chimney: CGPoint(x: 92, y: 34)),
            House(wall: b, roof: rb.0, roofShade: rb.1, door: CGRect(x: 138, y: 77, width: 12, height: 17),
                  wallTone: HomePaper.coral, shadeTone: HomePaper.coralShade, roofTone: HomePaper.plum, chimney: nil),
            House(wall: c, roof: rc.0, roofShade: rc.1, door: CGRect(x: 232.5, y: 79, width: 11, height: 15),
                  wallTone: HomePaper.pink, shadeTone: HomePaper.pinkShade, roofTone: HomePaper.green, chimney: CGPoint(x: 256, y: 32)),
            House(wall: d, roof: rd.0, roofShade: rd.1, door: CGRect(x: 302, y: 79, width: 11, height: 15),
                  wallTone: HomePaper.sage, shadeTone: HomePaper.sageShade, roofTone: HomePaper.coral, chimney: CGPoint(x: 310, y: 33)),
        ]
    }()

    private static func houses(_ context: GraphicsContext, time: Double, isDark: Bool) {
        for (index, house) in street.enumerated() {
            context.homeShadow(house.wall.midX, 93, width: house.wall.width + 22, height: 8)
            if let chimney = house.chimney {
                smoke(context, from: chimney, time: time, phase: Double(index) * 0.37, isDark: isDark)
                context.fill(Path(CGRect(x: chimney.x - 5, y: chimney.y, width: 10, height: 20)), with: house.shadeTone(isDark))
                context.fill(Path(CGRect(x: chimney.x - 6.5, y: chimney.y - 3, width: 13, height: 4)), with: house.roofTone(isDark))
            }
            context.fill(Path(house.wall), with: house.wallTone(isDark))
            context.fill(
                Path(CGRect(x: house.wall.maxX - 8, y: house.wall.minY, width: 8, height: house.wall.height)),
                with: house.shadeTone(isDark)
            )
            context.fill(Path(roundedRect: house.door, cornerRadius: 5.5), with: HomePaper.blueShade(isDark))
            context.homeDot(house.door.maxX - 3, house.door.midY, 1.2, HomePaper.yellow(isDark))
            context.fill(house.roof, with: house.roofTone(isDark))
            var shade = context
            shade.opacity = 0.16
            shade.fill(house.roofShade, with: .color(.black))
        }
    }

    private static func smoke(_ context: GraphicsContext, from: CGPoint, time: Double, phase: Double, isDark: Bool) {
        for index in 0..<5 {
            let turn = time / 5.6 + Double(index) / 5 + phase
            let age = turn - turn.rounded(.down)
            var puff = context
            puff.opacity = min(age * 6, 1) * (1 - age) * (isDark ? 0.4 : 0.65)
            puff.homeDot(
                from.x + CGFloat(age * age * 24 + sin(age * 7 + phase * 5) * 2.5),
                from.y - 4 - CGFloat(age) * 23,
                3 + CGFloat(age) * 4.5,
                HomePaper.white(isDark)
            )
        }
    }

    private static let crownShade = Path { p in
        p.move(to: CGPoint(x: 0, y: -38))
        p.addCurve(to: CGPoint(x: 0, y: 4), control1: CGPoint(x: 20, y: -36), control2: CGPoint(x: 20, y: 2))
        p.addCurve(to: CGPoint(x: 0, y: -38), control1: CGPoint(x: 8, y: -8), control2: CGPoint(x: 8, y: -26))
    }

    private static func tree(_ context: GraphicsContext, x: CGFloat, scale: CGFloat, phase: Double, time: Double, isDark: Bool) {
        context.homeShadow(x, 93, width: 30 * scale)
        context.homeAt(x, 94, scale: scale).fill(Path(CGRect(x: -2.5, y: -26, width: 5, height: 26)), with: HomePaper.bark(isDark))
        let crown = context.homeAt(x, 94 - 20 * scale, turn: HomePaper.breeze(time, phase, speed: 0.7) * 0.05, scale: scale)
        crown.fill(Path(ellipseIn: CGRect(x: -15, y: -38, width: 30, height: 42)), with: HomePaper.green(isDark))
        crown.fill(crownShade, with: HomePaper.greenShade(isDark))
        crown.homeDot(-6, -24, 3.5, HomePaper.sage(isDark))
        crown.homeDot(2, -12, 2.4, HomePaper.sage(isDark))
    }

    private static func bush(_ context: GraphicsContext, x: CGFloat, time: Double, phase: Double, isDark: Bool) {
        let turn = HomePaper.breeze(time, phase, speed: 1.1) * 0.09
        for (lean, scale) in [(-0.8, 0.75), (0.0, 1.0), (0.75, 0.8)] {
            context.homeAt(x, 94, turn: lean + turn, scale: scale).fill(HomePaper.leaf, with: HomePaper.green(isDark))
        }
    }
}
