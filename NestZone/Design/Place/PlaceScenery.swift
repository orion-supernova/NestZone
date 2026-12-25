import SwiftUI

/// A place's scenery: a strip of cut paper at the top of its list that shows
/// something true about the house, gently alive.
///
/// `Model` is what the picture says (four garments, two of them late). A
/// painter draws it for a moment in time and never keeps state: everything it
/// shows is a function of the model, the one before it, how long ago it
/// changed, and the clock. So a frame can be skipped, or the strip rebuilt,
/// and nothing jumps.
public protocol SceneryPainter: Sendable {
    associatedtype Model: Equatable & Sendable
    /// Height of the picture at a width of 390 points.
    static var height: CGFloat { get }
    /// Draws in a space 390 wide and `height` tall (a little wider or narrower
    /// phone scales it). The page's wave covers the last `WaveEdge.depth`.
    static func draw(_ context: inout GraphicsContext, _ moment: SceneryMoment<Model>)
    /// The things in the picture a finger can touch, in the same space it is
    /// drawn in, front first. Fixed for a model: they do not follow the sway.
    static func spots(_ model: Model) -> [ScenerySpot]
}

/// Something in a scenery that answers a finger.
public struct ScenerySpot: Sendable, Equatable {
    public enum Answer: Sendable {
        /// Plays once per touch: a garment swings, the kettle whistles.
        case poke
        /// Changes and stays changed until touched again or the screen is left:
        /// a lamp, a candle. Read with `isOn`, which starts false.
        case toggle
    }

    public let id: Int
    public let rect: CGRect
    public let answer: Answer

    public init(_ id: Int, _ rect: CGRect, _ answer: Answer = .poke) {
        self.id = id
        self.rect = rect
        self.answer = answer
    }
}

/// What fingers have done to a scenery lately.
public struct SceneryTouches: Sendable, Equatable {
    var pokes: [Int: Date] = [:]
    var counts: [Int: Int] = [:]
    var on: Set<Int> = []
    var finger: CGPoint?
}

extension SceneryPainter {
    public static var height: CGFloat { 92 }
    public static func spots(_ model: Model) -> [ScenerySpot] { [] }
}

/// One moment of a scenery.
public struct SceneryMoment<Model: Equatable & Sendable>: Sendable {
    /// What it shows now, and what it showed before the last change.
    public let model: Model
    public let previous: Model
    /// Seconds since that change; large when nothing has changed lately.
    public let since: Double
    /// Seconds on the clock, for motion that never ends. Zero when still.
    public let time: Double
    public let size: CGSize
    public let isDark: Bool
    let touches: SceneryTouches
    let now: Date

    /// Seconds since a finger last touched this spot; infinity when it has not,
    /// and under Reduce Motion, where only a toggle's state changes.
    public func touched(_ id: Int) -> Double {
        guard time > 0, let at = touches.pokes[id] else { return .infinity }
        return max(now.timeIntervalSince(at), 0)
    }

    /// How many times it has been touched, to alternate what it answers.
    public func touchCount(_ id: Int) -> Int { touches.counts[id] ?? 0 }
    public func isOn(_ id: Int) -> Bool { touches.on.contains(id) }
    /// Where a finger is sweeping across the picture right now.
    public var finger: CGPoint? { touches.finger }

    /// A swing that starts at 1 when the spot is touched and dies away: for
    /// anything that hangs, wobbles or bounces.
    public func wobble(_ id: Int, period: Double = 0.55, lasting: Double = 1.6) -> Double {
        let age = touched(id)
        guard age < lasting else { return 0 }
        let fade = 1 - age / lasting
        return sin(age / period * 2 * .pi + .pi / 2) * fade * fade * min(age / 0.06, 1)
    }

    /// 0 to 1 over `duration` from the touch; 1 when untouched.
    public func played(_ id: Int, _ duration: Double, delay: Double = 0) -> Double {
        min(max((touched(id) - delay) / duration, 0), 1)
    }

    /// 0 to 1 over `duration`, starting `delay` after the change.
    public func progress(_ duration: Double, delay: Double = 0) -> Double {
        min(max((since - delay) / duration, 0), 1)
    }

    /// A slow swing between -1 and 1. `phase` keeps siblings out of step.
    public func sway(period: Double, phase: Double = 0) -> Double {
        sin(time / period * 2 * .pi + phase)
    }
}

/// Draws a painter's scenery, moving while somebody can see it.
///
/// It stops when the segment, the tab, a sheet or scrolling hides it, holds
/// still under Reduce Motion (a change then shows at once), and drops to 15
/// frames a second when the phone is saving power. The canvas renders off the
/// main thread, like Nestie's.
public struct PlaceScenery<Painter: SceneryPainter>: View {
    private let model: Painter.Model

    @LivePlace private var place
    @LivePhase private var phase
    @Environment(\.rootOnStage) private var rootOnStage
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isVisible = true
    @State private var change: Change?
    @State private var touches = SceneryTouches()
    @State private var felt = 0
    private let onTouch: ((Int) -> Void)?

    private struct Change: Equatable {
        var from: Painter.Model
        /// When it began to play; nil while nobody could see it yet.
        var at: Date?
    }

    /// `onTouch` hears a tap on a spot, never a sweep, for a picture that also
    /// leads somewhere.
    public init(_ painter: Painter.Type, model: Painter.Model, onTouch: ((Int) -> Void)? = nil) {
        self.model = model
        self.onTouch = onTouch
    }

    public var body: some View {
        if let place, !typeSize.isAccessibilitySize {
            strip(place)
        } else if let place {
            // Large text: the colour and the edge, and the room for words.
            WaveEdge().fill(place.ground)
                .frame(height: WaveEdge.depth)
                .background { field(place) }
                .accessibilityHidden(true)
        }
    }

    private func strip(_ place: HousePlace) -> some View {
        TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { timeline in
            let change = change
            let touches = touches
            let now = timeline.date
            Canvas(rendersAsynchronously: true) { context, size in
                let scale = size.width / 390
                context.scaleBy(x: scale, y: scale)
                Painter.draw(&context, SceneryMoment(
                    model: model,
                    previous: change?.from ?? model,
                    since: change.map { $0.at.map { max(now.timeIntervalSince($0), 0) } ?? 0 } ?? .infinity,
                    time: reduceMotion ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400),
                    size: CGSize(width: 390, height: Painter.height),
                    isDark: scheme == .dark,
                    touches: touches,
                    now: now
                ))
            }
        }
        .aspectRatio(390 / Painter.height, contentMode: .fit)
        .overlay(alignment: .bottom) {
            WaveEdge().fill(place.ground).frame(height: WaveEdge.depth)
        }
        .background { field(place) }
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .onChange(of: model) { old, _ in
            if reduceMotion {
                change = nil
            } else if let waiting = change, waiting.at == nil {
                // Still unseen: play from what the person last saw.
                change = Change(from: waiting.from, at: isPaused ? nil : .now)
            } else {
                change = Change(from: old, at: isPaused ? nil : .now)
            }
        }
        // What changed under a sheet or on another tab plays once it is seen.
        .onChange(of: isPaused) { _, paused in
            if reduceMotion {
                change = nil
            } else if !paused, change?.at == nil {
                change?.at = .now
            }
        }
        .modifier(SceneryHands(
            height: Painter.height, spots: Painter.spots(model), touches: $touches, felt: $felt, onTouch: onTouch
        ))
        // One light tick, for the person's own finger only.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: felt)
        // The list says everything the picture says.
        .accessibilityHidden(true)
    }

    /// The field, and well above the strip too, so pulling the list down shows
    /// more of the place and not the page.
    private func field(_ place: HousePlace) -> some View {
        place.field.padding(.top, -600)
    }

    private var isPaused: Bool {
        reduceMotion || !isVisible || !$phase.isLive || !rootOnStage || scenePhase != .active
    }

    private var interval: Double {
        EffectsBudget.interval(fps: EffectsBudget.shared.saver ? 15 : 30)
    }
}

/// Taps and sideways sweeps over a scenery. A vertical drag stays the list's.
private struct SceneryHands: ViewModifier {
    let height: CGFloat
    let spots: [ScenerySpot]
    @Binding var touches: SceneryTouches
    @Binding var felt: Int
    let onTouch: ((Int) -> Void)?
    @State private var scale: CGFloat = 1
    @State private var under: Int?
    @GestureState private var isSweeping = false

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width / 390 } action: { scale = max($0, 0.1) }
            .onTapGesture { location in
                guard let spot = spot(at: location) else { return }
                poke(spot)
                onTouch?(spot.id)
            }
            .simultaneousGesture(sweep, isEnabled: !spots.isEmpty)
            .onChange(of: isSweeping) { _, sweeping in
                // However it ended, a cancel included.
                if !sweeping { touches.finger = nil; under = nil }
            }
    }

    private var sweep: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($isSweeping) { _, state, _ in state = true }
            .onChanged { value in
                let across = abs(value.translation.width), along = abs(value.translation.height)
                guard touches.finger != nil || across > along * 1.5 else { return }
                touches.finger = CGPoint(x: value.location.x / scale, y: value.location.y / scale)
                let spot = spot(at: value.location)
                // A lamp is not switched by a hand passing over it.
                if let spot, spot.id != under, spot.answer == .poke { poke(spot) }
                under = spot?.id
            }
    }

    private func spot(at location: CGPoint) -> ScenerySpot? {
        let point = CGPoint(x: location.x / scale, y: location.y / scale)
        // Drawn small, touched at a finger's size.
        return spots.first { $0.rect.contains(point) }
            ?? spots.first { $0.rect.insetBy(dx: -8, dy: -8).contains(point) }
    }

    private func poke(_ spot: ScenerySpot) {
        touches.pokes[spot.id] = .now
        touches.counts[spot.id, default: 0] += 1
        if spot.answer == .toggle { touches.on.formSymmetricDifference([spot.id]) }
        felt += 1
    }
}

extension View {
    /// The scenery as the first row of a `List`, edge to edge.
    public func sceneryRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
