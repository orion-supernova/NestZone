import SwiftUI

/// Calendar: today's sky as a line of time over paper hills.
///
/// Left to right is the day, so the sun (or tonight's moon, in its real phase)
/// stands where the hour is, and each of today's events stands on the hills at
/// its own time: a flag, lowered once it is over, or a kite when it lasts the
/// whole day. The top stays the field's own colour, so words above keep their
/// contrast.
///
/// A finger sweeping across takes the sun or moon through the day with it and
/// the sky follows; letting go puts it back at now. The sun or moon tapped
/// shows the month's moons, the house's window lights, the cloud pours, the
/// trees give up a bird, the flags wave and the sky lets a star fall.
enum SkyScenery: SceneryPainter {
    struct Event: Equatable, Sendable {
        var id: Int
        /// Minutes past midnight.
        var minute: Int
        var isAllDay: Bool
        var isPast: Bool
    }

    struct Model: Equatable, Sendable {
        /// Minutes past midnight, rounded so the model rarely changes.
        var minute: Int
        /// The moon's age as a share of its cycle, in hundredths: 0 new, 50 full.
        var moonPhase: Int
        /// In the order they start; six are drawn.
        var events: [Event]

        init(minute: Int, moonPhase: Int, events: [Event]) {
            self.minute = minute
            self.moonPhase = moonPhase
            self.events = events
        }

        init(now: Date, calendar: Calendar, events: [Event]) {
            let parts = calendar.dateComponents([.hour, .minute], from: now)
            let minute = (parts.hour ?? 12) * 60 + (parts.minute ?? 0)
            self.minute = minute / 10 * 10
            self.moonPhase = SkyScenery.moonPhase(on: now)
            self.events = events
        }
    }

    static var height: CGFloat { 104 }

    /// The mean synodic month counted from the new moon of 6 January 2000.
    /// Within a few hours of the true phase, which is finer than the picture.
    static func moonPhase(on date: Date) -> Int {
        let newMoon = 947_182_440.0
        let cycle = 29.530588853 * 86_400
        let age = EveningPaper.fraction((date.timeIntervalSince1970 - newMoon) / cycle)
        return Int((age * 100).rounded()) % 100
    }

    private static let sunrise = 7.0
    private static let sunset = 19.0

    static func x(minute: Int) -> Double {
        // Six in the morning to midnight gets most of the width; the small
        // hours are squeezed in at the left, where little happens.
        let hour = Double(minute) / 60
        if hour < 6 { return 14 + hour / 6 * 26 }
        return 40 + (hour - 6) / 18 * 330
    }

    /// The hour a place across the picture stands for: `x(minute:)` backwards.
    static func minute(atX x: Double) -> Int {
        let hour = x < 40 ? max(x - 14, 0) / 26 * 6 : 6 + (x - 40) / 330 * 18
        return min(max(Int(hour * 60), 0), 1439)
    }

    private enum Spot {
        static let body = 1, house = 2, leftTree = 3, rightTree = 4, cloud = 5, sky = 6, flag = 100
    }

    private static func bodyHeight(glide: Double) -> Double {
        let hour = glide / 60
        let isNight = hour < sunrise - 0.4 || hour > sunset + 0.4
        let through = isNight
            ? EveningPaper.fraction((hour - sunset) / (24 - sunset + sunrise))
            : (hour - sunrise) / (sunset - sunrise)
        return 58 - sin(min(max(through, 0), 1) * .pi) * 36
    }

    static func spots(_ model: Model) -> [ScenerySpot] {
        let at = min(max(x(minute: model.minute), 22), 368)
        var list = [
            ScenerySpot(
                Spot.body, CGRect(x: at - 18, y: bodyHeight(glide: Double(model.minute)) - 18, width: 36, height: 36), .toggle
            )
        ]
        list += poles(model.events).enumerated().map { index, spot in
            ScenerySpot(Spot.flag + index, CGRect(x: spot.x - 4, y: ridge(spot.x) - 30, width: 22, height: 34))
        }
        list += [
            ScenerySpot(Spot.house, CGRect(x: 322, y: 54, width: 28, height: 26), .toggle),
            ScenerySpot(Spot.leftTree, CGRect(x: 52, y: 48, width: 38, height: 32)),
            ScenerySpot(Spot.rightTree, CGRect(x: 302, y: 50, width: 22, height: 28)),
            ScenerySpot(Spot.cloud, CGRect(x: 138, y: 18, width: 56, height: 30)),
            ScenerySpot(Spot.sky, CGRect(x: 0, y: 0, width: 390, height: 46)),
        ]
        return list
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        // Where the finger is, is what time it is.
        let held = moment.finger.map { minute(atX: Double($0.x)) }
        let minute = held ?? moment.model.minute
        let hour = Double(minute) / 60
        let isNight = hour < sunrise - 0.4 || hour > sunset + 0.4

        wash(context, hour: hour, isDark: dark)
        if isNight { stars(context, time: time) }
        // Nothing may pass in front of the moon: it would read as another phase.
        if isNight {
            clouds(context, time: time, isDark: dark, isNight: true)
            rainCloud(context, moment: moment, isNight: true)
        }
        body(context, moment: moment, held: held, isNight: isNight)
        if !isNight {
            clouds(context, time: time, isDark: dark, isNight: false)
            rainCloud(context, moment: moment, isNight: false)
        }
        shootingStar(context, moment: moment, isNight: isNight)
        moons(context, moment: moment)

        context.fill(farHill, with: .color(EveningPaper.green(dark)))
        context.fill(farHillShade, with: .color(EveningPaper.greenShade(dark).opacity(0.55)))
        let shakeLeft = moment.wobble(Spot.leftTree, period: 0.28, lasting: 1.1)
        let shakeRight = moment.wobble(Spot.rightTree, period: 0.28, lasting: 1.1)
        tree(context, x: 66, y: 75, scale: 0.9, time: time, shake: shakeLeft, isDark: dark)
        tree(context, x: 80, y: 78, scale: 0.65, time: time + 3, shake: -shakeLeft, isDark: dark)
        tree(context, x: 318, y: 74, scale: 0.75, time: time + 7, shake: shakeRight, isDark: dark)
        bird(context, from: CGPoint(x: 68, y: 56), age: moment.touched(Spot.leftTree), isDark: dark)
        bird(context, from: CGPoint(x: 318, y: 58), age: moment.touched(Spot.rightTree), isDark: dark)
        let windowLit = (isNight || hour > 17 || hour < 8) != moment.isOn(Spot.house)
        house(context, x: 336, y: 77, isDark: dark, isLit: windowLit)
        smoke(context, moment: moment)

        kites(context, moment: moment)
        context.fill(nearHill, with: .color(EveningPaper.coral(dark)))
        context.fill(nearHillLight, with: .color(EveningPaper.blush(dark).opacity(0.5)))
        flags(context, moment: moment)
    }

    // MARK: - Sky

    private static let dawn = Gradient(colors: [Color.orange.opacity(0), Color(.sRGB, red: 0.97, green: 0.66, blue: 0.48).opacity(0.62)])
    private static let noon = Gradient(colors: [Color.mint.opacity(0), Color(.sRGB, red: 0.62, green: 0.86, blue: 0.76).opacity(0.34)])
    private static let dusk = Gradient(colors: [Color.pink.opacity(0), Color(.sRGB, red: 0.95, green: 0.48, blue: 0.44).opacity(0.72)])
    private static let night = Gradient(colors: [Color.blue.opacity(0), Color(.sRGB, red: 0.05, green: 0.08, blue: 0.22).opacity(0.62)])

    private static let fixedMoons: [Double] = [0.12, 0.25, 0.5, 0.75, 0.88]

    /// The month's moons in a row, tonight's ringed: the sun or moon tapped.
    private static func moons(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        guard moment.isOn(Spot.body) else { return }
        let tonight = Double(moment.model.moonPhase) / 100
        let nearest = fixedMoons.indices.min { abs(fixedMoons[$0] - tonight) < abs(fixedMoons[$1] - tonight) }
        for (index, phase) in fixedMoons.enumerated() {
            let landed = EveningPaper.pop(moment.played(Spot.body, 0.45, delay: Double(index) * 0.07))
            guard landed > 0.01 else { continue }
            var c = context
            c.translateBy(x: 75 + Double(index) * 60, y: 22 + EveningPaper.drift(moment.time, period: 5, phase: Double(index)) * 1.5)
            c.scaleBy(x: landed, y: landed)
            c.fill(disc, with: .color(.black.opacity(0.28)))
            c.fill(litMoon(phase: phase, radius: 13), with: .color(EveningPaper.yellow(moment.isDark)))
            if index == nearest {
                c.stroke(Path(ellipseIn: CGRect(x: -17, y: -17, width: 34, height: 34)), with: .color(.white.opacity(0.85)), lineWidth: 1.5)
            }
        }
    }

    private static func shootingStar(_ context: GraphicsContext, moment: SceneryMoment<Model>, isNight: Bool) {
        let age = moment.touched(Spot.sky)
        guard age < 1.1 else { return }
        let count = UInt32(truncatingIfNeeded: moment.touchCount(Spot.sky))
        let startX = 40 + HomePaper.chance(count, 3) * 220
        let t = age / 1.1
        let x = startX + t * 130
        let y = 6 + HomePaper.chance(count, 7) * 12 + t * 34
        var c = context
        c.opacity = sin(t * .pi)
        if isNight {
            var tail = Path()
            tail.move(to: CGPoint(x: x, y: y))
            tail.addLine(to: CGPoint(x: x - 34, y: y - 9))
            c.stroke(tail, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            c.translateBy(x: x, y: y)
            c.scaleBy(x: 1.6, y: 1.6)
            c.fill(sparkle, with: .color(.white))
        } else {
            // By day, three birds cross instead.
            for index in 0..<3 {
                let dx = x - Double(index) * 16
                let dy = y + Double(index % 2) * 7
                let flap = sin(age * 18 + Double(index)) * 4
                var wings = Path()
                wings.move(to: CGPoint(x: dx - 7, y: dy - flap))
                wings.addQuadCurve(to: CGPoint(x: dx, y: dy), control: CGPoint(x: dx - 3, y: dy - 3))
                wings.addQuadCurve(to: CGPoint(x: dx + 7, y: dy - flap), control: CGPoint(x: dx + 3, y: dy - 3))
                c.stroke(wings, with: .color(EveningPaper.cream(moment.isDark)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
    }

    /// A cloud that stays put over the hills, and pours when touched.
    private static func rainCloud(_ context: GraphicsContext, moment: SceneryMoment<Model>, isNight: Bool) {
        let isDark = moment.isDark
        let age = moment.touched(Spot.cloud)
        let x = 166 + EveningPaper.drift(moment.time, period: 13) * 7
        let squash = moment.wobble(Spot.cloud, period: 0.35, lasting: 0.9) * 0.16
        if age < 2.6 {
            for index in 0..<14 {
                let i = Double(index)
                let t = EveningPaper.fraction(age * 1.6 + i * 0.618)
                var drop = Path()
                let dx = x - 24 + EveningPaper.fraction(i * 0.755) * 48
                let dy = 38 + t * 40
                drop.move(to: CGPoint(x: dx, y: dy))
                drop.addLine(to: CGPoint(x: dx - 1.5, y: dy + 5))
                var c = context
                c.opacity = min(1, (2.6 - age) * 2) * (1 - t * 0.5)
                c.stroke(drop, with: .color(EveningPaper.blueLight(isDark)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        var c = context
        c.translateBy(x: x, y: 32)
        c.scaleBy(x: 0.72 * (1 + squash), y: 0.72 * (1 - squash))
        c.opacity = isNight ? 0.32 : (isDark ? 0.45 : 1)
        c.fill(cloud, with: .color(age < 2.6 ? EveningPaper.blueLight(isDark) : EveningPaper.cream(isDark)))
    }

    private static func bird(_ context: GraphicsContext, from start: CGPoint, age: Double, isDark: Bool) {
        guard age < 1.5 else { return }
        let t = age / 1.5
        let x = start.x + t * 70
        let y = start.y - sin(t * .pi * 0.7) * 34
        let flap = sin(age * 22) * 5
        var c = context
        c.opacity = min(1, (1 - t) * 3)
        c.fill(Path(ellipseIn: CGRect(x: x - 4.5, y: y - 3, width: 9, height: 6)), with: .color(EveningPaper.coral(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: x + 2, y: y - 5, width: 6, height: 5)), with: .color(EveningPaper.coral(isDark)))
        var wing = Path()
        wing.move(to: CGPoint(x: x - 3, y: y - 1))
        wing.addLine(to: CGPoint(x: x - 1, y: y - 4 - flap))
        wing.addLine(to: CGPoint(x: x + 3, y: y - 1))
        c.fill(wing, with: .color(EveningPaper.cream(isDark)))
    }

    private static func smoke(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let age = moment.touched(Spot.house)
        guard age < 2 else { return }
        for index in 0..<4 {
            let t = age * 0.9 - Double(index) * 0.2
            guard t > 0, t < 1 else { continue }
            let size = 4 + t * 8
            var c = context
            c.opacity = (1 - t) * 0.7
            c.fill(
                Path(ellipseIn: CGRect(x: 342 + t * 14 - size / 2, y: 58 - t * 26 - size / 2, width: size, height: size)),
                with: .color(.white)
            )
        }
    }

    private static func wash(_ context: GraphicsContext, hour: Double, isDark: Bool) {
        let gradient: Gradient = switch hour {
        case 5.5..<9: dawn
        case 9..<16.5: noon
        case 16.5..<20: dusk
        default: night
        }
        var c = context
        c.opacity = isDark ? 0.6 : 1
        c.fill(
            Path(CGRect(x: 0, y: 8, width: 390, height: 96)),
            with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 8), endPoint: CGPoint(x: 0, y: 84))
        )
    }

    private static let starSpots: [(x: Double, y: Double, r: Double)] = [
        (18, 16, 1.3), (47, 38, 0.9), (73, 11, 1.0), (104, 29, 1.5), (132, 49, 0.8),
        (158, 14, 1.1), (187, 36, 0.9), (214, 9, 1.4), (243, 27, 1.0), (262, 52, 0.8),
        (291, 15, 0.9), (322, 41, 1.3), (351, 20, 1.0), (377, 47, 0.9),
    ]
    private static let sparkle = Path { p in
        p.move(to: CGPoint(x: 0, y: -4))
        p.addQuadCurve(to: CGPoint(x: 4, y: 0), control: CGPoint(x: 0.6, y: -0.6))
        p.addQuadCurve(to: CGPoint(x: 0, y: 4), control: CGPoint(x: 0.6, y: 0.6))
        p.addQuadCurve(to: CGPoint(x: -4, y: 0), control: CGPoint(x: -0.6, y: 0.6))
        p.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: -0.6, y: -0.6))
    }

    private static func stars(_ context: GraphicsContext, time: Double) {
        for (index, star) in starSpots.enumerated() {
            let twinkle = EveningPaper.drift(time, period: 2.6 + Double(index % 5) * 0.7, phase: Double(index) * 1.9)
            var c = context
            c.opacity = 0.55 + 0.45 * twinkle
            c.translateBy(x: star.x, y: star.y)
            c.scaleBy(x: star.r * (0.62 + 0.12 * twinkle), y: star.r * (0.62 + 0.12 * twinkle))
            c.fill(sparkle, with: .color(.white))
        }
    }

    /// The sun by day on its arc, tonight's moon after it.
    private static func body(_ context: GraphicsContext, moment: SceneryMoment<Model>, held: Int?, isNight: Bool) {
        let dark = moment.isDark
        // Glides there from where it was when the hour moved on; in a hand it
        // goes where the hand goes.
        let from = Double(held ?? moment.previous.minute)
        let to = Double(held ?? moment.model.minute)
        let glide = from + (to - from) * EveningPaper.ease(moment.progress(1.4))
        let hour = glide / 60
        let x = min(max(x(minute: Int(glide)), 22), 368)
        let y = bodyHeight(glide: glide) + EveningPaper.drift(moment.time, period: 11) * 0.8
        var c = context
        c.translateBy(x: x, y: y)
        let squash = moment.wobble(Spot.body, period: 0.35, lasting: 0.8) * 0.2
        let grown = held == nil ? 1.0 : 1.18
        c.scaleBy(x: grown * (1 + squash), y: grown * (1 - squash))

        if isNight {
            moon(c, phase: Double(moment.model.moonPhase) / 100, isDark: dark, time: moment.time)
        } else {
            let low = hour < 9 || hour > 16.5
            let breathe = EveningPaper.drift(moment.time, period: 6)
            var rays = c
            rays.rotate(by: .degrees(moment.time * 2.5))
            rays.opacity = 0.55
            rays.fill(sunRays, with: .color(low ? EveningPaper.coral(dark) : EveningPaper.yellow(dark)))
            c.fill(Path(ellipseIn: CGRect(x: -19 - breathe, y: -19 - breathe, width: 38 + breathe * 2, height: 38 + breathe * 2)),
                   with: .color(EveningPaper.yellow(dark).opacity(0.2)))
            c.fill(disc, with: .color(low ? EveningPaper.coral(dark) : EveningPaper.yellowShade(dark)))
            c.fill(discLit, with: .color(EveningPaper.yellow(dark)))
        }
    }

    private static let disc = Path(ellipseIn: CGRect(x: -13, y: -13, width: 26, height: 26))
    private static let discLit = Path(ellipseIn: CGRect(x: -12.4, y: -12.6, width: 22, height: 22))
    private static let sunRays = Path { p in
        for index in 0..<10 {
            let a = Double(index) / 10 * 2 * .pi
            let w = 0.13
            p.move(to: CGPoint(x: cos(a - w) * 17, y: sin(a - w) * 17))
            p.addLine(to: CGPoint(x: cos(a) * (index.isMultiple(of: 2) ? 25 : 22), y: sin(a) * (index.isMultiple(of: 2) ? 25 : 22)))
            p.addLine(to: CGPoint(x: cos(a + w) * 17, y: sin(a + w) * 17))
            p.closeSubpath()
        }
    }

    /// The lit part of a disc of radius `r`, waxing on the right (as seen from
    /// the northern half of the world).
    static func litMoon(phase: Double, radius r: Double) -> Path {
        let waxing = phase < 0.5
        let side: Double = waxing ? 1 : -1
        // The terminator is half an ellipse: its width runs from the lit edge
        // (new) through flat (quarter) to the far edge (full).
        let squeeze = cos(phase * 2 * .pi) * side
        let k = 0.5523
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -r))
        p.addCurve(to: CGPoint(x: side * r, y: 0), control1: CGPoint(x: side * r * k, y: -r), control2: CGPoint(x: side * r, y: -r * k))
        p.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: side * r, y: r * k), control2: CGPoint(x: side * r * k, y: r))
        let w = squeeze * r
        p.addCurve(to: CGPoint(x: w, y: 0), control1: CGPoint(x: w * k, y: r), control2: CGPoint(x: w, y: r * k))
        p.addCurve(to: CGPoint(x: 0, y: -r), control1: CGPoint(x: w, y: -r * k), control2: CGPoint(x: w * k, y: -r))
        p.closeSubpath()
        return p
    }

    private static func moon(_ context: GraphicsContext, phase: Double, isDark: Bool, time: Double) {
        let full = 1 - abs(phase - 0.5) * 2
        let glow = 20 + EveningPaper.drift(time, period: 7)
        context.fill(Path(ellipseIn: CGRect(x: -glow, y: -glow, width: glow * 2, height: glow * 2)),
                     with: .color(EveningPaper.cream(isDark).opacity(0.05 + 0.1 * full)))
        // The dark of the moon is still faintly there.
        context.fill(disc, with: .color(.white.opacity(0.13)))
        context.fill(litMoon(phase: phase, radius: 13), with: .color(EveningPaper.yellow(isDark)))
        var craters = context
        craters.clip(to: litMoon(phase: phase, radius: 13))
        craters.fill(craterSpots, with: .color(EveningPaper.yellowShade(isDark).opacity(0.55)))
    }

    private static let craterSpots = Path { p in
        p.addEllipse(in: CGRect(x: -6, y: -7, width: 7, height: 7))
        p.addEllipse(in: CGRect(x: 3, y: 1, width: 5, height: 5))
        p.addEllipse(in: CGRect(x: -5, y: 5, width: 3.4, height: 3.4))
    }

    private static let cloud = Path { p in
        p.addRoundedRect(in: CGRect(x: -27, y: -7, width: 54, height: 13), cornerSize: CGSize(width: 6.5, height: 6.5))
        p.addEllipse(in: CGRect(x: -18, y: -15, width: 22, height: 20))
        p.addEllipse(in: CGRect(x: -3, y: -11, width: 18, height: 16))
    }

    private static func clouds(_ context: GraphicsContext, time: Double, isDark: Bool, isNight: Bool) {
        let list: [(start: Double, y: Double, scale: Double, speed: Double)] = [
            (64, 30, 0.82, 2.6), (232, 18, 0.55, 1.5), (318, 46, 0.68, 3.4),
        ]
        for (index, item) in list.enumerated() {
            let x = EveningPaper.fraction((item.start + time * item.speed + 60) / 510) * 510 - 60
            var c = context
            c.opacity = isNight ? 0.14 : (isDark ? 0.34 : 1)
            c.translateBy(x: x, y: item.y + EveningPaper.drift(time, period: 9, phase: Double(index) * 2) * 1.4)
            c.scaleBy(x: item.scale, y: item.scale)
            var under = c
            under.translateBy(x: 1.5, y: 3)
            under.opacity *= 0.5
            under.fill(cloud, with: .color(EveningPaper.blush(isDark)))
            c.fill(cloud, with: .color(EveningPaper.cream(isDark)))
        }
    }

    // MARK: - Land

    private static let farHill = Path { p in
        p.move(to: CGPoint(x: 0, y: 74))
        p.addCurve(to: CGPoint(x: 150, y: 72), control1: CGPoint(x: 42, y: 58), control2: CGPoint(x: 98, y: 62))
        p.addCurve(to: CGPoint(x: 290, y: 76), control1: CGPoint(x: 192, y: 81), control2: CGPoint(x: 238, y: 86))
        p.addCurve(to: CGPoint(x: 390, y: 70), control1: CGPoint(x: 328, y: 68), control2: CGPoint(x: 362, y: 62))
        p.addLine(to: CGPoint(x: 390, y: 104))
        p.addLine(to: CGPoint(x: 0, y: 104))
        p.closeSubpath()
    }
    private static let farHillShade = Path { p in
        p.move(to: CGPoint(x: 92, y: 66))
        p.addCurve(to: CGPoint(x: 210, y: 82), control1: CGPoint(x: 132, y: 68), control2: CGPoint(x: 160, y: 80))
        p.addQuadCurve(to: CGPoint(x: 92, y: 66), control: CGPoint(x: 150, y: 86))
    }
    private static let nearHill = Path { p in
        p.move(to: CGPoint(x: 0, y: 86))
        p.addCurve(to: CGPoint(x: 196, y: 85), control1: CGPoint(x: 56, y: 76), control2: CGPoint(x: 126, y: 79))
        p.addCurve(to: CGPoint(x: 390, y: 83), control1: CGPoint(x: 266, y: 91), control2: CGPoint(x: 320, y: 78))
        p.addLine(to: CGPoint(x: 390, y: 104))
        p.addLine(to: CGPoint(x: 0, y: 104))
        p.closeSubpath()
    }
    private static let nearHillLight = Path { p in
        p.move(to: CGPoint(x: 0, y: 86))
        p.addCurve(to: CGPoint(x: 196, y: 85), control1: CGPoint(x: 56, y: 76), control2: CGPoint(x: 126, y: 79))
        p.addCurve(to: CGPoint(x: 0, y: 92), control1: CGPoint(x: 126, y: 83), control2: CGPoint(x: 56, y: 82))
        p.closeSubpath()
    }

    /// Where the near ridge stands under a given x, close enough for a pole.
    private static func ridge(_ x: Double) -> Double {
        if x < 196 {
            let t = x / 196
            return 86 - sin(t * .pi) * 6 - t
        }
        let t = (x - 196) / 194
        return 85 - 2 * t + sin(t * 2 * .pi) * 3.2
    }

    private static let crown = Path(ellipseIn: CGRect(x: -9, y: -24, width: 18, height: 20))
    private static let crownLit = Path(ellipseIn: CGRect(x: -8, y: -23, width: 12, height: 13))
    private static let trunk = Path(CGRect(x: -1.2, y: -8, width: 2.4, height: 9))

    private static func tree(
        _ context: GraphicsContext, x: Double, y: Double, scale: Double, time: Double, shake: Double, isDark: Bool
    ) {
        var c = context
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        c.fill(trunk, with: .color(EveningPaper.ink(isDark).opacity(0.6)))
        c.rotate(by: .degrees(EveningPaper.drift(time, period: 6.5) * 2 + shake * 13))
        c.fill(crown, with: .color(EveningPaper.greenShade(isDark)))
        c.fill(crownLit, with: .color(EveningPaper.greenLight(isDark).opacity(0.75)))
    }

    private static let walls = Path(CGRect(x: -9, y: -11, width: 18, height: 13))
    private static let roof = Path { p in
        p.move(to: CGPoint(x: -12, y: -10))
        p.addLine(to: CGPoint(x: 0, y: -20))
        p.addLine(to: CGPoint(x: 12, y: -10))
        p.closeSubpath()
    }
    private static let window = Path(CGRect(x: -3, y: -8, width: 6, height: 6))

    private static func house(_ context: GraphicsContext, x: Double, y: Double, isDark: Bool, isLit: Bool) {
        var c = context
        c.translateBy(x: x, y: y)
        c.fill(walls, with: .color(EveningPaper.cream(isDark)))
        c.fill(roof, with: .color(EveningPaper.red(isDark)))
        if isLit {
            c.fill(Path(ellipseIn: CGRect(x: -9, y: -14, width: 18, height: 18)), with: .color(EveningPaper.yellow(false).opacity(0.22)))
        }
        c.fill(window, with: .color(isLit ? EveningPaper.yellow(false) : EveningPaper.blueShade(isDark)))
    }

    // MARK: - Events

    private static let flagTones: [EveningTone] = [EveningPaper.yellow, EveningPaper.cream, EveningPaper.blueLight, EveningPaper.red]

    private static func tone(_ id: Int) -> EveningTone {
        flagTones[Int(UInt(bitPattern: id) % UInt(flagTones.count))]
    }

    /// Where each timed event's pole stands: at its hour, nudged right when the
    /// one before is too close.
    private static func poles(_ events: [Event]) -> [(event: Event, x: Double)] {
        var last = -100.0
        var poles: [(Event, Double)] = []
        for event in events.prefix(6) where !event.isAllDay {
            let x = min(max(x(minute: event.minute), last + 19), 370)
            poles.append((event, x))
            last = x
        }
        return poles
    }

    private static func flags(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        for (index, spot) in poles(moment.model.events).enumerated() {
            let event = spot.event
            let before = moment.previous.events.first { $0.id == event.id }
            let planted = before == nil ? EveningPaper.pop(moment.progress(0.9, delay: Double(index) * 0.08)) : 1
            // Lowered to half-mast over a second once it is over.
            let wasPast = before?.isPast ?? event.isPast
            let lowered = (wasPast ? 1.0 : 0) + ((event.isPast ? 1.0 : 0) - (wasPast ? 1.0 : 0)) * EveningPaper.ease(moment.progress(1))
            let foot = ridge(spot.x) + 5
            let tall = 33.0 - Double(index % 2) * 4

            EveningPaper.shadow(context, x: spot.x + 2, y: foot, width: 13)
            // A touched flag whips and hops.
            let whip = moment.wobble(Spot.flag + index, period: 0.4, lasting: 1.3)
            var c = context
            c.translateBy(x: spot.x, y: foot - abs(whip) * 5)
            c.rotate(by: .degrees(whip * 12))
            c.scaleBy(x: 1, y: max(planted, 0.001))
            c.rotate(by: .degrees(EveningPaper.drift(time, period: 4.6, phase: Double(index)) * 1.2))
            c.fill(Path(CGRect(x: -1, y: -tall, width: 2, height: tall)), with: .color(EveningPaper.cream(dark)))
            c.fill(Path(ellipseIn: CGRect(x: -2.2, y: -tall - 3, width: 4.4, height: 4.4)), with: .color(EveningPaper.yellow(dark)))

            // The cloth ripples from the pole outwards; a finished one hangs.
            let top = -tall + 1 + lowered * 12
            let breeze = 1 - lowered * 0.8
            let a = EveningPaper.drift(time, period: 1.5, phase: Double(index) * 2.1) * 2.6 * breeze
                + moment.wobble(Spot.flag + index, period: 0.22, lasting: 1.3) * 5
            let b = EveningPaper.drift(time, period: 1.5, phase: Double(index) * 2.1 - 1.4) * 3 * breeze
            let droop = lowered * 5
            var cloth = Path()
            cloth.move(to: CGPoint(x: 1, y: top))
            cloth.addQuadCurve(to: CGPoint(x: 19, y: top + 6 + b + droop), control: CGPoint(x: 9, y: top - 1 + a))
            cloth.addQuadCurve(to: CGPoint(x: 1, y: top + 13), control: CGPoint(x: 9, y: top + 11 + a + droop * 0.5))
            cloth.closeSubpath()
            var flag = c
            flag.opacity = 1 - lowered * 0.3
            flag.fill(cloth, with: .color(tone(event.id)(dark)))
            var fold = Path()
            fold.move(to: CGPoint(x: 1, y: top + 6.5))
            fold.addQuadCurve(to: CGPoint(x: 19, y: top + 6 + b + droop), control: CGPoint(x: 9, y: top + 5 + a))
            fold.addQuadCurve(to: CGPoint(x: 1, y: top + 13), control: CGPoint(x: 9, y: top + 11 + a + droop * 0.5))
            fold.closeSubpath()
            flag.fill(fold, with: .color(.black.opacity(0.12)))
        }
    }

    private static let kite = Path { p in
        p.move(to: CGPoint(x: 0, y: -12))
        p.addLine(to: CGPoint(x: 9, y: 0))
        p.addLine(to: CGPoint(x: 0, y: 12))
        p.addLine(to: CGPoint(x: -9, y: 0))
        p.closeSubpath()
    }
    private static let kiteShade = Path { p in
        p.move(to: CGPoint(x: 0, y: -12))
        p.addLine(to: CGPoint(x: 9, y: 0))
        p.addLine(to: CGPoint(x: 0, y: 12))
        p.closeSubpath()
    }

    private static func kites(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let all = moment.model.events.prefix(6).filter(\.isAllDay)
        for (index, event) in all.enumerated() {
            let isNew = !moment.previous.events.contains { $0.id == event.id }
            let rise = isNew ? EveningPaper.pop(moment.progress(1.1)) : 1
            let home = 108.0 + Double(index) * 46
            let x = home + EveningPaper.drift(time, period: 7, phase: Double(index) * 2) * 7
            let y = 34 + Double(index % 2) * 10 + EveningPaper.drift(time, period: 4.1, phase: Double(index)) * 3 + (1 - rise) * 60
            var string = Path()
            string.move(to: CGPoint(x: home - 16, y: 86))
            string.addQuadCurve(to: CGPoint(x: x, y: y + 11), control: CGPoint(x: x - 2, y: 70))
            context.stroke(string, with: .color(.white.opacity(0.4)), lineWidth: 0.8)
            // Bows down the tail.
            var tail = Path()
            tail.move(to: CGPoint(x: x, y: y + 12))
            let w = EveningPaper.drift(time, period: 1.9, phase: Double(index)) * 5
            tail.addCurve(to: CGPoint(x: x + 17, y: y + 26), control1: CGPoint(x: x + 2 + w, y: y + 22), control2: CGPoint(x: x + 8 - w, y: y + 18))
            context.stroke(tail, with: .color(EveningPaper.cream(dark).opacity(0.8)), lineWidth: 1)
            for (t, size) in [(0.55, 2.6), (1.0, 2.2)] {
                context.fill(
                    Path(ellipseIn: CGRect(x: x + 17 * t - size + (1 - t) * w, y: y + 12 + 14 * t - size, width: size * 2, height: size * 1.4)),
                    with: .color(tone(event.id &+ 1)(dark))
                )
            }
            var c = context
            c.translateBy(x: x, y: y)
            c.rotate(by: .degrees(18 + EveningPaper.drift(time, period: 3.3, phase: Double(index)) * 8))
            c.opacity = event.isPast ? 0.6 : 1
            c.fill(kite, with: .color(tone(event.id)(dark)))
            c.fill(kiteShade, with: .color(.black.opacity(0.14)))
        }
    }
}
