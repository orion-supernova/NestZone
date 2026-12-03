import ActivityKit
import SwiftUI
import WidgetKit

/// Tonight, on the lock screen and in the Dynamic Island: the dinner plan, who
/// is home for it, and the next thing on the calendar. Started by the server at
/// 16:00 house time and kept up to date by it; a tap opens the meals.
struct TonightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TonightAttributes.self) { context in
            TonightLockScreenView(attributes: context.attributes, state: context.state)
                .activitySystemActionForegroundColor(CookingAccent.set(for: context.attributes.themeID ?? "").ink)
                .widgetURL(LiveActivityLink.url(.tonight, homeID: context.attributes.homeId))
        } dynamicIsland: { context in
            TonightIsland.make(attributes: context.attributes, state: context.state)
        }
    }
}

extension TonightAttributes.ContentState {
    /// "Lasagne at home", "Ordering pizza", "Out at Luigi's"; `nil` with no plan.
    func dinnerLine(_ locale: Locale) -> LocalizedStringResource? {
        guard let dinner else { return nil }
        let title = dinner.title.flatMap { $0.isEmpty ? nil : $0 }
        switch dinner.mode {
        case .cook: return LiveActivityText.tonightCook(title, locale)
        case .order: return LiveActivityText.tonightOrder(title, locale)
        case .out: return LiveActivityText.tonightOut(title, locale)
        }
    }

    /// Who is eating: the count, or why there is none to give.
    func peopleLine(_ locale: Locale) -> LocalizedStringResource {
        if eating > 0 { return LiveActivityText.tonightEating(eating, locale) }
        if waiting > 0 { return LiveActivityText.tonightNobody(locale) }
        return LiveActivityText.tonightNobodyHome(locale)
    }

    /// "Mia, Sam and Lee", joined the way the locale says it.
    func namesLine(_ locale: Locale) -> String {
        names.formatted(.list(type: .and, width: .narrow).locale(locale))
    }

    /// What VoiceOver reads for the whole card, as one sentence.
    func spoken(_ locale: Locale) -> LocalizedStringResource {
        var parts: [String] = []
        if let dinner = dinnerLine(locale) { parts.append(String(localized: dinner)) }
        parts.append(String(localized: peopleLine(locale)))
        if let event { parts.append(event.title) }
        return LiveActivityText.tonightA11y(parts.joined(separator: ". "), locale)
    }
}

struct TonightLockScreenView: View {
    let attributes: TonightAttributes
    let state: TonightAttributes.ContentState

    var body: some View {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CookingGlyph(symbol: "moon.stars.fill", tint: accent.ink)
                Text(LiveActivityText.tonightTitle(locale))
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(state.peopleLine(locale))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Group {
                if let dinner = state.dinnerLine(locale) {
                    Label { Text(dinner).lineLimit(1) } icon: { Image(systemName: "fork.knife") }
                } else {
                    Label { Text(LiveActivityText.tonightNoPlan(locale)).lineLimit(1) } icon: { Image(systemName: "fork.knife") }
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)

            if !state.names.isEmpty {
                HStack(spacing: 6) {
                    Text(verbatim: state.namesLine(locale))
                        .lineLimit(1)
                    if state.late > 0 {
                        Text(LiveActivityText.tonightLate(state.late, locale))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
            } else if state.waiting > 0, state.eating > 0 {
                Text(LiveActivityText.tonightWaiting(state.waiting, locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let event = state.event {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .foregroundStyle(accent.ink)
                        .accessibilityHidden(true)
                    Text(verbatim: event.title)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(event.startDate, style: .time)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.subheadline)
            }
        }
        .padding(16)
        .environment(\.locale, locale)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(state.spoken(locale)))
    }
}

enum TonightIsland {
    static func make(
        attributes: TonightAttributes,
        state: TonightAttributes.ContentState
    ) -> DynamicIsland {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale
        let summary = state.spoken(locale)

        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                CookingGlyph(symbol: "moon.stars.fill", tint: accent.ink)
            }
            DynamicIslandExpandedRegion(.trailing) {
                Text(state.peopleLine(locale))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
            DynamicIslandExpandedRegion(.center) {
                Group {
                    if let dinner = state.dinnerLine(locale) {
                        Text(dinner)
                    } else {
                        Text(LiveActivityText.tonightTitle(locale))
                    }
                }
                .font(.headline)
                .lineLimit(1)
            }
            DynamicIslandExpandedRegion(.bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    if !state.names.isEmpty {
                        Text(verbatim: state.namesLine(locale))
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    if let event = state.event {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .foregroundStyle(accent.ink)
                                .accessibilityHidden(true)
                            Text(verbatim: event.title).lineLimit(1)
                            Spacer(minLength: 6)
                            Text(event.startDate, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.locale, locale)
            }
        } compactLeading: {
            Image(systemName: "moon.stars.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        } compactTrailing: {
            HStack(spacing: 2) {
                Image(systemName: "fork.knife")
                    .font(.caption2)
                Text("\(state.eating)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
            }
            .foregroundStyle(accent.ink)
            .accessibilityHidden(true)
        } minimal: {
            Image(systemName: "moon.stars.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        }
        .keylineTint(accent.ink)
        .widgetURL(LiveActivityLink.url(.tonight, homeID: attributes.homeId))
    }
}
