import ComposableArchitecture
import Foundation
import SwiftUI

/// The household's saved recipes, plus the bundled Explore collection.
@Reducer
public struct RecipesFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        /// Exactly what the server sent, duplicates and all. Kept so the visible
        /// shelf can be rebuilt whenever the delete mask changes without waiting
        /// for another push — a failed delete has nothing new to push.
        public var stored: [Recipe] = []
        /// The shelf as the screen shows it: one row per dish, duplicate copies
        /// already collapsed away. `duplicates` remembers what was collapsed so
        /// deleting the row deletes every copy behind it.
        public var saved: IdentifiedArrayOf<Recipe> = []
        public var samples: IdentifiedArrayOf<Recipe> = []
        public var isLoading = true
        /// The bundled catalogue is read off disk, which is fast but not
        /// instant. Without this the Explore tab spent that moment showing the
        /// "no recipes yet" empty state, complete with an Add button.
        public var isLoadingSamples = true
        public var tab: Tab = .mine
        public var searchText = ""
        /// Our cookbook's filter: everything, what the house wrote, what it
        /// saved from Explore, what it imported from the web.
        public var originFilter: OriginFilter = .all
        public var difficultyFilter: Recipe.Difficulty?
        public var maxMinutes: Int?
        /// Every stored copy behind a visible row, keyed by the row's id and
        /// including it. Usually one entry.
        public var duplicates: [RecipeID: [RecipeID]] = [:]
        /// Rows deleted on screen whose write has not landed yet. Same job as
        /// the shopping list's: the live subscription still has them until the
        /// server confirms, and without the mask each push puts them back.
        public var hidden: Set<RecipeID> = []

        /// Tonight's dinner, handed down by the tab container, which owns the
        /// one dinner decision the whole tab bar shares.
        ///
        /// Meals is the second permanent way in to that decision. It used to
        /// have one — a card on Today — and hiding that card left the household
        /// no way to say what it was eating.
        public var tonight: MealPlan?

        /// The next seven days of dinners (today to +6), live.
        public var week: [MealPlan] = []
        /// The strip as drawn: built when `week` changes, so a day's name is
        /// never formatted in a `body`.
        var weekDays: [WeekDay] = []
        /// The local day (`YYYY-MM-DD`) the week's subscription was built for.
        var weekAnchor = ""
        public var isShoppingWeek = false
        /// What "Add the week's ingredients" just did, shown for a moment.
        public var weekShopped: WeekShopResult?
        /// Plus: planning past tomorrow, the week's shopping, importing.
        @Shared(.pro) public var pro: ProStatus

        @Presents public var destination: Destination.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID) { self.homeID = homeID }

        public enum Tab: String, CaseIterable, Hashable, Sendable {
            case mine, explore
        }

        public enum OriginFilter: String, CaseIterable, Hashable, Sendable {
            case all, own, saved, imported

            func matches(_ recipe: Recipe) -> Bool {
                switch self {
                case .all: true
                case .own: recipe.origin == .own
                case .saved: recipe.origin == .explore
                case .imported: recipe.origin == .web
                }
            }
        }

        public var visible: [Recipe] {
            let source = tab == .mine
                ? saved.sorted { Timestamp.newestFirst($0.created, $1.created) }
                : Array(samples)
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            return source.filter { recipe in
                if tab == .mine, !originFilter.matches(recipe) { return false }
                if let difficultyFilter, recipe.difficulty != difficultyFilter { return false }
                if let maxMinutes, let total = recipe.totalMinutes, total > maxMinutes { return false }
                guard !query.isEmpty else { return true }
                return recipe.title.localizedCaseInsensitiveContains(query)
                    || recipe.tags.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }

        public var hasActiveFilters: Bool {
            difficultyFilter != nil || maxMinutes != nil || (tab == .mine && originFilter != .all)
        }

        /// Whether the list is still waiting on the source the current tab reads.
        public var isWaiting: Bool { tab == .mine ? isLoading : isLoadingSamples }

        /// A row's stored copies, for a delete that has to take all of them.
        public func copies(of id: RecipeID) -> [RecipeID] { duplicates[id] ?? [id] }

        /// Re-derives the visible shelf from what the server last sent, minus
        /// whatever is currently hidden.
        mutating func rebuildShelf() {
            let collapsed = Self.collapsingDuplicates(stored.filter { !hidden.contains($0.id) })
            duplicates = collapsed.duplicates
            saved = IdentifiedArray(uniqueElements: collapsed.rows)
        }

        /// Collapses copies of the same dish into the one that was saved first.
        ///
        /// Three separate paths adopted a bundled recipe by inserting a fresh
        /// row — "add to my recipes", "plan it for tonight", and sending its
        /// ingredients to the shopping list — so a household that used two of
        /// them ended up with the same dish on the shelf twice. `recipes:create`
        /// no longer makes new copies, and this folds away the ones already
        /// made: the oldest row survives, because that is the one meal plans and
        /// shopping batches already point at.
        static func collapsingDuplicates(
            _ recipes: [Recipe]
        ) -> (rows: [Recipe], duplicates: [RecipeID: [RecipeID]]) {
            var survivors: [Recipe] = []
            var byKey: [String: RecipeID] = [:]
            var duplicates: [RecipeID: [RecipeID]] = [:]

            // Oldest first, so the survivor of each group is the original.
            for recipe in recipes.sorted(by: { Timestamp.newestFirst($1.created, $0.created) }) {
                let key = recipe.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                // A recipe with no title at all is its own row; folding those
                // together would merge unrelated drafts.
                if !key.isEmpty, let survivor = byKey[key] {
                    duplicates[survivor, default: [survivor]].append(recipe.id)
                    continue
                }
                if !key.isEmpty { byKey[key] = recipe.id }
                survivors.append(recipe)
                duplicates[recipe.id] = [recipe.id]
            }
            return (survivors, duplicates)
        }
    }

    @Reducer
    public enum Destination {
        case compose(ComposeRecipeFeature)
        /// Recipe sites in the in-app browser.
        case browser(RecipeBrowserFeature)
    }

    public enum Action: BindableAction {
        case task
        case savedUpdated([Recipe])
        case samplesLoaded([Recipe])
        case loadFailed(AppError)
        case recipeTapped(Recipe)
        /// The tonight card: the recipe, if there is one, otherwise the
        /// decision.
        case tonightTapped
        case changeTonightTapped
        case tonightEventTapped
        case composeTapped
        /// "Find on the web": the recipe browser. Browsing is free.
        case findOnWebTapped
        case weekUpdated([MealPlan])
        /// Midnight passed, or the app came back: is the strip still today's?
        case dayMayHaveChanged
        case weekDayTapped(String)
        case shopWeekTapped
        case weekShopped(WeekShopResult)
        case weekShopNoticeExpired
        case clearFiltersTapped
        case deleteTapped(RecipeID)
        case deleteFailed([RecipeID], AppError)
        case writeFailed(AppError)
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {
            case confirmDelete(RecipeID)
        }

        @CasePathable
        public enum Delegate: Equatable {
            /// Relayed from an open recipe: the tab container owns navigation,
            /// and the shopping list lives under a different module.
            case openShoppingList
            /// A recipe, as a screen on the stack the shelf is on — the same
            /// route Today's dinner card uses, so there is one way to open a
            /// recipe. Carries the stored copies of the dish, for a delete that
            /// has to take them all.
            case openRecipe(Recipe, duplicates: [RecipeID])
            /// Deciding tonight's dinner, which is a sheet over the whole tab
            /// bar rather than this screen's.
            case decideDinner
            /// Deciding another day's dinner (`YYYY-MM-DD`), from the week.
            case decideDinnerOn(String)
            /// The occasion tonight's dinner belongs to.
            case openEvent(EventID, CalendarDay)
        }
    }

    private enum CancelID { case saved, week, notice }

    @Dependency(\.recipes) var recipesClient
    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall
    @Dependency(\.continuousClock) var clock

    public init() {}

    /// The week's live read, from today, remembering which day that was.
    private func weekEffect(_ state: inout State) -> Effect<Action> {
        let today = Date()
        state.weekAnchor = MealDate.key(today)
        let last = Calendar.current.date(byAdding: .day, value: 6, to: today) ?? today
        return .run { [homeID = state.homeID] send in
            for try await plans in calendarPlus.mealsRange(
                homeID, MealDate.key(today), MealDate.key(last)
            ) {
                await send(.weekUpdated(plans))
            }
        } catch: { _, _ in
            // An empty week is the normal case, and a failed read
            // reads the same way.
        }
        .cancellable(id: CancelID.week, cancelInFlight: true)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    .run { [homeID = state.homeID] send in
                        for try await recipes in recipesClient.byHome(homeID) {
                            await send(.savedUpdated(recipes))
                        }
                    } catch: { error, send in
                        await send(.loadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.saved, cancelInFlight: true),

                    .run { send in
                        await send(.samplesLoaded(recipesClient.samples()))
                    },

                    // Dinner Plus's week. A read, free for everyone: a free
                    // house sees what is planned, and asks for Plus only to
                    // plan past tomorrow.
                    weekEffect(&state)
                )

            case let .weekUpdated(plans):
                state.week = plans
                state.weekDays = WeekDay.week(from: plans)
                return .none

            // Labels, data and the free/locked cutoff all follow the day the
            // subscription was built for, so a new day rebuilds all three.
            case .dayMayHaveChanged:
                guard !state.weekAnchor.isEmpty, MealDate.key(Date()) != state.weekAnchor else { return .none }
                state.weekDays = WeekDay.week(from: state.week)
                return weekEffect(&state)

            case let .weekDayTapped(key):
                // Tonight and tomorrow are free; a day further out is Plus.
                let offset = state.weekDays.first { $0.key == key }?.offset ?? 0
                if offset >= 2, !state.pro.isPro {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                return .send(.delegate(.decideDinnerOn(key)))

            case .shopWeekTapped:
                guard !state.isShoppingWeek else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                state.isShoppingWeek = true
                return .run { [homeID = state.homeID] send in
                    let today = Date()
                    let last = Calendar.current.date(byAdding: .day, value: 6, to: today) ?? today
                    let result = try await calendarPlus.shopRange(
                        homeID, MealDate.key(today), MealDate.key(last)
                    )
                    await send(.weekShopped(result))
                } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .weekShopped(result):
                state.isShoppingWeek = false
                state.weekShopped = result
                return .run { send in
                    try await clock.sleep(for: .seconds(6))
                    await send(.weekShopNoticeExpired)
                }
                .cancellable(id: CancelID.notice, cancelInFlight: true)

            case .weekShopNoticeExpired:
                state.weekShopped = nil
                return .none

            case .findOnWebTapped:
                state.destination = .browser(RecipeBrowserFeature.State(homeID: state.homeID))
                return .none

            case let .savedUpdated(recipes):
                state.isLoading = false
                state.stored = recipes
                // Anything the server has already dropped no longer needs
                // hiding.
                state.hidden.formIntersection(Set(recipes.map(\.id)))
                state.rebuildShelf()
                return .none

            case let .samplesLoaded(recipes):
                state.isLoadingSamples = false
                state.samples = IdentifiedArray(uniqueElements: recipes)
                return .none

            case let .loadFailed(error):
                state.isLoading = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .recipeTapped(recipe):
                return .send(.delegate(.openRecipe(recipe, duplicates: state.copies(of: recipe.id))))

            case .tonightTapped:
                if let recipe = state.tonight?.recipe {
                    return .send(.recipeTapped(recipe))
                }
                return .send(.delegate(.decideDinner))

            case .changeTonightTapped:
                return .send(.delegate(.decideDinner))

            case .tonightEventTapped:
                guard let plan = state.tonight, let event = plan.event else { return .none }
                return .send(.delegate(.openEvent(
                    event.id,
                    CalendarDay(MealDate.date(plan.date) ?? Date())
                )))

            case .composeTapped:
                state.destination = .compose(
                    ComposeRecipeFeature.State(homeID: state.homeID)
                )
                return .none

            case .clearFiltersTapped:
                state.difficultyFilter = nil
                state.maxMinutes = nil
                state.originFilter = .all
                return .none

            case let .deleteTapped(id):
                state.alert = .confirmDeleteRecipe(
                    id, title: state.saved[id: id]?.title ?? ""
                )
                return .none

            case let .alert(.presented(.confirmDelete(id))):
                // Every stored copy of the dish, not just the row on screen —
                // deleting one and leaving its twin behind is how a "deleted"
                // recipe used to come straight back.
                let ids = state.copies(of: id)
                for copy in ids { state.hidden.insert(copy) }
                state.rebuildShelf()
                return .run { send in
                    try await recipesClient.removeMany(ids)
                } catch: { error, send in
                    await send(.deleteFailed(ids, AppError(error)))
                }

            case let .deleteFailed(ids, error):
                // The write never happened, so the rows are still there. There
                // will be no push to tell us that, hence the rebuild from what
                // the server last sent.
                for id in ids { state.hidden.remove(id) }
                state.rebuildShelf()
                return .send(.writeFailed(error))

            case let .writeFailed(error):
                state.isShoppingWeek = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .destination(.presented(.compose(.finished))):
                state.destination = nil
                return .none

            case .destination(.presented(.browser(.delegate(.close)))),
                 .destination(.presented(.browser(.delegate(.saved)))):
                state.destination = nil
                return .none

            case .binding, .destination, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .ifLet(\.$alert, action: \.alert)
    }
}

extension AlertState where Action == RecipesFeature.Action.Alert {
    static func confirmDeleteRecipe(_ id: RecipeID, title: String) -> Self {
        AlertState {
            TextState(String(localized: L10n.commonDelete))
        } actions: {
            ButtonState(role: .destructive, action: .confirmDelete(id)) {
                TextState(String(localized: L10n.commonDelete))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.recipesDetailDeleteAlertMessage(title)))
        }
    }
}


// Navigation state is `Equatable` so parent states compare cleanly;
// declared here rather than via the deprecated `@Reducer(state:)` argument.
extension RecipesFeature.Destination.State: Equatable {}
