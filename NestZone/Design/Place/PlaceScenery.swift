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
}

extension SceneryPainter {
    public static var height: CGFloat { 92 }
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

    private struct Change: Equatable {
        var from: Painter.Model
        /// When it began to play; nil while nobody could see it yet.
        var at: Date?
    }

    public init(_ painter: Painter.Type, model: Painter.Model) {
        self.model = model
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
                    isDark: scheme == .dark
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
        // The list says everything the picture says.
        .accessibilityHidden(true)
        .allowsHitTesting(false)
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

extension View {
    /// The scenery as the first row of a `List`, edge to edge.
    public func sceneryRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
