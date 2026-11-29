import SwiftUI

/// "Who do you live with?": four big tiles in two rows, each with a little
/// picture of the answer. One is chosen; it is kept on the phone.
struct HouseholdGrid: View {
    let selected: HouseholdKind?
    let isCurrent: Bool
    let pick: (HouseholdKind) -> Void

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(Array(HouseholdKind.allCases.enumerated()), id: \.element) { index, kind in
                HouseholdTile(kind: kind, isSelected: selected == kind) { pick(kind) }
                    .popIn(index + 1, isCurrent: isCurrent, scale: 0.88)
            }
        }
        // A pick is the person's own tap: one tick.
        .sensoryFeedback(.selection, trigger: selected)
    }
}

private struct HouseholdTile: View {
    let kind: HouseholdKind
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                picture
                    .frame(height: 62)
                Text(kind.title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 142)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .glassCard(cornerRadius: 26, tinted: isSelected ? kind.soft : nil, interactive: true)
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(kind.tint, lineWidth: isSelected ? 2.5 : 0)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(kind.tint)
                .padding(10)
                .opacity(isSelected ? 1 : 0)
                .scaleEffect(isSelected || reduceMotion ? 1 : 0.4)
        }
        .shadow(color: Palette.heroShadow, radius: 12, y: 7)
        .scaleEffect(isSelected && !reduceMotion ? 1.02 : 1)
        .animation(reduceMotion ? Motion.fade : Motion.pop, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Faces for the people, a small badge for what ties them.
    @ViewBuilder
    private var picture: some View {
        switch kind {
        case .partner:
            ZStack {
                OnboardingFace.ada.sized(46).offset(x: -16)
                OnboardingFace.sam.sized(46).offset(x: 16)
                badge("heart.fill").offset(x: 0, y: 28)
            }
        case .flatmates:
            ZStack {
                OnboardingFace.mia.sized(40).offset(x: -26, y: 4)
                OnboardingFace.jo.sized(40).offset(x: 26, y: 4)
                OnboardingFace.sam.sized(46).offset(y: -4)
            }
        case .family:
            ZStack {
                OnboardingFace.ada.sized(44).offset(x: -24, y: -2)
                OnboardingFace.sam.sized(44).offset(x: 8, y: -2)
                OnboardingFace.jo.sized(28).offset(x: 30, y: 12)
            }
        case .solo:
            ZStack {
                OnboardingFace.jo.sized(56)
                badge("sparkles").offset(x: 30, y: -22)
            }
        }
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption2.weight(.bold))
            .foregroundStyle(kind.tint)
            .frame(width: 24, height: 24)
            .background(Palette.faceRing, in: .circle)
    }
}

extension HouseholdKind {
    var tint: Color {
        switch self {
        case .partner: Palette.hotPink
        case .flatmates: Palette.cyan
        case .family: Palette.amber
        case .solo: Palette.violet
        }
    }

    var soft: Color {
        switch self {
        case .partner: Self.partnerSoft
        case .flatmates: Self.flatmatesSoft
        case .family: Self.familySoft
        case .solo: Self.soloSoft
        }
    }

    private static let partnerSoft = Palette.hotPink.opacity(0.16)
    private static let flatmatesSoft = Palette.cyan.opacity(0.16)
    private static let familySoft = Palette.amber.opacity(0.16)
    private static let soloSoft = Palette.violet.opacity(0.16)
}
