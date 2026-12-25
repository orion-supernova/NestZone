import SwiftUI

/// Something the scene does back when it is touched: which act, where (in
/// scene units) and since when. A pure function of its age, so a frame can be
/// skipped and nothing jumps, and nothing runs once it is over.
struct ScenePlay: Identifiable, Equatable {
    enum Kind: Equatable {
        case sun, moon, shootingStar, cloud, fireflies, butterflies, garland, notes, drift
        case curtain(left: Bool)
        case floor(DecorItem)

        var duration: Double {
            switch self {
            case .shootingStar: 1.1
            case .sun, .moon: 1.3
            case .curtain: 1.6
            case .cloud: 2.4
            default: 1.8
            }
        }
    }

    enum Hit: Equatable {
        case nestie
        case thing(Kind, x: Double, y: Double)
    }

    let id: Int
    let kind: Kind
    let x: Double
    let y: Double
    let at: Date

    /// What is under a finger. The order is front to back: a thing on the sill
    /// before her, her before the sky.
    static func hit(_ point: CGPoint, frame: SceneFrame, width: Double, subject: Double) -> Hit {
        let center = width / 2
        for (raw, x) in [(frame.layout.left, center - SceneSpace.floorOffset), (frame.layout.right, center + SceneSpace.floorOffset)] {
            if let raw, let item = DecorItem(rawValue: raw), abs(point.x - x) < 34, point.y > SceneSpace.floor - 70 {
                return .thing(.floor(item), x: x, y: SceneSpace.floor)
            }
        }
        if abs(point.x - center) < 82, point.y > SceneSpace.floor - subject - 14, point.y < SceneSpace.floor + 14 {
            return .nestie
        }
        let (sunX, sunY) = ScenePainter.sunSpot(width: width, frame: frame)
        if hypot(point.x - sunX, point.y - sunY) < 34 {
            let isDay = frame.hour >= 6 && frame.hour < 20
            return .thing(isDay ? .sun : .moon, x: sunX, y: sunY)
        }
        if frame.layout.sky == DecorItem.windowsill.rawValue, point.x < 70 || point.x > width - 70, point.y < 330 {
            return .thing(.curtain(left: point.x < center), x: point.x, y: point.y)
        }
        if frame.layout.above != nil, point.y > frame.lift, point.y < frame.lift + 96 {
            return .thing(.garland, x: point.x, y: point.y)
        }
        if point.y > SceneSpace.soil - 60 {
            return .thing(frame.day > 0.5 ? .butterflies : .fireflies, x: point.x, y: point.y)
        }
        return .thing(frame.day > 0.5 ? .cloud : .shootingStar, x: point.x, y: point.y)
    }
}

/// The answers, over the scene. It is there only while something is playing.
struct ScenePlayLayer: View {
    let plays: [ScenePlay]
    let frame: SceneFrame
    let seed: String
    let headroom: CGFloat
    let footroom: CGFloat
    let paused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let confetti: [UInt32] = [0xFFD45A, 0xFF6B9A, 0x8BD3FF, 0xA7F3D0, 0xC4A7FF]

    var body: some View {
        TimelineView(.animation(minimumInterval: EffectsBudget.interval(fps: 30), paused: paused)) { timeline in
            Canvas { context, size in
                let scale = max(size.height - headroom - footroom, 1) / SceneSpace.height
                var c = context
                c.translateBy(x: 0, y: headroom)
                c.scaleBy(x: scale, y: scale)
                let painter = ScenePainter(frame: frame, width: size.width / scale, seed: seed)
                for play in plays {
                    let age = timeline.date.timeIntervalSince(play.at)
                    guard age >= 0, age < play.kind.duration else { continue }
                    // Reduce Motion: the thing lights where it was touched and
                    // fades; nothing travels.
                    if reduceMotion {
                        c.glow(play.x, play.y, 30, Color.white.opacity(0.6 * (1 - age / play.kind.duration)))
                    } else {
                        draw(play, age: age, in: c, painter: painter)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ play: ScenePlay, age: Double, in c: GraphicsContext, painter: ScenePainter) {
        let t = age / play.kind.duration
        let fade = 1 - t * t
        let x = play.x, y = play.y
        var r = Ink.Random("play-\(play.id)")
        switch play.kind {
        case .sun:
            c.glow(x, y, 30 + 60 * Ink.ease(t), Ink.color(0xFFD68C, 0.7 * fade))
            var rays = Path()
            for i in 0..<10 {
                let a = Double(i) / 10 * .pi * 2 + age * 1.6
                let from = 18 + 6 * Ink.ease(t), to = from + 14 * sin(t * .pi)
                rays.move(to: CGPoint(x: x + cos(a) * from, y: y + sin(a) * from))
                rays.addLine(to: CGPoint(x: x + cos(a) * to, y: y + sin(a) * to))
            }
            c.stroke(rays, with: .color(SceneInk.sun.opacity(fade)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        case .moon:
            c.stroke(Path(ellipseIn: CGRect(x: x - 14 - 30 * t, y: y - 14 - 30 * t, width: 28 + 60 * t, height: 28 + 60 * t)),
                     with: .color(Color.white.opacity(0.6 * fade)), lineWidth: 2)
            for i in 0..<3 {
                let k = t - Double(i) * 0.16
                guard k > 0 else { continue }
                let size = 6 + 5 * k
                let zx = x + 12 + 30 * k + sin(k * 8) * 4, zy = y - 4 + 44 * k
                var z = Path()
                z.move(to: CGPoint(x: zx, y: zy)); z.addLine(to: CGPoint(x: zx + size, y: zy))
                z.addLine(to: CGPoint(x: zx, y: zy + size)); z.addLine(to: CGPoint(x: zx + size, y: zy + size))
                c.stroke(z, with: .color(Color.white.opacity(fade)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        case .shootingStar:
            let dx = 130.0 * (x < painter.center ? 1 : -1), dy = 50.0
            let head = CGPoint(x: x + dx * Ink.ease(t), y: y + dy * Ink.ease(t))
            let tail = CGPoint(x: x + dx * Ink.ease(max(0, t - 0.25)), y: y + dy * Ink.ease(max(0, t - 0.25)))
            var streak = Path()
            streak.move(to: tail); streak.addLine(to: head)
            c.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, Color.white.opacity(fade)]), startPoint: tail, endPoint: head),
                     style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            c.glow(head.x, head.y, 10, Color.white.opacity(0.7 * fade))
            for _ in 0..<5 {
                let a = r.next() * 6.28, d = 6 + 22 * t * r.next()
                c.circle(x + cos(a) * d, y + sin(a) * d, 1.5, .color(Color.white.opacity(fade)))
            }
        case .cloud:
            let drift = 46 * Ink.ease(t), grow = min(age / 0.25, 1)
            for (dx, dy, rr) in [(-16.0, 3.0, 11.0), (0, -5, 15), (17, 2, 12), (2, 6, 13)] {
                c.circle(x + dx + drift, y + dy, rr * grow, .color(Color.white.opacity(0.85 * fade)))
            }
            for (i, side) in [-1.0, 1].enumerated() {
                let bx = x + side * (18 + 70 * t), by = y - 8 - 40 * t - Double(i) * 10
                let flap = 5 * sin(age * 14 + Double(i))
                var bird = Path()
                bird.move(to: CGPoint(x: bx - 8, y: by - flap))
                bird.addQuadCurve(to: CGPoint(x: bx, y: by), control: CGPoint(x: bx - 4, y: by - 4))
                bird.addQuadCurve(to: CGPoint(x: bx + 8, y: by - flap), control: CGPoint(x: bx + 4, y: by - 4))
                c.stroke(bird, with: .color(Ink.color(0x3B2A3E, fade)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        case .fireflies:
            for i in 0..<10 {
                let a = r.next() * 6.28 + age * (i.isMultiple(of: 2) ? 2.2 : -1.8), d = (12 + 60 * r.next()) * Ink.ease(t)
                c.glow(x + cos(a) * d, y + sin(a) * d * 0.7 - 20 * t, 9, Ink.color(0xFFF096, fade))
                c.circle(x + cos(a) * d, y + sin(a) * d * 0.7 - 20 * t, 1.6, .color(Ink.color(0xFFF096, fade)))
            }
        case .butterflies:
            for i in 0..<4 {
                let dx = r.between(-60, 60), dy = r.between(50, 110), phase = r.next() * 6
                let px = x + dx * t + sin(age * 5 + phase) * 8, py = y - dy * Ink.ease(t)
                let flap = 0.25 + 0.75 * abs(sin(age * 13 + phase))
                var b = c
                b.translateBy(x: px, y: py)
                let color = Ink.color(Self.confetti[i % Self.confetti.count], fade)
                for side in [-1.0, 1] {
                    b.ellipse(side * 4 * flap, -2, 4.5 * flap, 5, .color(color))
                    b.ellipse(side * 3 * flap, 3, 3 * flap, 3.2, .color(color))
                }
                b.fill(Path(CGRect(x: -0.6, y: -4, width: 1.2, height: 8)), with: .color(Ink.color(0x28191E, fade)))
            }
        case .garland:
            fall(in: c, x: x, y: y, age: age, fade: fade, random: &r)
        case .notes:
            for i in 0..<4 {
                let k = t * 1.4 - Double(i) * 0.14
                guard k > 0, k < 1 else { continue }
                let side = i.isMultiple(of: 2) ? -1.0 : 1
                let px = x + side * (14 + 34 * k) + sin(k * 9) * 5, py = y - 14 - 76 * k
                let ink = Ink.color(Self.confetti[i % Self.confetti.count], 1 - k * k)
                c.ellipse(px, py, 4.5, 3.5, .color(ink))
                var stem = Path()
                stem.move(to: CGPoint(x: px + 4, y: py)); stem.addLine(to: CGPoint(x: px + 4, y: py - 14))
                stem.addQuadCurve(to: CGPoint(x: px + 10, y: py - 8), control: CGPoint(x: px + 10, y: py - 13))
                c.stroke(stem, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        case .drift:
            for i in 0..<8 {
                let dx = r.between(-60, 60), spin = r.between(-4, 4), lift = r.between(20, 60)
                var leaf = c
                leaf.translateBy(x: x + dx * Ink.ease(t), y: y - lift * sin(t * .pi * 0.7) + 90 * t * t)
                leaf.rotate(by: .radians(spin * age + Double(i)))
                leaf.fill(Path { p in
                    p.move(to: CGPoint(x: -6, y: 0))
                    p.addQuadCurve(to: CGPoint(x: 6, y: 0), control: CGPoint(x: 0, y: -7))
                    p.addQuadCurve(to: CGPoint(x: -6, y: 0), control: CGPoint(x: 0, y: 7))
                }, with: .color(Ink.hsl(i.isMultiple(of: 2) ? 120 : 96, 40, 46, fade)))
            }
        case let .curtain(left):
            // The same curtain, sheared about its rod, swinging to a stop.
            let swing = 0.075 * sin(age * 9) * (1 - t) * (1 - t)
            var panel = c
            if !left {
                panel.translateBy(x: painter.width, y: 0)
                panel.scaleBy(x: -1, y: 1)
            }
            panel.concatenate(CGAffineTransform(a: 1, b: 0, c: swing, d: 1, tx: -swing * 8, ty: 0))
            let look = left ? painter.lamp : painter.lamp.lit(from: CGPoint(x: -painter.lamp.L.x, y: painter.lamp.L.y))
            painter.curtain(panel, in: look, tone: painter.hue(0xA9C3AE, dim: 0.85))
        case let .floor(item):
            // It swells from its own foot and settles, so the copy covers the
            // one painted underneath.
            let swell = max(0, Ink.settle(age, amplitude: 0.3, frequency: 13, damping: 4))
            var copy = c
            copy.translateBy(x: x, y: y)
            copy.scaleBy(x: 1 + swell * 0.6, y: 1 + swell)
            copy.translateBy(x: -x, y: -y)
            painter.floorItem(copy, item, x: x, y: y)
            give(item, in: c, x: x, y: y, age: age, t: t, random: &r)
        }
    }

    /// What comes out of the thing on the sill.
    private func give(_ item: DecorItem, in c: GraphicsContext, x: Double, y: Double, age: Double, t: Double, random r: inout Ink.Random) {
        let fade = 1 - t * t
        switch item {
        case .wateringCan:
            for i in 0..<10 {
                let k = (t * 1.6 + Double(i) / 10).truncatingRemainder(dividingBy: 1)
                c.ellipse(x + 27 + 24 * k, y - 30 + 30 * k * k, 1.7, 2.8, .color(SceneInk.water.opacity(fade)))
            }
        case .paperLantern, .ramadanLantern, .oilLamps, .kinara, .menorah, .pumpkin:
            c.glow(x, y - 18, 40 + 24 * sin(t * .pi), SceneInk.glow.opacity(0.7 * fade))
            for _ in 0..<6 {
                let dx = r.between(-22, 22), up = r.between(30, 70)
                c.circle(x + dx * t, y - 24 - up * Ink.ease(t), 1.8, .color(SceneInk.flame.opacity(fade)))
            }
        case .giftBox, .candyBowl, .bouquet, .eggBasket, .marigolds, .sabzeh, .pomegranates:
            fall(in: c, x: x, y: y - 90, age: age, fade: fade, random: &r)
        case .birdFeeder:
            let px = x + 70 * t * (t + 0.2), py = y - 46 - 70 * Ink.ease(t)
            let flap = 6 * sin(age * 24)
            c.ellipse(px, py, 6, 4.5, .color(Ink.color(0x8A6B50, fade)))
            c.ellipse(px + 1, py + 1, 4, 3, .color(Ink.color(0xE8673C, fade)))
            c.stroke(Path { $0.move(to: CGPoint(x: px - 2, y: py - 2)); $0.addLine(to: CGPoint(x: px - 9, y: py - 4 - flap)) },
                     with: .color(Ink.color(0x6E5642, fade)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        default:
            for _ in 0..<8 {
                let a = r.next() * 6.28, d = (14 + 26 * r.next()) * Ink.ease(t)
                c.circle(x + cos(a) * d, y - 22 + sin(a) * d, 2.2, .color(Ink.color(0xFFD45A, fade)))
            }
        }
    }

    /// A little shower of paper.
    private func fall(in c: GraphicsContext, x: Double, y: Double, age: Double, fade: Double, random r: inout Ink.Random) {
        for i in 0..<16 {
            let vx = r.between(-60, 60), vy = r.between(-60, 10), spin = r.between(-8, 8)
            var bit = c
            bit.translateBy(x: x + vx * age * 0.8, y: y + vy * age + 90 * age * age)
            bit.rotate(by: .radians(spin * age))
            bit.fill(Path(CGRect(x: -3, y: -2, width: 6, height: 4)), with: .color(Ink.color(Self.confetti[i % Self.confetti.count], fade)))
        }
    }
}
