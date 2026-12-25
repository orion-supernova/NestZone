import SwiftUI

/// Where a visitor is, in scene units. Pure, so the drawing and the finger
/// agree: what is tapped is what was painted.
enum VisitorSpot {
    static let arrival = 1.8

    /// Its resting place: to one side or the other, never over the face in the
    /// middle. The server's seed picks the side and a little of the height.
    static func rest(_ visitor: Visitor, seed: UInt32, width: Double) -> CGPoint {
        let right = seed & 1 == 0
        let jitter = Double((seed >> 1) % 100) / 100
        let side = max(width / 2 - (132 + jitter * 24), 26)
        let x = right ? width - side : side
        let y: Double = switch visitor {
        case .butterfly: 138 + jitter * 40
        case .firefly: 160 + jitter * 50
        case .bumblebee: 190 + jitter * 30
        case .robin: SceneSpace.floor - 22
        case .ladybird: SceneSpace.floor - 9
        case .snail: SceneSpace.floor - 8
        }
        return CGPoint(x: x, y: y)
    }

    static func here(_ visits: [NestieVisit], at date: Date) -> [(Visitor, NestieVisit)] {
        visits.compactMap { visit in
            guard visit.isHere(at: date), let visitor = Visitor(rawValue: visit.id) else { return nil }
            return (visitor, visit)
        }
    }

    /// The visit under a finger, told apart by who and since when. A firefly
    /// that is not out (the sky is still light) cannot be tapped.
    static func hit(_ point: CGPoint, visits: [NestieVisit], at date: Date, width: Double, dark: Bool) -> NestieVisit? {
        here(visits, at: date).first { visitor, visit in
            let spot = rest(visitor, seed: visit.seed, width: width)
            return (visitor != .firefly || dark) && hypot(point.x - spot.x, point.y - spot.y) < 30
        }?.1
    }
}

/// The visit that was tapped, and when.
struct VisitorTap: Equatable {
    var id: String
    var from: Date
    var at: Date
}

extension ScenePainter {
    /// Whoever is dropping by. Each comes in once, from the nearer edge, and
    /// then keeps to its spot; a tap gets a hop and nothing else.
    func visitors(_ c: GraphicsContext, _ visits: [NestieVisit], now: Date, at date: Date, since: Date, tapped: VisitorTap?) {
        let still = frame.reduceMotion
        for (visitor, visit) in VisitorSpot.here(visits, at: now) {
            if visitor == .firefly, day > 0.35 { continue }
            let rest = VisitorSpot.rest(visitor, seed: visit.seed, width: width)
            let arrived = still ? 1 : Ink.ease(min(date.timeIntervalSince(since) / VisitorSpot.arrival, 1))
            let from = rest.x > center ? width + 30 : -30
            var x = Ink.lerp(from, rest.x, arrived), y = rest.y
            let flies = visitor == .butterfly || visitor == .bumblebee || visitor == .firefly
            if !still {
                if flies {
                    x += sin(time * 0.9 + Double(visit.seed % 7)) * 9
                    y += sin(time * 1.7 + Double(visit.seed % 5)) * 7 - (1 - arrived) * 40
                }
                if let tapped, tapped.id == visit.id, tapped.from == visit.from {
                    let t = date.timeIntervalSince(tapped.at)
                    if t >= 0, t < 0.7 { y -= sin(t / 0.7 * .pi) * 22 }
                }
            }
            var d = c
            d.translateBy(x: x, y: y)
            // Everybody looks toward the companion.
            if x > center { d.scaleBy(x: -1, y: 1) }
            switch visitor {
            case .butterfly: butterflyVisitor(d, still: still)
            case .ladybird: ladybird(d)
            case .bumblebee: bumblebee(d, still: still)
            case .snail: snail(d)
            case .robin: robin(d, still: still)
            case .firefly: firefly(d, still: still)
            }
        }
    }

    private func butterflyVisitor(_ c: GraphicsContext, still: Bool) {
        let flap = still ? 1 : 0.45 + 0.55 * abs(sin(time * 7))
        for side in [-1.0, 1] {
            var wing = c
            wing.scaleBy(x: side * flap, y: 1)
            wing.fill(Path(ellipseIn: CGRect(x: 0, y: -12, width: 13, height: 12)), with: .color(Ink.color(0xF59E0B, 0.95)))
            wing.fill(Path(ellipseIn: CGRect(x: 0, y: -2, width: 9, height: 10)), with: .color(Ink.color(0xF97316, 0.95)))
            wing.fill(Path(ellipseIn: CGRect(x: 6, y: -9, width: 4, height: 4)), with: .color(Color.white.opacity(0.9)))
        }
        c.fill(Path(roundedRect: CGRect(x: -1.4, y: -9, width: 2.8, height: 15), cornerRadius: 1.4), with: .color(Ink.color(0x3B2A20)))
    }

    private func ladybird(_ c: GraphicsContext) {
        c.fill(Path(ellipseIn: CGRect(x: -9, y: -9, width: 18, height: 14)), with: .color(Ink.color(0xDC3A2F)))
        c.fill(Path(ellipseIn: CGRect(x: 5, y: -6, width: 8, height: 9)), with: .color(Ink.color(0x241C1C)))
        for (x, y) in [(-4.0, -5.0), (1, -1), (-3, 1)] {
            c.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(Ink.color(0x241C1C)))
        }
        c.fill(Path(ellipseIn: CGRect(x: 9, y: -4, width: 2, height: 2)), with: .color(Color.white))
    }

    private func bumblebee(_ c: GraphicsContext, still: Bool) {
        let flap = still ? 1 : 0.6 + 0.4 * abs(sin(time * 24))
        var wings = c
        wings.scaleBy(x: 1, y: flap)
        wings.fill(Path(ellipseIn: CGRect(x: -6, y: -15, width: 10, height: 12)), with: .color(Color.white.opacity(0.75)))
        let body = Path(ellipseIn: CGRect(x: -10, y: -7, width: 20, height: 15))
        c.fill(body, with: .color(Ink.color(0xF7C531)))
        var stripes = c
        stripes.clip(to: body)
        for x in [-5.0, 2] {
            stripes.fill(Path(CGRect(x: x, y: -8, width: 3.5, height: 17)), with: .color(Ink.color(0x2B2118)))
        }
        c.fill(Path(ellipseIn: CGRect(x: 6, y: -3, width: 3, height: 3)), with: .color(Ink.color(0x2B2118)))
    }

    private func snail(_ c: GraphicsContext) {
        c.fill(Path(roundedRect: CGRect(x: -13, y: 0, width: 27, height: 7), cornerRadius: 3.5), with: .color(Ink.color(0xC9B28A)))
        c.fill(Path(ellipseIn: CGRect(x: -12, y: -13, width: 17, height: 17)), with: .color(Ink.color(0xA66A3F)))
        c.stroke(Path(ellipseIn: CGRect(x: -8, y: -9, width: 9, height: 9)), with: .color(Ink.color(0x6F4326)), lineWidth: 1.6)
        for x in [9.0, 13] {
            c.stroke(Path { $0.move(to: CGPoint(x: x, y: 1)); $0.addLine(to: CGPoint(x: x + 2, y: -7)) }, with: .color(Ink.color(0xC9B28A)), lineWidth: 1.6)
            c.fill(Path(ellipseIn: CGRect(x: x + 0.8, y: -9.5, width: 3, height: 3)), with: .color(Ink.color(0x3B2A20)))
        }
    }

    private func robin(_ c: GraphicsContext, still: Bool) {
        // A bob now and then, as a robin does.
        let bob = still ? 0 : max(0, sin(time * 1.3) - 0.8) * 14
        var d = c
        d.translateBy(x: 0, y: bob)
        for x in [-3.0, 4] {
            d.stroke(Path { $0.move(to: CGPoint(x: x, y: 8)); $0.addLine(to: CGPoint(x: x, y: 21 - bob)) }, with: .color(Ink.color(0x6B4A2E)), lineWidth: 1.6)
        }
        d.fill(Path { $0.move(to: CGPoint(x: -12, y: -2)); $0.addLine(to: CGPoint(x: -23, y: -8)); $0.addLine(to: CGPoint(x: -12, y: 6)) }, with: .color(Ink.color(0x6E5642)))
        d.fill(Path(ellipseIn: CGRect(x: -15, y: -9, width: 28, height: 20)), with: .color(Ink.color(0x8A6B50)))
        d.fill(Path(ellipseIn: CGRect(x: -3, y: -5, width: 17, height: 16)), with: .color(Ink.color(0xE8673C)))
        d.fill(Path(ellipseIn: CGRect(x: 0, y: -18, width: 17, height: 17)), with: .color(Ink.color(0x8A6B50)))
        d.fill(Path(ellipseIn: CGRect(x: 6, y: -11, width: 10, height: 9)), with: .color(Ink.color(0xE8673C)))
        d.fill(Path(ellipseIn: CGRect(x: 9, y: -14, width: 3.4, height: 3.4)), with: .color(Ink.color(0x1F1712)))
        d.fill(Path { $0.move(to: CGPoint(x: 16, y: -12)); $0.addLine(to: CGPoint(x: 23, y: -9)); $0.addLine(to: CGPoint(x: 16, y: -7)) }, with: .color(Ink.color(0xF2B134)))
    }

    private func firefly(_ c: GraphicsContext, still: Bool) {
        let glow = still ? 0.8 : 0.45 + 0.55 * abs(sin(time * 1.6))
        c.glow(0, 0, 18, Ink.color(0xF9F871, 0.6 * glow))
        c.fill(Path(ellipseIn: CGRect(x: -4, y: -3, width: 8, height: 6)), with: .color(Ink.color(0x3B3320)))
        c.fill(Path(ellipseIn: CGRect(x: -5, y: -2, width: 5, height: 4)), with: .color(Ink.color(0xF9F871, glow)))
    }
}
