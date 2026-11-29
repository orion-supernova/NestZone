import SwiftUI

/// A small glass pill with a glyph and a few words: a thing that just
/// happened in the house. Floats on its own, never in a glass group.
struct OnboardingChip: View {
    let symbol: String
    let tint: Color
    let text: LocalizedStringResource

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .glassEffect(.regular, in: .capsule)
        .shadow(color: Palette.heroShadow, radius: 12, y: 7)
    }
}

/// One home, and the people in it: the house as a tile at the centre, its
/// people on rings at different depths, and two things that just got done.
struct WelcomeArt: View {
    let isCurrent: Bool
    /// The start page's smaller one.
    var compact = false

    @Environment(\.theme) private var theme

    private var scale: CGFloat { compact ? 0.74 : 1 }

    var body: some View {
        ZStack {
            Circle().fill(OnboardingStyle.violet.glow).frame(width: 320 * scale, height: 320 * scale)
            Circle()
                .strokeBorder(OnboardingStyle.violet.soft, lineWidth: 1.5)
                .frame(width: 230 * scale, height: 230 * scale)

            Image(systemName: "house.fill")
                .font(.system(size: 52 * scale, weight: .semibold))
                .foregroundStyle(.onAccent)
                .frame(width: 118 * scale, height: 118 * scale)
                .background(theme.accentFill, in: .rect(cornerRadius: 34 * scale, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 34 * scale, style: .continuous).fill(Palette.sheenTop) }
                .shadow(color: Palette.heroShadow, radius: 20, y: 12)
                .popIn(0, isCurrent: isCurrent)

            face(.ada, 54, x: -112, y: -40, order: 1)
            face(.sam, 46, x: 108, y: -66, order: 2)
            face(.mia, 50, x: -84, y: 70, order: 3)
            face(.jo, 42, x: 104, y: 62, order: 4)

            if !compact {
                OnboardingChip(symbol: "checkmark.circle.fill", tint: Palette.success, text: L10n.authPreviewChore)
                    .offset(x: -70, y: -108)
                    .popIn(5, isCurrent: isCurrent)
                OnboardingChip(symbol: "cart.fill", tint: Palette.cyan, text: L10n.authPreviewShopping)
                    .offset(x: 66, y: 112)
                    .popIn(6, isCurrent: isCurrent)
            }
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func face(_ face: OnboardingFace, _ size: CGFloat, x: CGFloat, y: CGFloat, order: Int) -> some View {
        face.sized(size * scale)
            .shadow(color: Palette.heroShadow, radius: 8, y: 5)
            .offset(x: x * scale, y: y * scale)
            .popIn(order, isCurrent: isCurrent)
    }
}

/// Nestie in its window, as the house would see it, with what it grew from
/// floating over the edge. The scene is a still from Today's renderer, drawn
/// once, so the page costs nothing at rest.
struct NestieArt: View {
    let isCurrent: Bool

    @Environment(\.theme) private var theme

    /// Late afternoon, so the sky is warm at any hour it is opened.
    private static let evening = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
    private static let companion = Companion(species: .cherry, seed: "welcome-home", startedAt: .distantPast)

    var body: some View {
        ZStack {
            ScenePortrait(companion: Self.companion, progress: 0.97, mood: .bright, stage: 5, now: Self.evening)
                .frame(width: 270, height: 214)
                .clipShape(.rect(cornerRadius: 34, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .strokeBorder(OnboardingStyle.mint.soft, lineWidth: 3)
                }
                .shadow(color: Palette.heroShadow, radius: 22, y: 14)
                .popIn(0, isCurrent: isCurrent, scale: 0.92)

            OnboardingChip(symbol: "leaf.fill", tint: Palette.leaf, text: L10n.onboardingSampleNestieLeaves)
                .offset(x: -78, y: -104)
                .popIn(1, isCurrent: isCurrent)
            OnboardingChip(symbol: "sparkles", tint: Palette.sparkle, text: L10n.onboardingSampleNestieGrew)
                .offset(x: 70, y: 100)
                .popIn(2, isCurrent: isCurrent)
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// The replay's last page.
struct DoneArt: View {
    let isCurrent: Bool

    var body: some View {
        ZStack {
            Circle().fill(OnboardingStyle.green.glow).frame(width: 300, height: 300)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.white)
                .bounces(when: isCurrent)
                .frame(width: 124, height: 124)
                .background(Palette.fillEmerald, in: .rect(cornerRadius: 36, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 36, style: .continuous).fill(Palette.sheenTop) }
                .shadow(color: Palette.heroShadow, radius: 20, y: 12)
                .popIn(0, isCurrent: isCurrent)
            OnboardingFace.ada.sized(46).offset(x: -108, y: -52).popIn(1, isCurrent: isCurrent)
            OnboardingFace.sam.sized(42).offset(x: 110, y: -62).popIn(2, isCurrent: isCurrent)
            OnboardingFace.mia.sized(40).offset(x: -90, y: 68).popIn(3, isCurrent: isCurrent)
            OnboardingFace.jo.sized(44).offset(x: 96, y: 64).popIn(4, isCurrent: isCurrent)
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
