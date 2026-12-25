import SwiftUI

/// Tasks: a washing line with one garment for every chore that is late or due
/// today. A finished one is unpegged into the basket; an empty line has a bird.
enum LaundryScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        struct Garment: Equatable, Sendable {
            var seed: UInt32
            var isLate: Bool
        }

        /// Late ones first, six at most.
        var garments: [Garment] = []
        var isLoaded = false

        static let capacity = 6
    }

    static var height: CGFloat { 104 }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        cloud(context, time: time, isDark: dark)
        context.fill(farHill, with: HomePaper.greenShade(dark))
        context.fill(nearHill, with: HomePaper.green(dark))
        grass(context, time: time, isDark: dark)
        posts(context, isDark: dark)

        let gust = Gust(time: time)
        line(context, gust: gust, time: time, isDark: dark)

        let now = moment.model.garments
        // Nothing is pegged or unpegged by the first answer arriving.
        let before = moment.previous.isLoaded ? moment.previous.garments : now
        let nowSlots = slots(now.count)
        let beforeSlots = slots(before.count)
        // The rest shuffle along once the finished one is out of the way.
        let leaving = before.contains { old in !now.contains { $0.seed == old.seed } }
        let shuffle = HomePaper.smooth(moment.progress(0.6, delay: leaving ? 0.35 : 0))

        for (index, garment) in now.enumerated() {
            var x = nowSlots.x(index)
            var scale = nowSlots.scale
            var pegged = 1.0
            var drop: CGFloat = 0
            if let old = before.firstIndex(where: { $0.seed == garment.seed }) {
                x = HomePaper.mix(beforeSlots.x(old), x, shuffle)
                scale = HomePaper.mix(beforeSlots.scale, scale, shuffle)
            } else {
                let arrive = moment.progress(0.55, delay: 0.15 + Double(index) * 0.06)
                if arrive == 0 { continue }
                drop = 24 * (1 - HomePaper.settle(arrive))
                scale *= 0.6 + 0.4 * CGFloat(HomePaper.settle(arrive))
                pegged = moment.progress(0.2, delay: 0.55 + Double(index) * 0.06)
            }
            hang(
                context, garment,
                x: x, scale: scale, drop: drop, pegged: pegged,
                gust: gust, moment: moment
            )
        }

        for (index, garment) in before.enumerated() where !now.contains(where: { $0.seed == garment.seed }) {
            fall(context, garment, from: beforeSlots.x(index), scale: beforeSlots.scale, moment: moment)
        }

        // A catch in the basket, a squash as it lands.
        let landing = leaving ? moment.progress(0.45, delay: 0.75) : 1
        basket(context, squash: CGFloat(sin(landing * .pi)) * (landing < 1 ? 0.14 : 0), hasCloth: leaving && moment.since > 0.7, isDark: dark)

        if moment.model.isLoaded, now.isEmpty {
            bird(context, gust: gust, moment: moment, arriving: before.isEmpty ? 1 : moment.progress(0.9, delay: 0.9))
        }
    }

    // MARK: - The line

    /// Every dozen seconds or so a gust runs along the line, left to right.
    private struct Gust {
        var at: CGFloat = -200

        init(time: Double) {
            guard time > 0 else { return }
            let beat = (time / 11.0).rounded(.down)
            let late = HomePaper.chance(UInt32(truncatingIfNeeded: Int(beat)), 7) * 5
            let age = time - beat * 11 - late
            if age > 0, age < 3 { at = CGFloat(-60 + age * 180) }
        }

        func strength(at x: CGFloat) -> Double {
            let d = Double(x - at) / 55
            return d * d < 6 ? exp(-d * d) : 0
        }
    }

    private static func lineY(_ x: CGFloat, gust: Gust, time: Double) -> CGFloat {
        let u = (x - 10) / 370
        let sag = 4 * u * (1 - u)
        return 17 + sag * (13 + CGFloat(HomePaper.breeze(time, Double(x) * 0.008, speed: 0.7)) * 1.2)
            - CGFloat(gust.strength(at: x)) * 3.5 * sag
    }

    private static func line(_ context: GraphicsContext, gust: Gust, time: Double, isDark: Bool) {
        var path = Path()
        path.move(to: CGPoint(x: 10, y: 17))
        for step in 1...20 {
            let x = 10 + CGFloat(step) * 18.5
            path.addLine(to: CGPoint(x: x, y: lineY(x, gust: gust, time: time)))
        }
        context.stroke(path, with: HomePaper.cream(isDark), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private struct Slots {
        var count: Int
        var spacing: CGFloat
        var scale: CGFloat

        func x(_ index: Int) -> CGFloat {
            177 + (CGFloat(index) - CGFloat(count - 1) / 2) * spacing
        }
    }

    private static func slots(_ count: Int) -> Slots {
        Slots(
            count: count,
            spacing: min(72, 312 / CGFloat(max(count, 1))),
            scale: count >= 6 ? 0.9 : count == 5 ? 0.96 : 1
        )
    }

    private static func hang(
        _ context: GraphicsContext,
        _ garment: Model.Garment,
        x: CGFloat,
        scale: CGFloat,
        drop: CGFloat,
        pegged: Double,
        gust: Gust,
        moment: SceneryMoment<Model>
    ) {
        let time = moment.time
        let dark = moment.isDark
        let phase = HomePaper.chance(garment.seed, 1) * 6.28
        let blow = gust.strength(at: x)
        var swing = HomePaper.breeze(time, phase, speed: 1.1) * 0.035 - blow * 0.16
        // The wobble after it is pegged on.
        if moment.since < 4, pegged > 0 { swing += sin(moment.since * 7) * exp(-moment.since * 1.8) * 0.04 }
        // The hem lags behind the shoulders.
        let shear = CGFloat(HomePaper.breeze(time, phase + 1.4, speed: 1.1)) * 0.07 - CGFloat(blow) * 0.22
        let half = 17 * scale
        let kind = Int(garment.seed % UInt32(cloth.count))

        var body = context
        let top = lineY(x, gust: gust, time: time) + drop
        if garment.isLate {
            // One peg gone: it hangs by the other, off square.
            let pivot = lineY(x - half, gust: gust, time: time) + drop
            body.translateBy(x: x - half, y: pivot)
            body.rotate(by: .radians(0.27 + swing * 1.6))
            body.translateBy(x: half, y: 0)
        } else {
            body.translateBy(x: x, y: top)
            body.rotate(by: .radians(swing))
        }
        body.concatenate(CGAffineTransform(a: 1, b: 0, c: shear, d: 1 - abs(shear) * 0.18, tx: 0, ty: 0))
        body.scaleBy(x: scale, y: scale)
        draw(cloth: kind, in: body, variant: Int((garment.seed >> 8) % 2), isDark: dark)

        if pegged > 0 {
            let lift = CGFloat(1 - HomePaper.settle(pegged)) * -9
            peg(context, x: x - half, y: lineY(x - half, gust: gust, time: time) + drop + lift, isDark: dark)
            // The late one's second peg stays on the line, empty.
            let right = x + half + (garment.isLate ? 4 : 0)
            peg(context, x: right, y: lineY(right, gust: gust, time: time) + (garment.isLate ? 0 : drop) + lift, isDark: dark)
        }
    }

    private static func fall(
        _ context: GraphicsContext,
        _ garment: Model.Garment,
        from x: CGFloat,
        scale: CGFloat,
        moment: SceneryMoment<Model>
    ) {
        let t = moment.progress(0.85)
        guard t < 1 else { return }
        let dark = moment.isDark
        let start = lineY(x, gust: Gust(time: 0), time: moment.time)
        // The pegs pop up first.
        let pop = moment.progress(0.45)
        if pop < 1 {
            var pegs = context
            pegs.opacity = 1 - pop * pop
            let up = CGFloat(sin(pop * .pi * 0.75)) * 12
            peg(pegs, x: x - 17 - CGFloat(pop) * 9, y: start - up, isDark: dark)
            peg(pegs, x: x + 17 + CGFloat(pop) * 9, y: start - up, isDark: dark)
        }
        let across = HomePaper.smooth(t)
        let y = start - CGFloat(sin(min(t * 3, 1) * .pi)) * 6 + CGFloat(t * t) * (82 - start)
        let body = context.homeAt(
            HomePaper.mix(x, 355, across), y,
            turn: Double(x < 355 ? 1 : -1) * t * 0.9,
            scale: scale * HomePaper.mix(1, 0.42, across)
        )
        draw(cloth: Int(garment.seed % UInt32(cloth.count)), in: body, variant: Int((garment.seed >> 8) % 2), isDark: dark)
    }

    private static func peg(_ context: GraphicsContext, x: CGFloat, y: CGFloat, isDark: Bool) {
        context.fill(Path(roundedRect: CGRect(x: x - 2.8, y: y - 6, width: 5.6, height: 13), cornerRadius: 2), with: HomePaper.wood(isDark))
        context.fill(Path(CGRect(x: x + 0.4, y: y - 6, width: 2.4, height: 13)), with: HomePaper.woodShade(isDark))
        context.fill(Path(CGRect(x: x - 2.8, y: y - 0.5, width: 5.6, height: 1.6)), with: HomePaper.creamShade(isDark))
    }

    // MARK: - Garments

    /// A garment hangs from (0, 0), the middle of its top edge.
    private struct Cloth: Sendable {
        var body: Path
        var shade: Path
        var trim: Path
        var tones: [(HomeTone, HomeTone, HomeTone)]
    }

    private static func draw(cloth index: Int, in context: GraphicsContext, variant: Int, isDark: Bool) {
        let piece = cloth[index]
        let tones = piece.tones[variant % piece.tones.count]
        context.fill(piece.body, with: tones.0(isDark))
        context.fill(piece.shade, with: tones.1(isDark))
        context.fill(piece.trim, with: tones.2(isDark))
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
    }

    private static let cloth: [Cloth] = [shirt, towel, socks, trousers, shorts, dress]

    private static let shirt = Cloth(
        body: Path { p in
            p.move(to: CGPoint(x: -18, y: -1))
            p.addLine(to: CGPoint(x: -8, y: -1))
            p.addQuadCurve(to: CGPoint(x: 8, y: -1), control: CGPoint(x: 0, y: 11))
            p.addLine(to: CGPoint(x: 18, y: -1))
            p.addLine(to: CGPoint(x: 29, y: 13))
            p.addLine(to: CGPoint(x: 20, y: 21))
            p.addLine(to: CGPoint(x: 16, y: 17))
            p.addLine(to: CGPoint(x: 17, y: 46))
            p.addQuadCurve(to: CGPoint(x: -17, y: 46), control: CGPoint(x: 0, y: 51))
            p.addLine(to: CGPoint(x: -16, y: 17))
            p.addLine(to: CGPoint(x: -20, y: 21))
            p.addLine(to: CGPoint(x: -29, y: 13))
            p.closeSubpath()
        },
        shade: polygon([(9, 3), (16, 17), (20, 21), (29, 13), (18, -1), (15, 6), (16, 17), (17, 46), (9, 48)]),
        trim: Path(roundedRect: CGRect(x: -10, y: 16, width: 9, height: 9), cornerRadius: 2),
        tones: [
            (HomePaper.coral, HomePaper.coralShade, HomePaper.cream),
            (HomePaper.sage, HomePaper.sageShade, HomePaper.yellow),
        ]
    )

    private static let towel = Cloth(
        body: Path { p in
            p.move(to: CGPoint(x: -20, y: -2))
            p.addLine(to: CGPoint(x: 20, y: -2))
            p.addLine(to: CGPoint(x: 19, y: 46))
            p.addQuadCurve(to: CGPoint(x: -19, y: 46), control: CGPoint(x: 0, y: 50))
            p.closeSubpath()
        },
        shade: Path(CGRect(x: -20, y: -2, width: 40, height: 7)),
        trim: Path { p in
            p.addRect(CGRect(x: -19.5, y: 26, width: 39, height: 6))
            p.addRect(CGRect(x: -19.5, y: 36, width: 39, height: 3))
        },
        tones: [
            (HomePaper.cream, HomePaper.creamShade, HomePaper.red),
            (HomePaper.sky, HomePaper.skyShade, HomePaper.white),
        ]
    )

    private static let sock = Path { p in
        p.move(to: CGPoint(x: -7, y: -1))
        p.addLine(to: CGPoint(x: 7, y: -1))
        p.addLine(to: CGPoint(x: 7, y: 25))
        p.addLine(to: CGPoint(x: 16, y: 31))
        p.addQuadCurve(to: CGPoint(x: 8, y: 43), control: CGPoint(x: 22, y: 41))
        p.addLine(to: CGPoint(x: -5, y: 34))
        p.addQuadCurve(to: CGPoint(x: -7, y: 28), control: CGPoint(x: -8, y: 32))
        p.closeSubpath()
    }

    private static let sockCaps = Path { p in
        p.addRect(CGRect(x: -7, y: 4, width: 14, height: 3))
        p.move(to: CGPoint(x: 16, y: 31))
        p.addQuadCurve(to: CGPoint(x: 8, y: 43), control: CGPoint(x: 22, y: 41))
        p.addQuadCurve(to: CGPoint(x: 16, y: 31), control: CGPoint(x: 7, y: 33))
    }

    private static func pair(_ path: Path) -> Path {
        var both = Path()
        both.addPath(path, transform: CGAffineTransform(translationX: -13, y: 0))
        both.addPath(path, transform: CGAffineTransform(translationX: 10, y: 0))
        return both
    }

    private static let socks = Cloth(
        body: pair(sock),
        shade: pair(Path(CGRect(x: 2, y: -1, width: 5, height: 27))),
        trim: pair(sockCaps),
        tones: [
            (HomePaper.yellow, HomePaper.yellowShade, HomePaper.red),
            (HomePaper.pink, HomePaper.pinkShade, HomePaper.plum),
        ]
    )

    private static let trousers = Cloth(
        body: polygon([(-17, -1), (17, -1), (22, 52), (7, 53), (0, 20), (-7, 53), (-22, 52)]),
        shade: polygon([(8, 8), (17, -1), (22, 52), (13, 52.6)]),
        trim: Path(CGRect(x: -17.3, y: 3, width: 34.8, height: 3.5)),
        tones: [
            (HomePaper.pink, HomePaper.pinkShade, HomePaper.coralShade),
            (HomePaper.sky, HomePaper.skyShade, HomePaper.blueShade),
        ]
    )

    private static let shorts = Cloth(
        body: polygon([(-19, -1), (19, -1), (25, 34), (5, 36), (0, 20), (-5, 36), (-25, 34)]),
        shade: polygon([(9, 7), (19, -1), (25, 34), (15, 35)]),
        trim: Path { p in
            p.addRect(CGRect(x: -19.3, y: 3, width: 39, height: 3.5))
            p.addEllipse(in: CGRect(x: -3, y: 9, width: 2.4, height: 2.4))
            p.addEllipse(in: CGRect(x: 1.5, y: 9, width: 2.4, height: 2.4))
        },
        tones: [
            (HomePaper.plum, HomePaper.plumShade, HomePaper.pink),
            (HomePaper.yellow, HomePaper.yellowShade, HomePaper.green),
        ]
    )

    private static let dress = Cloth(
        body: Path { p in
            p.move(to: CGPoint(x: -15, y: -1))
            p.addLine(to: CGPoint(x: -7, y: -1))
            p.addQuadCurve(to: CGPoint(x: 7, y: -1), control: CGPoint(x: 0, y: 12))
            p.addLine(to: CGPoint(x: 15, y: -1))
            p.addLine(to: CGPoint(x: 11, y: 19))
            p.addQuadCurve(to: CGPoint(x: 25, y: 50), control: CGPoint(x: 17, y: 36))
            p.addQuadCurve(to: CGPoint(x: -25, y: 50), control: CGPoint(x: 0, y: 59))
            p.addQuadCurve(to: CGPoint(x: -11, y: 19), control: CGPoint(x: -17, y: 36))
            p.closeSubpath()
        },
        shade: Path { p in
            p.move(to: CGPoint(x: 6, y: 22))
            p.addLine(to: CGPoint(x: 11, y: 19))
            p.addQuadCurve(to: CGPoint(x: 25, y: 50), control: CGPoint(x: 17, y: 36))
            p.addLine(to: CGPoint(x: 13, y: 53))
            p.closeSubpath()
        },
        trim: Path { p in
            p.addRect(CGRect(x: -11.5, y: 18, width: 23, height: 3.5))
            for dot in [(-10.0, 31.0), (3, 36), (-3, 46), (13, 44), (-15, 44)] {
                p.addEllipse(in: CGRect(x: dot.0, y: dot.1, width: 4, height: 4))
            }
        },
        tones: [
            (HomePaper.red, HomePaper.redShade, HomePaper.cream),
            (HomePaper.cream, HomePaper.creamShade, HomePaper.coral),
        ]
    )

    // MARK: - Around the line

    private static let farHill = Path { p in
        p.move(to: CGPoint(x: -2, y: 88))
        p.addQuadCurve(to: CGPoint(x: 190, y: 82), control: CGPoint(x: 80, y: 62))
        p.addQuadCurve(to: CGPoint(x: 392, y: 70), control: CGPoint(x: 310, y: 98))
        p.addLine(to: CGPoint(x: 392, y: 104))
        p.addLine(to: CGPoint(x: -2, y: 104))
        p.closeSubpath()
    }

    private static let nearHill = Path { p in
        p.move(to: CGPoint(x: -2, y: 90))
        p.addQuadCurve(to: CGPoint(x: 236, y: 89), control: CGPoint(x: 116, y: 76))
        p.addQuadCurve(to: CGPoint(x: 392, y: 85), control: CGPoint(x: 322, y: 99))
        p.addLine(to: CGPoint(x: 392, y: 104))
        p.addLine(to: CGPoint(x: -2, y: 104))
        p.closeSubpath()
    }

    private static let cloudShape = Path { p in
        p.addEllipse(in: CGRect(x: 0, y: 6, width: 26, height: 14))
        p.addEllipse(in: CGRect(x: 12, y: 0, width: 24, height: 20))
        p.addEllipse(in: CGRect(x: 26, y: 7, width: 24, height: 13))
    }

    private static func cloud(_ context: GraphicsContext, time: Double, isDark: Bool) {
        for (start, y, scale, speed) in [(286.0, 4.0, 0.8, 2.6), (60.0, 30.0, 0.55, 1.7)] {
            let x = (start + time * speed + 60).truncatingRemainder(dividingBy: 470) - 60
            var copy = context.homeAt(x, y, scale: scale)
            copy.opacity = isDark ? 0.07 : 0.14
            copy.fill(cloudShape, with: .color(.white), style: FillStyle(eoFill: false))
        }
    }

    private static func grass(_ context: GraphicsContext, time: Double, isDark: Bool) {
        for (index, spot) in [(24.0, 89.0), (33.0, 89.0), (158.0, 86.0), (268.0, 91.0), (277.0, 91.0)].enumerated() {
            let turn = HomePaper.breeze(time, Double(index), speed: 1.3) * 0.18
            context.homeAt(spot.0, spot.1, turn: turn - 0.15, scale: 0.55).fill(HomePaper.leaf, with: HomePaper.sage(isDark))
            context.homeAt(spot.0 + 3, spot.1, turn: turn + 0.3, scale: 0.42).fill(HomePaper.leaf, with: HomePaper.sageShade(isDark))
        }
        for (x, y) in [(112.0, 89.0), (222.0, 92.0), (312.0, 91.0)] {
            context.homeDot(x, y, 2.6, HomePaper.cream(isDark))
            context.homeDot(x, y, 1.1, HomePaper.yellowShade(isDark))
        }
    }

    private static func posts(_ context: GraphicsContext, isDark: Bool) {
        for x in [10.0, 380.0] {
            context.homeShadow(x + 2, 92, width: 16)
            context.fill(Path(roundedRect: CGRect(x: x - 4, y: 10, width: 8, height: 84), cornerRadius: 3), with: HomePaper.wood(isDark))
            context.fill(Path(CGRect(x: x + 0.5, y: 12, width: 3.5, height: 80)), with: HomePaper.woodShade(isDark))
            context.homeDot(x, 11, 5, HomePaper.wood(isDark))
        }
    }

    // MARK: - Basket and bird

    private static let basketBody = Path { p in
        p.move(to: CGPoint(x: -23, y: -18))
        p.addLine(to: CGPoint(x: 23, y: -18))
        p.addQuadCurve(to: CGPoint(x: 15, y: 1), control: CGPoint(x: 21, y: -2))
        p.addQuadCurve(to: CGPoint(x: -15, y: 1), control: CGPoint(x: 0, y: 4))
        p.addQuadCurve(to: CGPoint(x: -23, y: -18), control: CGPoint(x: -21, y: -2))
        p.closeSubpath()
    }

    private static let weave = Path { p in
        for (index, x) in stride(from: -15.0, through: 15, by: 7.5).enumerated() {
            let y = index.isMultiple(of: 2) ? -12.0 : -7
            p.addRoundedRect(in: CGRect(x: x - 2.5, y: y, width: 5, height: 3), cornerSize: CGSize(width: 1.5, height: 1.5))
        }
        p.addRect(CGRect(x: -19, y: -3.5, width: 38, height: 1.6))
    }

    private static func basket(_ context: GraphicsContext, squash: CGFloat, hasCloth: Bool, isDark: Bool) {
        context.homeShadow(357, 93, width: 52, height: 7)
        var copy = context
        copy.translateBy(x: 355, y: 92)
        copy.scaleBy(x: 1 + squash, y: 1 - squash)
        // Washing already in it, peeking over the rim.
        copy.homeDot(-10, -19, 8, HomePaper.cream(isDark))
        copy.homeDot(7, -18, 7, hasCloth ? HomePaper.coral(isDark) : HomePaper.sky(isDark))
        copy.fill(basketBody, with: HomePaper.wood(isDark))
        copy.fill(weave, with: HomePaper.woodShade(isDark))
        copy.fill(Path(roundedRect: CGRect(x: -25, y: -21, width: 50, height: 6), cornerRadius: 3), with: HomePaper.wood(isDark))
        copy.fill(Path(CGRect(x: -22, y: -16, width: 44, height: 1.6)), with: HomePaper.woodShade(isDark))
    }

    private static let birdTail = polygon([(-8, -9), (-21, -15), (-18, -7), (-7, -4)])
    private static let birdBeak = polygon([(12, -17), (19, -15), (12, -12.5)])
    private static let birdWing = Path { p in
        p.move(to: CGPoint(x: -8, y: -10))
        p.addQuadCurve(to: CGPoint(x: 6, y: -8), control: CGPoint(x: -1, y: -16))
        p.addQuadCurve(to: CGPoint(x: -8, y: -10), control: CGPoint(x: -1, y: -1))
    }

    private static func bird(_ context: GraphicsContext, gust: Gust, moment: SceneryMoment<Model>, arriving: Double) {
        guard arriving > 0 else { return }
        let time = moment.time
        let dark = moment.isDark
        let home: CGFloat = 214
        let ease = CGFloat(HomePaper.smooth(arriving))
        // A hop now and then, never on a beat.
        let cycle = (time / 4.7).rounded(.down)
        let age = time - cycle * 4.7
        let hops = time > 0 && HomePaper.chance(UInt32(truncatingIfNeeded: Int(cycle)), 3) > 0.45
        let hop = hops && age < 0.36 ? CGFloat(sin(age / 0.36 * .pi)) * 5 : 0
        let looksLeft = time > 0 && HomePaper.chance(UInt32(truncatingIfNeeded: Int(time / 3.3)), 9) > 0.6

        let x = home + (1 - ease) * 130
        let y = lineY(x, gust: gust, time: time) - hop - (1 - ease) * 26
        var bird = context.homeAt(x, y - 2)
        bird.scaleBy(x: looksLeft ? -1 : 1, y: 1)
        let flap = arriving < 1 ? sin(moment.since * 30) * 0.7 : HomePaper.breeze(time, 2) * 0.04

        bird.stroke(
            Path { p in
                p.move(to: CGPoint(x: -3, y: -3)); p.addLine(to: CGPoint(x: -3, y: 2))
                p.move(to: CGPoint(x: 4, y: -3)); p.addLine(to: CGPoint(x: 4, y: 2))
            },
            with: HomePaper.yellowShade(dark), lineWidth: 1.6
        )
        bird.fill(birdTail, with: HomePaper.coralShade(dark))
        bird.fill(Path(ellipseIn: CGRect(x: -12, y: -17, width: 23, height: 16)), with: HomePaper.coral(dark))
        bird.homeDot(6, -15, 7.5, HomePaper.coral(dark))
        bird.fill(Path(ellipseIn: CGRect(x: -2, y: -9, width: 13, height: 8)), with: HomePaper.cream(dark))
        bird.fill(birdBeak, with: HomePaper.yellow(dark))
        // A blink every few seconds.
        let blink = time.truncatingRemainder(dividingBy: 3.9)
        if time > 0, blink < 0.14 {
            bird.fill(Path(CGRect(x: 6.5, y: -17, width: 4, height: 1.4)), with: HomePaper.ink(dark))
        } else {
            bird.homeDot(8.5, -16.5, 1.8, HomePaper.ink(dark))
        }
        bird.homeAt(-4, -10, turn: -flap).fill(
            birdWing.applying(CGAffineTransform(translationX: 4, y: 10)),
            with: HomePaper.coralShade(dark)
        )
    }
}
