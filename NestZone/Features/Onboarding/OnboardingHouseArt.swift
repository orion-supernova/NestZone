import SwiftUI

/// House: a settle-up card, a pinned note and a problem, fanned out like
/// things stuck to the fridge.
struct HouseArt: View {
    let isCurrent: Bool

    @Environment(\.theme) private var theme

    /// "$12", in the person's own currency, worked out once.
    private static let amount: String = 12.formatted(
        .currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0))
    )

    var body: some View {
        ZStack {
            Circle().fill(OnboardingStyle.amber.glow).frame(width: 330, height: 330)

            settleCard
                .frame(width: 262)
                .heroCard()
                .offset(x: 4, y: -78)
                .popIn(0, isCurrent: isCurrent, scale: 0.92)

            noteCard
                .frame(width: 140)
                .offset(x: -98, y: 30)
                .popIn(1, isCurrent: isCurrent)

            problemCard
                .frame(width: 190)
                .heroCard()
                .offset(x: 78, y: 62)
                .popIn(2, isCurrent: isCurrent)
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var settleCard: some View {
        HStack(spacing: 12) {
            OnboardingFace.ada.sized(42)
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.onboardingSampleOwe(Self.amount))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(L10n.financeSettleUp)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.accentFill, in: .capsule)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    /// A paper note: solid and a little crooked, the way a pinned note is on
    /// Today, so it is not glass.
    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "pin.fill")
                .font(.footnote)
                .foregroundStyle(Palette.onAccentDark.opacity(0.55))
            Text(L10n.onboardingSampleNote)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(Palette.onAccentDark)
                .multilineTextAlignment(.leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background(Palette.paperYellow, in: .rect(cornerRadius: 8, style: .continuous))
        .shadow(color: Palette.heroShadow, radius: 12, y: 8)
        .rotationEffect(.degrees(-5))
    }

    private var problemCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "wrench.adjustable.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.eventOutdoor)
                .frame(width: 30, height: 30)
                .background(Palette.eventOutdoor.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.onboardingSampleProblem)
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .lineLimit(2)
                Text(L10n.onboardingSampleProblemStatus)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .padding(12)
    }
}
