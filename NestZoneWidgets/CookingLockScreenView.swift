import SwiftUI

/// The lock screen and Notification Centre banner: the recipe, where the cook
/// is, the step in words, the timers, and the buttons.
struct CookingLockScreenView: View {
    let attributes: CookingActivityAttributes
    let state: CookingActivityAttributes.ContentState

    var body: some View {
        let accent = CookingAccent.set(for: attributes.themeID)
        let locale = attributes.locale

        Group {
            if state.isFinished {
                finished(accent: accent, locale: locale)
            } else {
                cooking(accent: accent, locale: locale)
            }
        }
        .padding(16)
        // The lock screen gives an activity about 160 points; past this the
        // words would be cut, not larger.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func cooking(accent: CookingAccent.Set, locale: Locale) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CookingGlyph(symbol: "fork.knife", tint: accent.ink)
                Text(attributes.recipeTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(CookingActivityText.stepOf(state.stepNumber, state.stepCount, locale))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(CookingActivityText.summaryA11y(attributes.recipeTitle, state.stepNumber, state.stepCount, locale)))

            ProgressView(value: state.progress)
                .progressViewStyle(.linear)
                .tint(accent.ink)
                .accessibilityHidden(true)

            Text(state.stepText)
                .font(.subheadline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    timers(accent: accent, locale: locale)
                    Spacer(minLength: 0)
                    CookingControls(state: state, fill: accent.fill, locale: locale)
                }
                VStack(alignment: .leading, spacing: 8) {
                    timers(accent: accent, locale: locale)
                    HStack {
                        Spacer(minLength: 0)
                        CookingControls(state: state, fill: accent.fill, locale: locale, compact: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func timers(accent: CookingAccent.Set, locale: Locale) -> some View {
        if !state.timers.isEmpty {
            HStack(spacing: 14) {
                ForEach(state.timers.prefix(2)) { timer in
                    CookingTimerChip(timer: timer, tint: accent.ink, locale: locale)
                }
            }
        }
    }

    private func finished(accent: CookingAccent.Set, locale: Locale) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent.ink)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(CookingActivityText.enjoy(locale))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Text(attributes.recipeTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(CookingActivityText.finishedA11y(attributes.recipeTitle, locale)))
    }
}

/// The round glyph at the head of a row.
struct CookingGlyph: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.18), in: .circle)
            .accessibilityHidden(true)
    }
}
