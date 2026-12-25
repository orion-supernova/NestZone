import SwiftUI

/// The month lifted like a page of a wall calendar: it turns about its left
/// edge the way it was stepped, and only fades under Reduce Motion.
struct PageTurn: Transition {
    let isForward: Bool
    let isStill: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let turn = isStill ? 0 : phase.value * (isForward ? 1 : -1)
        content
            .rotation3DEffect(.degrees(turn * -38), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.5)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

/// A heading in the place's serif, and in the plain look the font it had.
struct PaperHeading: ViewModifier {
    let style: Font.TextStyle
    let plain: Font
    let isPaper: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPaper {
            content.displayFont(style)
        } else {
            content.font(plain)
        }
    }
}

/// The month scrubber floats on glass in the plain look; in a place the month
/// is printed straight on the page.
struct ScrubberSurface: ViewModifier {
    let isPaper: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPaper {
            content
        } else {
            content.glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}
