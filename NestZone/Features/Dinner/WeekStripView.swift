import SwiftUI

/// Dinner Plus's week: the next seven dinners in a row, a tap to plan one,
/// and one button that puts the week's ingredients on the shopping list.
///
/// Tonight and tomorrow are free to plan; a day further out is Plus, so its
/// empty cells wear the lock and a tap asks for the paywall.
struct WeekStripView: View {
    let days: [WeekDay]
    let isPro: Bool
    let onDay: (String) -> Void
    let onServings: (String) -> Void
    let onList: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.dinnerWeekTitle)
                .groupLabel()
                .padding(.leading, 4)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(days) { day in
                        WeekDayCell(
                            day: day,
                            isLocked: day.offset >= 2 && !isPro,
                            onDay: { onDay(day.key) },
                            onServings: { onServings(day.key) }
                        )
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Metrics.screenPadding)

            listRow
        }
    }

    /// The way into the week's list. Reading it is free for every house; what
    /// it does with Plus is inside.
    private var listRow: some View {
        Button(action: onList) {
            HStack(spacing: 10) {
                Image(systemName: "checklist")
                    .foregroundStyle(.accentText)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.mealprepListButton)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(hasPlans ? L10n.mealprepListHint : L10n.mealprepListHintEmpty)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
            .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("MealsWeekList")
    }

    private var hasPlans: Bool { days.contains { $0.plan?.recipe != nil } }
}

private struct WeekDayCell: View {
    let day: WeekDay
    let isLocked: Bool
    let onDay: () -> Void
    let onServings: () -> Void

    @Environment(\.theme) private var theme
    @LivePlace private var place

    var body: some View {
        VStack(spacing: 4) {
            dayButton
            // How many it cooks for: its own tap, under the day's, so changing
            // a number never opens the dinner and the other way round.
            if day.plan?.recipe != nil {
                servingsChip
            }
        }
        .padding(.bottom, day.plan?.recipe != nil ? 8 : 0)
        .frame(width: 84)
        .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
        // Today's sheet is the yellow one.
        .paperTone(day.isToday ? .sun : .plain)
        .overlay {
            if day.isToday, place == nil {
                RoundedRectangle(cornerRadius: Metrics.tightRadius)
                    .strokeBorder(theme.accent, lineWidth: 1.5)
            }
        }
    }

    private static let onPlate = Palette.adaptive("2A1730", "2A1730", "1A0D1F", "1A0D1F")

    private var servingsChip: some View {
        Button(action: onServings) {
            Label {
                if let count = day.servings?.count {
                    Text(count, format: .number)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(count)))
                } else {
                    Text(verbatim: "–")
                }
            } icon: {
                Image(systemName: day.servings?.source == .override ? "person.2.fill" : "person.2")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(day.servings?.source == .override ? AnyShapeStyle(.accentText) : AnyShapeStyle(.secondaryText))
            .padding(.horizontal, 10)
            .frame(minHeight: Metrics.minTapTarget)
            .background(.quaternary.opacity(0.6), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(day.weekday) \(day.number), ") + (day.servings?.count.map { Text(L10n.mealprepServingsLabel($0)) } ?? Text(L10n.mealprepServingsUnset)))
        .accessibilityHint(Text(L10n.mealprepServingsHint))
    }

    private var dayButton: some View {
        Button(action: onDay) {
            VStack(spacing: 6) {
                Text(day.weekday)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(day.isToday ? AnyShapeStyle(.accentText) : AnyShapeStyle(.secondaryText))
                    .textCase(.uppercase)
                Text(day.number)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)

                if let plan = day.plan {
                    if place == nil {
                        Image(systemName: plan.kind.symbol)
                            .font(.callout)
                            .foregroundStyle(.accentText)
                    } else {
                        PlateArt(name: plan.headline ?? String(localized: plan.kind.title))
                            .frame(width: 54, height: 54)
                    }
                    Text(plan.headline ?? String(localized: plan.kind.title))
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(minHeight: 28, alignment: .top)
                } else {
                    if place == nil {
                        Image(systemName: isLocked ? "lock.fill" : "plus")
                            .font(.callout)
                            .foregroundStyle(.secondaryText)
                    } else {
                        PlateArt(empty: true)
                            .frame(width: 54, height: 54)
                            .overlay {
                                Image(systemName: isLocked ? "lock.fill" : "plus")
                                    .font(.footnote.weight(.bold))
                                    // On the plate, which is white in either appearance.
                                    .foregroundStyle(Self.onPlate)
                            }
                    }
                    Text(L10n.dinnerWeekEmpty)
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                        .frame(minHeight: 28, alignment: .top)
                }
            }
            .frame(width: 84)
            .padding(.top, 10)
            .padding(.bottom, day.plan?.recipe != nil ? 0 : 10)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(day.weekday) \(day.number)"))
    }
}
