import ComposableArchitecture
import SwiftUI

/// This week's list, as a screen: a summary and the one action at the top, the
/// ingredients by aisle, and the week's dinners, the pantry and prep sessions
/// as quiet rows below.
struct MealPrepView: View {
    @Bindable var store: StoreOf<MealPrepFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var addTaps = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                if store.isLoading {
                    SkeletonList(rows: 5, height: 56)
                } else if store.loadFailed {
                    EmptyStateView(
                        title: L10n.mealprepLoadFailedTitle,
                        message: L10n.mealprepLoadFailedMessage,
                        symbol: "wifi.exclamationmark",
                        isCompact: true
                    )
                } else {
                    content
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, Metrics.stackSpacing)
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(L10n.mealprepListTitle))
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.send(.task).finish() }
        .navigationDestination(
            item: $store.scope(state: \.destination?.pantry, action: \.destination.pantry)
        ) { PantryView(store: $0) }
        .navigationDestination(
            item: $store.scope(state: \.destination?.sessions, action: \.destination.sessions)
        ) { PrepSessionsView(store: $0) }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.sections)
        .sensoryFeedback(.success, trigger: store.added) { _, new in (new?.added ?? 0) > 0 }
    }

    @ViewBuilder
    private var content: some View {
        if store.isEmpty {
            EmptyStateView(
                title: L10n.mealprepEmptyTitle,
                message: L10n.mealprepEmptyMessage,
                symbol: "calendar.badge.plus",
                isCompact: true
            )
        } else {
            summary.appear(0)
            ForEach(Array(store.sections.enumerated()), id: \.element.id) { index, section in
                aisle(section).appear(index + 1)
            }
            if !store.unparsed.isEmpty { unparsed }
            if !store.days.isEmpty { cooking }
        }
        shortcuts
    }

    // MARK: Summary and the one action

    private var summary: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.mealprepToBuy(store.missingCount))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .contentTransition(.numericText(value: Double(store.missingCount)))
                        .animation(reduceMotion ? nil : Motion.dataDraw, value: store.missingCount)
                    Spacer(minLength: 0)
                }
                if store.missingCount > 0 {
                    Button {
                        addTaps += 1
                        store.send(.addMissingTapped)
                    } label: {
                        HStack(spacing: 8) {
                            if store.isAdding {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "cart.badge.plus")
                            }
                            Text(L10n.mealprepAddMissing).font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.onAccent)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(theme.accentFill)
                    .disabled(store.isAdding)
                    .proLocked(.mealPlanning, placement: .inset)
                    .sensoryFeedback(.impact(weight: .light), trigger: addTaps)
                } else {
                    Label { Text(L10n.mealprepNothingToBuy) } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                }
                if let added = store.added { receipt(added) }
            }
        }
    }

    /// What the add did, as a stamp that lands once.
    private func receipt(_ added: AddPrepResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(Palette.success)
                .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? nil : added)
            Text(added.added == 0 ? L10n.mealprepAddedNothing : L10n.mealprepAddedStamp(added.added, added.skipped + added.onList, added.inPantry))
                .font(.footnote)
                .foregroundStyle(.secondaryText)
            Spacer(minLength: 0)
            if added.added > 0 {
                Button { store.send(.goToShoppingTapped) } label: {
                    Text(L10n.recipesDetailGoToList).font(.footnote.weight(.semibold))
                }
                .buttonStyle(.pressable)
            }
        }
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
        .accessibilityElement(children: .combine)
    }

    // MARK: Aisles

    private func aisle(_ section: MealPrepFeature.AisleSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PrepFormat.aisleTitle(section.id == "other" ? nil : section.id))
                .groupLabel()
                .padding(.leading, 4)
            GlassCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider().padding(.leading, 52) }
                        PrepRowView(
                            row: row,
                            isExpanded: store.expanded.contains(row.id),
                            onTap: { store.send(.rowTapped(row.id), animation: reduceMotion ? nil : Motion.spring) },
                            onHave: { store.send(.haveTapped(row.id)) }
                        )
                    }
                }
            }
        }
    }

    // MARK: Not counted

    private var unparsed: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.mealprepUnparsedTitle).groupLabel().padding(.leading, 4)
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.mealprepUnparsedNote)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    ForEach(store.unparsed) { line in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: line.raw).font(.subheadline)
                            Text(L10n.mealprepUnparsedFrom(line.title, line.day))
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // MARK: What is being cooked

    private var cooking: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.mealprepCookingTitle).groupLabel().padding(.leading, 4)
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(store.days) { day in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(verbatim: day.day)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.accentText)
                                .frame(width: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: day.title).font(.subheadline)
                                Text(PrepFormat.sourceLabel(day.source))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                            Spacer(minLength: 0)
                            if let servings = day.servings {
                                Label { Text(servings, format: .number) } icon: { Image(systemName: "person.2") }
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // MARK: Pantry and prep sessions

    private var shortcuts: some View {
        VStack(spacing: Metrics.stackSpacing) {
            ShortcutRow(
                symbol: "refrigerator",
                title: L10n.pantryTitle,
                subtitle: L10n.pantryShortcutHint
            ) { store.send(.pantryTapped) }
            ShortcutRow(
                symbol: "timer",
                title: L10n.prepSessionsTitle,
                subtitle: L10n.prepSessionsShortcutHint
            ) { store.send(.sessionsTapped) }
        }
    }
}

/// A link row to another screen in the family.
private struct ShortcutRow: View {
    let symbol: String
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.accentText)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(interactive: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// One ingredient: where it stands, its name and the amount, and, opened, which
/// recipes need it and the way to say the house has it.
private struct PrepRowView: View {
    let row: MealPrepFeature.Row
    let isExpanded: Bool
    let onTap: () -> Void
    let onHave: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var haveTaps = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onTap) {
                HStack(alignment: .center, spacing: 12) {
                    statusGlyph
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: row.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(row.status == .needed ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondaryText))
                            .multilineTextAlignment(.leading)
                        if let detail = row.detail {
                            Text(verbatim: detail)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 8)
                    if let need = row.need {
                        Text(verbatim: need)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(row.status == .needed ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondaryText))
                    }
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text(isExpanded ? L10n.mealprepRowCollapseHint : L10n.mealprepRowExpandHint))

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(row.sources) { source in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: source.day)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.accentText)
                                .frame(width: 64, alignment: .leading)
                            Text(verbatim: source.title).font(.caption)
                            Spacer(minLength: 0)
                            if let amount = source.amount {
                                Text(verbatim: amount).font(.caption).monospacedDigit().foregroundStyle(.secondaryText)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if row.status != .inPantry {
                        Button {
                            haveTaps += 1
                            onHave()
                        } label: {
                            Label { Text(L10n.mealprepHaveIt) } icon: { Image(systemName: "refrigerator") }
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .proLocked(.mealPlanning, placement: .inset)
                        .sensoryFeedback(.selection, trigger: haveTaps)
                    }
                }
                .padding(.leading, 54)
                .padding(.trailing, 14)
                .padding(.bottom, 12)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    @ViewBuilder
    private var statusGlyph: some View {
        switch row.status {
        case .needed:
            Image(systemName: "circle").foregroundStyle(.secondaryText)
        case .inPantry:
            Image(systemName: "refrigerator.fill").foregroundStyle(Palette.success)
        case .onList:
            Image(systemName: "cart.fill").foregroundStyle(.accentText)
        }
    }
}
