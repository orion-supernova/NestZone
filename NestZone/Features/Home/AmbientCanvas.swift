import SwiftUI

/// A small drawing that keeps moving while somebody can see it, on the same
/// terms as a place's scenery: it stops under Reduce Motion, off screen, under
/// a sheet, on another tab and in the background, and drops to 15 frames a
/// second when the phone is saving power.
struct AmbientCanvas: View {
    /// The space `draw` works in; the view scales it to the width it is given.
    let space: CGSize
    let draw: @Sendable (inout GraphicsContext, Double) -> Void

    @Environment(\.rootOnStage) private var rootOnStage
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = true

    var body: some View {
        let isPaused = reduceMotion || !isVisible || !rootOnStage || scenePhase != .active
        let interval = EffectsBudget.interval(fps: EffectsBudget.shared.saver ? 15 : 30)
        TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { timeline in
            // Zero is "still": every drawing reads well at it.
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 86_400)
            Canvas(rendersAsynchronously: true) { [space, draw] context, size in
                context.scaleBy(x: size.width / space.width, y: size.width / space.width)
                draw(&context, time)
            }
        }
        .aspectRatio(space.width / space.height, contentMode: .fit)
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .accessibilityHidden(true)
    }
}
