import SwiftUI

/// First run's way in, as two big doors: make a home (the accent, filled) or
/// join the one your people have (glass). They open the same sheets the
/// no-home screen opens.
struct StartCards: View {
    let isCurrent: Bool
    let create: () -> Void
    let join: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 14) {
            Button(action: create) {
                HStack(spacing: 14) {
                    icon("house.and.flag.fill", tint: .white, ground: Palette.onAccentTile)
                    texts(L10n.onboardingStartCreate, L10n.homeSetupCreateHomeSubtitle, onFill: true)
                    Image(systemName: "chevron.forward")
                        .font(.body.weight(.bold))
                        .foregroundStyle(theme.onAccent.opacity(0.8))
                }
                .padding(18)
                .frame(maxWidth: .infinity, minHeight: 96)
                .background(theme.accentFill, in: .rect(cornerRadius: 28, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Palette.sheenTop) }
                .shadow(color: Palette.heroShadow, radius: 16, y: 9)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("OnboardingCreateHome")
            .popIn(3, isCurrent: isCurrent, scale: 0.92)

            Button(action: join) {
                HStack(spacing: 14) {
                    icon("qrcode.viewfinder", tint: theme.ink, ground: theme.accent.opacity(0.16))
                    texts(L10n.onboardingStartJoin, L10n.homeSetupJoinHomeSubtitle, onFill: false)
                    Image(systemName: "chevron.forward")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Palette.accessory)
                }
                .padding(18)
                .frame(maxWidth: .infinity, minHeight: 96)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .glassCard(cornerRadius: 28, interactive: true)
            .shadow(color: Palette.heroShadow, radius: 12, y: 7)
            .accessibilityIdentifier("OnboardingJoinHome")
            .popIn(4, isCurrent: isCurrent, scale: 0.92)
        }
    }

    private func icon(_ symbol: String, tint: Color, ground: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 58, height: 58)
            .background(ground, in: .rect(cornerRadius: 18, style: .continuous))
            .accessibilityHidden(true)
    }

    private func texts(_ title: LocalizedStringResource, _ subtitle: LocalizedStringResource, onFill: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(onFill ? AnyShapeStyle(.onAccent) : AnyShapeStyle(.primary))
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(onFill ? AnyShapeStyle(theme.onAccent.opacity(0.9)) : AnyShapeStyle(.secondaryText))
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Palette {
    /// A tile on a filled card: a lighter patch of the card itself.
    static let onAccentTile = Color.white.opacity(0.2)
}
