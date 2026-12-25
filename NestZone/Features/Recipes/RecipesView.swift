import ComposableArchitecture
import SwiftUI

public struct RecipesView: View {
    @Bindable var store: StoreOf<RecipesFeature>

    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @LivePlace private var place
    /// The card with its delete button out, one at a time.
    @State private var revealedID: RecipeID?
    /// The first shelf arrives sheet by sheet; one switched to, all at once.
    @State private var hasSwitched = false

    public init(store: StoreOf<RecipesFeature>) {
        self.store = store
    }

    public var body: some View {
        screen
            .hostedSheet(
                item: $store.scope(state: \.destination?.compose, action: \.destination.compose)
            ) { ComposeRecipeSheet(store: $0) }
            .hostedSheet(
                item: $store.scope(state: \.destination?.browser, action: \.destination.browser)
            ) { RecipeBrowserSheet(store: $0) }
            .navigationDestination(
                item: $store.scope(state: \.destination?.prep, action: \.destination.prep)
            ) { MealPrepView(store: $0) }
            .hostedSheet(item: $store.servingsEdit) { _ in DayServingsSheet(store: store) }
            .alert($store.scope(state: \.alert, action: \.alert))
            // The paper shelf moves its own sheets (`paperResults`); sprung from
            // here, changing shelf slid every sheet to the other shelf's place.
            .animation(place == nil ? Motion.spring : nil, value: store.visible)
    }

    // Split in two so the compiler can type-check the chain.
    private var screen: some View {
        content
            .background(Backdrop(tint: theme.accent))
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle(Text(L10n.recipesScreenTitle))
            .navigationBarTitleDisplayMode(.inline)
            .segmentToolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // Writing one, or finding one on the web: the add is a menu
                    // with the two ways in.
                    Menu {
                        Button { store.send(.composeTapped) } label: {
                            Label { Text(L10n.recipesAddWrite) } icon: { Image(systemName: "square.and.pencil") }
                        }
                        Button { store.send(.findOnWebTapped) } label: {
                            Label { Text(L10n.recipesAddFindOnWeb) } icon: { Image(systemName: "globe") }
                        }
                    } label: {
                        Image(systemName: "plus").barAddInk()
                    }
                    .accessibilityLabel(Text(L10n.commonAdd))
                }
            }
            // After the toolbar so the search is first in the bar, the add last.
            .segmentSearchable(text: $store.searchText, prompt: Text(L10n.commonSearch))
            .task { await store.send(.task).finish() }
            // Head counts are live only while this segment is on show; the
            // day is the id so a new day starts the read again.
            .segmentTask(id: store.weekAnchor) { await store.send(.watchServings).finish() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                store.send(.dayMayHaveChanged)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { store.send(.dayMayHaveChanged) }
            }
    }

    /// A real `List`, so the swipe is the system's rather than a rebuild of it.
    ///
    /// `.swipeActions` only exists on `List`, which is why the shelf used to be
    /// a `LazyVStack` behind a hand-built `SwipeToDelete`. Every bug that came
    /// out of that — a drag the scroll view cancelled leaving the row stranded
    /// half open, a committed row parked off the edge that the confirmation
    /// alert could never bring back, a reveal that grew from nothing instead of
    /// out of the trailing edge — is something `UISwipeActionsConfiguration`
    /// has always handled. The list carries the List's chrome away instead:
    /// clear row backgrounds, no separators, no insets, and the glass card
    /// supplies the whole surface.
    ///
    /// The cost is the `GlassEffectContainer`: it cannot span List cells, so
    /// the cards no longer reach for one another. Glass rows, separate shapes.
    @ViewBuilder
    private var content: some View {
        if place == nil {
            list
        } else {
            paper
        }
    }

    /// In a place the shelf is sheets of paper two to a row, which a `List`
    /// cannot lay out; the swipe is `SwipeToDelete`, as on the other stacks.
    private var paper: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                MealsSceneryRow(store: store)
                    .padding(.bottom, -Metrics.sectionSpacing + 8)

                TonightHero(
                    plan: store.tonight,
                    onOpen: { store.send(.tonightTapped) },
                    onCook: { store.send(.tonightCookTapped) },
                    onShop: { store.send(.tonightShopTapped) },
                    onChange: { store.send(.changeTonightTapped) },
                    onEvent: { store.send(.tonightEventTapped) }
                )
                .padding(.horizontal, Metrics.screenPadding)
                .animation(Motion.spring, value: store.tonight)
                .accessibilityIdentifier("MealsTonight")

                weekStrip
                    .padding(.horizontal, Metrics.screenPadding)

                VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                    filterBar
                    paperResults
                }
            }
            .padding(.bottom, Metrics.scrollBottomInset)
        }
    }

    @ViewBuilder
    private var paperResults: some View {
        if store.isWaiting {
            SkeletonList(rows: 4, height: 190)
                .padding(.horizontal, Metrics.screenPadding)
        } else if store.visible.isEmpty {
            emptyState
        } else {
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns),
                spacing: 12
            ) {
                ForEach(Array(store.visible.enumerated()), id: \.element.id) { index, recipe in
                    card(recipe, index: index)
                        .appearInPlace(index < 8 && !hasSwitched ? index : 0)
                }
            }
            .animation(Motion.travel, value: store.visible)
            .padding(.horizontal, Metrics.screenPadding)
            // Ours and Explore are two shelves, not one that is reordered.
            .id(store.tab)
            .transition(.identity)
        }
    }

    @ViewBuilder
    private func card(_ recipe: Recipe, index: Int) -> some View {
        // Sheets take their colour by row and side, so no two neighbours match.
        let tone = index + index / 2
        let sheet = RecipeSheetCard(recipe: recipe, index: tone, showsOrigin: store.tab == .mine) {
            store.send(.recipeTapped(recipe))
        }
        // Only the home's own shelf: an Explore recipe is bundled with the app
        // and there is nothing to delete.
        if store.tab == .mine {
            SwipeToDelete(
                cornerRadius: Metrics.cardRadius,
                isRevealed: Binding(
                    get: { revealedID == recipe.id },
                    set: { revealedID = $0 ? recipe.id : nil }
                ),
                onDelete: { store.send(.deleteTapped(recipe.id)) }
            ) { sheet }
        } else {
            sheet
        }
    }

    private var list: some View {
        List {
            tonightCard
                .glassListRow(insets: .init(
                    top: 0,
                    leading: Metrics.screenPadding,
                    bottom: Metrics.sectionSpacing,
                    trailing: Metrics.screenPadding
                ))

            weekStrip
                .glassListRow(insets: .init(
                    top: 0,
                    leading: Metrics.screenPadding,
                    bottom: Metrics.sectionSpacing,
                    trailing: Metrics.screenPadding
                ))

            filterBar
                .glassListRow(insets: .init(
                    top: 0, leading: 0, bottom: Metrics.stackSpacing, trailing: 0
                ))

            results
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, Metrics.scrollBottomInset, for: .scrollContent)
        // The house radius is 32, which suits a short row that reads as a pill.
        // A recipe card is twice that tall and carries four lines, and at 32 the
        // corners eat into the text block and it stops reading as a card. Back
        // to `cardRadius`, said as a difference from the house style rather than
        // as a literal, so everything else here still follows the one place.
        .glassListStyle(.default.with(rowRadius: Metrics.cardRadius))
        // Rows are exactly as tall as their card; without this the filter bar
        // is padded out to the system's 44pt minimum.
        .environment(\.defaultMinListRowHeight, 0)
    }

    /// Tonight's dinner, at the top of Meals: what it is, or the way to
    /// decide it. The same decision the dock and Today open — one sheet,
    /// owned by the tab bar — so wherever it is made, all three agree.
    private var tonightCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.dinnerTonightTitle)
                    .groupLabel()
                    .padding(.leading, 4)
                Spacer(minLength: 0)
                if store.tonight != nil {
                    Button { store.send(.changeTonightTapped) } label: {
                        Text(L10n.dinnerChangeButton)
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }
            }
            if let plan = store.tonight {
                DinnerPlanCard(
                    plan: plan,
                    action: { store.send(.tonightTapped) },
                    onOpenEvent: plan.event.map { _ in { store.send(.tonightEventTapped) } }
                )
            } else {
                UndecidedDinnerCard { store.send(.tonightTapped) }
            }
        }
        .animation(Motion.spring, value: store.tonight)
        .accessibilityIdentifier("MealsTonight")
    }

    /// Dinner Plus's week: the next seven dinners, and the week's shopping.
    private var weekStrip: some View {
        WeekStripView(
            days: store.weekDays,
            isPro: store.pro.isPro,
            onDay: { store.send(.weekDayTapped($0)) },
            onServings: { store.send(.servingsTapped($0)) },
            onList: { store.send(.weekListTapped) }
        )
        .accessibilityIdentifier("MealsWeek")
    }

    @ViewBuilder
    private var results: some View {
        // Both tabs load: Explore reads the bundled catalogue off disk, and
        // showing "no recipes yet" for that moment was a lie with an Add button
        // attached to it.
        if store.isWaiting {
            SkeletonList(rows: 4, height: 190)
                .glassListRow()
        } else if store.visible.isEmpty {
            emptyState
                .glassListRow()
        } else {
            ForEach(Array(store.visible.enumerated()), id: \.element.id) { index, recipe in
                RecipeCard(
                    recipe: recipe,
                    isFeature: index == 0,
                    showsOrigin: store.tab == .mine
                ) { store.send(.recipeTapped(recipe)) }
                    // Only the first screenful is choreographed. List rows are
                    // realised as they scroll in, so staggering all of them
                    // would fade every arriving row in behind a delay of up to
                    // a third of a second — which reads as the list struggling
                    // to keep up rather than as an entrance.
                    .appear(index < 8 ? index : 0)
                    .glassListRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        // Only the home's own shelf: an Explore recipe is
                        // bundled with the app and there is nothing to delete.
                        if store.tab == .mine {
                            Button(role: .destructive) {
                                store.send(.deleteTapped(recipe.id))
                            } label: {
                                Label {
                                    Text(L10n.commonDelete)
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
            }
        }
    }

    private var emptyState: some View {
        let action: EmptyStateView.Action = store.hasActiveFilters
            ? .init(title: L10n.recipesExploreFiltersClearButton) {
                store.send(.clearFiltersTapped)
            }
            : .init(title: L10n.recipesAddFirst) { store.send(.composeTapped) }

        return EmptyStateView(
            title: L10n.recipesEmptyStateTitle,
            message: L10n.recipesEmptyStateSubtitle,
            symbol: "fork.knife",
            action: action
        )
        .padding(.top, 48)
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                InnerSwitch(
                    options: Array(RecipesFeature.State.Tab.allCases),
                    selected: store.tab,
                    title: { $0 == .mine ? L10n.recipesTabCookbook : L10n.recipesTabExplore },
                    inset: 0
                ) {
                    hasSwitched = true
                    store.tab = $0
                }
                .frame(width: 270)

                if store.tab == .mine {
                    ForEach(RecipesFeature.State.OriginFilter.allCases, id: \.self) { filter in
                        Chip(
                            String(localized: filter.title),
                            isSelected: store.originFilter == filter
                        ) { store.originFilter = filter }
                    }
                } else {
                    ForEach(Recipe.Difficulty.allCases, id: \.self) { difficulty in
                        Chip(
                            String(localized: difficulty.title),
                            isSelected: store.difficultyFilter == difficulty
                        ) {
                            store.difficultyFilter = store.difficultyFilter == difficulty
                                ? nil : difficulty
                        }
                    }
                    if store.hasActiveFilters {
                        Chip(
                            String(localized: L10n.recipesExploreFiltersClearAll),
                            symbol: "xmark"
                        ) { store.send(.clearFiltersTapped) }
                    }
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
        }
        .scrollIndicators(.hidden)
    }
}

extension RecipesFeature.State.OriginFilter {
    var title: LocalizedStringResource {
        switch self {
        case .all: L10n.recipesFilterAll
        case .own: L10n.recipesFilterOwn
        case .saved: L10n.recipesFilterSaved
        case .imported: L10n.recipesFilterImported
        }
    }
}

/// The hob and the table, saying what tonight is.
private struct MealsSceneryRow: View {
    let store: StoreOf<RecipesFeature>
    @LivePlace private var place

    var body: some View {
        // Nothing at all in the plain look, not an empty row.
        if place != nil {
            PlaceScenery(SupperScenery.self, model: model)
                .padding(.bottom, Metrics.stackSpacing)
        }
    }

    private var model: SupperScenery.Model {
        guard let plan = store.tonight else { return SupperScenery.Model() }
        let dinner: SupperScenery.Model.Dinner = switch plan.kind {
        case .cook: .cook
        case .order: .order
        case .out: .out
        }
        let dish = plan.recipe?.id.rawValue ?? plan.title ?? ""
        return SupperScenery.Model(dinner: dinner, seed: HomePaper.seed(dish))
    }
}

/// A recipe as a page in a food magazine: the picture, then its name, how
/// long it takes and where it came from. The first is bigger.
private struct RecipeCard: View {
    let recipe: Recipe
    let isFeature: Bool
    let showsOrigin: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: isFeature ? 150 : 80)

            Text(recipe.title)
                .font(isFeature ? .title2.weight(.bold) : .title3.weight(.semibold))
                .foregroundStyle(RecipeChrome.onPhoto)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            // Each fact is its glyph and its value set tight, the facts
            // apart: a plain `Label` here gave the glyph a column of its own
            // and left a gap inside each fact wider than the one between them.
            HStack(spacing: 14) {
                if let minutes = recipe.totalMinutes {
                    CardFact(symbol: "clock") { Text(L10n.recipesCardTimeFormat(minutes)) }
                }
                if let servings = recipe.servings {
                    CardFact(symbol: "person.2") { Text(servings, format: .number) }
                }
                if let difficulty = recipe.difficulty {
                    CardFact(symbol: "chart.bar") { Text(difficulty.title) }
                }
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(RecipeChrome.onPhotoSecondary)
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .bottom) {
                RecipeArt(recipe: recipe, size: CGSize(width: 390, height: isFeature ? 260 : 190))
                Rectangle().fill(RecipeChrome.scrim).frame(height: 150)
            }
        }
        .clipShape(.rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        .overlay(alignment: .topLeading) {
            if showsOrigin {
                RecipeOriginLabel(recipe: recipe, onPhoto: true).padding(10)
            }
        }
        // Deliberately not a `Button`, and deliberately no `.contextMenu`.
        // Both hold the touch on the way down to work out whether the press
        // is going to become a tap, a long press or a menu lift, and while
        // they are deciding the enclosing ScrollView is not allowed to pan —
        // so a finger landing on a card could not scroll the list. A
        // `TapGesture` fails the instant the finger moves, which is why the
        // rows in Tasks and Shopping scroll cleanly: neither is a button
        // either. Delete lives on the swipe and in the detail view.
        .contentShape(.rect)
        .onTapGesture(perform: action)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }
}

/// A glyph and its value, a few points apart, read as one.
struct CardFact<Value: View>: View {
    let symbol: String
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .imageScale(.small)
            value
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
