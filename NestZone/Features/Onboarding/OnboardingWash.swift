import SwiftUI

/// The tour's ground: each page's own wash of colour, all of them stacked and
/// cross-faded as the pages turn, so the colour changes with the swipe rather
/// than jumping. Like `Backdrop`, no wash at all with Reduce Transparency.
struct OnboardingWash: View {
    let page: OnboardingFeature.Page

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let pages: [OnboardingFeature.Page] = [
        .welcome, .household, .lists, .plans, .house, .nestie, .done,
    ]

    var body: some View {
        ZStack {
            Palette.faceRing
            if !reduceTransparency {
                ForEach(Self.pages, id: \.self) { candidate in
                    Rectangle()
                        .fill(candidate.style.wash)
                        // `start` wears the welcome's violet.
                        .opacity(candidate == (page == .start ? .welcome : page) ? 1 : 0)
                }
            }
        }
        .animation(reduceMotion ? Motion.fade : .easeInOut(duration: 0.5), value: page)
        .ignoresSafeArea()
    }
}
