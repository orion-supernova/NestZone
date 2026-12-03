import AppIntents
import SwiftUI

/// One of the activity's buttons: a capsule that runs an intent in the app.
/// The main one is filled with the household's accent under white words; the
/// others sit quietly on a wash of the text colour.
struct CookingActionButton<Intent: LiveActivityIntent>: View {
    let intent: Intent
    let title: LocalizedStringResource
    let spoken: LocalizedStringResource
    let symbol: String
    var fill: Color?
    var showsTitle = true

    private static var quietFill: Color { .primary.opacity(0.14) }

    var body: some View {
        Button(intent: intent) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption.weight(.bold))
                if showsTitle {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 13)
            .frame(minHeight: 38)
            .foregroundStyle(fill == nil ? Color.primary : Color.white)
            .background(fill ?? Self.quietFill, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spoken))
    }
}

/// The buttons for a cooking state: Next (or Finish) always, and a minute and
/// Stop while a timer is on the activity.
struct CookingControls: View {
    let state: CookingActivityAttributes.ContentState
    let fill: Color
    let locale: Locale
    /// Icons only, where the island has no room for words.
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            if !state.timers.isEmpty {
                CookingActionButton(
                    intent: CookingAddMinuteIntent(),
                    title: CookingActivityText.addMinute(locale),
                    spoken: CookingActivityText.addMinuteA11y(locale),
                    symbol: "plus",
                    showsTitle: !compact
                )
                CookingActionButton(
                    intent: CookingStopTimerIntent(),
                    title: CookingActivityText.stop(locale),
                    spoken: CookingActivityText.stopA11y(locale),
                    symbol: "stop.fill",
                    showsTitle: false
                )
            }
            let isLast = state.step >= state.stepCount - 1
            CookingActionButton(
                intent: CookingNextStepIntent(),
                title: isLast ? CookingActivityText.finish(locale) : CookingActivityText.next(locale),
                spoken: CookingActivityText.nextA11y(locale),
                symbol: isLast ? "checkmark" : "chevron.right",
                fill: fill
            )
        }
    }
}
