import SwiftUI

/// The small family: StandBy and the Watch's Smart Stack. One thing at a
/// glance, the timer if there is one and the step if not.
struct CookingSmallView: View {
    let attributes: CookingActivityAttributes
    let state: CookingActivityAttributes.ContentState

    var body: some View {
        let accent = CookingAccent.set(for: attributes.themeID)
        let locale = attributes.locale

        Group {
            if state.isFinished {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(accent.ink)
                        .accessibilityHidden(true)
                    Text(CookingActivityText.enjoy(locale))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
            } else if let timer = state.nearestTimer() {
                HStack(spacing: 10) {
                    CookingTimerRing(timer: timer, tint: accent.ink, isDone: timer.isDone(), size: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Group {
                            if timer.isDone() {
                                Text(CookingActivityText.timesUp(locale))
                            } else {
                                CookingCountdown(timer: timer)
                            }
                        }
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        Text(attributes.recipeTitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(CookingActivityText.stepOf(state.stepNumber, state.stepCount, locale))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(accent.ink)
                        .minimumScaleFactor(0.7)
                    Text(attributes.recipeTitle)
                        .font(.caption)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
