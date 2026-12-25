import SwiftUI

/// What a finger is doing in the room, as a plain reference: a gesture writes
/// it and the overlay's `TimelineView` reads it once a frame. Nothing here is
/// state, so nothing is invalidated per tick.
final class CareHands {
    let lean = HandLean()
    var pourStart: Date?
    /// Where the sunbeam is held, in the scene's points.
    var sun: CGPoint?
    /// How far a rub has gone in this touch, and where it was last.
    var rubbed: CGFloat = 0
    var rubLast: CGPoint?
    var rubDone = false

    func forgetRub() {
        rubbed = 0
        rubLast = nil
        rubDone = false
    }

    /// The window's width and soil line, for the sun the slider moves.
    var window: (width: CGFloat, ground: CGFloat)?
}

/// What is drawn over the scene while something is being given.
enum CareOverlayKind: Equatable {
    /// Out in the room: still until held.
    case pour(FeedKit)
    /// Today's one tap: it pours by itself from this moment.
    case shower(FeedKit, since: Date)
    case sunbeam
}

/// Where a watering has got to: every part from 0 to 1.
private struct Watering {
    /// Off the sill and over the pot.
    var lift = 1.0
    var tip = 0.0
    /// The front of the water on its way down, and its end once it stops.
    var head = 0.0
    var tail = 0.0
    var wet = 0.0

    /// A hold: tipped at once, for as long as it lasts.
    init(held: Double, reduceMotion: Bool) {
        guard held > 0 else { return }
        tip = reduceMotion ? 1 : Self.part(held, 0, 0.12)
        head = reduceMotion ? 1 : Self.part(held, 0.05, 0.18)
        wet = min(held / PourOutcome.full, 1)
    }

    /// One tap: picked up, poured and put back.
    init(age: Double, reduceMotion: Bool) {
        guard !reduceMotion else {
            tip = 1
            head = 1
            wet = 1
            return
        }
        lift = Ink.smooth(Self.part(age, 0, 0.26)) * (1 - Ink.smooth(Self.part(age, 1.4, 0.28)))
        tip = Self.part(age, 0.2, 0.14) * (1 - Self.part(age, 1.26, 0.14))
        head = Self.part(age, 0.28, 0.2)
        tail = Self.part(age, 1.2, 0.2)
        wet = Self.part(age, 0.5, 0.6) * (1 - Self.part(age, 1.4, 0.3))
    }

    private static func part(_ time: Double, _ start: Double, _ length: Double) -> Double {
        min(max((time - start) / length, 0), 1)
    }
}

extension SceneLayout {
    /// Where the can stands: -1 left of Nestie, 1 right, `nil` not out.
    var canSide: Double? {
        left == DecorItem.wateringCan.rawValue ? -1 : right == DecorItem.wateringCan.rawValue ? 1 : nil
    }

    /// The scene while the can is in somebody's hand: not on the sill as well.
    func lifting(_ isLifted: Bool) -> SceneLayout {
        guard isLifted, let canSide else { return self }
        var layout = self
        if canSide < 0 { layout.left = nil } else { layout.right = nil }
        return layout
    }

    /// The can's foot, in the window's points.
    func canHome(ground: CGPoint, scale: CGFloat) -> CGPoint? {
        canSide.map { CGPoint(x: ground.x + $0 * SceneSpace.floorOffset * scale, y: ground.y + (SceneSpace.floor - SceneSpace.soil) * scale) }
    }
}

/// The colours of a day, dawn to dusk, for the sun tool.
enum CareSky {
    static let hours: [Color] = [Ink.color(0x34457F), Ink.color(0xF4B9A7), Ink.color(0x8FD0EE), Ink.color(0xF7D9A0), Ink.color(0xD67F80)]
    static let track = LinearGradient(colors: hours, startPoint: .leading, endPoint: .trailing)
    /// Where the light is just right.
    static let sweet: ClosedRange<Double> = 0.58...0.8
}

/// The watering can, the bowl or the lamp while a hold lasts (its
/// meter is on the tool card); or the sunbeam being dragged.
struct CareOverlay: View {
    let hands: CareHands
    let kind: CareOverlayKind
    /// The soil's (or floor's) line and the middle, in the scene's points.
    let ground: CGPoint
    /// Nothing on it is moving, so no frames are asked for.
    let isStill: Bool
    /// Points to one of the scene's units.
    var scale: CGFloat = 1
    /// Where the can stands on the sill, when the house has it out: the one
    /// that pours is that one, picked up (`SceneLayout.lifting`).
    var home: CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill || scenePhase != .active)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                switch kind {
                case let .pour(kit):
                    let held = hands.pourStart.map { timeline.date.timeIntervalSince($0) } ?? 0
                    pour(context, kit: kit, held: held, time: time)
                case let .shower(kit, since):
                    // Tipped, poured and lifted away again.
                    let age = timeline.date.timeIntervalSince(since)
                    if kit == .can {
                        can(context, Watering(age: age, reduceMotion: reduceMotion), time: time)
                        return
                    }
                    var c = context
                    c.opacity = min(age / 0.15, 1) * max(0, min((1.7 - age) / 0.3, 1))
                    pour(c, kit: kit, held: min(age, 1.4), time: time)
                case .sunbeam:
                    sunbeam(context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pour(_ c: GraphicsContext, kit: FeedKit, held: Double, time: Double) {
        let fill = min(held / PourOutcome.full, 1)
        let tipped = min(held / PourOutcome.flows, 1)
        let flowing = held >= PourOutcome.flows && !reduceMotion
        switch kit {
        case .can:
            can(c, Watering(held: held, reduceMotion: reduceMotion), time: time)
        case .bag, .bucket, .seeds:
            let bowl = CGRect(x: ground.x + 56, y: ground.y - 18, width: 66, height: 20)
            let heap = 20 * fill
            let food = kit == .bucket ? Ink.color(0x9FC0D8) : kit == .seeds ? Ink.color(0xE0A768) : Color.brown
            c.fill(Path(ellipseIn: CGRect(x: bowl.minX + 8, y: bowl.minY - heap * 0.6, width: bowl.width - 16, height: max(heap, 2))),
                   with: .color(food))
            var body = Path()
            body.move(to: CGPoint(x: bowl.minX, y: bowl.minY))
            body.addQuadCurve(to: CGPoint(x: bowl.maxX, y: bowl.minY), control: CGPoint(x: bowl.midX, y: bowl.maxY + 20))
            body.closeSubpath()
            c.fill(body, with: .color(SceneInk.heart))
            var d = c
            d.translateBy(x: bowl.maxX + 2, y: ground.y - 92)
            d.rotate(by: .degrees(reduceMotion ? -100 : -118 * tipped))
            container(d, kit: kit)
            guard flowing else { break }
            for index in 0..<8 {
                let k = (time * 2 + Double(index) / 8).truncatingRemainder(dividingBy: 1)
                let x = bowl.maxX - 16 - 24 * k, y = ground.y - 74 + 56 * k * k
                c.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 2.5, width: 6, height: 5)), with: .color(food))
            }
        case .bottle:
            var d = c
            d.translateBy(x: ground.x + 64, y: ground.y - 62)
            d.rotate(by: .degrees(reduceMotion ? -55 : -70 * tipped))
            d.fill(Path(roundedRect: CGRect(x: -16, y: -46, width: 32, height: 62), cornerRadius: 10), with: .color(Ink.color(0xD8E9F8)))
            let milk = 52 * (1 - 0.75 * fill)
            d.fill(Path(roundedRect: CGRect(x: -13, y: 13 - milk, width: 26, height: milk), cornerRadius: 7), with: .color(.white))
            d.fill(Path(CGRect(x: -15, y: 15, width: 30, height: 9)), with: .color(Ink.color(0x2B4A9E)))
            d.fill(Path(ellipseIn: CGRect(x: -7, y: 20, width: 14, height: 18)), with: .color(Ink.color(0xF2A394)))
        case .lamp:
            c.fill(
                Path(ellipseIn: CGRect(x: ground.x - 110, y: ground.y - 160, width: 220, height: 190)),
                with: .radialGradient(
                    Gradient(colors: [Color.orange.opacity(0.15 + 0.45 * fill), .clear]),
                    center: CGPoint(x: ground.x, y: ground.y - 60), startRadius: 0, endRadius: 110
                )
            )
            var shade = Path()
            shade.move(to: CGPoint(x: ground.x - 12, y: ground.y - 176))
            shade.addLine(to: CGPoint(x: ground.x + 12, y: ground.y - 176))
            shade.addLine(to: CGPoint(x: ground.x + 34, y: ground.y - 144))
            shade.addLine(to: CGPoint(x: ground.x - 34, y: ground.y - 144))
            shade.closeSubpath()
            c.fill(shade, with: .color(SceneInk.heart))
            c.fill(Path(ellipseIn: CGRect(x: ground.x - 9, y: ground.y - 150, width: 18, height: 18)), with: .color(SceneInk.sun))
        }
    }

    /// The can off the sill, tipped over the pot, with fine arcs of water from
    /// its rose, the soil darkening and little hops where they land.
    private func can(_ c: GraphicsContext, _ w: Watering, time: Double) {
        let s = Double(scale)
        // It pours from the side it stands on, spout to the plant.
        let side = (home?.x ?? ground.x + 1) < ground.x ? -1.0 : 1.0
        let rest = home ?? CGPoint(x: ground.x + side * 150 * s, y: ground.y - 84 * s)
        let pose = CGPoint(x: ground.x + side * 78 * s, y: ground.y - 92 * s)
        let hop = sin(w.lift * .pi) * 26 * s
        let at = CGPoint(x: Ink.lerp(rest.x, pose.x, w.lift), y: Ink.lerp(rest.y - (home == nil ? 0 : 12 * s), pose.y, w.lift) - hop)
        let size = Ink.lerp(home == nil ? 0.8 : 0.62, 0.9, w.lift) * s
        // On the sill the spout points to the right; on the right-hand side it
        // turns round on the way up.
        let facing = side < 0 || home == nil ? 1 : Ink.lerp(-1, 1, w.lift)
        let angle = -30 * w.tip * .pi / 180

        if w.wet > 0 {
            c.fill(
                Path(ellipseIn: CGRect(x: ground.x - 26 * s, y: ground.y - 4 * s, width: 52 * s, height: 8 * s)),
                with: .color(Ink.color(0x2A1730).opacity(0.3 * w.wet))
            )
        }
        if w.head > w.tail {
            let tip = CGPoint(x: -51, y: -19)
            let mouth = CGPoint(
                x: at.x + side * (tip.x * cos(angle) - tip.y * sin(angle)) * size,
                y: at.y + (tip.x * sin(angle) + tip.y * cos(angle)) * size
            )
            for (index, landing) in Self.landings.enumerated() {
                let spread = Double(index) - 3
                let from = CGPoint(x: mouth.x + spread * 1.1 * s, y: mouth.y + spread * 0.9 * s * side)
                let to = CGPoint(x: ground.x + landing.x * s, y: ground.y + landing.y * s)
                let arc = Path { p in
                    p.move(to: from)
                    p.addQuadCurve(to: to, control: CGPoint(x: Ink.lerp(from.x, to.x, landing.bend), y: from.y - landing.bend * 6 * s))
                }.trimmedPath(from: w.tail, to: w.head)
                // Water, then light running down it.
                c.stroke(arc, with: .color(SceneInk.water.opacity(0.8)), style: StrokeStyle(lineWidth: landing.width * s, lineCap: .round))
                c.stroke(arc, with: .color(.white.opacity(0.75)), style: StrokeStyle(
                    lineWidth: landing.width * 0.5 * s, lineCap: .round, dash: [5 * s, 15 * s],
                    dashPhase: reduceMotion ? 0 : -(time * 230 + Double(index) * 7).truncatingRemainder(dividingBy: 20) * s
                ))
                guard w.head >= 1, !reduceMotion else { continue }
                // Two beads hop off the soil from every arc, out of step.
                for bead in 0..<2 {
                    let k = (time * 2.6 + Double(index) * 0.37 + Double(bead) * 0.5).truncatingRemainder(dividingBy: 1)
                    let way = (bead == 0 ? -1.0 : 1.0) * (5 + Double(index % 3) * 2)
                    let r = 1.5 * (1 - k * 0.6) * s
                    c.fill(
                        Path(ellipseIn: CGRect(x: to.x + way * k * s - r, y: to.y - 34 * k * (1 - k) * s - r, width: r * 2, height: r * 2)),
                        with: .color(SceneInk.water.opacity(1 - k))
                    )
                }
            }
        }

        var d = c
        d.opacity = home == nil ? w.lift : 1
        d.translateBy(x: at.x, y: at.y)
        d.scaleBy(x: size * side * facing, y: size)
        d.rotate(by: .radians(angle))
        Self.canBody(d)
    }

    /// Where each arc of water comes down, how far it carries before it falls
    /// and how thick it is: no two alike, or they read as a comb.
    private static let landings: [(x: Double, y: Double, bend: Double, width: Double)] = [
        (-25, -1.5, 0.82, 1.4), (-15, 1, 0.68, 2), (-9, -1, 0.8, 1.3), (-1, 1.5, 0.62, 2.2), (6, -1.5, 0.76, 1.5), (15, 0.5, 0.6, 1.8), (21, -1, 0.72, 1.2),
    ]

    /// The sill's can seen closer, about its middle, spout to the left.
    nonisolated static func canBody(_ c: GraphicsContext) {
        let tin = GraphicsContext.Shading.color(SceneInk.can)
        let shade = GraphicsContext.Shading.color(Ink.color(0x5C919E))
        let light = GraphicsContext.Shading.color(Ink.color(0xA8D2DC))
        c.stroke(Path { p in
            p.move(to: CGPoint(x: -8, y: -17))
            p.addCurve(to: CGPoint(x: 21, y: 6), control1: CGPoint(x: -4, y: -46), control2: CGPoint(x: 46, y: -34))
        }, with: shade, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        c.fill(Path { p in
            p.move(to: CGPoint(x: -17, y: 14)); p.addLine(to: CGPoint(x: -47, y: -18))
            p.addLine(to: CGPoint(x: -42, y: -23)); p.addLine(to: CGPoint(x: -17, y: -2)); p.closeSubpath()
        }, with: shade)
        var rose = c
        rose.translateBy(x: -47, y: -22)
        rose.rotate(by: .degrees(-44))
        rose.fill(Path(ellipseIn: CGRect(x: -10, y: -4.5, width: 20, height: 9)), with: tin)
        rose.fill(Path(ellipseIn: CGRect(x: -8, y: -4.5, width: 16, height: 5)), with: light)
        c.fill(Path { p in
            p.move(to: CGPoint(x: -18, y: -17)); p.addLine(to: CGPoint(x: 18, y: -17))
            p.addLine(to: CGPoint(x: 22, y: 15)); p.addQuadCurve(to: CGPoint(x: 18, y: 19), control: CGPoint(x: 22, y: 19))
            p.addLine(to: CGPoint(x: -18, y: 19)); p.addQuadCurve(to: CGPoint(x: -22, y: 15), control: CGPoint(x: -22, y: 19))
            p.closeSubpath()
        }, with: tin)
        c.fill(Path(CGRect(x: -20.5, y: 5, width: 41, height: 4)), with: shade)
        c.fill(Path(roundedRect: CGRect(x: -13, y: -10, width: 5, height: 12), cornerRadius: 2.5), with: light)
        c.fill(Path(ellipseIn: CGRect(x: -18, y: -21, width: 36, height: 8)), with: shade)
        c.fill(Path(ellipseIn: CGRect(x: -14, y: -19.5, width: 28, height: 5)), with: .color(SceneInk.water))
    }

    /// The bag, the bucket or the seed packet, drawn about its middle.
    private func container(_ c: GraphicsContext, kit: FeedKit) {
        switch kit {
        case .bucket:
            c.stroke(Path { $0.addArc(center: CGPoint(x: 0, y: -18), radius: 22, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) },
                     with: .color(Ink.color(0x6B2852)), lineWidth: 3)
            c.fill(Path { p in
                p.move(to: CGPoint(x: -24, y: -18)); p.addLine(to: CGPoint(x: 24, y: -18))
                p.addLine(to: CGPoint(x: 18, y: 24)); p.addLine(to: CGPoint(x: -18, y: 24)); p.closeSubpath()
            }, with: .color(Ink.color(0xF2B632)))
        case .seeds:
            c.fill(Path(roundedRect: CGRect(x: -20, y: -28, width: 40, height: 54), cornerRadius: 5), with: .color(Ink.color(0xBFE3CF)))
            c.fill(Path(CGRect(x: -22, y: -30, width: 44, height: 9)), with: .color(Ink.color(0x6B2852)))
            c.fill(Path(ellipseIn: CGRect(x: -7, y: -10, width: 14, height: 20)), with: .color(Ink.color(0x6B3A2A)))
        default:
            c.fill(Path(roundedRect: CGRect(x: -22, y: -28, width: 44, height: 56), cornerRadius: 6), with: .color(Ink.color(0xC93F29)))
            c.fill(Path(CGRect(x: -22, y: -12, width: 44, height: 24)), with: .color(Ink.color(0xFFF3DC)))
            c.fill(Path(ellipseIn: CGRect(x: -12, y: -6, width: 18, height: 12)), with: .color(Ink.color(0x2B4A9E)))
            c.fill(Path { p in
                p.move(to: CGPoint(x: 4, y: 0)); p.addLine(to: CGPoint(x: 14, y: -7)); p.addLine(to: CGPoint(x: 14, y: 7)); p.closeSubpath()
            }, with: .color(Ink.color(0x2B4A9E)))
        }
    }

    private func sunbeam(_ c: GraphicsContext, size: CGSize) {
        let sun = hands.sun ?? CGPoint(x: size.width * 0.8, y: ground.y * 0.45)
        // The day goes by with the sun: the sky takes its colour.
        let day = min(max((sun.x / size.width - 0.1) / 0.8, 0), 1)
        let hours = CareSky.hours
        let at = day * Double(hours.count - 1)
        let low = min(Int(at), hours.count - 2)
        let mix = at - Double(low)
        let rect = Path(CGRect(origin: .zero, size: size))
        c.fill(rect, with: .color(hours[low].opacity(0.3 * (1 - mix))))
        c.fill(rect, with: .color(hours[low + 1].opacity(0.3 * mix)))
        var beam = Path()
        beam.move(to: CGPoint(x: sun.x - 10, y: sun.y))
        beam.addLine(to: CGPoint(x: ground.x - 56, y: ground.y))
        beam.addLine(to: CGPoint(x: ground.x + 56, y: ground.y))
        beam.addLine(to: CGPoint(x: sun.x + 10, y: sun.y))
        beam.closeSubpath()
        c.fill(beam, with: .color(Color.yellow.opacity(0.18)))
        c.fill(Path(ellipseIn: CGRect(x: sun.x - 44, y: sun.y - 44, width: 88, height: 88)),
               with: .radialGradient(Gradient(colors: [Color.yellow.opacity(0.9), .clear]), center: sun, startRadius: 4, endRadius: 44))
        c.fill(Path(ellipseIn: CGRect(x: sun.x - 17, y: sun.y - 17, width: 34, height: 34)), with: .color(SceneInk.sun))
    }
}
