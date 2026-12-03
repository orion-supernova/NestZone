import SwiftUI

/// The moment a household agrees: the thing itself lands in the middle of the
/// screen, confetti, "It's a match!", and then the way on.
///
/// Content only. Movie night lays it over the deck and dinner swaps it in for
/// the deck, so whoever shows it decides the ground; this draws what stands
/// on it. A house achievement, so it is the one place confetti is allowed.
struct MatchReveal<Art: View, Actions: View>: View {
    let art: Art
    /// The artwork's size on screen.
    let artSize: CGSize
    let title: String
    var hint: LocalizedStringResource?
    /// Whether this is the moment itself. A match that was settled before the
    /// screen opened is shown calmly: no flight, no confetti.
    var celebrates = true
    @ViewBuilder let actions: Actions

    @State private var landed = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var settled: Bool { landed || reduceMotion || !celebrates }

    var body: some View {
        VStack(spacing: 18) {
            art
                .frame(width: artSize.width, height: artSize.height)
                .clipShape(.rect(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.28), radius: 22, y: 12)
                // In from small and a little crooked, settling on the one
                // overshoot the app keeps for this. Under Reduce Motion it
                // fades where it stands.
                .scaleEffect(settled ? 1 : 0.6)
                .rotationEffect(.degrees(settled ? 0 : -6))
                .offset(y: settled ? 0 : 90)
                .opacity(landed ? 1 : 0)

            VStack(spacing: 6) {
                Text(L10n.deckMatchTitle)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Text(verbatim: title)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if let hint {
                    Text(hint)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }
            }
            .opacity(landed ? 1 : 0)
            .offset(y: settled ? 0 : 14)

            actions
                .opacity(landed ? 1 : 0)
        }
        .padding(.horizontal, Metrics.screenPadding)
        .overlay { ConfettiBurst(trigger: burst) }
        .accessibilityElement(children: .contain)
        .onAppear {
            withAnimation(reduceMotion || !celebrates ? Motion.fade : Motion.celebrate) { landed = true }
            // Confetti is travel: Reduce Motion keeps the title and the haptic.
            if celebrates, !reduceMotion { burst += 1 }
        }
    }
}
