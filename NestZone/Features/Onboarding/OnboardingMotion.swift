import SwiftUI

/// How the tour's pieces arrive and idle. Every piece of a page waits for its
/// page to be the one on show, so the entrance is seen, and puts itself back a
/// moment after the page is left, so swiping back plays it again.

private struct OnboardingEnter: ViewModifier {
    let index: Int
    let isCurrent: Bool
    let scale: CGFloat

    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : scale)
            .offset(y: shown || reduceMotion ? 0 : 16)
            .opacity(shown ? 1 : 0)
            .task(id: isCurrent) {
                if isCurrent {
                    withAnimation(reduceMotion ? Motion.fade : Motion.pop.delay(0.07 * Double(index) + 0.08)) {
                        shown = true
                    }
                } else {
                    // Not at once: the page is still sliding away.
                    try? await Task.sleep(for: .milliseconds(450))
                    guard !Task.isCancelled else { return }
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { shown = false }
                }
            }
    }
}

/// The one gentle loop a page has: its hero drifts a few points up and back.
/// It runs only while the page is the current one and never under Reduce
/// Motion, and it stops by being set back, so nothing animates at rest.
private struct OnboardingFloat: ViewModifier {
    let isActive: Bool

    @State private var lifted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFloating: Bool { isActive && !reduceMotion }

    func body(content: Content) -> some View {
        content
            .offset(y: lifted ? -5 : 0)
            .animation(
                isFloating ? .easeInOut(duration: 3.4).repeatForever(autoreverses: true) : .smooth(duration: 0.4),
                value: lifted
            )
            .onChange(of: isFloating, initial: true) { _, floating in lifted = floating }
    }
}

extension View {
    /// Arrives with its page: rises, scales up and fades in, `index` places it
    /// in the order. Replays every time the page comes back.
    func popIn(_ index: Int, isCurrent: Bool, scale: CGFloat = 0.82) -> some View {
        modifier(OnboardingEnter(index: index, isCurrent: isCurrent, scale: scale))
    }

    /// A slow drift while `isActive`; nothing otherwise.
    func floats(_ isActive: Bool) -> some View {
        modifier(OnboardingFloat(isActive: isActive))
    }

    /// A card that floats in a hero: separate glass with a shadow under it,
    /// and set at offsets, never turned (a rotated glass shape is drawn far taller
    /// than its content on iOS 26). Never inside a `GlassGroup`, so neighbouring
    /// cards stay apart however close they stand.
    func heroCard(tint: Color? = nil, radius: CGFloat = 18) -> some View {
        glassCard(cornerRadius: radius, tinted: tint)
            .shadow(color: Palette.heroShadow, radius: 16, y: 9)
    }
}

/// A person, as a coloured disc with their initial: sample housemates for the
/// tour's pictures, which never touch the real directory.
struct OnboardingFace: View {
    let letter: String
    let tint: Color
    var size: CGFloat = 40

    var body: some View {
        Text(verbatim: letter)
            .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint, in: .circle)
            .overlay { Circle().strokeBorder(Palette.faceRing, lineWidth: max(2, size * 0.07)) }
    }
}

extension OnboardingFace {
    /// The sample household, in the colours that carry white letters.
    static let ada = OnboardingFace(letter: "A", tint: Palette.fillPink)
    static let sam = OnboardingFace(letter: "S", tint: Palette.fillBlue)
    static let mia = OnboardingFace(letter: "M", tint: Palette.fillEmerald)
    static let jo = OnboardingFace(letter: "J", tint: Palette.fillViolet)

    func sized(_ size: CGFloat) -> OnboardingFace {
        OnboardingFace(letter: letter, tint: tint, size: size)
    }
}
