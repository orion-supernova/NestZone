import SwiftUI

/// Messages: the table in the evening, with a mug for each chat. A warm chat's
/// mug steams; a new one is set down with a little hop. And it is a table to
/// fiddle with: a mug tips for a slurp, the candle blows out in a curl of smoke
/// and lights again, the lamp changes the room, a biscuit loses a bite at a
/// time, the window drops a star and the moth goes to whatever light there is.
enum EveningTableScenery: SceneryPainter {
    struct Mug: Equatable, Sendable {
        var id: Int
        var isWarm: Bool
    }

    struct Model: Equatable, Sendable {
        /// Four are drawn.
        var mugs: [Mug]
    }

    static var height: CGFloat { 96 }

    private enum Spot {
        static let window = 0, lamp = 1, biscuits = 2, candle = 3, moth = 4
        /// Mug n is this plus n.
        static let mug = 10
    }

    static func spots(_ model: Model) -> [ScenerySpot] {
        let count = min(model.mugs.count, 4)
        var spots = [
            ScenerySpot(Spot.moth, CGRect(x: 292, y: 4, width: 30, height: 30)),
            ScenerySpot(Spot.lamp, CGRect(x: 318, y: 12, width: 62, height: 72), .toggle),
            ScenerySpot(Spot.candle, CGRect(x: 274, y: 32, width: 34, height: 52), .toggle),
            ScenerySpot(Spot.biscuits, CGRect(x: 46, y: 62, width: 64, height: 26)),
            ScenerySpot(Spot.window, CGRect(x: 20, y: 4, width: 70, height: 56)),
        ]
        for index in 0..<count {
            spots.append(ScenerySpot(Spot.mug + index, CGRect(x: slot(index, of: count) - 18, y: 44, width: 36, height: 40)))
        }
        return spots
    }

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time
        let isLampOff = moment.isOn(Spot.lamp)

        window(context, time: time, isDark: dark)
        shootingStar(context, moment: moment)
        if !isLampOff { lampLight(context, time: time, isDark: dark) }
        context.fill(tableTop, with: .color(wood(dark)))
        context.fill(tableFront, with: .color(woodDeep(dark)))
        context.fill(runner, with: .color(EveningPaper.coral(dark).opacity(0.75)))
        context.stroke(stitches, with: .color(EveningPaper.cream(dark).opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, dash: [4, 4]))

        lamp(context, moment: moment)
        biscuits(context, moment: moment)
        mugs(context, moment: moment)
        // Lamp off: the room sinks to the candle's light.
        if isLampOff {
            EveningPaper.darken(context, by: 0.42)
        }
        candle(context, x: 291, moment: moment)
        moth(context, moment: moment)
    }

    private static func shootingStar(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let t = moment.played(Spot.window, 0.9)
        guard t < 1 else { return }
        var c = context
        c.clip(to: pane)
        c.opacity = sin(t * .pi)
        // Falls one way, then the other.
        let right = moment.touchCount(Spot.window) % 2 == 1
        let x = right ? 28 + t * 56 : 82 - t * 56
        let y = 12 + t * 30
        let tail = right ? -16.0 : 16.0
        c.stroke(Path { p in
            p.move(to: CGPoint(x: x + tail, y: y - 9))
            p.addLine(to: CGPoint(x: x, y: y))
        }, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: x - 2.2, y: y - 2.2, width: 4.4, height: 4.4)), with: .color(EveningPaper.yellow(false)))
    }

    private static func moth(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let time = moment.time
        // It goes to whatever light is left.
        let toLamp = !moment.isOn(Spot.lamp)
        let toCandle = !toLamp && !moment.isOn(Spot.candle)
        let home = toLamp ? CGPoint(x: 309, y: 22) : toCandle ? CGPoint(x: 291, y: 30) : CGPoint(x: 252, y: 26)
        var x = home.x + sin(time * 1.7) * 9 + sin(time * 3.9) * 3
        var y = home.y + cos(time * 2.3) * 7 + sin(time * 5.1) * 2
        // Shooed: up and away, and back again.
        let away = moment.played(Spot.moth, 1.6)
        if away < 1 {
            x -= sin(away * .pi) * 70
            y += sin(away * .pi * 5) * 8 - sin(away * .pi) * 6
        }
        var c = context
        c.translateBy(x: x, y: y)
        let flap = time > 0 ? abs(sin(time * 17)) * 0.75 + 0.25 : 1
        for side in [-1.0, 1.0] {
            var w = c
            w.scaleBy(x: side * flap, y: 1)
            w.fill(Path { p in
                p.move(to: .zero)
                p.addQuadCurve(to: CGPoint(x: 8, y: -2), control: CGPoint(x: 6, y: -9))
                p.addQuadCurve(to: .zero, control: CGPoint(x: 7, y: 6))
            }, with: .color(EveningPaper.cream(moment.isDark)))
        }
        c.fill(Path(roundedRect: CGRect(x: -1.2, y: -4, width: 2.4, height: 8), cornerRadius: 1.2), with: .color(EveningPaper.coralShade(moment.isDark)))
    }

    private static let wood = EveningTone(0x9B4F62, 0x6B3346)
    private static let woodDeep = EveningTone(0x4A1838, 0x2C0D22)
    private static let night = EveningTone(0x4E1B48, 0x2F0F2D)

    private static let tableTop = Path(CGRect(x: 0, y: 79, width: 390, height: 7))
    private static let tableFront = Path(CGRect(x: 0, y: 85, width: 390, height: 11))
    private static let runner = Path(CGRect(x: 104, y: 79.5, width: 168, height: 5.5))
    private static let stitches = Path { p in
        p.move(to: CGPoint(x: 108, y: 82.3))
        p.addLine(to: CGPoint(x: 270, y: 82.3))
    }

    // MARK: Window

    private static let frame = Path(roundedRect: CGRect(x: 22, y: 4, width: 66, height: 56), cornerSize: CGSize(width: 30, height: 30))
    private static let pane = Path(roundedRect: CGRect(x: 26, y: 8, width: 58, height: 48), cornerSize: CGSize(width: 26, height: 26))

    private static func window(_ context: GraphicsContext, time: Double, isDark: Bool) {
        context.fill(frame, with: .color(EveningPaper.blush(isDark)))
        context.fill(pane, with: .color(night(isDark)))
        for (index, star) in [(40.0, 26.0), (66.0, 18.0), (72.0, 40.0), (37.0, 44.0)].enumerated() {
            let twinkle = 0.6 + 0.4 * EveningPaper.drift(time, period: 2.4 + Double(index) * 0.5, phase: Double(index) * 2)
            context.fill(Path(ellipseIn: CGRect(x: star.0, y: star.1, width: 2.2, height: 2.2)), with: .color(.white.opacity(twinkle)))
        }
        context.fill(Path(CGRect(x: 54, y: 8, width: 2.4, height: 48)), with: .color(EveningPaper.blush(isDark)))
        context.fill(Path(CGRect(x: 26, y: 33, width: 58, height: 2.4)), with: .color(EveningPaper.blush(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 18, y: 56, width: 74, height: 5), cornerRadius: 2), with: .color(EveningPaper.coralShade(isDark)))
    }

    // MARK: Lamp

    private static let cone = Path { p in
        p.move(to: CGPoint(x: 326, y: 40))
        p.addLine(to: CGPoint(x: 368, y: 40))
        p.addLine(to: CGPoint(x: 408, y: 82))
        p.addLine(to: CGPoint(x: 270, y: 82))
        p.closeSubpath()
    }
    private static let shade = Path { p in
        p.move(to: CGPoint(x: 332, y: 15))
        p.addLine(to: CGPoint(x: 362, y: 15))
        p.addLine(to: CGPoint(x: 374, y: 42))
        p.addLine(to: CGPoint(x: 320, y: 42))
        p.closeSubpath()
    }
    private static let shadeShade = Path { p in
        p.move(to: CGPoint(x: 353, y: 15))
        p.addLine(to: CGPoint(x: 362, y: 15))
        p.addLine(to: CGPoint(x: 374, y: 42))
        p.addLine(to: CGPoint(x: 357, y: 42))
        p.closeSubpath()
    }
    private static let foot = Path { p in
        p.move(to: CGPoint(x: 335, y: 81))
        p.addCurve(to: CGPoint(x: 347, y: 66), control1: CGPoint(x: 335, y: 70), control2: CGPoint(x: 340, y: 66))
        p.addCurve(to: CGPoint(x: 359, y: 81), control1: CGPoint(x: 354, y: 66), control2: CGPoint(x: 359, y: 70))
        p.closeSubpath()
    }

    private static func lampLight(_ context: GraphicsContext, time: Double, isDark: Bool) {
        let breathe = 1 + EveningPaper.drift(time, period: 5.8) * 0.18
        var c = context
        c.opacity = breathe
        c.fill(cone, with: .color(EveningPaper.yellow(false).opacity(isDark ? 0.11 : 0.17)))
        c.fill(Path(ellipseIn: CGRect(x: 310, y: -8, width: 74, height: 74)), with: .color(EveningPaper.yellow(false).opacity(0.1)))
    }

    private static func lamp(_ base: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        let isOff = moment.isOn(Spot.lamp)
        var context = base
        // A click on the cord rocks it.
        context.translateBy(x: 347, y: 81)
        context.rotate(by: .degrees(moment.wobble(Spot.lamp, period: 0.45, lasting: 1) * 7))
        context.translateBy(x: -347, y: -81)
        EveningPaper.shadow(context, x: 348, y: 82, width: 40)
        context.fill(Path(CGRect(x: 345.5, y: 40, width: 3, height: 28)), with: .color(EveningPaper.blush(isDark)))
        context.fill(foot, with: .color(EveningPaper.blush(isDark)))
        context.fill(shade, with: .color(isOff ? EveningPaper.creamShade(true) : EveningPaper.yellow(isDark)))
        context.fill(shadeShade, with: .color(isOff ? EveningPaper.yellowShade(true) : EveningPaper.yellowShade(isDark)))
        context.fill(Path(CGRect(x: 320, y: 39.5, width: 54, height: 2.6)), with: .color(EveningPaper.coral(isDark)))
    }

    // MARK: Table things

    private static let crumbs = Path { p in
        p.addEllipse(in: CGRect(x: -7, y: -12, width: 2, height: 2))
        p.addEllipse(in: CGRect(x: 1, y: -10, width: 2, height: 2))
        p.addEllipse(in: CGRect(x: -2, y: -15, width: 2, height: 2))
        p.addEllipse(in: CGRect(x: 6, y: -13, width: 1.8, height: 1.8))
    }
    private static let biscuit = EveningTone(0xE2A05A, 0xAD7741)
    private static let choc = EveningTone(0x6E3A2A, 0x4E281D)

    private static func biscuits(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let isDark = moment.isDark
        EveningPaper.shadow(context, x: 78, y: 82, width: 58)
        context.fill(Path(ellipseIn: CGRect(x: 50, y: 74, width: 56, height: 9)), with: .color(EveningPaper.cream(isDark)))
        // A bite, another, the last of it, and a fresh one.
        let eaten = moment.touchCount(Spot.biscuits) % 4
        for (index, item) in [(64.0, 75.0, -14.0), (90.0, 76.0, 12.0), (76.0, 71.0, -3.0)].enumerated() {
            if index == 2, eaten == 3 { continue }
            var c = context
            c.translateBy(x: item.0, y: item.1)
            c.rotate(by: .degrees(item.2))
            if index == 2 {
                let back = eaten == 0 && moment.touchCount(Spot.biscuits) > 0 ? HomePaper.settle(moment.played(Spot.biscuits, 0.4)) : 1
                c.scaleBy(x: back, y: back)
                if eaten > 0 {
                    var bites = Path(ellipseIn: CGRect(x: 4, y: -10, width: 11, height: 9))
                    if eaten > 1 { bites.addEllipse(in: CGRect(x: -2, y: -11, width: 10, height: 10)) }
                    c.clip(to: bites, options: .inverse)
                }
            }
            c.fill(Path(ellipseIn: CGRect(x: -11, y: -4.5, width: 22, height: 10)), with: .color(choc(isDark).opacity(0.45)))
            c.fill(Path(ellipseIn: CGRect(x: -11, y: -6.5, width: 22, height: 10)), with: .color(biscuit(isDark)))
            c.translateBy(x: 0, y: 9)
            c.fill(crumbs, with: .color(choc(isDark)))
        }
        // The crumbs fly.
        let t = moment.played(Spot.biscuits, 0.6)
        guard t < 1, eaten != 0 else { return }
        for index in 0..<8 {
            let angle = -0.25 - Double(index) * 0.38
            let reach = 10 + Double(index % 3) * 7
            var c = context
            c.opacity = 1 - t * t
            c.fill(
                Path(ellipseIn: CGRect(x: 78 + cos(angle) * reach * t * 2, y: 66 + sin(angle) * reach * t + t * t * 22, width: 3, height: 3)),
                with: .color(biscuit(isDark))
            )
        }
    }

    private static let flame = Path { p in
        p.move(to: CGPoint(x: 0, y: -14))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 7, y: -6), control2: CGPoint(x: 5, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -14), control1: CGPoint(x: -5, y: 0), control2: CGPoint(x: -7, y: -6))
    }

    private static func candle(_ context: GraphicsContext, x: Double, moment: SceneryMoment<Model>) {
        let time = moment.time
        let isDark = moment.isDark
        EveningPaper.shadow(context, x: x, y: 82, width: 22)
        context.fill(Path(ellipseIn: CGRect(x: x - 11, y: 76, width: 22, height: 6)), with: .color(EveningPaper.blueShade(isDark)))
        context.fill(Path(roundedRect: CGRect(x: x - 5, y: 57, width: 10, height: 22), cornerRadius: 2), with: .color(EveningPaper.cream(isDark)))
        context.fill(Path(CGRect(x: x + 1, y: 57, width: 4, height: 22)), with: .color(EveningPaper.creamShade(isDark)))
        context.fill(Path(CGRect(x: x - 0.6, y: 53, width: 1.2, height: 4)), with: .color(EveningPaper.ink(isDark)))
        if moment.isOn(Spot.candle) {
            // Blown out: the wick smokes for a while.
            let t = moment.played(Spot.candle, 2.4)
            guard t < 1 else { return }
            var smoke = context
            smoke.opacity = (1 - t) * 0.75
            for index in 0..<4 {
                let rise = t * 34 - Double(index) * 6
                guard rise > 0 else { continue }
                let side = sin(rise / 6 + Double(index)) * 4
                let size = 3 + Double(index) + t * 4
                smoke.fill(
                    Path(ellipseIn: CGRect(x: x + side - size / 2, y: 51 - rise, width: size, height: size)),
                    with: .color(.white.opacity(0.7))
                )
            }
            return
        }
        // Catching again: the flame pops up from nothing.
        let catching = moment.touchCount(Spot.candle) > 0 ? max(HomePaper.settle(moment.played(Spot.candle, 0.35)), 0) : 1
        let lick = EveningPaper.drift(time, period: 0.9)
        context.fill(Path(ellipseIn: CGRect(x: x - 14, y: 32, width: 28, height: 28)), with: .color(EveningPaper.yellow(false).opacity(0.13 + lick * 0.03)))
        var c = context
        c.translateBy(x: x, y: 54)
        c.rotate(by: .degrees(EveningPaper.drift(time, period: 1.7) * 6))
        c.scaleBy(x: (1 - lick * 0.08) * catching, y: (1 + lick * 0.13) * catching)
        c.fill(flame, with: .color(EveningPaper.coral(false)))
        c.scaleBy(x: 0.55, y: 0.62)
        c.fill(flame, with: .color(EveningPaper.yellow(false)))
    }

    private static func slot(_ index: Int, of count: Int) -> Double {
        let step = 40.0
        return 188 - step * Double(count - 1) / 2 + step * Double(index)
    }

    private static func mugs(_ context: GraphicsContext, moment: SceneryMoment<Model>) {
        let now = Array(moment.model.mugs.prefix(4))
        let before = Array(moment.previous.mugs.prefix(4))
        let move = EveningPaper.ease(moment.progress(0.45))

        for (index, mug) in now.enumerated() {
            let old = before.firstIndex { $0.id == mug.id }
            let target = slot(index, of: now.count)
            let x = old.map { slot($0, of: before.count) + (target - slot($0, of: before.count)) * move } ?? target
            let isNew = old == nil || (mug.isWarm && old.map { !before[$0].isWarm } == true)
            // Set down from just above, with one small settle.
            let t = moment.progress(0.6, delay: Double(index) * 0.06)
            let lift = isNew ? (1 - EveningPaper.pop(t)) * 16 : 0
            let wasWarm = old.map { before[$0].isWarm ? 1.0 : 0 } ?? 0
            let warmth = wasWarm + ((mug.isWarm ? 1.0 : 0) - wasWarm) * moment.progress(1.1)
            let y = 81.0 + (index.isMultiple(of: 2) ? 0 : 1.5)
            var c = context
            c.opacity = old == nil ? moment.progress(0.2) : 1
            // Touched: up, tipped for a slurp and set down; a cold one gets
            // topped up and steams for a while.
            let sip = moment.played(Spot.mug + index, 1)
            let up = sip < 1 ? sin(sip * .pi) : 0
            let side = moment.touchCount(Spot.mug + index) % 2 == 0 ? -1.0 : 1.0
            EveningPaper.shadow(c, x: x + 2, y: y, width: 34, strength: 1 - min(abs(lift + up * 14) / 20, 0.6))
            var held = c
            held.translateBy(x: x, y: y - lift - up * 14)
            held.rotate(by: .degrees(up * 30 * side))
            EveningPaper.mug(held, x: 0, y: 0, tone: Int(UInt(bitPattern: mug.id) % 4), isDark: moment.isDark)
            let fresh = max(0, 1 - moment.touched(Spot.mug + index) / 6)
            EveningPaper.steam(
                c, x: x, y: y - 31 - lift - up * 14, time: moment.time + fresh * 3, seed: Double(index) * 1.7,
                scale: 1 + fresh * 0.45, strength: min(warmth + fresh, 1.4)
            )
        }

        for (index, mug) in before.enumerated() where !now.contains(where: { $0.id == mug.id }) {
            var c = context
            c.opacity = 1 - moment.progress(0.3)
            EveningPaper.mug(c, x: slot(index, of: before.count), y: 81, tone: Int(UInt(bitPattern: mug.id) % 4), isDark: moment.isDark)
        }
    }
}
