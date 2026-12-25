import SwiftUI

/// Notes: a corkboard with the notes the house has pinned, in their own
/// colours, under a string of small lights.
enum CorkScenery: SceneryPainter {
    struct Model: Equatable, Sendable {
        struct Slip: Equatable, Sendable {
            var seed: UInt32
            /// The note's stored colour name.
            var colour: String
        }

        var slips: [Slip] = []
        var isLoaded = false

        static let capacity = 3
    }

    static var height: CGFloat { 104 }

    /// Notes answer from 100 up, the loose pins from 10.
    private enum Spot {
        static let photo = 1
        static let ticket = 2
        static let lights = 3
        static let key = 4
        static let star = 5
        static let pin = 10
        static let note = 100
    }

    private static let loosePins: [CGPoint] = [CGPoint(x: 150, y: 42), CGPoint(x: 196, y: 64), CGPoint(x: 244, y: 47)]

    static func spots(_ model: Model) -> [ScenerySpot] {
        let count = min(model.slips.count, Model.capacity)
        var spots = (0..<count).map {
            ScenerySpot(Spot.note + $0, CGRect(x: column($0, of: count) - 34, y: 26, width: 68, height: 58))
        }
        if count < 3 {
            spots.append(ScenerySpot(Spot.photo, CGRect(x: 32, y: 26, width: 52, height: 54), .toggle))
            spots.append(ScenerySpot(Spot.ticket, CGRect(x: 312, y: 40, width: 52, height: 34)))
        }
        if count == 0 {
            spots += loosePins.enumerated().map { index, at in
                ScenerySpot(Spot.pin + index, CGRect(x: at.x - 15, y: at.y - 18, width: 30, height: 30))
            }
        } else if count != 2 {
            spots.append(ScenerySpot(Spot.key, CGRect(x: 132, y: 26, width: 26, height: 44)))
            spots.append(ScenerySpot(Spot.star, CGRect(x: 232, y: 26, width: 26, height: 44)))
        }
        spots.append(ScenerySpot(Spot.lights, CGRect(x: 14, y: 0, width: 362, height: 24), .toggle))
        return spots
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        // The frame's foot stays clear of the page's wave.
        context.translateBy(x: 0, y: -3)
        board(context, isDark: dark)

        let now = Array(moment.model.slips.prefix(Model.capacity))
        let before = moment.previous.isLoaded ? Array(moment.previous.slips.prefix(Model.capacity)) : now
        keepsakes(context, count: now.count, moment: moment)
        if now.count % 2 == 1 { trinkets(context, moment: moment) }

        let shuffle = HomePaper.smooth(moment.progress(0.45))
        for (index, slip) in now.enumerated() {
            var x = column(index, of: now.count)
            var scale: CGFloat = 1
            var turn = (HomePaper.chance(slip.seed, 2) - 0.5) * 0.14
            var pin = 1.0
            var alpha = 1.0
            if let old = before.firstIndex(where: { $0.seed == slip.seed }) {
                x = HomePaper.mix(column(old, of: before.count), x, shuffle)
            } else {
                // Slapped on, then the pin pushed home.
                let slap = moment.progress(0.4, delay: 0.1)
                if slap == 0 { continue }
                scale = 1 + 0.55 * CGFloat(1 - HomePaper.settle(slap))
                turn += (1 - slap) * -0.35
                alpha = min(slap * 2.5, 1)
                pin = moment.progress(0.28, delay: 0.45)
            }
            // Touched, it swings on its pin and the corner flaps.
            turn += moment.wobble(Spot.note + index, period: 0.6, lasting: 1.8) * 0.3
            var copy = context
            copy.opacity = alpha
            note(
                copy, slip, at: CGPoint(x: x, y: 27), turn: turn, scale: scale, pin: pin,
                flap: moment.wobble(Spot.note + index, period: 0.34, lasting: 1.2), time: time, isDark: dark
            )
        }

        for (index, slip) in before.enumerated() where !now.contains(where: { $0.seed == slip.seed }) {
            let fall = moment.progress(0.6)
            guard fall < 1 else { continue }
            var copy = context
            copy.opacity = 1 - fall * fall
            note(
                copy, slip,
                at: CGPoint(x: column(index, of: before.count) + CGFloat(fall) * 14, y: 27 + CGFloat(fall * fall) * 60),
                turn: fall * 0.9, scale: 1, pin: 0, flap: 0, time: time, isDark: dark
            )
        }

        lights(context, chasing: moment.isOn(Spot.lights), pulse: moment.played(Spot.lights, 0.5), time: time, isDark: dark)
    }

    /// A key on a string and a paper star, between the notes.
    private static func trinkets(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let key = context.homeAt(145, 28, turn: HomePaper.breeze(time, 1.2, speed: 0.8) * 0.06 + moment.wobble(Spot.key, period: 0.55, lasting: 2) * 0.8)
        key.fill(Path(CGRect(x: -0.7, y: 0, width: 1.4, height: 18)), with: HomePaper.bark(dark))
        key.stroke(Path(ellipseIn: CGRect(x: -5.5, y: 17, width: 11, height: 11)), with: HomePaper.yellow(dark), lineWidth: 3)
        key.fill(Path(CGRect(x: -1.6, y: 28, width: 3.2, height: 14)), with: HomePaper.yellow(dark))
        key.fill(Path(CGRect(x: 1.6, y: 34, width: 4, height: 2.6)), with: HomePaper.yellow(dark))
        key.fill(Path(CGRect(x: 1.6, y: 39, width: 4, height: 2.6)), with: HomePaper.yellow(dark))
        pinHead(context.homeAt(145, 28), tone: HomePaper.blue, isDark: dark)

        let p = moment.played(Spot.star, 1.1)
        let spin = (1 - pow(1 - p, 3)) * 4 * .pi
        let swing = HomePaper.breeze(time, 3.4, speed: 0.7) * 0.07 + moment.wobble(Spot.star, period: 0.5, lasting: 1.4) * 0.4
        let thread = context.homeAt(245, 28, turn: swing)
        thread.fill(Path(CGRect(x: -0.6, y: 0, width: 1.2, height: 24)), with: HomePaper.bark(dark))
        var star = thread.homeAt(0, 34)
        star.scaleBy(x: max(CGFloat(abs(cos(spin))), 0.12), y: 1)
        star.homeAt(0, 0, scale: 3).fill(HomePaper.star, with: HomePaper.coral(dark))
        star.homeAt(0, 0, turn: .pi / 4, scale: 1.8).fill(HomePaper.star, with: HomePaper.yellow(dark))
        pinHead(context.homeAt(245, 28), tone: HomePaper.green, isDark: dark)
    }

    private static func column(_ index: Int, of count: Int) -> CGFloat {
        195 + (CGFloat(index) - CGFloat(count - 1) / 2) * 100
    }

    // MARK: - Board

    private static let cork = HomeTone(0xD6A870, dim: 0.62)
    private static let corkShade = HomeTone(0xB98752, dim: 0.62)
    private static let frameTone = HomeTone(0x9A6434, dim: 0.66)

    private static let specks: (deep: Path, pale: Path) = {
        var deep = Path()
        var pale = Path()
        for index in 0..<90 {
            let seed = UInt32(index)
            let x = 22 + HomePaper.chance(seed, 1) * 344
            let y = 18 + HomePaper.chance(seed, 2) * 68
            let size = 1.2 + HomePaper.chance(seed, 3) * 1.8
            let rect = CGRect(x: x, y: y, width: size, height: size)
            if index.isMultiple(of: 3) { pale.addEllipse(in: rect) } else { deep.addEllipse(in: rect) }
        }
        return (deep, pale)
    }()

    private static func board(_ context: GraphicsContext, isDark: Bool) {
        context.fill(Path(roundedRect: CGRect(x: 14, y: 11, width: 366, height: 88), cornerRadius: 14), with: .color(HomePaper.shadow))
        context.fill(Path(roundedRect: CGRect(x: 12, y: 7, width: 366, height: 88), cornerRadius: 14), with: frameTone(isDark))
        context.fill(Path(roundedRect: CGRect(x: 18, y: 13, width: 354, height: 80), cornerRadius: 9), with: cork(isDark))
        context.fill(Path(CGRect(x: 20, y: 14, width: 350, height: 4)), with: corkShade(isDark))
        context.fill(specks.deep, with: corkShade(isDark))
        context.fill(specks.pale, with: HomePaper.wood(isDark))
    }

    /// Bits that fill the board where there is no note.
    private static func keepsakes(_ context: GraphicsContext, count: Int, moment: SceneryMoment<Model>) {
        guard count < 3 else { return }
        let time = moment.time
        let isDark = moment.isDark
        // A snapshot of the hills, taped at the top. Touched, it turns over to
        // what somebody wrote on the back.
        let turned = moment.isOn(Spot.photo)
        let flip = moment.played(Spot.photo, 0.45)
        let showsBack = flip < 0.5 ? !turned : turned
        var snap = context.homeAt(58, 55, turn: -0.09 + HomePaper.breeze(time, 0.5) * 0.015)
        snap.scaleBy(x: max(CGFloat(abs(cos(flip * .pi))), 0.05), y: 1)
        snap.fill(Path(CGRect(x: -23, y: -21, width: 46, height: 48)), with: .color(HomePaper.shadow))
        snap.fill(Path(CGRect(x: -25, y: -24, width: 46, height: 48)), with: showsBack ? HomePaper.cream(isDark) : HomePaper.white(isDark))
        if showsBack {
            for (y, width) in [(-13.0, 30.0), (-6, 24), (1, 28)] {
                snap.fill(Path(roundedRect: CGRect(x: -17, y: y, width: width, height: 2.2), cornerRadius: 1.1), with: HomePaper.creamShade(isDark))
            }
            snap.homeDot(-5, 12, 3.6, HomePaper.red(isDark))
            snap.homeDot(0.6, 12, 3.6, HomePaper.red(isDark))
            snap.fill(Path { $0.addLines([CGPoint(x: -8.4, y: 13.4), CGPoint(x: -2.2, y: 20), CGPoint(x: 4, y: 13.4)]) }, with: HomePaper.red(isDark))
        } else {
            snap.fill(Path(CGRect(x: -21, y: -20, width: 38, height: 32)), with: HomePaper.sky(isDark))
            snap.fill(snapHill, with: HomePaper.green(isDark))
            snap.homeDot(7, -10, 5, HomePaper.yellow(isDark))
        }
        var tape = snap.homeAt(-2, -24, turn: -0.12)
        tape.opacity = 0.75
        tape.fill(Path(CGRect(x: -13, y: -5, width: 26, height: 10)), with: HomePaper.pink(isDark))

        // A ticket stub on the far side. Touched, it flutters; every other
        // time the stub tears off and finds its way back.
        let flutter = moment.wobble(Spot.ticket, period: 0.36, lasting: 1.5)
        let age = moment.touched(Spot.ticket)
        let torn = moment.touchCount(Spot.ticket) % 2 == 0 && age < 1.4 ? CGFloat(sin(age / 1.4 * .pi)) : 0
        let ticket = context.homeAt(337, 60, turn: 0.13 + HomePaper.breeze(time, 2.5) * 0.02 + flutter * 0.4)
        ticket.fill(Path(roundedRect: CGRect(x: -20, y: -11, width: 30, height: 26), cornerRadius: 4), with: .color(HomePaper.shadow))
        ticket.fill(Path(roundedRect: CGRect(x: -22, y: -14, width: 31, height: 26), cornerRadius: 4), with: HomePaper.coral(isDark))
        ticket.fill(Path(CGRect(x: -16, y: -6, width: 18, height: 3)), with: HomePaper.white(isDark))
        ticket.fill(Path(CGRect(x: -16, y: 1, width: 12, height: 3)), with: HomePaper.white(isDark))
        let stub = ticket.homeAt(torn * 12, torn * 14, turn: Double(torn) * 0.7)
        stub.fill(Path(roundedRect: CGRect(x: 7, y: -14, width: 15, height: 26), cornerRadius: 4), with: HomePaper.coral(isDark))
        for y in stride(from: -11.0, through: 7, by: 5) {
            stub.fill(Path(CGRect(x: 8, y: y, width: 1.6, height: 2.6)), with: HomePaper.white(isDark))
        }
        pinHead(context.homeAt(337, 48), tone: HomePaper.green, isDark: isDark)

        if count == 0 {
            for (index, tone) in [HomePaper.red, HomePaper.blue, HomePaper.yellow].enumerated() {
                let at = loosePins[index]
                let spot = Spot.pin + index
                let hop = CGFloat(abs(moment.wobble(spot, period: 0.7, lasting: 1.2))) * 14
                context.homeShadow(at.x + 4, at.y + 8, width: 9 - hop * 0.3, height: 4)
                pinHead(context.homeAt(at.x, at.y - hop, turn: moment.wobble(spot), scale: 1 + hop * 0.02), tone: tone, isDark: isDark)
            }
        }
    }

    private static let snapHill = Path { p in
        p.move(to: CGPoint(x: -21, y: 4))
        p.addQuadCurve(to: CGPoint(x: 17, y: 0), control: CGPoint(x: -6, y: -12))
        p.addLine(to: CGPoint(x: 17, y: 12))
        p.addLine(to: CGPoint(x: -21, y: 12))
        p.closeSubpath()
    }

    // MARK: - Notes

    private static let yellowPaper = (HomeTone(0xFFE27A, dim: 0.84), HomeTone(0xFFF1B8, dim: 0.84))

    private static let papers: [String: (HomeTone, HomeTone)] = [
        "yellow": yellowPaper,
        "orange": (HomeTone(0xFFB066, dim: 0.82), HomeTone(0xFFD2A6, dim: 0.82)),
        "pink": (HomeTone(0xF8AFC6, dim: 0.82), HomeTone(0xFFD6E2, dim: 0.82)),
        "red": (HomeTone(0xF2826E, dim: 0.82), HomeTone(0xFFB7A9, dim: 0.82)),
        "green": (HomeTone(0xA8DCA0, dim: 0.8), HomeTone(0xD2F0CC, dim: 0.8)),
        "blue": (HomeTone(0x9FCBF2, dim: 0.8), HomeTone(0xCDE5FB, dim: 0.8)),
        "purple": (HomeTone(0xC9ADEC, dim: 0.8), HomeTone(0xE6D7FA, dim: 0.8)),
    ]

    private static func note(
        _ context: GraphicsContext,
        _ slip: Model.Slip,
        at point: CGPoint,
        turn: Double,
        scale: CGFloat,
        pin: Double,
        flap: Double,
        time: Double,
        isDark: Bool
    ) {
        let tones = papers[slip.colour] ?? yellowPaper
        let phase = HomePaper.chance(slip.seed, 4) * 6.28
        // The draught lifts the corner and lets it down again.
        let draught = max(0, HomePaper.breeze(time, phase, speed: 0.9))
        let curl = 11 + CGFloat(draught) * 12 + CGFloat(abs(flap)) * 16
        let swing = turn + HomePaper.breeze(time, phase + 2, speed: 0.8) * 0.018
        // It hangs from the pin, so it swings about the top.
        let body = context.homeAt(point.x, point.y, turn: swing, scale: scale)
        let paper = sheet(curl: curl)

        var shadow = body
        shadow.translateBy(x: 3 + CGFloat(draught) * 2, y: 4 + CGFloat(draught) * 2)
        shadow.fill(paper, with: .color(HomePaper.shadow))
        body.fill(paper, with: tones.0(isDark))
        body.fill(
            Path { p in
                p.move(to: CGPoint(x: 34 - curl, y: 59))
                p.addQuadCurve(to: CGPoint(x: 34, y: 59 - curl), control: CGPoint(x: 34 - curl * 0.35, y: 59 - curl * 0.35))
                p.addLine(to: CGPoint(x: 34 - curl * 0.95, y: 59 - curl * 0.95))
                p.closeSubpath()
            },
            with: tones.1(isDark)
        )

        var scrawl = body
        scrawl.opacity = body.opacity * 0.42
        var lines = Path()
        for row in 0..<3 {
            let y = 20 + CGFloat(row) * 10
            let length = 24 + CGFloat(HomePaper.chance(slip.seed, UInt32(10 + row))) * 24
            lines.move(to: CGPoint(x: -25, y: y))
            var at: CGFloat = -25
            var up = true
            while at < -25 + length - 1 {
                lines.addQuadCurve(to: CGPoint(x: at + 7, y: y), control: CGPoint(x: at + 3.5, y: y + (up ? -2.6 : 2.2)))
                at += 7
                up.toggle()
            }
        }
        scrawl.stroke(lines, with: HomePaper.ink(false), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

        if pin > 0 {
            let push = CGFloat(1 - HomePaper.settle(pin))
            body.homeShadow(3, 9, width: 9, height: 4)
            pinHead(body.homeAt(CGFloat(flap) * 3, 6 - push * 20 - CGFloat(abs(flap)) * 3, scale: 1 + push * 0.6), tone: slip.colour == "red" ? HomePaper.blue : HomePaper.red, isDark: isDark)
        }
    }

    private static func sheet(curl: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: -34, y: 0))
            p.addLine(to: CGPoint(x: 34, y: 0))
            p.addLine(to: CGPoint(x: 34, y: 59 - curl))
            p.addQuadCurve(to: CGPoint(x: 34 - curl, y: 59), control: CGPoint(x: 34 - curl * 0.35, y: 59 - curl * 0.35))
            p.addLine(to: CGPoint(x: -34, y: 59))
            p.closeSubpath()
        }
    }

    private static func pinHead(_ context: GraphicsContext, tone: HomeTone, isDark: Bool) {
        context.homeDot(0, 0, 5.5, tone(isDark))
        context.homeDot(-1.7, -1.7, 1.7, .color(HomePaper.glint))
    }

    // MARK: - Lights

    private static let wire = Path { p in
        p.move(to: CGPoint(x: 14, y: 8))
        for swag in 0..<3 {
            let x = 14 + CGFloat(swag) * 120.7
            p.addQuadCurve(to: CGPoint(x: x + 120.7, y: 8), control: CGPoint(x: x + 60.3, y: 30))
        }
    }

    /// Steady twinkle, or touched once, a chase along the string.
    private static func lights(_ context: GraphicsContext, chasing: Bool, pulse: Double, time: Double, isDark: Bool) {
        context.stroke(wire, with: HomePaper.greenShade(false), lineWidth: 1.6)
        let tones = [HomePaper.yellow, HomePaper.coral, HomePaper.sky]
        let head = Int(time * 9) % 4
        let flash = CGFloat(sin(pulse * .pi))
        for index in 0..<12 {
            // Four to a swag.
            let u = (CGFloat(index % 4) + 0.5) / 4
            let x = 14 + (CGFloat(index / 4) + u) * 120.7
            let y = 12 + 44 * u * (1 - u)
            let glow: Double = chasing
                ? ((index + 4 - head) % 4 == 0 ? 1.4 : 0)
                : 0.5 + 0.5 * HomePaper.breeze(time, Double(index) * 1.9, speed: 1.6)
            let tone = tones[index % 3]
            var halo = context
            halo.opacity = min((chasing ? 0.08 : isDark ? 0.16 : 0.22) + glow * (isDark ? 0.2 : 0.3), 0.85)
            halo.homeDot(x, y, 8 + flash * 5 + (chasing && glow > 0 ? 3 : 0), tone(false))
            context.fill(Path(CGRect(x: x - 1.6, y: y - 5.5, width: 3.2, height: 3)), with: HomePaper.greenShade(false))
            context.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3.5, width: 6, height: 7.5)), with: tone(false))
            context.homeDot(x - 1, y - 1.5, 1, .color(HomePaper.glint))
        }
    }
}
