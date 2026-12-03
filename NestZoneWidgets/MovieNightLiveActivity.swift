import ActivityKit
import SwiftUI
import WidgetKit

/// A movie round, on the lock screen and in the Dynamic Island: how many have
/// swiped, what leads, and on a match, the film. The server pushes it; a tap
/// opens the round.
struct MovieNightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MovieNightAttributes.self) { context in
            MovieNightLockScreenView(attributes: context.attributes, state: context.state)
                .activitySystemActionForegroundColor(CookingAccent.set(for: context.attributes.themeID ?? "").ink)
                .widgetURL(LiveActivityLink.url(.movie, homeID: context.attributes.homeId))
        } dynamicIsland: { context in
            MovieNightIsland.make(attributes: context.attributes, state: context.state)
        }
    }
}

extension MovieNightAttributes.ContentState {
    /// 0...1 for the bar: people who have started, out of the house.
    var progress: Double {
        members > 0 ? min(Double(voted) / Double(members), 1) : 0
    }

    /// The headline: the match, or the round's title.
    func heading(fallback: String) -> String {
        title.isEmpty ? fallback : title
    }

    func a11y(fallback: String, locale: Locale) -> LocalizedStringResource {
        if let winner {
            return LiveActivityText.movieMatchA11y(winner.title, locale)
        }
        if members == 0 || voted == 0 {
            return LiveActivityText.movieNoVotesA11y(heading(fallback: fallback), locale)
        }
        return LiveActivityText.movieA11y(heading(fallback: fallback), voted: voted, members: members, locale)
    }
}

struct MovieNightLockScreenView: View {
    let attributes: MovieNightAttributes
    let state: MovieNightAttributes.ContentState

    var body: some View {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CookingGlyph(symbol: state.winner == nil ? "film.fill" : "popcorn.fill", tint: accent.ink)
                Text(LiveActivityText.movieTitle(locale))
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if state.winner == nil, state.members > 0 {
                    Text(LiveActivityText.movieVoted(state.voted, of: state.members, locale))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent.ink)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(state.a11y(fallback: attributes.title, locale: locale)))

            if let winner = state.winner {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LiveActivityText.movieMatch(locale))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(accent.ink)
                    Text(verbatim: winner.title)
                        .font(.headline)
                        .lineLimit(2)
                }
            } else {
                ProgressView(value: state.progress)
                    .progressViewStyle(.linear)
                    .tint(accent.ink)
                    .accessibilityHidden(true)

                if let leader = state.leader {
                    HStack(spacing: 8) {
                        Text(LiveActivityText.movieLeading(leader.title, locale))
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(LiveActivityText.movieYes(leader.yes, locale))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.ink)
                            .monospacedDigit()
                    }
                } else {
                    Text(verbatim: state.heading(fallback: attributes.title))
                        .font(.subheadline)
                        .lineLimit(1)
                    Text(LiveActivityText.movieNoVotes(locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

enum MovieNightIsland {
    static func make(
        attributes: MovieNightAttributes,
        state: MovieNightAttributes.ContentState
    ) -> DynamicIsland {
        let accent = CookingAccent.set(for: attributes.themeID ?? "")
        let locale = attributes.locale
        let symbol = state.winner == nil ? "film.fill" : "popcorn.fill"
        let summary = state.a11y(fallback: attributes.title, locale: locale)

        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                CookingGlyph(symbol: symbol, tint: accent.ink)
            }
            DynamicIslandExpandedRegion(.trailing) {
                if state.winner == nil, state.members > 0 {
                    Text("\(state.voted)/\(state.members)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent.ink)
                        .monospacedDigit()
                        .accessibilityHidden(true)
                }
            }
            DynamicIslandExpandedRegion(.center) {
                Group {
                    if let winner = state.winner {
                        Text(verbatim: winner.title)
                    } else {
                        Text(LiveActivityText.movieTitle(locale))
                    }
                }
                .font(.headline)
                .lineLimit(1)
            }
            DynamicIslandExpandedRegion(.bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    if state.winner != nil {
                        Text(LiveActivityText.movieMatch(locale))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.ink)
                    } else {
                        ProgressView(value: state.progress)
                            .progressViewStyle(.linear)
                            .tint(accent.ink)
                            .accessibilityHidden(true)
                        if let leader = state.leader, state.members > 0 {
                            Text(LiveActivityText.movieLeading(leader.title, locale))
                                .font(.subheadline)
                                .lineLimit(1)
                        } else {
                            Text(LiveActivityText.movieNoVotes(locale))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } compactLeading: {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        } compactTrailing: {
            Text(state.winner == nil && state.members > 0 ? "\(state.voted)/\(state.members)" : "")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(accent.ink)
                .accessibilityHidden(true)
        } minimal: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.ink)
                .accessibilityLabel(Text(summary))
        }
        .keylineTint(accent.ink)
        .widgetURL(LiveActivityLink.url(.movie, homeID: attributes.homeId))
    }
}
