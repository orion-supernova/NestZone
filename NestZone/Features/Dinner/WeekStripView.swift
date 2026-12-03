import SwiftUI

/// Dinner Plus's week: the next seven dinners in a row, a tap to plan one,
/// and one button that puts the week's ingredients on the shopping list.
///
/// Tonight and tomorrow are free to plan; a day further out is Plus, so its
/// empty cells wear the lock and a tap asks for the paywall.
struct WeekStripView: View {
    let days: [WeekDay]
    let isPro: Bool
    let isShopping: Bool
    let shopped: WeekShopResult?
    let onDay: (String) -> Void
    let onShop: () -> Void

    @Environment(\.theme) private var theme
    @State private var shopTaps = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.dinnerWeekTitle)
                .groupLabel()
                .padding(.leading, 4)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(days) { day in
                        WeekDayCell(day: day, isLocked: day.offset >= 2 && !isPro) { onDay(day.key) }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Metrics.screenPadding)

            shopRow
        }
    }

    private var shopRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                shopTaps += 1
                onShop()
            } label: {
                Label {
                    Text(L10n.dinnerWeekShopButton).font(.subheadline.weight(.semibold))
                } icon: {
                    if isShopping {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "cart.badge.plus")
                    }
                }
            }
            .buttonStyle(.glass)
            .controlSize(.regular)
            .disabled(isShopping || !hasPlans)
            .proLocked(.mealPlanning, placement: .inset)
            .sensoryFeedback(.impact(weight: .light), trigger: shopTaps)

            // What it did, said as a stamp that lands once.
            if let shopped {
                Label {
                    Text(shopped.added == 0 && shopped.recipes == 0
                        ? L10n.dinnerWeekShopNothing
                        : L10n.dinnerWeekShopDone(shopped.added, shopped.skipped, shopped.recipes))
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                } icon: {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Palette.success)
                        .symbolEffect(.bounce, options: .nonRepeating, value: shopped)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
                .sensoryFeedback(.success, trigger: shopped)
            }
        }
        .animation(Motion.spring, value: shopped)
    }

    private var hasPlans: Bool { days.contains { $0.plan?.recipe != nil } }
}

private struct WeekDayCell: View {
    let day: WeekDay
    let isLocked: Bool
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(day.weekday)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(day.isToday ? AnyShapeStyle(.accentText) : AnyShapeStyle(.secondaryText))
                    .textCase(.uppercase)
                Text(day.number)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)

                if let plan = day.plan {
                    Image(systemName: plan.kind.symbol)
                        .font(.callout)
                        .foregroundStyle(.accentText)
                    Text(plan.headline ?? String(localized: plan.kind.title))
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(minHeight: 28, alignment: .top)
                } else {
                    Image(systemName: isLocked ? "lock.fill" : "plus")
                        .font(.callout)
                        .foregroundStyle(.secondaryText)
                    Text(L10n.dinnerWeekEmpty)
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                        .frame(minHeight: 28, alignment: .top)
                }
            }
            .frame(width: 84)
            .padding(.vertical, 10)
            .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
            .overlay {
                if day.isToday {
                    RoundedRectangle(cornerRadius: Metrics.tightRadius)
                        .strokeBorder(theme.accent, lineWidth: 1.5)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(day.weekday) \(day.number)"))
    }
}
