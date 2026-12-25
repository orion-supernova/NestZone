import ComposableArchitecture
import SwiftUI

public struct ShoppingView: View {
    @Bindable var store: StoreOf<ShoppingFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @LivePlace private var place
    @FocusState private var isComposerFocused: Bool
    /// Aisles are Plus: a house without it gets the flat list with the
    /// Categories option locked, and no picker. The server writes the plain
    /// category for it either way. Every aisle decision reads
    /// `store.effectiveGrouped`, never the stored choice.

    /// Things this person ticked off here, for the haptic. Counted at the tap,
    /// not read off the item: an item also changes when somebody else buys it,
    /// and that is their phone's to buzz. On the list rather than the row,
    /// because a ticked row moves to the purchased section in the same frame —
    /// the row that was tapped is already on its way out.
    @State private var bought = 0
    /// Lines sent from the composer, for the arrow's hop and its tap.
    @State private var sends = 0
    /// The spinner waits a beat before it takes the arrow's place. A quick
    /// server never shows it, and the hop is what answers the tap.
    @State private var showsAddSpinner = false
    /// Lists this person finished with their own tick, for the bag.
    @State private var finished = 0
    /// Items just ticked here, as they were before the tick. The write has
    /// already gone; only the picture lags while the row leaves its group.
    @State private var leaving: [ShoppingItemID: Leaving] = [:]
    @Environment(\.glassListStyle) private var listStyle

    private struct Leaving {
        let before: ShoppingItem
        let tap: Int
    }

    private var held: [ShoppingItemID: ShoppingItem] { leaving.mapValues(\.before) }

    private func isLeaving(_ id: ShoppingItemID) -> Bool {
        leaving[id] != nil && store.items[id: id]?.isPurchased == true
    }

    /// Everything the list shows, kept out of `body` — inline, the whole
    /// screen was one expression and the compiler gave up type-checking it.
    @ViewBuilder
    private var content: some View {
        if store.isLoading {
            SkeletonList(rows: 5, height: 52)
                .glassListRow()
        } else if store.items.isEmpty {
            EmptyStateView(
                title: L10n.shoppingEmptyTitle,
                message: L10n.shoppingEmptyMessage,
                symbol: "cart"
            )
            .padding(.top, 48)
            .glassListRow()
        } else {
            header
            tripRow
            // Each group is a sheet, and they take turns through the tones in
            // the order they are read.
            let events = store.state.eventGroups(holding: held)
            let parts = store.state.partGroups(holding: held)
            let meals = store.state.mealGroups(holding: held)
            let afterMeals = events.count + parts.count + meals.count
            eventSections(events, from: 0)
            partSections(parts, from: events.count)
            mealSections(meals, from: events.count + parts.count)
            // Shown to every house; a free one sees List chosen and
            // Categories locked, the paywall on a tap.
            viewModeToggle
            if store.effectiveGrouped {
                pendingSections(from: afterMeals)
            } else {
                flatSection(tone: .turn(afterMeals))
            }
            purchasedSection
        }
    }

    /// Every fold on the screen as one comparable value.
    private struct Folds: Equatable {
        let categories: Set<ShoppingItem.Category>
        let meals: Set<RecipeID>
        let events: Set<EventID>
        let issues: Set<IssueID>
    }

    private var folds: Folds {
        Folds(
            categories: store.collapsed,
            meals: store.collapsedMeals,
            events: store.collapsedEvents,
            issues: store.collapsedIssues
        )
    }

    /// A heading row: the screen's side padding, air above it to stand in for
    /// the section spacing the stack used to provide, and the row gap below.
    private var headerInsets: EdgeInsets {
        .init(
            top: Metrics.sectionSpacing,
            leading: Metrics.screenPadding,
            bottom: Metrics.stackSpacing,
            trailing: Metrics.screenPadding
        )
    }

    public init(store: StoreOf<ShoppingFeature>) {
        self.store = store
    }

    /// A real `List`, so every swipe on this screen is the system's.
    ///
    /// It was a `LazyVStack` behind `SwipeToDelete`, which worked until the row
    /// surface started leaning toward the finger and the two began racing for
    /// the same touch. Recipes and Tasks went this way first;
    /// `UISwipeActionsConfiguration` does not race anything.
    ///
    /// The headers are rows rather than `Section` headers on purpose: a plain
    /// `List` pins section headers to the top as you scroll, and an aisle
    /// heading that sticks over a card it no longer belongs to is worse than
    /// one that scrolls away.
    public var body: some View {
        List {
            ShoppingSceneryRow(store: store)
            content
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 120, for: .scrollContent)
        // Rows are as tall as their card; without this the chips and headers
        // are padded out to the system's 44pt minimum.
        .environment(\.defaultMinListRowHeight, 0)
        // A collapse is a row insertion now, so the List animates it — but only
        // if the change arrives inside an animation. One value for all four
        // kinds of fold, because four `.animation` modifiers on a list this
        // size is four more things for the type checker to chew on.
        .animation(Motion.spring, value: folds)
        .background(Backdrop(tint: theme.accent))
        .overlay { BagMoment(trigger: finished) }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let pending = store.pendingDeletion {
                    UndoToast(L10n.shoppingItemDeleted(pending.name)) {
                        store.send(.undoDeleteTapped)
                    }
                    .padding(.horizontal, Metrics.screenPadding)
                }
                composer
            }
            .animation(Motion.spring, value: store.pendingDeletion)
        }
        .navigationTitle(Text(L10n.managementModuleShoppingTitle))
        .navigationBarTitleDisplayMode(.inline)
        .segmentToolbar {
            if !store.purchased.isEmpty || store.state.isClearing(.purchased) {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        store.send(.clearPurchasedTapped)
                    } label: {
                        if store.state.isClearing(.purchased) {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "trash")
                        }
                    }
                    .disabled(store.state.isClearing(.purchased))
                    .accessibilityLabel(Text(L10n.shoppingClearPurchased))
                }
            }
        }
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(Motion.spring, value: store.items)
        .sensoryFeedback(.success, trigger: bought)
        // A clear in flight only ever starts from this person confirming one —
        // no push from another phone puts a group in `clearing` — so the thud
        // can be keyed on it directly. It lands as the rows go.
        .sensoryFeedback(.impact(weight: .medium), trigger: store.clearing.count) { old, new in
            new > old
        }
    }

    /// Every checkbox on the screen goes through here, so the moment a list is
    /// finished is this person's own last tick and nobody else's. The write
    /// goes at the tap; in a place a copy keeps the row's slot while it leaves.
    private func toggle(_ item: ShoppingItem) {
        let isBought = store.items[id: item.id]?.isPurchased == true
        let wasLast = !isBought && store.leftCount == 1
        if isLeaving(item.id) {
            // A quick second tap: an ordinary untick.
            leaving[item.id] = nil
        } else if place != nil, !isBought {
            let tap = bought
            leaving[item.id] = Leaving(before: item, tap: tap)
            Task {
                try? await Task.sleep(for: .seconds(0.65))
                guard leaving[item.id]?.tap == tap else { return }
                withAnimation(Motion.spring) { leaving[item.id] = nil }
            }
        }
        store.send(.togglePurchased(item.id))
        if wasLast { finished += 1 }
    }

    private func row(
        _ item: ShoppingItem, index: Int, count: Int, tone: PaperTone, showsCategory: Bool = false
    ) -> some View {
        ShoppingRow(
            item: item,
            showsCategory: showsCategory,
            isHeld: isLeaving(item.id),
            position: place == nil ? nil : PaperRowPosition(index: index, count: count),
            tone: tone,
            onTick: { bought += 1 },
            onToggle: { toggle(item) }
        )
        // Rows that share a sheet lie against each other.
        .glassListRow(insets: .init(
            top: 0, leading: Metrics.screenPadding,
            bottom: place == nil || index == count - 1 ? listStyle.rowGap : 0, trailing: Metrics.screenPadding
        ))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            // A row on its way out is only a picture: nothing to swipe.
            if !isLeaving(item.id) {
                Button(role: .destructive) {
                    store.send(.deleteTapped(item.id))
                } label: {
                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                }
            }
        }
    }

    /// The composer's send. Counted only when there is something to send, so a
    /// return on an empty field neither hops nor taps.
    private func add() {
        if store.canAdd { sends += 1 }
        store.send(.addTapped)
    }

    /// How much of the shop is done, at a glance. Where the counter is drawn
    /// its bowl shows the share, so only the numbers are left to write.
    @ViewBuilder
    private var header: some View {
        if place == nil {
            progressCard
        } else {
            tally
        }
    }

    private var tally: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                AnimatedNumber(store.leftCount)
                    .font(.system(.body, design: .rounded, weight: .bold))
                Text(L10n.shoppingStatsLeft)
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: "·").foregroundStyle(.secondaryText)
                AnimatedNumber(store.doneCount)
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.successText)
                Text(L10n.shoppingStatsDone)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                Spacer(minLength: 8)
                if !store.purchased.isEmpty {
                    Button { store.send(.clearPurchasedTapped) } label: {
                        Text(L10n.shoppingClearPurchased)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.accentText)
                            .lineLimit(1)
                            .frame(minHeight: 32)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                    .disabled(store.state.isClearing(.purchased))
                }
            }
            Capsule()
                .fill(PlacePalette.track)
                .overlay {
                    Rectangle()
                        .fill(theme.accentFill)
                        .scaleEffect(x: store.progress, anchor: .leading)
                        .animation(reduceMotion ? nil : Motion.pop, value: store.progress)
                }
                .clipShape(.capsule)
                .frame(height: 9)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .contain)
        .glassListRow(insets: .init(
            top: 0,
            leading: Metrics.screenPadding,
            bottom: Metrics.stackSpacing,
            trailing: Metrics.screenPadding
        ))
    }

    private var progressCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .strokeBorder(.quaternary, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: store.progress)
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(store.progress, format: .percent.precision(.fractionLength(0)))
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    // Rolls with the ring rather than snapping ahead of it.
                    .contentTransition(.numericText(value: store.progress))
            }
            .frame(width: 58, height: 58)
            .animation(Motion.spring, value: store.progress)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.shoppingHeaderTitle)
                    .font(.headline)
                Text(L10n.shoppingHeaderSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    AnimatedNumber(store.leftCount)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text(L10n.shoppingStatsLeft)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                HStack(spacing: 4) {
                    AnimatedNumber(store.doneCount)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(Palette.successText)
                    Text(L10n.shoppingStatsDone)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
        .padding(Metrics.cardPadding)
        .glassCard()
        .accessibilityElement(children: .combine)
        .glassListRow(insets: .init(
            top: 0,
            leading: Metrics.screenPadding,
            bottom: Metrics.stackSpacing,
            trailing: Metrics.screenPadding
        ))
    }

    /// "Going shopping" while nobody is, "Done shopping" for the person who
    /// is, and a line naming whoever else is. In the content, not the bar: the
    /// bar keeps its one left tool.
    @ViewBuilder
    private var tripRow: some View {
        if store.myTrip != nil {
            HStack(spacing: 12) {
                Label { Text(L10n.shoppingTripMine).font(.subheadline.weight(.semibold)) } icon: {
                    Image(systemName: "cart.fill").foregroundStyle(theme.accent)
                }
                Spacer(minLength: 8)
                SecondaryButton(L10n.shoppingTripDone) { store.send(.doneShoppingTapped) }
            }
            .padding(Metrics.cardPadding)
            .glassCard()
            .glassListRow(insets: tripInsets)
        } else if let other = store.otherTrip, let name = other.name {
            Label { Text(L10n.shoppingTripOther(name)).font(.subheadline) } icon: {
                Image(systemName: "cart").foregroundStyle(theme.accent)
            }
            .foregroundStyle(.secondaryText)
            .glassListRow(insets: tripInsets)
        } else {
            Button { store.send(.startTripTapped) } label: {
                HStack(spacing: 10) {
                    Image(systemName: store.isStartingTrip ? "hourglass" : "cart")
                        .foregroundStyle(theme.accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L10n.shoppingTripStart).font(.subheadline.weight(.semibold))
                        Text(L10n.shoppingTripHint).font(.caption).foregroundStyle(.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(Metrics.cardPadding)
                .glassCard()
            }
            .buttonStyle(.plain)
            .disabled(store.isStartingTrip)
            .glassListRow(insets: tripInsets)
        }
    }

    private var tripInsets: EdgeInsets {
        .init(top: 0, leading: Metrics.screenPadding, bottom: Metrics.stackSpacing, trailing: Metrics.screenPadding)
    }

    /// Grouped by aisle, or one flat list. Remembered between visits.
    private var viewModeToggle: some View {
        HStack(spacing: 8) {
            ForEach([true, false], id: \.self) { grouped in
                Chip(
                    String(localized: grouped
                        ? L10n.shoppingCategoriesViewMode
                        : L10n.shoppingListViewMode),
                    symbol: grouped ? "rectangle.3.group" : "list.bullet",
                    isSelected: store.effectiveGrouped == grouped
                ) {
                    store.send(.viewModeToggled(grouped: grouped))
                }
                .proLocked(if: grouped ? .shoppingCategories : nil)
            }
            Spacer(minLength: 0)
        }
        .animation(Motion.spring, value: store.effectiveGrouped)
        .glassListRow(insets: headerInsets)
    }

    /// One flat list of everything outstanding.
    private func flatSection(tone: PaperTone) -> some View {
        let items = store.state.pendingFlat(holding: held)
        return ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            row(item, index: index, count: items.count, tone: tone, showsCategory: store.pro.isPro)
        }
    }

    /// Everything that is on the list for something in the calendar, under the
    /// event it belongs to.
    ///
    /// The outermost grouping, above the meals: when a household is shopping for
    /// Saturday, "Saturday" is the thing they are shopping for, and its four
    /// recipes and six loose items split across four aisles is exactly the
    /// problem the meal groups were introduced to solve one level down.
    private func eventSections(
        _ groups: [(eventID: EventID, title: String, items: [ShoppingItem])], from base: Int
    ) -> some View {
        ForEach(Array(groups.enumerated()), id: \.element.eventID) { number, group in
            let isCollapsed = store.state.isCollapsed(event: group.eventID)
            GroupHeader(
                symbol: "calendar",
                title: String(localized: L10n.shoppingForEvent(group.title)),
                done: store.state.doneCount(inEvent: group.eventID),
                total: store.state.totalCount(inEvent: group.eventID),
                isCollapsed: isCollapsed,
                isClearing: store.state.isClearing(.event(group.eventID)),
                onToggle: { store.send(.eventToggled(group.eventID)) },
                onClear: { store.send(.clearEventTapped(group.eventID)) }
            )
            .glassListRow(insets: headerInsets)

            if !isCollapsed {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index, count: group.items.count, tone: .turn(base + number))
                }
            }
        }
    }

    /// Everything on the list because something is broken, under the repair it
    /// belongs to.
    ///
    /// Between the events and the meals, which is the order the reasons actually
    /// nest: a party is an occasion, a repair is a job, a recipe is a dish. Its
    /// own group for the same reason a party's shopping is — the washer and the
    /// PTFE tape are one errand, and split across the hardware and household
    /// aisles they are two things nobody remembers are related.
    private func partSections(
        _ groups: [(issueID: IssueID, title: String, items: [ShoppingItem])], from base: Int
    ) -> some View {
        ForEach(Array(groups.enumerated()), id: \.element.issueID) { number, group in
            let isCollapsed = store.state.isCollapsed(issue: group.issueID)
            GroupHeader(
                symbol: "wrench.adjustable.fill",
                title: String(localized: L10n.shoppingForRepair(group.title)),
                done: store.state.doneCount(inIssue: group.issueID),
                total: store.state.totalCount(inIssue: group.issueID),
                isCollapsed: isCollapsed,
                isClearing: store.state.isClearing(.issue(group.issueID)),
                onToggle: { store.send(.issueToggled(group.issueID)) },
                onClear: { store.send(.clearPartsTapped(group.issueID)) }
            )
            .glassListRow(insets: headerInsets)

            if !isCollapsed {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index, count: group.items.count, tone: .turn(base + number))
                }
            }
        }
    }

    /// Everything that came over from a recipe, under the meal it belongs to.
    ///
    /// Above the aisles on purpose: a meal is a thing you are shopping *for*,
    /// and splitting its ingredients across four category headings is exactly
    /// what makes a recipe hard to shop.
    private func mealSections(
        _ groups: [(recipeID: RecipeID, title: String, items: [ShoppingItem])], from base: Int
    ) -> some View {
        ForEach(Array(groups.enumerated()), id: \.element.recipeID) { number, group in
            let isCollapsed = store.state.isCollapsed(meal: group.recipeID)
            GroupHeader(
                symbol: "fork.knife",
                title: String(localized: L10n.shoppingForRecipe(group.title)),
                done: store.state.doneCount(inMeal: group.recipeID),
                total: store.state.totalCount(inMeal: group.recipeID),
                isCollapsed: isCollapsed,
                isClearing: store.state.isClearing(.meal(group.recipeID)),
                onToggle: { store.send(.mealToggled(group.recipeID)) },
                onClear: { store.send(.clearMealTapped(group.recipeID)) }
            )
            .glassListRow(insets: headerInsets)

            if !isCollapsed {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index, count: group.items.count, tone: .turn(base + number))
                }
            }
        }
    }

    private func pendingSections(from base: Int) -> some View {
        ForEach(Array(store.state.pendingByCategory(holding: held).enumerated()), id: \.element.category) { number, group in
            let isCollapsed = store.state.isCollapsed(group.category)
            CategoryHeader(
                category: group.category,
                done: store.state.doneCount(in: group.category),
                total: store.state.totalCount(in: group.category),
                isCollapsed: isCollapsed,
                isClearing: store.state.isClearing(.category(group.category)),
                onToggle: { store.send(.categoryToggled(group.category)) },
                onClear: { store.send(.clearCategoryTapped(group.category)) }
            )
            .glassListRow(insets: headerInsets)

            if !isCollapsed {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index, count: group.items.count, tone: .turn(base + number))
                }
            }
        }
    }

    @ViewBuilder
    private var purchasedSection: some View {
        let items = store.state.purchased(holding: held)
        if !items.isEmpty {
            Group {
                if place == nil {
                    SectionHeader(L10n.shoppingPurchasedSection, symbol: "checkmark.circle")
                } else {
                    Text(L10n.shoppingPurchasedSection)
                        .displayFont(.title3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .glassListRow(insets: headerInsets)

            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item, index: index, count: items.count, tone: .mint)
            }
        }
    }

    /// Pinned to the bottom so adding several things in a row never requires
    /// scrolling back up or reopening a sheet.
    private var composer: some View {
        HStack(spacing: 10) {
            if store.pro.isPro {
                Menu {
                    Picker(selection: $store.draftCategory) {
                        ForEach(ShoppingItem.Category.allCases, id: \.self) { category in
                            Label { Text(category.title) } icon: {
                                Image(systemName: category.symbol)
                            }
                            .tag(category)
                        }
                    } label: { EmptyView() }
                } label: {
                    Image(systemName: store.draftCategory.symbol)
                        .font(.body.weight(.semibold))
                        .frame(width: 40, height: 40)
            }
            .accessibilityLabel(Text(store.draftCategory.title))
            }

            TextField(text: $store.draft) {
                Text(L10n.shoppingAddPlaceholder)
            }
            .focused($isComposerFocused)
            .segmentFocus($isComposerFocused)
            .submitLabel(.done)
            .onSubmit(add)

            Button(action: add) {
                // An item has no id until the server answers, so it cannot be
                // shown as a row yet. The button says the work is happening
                // instead — before, typing and sending looked identical to
                // typing and nothing at all. First the arrow hops, which is the
                // answer to the tap; the spinner takes over only if the server
                // is still thinking a beat later.
                if showsAddSpinner {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 28, height: 28)
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .symbolEffect(.bounce.up, value: reduceMotion ? 0 : sends)
                        .frame(width: 28, height: 28)
                }
            }
            .buttonStyle(.pressable)
            .disabled(!store.canAdd)
            .opacity(store.canAdd || store.pendingAdds > 0 ? 1 : 0.4)
            .animation(Motion.fade, value: store.canAdd)
            .animation(Motion.fade, value: store.pendingAdds > 0)
            .animation(Motion.fade, value: showsAddSpinner)
            .sensoryFeedback(.impact(weight: .light), trigger: sends)
            .accessibilityLabel(Text(L10n.commonAdd))
            .task(id: store.pendingAdds > 0) {
                guard store.pendingAdds > 0 else {
                    showsAddSpinner = false
                    return
                }
                // Long enough for the hop to finish. A cancelled sleep returns
                // at once, so a quick answer never shows the spinner at all.
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled else { return }
                showsAddSpinner = store.pendingAdds > 0
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
    }
}

/// The counter and its bowl, from the list this screen already holds.
private struct ShoppingSceneryRow: View {
    let store: StoreOf<ShoppingFeature>
    @LivePlace private var place

    var body: some View {
        // Nothing at all in the plain look, not an empty row.
        if place != nil {
            PlaceScenery(CounterScenery.self, model: model)
                .padding(.bottom, Metrics.stackSpacing)
                .sceneryRow()
        }
    }

    private var model: CounterScenery.Model {
        CounterScenery.Model(bought: store.doneCount, total: store.totalCount)
    }
}

private struct ShoppingRow: View {
    let item: ShoppingItem
    /// The flat view has no section headers, so each row says which aisle it is
    /// in. In the grouped view that would just repeat the header.
    var showsCategory: Bool = false
    /// Ticked and already sent; drawn here only while it leaves.
    let isHeld: Bool
    let position: PaperRowPosition?
    let tone: PaperTone
    /// The tap itself, for the haptic.
    let onTick: () -> Void
    let onToggle: () -> Void

    @State private var isLeaving = false

    /// Ticks from this checkbox, for the pop — local, so an item somebody else
    /// bought changes its glyph without celebrating a tap nobody here made.
    /// The haptic is the list's: see `ShoppingView.bought`.
    @State private var pops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Just the card. The swipe belongs to the `List` this row sits in — a
    /// hand-built one lost the touch to whatever else wanted it.
    var body: some View {
        card
            // Tipped toward the counter and dropped in.
            .rotationEffect(.degrees(isLeaving ? -5 : 0))
            .scaleEffect(isLeaving ? 0.45 : 1, anchor: .top)
            .offset(y: isLeaving ? -56 : 0)
            .opacity(isLeaving ? 0 : 1)
            .accessibilityHidden(isHeld)
            // The box and the strike get a beat, then into the bag.
            .task(id: isHeld) {
                guard isHeld else { return isLeaving = false }
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled, !reduceMotion else { return }
                withAnimation(.easeIn(duration: 0.2)) { isLeaving = true }
            }
    }

    private var isDone: Bool { item.isPurchased || isHeld }

    private var card: some View {
        HStack(spacing: 12) {
            Button(action: toggle) {
                Group {
                    if position != nil {
                        PaperCheck(isOn: isDone)
                    } else {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isDone ? Palette.success : Palette.textSecondary)
                            // The tick grows out of the ring rather than swapping in.
                            .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp)))
                    }
                }
                    // Squash, overshoot, settle: the box answers the thumb.
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? 0 : pops) { content, scale in
                        content.scaleEffect(scale)
                    } keyframes: { _ in
                        CubicKeyframe(0.8, duration: 0.08)
                        SpringKeyframe(1.18, duration: 0.12)
                        SpringKeyframe(1, duration: 0.15, spring: .init(duration: 0.15, bounce: 0.5))
                    }
                    .frame(width: 32, height: 32)
                    .contentShape(.circle)
                    .overlay { if position != nil { PaperPop(trigger: pops) } }
            }
            .buttonStyle(.pressable)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.subheadline)
                    .foregroundStyle(isDone ? Palette.textSecondary : .primary)
                    .lineLimit(1)
                    // The line alone, swept across by a copy of the name whose
                    // letters are clear; there only while the item is bought.
                    .overlay(alignment: .leading) {
                        if isDone {
                            Text(item.name)
                                .font(.subheadline)
                                .strikethrough(color: Palette.textSecondary)
                                .foregroundStyle(.clear)
                                .lineLimit(1)
                                .transition(strikeTransition)
                                .accessibilityHidden(true)
                        }
                    }
                if showsCategory {
                    Label {
                        Text(item.category.title)
                    } icon: {
                        Image(systemName: item.category.symbol)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                }
            }

            Spacer(minLength: 0)

            if let quantity = item.quantity, quantity > 1 {
                Text(quantity, format: .number.precision(.fractionLength(0...1)))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: quantity))
                    .animation(Motion.spring, value: quantity)
            }
        }
        .sheetRow(position, tone: tone)
        .animation(Motion.spring, value: isDone)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item.isPurchased ? [.isButton, .isSelected] : .isButton)
    }

    /// Only buying pops; putting something back on the list is a correction.
    /// Reduce Motion keeps the glyph and the haptic and drops the squash.
    private func toggle() {
        if !item.isPurchased, !isHeld {
            pops += 1
            onTick()
        }
        onToggle()
    }

    private var strikeTransition: AnyTransition {
        reduceMotion ? .opacity : AnyTransition(Strike()).animation(.easeOut(duration: 0.25))
    }

    /// The strikethrough drawing itself across the name, left to right. A
    /// horizontal scale rather than a mask: the letters on this layer are
    /// clear, so the line is all there is to stretch.
    private struct Strike: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content.scaleEffect(x: phase.isIdentity ? 1 : 0.01, anchor: .leading)
        }
    }
}

/// A collapsible aisle header with its own progress.
private struct CategoryHeader: View {
    let category: ShoppingItem.Category
    let done: Int
    let total: Int
    let isCollapsed: Bool
    let isClearing: Bool
    let onToggle: () -> Void
    let onClear: () -> Void

    @LivePlace private var place

    var body: some View {
        HStack(spacing: 4) {
        Button(action: onToggle) {
            HStack(spacing: 10) {
                if place == nil {
                    Image(systemName: category.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(width: 28, height: 28)
                        .background(.tint.opacity(0.14), in: .circle)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(category.title)
                        .modifier(SheetTitle(isPaper: place != nil))
                        .foregroundStyle(.primary)
                    Text(L10n.shoppingCategoryCompletedItems(done, total))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.accessory)
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text(isCollapsed ? L10n.commonSeeAll : L10n.commonClose))

            GroupMenu(isClearing: isClearing, onClear: onClear)
        }
        .animation(Motion.spring, value: isCollapsed)
    }
}

/// The destructive action a group header carries. Its own control, because a
/// `Button` inside another `Button`'s label never receives a tap.
private struct GroupMenu: View {
    /// True while this group's clear is still in flight. The rows are already
    /// gone — this is here so a slow network reads as work in progress rather
    /// than as a menu that did nothing.
    var isClearing: Bool = false
    let onClear: () -> Void

    var body: some View {
        Menu {
            Button(role: .destructive, action: onClear) {
                Label { Text(L10n.shoppingRemoveAll) } icon: {
                    Image(systemName: "trash")
                }
            }
        } label: {
            Group {
                if isClearing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Palette.accessoryStrong)
                }
            }
            .frame(width: 36, height: 36)
            .contentShape(.rect)
        }
        .disabled(isClearing)
        .animation(Motion.fade, value: isClearing)
        .accessibilityLabel(Text(L10n.shoppingRemoveAll))
    }
}


/// A foldable heading for anything the list is shopping *for* — a meal, an
/// event — with its own progress. The aisle headers' twin.
///
/// One view for both, because they differ only in a symbol and a phrase: two
/// copies of this drifted apart in every other place this app tried it.
private struct GroupHeader: View {
    let symbol: String
    let title: String
    let done: Int
    let total: Int
    let isCollapsed: Bool
    let isClearing: Bool
    let onToggle: () -> Void
    let onClear: () -> Void

    @LivePlace private var place

    var body: some View {
        HStack(spacing: 4) {
        Button(action: onToggle) {
            HStack(spacing: 10) {
                if place == nil {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(width: 28, height: 28)
                        .background(.tint.opacity(0.14), in: .circle)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .modifier(SheetTitle(isPaper: place != nil))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(L10n.shoppingCategoryCompletedItems(done, total))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.accessory)
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text(isCollapsed ? L10n.commonSeeAll : L10n.commonClose))

            GroupMenu(isClearing: isClearing, onClear: onClear)
        }
        .animation(Motion.spring, value: isCollapsed)
    }
}

/// A group's name: the place's own lettering on paper.
private struct SheetTitle: ViewModifier {
    let isPaper: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPaper {
            content.displayFont(.title3)
        } else {
            content.font(.subheadline.weight(.semibold))
        }
    }
}

/// The list is done: a paper bag stands up, folds its top over and throws a
/// few scraps, then leaves. Only the person's own last tick gets here.
private struct BagMoment: View {
    let trigger: Int

    @State private var isShown = false
    @State private var isClosed = false
    /// The last one shown: coming back to the screen is not another.
    @State private var played = 0
    @State private var scraps = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isShown {
                VStack(spacing: 10) {
                    bag
                    Text(L10n.listsAllBought)
                        .displayFont(.title3)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .glassCard()
                .overlay(alignment: .top) { PaperPop(trigger: scraps).padding(.top, 44) }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .task(id: trigger) {
            guard trigger > played else { return }
            played = trigger
            isClosed = false
            withAnimation(Motion.pop) { isShown = true }
            AccessibilityNotification.Announcement(String(localized: L10n.listsAllBought)).post()
            try? await Task.sleep(for: .seconds(0.45))
            withAnimation(reduceMotion ? nil : Motion.pop) { isClosed = true }
            scraps += 1
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(Motion.fade) { isShown = false }
        }
    }

    private var bag: some View {
        VStack(spacing: 0) {
            // The top, standing open until it folds over the front.
            UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                .fill(Palette.bagFold)
                .frame(width: 70, height: 20)
                .scaleEffect(y: isClosed ? -0.9 : 1, anchor: .bottom)
                .zIndex(1)
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10)
                .fill(Palette.bagBody)
                .frame(width: 76, height: 72)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.title.weight(.heavy))
                        .foregroundStyle(Palette.tickInk)
                        .opacity(isClosed ? 1 : 0)
                        .scaleEffect(isClosed || reduceMotion ? 1 : 0.2)
                        .offset(y: 8)
                }
        }
        .accessibilityHidden(true)
    }
}

extension Palette {
    public static let bagBody = Color(hex: "B9854A")
    public static let bagFold = Color(hex: "D9A862")
}
