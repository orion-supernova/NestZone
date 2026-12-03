import SwiftUI
import WidgetKit

/// The Dynamic Island: a step number and the nearest timer when compact, a ring
/// when minimal, and the step, the timers and the buttons when expanded.
enum CookingIsland {
    static func make(
        attributes: CookingActivityAttributes,
        state: CookingActivityAttributes.ContentState
    ) -> DynamicIsland {
        let accent = CookingAccent.set(for: attributes.themeID)
        let locale = attributes.locale
        let timer = state.nearestTimer()

        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                HStack(spacing: 6) {
                    CookingGlyph(symbol: state.isFinished ? "checkmark.seal.fill" : "fork.knife", tint: accent.ink)
                    if !state.isFinished {
                        Text(CookingActivityText.stepOf(state.stepNumber, state.stepCount, locale))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent.ink)
                            .monospacedDigit()
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            DynamicIslandExpandedRegion(.trailing) {
                if let timer, !state.isFinished {
                    CookingTimerChip(timer: timer, tint: accent.ink, locale: locale, showsLabel: false)
                }
            }
            DynamicIslandExpandedRegion(.center) {
                Group {
                    if state.isFinished {
                        Text(CookingActivityText.enjoy(locale))
                    } else {
                        Text(verbatim: attributes.recipeTitle)
                    }
                }
                .font(.headline)
                .lineLimit(1)
            }
            DynamicIslandExpandedRegion(.bottom) {
                if state.isFinished {
                    Text(attributes.recipeTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(state.stepText)
                            .font(.subheadline)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 12) {
                            if state.timers.count > 1, let second = state.timers.last, second != timer {
                                CookingTimerChip(timer: second, tint: accent.ink, locale: locale, showsLabel: false)
                            }
                            Spacer(minLength: 0)
                            CookingControls(state: state, fill: accent.fill, locale: locale, compact: true)
                        }
                    }
                }
            }
        } compactLeading: {
            HStack(spacing: 3) {
                Image(systemName: state.isFinished ? "checkmark.seal.fill" : "fork.knife")
                    .font(.caption2.weight(.semibold))
                if !state.isFinished {
                    Text("\(state.stepNumber)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(accent.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(CookingActivityText.summaryA11y(attributes.recipeTitle, state.stepNumber, state.stepCount, locale)))
        } compactTrailing: {
            Group {
                if let timer, !state.isFinished {
                    if timer.isDone() {
                        Image(systemName: "bell.fill")
                            .foregroundStyle(accent.ink)
                            .accessibilityLabel(Text(CookingActivityText.timesUp(locale)))
                    } else {
                        // A countdown text grows to fit whatever it may show;
                        // the island needs it held to the width of its digits.
                        CookingCountdown(timer: timer)
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.trailing)
                            .frame(width: timer.total >= 3600 ? 52 : 40, alignment: .trailing)
                    }
                } else if !state.isFinished {
                    Text("\(state.stepNumber)/\(state.stepCount)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        } minimal: {
            if let timer, !state.isFinished {
                CookingTimerRing(timer: timer, tint: accent.ink, isDone: timer.isDone(), size: 22)
            } else {
                Image(systemName: state.isFinished ? "checkmark.seal.fill" : "fork.knife")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.ink)
                    .accessibilityLabel(Text(CookingActivityText.summaryA11y(attributes.recipeTitle, state.stepNumber, state.stepCount, locale)))
            }
        }
        .keylineTint(accent.ink)
    }
}
