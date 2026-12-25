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
}

/// What the room draws over the scene while a tool is out.
enum CareOverlayKind: Equatable {
    case pour(CareFamily)
    case sunbeam
}

/// The watering can, the bowl or the lamp while a hold lasts, with the meter
/// and its sweet spot; or the sunbeam being dragged.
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
                switch kind {
                case let .pour(family):
                    let held = hands.pourStart.map { timeline.date.timeIntervalSince($0) } ?? 0
                    pour(context, family: family, held: held, time: timeline.date.timeIntervalSinceReferenceDate)
                    meter(context, held: held, width: size.width)
                case .sunbeam:
                    sunbeam(context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pour(_ c: GraphicsContext, family: CareFamily, held: Double, time: Double) {
        let fill = min(held / PourOutcome.full, 1)
        switch family {
        case .plant:
            let can = CGPoint(x: ground.x + 92, y: ground.y - 128)
            var d = c
            d.translateBy(x: can.x, y: can.y)
            d.rotate(by: .degrees(reduceMotion ? 0 : -28 * min(held / PourOutcome.flows, 1)))
            d.fill(Path(roundedRect: CGRect(x: -18, y: -14, width: 40, height: 32), cornerRadius: 8), with: .color(SceneInk.water))
            d.stroke(Path { $0.move(to: CGPoint(x: -16, y: 2)); $0.addLine(to: CGPoint(x: -36, y: -10)) },
                     with: .color(SceneInk.water), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            d.stroke(Path(ellipseIn: CGRect(x: -6, y: -28, width: 30, height: 24)), with: .color(SceneInk.water), lineWidth: 5)
            guard held >= PourOutcome.flows, !reduceMotion else { break }
            for index in 0..<9 {
                let k = (time * 1.6 + Double(index) / 9).truncatingRemainder(dividingBy: 1)
                let x = can.x - 38 - 44 * k, y = can.y + 4 + (ground.y - can.y - 4) * k * k
                c.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y - 4, width: 5, height: 8)), with: .color(SceneInk.water.opacity(0.9)))
            }
        case .pet:
            let bowl = CGRect(x: ground.x + 56, y: ground.y - 18, width: 66, height: 20)
            let heap = 20 * fill
            c.fill(Path(ellipseIn: CGRect(x: bowl.minX + 8, y: bowl.minY - heap * 0.6, width: bowl.width - 16, height: max(heap, 2))),
                   with: .color(Color.brown))
            var body = Path()
            body.move(to: CGPoint(x: bowl.minX, y: bowl.minY))
            body.addQuadCurve(to: CGPoint(x: bowl.maxX, y: bowl.minY), control: CGPoint(x: bowl.midX, y: bowl.maxY + 20))
            body.closeSubpath()
            c.fill(body, with: .color(SceneInk.heart))
        case .egg:
            c.fill(
                Path(ellipseIn: CGRect(x: ground.x - 110, y: ground.y - 160, width: 220, height: 190)),
                with: .radialGradient(
                    Gradient(colors: [Color.orange.opacity(0.15 + 0.45 * fill), .clear]),
                    center: CGPoint(x: ground.x, y: ground.y - 60), startRadius: 0, endRadius: 110
                )
            )
        }
    }

    /// The meter, with the sweet spot marked on it.
    private func meter(_ c: GraphicsContext, held: Double, width: CGFloat) {
        let track = CGRect(x: width / 2 - 100, y: ground.y + 14, width: 200, height: 12)
        c.fill(Path(roundedRect: track.insetBy(dx: -3, dy: -3), cornerRadius: 9), with: .color(.black.opacity(0.35)))
        let low = PourOutcome.sweet.lowerBound / PourOutcome.full, high = PourOutcome.sweet.upperBound / PourOutcome.full
        c.fill(Path(CGRect(x: track.minX + 200 * low, y: track.minY, width: 200 * (high - low), height: 12)),
               with: .color(Color.green.opacity(0.55)))
        let fill = min(held / PourOutcome.full, 1)
        c.fill(Path(roundedRect: CGRect(x: track.minX, y: track.minY + 3, width: max(200 * fill, 4), height: 6), cornerRadius: 3),
               with: .color(.white))
    }

    private func sunbeam(_ c: GraphicsContext, size: CGSize) {
        let sun = hands.sun ?? CGPoint(x: size.width * 0.8, y: ground.y * 0.45)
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
