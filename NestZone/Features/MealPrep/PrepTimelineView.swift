import SwiftUI

/// The merged plan as bars on a minute axis, one lane per recipe: long bars
/// for what cooks or rests by itself, short ones for hands-on work, and each
/// lane's portions on the days they are eaten under it. Static: nothing here
/// moves, and every position was worked out in the reducer.
struct PrepTimelineView: View {
    let timeline: PrepTimeline

    /// The palette the recipe cards use, so a lane reads like its dish.
    private static let colours: [Color] = [
        Palette.amber, Palette.indigo, Palette.hotPink, Palette.oceanBlue,
        Palette.eventOutdoor, Palette.violet, Palette.eventParty, Palette.cyan,
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label { Text(L10n.prepTimelineTotal(timeline.total)) } icon: { Image(systemName: "clock") }
                Spacer(minLength: 8)
                Label { Text(L10n.prepTimelineActive(timeline.active)) } icon: { Image(systemName: "hand.raised") }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondaryText)

            axis

            ForEach(timeline.lanes) { lane in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(Self.colours[lane.colour % Self.colours.count]).frame(width: 9, height: 9)
                        Text(verbatim: lane.title).font(.subheadline.weight(.semibold))
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary.opacity(0.5)).frame(height: 8).frame(maxHeight: .infinity)
                            ForEach(lane.bars) { bar in
                                Capsule()
                                    .fill(Self.colours[lane.colour % Self.colours.count].opacity(bar.passive ? 0.4 : 1))
                                    .frame(width: max(proxy.size.width * bar.width, 6), height: bar.passive ? 10 : 18)
                                    .offset(x: proxy.size.width * bar.start)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .frame(height: 22)
                    if !lane.portions.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "takeoutbag.and.cup.and.straw").font(.caption2)
                            Text(verbatim: lane.portions.joined(separator: " · "))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Label { Text(L10n.prepTimelineLegend) } icon: { Image(systemName: "info.circle") }
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
    }

    private var axis: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(timeline.ticks) { tick in
                    Text(verbatim: tick.label)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondaryText)
                        .fixedSize()
                        .position(x: min(max(proxy.size.width * tick.at, 18), proxy.size.width - 18), y: 7)
                }
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}
