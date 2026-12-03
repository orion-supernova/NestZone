import ActivityKit
import SwiftUI
import WidgetKit

/// The shopping trip, on the lock screen and in the Dynamic Island. The server
/// pushes the counts as the list is ticked off; "Done shopping" is an intent
/// that runs in the app (`LiveActivityChannel`).
struct ShoppingTripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShoppingTripAttributes.self) { context in
            ShoppingTripLockScreenView(attributes: context.attributes, state: context.state)
                .activitySystemActionForegroundColor(CookingAccent.set(for: context.attributes.themeID ?? "").ink)
                .widgetURL(LiveActivityLink.url(.shopping, homeID: context.attributes.homeId))
        } dynamicIsland: { context in
            ShoppingTripIsland.make(attributes: context.attributes, state: context.state)
        }
    }
}

/// "Next up: milk, eggs": the names the server sent, joined for the locale.
private func nextLine(_ state: ShoppingTripAttributes.ContentState, locale: Locale) -> String {
    state.next.formatted(.list(type: .and, width: .narrow).locale(locale))
}

struct ShoppingTripLockScreenView: View {
    let attributes: ShoppingTripAttributes
    let state: ShoppingTripAttributes.ContentState

    var body: some View {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale

        Group {
            if state.ended {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(accent.ink)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LiveActivityText.shopEnded(locale))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                        Text(LiveActivityText.shopBought(state.bought, locale))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        CookingGlyph(symbol: "cart.fill", tint: accent.ink)
                        Text(LiveActivityText.shopTitle(locale))
                            .font(.headline)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(state.left == 0
                             ? LiveActivityText.shopAllBought(locale)
                             : LiveActivityText.shopLeft(state.left, locale))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.ink)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(LiveActivityText.shopA11y(left: state.left, bought: state.bought, locale)))

                    ProgressView(value: state.progress)
                        .progressViewStyle(.linear)
                        .tint(accent.ink)
                        .accessibilityHidden(true)

                    if !state.next.isEmpty {
                        Text(verbatim: nextLine(state, locale: locale))
                            .font(.subheadline)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack {
                        Text(LiveActivityText.shopBought(state.bought, locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Spacer(minLength: 8)
                        CookingActionButton(
                            intent: ShoppingTripDoneIntent(tripID: attributes.tripId),
                            title: LiveActivityText.shopFinish(locale),
                            spoken: LiveActivityText.shopFinish(locale),
                            symbol: "checkmark",
                            fill: accent.fill
                        )
                    }
                }
            }
        }
        .padding(16)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

enum ShoppingTripIsland {
    static func make(
        attributes: ShoppingTripAttributes,
        state: ShoppingTripAttributes.ContentState
    ) -> DynamicIsland {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale
        let summary = LiveActivityText.shopA11y(left: state.left, bought: state.bought, locale)

        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                CookingGlyph(symbol: state.ended ? "checkmark.seal.fill" : "cart.fill", tint: accent.ink)
            }
            DynamicIslandExpandedRegion(.trailing) {
                Text(state.ended
                     ? LiveActivityText.shopBought(state.bought, locale)
                     : LiveActivityText.shopLeft(state.left, locale))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.ink)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            DynamicIslandExpandedRegion(.center) {
                Text(state.ended ? LiveActivityText.shopEnded(locale) : LiveActivityText.shopTitle(locale))
                    .font(.headline)
                    .lineLimit(1)
            }
            DynamicIslandExpandedRegion(.bottom) {
                if !state.ended {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: state.progress)
                            .progressViewStyle(.linear)
                            .tint(accent.ink)
                            .accessibilityHidden(true)
                        HStack {
                            Text(verbatim: state.next.isEmpty ? "" : nextLine(state, locale: locale))
                                .font(.subheadline)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            CookingActionButton(
                                intent: ShoppingTripDoneIntent(tripID: attributes.tripId),
                                title: LiveActivityText.shopFinish(locale),
                                spoken: LiveActivityText.shopFinish(locale),
                                symbol: "checkmark",
                                fill: accent.fill,
                                showsTitle: false
                            )
                        }
                    }
                }
            }
        } compactLeading: {
            Image(systemName: state.ended ? "checkmark.seal.fill" : "cart.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        } compactTrailing: {
            Text("\(state.left)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(accent.ink)
                .accessibilityHidden(true)
        } minimal: {
            Image(systemName: state.ended ? "checkmark.seal.fill" : "cart.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        }
        .keylineTint(accent.ink)
        .widgetURL(LiveActivityLink.url(.shopping, homeID: attributes.homeId))
    }
}
