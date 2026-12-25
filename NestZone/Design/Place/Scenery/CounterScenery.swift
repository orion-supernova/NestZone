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

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        HomeTable.rail(context, x: 92, time: time, isDark: dark)
        // Everything stands a little above the page's wave.
        context.translateBy(x: 0, y: -5)
        HomeTable.cloth(context, isDark: dark)
        beet(context, time: time, isDark: dark)
        onion(context, time: time, isDark: dark)
        bottle(context, time: time, isDark: dark)
        mug(context, time: time, isDark: dark)
        bowl(context, moment: moment)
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

    private static func beet(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeShadow(56, 93, width: 36)
        for (turn, scale, phase) in [(-0.75, 1.0, 0.0), (0.05, 1.15, 2.1), (0.8, 0.9, 4.0)] {
            let stir = HomePaper.breeze(time, phase, speed: 0.9) * 0.09
            let copy = context.homeAt(54, 61, turn: turn + stir, scale: scale)
            copy.stroke(stalk, with: HomePaper.plum(isDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            copy.homeAt(-3, -16, turn: -0.15 + stir, scale: 1.15).fill(HomePaper.leaf, with: phase == 2.1 ? HomePaper.sage(isDark) : HomePaper.greenShade(isDark))
        }
        let body = context.homeAt(54, 92)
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

    private static func onion(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeShadow(108, 95, width: 34)
        let stir = HomePaper.breeze(time, 3, speed: 0.8) * 0.12
        context.homeAt(106, 63, turn: -0.5 + stir, scale: 0.8).fill(HomePaper.leaf, with: HomePaper.sageShade(isDark))
        context.homeAt(106, 63, turn: 0.35 + stir).fill(HomePaper.leaf, with: HomePaper.sage(isDark))
        let body = context.homeAt(106, 94)
        body.fill(onionBody, with: HomePaper.cream(isDark))
        body.stroke(onionLines, with: HomePaper.creamShade(isDark), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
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

    private static func bottle(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeShadow(342, 93, width: 40)
        let body = context.homeAt(340, 92)
        body.fill(bottleBody, with: HomePaper.greenShade(isDark))
        body.fill(Path(CGRect(x: -15, y: -32, width: 30, height: 20)), with: HomePaper.cream(isDark))
        body.fill(Path(CGRect(x: 6, y: -32, width: 9, height: 20)), with: HomePaper.creamShade(isDark))
        body.homeDot(-2, -22, 5, HomePaper.coral(isDark))
        body.fill(Path(roundedRect: CGRect(x: -7, y: -75, width: 14, height: 7), cornerRadius: 2), with: HomePaper.coralShade(isDark))
        body.fill(Path(roundedRect: CGRect(x: -11, y: -44, width: 3.5, height: 38), cornerRadius: 1.7), with: .color(.white.opacity(0.22)))
        // A glint runs up the glass every so often.
        let age = time.truncatingRemainder(dividingBy: 6.3)
        if time > 0, age < 1.1 {
            var spark = body.homeAt(-7, CGFloat(-10 - age * 46), turn: age * 1.5, scale: CGFloat(sin(age / 1.1 * .pi)) * 1.4)
            spark.opacity = 0.95
            spark.fill(HomePaper.star, with: .color(.white))
        }
    }

    private static let mugHandle = Path { p in
        p.addArc(center: CGPoint(x: 11, y: -13), radius: 7, startAngle: .degrees(-80), endAngle: .degrees(80), clockwise: false)
    }

    private static func mug(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeShadow(290, 97, width: 34)
        let body = context.homeAt(288, 96)
        body.stroke(mugHandle, with: HomePaper.cream(isDark), lineWidth: 4)
        body.fill(Path(roundedRect: CGRect(x: -13, y: -25, width: 26, height: 25), cornerRadius: 7), with: HomePaper.cream(isDark))
        body.fill(Path(CGRect(x: -13, y: -15, width: 26, height: 5)), with: HomePaper.coral(isDark))
        body.fill(Path(roundedRect: CGRect(x: 6, y: -24, width: 7, height: 23), cornerRadius: 3.5), with: .color(.black.opacity(0.07)))
        body.fill(Path(ellipseIn: CGRect(x: -12, y: -28, width: 24, height: 6)), with: HomePaper.creamShade(isDark))
        body.fill(Path(ellipseIn: CGRect(x: -10, y: -27, width: 20, height: 4)), with: HomePaper.bark(isDark))
        context.homeSteam(287, 64, time: time, rise: 16, spread: 6, isDark: isDark)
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
    static func rail(_ context: GraphicsContext, x: CGFloat, time: Double, isDark: Bool) {
        var copy = context
        copy.opacity = 0.75
        copy.fill(Path(roundedRect: CGRect(x: x, y: 5, width: 62, height: 3), cornerRadius: 1.5), with: HomePaper.pink(isDark))
        for (index, shape) in [spoon, spatula].enumerated() {
            let turn = HomePaper.breeze(time, Double(index) * 2.4, speed: 0.75) * 0.08
            copy.homeAt(x + 18 + CGFloat(index) * 26, 7, turn: turn, scale: 0.9)
                .fill(shape, with: HomePaper.pinkShade(isDark))
        }
    }
}
