import SwiftUI

/// Meals: tonight at a glance. Cooking is a pot on the hob beside a laid
/// table; nothing decided is breakfast things and an empty plate.
///
/// Everything on the counter answers a finger in its own way: the utensils
/// clink, the pan flips an egg, the knob turns the flame, the kettle whistles,
/// the toaster pops, the plate hops and the flower nods.
enum SupperScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        enum Dinner: Equatable, Sendable {
            case undecided, cook, order, out
        }

        var dinner = Dinner.undecided
        /// Which dish, so a different one is served up differently.
        var seed: UInt32 = 0
    }

    static var height: CGFloat { 104 }

    private enum Spot {
        static let rail = 1, cooking = 2, knob = 3, kettle = 4, toaster = 5, plate = 6, flower = 7, glass = 8
    }

    static func spots(_ model: Model) -> [ScenerySpot] {
        var spots = [
            ScenerySpot(Spot.rail, CGRect(x: 8, y: 0, width: 78, height: 42)),
            ScenerySpot(Spot.kettle, CGRect(x: 158, y: 54, width: 58, height: 40)),
            ScenerySpot(Spot.cooking, CGRect(x: 66, y: 30, width: 86, height: 40)),
            ScenerySpot(Spot.flower, CGRect(x: 365, y: 28, width: 25, height: 58)),
        ]
        if model.dinner == .cook || model.dinner == .undecided {
            spots.append(ScenerySpot(Spot.knob, CGRect(x: 62, y: 70, width: 92, height: 24), .toggle))
        }
        switch model.dinner {
        case .undecided:
            spots.append(ScenerySpot(Spot.toaster, CGRect(x: 336, y: 54, width: 36, height: 40)))
            spots.append(ScenerySpot(Spot.plate, CGRect(x: 236, y: 68, width: 84, height: 28)))
        case .out:
            spots.append(ScenerySpot(Spot.glass, CGRect(x: 236, y: 46, width: 84, height: 48)))
        case .cook, .order:
            spots.append(ScenerySpot(Spot.glass, CGRect(x: 338, y: 54, width: 26, height: 40)))
            spots.append(ScenerySpot(Spot.plate, CGRect(x: 236, y: 56, width: 84, height: 40)))
        }
        return spots
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let model = moment.model
        rail(context, moment: moment)
        // Everything stands a little above the page's wave.
        context.translateBy(x: 0, y: -6)
        HomeTable.cloth(context, top: 84, isDark: dark)
        // The knob turns it off, or back on.
        let lit = (model.dinner == .cook || model.dinner == .undecided) != moment.isOn(Spot.knob)
        hob(context, lit: lit, turn: moment.isOn(Spot.knob) ? 1 - moment.played(Spot.knob, 0.25) : 0, isDark: dark)

        // The last answer's things fade as the new one is set out.
        let changed = moment.previous.dinner != model.dinner || moment.previous.seed != model.seed
        let turn = changed ? moment.progress(0.3) : 1
        if changed, turn < 1 {
            var old = context
            old.opacity = 1 - turn
            stove(old, dinner: moment.previous.dinner, moment: moment, rattle: 0, lit: lit)
        }

        var new = context
        new.opacity = turn
        let landed = changed ? moment.progress(0.5, delay: 0.55) : 1
        // The lid jumps as the pot is put on.
        let rattle = changed && landed > 0 && landed < 1 ? sin(landed * .pi * 6) * (1 - landed) : 0
        stove(new, dinner: model.dinner, moment: moment, rattle: rattle, lit: lit)
        kettle(context, moment: moment)

        if model.dinner == .undecided {
            let hop = hop(moment)
            plate(context, at: CGPoint(x: 278, y: 90 - hop.lift), squash: hop.squash, isDark: dark)
            cutlery(context, knife: 327, isDark: dark)
            toaster(new, moment: moment)
        } else {
            table(context, moment: moment, changed: changed)
        }
        flower(context, moment: moment)
    }

    /// A touched plate jumps and lands with a little give.
    private static func hop(_ moment: SceneryMoment<Model>) -> (lift: CGFloat, squash: CGFloat) {
        let age = moment.touched(Spot.plate)
        if age < 0.4 { return (CGFloat(sin(age / 0.4 * .pi)) * 14, 0) }
        if age < 0.8 {
            let t = (age - 0.4) / 0.4
            return (0, CGFloat(sin(t * .pi * 2) * (1 - t)) * 0.16)
        }
        return (0, 0)
    }

    // MARK: - The rail

    private static let ladle = Path { p in
        p.addRoundedRect(in: CGRect(x: -1.8, y: 0, width: 3.6, height: 24), cornerSize: CGSize(width: 1.8, height: 1.8))
        p.addEllipse(in: CGRect(x: -7, y: 21, width: 14, height: 13))
    }

    private static let turner = Path { p in
        p.addRoundedRect(in: CGRect(x: -1.8, y: 0, width: 3.6, height: 22), cornerSize: CGSize(width: 1.8, height: 1.8))
        p.addRoundedRect(in: CGRect(x: -7, y: 19, width: 14, height: 15), cornerSize: CGSize(width: 4, height: 4))
    }

    private static let whisk = Path { p in
        p.addRoundedRect(in: CGRect(x: -1.8, y: 0, width: 3.6, height: 17), cornerSize: CGSize(width: 1.8, height: 1.8))
        for width in [12.0, 6] {
            p.addEllipse(in: CGRect(x: -width / 2, y: 15, width: width, height: 19))
        }
    }

    /// Three things on hooks. A touch sets them swinging into one another,
    /// with a little star where they meet.
    private static func rail(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        let time = moment.time
        context.fill(Path(roundedRect: CGRect(x: 14, y: 5, width: 68, height: 3), cornerRadius: 1.5), with: HomePaper.pink(isDark))
        let swing = moment.wobble(Spot.rail, period: 0.5)
        let shapes: [(Path, CGFloat, Double)] = [(ladle, 26, 0.45), (turner, 47, -0.6), (whisk, 68, 0.5)]
        for (index, item) in shapes.enumerated() {
            let turn = HomePaper.breeze(time, Double(index) * 2.4, speed: 0.75) * 0.08 + swing * item.2
            let hung = context.homeAt(item.1, 7, turn: turn, scale: 0.92)
            if index == 2 {
                hung.stroke(item.0, with: HomePaper.pinkShade(isDark), lineWidth: 2)
            } else {
                hung.fill(item.0, with: HomePaper.pinkShade(isDark))
            }
        }
        let age = moment.touched(Spot.rail)
        if age < 0.6 {
            var spark = context.homeAt(age < 0.3 ? 37 : 58, 32, turn: age * 4, scale: 1.2)
            spark.opacity = 1 - age / 0.6
            spark.fill(HomePaper.star, with: HomePaper.white(isDark))
        }
    }

    // MARK: - The hob

    private static func hob(_ context: GraphicsContext, lit: Bool, turn: Double, isDark: Bool) {
        context.homeShadow(108, 99, width: 118, height: 7)
        context.fill(Path(roundedRect: CGRect(x: 52, y: 78, width: 112, height: 22), cornerRadius: 6), with: HomePaper.cream(isDark))
        context.fill(Path(roundedRect: CGRect(x: 140, y: 78, width: 24, height: 22), cornerRadius: 6), with: HomePaper.creamShade(isDark))
        context.fill(Path(roundedRect: CGRect(x: 68, y: 74, width: 80, height: 5), cornerRadius: 2), with: HomePaper.ink(isDark))
        for (index, x) in [76.0, 92, 124, 140].enumerated() {
            let isBig = index == 1
            let knob = context.homeAt(x, 90, turn: isBig && lit ? 1.6 - turn : turn)
            knob.homeDot(0, 0, isBig ? 5 : 4, isBig && lit ? HomePaper.red(isDark) : HomePaper.ink(isDark))
            knob.fill(Path(CGRect(x: -0.8, y: -3.8, width: 1.6, height: 3.8)), with: HomePaper.cream(isDark))
        }
    }

    private static let flame = Path { p in
        p.move(to: CGPoint(x: -4, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: -10), control: CGPoint(x: -5, y: -5))
        p.addQuadCurve(to: CGPoint(x: 4, y: 0), control: CGPoint(x: 5, y: -5))
        p.closeSubpath()
    }

    private static func flames(_ context: GraphicsContext, time: Double, isDark: Bool) {
        for index in 0..<5 {
            let flick = HomePaper.breeze(time, Double(index) * 2.6, speed: 7)
            let x = 88 + CGFloat(index) * 10
            context.homeAt(x, 75, turn: flick * 0.12, stretch: 0.85 + CGFloat(flick) * 0.25).fill(flame, with: HomePaper.orange(isDark))
            context.homeAt(x, 75, scale: 0.5, stretch: 0.9 + CGFloat(flick) * 0.3).fill(flame, with: HomePaper.yellow(isDark))
        }
    }

    private static func stove(
        _ context: GraphicsContext, dinner: Model.Dinner, moment: SceneryMoment<Model>, rattle: Double, lit: Bool
    ) {
        let time = moment.time
        let isDark = moment.isDark
        let jump = moment.wobble(Spot.cooking, period: 0.3, lasting: 1.2)
        switch dinner {
        case .cook:
            if lit { flames(context, time: time, isDark: isDark) }
            // Off the heat it stops simmering: no steam, no rattle.
            pot(context, time: lit ? time : 0, steaming: lit, rattle: rattle + jump * 2.2, isDark: isDark)
        case .undecided:
            if lit { flames(context.homeAt(16, 11, scale: 0.85), time: time, isDark: isDark) }
            pan(context, moment: moment, lit: lit)
        case .order:
            bag(context.homeAt(0, -CGFloat(abs(jump)) * 6), time: time, isDark: isDark)
        case .out:
            // Nothing on tonight: a lid left on and a tea towel over the edge.
            let tip = context.homeAt(100, 73 - CGFloat(abs(jump)) * 6, turn: jump * 0.25)
            tip.fill(lid, with: HomePaper.sage(isDark))
            tip.homeDot(0, -12, 4, HomePaper.sageShade(isDark))
            context.fill(Path(CGRect(x: 120, y: 75, width: 16, height: 21)), with: HomePaper.sage(isDark))
            context.fill(Path(CGRect(x: 120, y: 88, width: 16, height: 3)), with: HomePaper.cream(isDark))
        }
    }

    private static let potBody = Path { p in
        p.move(to: CGPoint(x: -31, y: -28))
        p.addLine(to: CGPoint(x: 31, y: -28))
        p.addLine(to: CGPoint(x: 29, y: -8))
        p.addQuadCurve(to: CGPoint(x: 19, y: 0), control: CGPoint(x: 28, y: 0))
        p.addLine(to: CGPoint(x: -19, y: 0))
        p.addQuadCurve(to: CGPoint(x: -29, y: -8), control: CGPoint(x: -28, y: 0))
        p.closeSubpath()
    }

    private static let potShade = Path { p in
        p.move(to: CGPoint(x: 13, y: -28))
        p.addLine(to: CGPoint(x: 31, y: -28))
        p.addLine(to: CGPoint(x: 29, y: -8))
        p.addQuadCurve(to: CGPoint(x: 19, y: 0), control: CGPoint(x: 28, y: 0))
        p.addLine(to: CGPoint(x: 8, y: 0))
        p.addQuadCurve(to: CGPoint(x: 13, y: -28), control: CGPoint(x: 18, y: -12))
    }

    private static let lid = Path { p in
        p.move(to: CGPoint(x: -34, y: 0))
        p.addQuadCurve(to: CGPoint(x: 34, y: 0), control: CGPoint(x: 0, y: -18))
        p.addQuadCurve(to: CGPoint(x: -34, y: 0), control: CGPoint(x: 0, y: 4))
    }

    private static func pot(_ context: GraphicsContext, time: Double, steaming: Bool, rattle: Double, isDark: Bool) {
        // A rattle every few seconds, when the simmer gets under the lid.
        let beat = (time / 3.7).rounded(.down)
        let age = time - beat * 3.7 - HomePaper.chance(UInt32(truncatingIfNeeded: Int(beat)), 5) * 1.4
        var shake = rattle
        if time > 0, age > 0, age < 0.6 { shake += sin(age * 38) * (1 - age / 0.6) }
        if steaming { context.homeSteam(108, 38, time: time, rise: 22, spread: 12, isDark: isDark) }

        let body = context.homeAt(108, 70)
        for x in [-36.0, 28] {
            body.fill(Path(roundedRect: CGRect(x: x, y: -24, width: 8, height: 6), cornerRadius: 3), with: HomePaper.blueShade(isDark))
        }
        body.fill(potBody, with: HomePaper.blue(isDark))
        body.fill(potShade, with: HomePaper.blueShade(isDark))
        for x in [-18.0, -4, 10] {
            body.homeDot(x, -13, 2.6, HomePaper.white(isDark))
        }
        body.fill(Path(roundedRect: CGRect(x: -26, y: -24, width: 4, height: 15), cornerRadius: 2), with: .color(.white.opacity(0.25)))

        let top = context.homeAt(108 + CGFloat(shake) * 1.2, 41 - CGFloat(abs(shake)) * 3, turn: shake * 0.09)
        top.fill(lid, with: HomePaper.cream(isDark))
        top.fill(Path(roundedRect: CGRect(x: -34, y: -2, width: 68, height: 4), cornerRadius: 2), with: HomePaper.creamShade(isDark))
        top.homeDot(0, -12, 5, HomePaper.coral(isDark))
        top.homeDot(-1.5, -13.5, 1.4, .color(HomePaper.glint))
    }

    private static let panBody = Path { p in
        p.move(to: CGPoint(x: -34, y: -11))
        p.addLine(to: CGPoint(x: 34, y: -11))
        p.addQuadCurve(to: CGPoint(x: 24, y: 0), control: CGPoint(x: 31, y: 0))
        p.addLine(to: CGPoint(x: -24, y: 0))
        p.addQuadCurve(to: CGPoint(x: -34, y: -11), control: CGPoint(x: -31, y: 0))
    }

    private static let eggWhite = Path { p in
        p.move(to: CGPoint(x: -13, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -6), control1: CGPoint(x: -15, y: -5), control2: CGPoint(x: -6, y: -7))
        p.addCurve(to: CGPoint(x: 14, y: -1), control1: CGPoint(x: 8, y: -8), control2: CGPoint(x: 16, y: -5))
        p.addCurve(to: CGPoint(x: -13, y: 0), control1: CGPoint(x: 10, y: 5), control2: CGPoint(x: -9, y: 5))
    }

    private static func pan(_ context: GraphicsContext, moment: SceneryMoment<Model>, lit: Bool) {
        let time = lit ? moment.time : 0
        let isDark = moment.isDark
        context.fill(Path(roundedRect: CGRect(x: 36, y: 62.5, width: 42, height: 6), cornerRadius: 3), with: HomePaper.bark(isDark))
        // The pan jerks, then the egg is in the air.
        let age = moment.touched(Spot.cooking)
        let jerk = age < 0.18 ? sin(age / 0.18 * .pi) : 0
        let body = context.homeAt(106, 73 - CGFloat(jerk) * 4, turn: -jerk * 0.08)
        body.fill(panBody, with: HomePaper.ink(isDark))
        body.fill(Path(ellipseIn: CGRect(x: -34, y: -18, width: 68, height: 13)), with: HomePaper.ink(isDark))
        body.fill(Path(ellipseIn: CGRect(x: -31, y: -17, width: 62, height: 11)), with: HomePaper.plumShade(isDark))
        // One egg, then the other, then both at once.
        let turnOf = moment.touchCount(Spot.cooking) % 3
        for (index, x) in [-13.0, 14].enumerated() {
            let flies = age < 0.85 && (turnOf == 0 || turnOf == index + 1)
            let t = flies ? min(max((age - 0.08) / 0.7, 0), 1) : 0
            let lift = CGFloat(sin(t * .pi)) * (turnOf == 0 ? 34 : 28)
            let quiver = CGFloat(HomePaper.breeze(time, Double(index) * 3, speed: 6)) * 0.035
            let over = t > 0 && t < 1 ? CGFloat(cos(t * 2 * .pi)) : 1
            let egg = body.homeAt(x, -11.5 - lift, scale: 1 + quiver, stretch: abs(over) < 0.12 ? 0.12 : over)
            egg.fill(eggWhite, with: HomePaper.white(isDark))
            egg.homeDot(index == 0 ? 1 : -1, -2.5, 4.6, HomePaper.yellow(isDark))
            egg.homeDot(index == 0 ? -0.5 : -2.5, -3.8, 1.2, .color(HomePaper.glint))
        }
        guard lit else { return }
        // The fat spits.
        for index in 0..<4 {
            let turn = time * (1.7 + Double(index) * 0.23) + Double(index) * 0.31
            let age = turn - turn.rounded(.down)
            guard time > 0, age < 0.4 else { continue }
            let x = 84 + CGFloat(index) * 15 + CGFloat(HomePaper.chance(UInt32(index), UInt32(truncatingIfNeeded: Int(turn)))) * 8
            context.homeDot(x, 55 - CGFloat(sin(age / 0.4 * .pi)) * 9, 1.3, HomePaper.cream(isDark))
        }
        context.homeSteam(106, 48, time: time * 0.7, rise: 16, spread: 14, isDark: isDark)
    }

    private static let kettleBody = Path { p in
        p.move(to: CGPoint(x: -20, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -30), control1: CGPoint(x: -23, y: -20), control2: CGPoint(x: -15, y: -30))
        p.addCurve(to: CGPoint(x: 20, y: 0), control1: CGPoint(x: 15, y: -30), control2: CGPoint(x: 23, y: -20))
    }

    private static let kettleShade = Path { p in
        p.move(to: CGPoint(x: 3, y: -30))
        p.addCurve(to: CGPoint(x: 20, y: 0), control1: CGPoint(x: 15, y: -30), control2: CGPoint(x: 23, y: -20))
        p.addLine(to: CGPoint(x: 8, y: 0))
        p.addQuadCurve(to: CGPoint(x: 3, y: -30), control: CGPoint(x: 16, y: -18))
    }

    private static let spout = Path { p in
        p.move(to: CGPoint(x: 14, y: -10))
        p.addLine(to: CGPoint(x: 31, y: -27))
        p.addLine(to: CGPoint(x: 34, y: -22))
        p.addLine(to: CGPoint(x: 19, y: -3))
        p.closeSubpath()
    }

    private static let handle = Path { p in
        p.move(to: CGPoint(x: -13, y: -24))
        p.addCurve(to: CGPoint(x: 13, y: -24), control1: CGPoint(x: -12, y: -44), control2: CGPoint(x: 12, y: -44))
    }

    private static func kettle(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let age = moment.touched(Spot.kettle)
        let boiling = age < 1.8
        let shake = boiling ? sin(age * 40) * (1 - age / 1.8) : 0
        context.homeShadow(182, 98, width: 46)
        let squash = CGFloat(moment.wobble(Spot.kettle, period: 0.35, lasting: 0.8)) * 0.1
        let body = context.homeAt(180 + CGFloat(shake) * 1.5, 97, scale: 1 + squash, stretch: (1 - squash) / (1 + squash))
        body.stroke(handle, with: HomePaper.bark(isDark), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        body.fill(spout, with: HomePaper.sageShade(isDark))
        body.fill(kettleBody, with: HomePaper.sage(isDark))
        body.fill(kettleShade, with: HomePaper.sageShade(isDark))
        body.homeDot(0, -31 - CGFloat(abs(shake)) * 5, 3.5, HomePaper.bark(isDark))
        body.homeDot(-10, -17, 3, .color(.white.opacity(0.3)))
        var wisp = context.homeAt(215, 67 - CGFloat(HomePaper.breeze(time, 1)) * 1.5, turn: 0.6, scale: 0.7)
        wisp.opacity = 0.35 + HomePaper.breeze(time, 2, speed: 0.6) * 0.25
        wisp.stroke(HomePaper.wisp, with: HomePaper.white(isDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        guard boiling else { return }
        // The whistle: puffs from the spout and three notes of it.
        for index in 0..<6 {
            let t = age * 1.8 - Double(index) * 0.22
            guard t > 0, t < 1 else { continue }
            var puff = context
            puff.opacity = (1 - t) * 0.9
            puff.homeDot(214 + CGFloat(t) * 24, 70 - CGFloat(t) * 30, 3 + CGFloat(t) * 6, HomePaper.white(isDark))
        }
        var lines = context.homeAt(214, 68)
        lines.opacity = max(0, sin(age * 14)) * (1 - age / 1.8)
        lines.stroke(whistle, with: HomePaper.white(isDark), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private static let whistle = Path { p in
        p.move(to: CGPoint(x: 6, y: -12)); p.addLine(to: CGPoint(x: 9, y: -19))
        p.move(to: CGPoint(x: 11, y: -6)); p.addLine(to: CGPoint(x: 19, y: -10))
        p.move(to: CGPoint(x: 12, y: 2)); p.addLine(to: CGPoint(x: 20, y: 2))
    }

    private static let paperBag = Path { p in
        p.addLines([CGPoint(x: -24, y: 0), CGPoint(x: -20, y: -38), CGPoint(x: -13, y: -42), CGPoint(x: -6, y: -38),
                    CGPoint(x: 2, y: -42), CGPoint(x: 10, y: -38), CGPoint(x: 20, y: -40), CGPoint(x: 24, y: 0)])
        p.closeSubpath()
    }

    private static func bag(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.homeSteam(108, 34, time: time, rise: 16, spread: 9, isDark: isDark)
        let body = context.homeAt(108, 77, turn: -0.02)
        body.fill(paperBag, with: HomePaper.wood(isDark))
        body.fill(Path(CGRect(x: 10, y: -36, width: 10, height: 36)), with: HomePaper.woodShade(isDark))
        body.fill(Path(CGRect(x: -21, y: -34, width: 42, height: 4)), with: HomePaper.woodShade(isDark))
        body.homeDot(-4, -16, 8, HomePaper.red(isDark))
        body.homeDot(-4, -16, 3, HomePaper.cream(isDark))
    }

    // MARK: - The table

    private static func plate(_ context: GraphicsContext, at point: CGPoint, squash: CGFloat, isDark: Bool) {
        var copy = context
        copy.translateBy(x: point.x, y: point.y)
        copy.scaleBy(x: 1 + squash, y: 1 - squash)
        copy.fill(Path(ellipseIn: CGRect(x: -44, y: -9, width: 88, height: 23)), with: .color(HomePaper.shadow))
        copy.fill(Path(ellipseIn: CGRect(x: -44, y: -13, width: 88, height: 24)), with: HomePaper.blue(isDark))
        copy.fill(Path(ellipseIn: CGRect(x: -37, y: -12, width: 74, height: 19)), with: HomePaper.white(isDark))
        copy.fill(Path(ellipseIn: CGRect(x: -27, y: -9, width: 54, height: 13)), with: HomePaper.cream(isDark))
    }

    private static func cutlery(_ context: GraphicsContext, knife x: CGFloat = 332, isDark: Bool) {
        let fork = context.homeAt(224, 90, turn: 0.12)
        fork.fill(Path(roundedRect: CGRect(x: -1.7, y: -8, width: 3.4, height: 18), cornerRadius: 1.7), with: HomePaper.sky(isDark))
        for x in [-4.0, -1, 2] {
            fork.fill(Path(roundedRect: CGRect(x: x, y: -16, width: 2, height: 10), cornerRadius: 1), with: HomePaper.sky(isDark))
        }
        let knife = context.homeAt(x, 90, turn: -0.12)
        knife.fill(Path(roundedRect: CGRect(x: -1.7, y: -2, width: 3.4, height: 12), cornerRadius: 1.7), with: HomePaper.skyShade(isDark))
        knife.fill(Path(roundedRect: CGRect(x: -2.6, y: -17, width: 5.2, height: 17), cornerRadius: 2.6), with: HomePaper.sky(isDark))
    }

    private static func table(_ context: GraphicsContext, moment: SceneryMoment<Model>, changed: Bool) {
        let model = moment.model
        let isDark = moment.isDark
        let time = moment.time
        if model.dinner == .out {
            // Out for the evening: two glasses left to clink and a candle.
            context.homeShadow(278, 93, width: 96, height: 7)
            candle(context, time: time, isDark: isDark)
            // A touch and they meet over the candle.
            let age = moment.touched(Spot.glass)
            let meet = age < 0.7 ? sin(age / 0.7 * .pi) : 0
            glass(context, x: 248 + meet * 22, lean: meet * 0.3, isDark: isDark)
            glass(context, x: 308 - meet * 22, lean: -meet * 0.3, isDark: isDark)
            if age > 0.3, age < 0.8 {
                var spark = context.homeAt(278, 34, turn: age * 3, scale: 2)
                spark.opacity = 1 - (age - 0.3) / 0.5
                spark.fill(HomePaper.star, with: HomePaper.yellow(isDark))
            }
            return
        }
        cutlery(context, isDark: isDark)
        glass(context, x: 351, lean: moment.wobble(Spot.glass, period: 0.3, lasting: 1) * 0.22, isDark: isDark)
        // The plate drops in and lands with a little give.
        var drop: CGFloat = 0
        var squash: CGFloat = 0
        var served = 1.0
        if changed {
            let fall = moment.progress(0.42, delay: 0.1)
            if fall == 0 { return }
            drop = -76 * CGFloat(1 - fall * fall)
            let give = moment.progress(0.45, delay: 0.52)
            if fall == 1, give < 1 { squash = CGFloat(sin(give * .pi * 2.5) * (1 - give)) * 0.14 }
            served = moment.progress(0.35, delay: 0.62)
        }
        let hop = hop(moment)
        drop -= hop.lift
        squash += hop.squash
        plate(context, at: CGPoint(x: 278, y: 90 + drop), squash: squash, isDark: isDark)
        if served > 0 {
            let food = context.homeAt(278, 89 + drop, scale: CGFloat(HomePaper.settle(served)))
            if model.dinner == .order {
                context.homeSteam(278, 50, time: time, rise: 12, spread: 6, isDark: isDark)
                carton(food, isDark: isDark)
            } else {
                dish(food, seed: model.seed, isDark: isDark)
                context.homeSteam(278, 68, time: time * 0.8, rise: 16, spread: 11, isDark: isDark)
            }
        }
    }

    private static let mound = Path { p in
        p.move(to: CGPoint(x: -25, y: 0))
        p.addQuadCurve(to: CGPoint(x: -6, y: -15), control: CGPoint(x: -22, y: -14))
        p.addQuadCurve(to: CGPoint(x: 25, y: 0), control: CGPoint(x: 18, y: -19))
        p.addQuadCurve(to: CGPoint(x: -25, y: 0), control: CGPoint(x: 0, y: 8))
    }

    private static func dish(_ context: GraphicsContext, seed: UInt32, isDark: Bool) {
        let bases = [HomePaper.yellow, HomePaper.sage, HomePaper.orange]
        context.fill(mound, with: bases[Int(seed % 3)](isDark))
        let spots: [(CGFloat, CGFloat)] = [(-13, -4), (-2, -10), (11, -7), (4, -1), (17, -1), (-6, 0)]
        for (index, spot) in spots.enumerated() {
            switch (Int(seed % 97) + index) % 3 {
            case 0:
                context.homeDot(spot.0, spot.1, 3.6, HomePaper.red(isDark))
            case 1:
                context.homeAt(spot.0, spot.1 + 3, turn: Double(index) * 1.3, scale: 0.6).fill(HomePaper.leaf, with: HomePaper.green(isDark))
            default:
                context.fill(Path(roundedRect: CGRect(x: spot.0 - 3.5, y: spot.1 - 3, width: 7, height: 6), cornerRadius: 2), with: HomePaper.white(isDark))
            }
        }
    }

    private static let chopsticks = Path { p in
        p.move(to: CGPoint(x: 2, y: -20)); p.addLine(to: CGPoint(x: 24, y: -40))
        p.move(to: CGPoint(x: 8, y: -19)); p.addLine(to: CGPoint(x: 30, y: -35))
    }

    private static let box = Path { p in
        p.addLines([CGPoint(x: -19, y: -26), CGPoint(x: 19, y: -26), CGPoint(x: 13, y: 2), CGPoint(x: -13, y: 2)])
        p.closeSubpath()
    }

    private static let boxShade = Path { p in
        p.addLines([CGPoint(x: 8, y: -26), CGPoint(x: 19, y: -26), CGPoint(x: 13, y: 2), CGPoint(x: 6, y: 2)])
        p.closeSubpath()
    }

    private static func carton(_ context: GraphicsContext, isDark: Bool) {
        context.stroke(chopsticks, with: HomePaper.wood(isDark), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        context.fill(box, with: HomePaper.white(isDark))
        context.fill(boxShade, with: HomePaper.creamShade(isDark))
        context.homeDot(-2, -12, 6, HomePaper.red(isDark))
    }

    private static func glass(_ context: GraphicsContext, x: CGFloat, lean: Double, isDark: Bool) {
        var copy = context
        copy.translateBy(x: x, y: 92)
        copy.rotate(by: .radians(lean))
        copy.translateBy(x: 0, y: -92)
        copy.fill(tumbler, with: HomePaper.sky(isDark))
        copy.fill(juice, with: HomePaper.orange(isDark))
        copy.fill(Path(CGRect(x: -5.5, y: 66, width: 2, height: 22)), with: .color(HomePaper.glint))
    }

    private static let tumbler = Path { p in
        p.addLines([CGPoint(x: -8, y: 64), CGPoint(x: 8, y: 64), CGPoint(x: 6, y: 92), CGPoint(x: -6, y: 92)])
        p.closeSubpath()
    }

    private static let juice = Path { p in
        p.addLines([CGPoint(x: -7, y: 73), CGPoint(x: 7, y: 73), CGPoint(x: 5.6, y: 90), CGPoint(x: -5.6, y: 90)])
        p.closeSubpath()
    }

    private static func candle(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.fill(Path(roundedRect: CGRect(x: 274, y: 56, width: 8, height: 32), cornerRadius: 2), with: HomePaper.cream(isDark))
        context.fill(Path(roundedRect: CGRect(x: 267, y: 85, width: 22, height: 6), cornerRadius: 3), with: HomePaper.yellowShade(isDark))
        let flick = HomePaper.breeze(time, 0, speed: 4)
        context.homeDot(278, 48, 12, .color(.yellow.opacity(0.18 + flick * 0.05)))
        context.homeAt(278, 55, turn: flick * 0.1, scale: 1.1, stretch: 1 + CGFloat(flick) * 0.15).fill(flame, with: HomePaper.yellow(isDark))
        context.homeAt(278, 55, scale: 0.6).fill(flame, with: HomePaper.orange(isDark))
    }

    private static func toaster(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        let age = moment.touched(Spot.toaster)
        // Up fast, a breath at the top, back down.
        let pop: Double = age < 0.3 ? HomePaper.settle(age / 0.3) : age < 1 ? 1 : age < 1.3 ? 1 - (age - 1) / 0.3 : 0
        for (x, turn, share) in [(347.0, -0.08, 1.0), (359.0, 0.1, 0.75)] {
            let slice = context.homeAt(x, 84 - CGFloat(pop * share) * 24, turn: turn * (1 + pop * 2), scale: 0.72)
            slice.fill(bread, with: HomePaper.woodShade(isDark))
            slice.homeAt(0, -2.5, scale: 0.78).fill(bread, with: HomePaper.yellowShade(isDark))
        }
        context.homeShadow(353, 97, width: 38)
        context.fill(Path(roundedRect: CGRect(x: 337, y: 72, width: 32, height: 24), cornerRadius: 8), with: HomePaper.sky(isDark))
        context.fill(Path(roundedRect: CGRect(x: 357, y: 72, width: 12, height: 24), cornerRadius: 6), with: HomePaper.skyShade(isDark))
        context.fill(Path(roundedRect: CGRect(x: 341, y: 72, width: 24, height: 3), cornerRadius: 1.5), with: HomePaper.ink(isDark))
        context.homeDot(344, 85 + CGFloat(min(pop, 1)) * -4, 2.4, HomePaper.coral(isDark))
        guard age < 0.8 else { return }
        for index in 0..<6 {
            let i = Double(index)
            var crumb = context
            crumb.opacity = 1 - age / 0.8
            crumb.homeDot(
                353 + CGFloat((i - 2.5) * 9 * age),
                58 - CGFloat(sin(min(age / 0.8, 1) * .pi) * (10 + HomePaper.chance(UInt32(index)) * 12)),
                1.4, HomePaper.wood(isDark)
            )
        }
    }

    private static let bread = Path { p in
        p.move(to: CGPoint(x: -11, y: 0))
        p.addLine(to: CGPoint(x: -11, y: -17))
        p.addCurve(to: CGPoint(x: 0, y: -26), control1: CGPoint(x: -16, y: -25), control2: CGPoint(x: -6, y: -27))
        p.addCurve(to: CGPoint(x: 11, y: -17), control1: CGPoint(x: 6, y: -27), control2: CGPoint(x: 16, y: -25))
        p.addLine(to: CGPoint(x: 11, y: 0))
        p.closeSubpath()
    }

    private static let vase = Path { p in
        p.move(to: CGPoint(x: -7, y: 66))
        p.addLine(to: CGPoint(x: 7, y: 66))
        p.addQuadCurve(to: CGPoint(x: 8, y: 86), control: CGPoint(x: 13, y: 78))
        p.addLine(to: CGPoint(x: -8, y: 86))
        p.addQuadCurve(to: CGPoint(x: -7, y: 66), control: CGPoint(x: -13, y: 78))
    }

    private static func flower(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let x: CGFloat = 378
        let sway = HomePaper.breeze(time, 2.6, speed: 0.8) * 0.09 - moment.wobble(Spot.flower, period: 0.6) * 0.4
        let stem = context.homeAt(x, 70, turn: sway)
        stem.fill(Path(CGRect(x: -1.2, y: -28, width: 2.4, height: 28)), with: HomePaper.sage(isDark))
        stem.homeAt(0, -8, turn: -0.9, scale: 0.7).fill(HomePaper.leaf, with: HomePaper.sage(isDark))
        for petal in 0..<5 {
            let angle = Double(petal) / 5 * 2 * .pi
            stem.homeDot(CGFloat(cos(angle)) * 5.5, -31 + CGFloat(sin(angle)) * 5.5, 4.4, HomePaper.white(isDark))
        }
        stem.homeDot(0, -31, 3.6, HomePaper.yellow(isDark))
        context.homeAt(x, 0).fill(vase, with: HomePaper.plum(isDark))
        // Every third nod drops a petal.
        let fall = moment.touched(Spot.flower)
        if moment.touchCount(Spot.flower) % 3 == 0, fall < 1.6 {
            var petal = context.homeAt(
                x - 8 - CGFloat(sin(fall * 6)) * 5, 42 + CGFloat(fall / 1.6) * 46, turn: fall * 5
            )
            petal.opacity = 1 - fall / 1.6
            petal.fill(Path(ellipseIn: CGRect(x: -4, y: -2.4, width: 8, height: 4.8)), with: HomePaper.white(isDark))
        }
    }
}
