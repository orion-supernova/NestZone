import ActivityKit
import SwiftUI
import WidgetKit

/// Cooking, on the lock screen, in the Dynamic Island, in StandBy and on a
/// paired Watch's Smart Stack.
///
/// Everything that moves is the system's: the countdowns are
/// `Text(timerInterval:)` and the rings `ProgressView(timerInterval:)`, drawn
/// from an end date, so the app never updates the activity to tick a clock and
/// nothing pulses (Reduce Motion has nothing of ours to turn off). The buttons
/// are `LiveActivityIntent`s that run in the app and pass through to the cook
/// screen (`CookingActivityChannel`).
struct CookingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CookingActivityAttributes.self) { context in
            CookingActivityRoot(
                attributes: context.attributes,
                state: context.state
            )
            .activitySystemActionForegroundColor(CookingAccent.set(for: context.attributes.themeID).ink)
        } dynamicIsland: { context in
            CookingIsland.make(
                attributes: context.attributes,
                state: context.state
            )
        }
        // The Watch's Smart Stack and StandBy ask for the small family.
        .supplementalActivityFamilies([.small])
    }
}

/// Picks the layout for the family the system is drawing.
private struct CookingActivityRoot: View {
    let attributes: CookingActivityAttributes
    let state: CookingActivityAttributes.ContentState

    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small:
            CookingSmallView(attributes: attributes, state: state)
        default:
            CookingLockScreenView(attributes: attributes, state: state)
        }
    }
}
