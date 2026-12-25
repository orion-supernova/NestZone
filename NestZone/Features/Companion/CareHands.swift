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
            let can = CGPoint(x: ground.x + 92, y: ground.y - 128)
            var d = c
            d.translateBy(x: can.x, y: can.y)
            d.rotate(by: .degrees(reduceMotion ? 0 : -28 * tipped))
            d.fill(Path(roundedRect: CGRect(x: -18, y: -14, width: 40, height: 32), cornerRadius: 8), with: .color(SceneInk.water))
            d.stroke(Path { $0.move(to: CGPoint(x: -16, y: 2)); $0.addLine(to: CGPoint(x: -36, y: -10)) },
                     with: .color(SceneInk.water), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            d.stroke(Path(ellipseIn: CGRect(x: -6, y: -28, width: 30, height: 24)), with: .color(SceneInk.water), lineWidth: 5)
            guard flowing else { break }
            for index in 0..<9 {
                let k = (time * 1.6 + Double(index) / 9).truncatingRemainder(dividingBy: 1)
                let x = can.x - 38 - 44 * k, y = can.y + 4 + (ground.y - can.y - 4) * k * k
                c.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y - 4, width: 5, height: 8)), with: .color(SceneInk.water.opacity(0.9)))
            }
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
