import SwiftUI

/// The small paper picture an empty list shows in a place: one object, gently
/// alive, on nothing but its own shadow, so it reads on any ground.
///
/// Each is a different thing from the scene at the top of its screen.
enum EmptyPicture: String, CaseIterable, Sendable {
    case cup, basket, bag, calendar, pot, popcorn, envelope, toolbox, note, plane

    /// The space `draw` works in.
    static let size = CGSize(width: 140, height: 100)

    func draw(_ context: GraphicsContext, time: Double, isDark: Bool) {
        switch self {
        case .cup: cup(context, time, isDark)
        case .basket: basket(context, time, isDark)
        case .bag: bag(context, time, isDark)
        case .calendar: calendarPage(context, time, isDark)
        case .pot: cookingPot(context, time, isDark)
        case .popcorn: popcornBucket(context, time, isDark)
        case .envelope: openEnvelope(context, time, isDark)
        case .toolbox: toolboxPicture(context, time, isDark)
        case .note: pinnedNote(context, time, isDark)
        case .plane: paperPlane(context, time, isDark)
        }
    }

    /// A soft patch behind the object, so it sits somewhere.
    private func halo(_ context: GraphicsContext, _ tone: EveningTone, _ isDark: Bool) {
        context.fill(Path(ellipseIn: CGRect(x: 22, y: 6, width: 96, height: 88)), with: .color(tone(isDark).opacity(isDark ? 0.14 : 0.32)))
    }

    private func cup(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.yellow, isDark)
        EveningPaper.shadow(context, x: 70, y: 88, width: 70)
        context.fill(Path(ellipseIn: CGRect(x: 38, y: 79, width: 64, height: 11)), with: .color(EveningPaper.creamShade(isDark)))
        EveningPaper.mug(context, x: 68, y: 84, tone: 0, isDark: isDark, scale: 1.6)
        EveningPaper.steam(context, x: 68, y: 36, time: time, scale: 1.3, color: steam(isDark))
    }

    /// White would vanish into a pale ground.
    private func steam(_ isDark: Bool) -> Color {
        isDark ? .white : EveningPaper.coralShade(false)
    }

    private func basket(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.blueLight, isDark)
        EveningPaper.shadow(context, x: 70, y: 88, width: 78)
        context.fill(Path(roundedRect: CGRect(x: 46, y: 36, width: 36, height: 20), cornerRadius: 7), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 56, y: 44, width: 38, height: 14), cornerRadius: 6), with: .color(EveningPaper.yellow(isDark)))
        var sock = context
        sock.translateBy(x: 98, y: 52)
        sock.rotate(by: .degrees(EveningPaper.drift(time, period: 4) * 6))
        sock.fill(Path { p in
            p.move(to: CGPoint(x: -6, y: -4)); p.addLine(to: CGPoint(x: 6, y: -4)); p.addLine(to: CGPoint(x: 6, y: 18))
            p.addQuadCurve(to: CGPoint(x: 14, y: 30), control: CGPoint(x: 18, y: 20))
            p.addQuadCurve(to: CGPoint(x: -6, y: 18), control: CGPoint(x: -4, y: 32)); p.closeSubpath()
        }, with: .color(EveningPaper.blue(isDark)))
        context.fill(Path { p in
            p.move(to: CGPoint(x: 34, y: 54)); p.addLine(to: CGPoint(x: 106, y: 54)); p.addLine(to: CGPoint(x: 96, y: 87))
            p.addQuadCurve(to: CGPoint(x: 90, y: 89), control: CGPoint(x: 95, y: 89)); p.addLine(to: CGPoint(x: 50, y: 89))
            p.addQuadCurve(to: CGPoint(x: 44, y: 87), control: CGPoint(x: 45, y: 89)); p.closeSubpath()
        }, with: .color(EveningPaper.yellowShade(isDark)))
        for x in stride(from: 49.0, through: 87, by: 12.5) {
            context.fill(Path(roundedRect: CGRect(x: x, y: 62, width: 5, height: 20), cornerRadius: 2.5), with: .color(.black.opacity(0.16)))
        }
        context.fill(Path(roundedRect: CGRect(x: 30, y: 51, width: 80, height: 8), cornerRadius: 4), with: .color(EveningPaper.yellow(isDark)))
    }

    private func bag(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.coral, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 66)
        var leek = context
        leek.translateBy(x: 60, y: 46)
        leek.rotate(by: .degrees(-14 + EveningPaper.drift(time, period: 4.5) * 4))
        leek.fill(Path(roundedRect: CGRect(x: -4, y: -20, width: 8, height: 30), cornerRadius: 3), with: .color(EveningPaper.cream(isDark)))
        for angle in [-24.0, 0, 22] {
            var l = leek
            l.translateBy(x: 0, y: -18)
            l.rotate(by: .degrees(angle + EveningPaper.drift(time, period: 3, phase: angle) * 3))
            l.fill(Path(ellipseIn: CGRect(x: -4, y: -22, width: 8, height: 24)), with: .color(EveningPaper.greenLight(isDark)))
        }
        context.fill(Path(ellipseIn: CGRect(x: 72, y: 30, width: 24, height: 24)), with: .color(EveningPaper.red(isDark)))
        context.fill(Path(ellipseIn: CGRect(x: 75, y: 33, width: 9, height: 8)), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path { p in
            p.move(to: CGPoint(x: 44, y: 46)); p.addLine(to: CGPoint(x: 98, y: 46)); p.addLine(to: CGPoint(x: 102, y: 89))
            p.addLine(to: CGPoint(x: 40, y: 89)); p.closeSubpath()
        }, with: .color(EveningPaper.creamShade(isDark)))
        context.fill(Path { p in
            p.move(to: CGPoint(x: 44, y: 46)); p.addLine(to: CGPoint(x: 54, y: 52)); p.addLine(to: CGPoint(x: 52, y: 89))
            p.addLine(to: CGPoint(x: 40, y: 89)); p.closeSubpath()
        }, with: .color(EveningPaper.cream(isDark)))
        context.fill(Path(ellipseIn: CGRect(x: 66, y: 60, width: 16, height: 16)), with: .color(EveningPaper.green(isDark)))
    }

    private func calendarPage(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.greenLight, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 70)
        context.fill(Path(roundedRect: CGRect(x: 40, y: 24, width: 60, height: 64), cornerRadius: 9), with: .color(EveningPaper.cream(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 40, y: 24, width: 60, height: 20), cornerRadius: 9), with: .color(EveningPaper.coral(isDark)))
        context.fill(Path(CGRect(x: 40, y: 36, width: 60, height: 8)), with: .color(EveningPaper.coral(isDark)))
        for x in [53.0, 83] {
            context.fill(Path(roundedRect: CGRect(x: x, y: 17, width: 5, height: 15), cornerRadius: 2.5), with: .color(EveningPaper.blueShade(isDark)))
        }
        var sun = context
        sun.translateBy(x: 70, y: 66)
        let breathe = 1 + EveningPaper.drift(time, period: 5) * 0.07
        sun.scaleBy(x: breathe, y: breathe)
        sun.fill(Path(ellipseIn: CGRect(x: -11, y: -11, width: 22, height: 22)), with: .color(EveningPaper.yellowShade(isDark)))
        sun.fill(Path(ellipseIn: CGRect(x: -10, y: -10, width: 17, height: 17)), with: .color(EveningPaper.yellow(isDark)))
        // The corner lifts in a draught.
        let lift = 8 + max(0, EveningPaper.drift(time, period: 4.4)) * 9
        context.fill(Path { p in
            p.move(to: CGPoint(x: 100, y: 88 - lift - 4)); p.addQuadCurve(to: CGPoint(x: 100 - lift - 4, y: 88), control: CGPoint(x: 100 - lift, y: 88 - lift))
            p.addQuadCurve(to: CGPoint(x: 100, y: 88 - lift - 4), control: CGPoint(x: 100, y: 88)); p.closeSubpath()
        }, with: .color(EveningPaper.creamShade(isDark)))
    }

    private func cookingPot(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.coral, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 84)
        for x in [30.0, 98] {
            context.fill(Path(roundedRect: CGRect(x: x, y: 57, width: 12, height: 8), cornerRadius: 4), with: .color(EveningPaper.blueShade(isDark)))
        }
        context.fill(Path(roundedRect: CGRect(x: 39, y: 52, width: 62, height: 37), cornerRadius: 11), with: .color(EveningPaper.blue(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 84, y: 54, width: 17, height: 34), cornerRadius: 8), with: .color(EveningPaper.blueShade(isDark)))
        for index in 0..<6 {
            context.fill(Path(ellipseIn: CGRect(x: 46 + Double(index) * 9, y: 70, width: 4, height: 4)), with: .color(EveningPaper.cream(isDark)))
        }
        EveningPaper.steam(context, x: 70, y: 40, time: time, scale: 1.2, color: steam(isDark))
        var lid = context
        let rattle = max(0, EveningPaper.drift(time, period: 3.9) - 0.25) * 6 * abs(sin(time * 17))
        lid.translateBy(x: 70, y: 52 - rattle)
        lid.rotate(by: .degrees(rattle * 0.8))
        lid.fill(Path(ellipseIn: CGRect(x: -34, y: -9, width: 68, height: 14)), with: .color(EveningPaper.blueLight(isDark)))
        lid.fill(Path(ellipseIn: CGRect(x: -7, y: -15, width: 14, height: 9)), with: .color(EveningPaper.yellow(isDark)))
    }

    private func popcornBucket(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.yellow, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 56)
        for (x, y, r) in [(52.0, 46.0, 10.0), (66, 37, 12), (82, 42, 11), (92, 49, 7), (60, 49, 9), (76, 50, 10)] {
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(EveningPaper.cream(isDark)))
            context.fill(Path(ellipseIn: CGRect(x: x - r * 0.3, y: y - r * 0.1, width: r, height: r)), with: .color(EveningPaper.creamShade(isDark).opacity(0.6)))
        }
        let t = EveningPaper.fraction(time / 3.1) * 3.1 / 0.9
        if time > 0, t < 1 {
            context.fill(Path(ellipseIn: CGRect(x: 66 + t * 30, y: 34 - sin(t * .pi) * 22 + t * t * 20, width: 9, height: 8)), with: .color(EveningPaper.yellow(isDark)))
        }
        context.fill(Path { p in
            p.move(to: CGPoint(x: 45, y: 50)); p.addLine(to: CGPoint(x: 97, y: 50)); p.addLine(to: CGPoint(x: 90, y: 89))
            p.addLine(to: CGPoint(x: 52, y: 89)); p.closeSubpath()
        }, with: .color(EveningPaper.cream(isDark)))
        for (top, bottom) in [(50.0, 55.0), (66, 67), (82, 79)] {
            context.fill(Path { p in
                p.move(to: CGPoint(x: top, y: 50)); p.addLine(to: CGPoint(x: top + 10, y: 50)); p.addLine(to: CGPoint(x: bottom + 8, y: 89))
                p.addLine(to: CGPoint(x: bottom, y: 89)); p.closeSubpath()
            }, with: .color(EveningPaper.red(isDark)))
        }
        context.fill(Path(roundedRect: CGRect(x: 43, y: 48, width: 56, height: 5), cornerRadius: 2.5), with: .color(EveningPaper.yellow(isDark)))
    }

    private func openEnvelope(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.yellow, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 84)
        context.fill(Path { p in
            p.move(to: CGPoint(x: 34, y: 50)); p.addLine(to: CGPoint(x: 70, y: 22)); p.addLine(to: CGPoint(x: 106, y: 50)); p.closeSubpath()
        }, with: .color(EveningPaper.coralShade(isDark)))
        // A coin peeks out and ducks back.
        let peek = EveningPaper.drift(time, period: 4.2) * 4
        context.fill(Path(ellipseIn: CGRect(x: 56, y: 34 - peek, width: 28, height: 28)), with: .color(EveningPaper.yellowShade(isDark)))
        context.fill(Path(ellipseIn: CGRect(x: 58, y: 36 - peek, width: 21, height: 21)), with: .color(EveningPaper.yellow(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 34, y: 50, width: 72, height: 39), cornerRadius: 5), with: .color(EveningPaper.cream(isDark)))
        context.fill(Path { p in
            p.move(to: CGPoint(x: 36, y: 88)); p.addLine(to: CGPoint(x: 70, y: 66)); p.addLine(to: CGPoint(x: 104, y: 88)); p.closeSubpath()
        }, with: .color(EveningPaper.creamShade(isDark)))
    }

    private func toolboxPicture(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.blueLight, isDark)
        EveningPaper.shadow(context, x: 70, y: 89, width: 84)
        context.stroke(Path(roundedRect: CGRect(x: 54, y: 40, width: 32, height: 24), cornerRadius: 8), with: .color(EveningPaper.redShade(isDark)), lineWidth: 6)
        context.fill(Path(roundedRect: CGRect(x: 34, y: 55, width: 72, height: 34), cornerRadius: 6), with: .color(EveningPaper.red(isDark)))
        context.fill(Path(CGRect(x: 34, y: 66, width: 72, height: 4)), with: .color(EveningPaper.redShade(isDark)))
        context.fill(Path(roundedRect: CGRect(x: 62, y: 63, width: 16, height: 11), cornerRadius: 3), with: .color(EveningPaper.yellow(isDark)))
        // A butterfly has found nothing to fix either.
        var fly = context
        fly.translateBy(x: 98 + EveningPaper.drift(time, period: 6) * 9, y: 34 + EveningPaper.drift(time, period: 3.7, phase: 2) * 7)
        fly.rotate(by: .degrees(14))
        let flap = 0.35 + 0.65 * abs(sin(time * 7))
        fly.scaleBy(x: flap, y: 1)
        for side in [-1.0, 1] {
            fly.fill(Path(ellipseIn: CGRect(x: side * 6 - 6, y: -9, width: 12, height: 11)), with: .color(EveningPaper.yellow(isDark)))
            fly.fill(Path(ellipseIn: CGRect(x: side * 4.5 - 4.5, y: 0, width: 9, height: 8)), with: .color(EveningPaper.coral(isDark)))
        }
        fly.fill(Path(roundedRect: CGRect(x: -1, y: -7, width: 2, height: 14), cornerRadius: 1), with: .color(EveningPaper.ink(isDark)))
    }

    private func pinnedNote(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.blueLight, isDark)
        var c = context
        c.translateBy(x: 70, y: 22)
        c.rotate(by: .degrees(EveningPaper.drift(time, period: 5) * 3.5))
        c.fill(Path(roundedRect: CGRect(x: -30, y: 3, width: 64, height: 64), cornerRadius: 4), with: .color(.black.opacity(0.14)))
        c.fill(Path(roundedRect: CGRect(x: -32, y: 0, width: 64, height: 64), cornerRadius: 4), with: .color(EveningPaper.yellow(isDark)))
        c.fill(Path { p in
            p.move(to: CGPoint(x: 32, y: 48)); p.addLine(to: CGPoint(x: 16, y: 64)); p.addLine(to: CGPoint(x: 18, y: 50)); p.closeSubpath()
        }, with: .color(EveningPaper.yellowShade(isDark)))
        for (y, width) in [(20.0, 40.0), (31, 44), (42, 26)] {
            c.fill(Path(roundedRect: CGRect(x: -22, y: y, width: width, height: 4), cornerRadius: 2), with: .color(EveningPaper.ink(false).opacity(0.22)))
        }
        c.fill(Path(ellipseIn: CGRect(x: -7, y: -5, width: 14, height: 14)), with: .color(EveningPaper.redShade(isDark)))
        c.fill(Path(ellipseIn: CGRect(x: -6, y: -5, width: 10, height: 10)), with: .color(EveningPaper.red(isDark)))
    }

    private func paperPlane(_ context: GraphicsContext, _ time: Double, _ isDark: Bool) {
        halo(context, EveningPaper.coral, isDark)
        EveningPaper.shadow(context, x: 76, y: 89, width: 44, strength: 0.7)
        let bob = EveningPaper.drift(time, period: 4.6)
        var trail = Path()
        trail.move(to: CGPoint(x: 18, y: 76))
        trail.addCurve(to: CGPoint(x: 56, y: 58 + bob * 4), control1: CGPoint(x: 36, y: 90), control2: CGPoint(x: 34, y: 58))
        context.stroke(trail, with: .color(EveningPaper.coral(isDark)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [1, 7]))
        var c = context
        c.translateBy(x: 80 + EveningPaper.drift(time, period: 7) * 3, y: 48 + bob * 4)
        c.rotate(by: .degrees(-6 + EveningPaper.drift(time, period: 4.6, phase: 1.5) * 6))
        c.fill(Path { p in
            p.move(to: CGPoint(x: 36, y: -18)); p.addLine(to: CGPoint(x: -30, y: -6)); p.addLine(to: CGPoint(x: -6, y: 4)); p.closeSubpath()
        }, with: .color(EveningPaper.cream(isDark)))
        c.fill(Path { p in
            p.move(to: CGPoint(x: 36, y: -18)); p.addLine(to: CGPoint(x: -6, y: 4)); p.addLine(to: CGPoint(x: 8, y: 26)); p.closeSubpath()
        }, with: .color(EveningPaper.creamShade(isDark)))
        c.fill(Path { p in
            p.move(to: CGPoint(x: -6, y: 4)); p.addLine(to: CGPoint(x: -4, y: 18)); p.addLine(to: CGPoint(x: 1, y: 14)); p.closeSubpath()
        }, with: .color(EveningPaper.coral(isDark)))
    }
}
