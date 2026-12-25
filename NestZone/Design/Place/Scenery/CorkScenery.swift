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

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        // The frame's foot stays clear of the page's wave.
        context.translateBy(x: 0, y: -3)
        board(context, isDark: dark)

        let now = Array(moment.model.slips.prefix(Model.capacity))
        let before = moment.previous.isLoaded ? Array(moment.previous.slips.prefix(Model.capacity)) : now
        keepsakes(context, count: now.count, time: time, isDark: dark)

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
            var copy = context
            copy.opacity = alpha
            note(copy, slip, at: CGPoint(x: x, y: 27), turn: turn, scale: scale, pin: pin, time: time, isDark: dark)
        }

        for (index, slip) in before.enumerated() where !now.contains(where: { $0.seed == slip.seed }) {
            let fall = moment.progress(0.6)
            guard fall < 1 else { continue }
            var copy = context
            copy.opacity = 1 - fall * fall
            note(
                copy, slip,
                at: CGPoint(x: column(index, of: before.count) + CGFloat(fall) * 14, y: 27 + CGFloat(fall * fall) * 60),
                turn: fall * 0.9, scale: 1, pin: 0, time: time, isDark: dark
            )
        }

        lights(context, time: time, isDark: dark)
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
    private static func keepsakes(_ context: GraphicsContext, count: Int, time: Double, isDark: Bool) {
        guard count < 3 else { return }
        // A snapshot of the hills, taped at the top.
        let snap = context.homeAt(58, 55, turn: -0.09 + HomePaper.breeze(time, 0.5) * 0.015)
        snap.fill(Path(CGRect(x: -23, y: -21, width: 46, height: 48)), with: .color(HomePaper.shadow))
        snap.fill(Path(CGRect(x: -25, y: -24, width: 46, height: 48)), with: HomePaper.white(isDark))
        snap.fill(Path(CGRect(x: -21, y: -20, width: 38, height: 32)), with: HomePaper.sky(isDark))
        snap.fill(snapHill, with: HomePaper.green(isDark))
        snap.homeDot(7, -10, 5, HomePaper.yellow(isDark))
        var tape = snap.homeAt(-2, -24, turn: -0.12)
        tape.opacity = 0.75
        tape.fill(Path(CGRect(x: -13, y: -5, width: 26, height: 10)), with: HomePaper.pink(isDark))

        // A ticket stub on the far side.
        let ticket = context.homeAt(337, 60, turn: 0.13 + HomePaper.breeze(time, 2.5) * 0.02)
        ticket.fill(Path(roundedRect: CGRect(x: -20, y: -11, width: 44, height: 26), cornerRadius: 4), with: .color(HomePaper.shadow))
        ticket.fill(Path(roundedRect: CGRect(x: -22, y: -14, width: 44, height: 26), cornerRadius: 4), with: HomePaper.coral(isDark))
        for y in stride(from: -11.0, through: 7, by: 5) {
            ticket.fill(Path(CGRect(x: 8, y: y, width: 1.6, height: 2.6)), with: HomePaper.white(isDark))
        }
        ticket.fill(Path(CGRect(x: -16, y: -6, width: 18, height: 3)), with: HomePaper.white(isDark))
        ticket.fill(Path(CGRect(x: -16, y: 1, width: 12, height: 3)), with: HomePaper.white(isDark))
        pinHead(context.homeAt(337, 48), tone: HomePaper.green, isDark: isDark)

        if count == 0 {
            for (x, y, tone) in [(150.0, 42.0, HomePaper.red), (196, 64, HomePaper.blue), (244, 47, HomePaper.yellow)] {
                context.homeShadow(x + 4, y + 8, width: 9, height: 4)
                pinHead(context.homeAt(x, y), tone: tone, isDark: isDark)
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
        time: Double,
        isDark: Bool
    ) {
        let tones = papers[slip.colour] ?? yellowPaper
        let phase = HomePaper.chance(slip.seed, 4) * 6.28
        // The draught lifts the corner and lets it down again.
        let draught = max(0, HomePaper.breeze(time, phase, speed: 0.9))
        let curl = 11 + CGFloat(draught) * 12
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
            pinHead(body.homeAt(0, 6 - push * 20, scale: 1 + push * 0.6), tone: slip.colour == "red" ? HomePaper.blue : HomePaper.red, isDark: isDark)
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

    private static func lights(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.stroke(wire, with: HomePaper.greenShade(false), lineWidth: 1.6)
        let tones = [HomePaper.yellow, HomePaper.coral, HomePaper.sky]
        for index in 0..<12 {
            // Four to a swag.
            let u = (CGFloat(index % 4) + 0.5) / 4
            let x = 14 + (CGFloat(index / 4) + u) * 120.7
            let y = 12 + 44 * u * (1 - u)
            let glow = 0.5 + 0.5 * HomePaper.breeze(time, Double(index) * 1.9, speed: 1.6)
            let tone = tones[index % 3]
            var halo = context
            halo.opacity = (isDark ? 0.16 : 0.22) + glow * (isDark ? 0.2 : 0.24)
            halo.homeDot(x, y, 8, tone(false))
            context.fill(Path(CGRect(x: x - 1.6, y: y - 5.5, width: 3.2, height: 3)), with: HomePaper.greenShade(false))
            context.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3.5, width: 6, height: 7.5)), with: tone(false))
            context.homeDot(x - 1, y - 1.5, 1, .color(HomePaper.glint))
        }
    }
}
