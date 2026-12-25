import SwiftUI

/// Calendar: today's sky as a line of time over paper hills.
///
/// Left to right is the day, so the sun (or tonight's moon, in its real phase)
/// stands where the hour is, and each of today's events stands on the hills at
/// its own time: a flag, lowered once it is over, or a kite when it lasts the
/// whole day. The top stays the field's own colour, so words above keep their
/// contrast.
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

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let hour = Double(moment.model.minute) / 60
        let isNight = hour < sunrise - 0.4 || hour > sunset + 0.4

        wash(context, hour: hour, isDark: dark)
        if isNight { stars(context, time: time) }
        // Nothing may pass in front of the moon: it would read as another phase.
        if isNight { clouds(context, time: time, isDark: dark, isNight: true) }
        body(context, moment: moment, isNight: isNight)
        if !isNight { clouds(context, time: time, isDark: dark, isNight: false) }

        context.fill(farHill, with: .color(EveningPaper.green(dark)))
        context.fill(farHillShade, with: .color(EveningPaper.greenShade(dark).opacity(0.55)))
        tree(context, x: 66, y: 75, scale: 0.9, time: time, isDark: dark)
        tree(context, x: 80, y: 78, scale: 0.65, time: time + 3, isDark: dark)
        tree(context, x: 318, y: 74, scale: 0.75, time: time + 7, isDark: dark)
        house(context, x: 336, y: 77, isDark: dark, isLit: isNight || hour > 17 || hour < 8)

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
    private static func body(_ context: GraphicsContext, moment: SceneryMoment<Model>, isNight: Bool) {
        let dark = moment.isDark
        let hour = Double(moment.model.minute) / 60
        // Glides there from where it was when the hour moved on.
        let from = Double(moment.previous.minute)
        let to = Double(moment.model.minute)
        let glide = from + (to - from) * EveningPaper.ease(moment.progress(1.4))
        let minute = Int(glide)
        let x = min(max(x(minute: minute), 22), 368)
        let arc: Double
        if isNight {
            let through = EveningPaper.fraction((glide / 60 - sunset) / (24 - sunset + sunrise))
            arc = sin(min(max(through, 0), 1) * .pi)
        } else {
            arc = sin(min(max((glide / 60 - sunrise) / (sunset - sunrise), 0), 1) * .pi)
        }
        let y = 58 - arc * 36 + EveningPaper.drift(moment.time, period: 11) * 0.8
        var c = context
        c.translateBy(x: x, y: y)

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

    private static func tree(_ context: GraphicsContext, x: Double, y: Double, scale: Double, time: Double, isDark: Bool) {
        var c = context
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        c.fill(trunk, with: .color(EveningPaper.ink(isDark).opacity(0.6)))
        c.rotate(by: .degrees(EveningPaper.drift(time, period: 6.5) * 2))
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
    private static func spots(_ events: [Event]) -> [(event: Event, x: Double)] {
        var last = -100.0
        var spots: [(Event, Double)] = []
        for event in events.prefix(6) where !event.isAllDay {
            let x = min(max(x(minute: event.minute), last + 19), 370)
            spots.append((event, x))
            last = x
        }
        return spots
    }

    private static func flags(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        for (index, spot) in spots(moment.model.events).enumerated() {
            let event = spot.event
            let before = moment.previous.events.first { $0.id == event.id }
            let planted = before == nil ? EveningPaper.pop(moment.progress(0.9, delay: Double(index) * 0.08)) : 1
            // Lowered to half-mast over a second once it is over.
            let wasPast = before?.isPast ?? event.isPast
            let lowered = (wasPast ? 1.0 : 0) + ((event.isPast ? 1.0 : 0) - (wasPast ? 1.0 : 0)) * EveningPaper.ease(moment.progress(1))
            let foot = ridge(spot.x) + 5
            let tall = 33.0 - Double(index % 2) * 4

            EveningPaper.shadow(context, x: spot.x + 2, y: foot, width: 13)
            var c = context
            c.translateBy(x: spot.x, y: foot)
            c.scaleBy(x: 1, y: max(planted, 0.001))
            c.rotate(by: .degrees(EveningPaper.drift(time, period: 4.6, phase: Double(index)) * 1.2))
            c.fill(Path(CGRect(x: -1, y: -tall, width: 2, height: tall)), with: .color(EveningPaper.cream(dark)))
            c.fill(Path(ellipseIn: CGRect(x: -2.2, y: -tall - 3, width: 4.4, height: 4.4)), with: .color(EveningPaper.yellow(dark)))

            // The cloth ripples from the pole outwards; a finished one hangs.
            let top = -tall + 1 + lowered * 12
            let breeze = 1 - lowered * 0.8
            let a = EveningPaper.drift(time, period: 1.5, phase: Double(index) * 2.1) * 2.6 * breeze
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
