import SwiftUI

/// Shopping: a kitchen counter whose bowl fills with what has been bought.
enum CounterScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        var bought = 0
        var total = 0

        static let capacity = 8

        /// One piece of fruit for each thing bought, while they fit; after
        /// that the share of the list.
        var fruit: Int {
            guard bought > 0, total > 0 else { return 0 }
            if total <= Self.capacity { return min(bought, Self.capacity) }
            return max(1, Int((Double(bought) / Double(total) * Double(Self.capacity)).rounded()))
        }
    }

    static var height: CGFloat { 104 }

    private enum Spot {
        static let bowl = 1
        static let beet = 2
        static let mug = 3
        static let utensils = 4
        static let bottle = 5
        static let onion = 6
    }

    static func spots(_ model: Model) -> [ScenerySpot] {
        [
            ScenerySpot(Spot.bowl, CGRect(x: 143, y: 34, width: 114, height: 56)),
            ScenerySpot(Spot.bottle, CGRect(x: 320, y: 12, width: 40, height: 76)),
            ScenerySpot(Spot.mug, CGRect(x: 270, y: 50, width: 40, height: 42)),
            ScenerySpot(Spot.onion, CGRect(x: 88, y: 54, width: 38, height: 36)),
            ScenerySpot(Spot.beet, CGRect(x: 30, y: 26, width: 48, height: 62)),
            ScenerySpot(Spot.utensils, CGRect(x: 92, y: 0, width: 66, height: 40)),
        ]
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        HomeTable.rail(context, x: 92, time: time, swing: moment.wobble(Spot.utensils, period: 0.42, lasting: 1.8), isDark: dark)
        chime(context, age: moment.touched(Spot.utensils), isDark: dark)
        // Everything stands a little above the page's wave.
        context.translateBy(x: 0, y: -5)
        HomeTable.cloth(context, isDark: dark)
        beet(context, moment: moment)
        onion(context, moment: moment)
        bottle(context, moment: moment)
        mug(context, moment: moment)
        mouse(context, moment: moment)
        bowl(context, moment: moment)
    }

    /// Two arcs ringing off the utensils, as near to a sound as paper gets.
    private static func chime(_ context: GraphicsContext, age: Double, isDark: Bool) {
        guard age < 0.9 else { return }
        for index in 0..<3 {
            let p = (age - Double(index) * 0.14) / 0.55
            guard p > 0, p < 1 else { continue }
            var ring = context
            ring.opacity = 1 - p
            let radius = 10 + CGFloat(p) * 22
            for (from, to) in [(150.0, 210.0), (-30.0, 30.0)] {
                ring.stroke(
                    Path { $0.addArc(center: CGPoint(x: 123, y: 26), radius: radius + 16, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) },
                    with: HomePaper.white(isDark), style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                )
            }
        }
    }

    /// Every third touch on the bowl, somebody else is interested.
    private static func mouse(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let age = moment.touched(Spot.bowl)
        guard moment.touchCount(Spot.bowl) % 3 == 1, age < 2.2 else { return }
        let dark = moment.isDark
        let up = CGFloat(HomePaper.settle(min(age / 0.3, 1)) * min(max((2.2 - age) / 0.3, 0), 1))
        let twitch = sin(age * 18) * (age > 0.6 && age < 1.2 ? 0.08 : 0)
        let at = context.homeAt(259, 82 - up * 26, turn: twitch + 0.12)
        for side in [-1.0, 1.0] {
            at.homeDot(CGFloat(side) * 8, -10, 6, HomePaper.woodShade(dark))
            at.homeDot(CGFloat(side) * 8, -10, 3.2, HomePaper.pink(dark))
        }
        at.fill(Path(ellipseIn: CGRect(x: -10, y: -10, width: 20, height: 22)), with: HomePaper.woodShade(dark))
        let blink = age > 1.3 && age < 1.45
        for side in [-1.0, 1.0] {
            if blink {
                at.fill(Path(CGRect(x: CGFloat(side) * 4 - 2, y: -1.6, width: 4, height: 1.3)), with: HomePaper.ink(dark))
            } else {
                at.homeDot(CGFloat(side) * 4, -1, 1.8, HomePaper.ink(dark))
            }
        }
        at.homeDot(0, 4, 2.2, HomePaper.pink(dark))
        for side in [-1.0, 1.0] {
            at.stroke(
                Path { p in
                    p.move(to: CGPoint(x: side * 3, y: 4)); p.addLine(to: CGPoint(x: side * 14, y: 1))
                    p.move(to: CGPoint(x: side * 3, y: 6)); p.addLine(to: CGPoint(x: side * 13, y: 8))
                },
                with: HomePaper.cream(dark), lineWidth: 1
            )
        }
    }

    // MARK: - The bowl

    private struct Fruit {
        var x: CGFloat
        var y: CGFloat
        var kind: Int
        var turn: Double
    }

    /// In the order they land: the bottom of the heap first.
    private static let heap: [Fruit] = [
        Fruit(x: 174, y: 63, kind: 0, turn: -0.3),
        Fruit(x: 224, y: 63, kind: 1, turn: 0.2),
        Fruit(x: 199, y: 64, kind: 2, turn: 0),
        Fruit(x: 188, y: 49, kind: 1, turn: -0.1),
        Fruit(x: 213, y: 48, kind: 3, turn: 0.35),
        Fruit(x: 157, y: 60, kind: 3, turn: -0.5),
        Fruit(x: 243, y: 60, kind: 2, turn: 0.4),
        Fruit(x: 201, y: 34, kind: 0, turn: 0.1),
    ]

    private static func bowl(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let now = moment.model.fruit
        let before = moment.previous.total == 0 ? now : moment.previous.fruit
        // The bowl gives a little as something lands in it.
        let hit = now > before ? moment.progress(0.4, delay: 0.38) : 1
        let dip = hit < 1 ? CGFloat(sin(hit * .pi)) * 2.2 : 0

        // Touched: what is in it bounces; every third time a piece leaps out
        // onto the cloth and back. An empty bowl just rocks.
        let age = moment.touched(Spot.bowl)
        let taps = moment.touchCount(Spot.bowl)
        let rock = now == 0 ? moment.wobble(Spot.bowl, period: 0.5, lasting: 1.4) * 0.1 : 0
        var context = context
        if rock != 0 {
            context.translateBy(x: 200, y: 92)
            context.rotate(by: .radians(rock))
            context.translateBy(x: -200, y: -92)
        }

        context.homeShadow(204, 94, width: 92, height: 8)
        context.fill(
            Path(ellipseIn: CGRect(x: 145, y: 57 + dip, width: 110, height: 14)),
            with: HomePaper.blueShade(dark)
        )

        for index in 0..<max(now, before) {
            let fruit = heap[index]
            var x = fruit.x
            var y = fruit.y + dip
            var wide: CGFloat = 1
            var tall: CGFloat = 1
            var turn = fruit.turn
            var copy = context
            if index >= before {
                // Dropping in from above, one after another.
                let delay = Double(index - before) * 0.14
                let drop = moment.progress(0.42, delay: delay)
                if drop == 0 { continue }
                y = HomePaper.mix(-16, y, drop * drop)
                turn += (1 - drop) * 2.4
                let squash = moment.progress(0.5, delay: delay + 0.42)
                if drop == 1, squash < 1 {
                    let amount = CGFloat(sin(squash * .pi * 2.5) * (1 - squash)) * 0.34
                    wide = 1 + amount
                    tall = 1 - amount
                    y += amount * 9
                }
            } else if index >= now {
                // Taken back out.
                let out = moment.progress(0.35)
                if out == 1 { continue }
                y -= CGFloat(out) * 22
                x += CGFloat(out) * 6
                copy.opacity = 1 - out
            }
            let later = age - Double(index) * 0.06
            if later > 0, later < 0.8 {
                y -= CGFloat(abs(sin(later / 0.8 * 2 * .pi)) * (1 - later / 0.8)) * 14
                turn += sin(later * 9) * (1 - later / 0.8) * 0.4
            }
            if taps % 3 == 2, index == max(now, 1) - 1, age < 1.2 {
                let p = CGFloat(age / 1.2)
                x += sin(p * .pi) * 52
                y += -sin(p * 2 * .pi) * (p < 0.5 ? 34 : 6) + sin(p * .pi) * 14
                turn += Double(p) * 4 * .pi
            }
            copy.translateBy(x: x, y: y)
            copy.scaleBy(x: wide, y: tall)
            copy.rotate(by: .radians(turn))
            draw(fruit: fruit.kind, in: copy, isDark: dark)
        }

        // A heaped bowl gets a leaf that stirs on top, and a glint.
        if now == Model.capacity, moment.progress(0.4, delay: 0.7) == 1 {
            let stir = HomePaper.breeze(moment.time, 1) * 0.2
            context.homeAt(204, 23 + dip, turn: 1.1 + stir).fill(HomePaper.leaf, with: HomePaper.sage(dark))
        }

        var front = context
        front.translateBy(x: 0, y: dip)
        front.fill(bowlBody, with: HomePaper.blue(dark))
        front.fill(bowlShade, with: HomePaper.blueShade(dark))
        front.fill(bowlDots, with: HomePaper.white(dark))
        front.fill(Path(roundedRect: CGRect(x: 143, y: 62, width: 114, height: 5), cornerRadius: 2.5), with: HomePaper.blue(dark))
        front.fill(Path(roundedRect: CGRect(x: 147, y: 62.6, width: 56, height: 1.8), cornerRadius: 0.9), with: .color(HomePaper.glint))
        front.fill(Path(roundedRect: CGRect(x: 181, y: 90, width: 38, height: 5), cornerRadius: 2), with: HomePaper.blueShade(dark))
    }

    private static let bowlBody = Path { p in
        p.move(to: CGPoint(x: 147, y: 65))
        p.addLine(to: CGPoint(x: 253, y: 65))
        p.addQuadCurve(to: CGPoint(x: 217, y: 92), control: CGPoint(x: 249, y: 92))
        p.addLine(to: CGPoint(x: 183, y: 92))
        p.addQuadCurve(to: CGPoint(x: 147, y: 65), control: CGPoint(x: 151, y: 92))
    }

    private static let bowlShade = Path { p in
        p.move(to: CGPoint(x: 253, y: 65))
        p.addQuadCurve(to: CGPoint(x: 217, y: 92), control: CGPoint(x: 249, y: 92))
        p.addLine(to: CGPoint(x: 196, y: 92))
        p.addQuadCurve(to: CGPoint(x: 253, y: 65), control: CGPoint(x: 240, y: 88))
    }

    private static let bowlDots = Path { p in
        for index in 0..<8 {
            let u = CGFloat(index) / 7
            let x = 162 + u * 76
            let y = 73 + 4 * u * (1 - u) * 8
            p.addEllipse(in: CGRect(x: x - 2, y: y - 2, width: 4, height: 4))
        }
    }

    private static func draw(fruit kind: Int, in context: GraphicsContext, isDark: Bool) {
        switch kind {
        case 0: // lemon
            context.fill(Path(ellipseIn: CGRect(x: -15, y: -12, width: 30, height: 24)), with: HomePaper.yellow(isDark))
            context.fill(crescent(13), with: HomePaper.yellowShade(isDark))
            context.homeDot(14.5, 0, 2.6, HomePaper.yellow(isDark))
        case 1: // orange
            context.homeDot(0, 0, 14.5, HomePaper.orange(isDark))
            context.fill(crescent(14.5), with: HomePaper.orangeShade(isDark))
            context.homeDot(-2, -10, 2, HomePaper.greenShade(isDark))
        case 2: // apple
            context.homeDot(-4, 1, 11.5, HomePaper.red(isDark))
            context.homeDot(4, 1, 11.5, HomePaper.red(isDark))
            context.fill(crescent(12.5), with: HomePaper.redShade(isDark))
            context.fill(Path(CGRect(x: -1, y: -15, width: 2.4, height: 6)), with: HomePaper.bark(isDark))
            context.homeAt(1, -11, turn: 1.0, scale: 0.55).fill(HomePaper.leaf, with: HomePaper.sage(isDark))
        default: // lime
            context.homeDot(0, 0, 12.5, HomePaper.lime(isDark))
            context.fill(crescent(12.5), with: HomePaper.limeShade(isDark))
            context.homeDot(0, -9, 1.8, HomePaper.greenShade(isDark))
        }
        context.homeDot(-6, -6, 2.6, .color(HomePaper.glint))
    }

    /// The side away from the light.
    private static func crescent(_ r: CGFloat) -> Path {
        Path { p in
            p.addArc(center: .zero, radius: r, startAngle: .degrees(-35), endAngle: .degrees(125), clockwise: false)
            p.addQuadCurve(
                to: CGPoint(x: r * 0.819, y: -r * 0.574),
                control: CGPoint(x: r * 0.55, y: r * 0.45)
            )
            p.closeSubpath()
        }
    }

    // MARK: - On the counter

    private static let beetBody = Path { p in
        p.move(to: CGPoint(x: 0, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -33), control1: CGPoint(x: -27, y: -5), control2: CGPoint(x: -23, y: -35))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 25, y: -35), control2: CGPoint(x: 23, y: -5))
    }

    private static let beetShade = Path { p in
        p.move(to: CGPoint(x: 0, y: -33))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 25, y: -35), control2: CGPoint(x: 23, y: -5))
        p.addCurve(to: CGPoint(x: 0, y: -33), control1: CGPoint(x: 14, y: -10), control2: CGPoint(x: 13, y: -26))
    }

    private static let stalk = Path { p in
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: -3, y: -18), control: CGPoint(x: 2, y: -10))
    }

    private static func beet(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let shake = moment.wobble(Spot.beet, period: 0.28, lasting: 1.5)
        context.homeShadow(56, 93, width: 36)
        for (turn, scale, phase) in [(-0.75, 1.0, 0.0), (0.05, 1.15, 2.1), (0.8, 0.9, 4.0)] {
            let stir = HomePaper.breeze(time, phase, speed: 0.9) * 0.09 + shake * (phase == 2.1 ? -0.5 : 0.6)
            let copy = context.homeAt(54, 61, turn: turn + stir, scale: scale)
            copy.stroke(stalk, with: HomePaper.plum(isDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            copy.homeAt(-3, -16, turn: -0.15 + stir, scale: 1.15).fill(HomePaper.leaf, with: phase == 2.1 ? HomePaper.sage(isDark) : HomePaper.greenShade(isDark))
        }
        let body = context.homeAt(54, 92, scale: 1 + CGFloat(shake) * 0.08, stretch: 1 - CGFloat(shake) * 0.16)
        body.fill(beetBody, with: HomePaper.plum(isDark))
        body.fill(beetShade, with: HomePaper.plumShade(isDark))
        body.homeDot(-9, -23, 3, .color(.white.opacity(0.25)))
    }

    private static let onionBody = Path { p in
        p.move(to: CGPoint(x: 0, y: -34))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 3, y: -24), control2: CGPoint(x: 32, y: -2))
        p.addCurve(to: CGPoint(x: 0, y: -34), control1: CGPoint(x: -32, y: -2), control2: CGPoint(x: -3, y: -24))
    }

    private static let onionLines = Path { p in
        p.move(to: CGPoint(x: 0, y: -30))
        p.addQuadCurve(to: CGPoint(x: 8, y: -1), control: CGPoint(x: 19, y: -15))
        p.move(to: CGPoint(x: 0, y: -30))
        p.addQuadCurve(to: CGPoint(x: -5, y: -1), control: CGPoint(x: -10, y: -15))
    }

    private static func onion(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let roll = moment.wobble(Spot.onion, period: 0.6, lasting: 1.6)
        var context = context
        // It rocks on its round bottom.
        context.translateBy(x: CGFloat(roll) * 9, y: 0)
        context.translateBy(x: 106, y: 82)
        context.rotate(by: .radians(roll * 0.45))
        context.translateBy(x: -106, y: -82)
        context.homeShadow(108, 95, width: 34)
        let stir = HomePaper.breeze(time, 3, speed: 0.8) * 0.12
        context.homeAt(106, 63, turn: -0.5 + stir, scale: 0.8).fill(HomePaper.leaf, with: HomePaper.sageShade(isDark))
        context.homeAt(106, 63, turn: 0.35 + stir).fill(HomePaper.leaf, with: HomePaper.sage(isDark))
        let body = context.homeAt(106, 94)
        body.fill(onionBody, with: HomePaper.cream(isDark))
        body.stroke(onionLines, with: HomePaper.creamShade(isDark), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        // Onions being onions.
        let age = moment.touched(Spot.onion)
        if moment.touchCount(Spot.onion) % 2 == 0, age < 1.2 {
            for side in [-1.0, 1.0] {
                let p = (age - (side > 0 ? 0.2 : 0)) / 0.9
                guard p > 0, p < 1 else { continue }
                var tear = context
                tear.opacity = 1 - p * p
                tear.homeDot(106 + CGFloat(side) * (15 + CGFloat(p) * 9), 68 - CGFloat(sin(p * .pi)) * 10 + CGFloat(p * p) * 22, 3, HomePaper.sky(isDark))
            }
        }
    }

    private static let bottleBody = Path { p in
        p.move(to: CGPoint(x: -15, y: 0))
        p.addLine(to: CGPoint(x: -15, y: -38))
        p.addQuadCurve(to: CGPoint(x: -6, y: -54), control: CGPoint(x: -15, y: -49))
        p.addLine(to: CGPoint(x: -6, y: -70))
        p.addLine(to: CGPoint(x: 6, y: -70))
        p.addLine(to: CGPoint(x: 6, y: -54))
        p.addQuadCurve(to: CGPoint(x: 15, y: -38), control: CGPoint(x: 15, y: -49))
        p.addLine(to: CGPoint(x: 15, y: 0))
        p.addQuadCurve(to: CGPoint(x: -15, y: 0), control: CGPoint(x: 0, y: 3))
    }

    private static func bottle(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let age = moment.touched(Spot.bottle)
        context.homeShadow(342, 93, width: 40)
        let body = context.homeAt(340, 92, turn: moment.wobble(Spot.bottle, period: 0.45, lasting: 1.3) * 0.16)
        body.fill(bottleBody, with: HomePaper.greenShade(isDark))
        body.fill(Path(CGRect(x: -15, y: -32, width: 30, height: 20)), with: HomePaper.cream(isDark))
        body.fill(Path(CGRect(x: 6, y: -32, width: 9, height: 20)), with: HomePaper.creamShade(isDark))
        body.homeDot(-2, -22, 5, HomePaper.coral(isDark))
        // Glug: bubbles climb the glass and the cork pops.
        if age < 1.6 {
            for index in 0..<8 {
                let p = (age - Double(index) * 0.1) / 0.7
                guard p > 0, p < 1 else { continue }
                var bubble = body
                bubble.opacity = 1 - p
                bubble.homeDot(CGFloat(sin(Double(index) * 2.1 + p * 4)) * 6, -8 - CGFloat(p) * 56, 1.6 + CGFloat(index % 3), HomePaper.sage(isDark))
            }
        }
        let pop = age < 0.8 ? CGFloat(sin(age / 0.8 * .pi)) : 0
        body.homeAt(pop * 8, -71.5 - pop * 24, turn: Double(pop) * 1.4)
            .fill(Path(roundedRect: CGRect(x: -7, y: -3.5, width: 14, height: 7), cornerRadius: 2), with: HomePaper.coralShade(isDark))
        body.fill(Path(roundedRect: CGRect(x: -11, y: -44, width: 3.5, height: 38), cornerRadius: 1.7), with: .color(.white.opacity(0.22)))
        // A glint runs up the glass every so often.
        let glint = time.truncatingRemainder(dividingBy: 6.3)
        if time > 0, glint < 1.1 {
            var spark = body.homeAt(-7, CGFloat(-10 - glint * 46), turn: glint * 1.5, scale: CGFloat(sin(glint / 1.1 * .pi)) * 1.4)
            spark.opacity = 0.95
            spark.fill(HomePaper.star, with: .color(.white))
        }
    }

    private static let mugHandle = Path { p in
        p.addArc(center: CGPoint(x: 11, y: -13), radius: 7, startAngle: .degrees(-80), endAngle: .degrees(80), clockwise: false)
    }

    private static func mug(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let age = moment.touched(Spot.mug)
        let hop = CGFloat(abs(moment.wobble(Spot.mug, period: 0.5, lasting: 1)))
        context.homeShadow(290, 97, width: 34)
        let body = context.homeAt(288, 96 - hop * 9, turn: moment.wobble(Spot.mug, period: 0.3, lasting: 0.9) * 0.14)
        body.stroke(mugHandle, with: HomePaper.cream(isDark), lineWidth: 4)
        body.fill(Path(roundedRect: CGRect(x: -13, y: -25, width: 26, height: 25), cornerRadius: 7), with: HomePaper.cream(isDark))
        body.fill(Path(CGRect(x: -13, y: -15, width: 26, height: 5)), with: HomePaper.coral(isDark))
        body.fill(Path(roundedRect: CGRect(x: 6, y: -24, width: 7, height: 23), cornerRadius: 3.5), with: .color(.black.opacity(0.07)))
        body.fill(Path(ellipseIn: CGRect(x: -12, y: -28, width: 24, height: 6)), with: HomePaper.creamShade(isDark))
        body.fill(Path(ellipseIn: CGRect(x: -10, y: -27, width: 20, height: 4)), with: HomePaper.bark(isDark))
        context.homeSteam(287, 64 - hop * 9, time: time, rise: 16, spread: 6, isDark: isDark)
        guard age < 2.2 else { return }
        // Hotter for a moment, and every other time a heart in it.
        var more = context
        more.opacity = min((2.2 - age) / 0.6, 1)
        more.homeSteam(287, 62, time: time * 2.6, rise: 44, spread: 11, isDark: isDark)
        if moment.touchCount(Spot.mug) % 2 == 0 {
            let p = age / 2.2
            var heart = context.homeAt(287 + CGFloat(sin(p * 8)) * 5, 58 - CGFloat(p) * 46, scale: CGFloat(sin(min(p * 2, 1) * .pi / 2)))
            heart.opacity = 1 - p * p
            heart.homeDot(-3.4, -2, 4.4, HomePaper.pink(isDark))
            heart.homeDot(3.4, -2, 4.4, HomePaper.pink(isDark))
            heart.fill(Path { $0.addLines([CGPoint(x: -7.4, y: 0), CGPoint(x: 0, y: 8), CGPoint(x: 7.4, y: 0)]) }, with: HomePaper.pink(isDark))
        }
    }
}

/// The kitchen's two shared pieces: the checked cloth, and the rail the
/// utensils swing from.
enum HomeTable {
    private static let checks = Path { p in
        for x in stride(from: 6.0, to: 390, by: 36) {
            p.addRect(CGRect(x: x, y: 82, width: 18, height: 22))
        }
    }

    static func cloth(_ context: GraphicsContext, top: CGFloat = 80, isDark: Bool) {
        context.fill(Path(CGRect(x: 0, y: top, width: 390, height: 112 - top)), with: HomePaper.pink(isDark))
        var stripes = context
        stripes.opacity = isDark ? 0.22 : 0.45
        stripes.translateBy(x: 0, y: top - 82)
        stripes.fill(checks, with: HomePaper.white(isDark))
        stripes.fill(Path(CGRect(x: 0, y: 92, width: 390, height: 10)), with: HomePaper.white(isDark))
        context.fill(Path(CGRect(x: 0, y: top, width: 390, height: 2.5)), with: HomePaper.pinkShade(isDark))
    }

    private static let spoon = Path { p in
        p.addRoundedRect(in: CGRect(x: -2, y: 0, width: 4, height: 22), cornerSize: CGSize(width: 2, height: 2))
        p.addEllipse(in: CGRect(x: -7, y: 19, width: 14, height: 17))
    }

    private static let spatula = Path { p in
        p.addRoundedRect(in: CGRect(x: -2, y: 0, width: 4, height: 22), cornerSize: CGSize(width: 2, height: 2))
        p.addRoundedRect(in: CGRect(x: -7, y: 19, width: 14, height: 17), cornerSize: CGSize(width: 4, height: 4))
    }

    /// Two utensils swinging from a short rail, behind everything.
    static func rail(_ context: GraphicsContext, x: CGFloat, time: Double, swing: Double = 0, isDark: Bool) {
        var copy = context
        copy.opacity = 0.75
        copy.fill(Path(roundedRect: CGRect(x: x, y: 5, width: 62, height: 3), cornerRadius: 1.5), with: HomePaper.pink(isDark))
        for (index, shape) in [spoon, spatula].enumerated() {
            // Touched, they swing into each other.
            let turn = HomePaper.breeze(time, Double(index) * 2.4, speed: 0.75) * 0.08
                + swing * (index == 0 ? -0.6 : 0.6)
            copy.homeAt(x + 18 + CGFloat(index) * 26, 7, turn: turn, scale: 0.9)
                .fill(shape, with: HomePaper.pinkShade(isDark))
        }
    }
}
