import ComposableArchitecture
import SwiftUI

/// The "Find a time" sheet: who, how long, and what is free.
struct FindTimeSheet: View {
    let store: StoreOf<FindTimeFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Taps on a slot: the person's own, so they tick.
    @State private var picks = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                    peopleCard.appear(0)
                    lengthCard.appear(1)
                    results.appear(2)
                }
                .padding(Metrics.screenPadding)
                .padding(.bottom, 20)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.calendarPlusFindTime))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(L10n.commonClose) }
                }
            }
            .task { await store.send(.task).finish() }
            .sensoryFeedback(.selection, trigger: picks)
        }
    }

    private var peopleCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.findTimeWho).groupLabel()
                FlowLayout(spacing: 8) {
                    ForEach(store.members) { member in
                        Chip(
                            member.displayName,
                            isSelected: store.chosen.contains(member.id)
                        ) {
                            store.send(.memberToggled(member.id))
                        }
                    }
                }
            }
        }
    }

    private var lengthCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.findTimeLength).groupLabel()
                FlowLayout(spacing: 8) {
                    ForEach(FindTimeFeature.State.lengths, id: \.self) { minutes in
                        Chip(
                            Self.lengthText(minutes),
                            isSelected: store.minutes == minutes
                        ) {
                            store.send(.lengthPicked(minutes))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        if let error = store.failed {
            Text(error.errorDescription ?? "")
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
        } else if store.isLoading, store.result == nil {
            SkeletonList(rows: 4, height: 56)
        } else if let result = store.result {
            VStack(alignment: .leading, spacing: 10) {
                if !result.unknown.isEmpty {
                    Label {
                        Text(L10n.findTimeUnknown(store.unknownNames))
                    } icon: {
                        Image(systemName: "eye.slash")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                }
                if result.slots.isEmpty {
                    Text(L10n.findTimeNone)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                } else {
                    // Best one last in the prototype's pop; here the list is
                    // already ordered best first, so each lands 40 ms after
                    // the one above and a quick re-search is one wave.
                    ForEach(Array(result.slots.enumerated()), id: \.element.id) { index, slot in
                        slotRow(slot)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.7).combined(with: .opacity)
                            )
                            .animation(
                                (reduceMotion ? Motion.fade : Motion.pop).delay(Double(min(index, 12)) * 0.04),
                                value: result
                            )
                    }
                }
            }
            .opacity(store.isLoading ? 0.5 : 1)
            .animation(Motion.fade, value: store.isLoading)
        }
    }

    private func slotRow(_ slot: FreeSlot) -> some View {
        Button {
            picks += 1
            store.send(.slotTapped(slot))
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(slot.start.date, format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(L10n.locale))
                        .font(.subheadline.weight(.semibold))
                    Text(Self.range(slot))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiaryText)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }

    private static func range(_ slot: FreeSlot) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)
        return "\(slot.start.date.formatted(style)) – \(slot.end.date.formatted(style))"
    }

    static func lengthText(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(L10n.locale)
        )
    }
}
