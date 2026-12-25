import SwiftUI

/// Messages: the table in the evening, with a mug for each chat. A warm chat's
/// mug steams; a new one is set down with a little hop.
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

    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>) {
        let dark = moment.isDark
        let time = moment.time

        window(context, time: time, isDark: dark)
        lampLight(context, time: time, isDark: dark)
        context.fill(tableTop, with: .color(wood(dark)))
        context.fill(tableFront, with: .color(woodDeep(dark)))
        context.fill(runner, with: .color(EveningPaper.coral(dark).opacity(0.75)))
        context.stroke(stitches, with: .color(EveningPaper.cream(dark).opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, dash: [4, 4]))

        lamp(context, isDark: dark)
        biscuits(context, isDark: dark)
        candle(context, x: 291, time: time, isDark: dark)
        mugs(context, moment: moment)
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

    private static func lamp(_ context: GraphicsContext, isDark: Bool) {
        EveningPaper.shadow(context, x: 348, y: 82, width: 40)
        context.fill(Path(CGRect(x: 345.5, y: 40, width: 3, height: 28)), with: .color(EveningPaper.blush(isDark)))
        context.fill(foot, with: .color(EveningPaper.blush(isDark)))
        context.fill(shade, with: .color(EveningPaper.yellow(isDark)))
        context.fill(shadeShade, with: .color(EveningPaper.yellowShade(isDark)))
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

    private static func biscuits(_ context: GraphicsContext, isDark: Bool) {
        EveningPaper.shadow(context, x: 78, y: 82, width: 58)
        context.fill(Path(ellipseIn: CGRect(x: 50, y: 74, width: 56, height: 9)), with: .color(EveningPaper.cream(isDark)))
        for (x, y, tilt) in [(64.0, 75.0, -14.0), (90.0, 76.0, 12.0), (76.0, 71.0, -3.0)] {
            var c = context
            c.translateBy(x: x, y: y)
            c.rotate(by: .degrees(tilt))
            c.fill(Path(ellipseIn: CGRect(x: -11, y: -4.5, width: 22, height: 10)), with: .color(choc(isDark).opacity(0.45)))
            c.fill(Path(ellipseIn: CGRect(x: -11, y: -6.5, width: 22, height: 10)), with: .color(biscuit(isDark)))
            c.translateBy(x: 0, y: 9)
            c.fill(crumbs, with: .color(choc(isDark)))
        }
    }

    private static let flame = Path { p in
        p.move(to: CGPoint(x: 0, y: -14))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 7, y: -6), control2: CGPoint(x: 5, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: -14), control1: CGPoint(x: -5, y: 0), control2: CGPoint(x: -7, y: -6))
    }

    private static func candle(_ context: GraphicsContext, x: Double, time: Double, isDark: Bool) {
        EveningPaper.shadow(context, x: x, y: 82, width: 22)
        context.fill(Path(ellipseIn: CGRect(x: x - 11, y: 76, width: 22, height: 6)), with: .color(EveningPaper.blueShade(isDark)))
        context.fill(Path(roundedRect: CGRect(x: x - 5, y: 57, width: 10, height: 22), cornerRadius: 2), with: .color(EveningPaper.cream(isDark)))
        context.fill(Path(CGRect(x: x + 1, y: 57, width: 4, height: 22)), with: .color(EveningPaper.creamShade(isDark)))
        context.fill(Path(CGRect(x: x - 0.6, y: 53, width: 1.2, height: 4)), with: .color(EveningPaper.ink(isDark)))
        let lick = EveningPaper.drift(time, period: 0.9)
        context.fill(Path(ellipseIn: CGRect(x: x - 14, y: 32, width: 28, height: 28)), with: .color(EveningPaper.yellow(false).opacity(0.13 + lick * 0.03)))
        var c = context
        c.translateBy(x: x, y: 54)
        c.rotate(by: .degrees(EveningPaper.drift(time, period: 1.7) * 6))
        c.scaleBy(x: 1 - lick * 0.08, y: 1 + lick * 0.13)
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
            EveningPaper.shadow(c, x: x + 2, y: y, width: 34, strength: 1 - min(abs(lift) / 20, 0.6))
            EveningPaper.mug(c, x: x, y: y - lift, tone: Int(UInt(bitPattern: mug.id) % 4), isDark: moment.isDark)
            EveningPaper.steam(c, x: x, y: y - 31 - lift, time: moment.time, seed: Double(index) * 1.7, strength: warmth)
        }

        for (index, mug) in before.enumerated() where !now.contains(where: { $0.id == mug.id }) {
            var c = context
            c.opacity = 1 - moment.progress(0.3)
            EveningPaper.mug(c, x: slot(index, of: before.count), y: 81, tone: Int(UInt(bitPattern: mug.id) % 4), isDark: moment.isDark)
        }
    }
}
