import SwiftUI

/// Movies: the room in the evening. A sofa, a floor lamp, a teapot, popcorn and
/// the television. The lamp is lit while a round is open and dims on a match,
/// when the popcorn goes off; a mug stands on the table for each person who has
/// finished choosing.
///
/// The room is for touching: the lamp and the television switch, the popcorn
/// pops, the cushions squash, the teapot blows off steam, the frames swing,
/// the mugs hop, and a cat that lives under the sofa sometimes comes up.
enum MovieNightScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        var isLampLit: Bool
        /// People who have finished the open round; four are drawn.
        var finished: Int
        var isMatched: Bool

        /// What is drawn when the screen knows nothing about a round.
        static let evening = Model(isLampLit: true, finished: 0, isMatched: false)
    }

    static var height: CGFloat { 104 }

    private enum Spot {
        static let lamp = 1, television = 2, popcorn = 3, leftCushion = 4, rightCushion = 5,
                   teapot = 6, frames = 7, mugs = 8, seat = 9
    }

    static func spots(_ model: Model) -> [ScenerySpot] {
        [
            ScenerySpot(Spot.lamp, CGRect(x: 18, y: 8, width: 54, height: 48), .toggle),
            ScenerySpot(Spot.television, CGRect(x: 332, y: 28, width: 58, height: 48), .toggle),
            ScenerySpot(Spot.popcorn, CGRect(x: 240, y: 40, width: 34, height: 38)),
            ScenerySpot(Spot.teapot, CGRect(x: 206, y: 48, width: 36, height: 30)),
            ScenerySpot(Spot.mugs, CGRect(x: 270, y: 48, width: 62, height: 30)),
            ScenerySpot(Spot.leftCushion, CGRect(x: 78, y: 48, width: 30, height: 28)),
            ScenerySpot(Spot.rightCushion, CGRect(x: 150, y: 48, width: 30, height: 28)),
            ScenerySpot(Spot.seat, CGRect(x: 108, y: 56, width: 42, height: 34)),
            ScenerySpot(Spot.frames, CGRect(x: 148, y: 10, width: 60, height: 36)),
        ]
    }

    /// 1 while a switch is as the person left it, easing over from the other
    /// way just after a touch.
    private static func thrown(_ moment: SceneryMoment<Model>, _ id: Int, from base: Double) -> Double {
        let target = moment.isOn(id) ? 1 - base : base
        let age = moment.touched(id)
        guard age < 0.3 else { return target }
        return (1 - target) + (target - (1 - target)) * age / 0.3
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let model = moment.model
        let dim = model.isMatched ? EveningPaper.ease(moment.progress(1.2, delay: 0.5)) : 0
        let wasLit = moment.previous.isLampLit ? 1.0 : 0
        let base = wasLit + ((model.isLampLit ? 1.0 : 0) - wasLit) * moment.progress(0.6)
        let switched = thrown(moment, Spot.lamp, from: base)
        let lit = switched * (1 - 0.55 * dim)
        let playing = thrown(moment, Spot.television, from: 1)
        // With the lamp off the room is the picture's.
        let darkened = max(0, 1 - switched)

        pictures(context, moment: moment)
        if darkened > 0.01 {
            EveningPaper.darken(context, by: 0.38 * darkened)
        }
        lampLight(context, lit: lit, time: time, isDark: dark)
        televisionLight(context, time: time, isDark: dark, strength: playing * (1 + 1.6 * darkened))

        // The room stands a little above the page's wave.
        context.translateBy(x: 0, y: -3)

        context.fill(floor, with: .color(floorTone(dark)))
        context.fill(rug, with: .color(EveningPaper.coral(dark).opacity(0.85)))
        context.stroke(rugStripe, with: .color(EveningPaper.cream(dark).opacity(0.7)), style: StrokeStyle(lineWidth: 1.6, dash: [5, 4]))

        lamp(context, lit: lit, isDark: dark)
        sofa(context, moment: moment)
        cat(context, moment: moment)
        table(context, moment: moment)
        teapot(context, x: 229, y: 76, moment: moment)
        television(context, moment: moment, playing: playing)
        dust(context, time: time, lit: lit)
        popcorn(context, moment: moment)
    }

    private static let floorTone = EveningTone(0x4A1A40, 0x2D0F25)
    private static let wallShade = EveningTone(0x7E3763, 0x5A2546)

    private static let floor = Path(CGRect(x: 0, y: 87, width: 390, height: 20))
    private static let rug = Path(roundedRect: CGRect(x: 52, y: 88, width: 196, height: 9), cornerRadius: 4.5)
    private static let rugStripe = Path { p in
        p.move(to: CGPoint(x: 60, y: 92.5))
        p.addLine(to: CGPoint(x: 240, y: 92.5))
    }

    /// Two small frames on the wall, which swing on their nails.
    private static func pictures(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        let swing = moment.wobble(Spot.frames, period: 0.7, lasting: 2.2)
        var first = context
        first.translateBy(x: 164, y: 12)
        first.rotate(by: .degrees(swing * 16))
        first.fill(Path(CGRect(x: -14, y: 2, width: 28, height: 22)), with: .color(wallShade(isDark)))
        first.fill(Path(CGRect(x: -11, y: 5, width: 22, height: 16)), with: .color(EveningPaper.cream(isDark).opacity(0.85)))
        first.fill(Path(ellipseIn: CGRect(x: -5, y: 8, width: 10, height: 10)), with: .color(EveningPaper.coral(isDark)))
        var second = context
        second.translateBy(x: 195, y: 21)
        second.rotate(by: .degrees(-swing * 22))
        second.fill(Path(CGRect(x: -9, y: 2, width: 18, height: 20)), with: .color(wallShade(isDark)))
        second.fill(Path(CGRect(x: -6.5, y: 4.5, width: 13, height: 15)), with: .color(EveningPaper.blueLight(isDark)))
    }

    // MARK: Lamp

    private static let lampCone = Path { p in
        p.move(to: CGPoint(x: 30, y: 34))
        p.addLine(to: CGPoint(x: 58, y: 34))
        p.addLine(to: CGPoint(x: 108, y: 92))
        p.addLine(to: CGPoint(x: -20, y: 92))
        p.closeSubpath()
    }
    private static let shade = Path { p in
        p.move(to: CGPoint(x: 31, y: 12))
        p.addLine(to: CGPoint(x: 57, y: 12))
        p.addLine(to: CGPoint(x: 66, y: 35))
        p.addLine(to: CGPoint(x: 22, y: 35))
        p.closeSubpath()
    }
    private static let shadeShade = Path { p in
        p.move(to: CGPoint(x: 49, y: 12))
        p.addLine(to: CGPoint(x: 57, y: 12))
        p.addLine(to: CGPoint(x: 66, y: 35))
        p.addLine(to: CGPoint(x: 52, y: 35))
        p.closeSubpath()
    }
    private static let unlit = EveningTone(0xB98472, 0x8A5C55)

    private static func lampLight(_ context: GraphicsContext, lit: Double, time: Double, isDark: Bool) {
        guard lit > 0.01 else { return }
        let breathe = 1 + EveningPaper.drift(time, period: 5.5) * 0.14
        var c = context
        c.opacity = lit * breathe
        c.fill(lampCone, with: .color(EveningPaper.yellow(false).opacity(isDark ? 0.11 : 0.16)))
        c.fill(Path(ellipseIn: CGRect(x: 12, y: -2, width: 64, height: 64)), with: .color(EveningPaper.yellow(false).opacity(0.1)))
    }

    private static func lamp(_ context: GraphicsContext, lit: Double, isDark: Bool) {
        EveningPaper.shadow(context, x: 44, y: 93, width: 30)
        context.fill(Path(CGRect(x: 42.6, y: 34, width: 2.8, height: 57)), with: .color(EveningPaper.blush(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 33, y: 89, width: 22, height: 4), cornerRadius: 2), with: .color(EveningPaper.blush(isDark)))
        context.fill(shade, with: .color(unlit(isDark)))
        var c = context
        c.opacity = lit
        c.fill(shade, with: .color(EveningPaper.yellow(isDark)))
        context.fill(shadeShade, with: .color(.black.opacity(0.12)))
        context.fill(Path(CGRect(x: 22, y: 33, width: 44, height: 2.4)), with: .color(EveningPaper.coral(isDark)))
    }

    // MARK: Sofa

    private static let sofaBack = Path(roundedRect: CGRect(x: 66, y: 45, width: 126, height: 36), cornerSize: CGSize(width: 16, height: 16))
    private static let sofaArmLeft = Path(roundedRect: CGRect(x: 57, y: 60, width: 22, height: 30), cornerSize: CGSize(width: 9, height: 9))
    private static let sofaArmRight = Path(roundedRect: CGRect(x: 179, y: 60, width: 22, height: 30), cornerSize: CGSize(width: 9, height: 9))
    private static let sofaSeat = Path(roundedRect: CGRect(x: 74, y: 71, width: 110, height: 17), cornerRadius: 5)
    private static let seatSeam = Path(CGRect(x: 128, y: 71, width: 1.6, height: 11))
    private static let cushion = Path { p in
        p.move(to: CGPoint(x: -13, y: -12))
        p.addQuadCurve(to: CGPoint(x: 13, y: -12), control: CGPoint(x: 0, y: -8))
        p.addQuadCurve(to: CGPoint(x: 12, y: 11), control: CGPoint(x: 9, y: 0))
        p.addQuadCurve(to: CGPoint(x: -12, y: 11), control: CGPoint(x: 0, y: 8))
        p.addQuadCurve(to: CGPoint(x: -13, y: -12), control: CGPoint(x: -9, y: 0))
    }

    /// A cushion that has been thumped: wider, shorter, with a little dust.
    private static func thump(
        _ context: GraphicsContext, _ moment: SceneryMoment<Model>, id: Int, x: Double, y: Double, turn: Double, size: Double
    ) -> GraphicsContext {
        let give = moment.wobble(id, period: 0.34, lasting: 1)
        var c = context
        c.translateBy(x: x, y: y)
        let age = moment.touched(id)
        if age < 0.7 {
            var puff = c
            puff.opacity = (1 - age / 0.7) * 0.5
            for side in [-1.0, 1] {
                puff.fill(
                    Path(ellipseIn: CGRect(x: side * (12 + age * 22) - 3, y: -8 - age * 10, width: 6, height: 6)),
                    with: .color(.white)
                )
            }
        }
        c.rotate(by: .degrees(turn + give * 8))
        c.scaleBy(x: size * (1 + give * 0.28), y: size * (1 - give * 0.28))
        return c
    }

    private static func sofa(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        EveningPaper.shadow(context, x: 129, y: 93, width: 156)
        context.fill(Path(CGRect(x: 66, y: 88, width: 4, height: 6)), with: .color(EveningPaper.ink(isDark)))
        context.fill(Path(CGRect(x: 188, y: 88, width: 4, height: 6)), with: .color(EveningPaper.ink(isDark)))
        context.fill(sofaBack, with: .color(EveningPaper.coralShade(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 72, y: 49, width: 56, height: 30), cornerRadius: 11), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 131, y: 49, width: 55, height: 30), cornerRadius: 11), with: .color(EveningPaper.coral(isDark).opacity(0.75)))

        let left = thump(context, moment, id: Spot.leftCushion, x: 92, y: 62, turn: -12, size: 1)
        left.fill(cushion, with: .color(EveningPaper.yellow(isDark)))
        let right = thump(context, moment, id: Spot.rightCushion, x: 165, y: 63, turn: 10, size: 0.9)
        right.fill(cushion, with: .color(EveningPaper.blue(isDark)))
        right.fill(Path(ellipseIn: CGRect(x: -4, y: -5, width: 8, height: 8)), with: .color(EveningPaper.cream(isDark)))

        context.fill(sofaSeat, with: .color(EveningPaper.coral(isDark)))
        context.fill(seatSeam, with: .color(EveningPaper.coralShade(isDark)))
        context.fill(Path(CGRect(x: 76, y: 82, width: 106, height: 8)), with: .color(EveningPaper.coralShade(isDark)))
        context.fill(sofaArmLeft, with: .color(EveningPaper.coral(isDark)))
        context.fill(sofaArmRight, with: .color(EveningPaper.coralShade(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 60, y: 62, width: 14, height: 5), cornerRadius: 2.5), with: .color(.white.opacity(0.18)))
    }

    // MARK: Cat

    private static let catEars = Path { p in
        p.addLines([CGPoint(x: -10, y: -18), CGPoint(x: -9, y: -29), CGPoint(x: -2, y: -22)])
        p.closeSubpath()
        p.addLines([CGPoint(x: 10, y: -18), CGPoint(x: 9, y: -29), CGPoint(x: 2, y: -22)])
        p.closeSubpath()
    }
    private static let catFur = EveningTone(0x2A1730, 0x140B18)

    /// Comes up from behind the seat for a while now and then, or at once when
    /// the seat is patted. Blinks and swishes while it is there.
    private static func cat(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        guard time > 0 else { return }
        let isDark = moment.isDark
        let patted = moment.touched(Spot.seat)
        let beat = time.truncatingRemainder(dividingBy: 41)
        let stay = 7.0
        let age = patted < stay ? patted : beat < stay ? beat : stay
        guard age < stay else { return }
        let up = EveningPaper.pop(min(age / 0.5, 1)) * min((stay - age) / 0.5, 1)
        var c = context
        c.clip(to: Path(CGRect(x: 100, y: 20, width: 80, height: 51)))
        c.translateBy(x: 129, y: 71 + (1 - up) * 30)
        var tail = Path()
        tail.move(to: CGPoint(x: 10, y: -2))
        tail.addQuadCurve(
            to: CGPoint(x: 26 + EveningPaper.drift(time, period: 1.9) * 5, y: -22), control: CGPoint(x: 28, y: -2)
        )
        c.stroke(tail, with: .color(catFur(isDark)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: -13, y: -10, width: 26, height: 20)), with: .color(catFur(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -11, y: -25, width: 22, height: 19)), with: .color(catFur(isDark)))
        c.fill(catEars, with: .color(catFur(isDark)))
        let blink = time.truncatingRemainder(dividingBy: 3.3) < 0.15
        for x in [-4.5, 4.5] {
            c.fill(
                Path(ellipseIn: CGRect(x: x - 2.2, y: blink ? -16 : -18.2, width: 4.4, height: blink ? 0.9 : 4.6)),
                with: .color(EveningPaper.yellow(isDark))
            )
        }
        c.fill(Path(ellipseIn: CGRect(x: -1.2, y: -12.6, width: 2.4, height: 1.8)), with: .color(EveningPaper.blush(isDark)))
    }

    // MARK: Teapot and table

    private static let pot = Path { p in
        p.move(to: CGPoint(x: -13, y: -10))
        p.addCurve(to: CGPoint(x: 0, y: -21), control1: CGPoint(x: -13, y: -17), control2: CGPoint(x: -7, y: -21))
        p.addCurve(to: CGPoint(x: 13, y: -10), control1: CGPoint(x: 7, y: -21), control2: CGPoint(x: 13, y: -17))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 13, y: -3), control2: CGPoint(x: 8, y: 0))
        p.addCurve(to: CGPoint(x: -13, y: -10), control1: CGPoint(x: -8, y: 0), control2: CGPoint(x: -13, y: -3))
    }
    private static let spout = Path { p in
        p.move(to: CGPoint(x: -11, y: -8))
        p.addQuadCurve(to: CGPoint(x: -22, y: -19), control: CGPoint(x: -19, y: -9))
        p.addLine(to: CGPoint(x: -18, y: -20))
        p.addQuadCurve(to: CGPoint(x: -11, y: -15), control: CGPoint(x: -15, y: -14))
        p.closeSubpath()
    }
    private static let potHandle = Path { p in
        p.move(to: CGPoint(x: 11, y: -17))
        p.addCurve(to: CGPoint(x: 11, y: -5), control1: CGPoint(x: 21, y: -18), control2: CGPoint(x: 21, y: -4))
    }

    private static func teapot(_ context: GraphicsContext, x: Double, y: Double, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let age = moment.touched(Spot.teapot)
        let blowing = age < 1.6
        EveningPaper.shadow(context, x: x, y: y, width: 26)
        var c = context
        c.translateBy(x: x, y: y)
        c.rotate(by: .degrees(moment.wobble(Spot.teapot, period: 0.4, lasting: 1) * -9))
        c.scaleBy(x: 0.85, y: 0.85)
        // The lid lifts a hair when it has been boiling a while.
        let rattle = max(0, EveningPaper.drift(time, period: 6.3) - 0.45) * 5 * abs(sin(time * 19))
            + (blowing ? abs(sin(age * 24)) * 4 * (1 - age / 1.6) : 0)
        c.stroke(potHandle, with: .color(EveningPaper.blueShade(isDark)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        c.fill(spout, with: .color(EveningPaper.blueShade(isDark)))
        c.fill(pot, with: .color(EveningPaper.blue(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -9, y: -17, width: 8, height: 6)), with: .color(EveningPaper.blueLight(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -7, y: -23 - rattle, width: 14, height: 5)), with: .color(EveningPaper.blueLight(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -2.5, y: -26 - rattle, width: 5, height: 5)), with: .color(EveningPaper.yellow(isDark)))
        EveningPaper.steam(context, x: x - 17, y: y - 19, time: time, seed: 4, scale: 0.7)
        guard blowing else { return }
        for index in 0..<5 {
            let t = age * 1.7 - Double(index) * 0.2
            guard t > 0, t < 1 else { continue }
            let size = 4 + t * 9
            var puff = context
            puff.opacity = (1 - t) * 0.75
            puff.fill(
                Path(ellipseIn: CGRect(x: x - 20 - t * 14 - size / 2, y: y - 22 - t * 30 - size / 2, width: size, height: size)),
                with: .color(.white)
            )
        }
    }

    private static func table(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        EveningPaper.shadow(context, x: 274, y: 94, width: 130)
        context.fill(Path(CGRect(x: 222, y: 80, width: 4, height: 14)), with: .color(EveningPaper.ink(dark)))
        context.fill(Path(CGRect(x: 322, y: 80, width: 4, height: 14)), with: .color(EveningPaper.ink(dark)))
        context.fill(Path(roundedRect: CGRect(x: 212, y: 76, width: 122, height: 6), cornerRadius: 3), with: .color(EveningPaper.blush(dark)))
        context.fill(Path(CGRect(x: 214, y: 80, width: 118, height: 2)), with: .color(EveningPaper.coralShade(dark)))

        let count = min(max(moment.model.finished, 0), 4)
        for index in 0..<count {
            let isNew = index >= moment.previous.finished
            let drop = isNew ? 1 - EveningPaper.pop(moment.progress(0.6)) : 0
            let x = 278.0 + Double(index) * 16
            EveningPaper.shadow(context, x: x, y: 77, width: 16)
            var c = context
            c.opacity = isNew ? moment.progress(0.2) : 1
            // Touched, they hop one after another.
            let hop = moment.played(Spot.mugs, 0.4, delay: Double(index) * 0.09)
            let lift = drop * 22 + (hop < 1 ? sin(hop * .pi) * 14 : 0)
            EveningPaper.mug(c, x: x, y: 77 - lift, tone: index, isDark: dark, scale: 0.6)
            EveningPaper.steam(c, x: x, y: 57 - lift, time: moment.time, seed: Double(index), scale: 0.55, strength: 0.85)
        }
    }

    // MARK: Popcorn

    private static let bucket = Path { p in
        p.move(to: CGPoint(x: -12, y: -23))
        p.addLine(to: CGPoint(x: 12, y: -23))
        p.addLine(to: CGPoint(x: 9, y: 0))
        p.addLine(to: CGPoint(x: -9, y: 0))
        p.closeSubpath()
    }
    private static let bucketStripes = Path { p in
        for offset in [-6.6, 2.0] {
            p.move(to: CGPoint(x: offset, y: -23))
            p.addLine(to: CGPoint(x: offset + 4.8, y: -23))
            p.addLine(to: CGPoint(x: offset * 0.78 + 3.6, y: 0))
            p.addLine(to: CGPoint(x: offset * 0.78, y: 0))
            p.closeSubpath()
        }
    }
    private static let heap = Path { p in
        for (x, y, r) in [(-9.0, -24.0, 5.0), (-2.0, -28.0, 6.0), (6.0, -26.0, 5.5), (10.0, -23.0, 3.6), (-5.0, -23.0, 4.5), (2.0, -23.0, 4.8)] {
            p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }
    private static let kernel = Path { p in
        p.addEllipse(in: CGRect(x: -3.4, y: -2.4, width: 4.6, height: 4.6))
        p.addEllipse(in: CGRect(x: -0.6, y: -3.2, width: 4.2, height: 4.2))
        p.addEllipse(in: CGRect(x: -1.6, y: -0.4, width: 4.4, height: 4.4))
    }

    private static func popcorn(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let origin = CGPoint(x: 257, y: 77)
        EveningPaper.shadow(context, x: origin.x, y: origin.y, width: 24)

        // One kernel tries its luck every few seconds.
        let cycle = time / 4.7
        let turn = cycle.rounded(.down)
        let t = (cycle - turn) * 4.7 / 0.85
        if t > 0, t < 1 {
            let side: Double = EveningPaper.fraction(turn * 0.618) > 0.5 ? 1 : -1
            var c = context
            c.translateBy(x: origin.x + side * t * 12, y: origin.y - 27 - sin(t * .pi) * 17 + t * t * 8)
            c.rotate(by: .degrees(t * 220 * side))
            c.fill(kernel, with: .color(EveningPaper.cream(dark)))
        }

        var c = context
        c.translateBy(x: origin.x, y: origin.y)
        let squash = moment.wobble(Spot.popcorn, period: 0.3, lasting: 0.9) * 0.18
        c.scaleBy(x: 1 + squash, y: 1 - squash)
        c.fill(heap, with: .color(EveningPaper.cream(dark)))
        c.fill(bucket, with: .color(EveningPaper.cream(dark)))
        c.fill(bucketStripes, with: .color(EveningPaper.red(dark)))
        c.fill(Path(CGRect(x: -13, y: -23.6, width: 26, height: 2.6)), with: .color(EveningPaper.yellow(dark)))

        let matched = moment.model.isMatched && !moment.previous.isMatched ? moment.progress(1.7) : 1
        let touched = moment.played(Spot.popcorn, 1.7)
        let burst = touched < 1 ? touched : matched
        guard burst > 0, burst < 1 else { return }
        let seconds = burst * 1.7
        for index in 0..<18 {
            let i = Double(index)
            let angle = -Double.pi / 2 + (EveningPaper.fraction(i * 0.7549) - 0.5) * 2.5
            let speed = 34 + EveningPaper.fraction(i * 0.5698 + 0.3) * 88
            let x = origin.x + cos(angle) * speed * seconds
            let y = min(origin.y - 26 + sin(angle) * speed * seconds + 70 * seconds * seconds, 94)
            var k = context
            k.opacity = min(1, (1 - burst) * 3)
            k.translateBy(x: x, y: y)
            k.rotate(by: .degrees(i * 47 + seconds * 190))
            k.fill(kernel, with: .color(index % 5 == 0 ? EveningPaper.yellow(dark) : EveningPaper.cream(dark)))
        }
    }

    // MARK: Television

    private static let beam = Path { p in
        p.move(to: CGPoint(x: 340, y: 36))
        p.addLine(to: CGPoint(x: 340, y: 70))
        p.addLine(to: CGPoint(x: 210, y: 90))
        p.addLine(to: CGPoint(x: 196, y: 30))
        p.closeSubpath()
    }
    private static let glow = EveningTone(0xAFC6FF, 0x8FA8EE)

    private static func televisionLight(_ context: GraphicsContext, time: Double, isDark: Bool, strength: Double) {
        guard strength > 0.01 else { return }
        // A picture changing, not a strobe: two slow waves.
        let flicker = 1 + EveningPaper.drift(time, period: 3.1) * 0.2 + EveningPaper.drift(time, period: 1.3, phase: 2) * 0.1
        context.fill(beam, with: .color(glow(isDark).opacity(0.1 * flicker * strength)))
    }

    private static let screen = Path(roundedRect: CGRect(x: 339, y: 35, width: 46, height: 34), cornerRadius: 3)
    private static let screenHill = Path { p in
        p.move(to: CGPoint(x: 339, y: 60))
        p.addCurve(to: CGPoint(x: 385, y: 56), control1: CGPoint(x: 352, y: 46), control2: CGPoint(x: 368, y: 68))
        p.addLine(to: CGPoint(x: 385, y: 69))
        p.addLine(to: CGPoint(x: 339, y: 69))
        p.closeSubpath()
    }

    private static func television(_ context: GraphicsContext, moment: SceneryMoment<Model>, playing: Double) {
        let time = moment.time
        let isDark = moment.isDark
        EveningPaper.shadow(context, x: 361, y: 94, width: 58)
        context.fill(Path(roundedRect: CGRect(x: 336, y: 75, width: 52, height: 18), cornerRadius: 3), with: .color(EveningPaper.coralShade(isDark)))
        context.fill(Path(CGRect(x: 341, y: 80, width: 19, height: 9)), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path(CGRect(x: 364, y: 80, width: 19, height: 9)), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path(CGRect(x: 357, y: 70, width: 10, height: 5)), with: .color(EveningPaper.ink(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 335, y: 31, width: 54, height: 42), cornerRadius: 6), with: .color(EveningPaper.ink(isDark)))
        context.fill(screen, with: .color(EveningPaper.blueLight(isDark)))
        var c = context
        c.clip(to: screen)
        let pan = EveningPaper.fraction(time / 23)
        c.fill(Path(ellipseIn: CGRect(x: 333 + pan * 58, y: 40 + sin(pan * .pi) * -4, width: 11, height: 11)), with: .color(EveningPaper.yellow(isDark)))
        c.fill(screenHill, with: .color(EveningPaper.greenLight(isDark)))
        c.fill(Path(CGRect(x: 339, y: 35, width: 46, height: 34)), with: .color(.white.opacity(max(0, EveningPaper.drift(time, period: 3.1)) * 0.12)))
        guard playing < 0.999 else { return }
        // Off: black, closing on a bright line as an old set does.
        let open = 34 * playing * playing
        c.fill(Path(CGRect(x: 339, y: 35, width: 46, height: 34 - open)), with: .color(EveningPaper.ink(isDark)))
        c.fill(Path(CGRect(x: 339, y: 69 - open / 2, width: 46, height: open / 2)), with: .color(EveningPaper.ink(isDark)))
        if playing > 0.02 {
            c.fill(Path(CGRect(x: 339, y: 51, width: 46, height: 1.6)), with: .color(.white.opacity(1 - playing)))
        }
    }

    private static func dust(_ context: GraphicsContext, time: Double, lit: Double) {
        for index in 0..<7 {
            let i = Double(index)
            let t = EveningPaper.fraction(time / (13 + i * 1.3) + i * 0.29)
            let x = 330 - t * 112 + EveningPaper.drift(time, period: 5, phase: i) * 4
            let y = 46 + EveningPaper.fraction(i * 0.618) * 22 + EveningPaper.drift(time, period: 4, phase: i * 2) * 5 - t * 6
            context.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: 1.8, height: 1.8)),
                with: .color(.white.opacity(sin(t * .pi) * 0.6))
            )
        }
    }
}
