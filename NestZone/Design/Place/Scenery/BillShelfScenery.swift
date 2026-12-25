import SwiftUI

/// Money: a shelf with one envelope for each bill that is due within the week
/// or overdue. An overdue one stands forward with a mark; a paid one is stamped
/// and slides away. The money itself never bounces; the things on the shelf
/// answer a finger: the cat waves a coin into the jar, an envelope opens on its
/// letter, the coins topple and restack, the jar pops its lid, the plant shakes.
enum BillShelfScenery: SceneryPainter {
    struct Envelope: Equatable, Sendable {
        /// The bill and the date it is due, so the next cycle is a new envelope.
        var id: Int
        var bill: Int
        var isOverdue: Bool
    }

    struct Model: Equatable, Sendable {
        /// Soonest first; four are drawn.
        var envelopes: [Envelope]
        /// Bills that have just been paid, by `Envelope.bill`.
        var paid: Set<Int>
    }

    static var height: CGFloat { 100 }

    private enum Spot {
        static let plant = 1, coins = 2, jar = 3, cat = 4, books = 5
        /// Envelope n is this plus n.
        static let envelope = 10
    }

    static func isEnvelope(_ spot: Int) -> Bool { spot >= Spot.envelope }

    static func spots(_ model: Model) -> [ScenerySpot] {
        let count = min(model.envelopes.count, 4)
        var spots = [
            ScenerySpot(Spot.cat, CGRect(x: 342, y: 28, width: 42, height: 60)),
            ScenerySpot(Spot.jar, CGRect(x: 303, y: 40, width: 36, height: 48)),
            ScenerySpot(Spot.coins, CGRect(x: 271, y: 52, width: 30, height: 36)),
            ScenerySpot(Spot.plant, CGRect(x: 10, y: 28, width: 54, height: 60)),
        ]
        if count == 0 {
            spots.append(ScenerySpot(Spot.books, CGRect(x: 138, y: 46, width: 84, height: 40)))
        }
        for index in 0..<count {
            spots.append(ScenerySpot(Spot.envelope + index, CGRect(x: slot(index, of: count) - 26, y: 42, width: 52, height: 48)))
        }
        return spots
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time

        context.fill(wallArch, with: .color(EveningPaper.yellow(dark).opacity(dark ? 0.12 : 0.4)))
        context.fill(shelfShadow, with: .color(.black.opacity(0.1)))
        context.fill(shelfTop, with: .color(shelfLight(dark)))
        context.fill(shelfFront, with: .color(shelfTone(dark)))
        context.fill(shelfLip, with: .color(shelfDeep(dark)))

        plant(context, moment: moment)

        envelopes(context, moment: moment)
        if moment.model.envelopes.isEmpty, moment.previous.envelopes.isEmpty || moment.since > 1.4 {
            var shelf = context
            // The stack hops and the mug rattles.
            let hop = moment.wobble(Spot.books, period: 0.3, lasting: 0.9)
            shelf.translateBy(x: 0, y: -max(hop, 0) * 7)
            books(shelf, isDark: dark, opacity: moment.previous.envelopes.isEmpty ? 1 : moment.progress(0.4, delay: 1.4))
        }
        coins(context, moment: moment)
        jar(context, moment: moment)
        cat(context, x: 362, y: 85, moment: moment)
        flyingCoin(context, moment: moment)
    }

    private static func plant(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let shake = moment.wobble(Spot.plant, period: 0.34, lasting: 1.4)
        var c = context
        c.translateBy(x: 37, y: 85)
        c.scaleBy(x: 1 + shake * 0.09, y: 1 - shake * 0.13)
        c.rotate(by: .degrees(shake * 5))
        EveningPaper.plant(c, x: 0, y: 0, time: moment.time, isDark: moment.isDark, scale: 1.12)
        // Every other shake drops a leaf.
        let fall = moment.played(Spot.plant, 1.3)
        guard fall < 1, moment.touchCount(Spot.plant) % 2 == 1 else { return }
        var leaf = context
        leaf.translateBy(x: 48 + sin(fall * 9) * 9 + fall * 10, y: 42 + fall * fall * 40)
        leaf.rotate(by: .radians(fall * 6))
        leaf.fill(Path(ellipseIn: CGRect(x: -6, y: -2.6, width: 12, height: 5.2)), with: .color(EveningPaper.greenLight(moment.isDark)))
    }

    private static let shelfTone = EveningTone(0xD98B1F, 0x8E5B12)
    private static let shelfLight = EveningTone(0xEBA232, 0xA66C17)
    private static let shelfDeep = EveningTone(0xB8710F, 0x6F450B)

    private static let wallArch = Path { p in
        p.move(to: CGPoint(x: 6, y: 86))
        p.addCurve(to: CGPoint(x: 40, y: 18), control1: CGPoint(x: 6, y: 44), control2: CGPoint(x: 17, y: 18))
        p.addCurve(to: CGPoint(x: 74, y: 86), control1: CGPoint(x: 63, y: 18), control2: CGPoint(x: 74, y: 44))
        p.closeSubpath()
    }
    private static let shelfShadow = Path(CGRect(x: 0, y: 80, width: 390, height: 4))
    private static let shelfTop = Path(CGRect(x: 0, y: 83, width: 390, height: 7))
    private static let shelfFront = Path(CGRect(x: 0, y: 88, width: 390, height: 16))
    private static let shelfLip = Path(CGRect(x: 0, y: 88, width: 390, height: 2.2))

    // MARK: Envelopes

    private static let paper = Path(roundedRect: CGRect(x: -25, y: -35, width: 50, height: 35), cornerRadius: 3.5)
    private static let pocket = Path { p in
        p.move(to: CGPoint(x: -25, y: -1))
        p.addLine(to: CGPoint(x: -3, y: -18))
        p.addQuadCurve(to: CGPoint(x: 3, y: -18), control: CGPoint(x: 0, y: -20))
        p.addLine(to: CGPoint(x: 25, y: -1))
        p.addQuadCurve(to: CGPoint(x: 21.5, y: 0), control: CGPoint(x: 24, y: 0))
        p.addLine(to: CGPoint(x: -21.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: -25, y: -1), control: CGPoint(x: -24, y: 0))
    }
    private static let flap = Path { p in
        p.move(to: CGPoint(x: -24.5, y: -34))
        p.addLine(to: CGPoint(x: -3, y: -17))
        p.addQuadCurve(to: CGPoint(x: 3, y: -17), control: CGPoint(x: 0, y: -15))
        p.addLine(to: CGPoint(x: 24.5, y: -34))
        p.closeSubpath()
    }
    private static let seal = Path(ellipseIn: CGRect(x: -4, y: -20.5, width: 8, height: 8))
    private static let badge = Path(ellipseIn: CGRect(x: -8.5, y: -8.5, width: 17, height: 17))
    private static let bang = Path { p in
        p.addRoundedRect(in: CGRect(x: -1.5, y: -5.2, width: 3, height: 6.6), cornerSize: CGSize(width: 1.5, height: 1.5))
        p.addEllipse(in: CGRect(x: -1.6, y: 2.6, width: 3.2, height: 3.2))
    }
    private static let stampRing = Path(ellipseIn: CGRect(x: -14, y: -14, width: 28, height: 28))
    private static let stampInner = Path(ellipseIn: CGRect(x: -10.5, y: -10.5, width: 21, height: 21))
    private static let tick = Path { p in
        p.move(to: CGPoint(x: -6, y: 0.5))
        p.addLine(to: CGPoint(x: -1.8, y: 4.6))
        p.addLine(to: CGPoint(x: 6.4, y: -4.2))
    }
    private static let stampTone = EveningTone(0x1C7A55, 0x3E9B74)

    private static func slot(_ index: Int, of count: Int) -> Double {
        // Centred between the plant and the coins.
        let step = 52.0
        return 166 - step * Double(count - 1) / 2 + step * Double(index)
    }

    private static func envelopes(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let now = Array(moment.model.envelopes.prefix(4))
        let before = Array(moment.previous.envelopes.prefix(4))
        let leaving = before.enumerated().filter { item in !now.contains { $0.id == item.element.id } }
        let stamped = leaving.contains { moment.model.paid.contains($0.element.bill) }
        // The rest make room once a stamped one has gone.
        let move = EveningPaper.ease(moment.progress(0.5, delay: stamped ? 1.15 : 0))

        for (index, envelope) in now.enumerated() {
            let old = before.firstIndex { $0.id == envelope.id }
            let target = slot(index, of: now.count)
            let x = old.map { slot($0, of: before.count) + (target - slot($0, of: before.count)) * move } ?? target
            let arrive = old == nil ? EveningPaper.ease(moment.progress(0.5, delay: (stamped ? 1.2 : 0) + Double(index) * 0.07)) : 1
            var c = context
            c.opacity = arrive
            drawEnvelope(c, envelope, x: x, rise: (1 - arrive) * 10, index: index, moment: moment)
        }

        for (index, envelope) in leaving {
            var c = context
            let x = slot(index, of: before.count)
            if moment.model.paid.contains(envelope.bill) {
                let slide = moment.progress(0.6, delay: 0.75)
                guard slide < 1 else { continue }
                c.opacity = 1 - slide
                c.translateBy(x: slide * slide * 12, y: slide * slide * 38)
                drawEnvelope(c, envelope, x: x, rise: 0, index: index, moment: moment)
                let press = moment.progress(0.22, delay: 0.15)
                guard press > 0 else { continue }
                var s = c
                s.opacity *= press
                s.translateBy(x: x + 6, y: 66)
                s.rotate(by: .degrees(-14))
                let size = 1.7 - 0.7 * EveningPaper.ease(press)
                s.scaleBy(x: size, y: size)
                s.fill(stampRing, with: .color(EveningPaper.cream(moment.isDark).opacity(0.92)))
                s.stroke(stampRing, with: .color(stampTone(moment.isDark)), lineWidth: 2.4)
                s.stroke(stampInner, with: .color(stampTone(moment.isDark)), lineWidth: 1)
                s.stroke(tick, with: .color(stampTone(moment.isDark)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            } else {
                c.opacity = 1 - moment.progress(0.3)
                drawEnvelope(c, envelope, x: x, rise: 0, index: index, moment: moment)
            }
        }
    }

    private static func drawEnvelope(
        _ context: GraphicsContext, _ envelope: Envelope, x: Double, rise: Double,
        index: Int, moment: SceneryMoment<Model>
    ) {
        let dark = moment.isDark
        let time = moment.time
        let overdue = envelope.isOverdue
        let foot = overdue ? 89.0 : 84.5
        EveningPaper.shadow(context, x: x + 2, y: foot, width: overdue ? 56 : 48)
        var c = context
        c.translateBy(x: x, y: foot + rise)
        // Leans back against the wall; an overdue one tips out to be seen.
        let lean = overdue ? -7.0 : [2.5, -1.5, 3.0, -2.0][index % 4]
        c.rotate(by: .degrees(lean + (overdue ? EveningPaper.drift(time, period: 4.2) * 1.3 : 0)))
        if overdue { c.scaleBy(x: 1.1, y: 1.1) }
        c.fill(paper, with: .color(EveningPaper.creamShade(dark)))
        // One flap at a time lifts, as in a draught.
        let cycle = time / 3.4
        let isLifting = Int(cycle) % 4 == index
        var lift = isLifting ? pow(sin(EveningPaper.fraction(cycle) * .pi), 2) : 0
        // Touched: the flap goes right up and the letter looks out.
        let age = moment.touched(Spot.envelope + index)
        let peek = age < 1.8 ? HomePaper.smooth(min(age / 0.25, 1)) * HomePaper.smooth(min((1.8 - age) / 0.35, 1)) : 0
        if peek > 0 { lift = 1.9 * peek }
        var f = c
        f.translateBy(x: 0, y: -34)
        f.scaleBy(x: 1, y: 1 - lift * 0.55)
        f.translateBy(x: 0, y: 34)
        f.fill(flap, with: .color(overdue ? EveningPaper.coral(dark) : EveningPaper.blush(dark)))
        if peek > 0 {
            var l = c
            l.translateBy(x: 0, y: -peek * 20 + sin(age * 14) * 1.2 * peek)
            l.fill(Path(roundedRect: CGRect(x: -19, y: -31, width: 38, height: 28), cornerRadius: 2), with: .color(.white))
            for (line, width) in [(0.0, 22.0), (1.0, 28.0), (2.0, 16.0)] {
                l.fill(Path(CGRect(x: -14, y: -26 + line * 6, width: width, height: 2)), with: .color(EveningPaper.ink(false).opacity(0.55)))
            }
        }
        c.fill(pocket, with: .color(EveningPaper.cream(dark)))
        var s = c
        s.translateBy(x: 0, y: -min(lift, 1) * 8)
        s.fill(seal, with: .color(overdue ? EveningPaper.redShade(dark) : EveningPaper.coralShade(dark)))
        if overdue {
            var b = c
            b.translateBy(x: 22, y: -34)
            let beat = 1 + max(0, EveningPaper.drift(time, period: 3.6)) * 0.08
            b.scaleBy(x: beat, y: beat)
            b.fill(badge, with: .color(EveningPaper.red(dark)))
            b.fill(bang, with: .color(.white))
        }
    }

    // MARK: Charms

    private static func books(_ context: GraphicsContext, isDark: Bool, opacity: Double) {
        var c = context
        c.opacity = opacity
        EveningPaper.shadow(c, x: 180, y: 84, width: 86)
        c.fill(Path(roundedRect: CGRect(x: 143, y: 74, width: 74, height: 10), cornerRadius: 2), with: .color(EveningPaper.red(isDark)))
        c.fill(Path(CGRect(x: 149, y: 76.5, width: 68, height: 5)), with: .color(EveningPaper.cream(isDark)))
        c.fill(Path(roundedRect: CGRect(x: 150, y: 65, width: 62, height: 9), cornerRadius: 2), with: .color(EveningPaper.blue(isDark)))
        c.fill(Path(CGRect(x: 150, y: 67.5, width: 56, height: 4)), with: .color(EveningPaper.cream(isDark)))
        EveningPaper.mug(c, x: 176, y: 65, tone: 3, isDark: isDark, scale: 0.72)
    }

    private static let coinEdge = Path(roundedRect: CGRect(x: -12, y: -5.5, width: 24, height: 5.5), cornerRadius: 2.7)
    private static let coinFace = Path(ellipseIn: CGRect(x: -12, y: -8, width: 24, height: 5))
    private static let glint = Path { p in
        p.move(to: CGPoint(x: 0, y: -7))
        p.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 0.8, y: -0.8))
        p.addQuadCurve(to: CGPoint(x: 0, y: 7), control: CGPoint(x: 0.8, y: 0.8))
        p.addQuadCurve(to: CGPoint(x: -7, y: 0), control: CGPoint(x: -0.8, y: 0.8))
        p.addQuadCurve(to: CGPoint(x: 0, y: -7), control: CGPoint(x: -0.8, y: -0.8))
    }
    private static let coin = EveningTone(0xFBE08A, 0xD9B659)
    private static let coinSide = EveningTone(0xC9791A, 0x8F5A14)

    private static func coins(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let age = moment.touched(Spot.coins)
        // Topple to alternate sides, then each hops back in turn.
        let way = moment.touchCount(Spot.coins) % 2 == 0 ? 1.0 : -1.0
        EveningPaper.shadow(context, x: 287, y: 85, width: 30)
        for index in 0..<5 {
            let i = Double(index)
            var down = 0.0
            if age < 2.2 {
                let back = min(max((age - 0.95 - i * 0.14) / 0.28, 0), 1)
                down = HomePaper.smooth(min(age / 0.32, 1)) * (1 - HomePaper.smooth(back))
            }
            let stacked = CGPoint(x: 286 + (index.isMultiple(of: 2) ? 0 : 1.8), y: 85 - i * 5.2)
            let spilt = CGPoint(x: 286 + way * (i * 6.5 - 6), y: 85 - (index == 0 ? 0 : 1.5))
            var c = context
            c.translateBy(
                x: stacked.x + (spilt.x - stacked.x) * down,
                y: stacked.y + (spilt.y - stacked.y) * down - sin(down * .pi) * (6 + i * 3)
            )
            c.rotate(by: .degrees(way * down * i * 9))
            c.fill(coinEdge, with: .color(coinSide(dark)))
            c.fill(coinFace, with: .color(coin(dark)))
        }
        let t = EveningPaper.fraction(moment.time / 5.3) * 5.3 / 0.9
        guard moment.time > 0, t < 1 else { return }
        twinkle(context, x: 281, y: 59, t: t)
    }

    private static func twinkle(_ context: GraphicsContext, x: Double, y: Double, t: Double) {
        var g = context
        g.translateBy(x: x, y: y)
        g.rotate(by: .degrees(t * 90))
        let size = sin(t * .pi)
        g.scaleBy(x: size, y: size)
        g.fill(glint, with: .color(.white))
    }

    private static func jar(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        // Lifts when tapped, and rattles as the cat's coin lands.
        let pop = moment.played(Spot.jar, 0.7)
        let land = moment.touched(Spot.cat) - 0.62
        let rattle = land > 0 && land < 0.5 ? sin(land * 36) * (0.5 - land) : 0
        EveningPaper.shadow(context, x: 321, y: 85, width: 36)
        var c = context
        c.translateBy(x: 321, y: 85)
        c.rotate(by: .degrees(rattle * 12 + moment.wobble(Spot.jar, period: 0.4, lasting: 1) * 5))
        let body = Path(roundedRect: CGRect(x: -15, y: -33, width: 30, height: 33), cornerRadius: 8)
        c.fill(body, with: .color(EveningPaper.cream(dark).opacity(0.62)))
        for (index, spot) in [(-7.0, -6.0), (5.0, -5.0), (0.0, -11.0), (-8.0, -14.0), (8.0, -13.0), (1.0, -19.0)].enumerated() {
            let jump = pop < 1 ? sin(pop * .pi) * Double(3 + index * 2) : abs(rattle) * Double(index + 4)
            c.fill(Path(ellipseIn: CGRect(x: spot.0 - 6, y: spot.1 - 3 - jump, width: 12, height: 6)), with: .color(coinSide(dark)))
            c.fill(Path(ellipseIn: CGRect(x: spot.0 - 6, y: spot.1 - 4.5 - jump, width: 12, height: 5)), with: .color(coin(dark)))
        }
        c.stroke(body, with: .color(EveningPaper.ink(dark).opacity(0.35)), lineWidth: 1.6)
        c.fill(Path(roundedRect: CGRect(x: -11, y: -28, width: 3, height: 20), cornerRadius: 1.5), with: .color(.white.opacity(0.5)))
        var lid = c
        let up = pop < 1 ? sin(pop * .pi) : 0
        lid.translateBy(x: up * 5, y: -34 - up * 15)
        lid.rotate(by: .degrees(up * 28))
        lid.fill(Path(roundedRect: CGRect(x: -13, y: -5, width: 26, height: 7), cornerRadius: 2.5), with: .color(EveningPaper.red(dark)))
        lid.fill(Path(CGRect(x: -13, y: -1, width: 26, height: 1.6)), with: .color(EveningPaper.redShade(dark)))
        let t = EveningPaper.fraction((moment.time + 2.1) / 6.4) * 6.4 / 0.8
        guard moment.time > 0, t < 1 else { return }
        twinkle(context, x: 312, y: 58, t: t)
    }

    private static func flyingCoin(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let t = moment.played(Spot.cat, 0.62)
        guard t < 1 else { return }
        var c = context
        c.translateBy(x: 346 + (321 - 346) * t, y: 40 + (50 - 40) * t - sin(t * .pi) * 24)
        // Turning over in the air.
        c.scaleBy(x: max(abs(cos(t * .pi * 3)), 0.15), y: 1)
        c.fill(Path(ellipseIn: CGRect(x: -7, y: -7, width: 14, height: 14)), with: .color(coinSide(moment.isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10)), with: .color(coin(moment.isDark)))
    }

    private static let catBody = Path { p in
        p.move(to: CGPoint(x: -15, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -30), control1: CGPoint(x: -18, y: -16), control2: CGPoint(x: -11, y: -30))
        p.addCurve(to: CGPoint(x: 15, y: 0), control1: CGPoint(x: 11, y: -30), control2: CGPoint(x: 18, y: -16))
        p.addQuadCurve(to: CGPoint(x: -15, y: 0), control: CGPoint(x: 0, y: 3))
    }
    private static let catShade = Path { p in
        p.move(to: CGPoint(x: 0, y: -30))
        p.addCurve(to: CGPoint(x: 15, y: 0), control1: CGPoint(x: 11, y: -30), control2: CGPoint(x: 18, y: -16))
        p.addQuadCurve(to: CGPoint(x: 5, y: 1.4), control: CGPoint(x: 10, y: 1.4))
        p.addCurve(to: CGPoint(x: 0, y: -30), control1: CGPoint(x: 10, y: -14), control2: CGPoint(x: 7, y: -26))
    }
    private static let catHead = Path(ellipseIn: CGRect(x: -12, y: -12, width: 24, height: 21))
    /// Filled apart from the head: in one path, an ear wound the other way
    /// cuts a hole where the two overlap.
    private static let catEars = Path { p in
        p.move(to: CGPoint(x: -11.5, y: -4))
        p.addLine(to: CGPoint(x: -10, y: -18))
        p.addLine(to: CGPoint(x: -1, y: -11))
        p.closeSubpath()
        p.move(to: CGPoint(x: 11.5, y: -4))
        p.addLine(to: CGPoint(x: 10, y: -18))
        p.addLine(to: CGPoint(x: 1, y: -11))
        p.closeSubpath()
    }
    private static let catEyes = Path { p in
        for x in [-4.8, 4.8] {
            p.move(to: CGPoint(x: x - 2.4, y: -1.5))
            p.addQuadCurve(to: CGPoint(x: x + 2.4, y: -1.5), control: CGPoint(x: x, y: 1.4))
        }
    }
    private static let catTail = Path { p in
        p.move(to: CGPoint(x: 0, y: 0))
        p.addCurve(to: CGPoint(x: -25, y: -1), control1: CGPoint(x: -8, y: 5), control2: CGPoint(x: -20, y: 5))
    }
    private static let catTone = EveningTone(0xFBF0DA, 0xCDBB9B)

    private static let catPaw = Path { p in
        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: -7, y: -17), control: CGPoint(x: -10, y: -5))
    }
    private static let catOpenEyes = Path { p in
        for x in [-4.8, 4.8] { p.addEllipse(in: CGRect(x: x - 1.8, y: -3.2, width: 3.6, height: 4.2)) }
    }

    /// A lucky cat that holds the post down and beckons more money in.
    private static func cat(_ context: GraphicsContext, x: Double, y: Double, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        let age = moment.touched(Spot.cat)
        let waving = age < 1.6
        EveningPaper.shadow(context, x: x, y: y + 1, width: 38)
        var c = context
        c.translateBy(x: x, y: y)
        let squash = moment.wobble(Spot.cat, period: 0.36, lasting: 0.8)
        c.scaleBy(x: 1 + squash * 0.07, y: 1 - squash * 0.1)
        c.fill(catBody, with: .color(catTone(isDark)))
        c.fill(catShade, with: .color(EveningPaper.creamShade(isDark)))
        var head = c
        head.translateBy(x: 0, y: -32)
        head.rotate(by: .degrees(EveningPaper.drift(time, period: 7.4) * 3))
        head.fill(catEars, with: .color(catTone(isDark)))
        head.fill(catHead, with: .color(catTone(isDark)))
        if waving {
            head.fill(catOpenEyes, with: .color(EveningPaper.ink(isDark)))
        } else {
            head.stroke(catEyes, with: .color(EveningPaper.ink(isDark)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        }
        head.fill(Path(ellipseIn: CGRect(x: -1.6, y: 2, width: 3.2, height: 2.4)), with: .color(EveningPaper.coral(isDark)))
        c.fill(Path(roundedRect: CGRect(x: -8, y: -25, width: 16, height: 3.4), cornerRadius: 1.7), with: .color(EveningPaper.red(isDark)))
        var tail = c
        tail.translateBy(x: 12, y: -3)
        tail.rotate(by: .degrees(max(-0.2, EveningPaper.drift(time, period: 3.8)) * 9))
        tail.stroke(catTail, with: .color(EveningPaper.coral(isDark)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
        var paw = c
        paw.translateBy(x: -10, y: -19)
        paw.rotate(by: .degrees(waving ? sin(age * 15) * 30 : EveningPaper.drift(time, period: 2.6) * 11))
        paw.stroke(catPaw, with: .color(catTone(isDark)), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
    }
}
