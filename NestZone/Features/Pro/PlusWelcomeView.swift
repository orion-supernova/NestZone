import SwiftUI

/// What a first run shows a house that already has Plus, in place of the
/// offer: a short thank-you with what is unlocked and one Continue. Never a
/// paywall with a "purchased" badge on it.
struct PlusWelcomeView: View {
    let houseName: String
    let onContinue: () -> Void

    @Environment(\.theme) private var theme
    @State private var celebrations = 0

    private struct Perk: Identifiable {
        let symbol: String
        let tint: Color
        let text: LocalizedStringResource
        var id: String { symbol }
    }

    private static let perks: [Perk] = [
        Perk(symbol: "calendar.badge.clock", tint: Palette.hotPink, text: L10n.paywallWinCalendar),
        Perk(symbol: "dollarsign.circle.fill", tint: Palette.indigo, text: L10n.paywallWinMoney),
        Perk(symbol: "wrench.adjustable.fill", tint: Palette.eventOutdoor, text: L10n.paywallWinProblems),
        Perk(symbol: "bubble.left.and.bubble.right.fill", tint: Palette.cyan, text: L10n.paywallWinMessages),
        Perk(symbol: "cart.fill", tint: Palette.amber, text: L10n.paywallWinShopping),
    ]

    var body: some View {
        ZStack {
            OnboardingWash(page: .start)
            ScrollView {
                VStack(spacing: 0) {
                    hero.appear(0)
                    VStack(spacing: 14) {
                        Text(L10n.onboardingEyebrowPlus)
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .tracking(1.1)
                            .foregroundStyle(.secondaryText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(OnboardingStyle.violet.soft, in: .capsule)
                        Text(L10n.plusWelcomeTitle)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        Text(houseName.isEmpty ? L10n.plusWelcomeText : L10n.plusWelcomeTextHouse(houseName))
                            .font(.body)
                            .foregroundStyle(.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .appear(1)
                    .padding(.top, 10)

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(Self.perks.enumerated()), id: \.element.id) { index, perk in
                            HStack(spacing: 14) {
                                Image(systemName: perk.symbol)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(perk.tint)
                                    .frame(width: 38, height: 38)
                                    .background(perk.tint.opacity(0.16), in: .rect(cornerRadius: 12, style: .continuous))
                                    .accessibilityHidden(true)
                                Text(perk.text).font(.subheadline.weight(.medium))
                                Spacer(minLength: 0)
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Palette.success)
                                    .accessibilityHidden(true)
                            }
                            .appear(2 + index)
                        }
                    }
                    .padding(Metrics.cardPadding)
                    .frame(maxWidth: .infinity)
                    .glassCard()
                    .padding(.top, 24)
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, Metrics.stackSpacing)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(L10n.onboardingContinue, action: onContinue)
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.bottom, Metrics.stackSpacing)
                .accessibilityIdentifier("PlusWelcomeContinue")
        }
        .overlay { ConfettiBurst(trigger: celebrations).allowsHitTesting(false) }
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            celebrations += 1
        }
    }

    private var hero: some View {
        ZStack {
            Circle().fill(OnboardingStyle.violet.glow).frame(width: 300, height: 300)
            PlusBrandTile(size: 112)
                .shadow(color: Palette.heroShadow, radius: 20, y: 12)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 34))
                .foregroundStyle(Palette.success)
                .frame(width: 52, height: 52)
                .background(Palette.faceRing, in: .circle)
                .offset(x: 52, y: 50)
                .bounces()
        }
        .frame(height: 210)
        .accessibilityHidden(true)
    }
}
