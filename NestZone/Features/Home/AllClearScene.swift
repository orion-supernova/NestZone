import SwiftUI

/// What a day with nothing on it looks like: the cat asleep, the tea still
/// warm, nothing to do but poke things.
///
/// Every object answers a finger with its own small act: the window turns the
/// day to night, the plant swings, the cat wakes to look (or flicks its tail),
/// the mug hops and puffs, the yarn rolls off and back. It says nothing the
/// sentence above does not, so VoiceOver passes it by.
struct AllClearScene: View {
    @State private var pokes: [AllClearPaper.Thing: Double] = [:]
    @State private var counts: [AllClearPaper.Thing: Int] = [:]
    @State private var isNight = false
    @State private var felt = 0
    @State private var width: CGFloat = AllClearPaper.space.width

    var body: some View {
        AmbientCanvas(space: AllClearPaper.space) { [pokes, counts, isNight] context, time in
            AllClearPaper.draw(&context, time: time, isNight: isNight, pokes: pokes, counts: counts)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
        .background(PaperTone.mint.fill, in: .rect(cornerRadius: 28, style: .continuous))
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .contentShape(.rect(cornerRadius: 28))
        .onTapGesture { location in
            let scale = AllClearPaper.space.width / width
            let point = CGPoint(x: location.x * scale, y: location.y * scale)
            guard let thing = AllClearPaper.Thing.allCases.first(where: { $0.rect.contains(point) }) else { return }
            felt += 1
            counts[thing, default: 0] += 1
            pokes[thing] = Date.now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            if thing == .window { isNight.toggle() }
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: felt)
        .accessibilityHidden(true)
    }
}

private enum AllClearPaper {
    static let space = CGSize(width: 360, height: 150)

    enum Thing: CaseIterable, Hashable, Sendable {
        case cat, window, plant, mug, yarn

        var rect: CGRect {
            switch self {
            case .window: CGRect(x: 20, y: 14, width: 78, height: 70)
            case .plant: CGRect(x: 282, y: 0, width: 62, height: 78)
            case .cat: CGRect(x: 118, y: 56, width: 122, height: 80)
            case .mug: CGRect(x: 250, y: 86, width: 50, height: 52)
            case .yarn: CGRect(x: 50, y: 98, width: 50, height: 44)
            }
        }
    }

    static let ink = HomeTone(0x2A1730)
    static let cat = HomeTone(0xF28C28)
    static let catShade = HomeTone(0xD36F14)
    static let cream = HomeTone(0xFFF1D6)
    static let coral = HomeTone(0xE9836B)
    static let red = HomeTone(0xC93F29)
    static let leaf = HomeTone(0x2F7D5B)
    static let leafLight = HomeTone(0x4FA57A)
    static let sky = HomeTone(0x9DC4F2)
    static let night = HomeTone(0x2B3A6B)
    static let sun = HomeTone(0xF7D774)
    static let ground = HomeTone(0xE2CBA4)
    static let mug = HomeTone(0x2B4A9E)

    static let body = Path(ellipseIn: CGRect(x: -48, y: -25, width: 96, height: 50))
    static let head = Path(ellipseIn: CGRect(x: -23, y: -20, width: 46, height: 40))
    static let ear = Path { p in
        p.move(to: CGPoint(x: -9, y: 4))
        p.addQuadCurve(to: CGPoint(x: 0, y: -15), control: CGPoint(x: -7, y: -9))
        p.addQuadCurve(to: CGPoint(x: 9, y: 4), control: CGPoint(x: 8, y: -7))
        p.closeSubpath()
    }
    static let leafShape = Path { p in
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: 26), control: CGPoint(x: 13, y: 9))
        p.addQuadCurve(to: .zero, control: CGPoint(x: -13, y: 9))
    }
    static let heart = Path { p in
        p.move(to: CGPoint(x: 0, y: 6))
        p.addCurve(to: CGPoint(x: 0, y: -3), control1: CGPoint(x: -12, y: -2), control2: CGPoint(x: -5, y: -10))
        p.addCurve(to: CGPoint(x: 0, y: 6), control1: CGPoint(x: 5, y: -10), control2: CGPoint(x: 12, y: -2))
    }

    /// A swing that starts at a touch and dies away.
    static func wobble(_ age: Double, period: Double, lasting: Double) -> Double {
        guard age >= 0, age < lasting else { return 0 }
        let fade = 1 - age / lasting
        return sin(age / period * 2 * .pi) * fade * fade
    }

    static func draw(
        _ context: inout GraphicsContext,
        time: Double,
        isNight: Bool,
        pokes: [Thing: Double],
        counts: [Thing: Int]
    ) {
        /// Seconds since a touch; far past when still or never touched.
        func age(_ thing: Thing) -> Double {
            guard time > 0, let at = pokes[thing] else { return 99 }
            return max(time - at, 0)
        }

        context.fill(Path(CGRect(x: 0, y: 120, width: 360, height: 30)), with: ground(false))

        // The window.
        let frame = CGRect(x: 26, y: 18, width: 66, height: 60)
        context.fill(Path(roundedRect: frame.insetBy(dx: -5, dy: -5), cornerRadius: 12), with: cream(false))
        context.fill(Path(roundedRect: frame, cornerRadius: 8), with: isNight ? night(false) : sky(false))
        let rise = 1 - pow(1 - min(age(.window) / 0.7, 1), 3)
        var disc = context.homeAt(74, 38 + CGFloat(1 - rise) * 34)
        disc.clip(to: Path(CGRect(x: -48, y: -20 - CGFloat(1 - rise) * 34, width: 66, height: 60)))
        disc.homeDot(0, 0, 10, sun(false))
        if isNight {
            disc.homeDot(5, -4, 9, night(false))
            for (index, spot) in [CGPoint(x: -36, y: -10), CGPoint(x: -22, y: 12), CGPoint(x: -12, y: -14)].enumerated() {
                context.homeDot(
                    74 + spot.x, 38 + spot.y,
                    1.5 + CGFloat(max(0, sin(time * 1.3 + Double(index) * 2))),
                    cream(false)
                )
            }
        }
        context.fill(Path(CGRect(x: 58, y: 18, width: 3, height: 60)), with: cream(false))

        // The plant, hanging, never quite still.
        let swing = sin(time / 3.7 * 2 * .pi) * 0.045 + wobble(age(.plant), period: 0.9, lasting: 2.6) * 0.34
        let hang = context.homeAt(313, -4, turn: swing)
        var string = Path()
        string.move(to: .zero)
        string.addLine(to: CGPoint(x: 0, y: 36))
        hang.stroke(string, with: ink(false), lineWidth: 1.5)
        for index in 0..<5 {
            let side: Double = index.isMultiple(of: 2) ? -1 : 1
            let flutter = sin(time * 1.6 + Double(index)) * 0.08
            hang.homeAt(CGFloat(side) * CGFloat(6 + index * 2), 48, turn: -side * (0.35 + Double(index) * 0.17) + flutter)
                .fill(leafShape, with: index > 2 ? leafLight(false) : leaf(false))
        }
        hang.fill(Path(roundedRect: CGRect(x: -16, y: 34, width: 32, height: 22), cornerRadius: 9), with: coral(false))

        drawYarn(context, age: age(.yarn), count: counts[.yarn] ?? 0)
        drawCat(context, time: time, age: age(.cat), count: counts[.cat] ?? 0)
        drawMug(context, time: time, age: age(.mug))
    }

    private static func drawYarn(_ context: GraphicsContext, age: Double, count: Int) {
        let duration = 1.6
        let t = age < duration ? age / duration : 0
        let way: CGFloat = count.isMultiple(of: 2) ? 1 : -1
        let x = 74 + way * CGFloat(sin(t * .pi)) * 30
        var thread = Path()
        thread.move(to: CGPoint(x: x, y: 130))
        thread.addQuadCurve(to: CGPoint(x: 112, y: 131), control: CGPoint(x: (x + 112) / 2, y: 142))
        context.stroke(thread, with: red(false), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        context.homeShadow(x, 134, width: 30)
        let ball = context.homeAt(x, 119, turn: Double(way) * sin(t * .pi) * 30 / 14)
        ball.homeDot(0, 0, 14, red(false))
        for offset in [-6.0, 0, 6] as [CGFloat] {
            var line = Path()
            line.move(to: CGPoint(x: -12, y: offset))
            line.addQuadCurve(to: CGPoint(x: 12, y: offset), control: CGPoint(x: 0, y: offset - 9))
            ball.stroke(line, with: coral(false), lineWidth: 1.5)
        }
    }

    private static func drawCat(_ context: GraphicsContext, time: Double, age: Double, count: Int) {
        // Odd touches wake it, even ones only get the tail. Held still (Reduce
        // Motion) it stays awake until the next touch.
        let wakes = !count.isMultiple(of: 2) && (time == 0 || age < 2.2)
        let breath = CGFloat(sin(time / 3.4 * 2 * .pi)) * 0.035
        context.fill(Path(ellipseIn: CGRect(x: 118, y: 112, width: 124, height: 26)), with: mug(false))
        context.homeAt(188, 104, stretch: 1 + breath).fill(body, with: cat(false))
        for x in [182, 196, 210] as [CGFloat] {
            var stripe = Path()
            stripe.move(to: CGPoint(x: x, y: 82 - breath * 40))
            stripe.addQuadCurve(to: CGPoint(x: x + 8, y: 98), control: CGPoint(x: x + 9, y: 87))
            context.stroke(stripe, with: catShade(false), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        // The tail, curled round the front; now and then, and when asked, it flicks.
        let turn = time / 6.3
        let idle = turn - turn.rounded(.down)
        let flick = wobble(age, period: 0.5, lasting: 1.8) * 22 + (idle < 0.12 ? sin(idle / 0.12 * .pi) * 9 : 0)
        var tail = Path()
        tail.move(to: CGPoint(x: 232, y: 108))
        tail.addQuadCurve(to: CGPoint(x: 182, y: 126 - CGFloat(flick)), control: CGPoint(x: 232, y: 134))
        context.stroke(tail, with: catShade(false), style: StrokeStyle(lineWidth: 12, lineCap: .round))

        let lift: CGFloat = wakes ? -9 * CGFloat(min(age / 0.15, 1)) : 0
        let head = context.homeAt(152, 106 + lift)
        let twitch = wobble(age, period: 0.22, lasting: 0.8) * 0.35
        head.homeAt(-13, -15, turn: -0.3).fill(ear, with: cat(false))
        head.homeAt(13, -15, turn: 0.3 + twitch).fill(ear, with: cat(false))
        head.fill(Self.head, with: cat(false))
        head.fill(Path(ellipseIn: CGRect(x: -11, y: 2, width: 22, height: 14)), with: cream(false))
        head.homeDot(0, 6, 2.2, red(false))
        for x in [-9, 9] as [CGFloat] {
            if wakes {
                head.homeDot(x, -2, 3.2, ink(false))
                head.homeDot(x + 1, -3, 1, cream(false))
            } else {
                var shut = Path()
                shut.move(to: CGPoint(x: x - 4, y: -2))
                shut.addQuadCurve(to: CGPoint(x: x + 4, y: -2), control: CGPoint(x: x, y: 2))
                head.stroke(shut, with: ink(false), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }

        if wakes {
            var love = context.homeAt(132, 70 - CGFloat(age) * 12, scale: min(CGFloat(age) * 4, 1))
            love.opacity = max(0, 1 - age / 2.2)
            love.fill(heart, with: red(false))
        } else if time > 0 {
            for index in 0..<3 {
                let turn = time / 4.2 + Double(index) / 3
                let up = turn - turn.rounded(.down)
                var z = context
                z.opacity = sin(up * .pi) * 0.8
                z.draw(
                    Text(verbatim: "z").font(.system(size: 10 + CGFloat(up) * 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary),
                    at: CGPoint(x: 134 - CGFloat(up) * 16 + CGFloat(sin(up * 6)) * 4, y: 80 - CGFloat(up) * 48)
                )
            }
        }
    }

    private static func drawMug(_ context: GraphicsContext, time: Double, age: Double) {
        let hop = CGFloat(abs(wobble(age, period: 0.55, lasting: 1.1))) * -16
        context.homeShadow(272, 134, width: 34)
        let cup = context.homeAt(272, 116 + hop, turn: wobble(age, period: 0.4, lasting: 1) * 0.12)
        cup.stroke(Path(ellipseIn: CGRect(x: 10, y: -6, width: 15, height: 17)), with: mug(false), lineWidth: 4)
        cup.fill(Path(roundedRect: CGRect(x: -15, y: -12, width: 30, height: 29), cornerRadius: 9), with: mug(false))
        cup.fill(Path(CGRect(x: -15, y: -2, width: 30, height: 5)), with: cream(false))
        context.homeSteam(272, 100 + hop, time: time, rise: age < 1.6 ? 40 : 22, spread: age < 1.6 ? 13 : 7, isDark: false)
    }
}
