import ComposableArchitecture
import Foundation

/// One prep session: pick the recipes to cook ahead, see them merged into one
/// order for one cook (`prep:plan`), save it (Dinner Plus) and start cooking.
/// A saved session opens with its stored steps, so it reads the same later.
@Reducer
public struct PrepSessionFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var savedID: PrepSessionID?
        public var title = ""
        public var picked: [RecipeID] = []
        public var plansDay = false
        public var day = Date()
        var candidates: [Candidate] = []
        var plannedIDs: Set<RecipeID> = []
        var allRecipes: [Candidate] = []
        var plan: PrepPlan?
        var timeline: PrepTimeline?
        public var isPlanning = false
        public var isSaving = false
        public var hasGone = false
        public var isCooking = false
        @Shared(.pro) public var pro: ProStatus
        @Presents public var alert: AlertState<Action.Alert>?

        /// A new session.
        public init(homeID: HomeID) { self.homeID = homeID }

        /// A saved one: its own steps, shown at once.
        public init(homeID: HomeID, saved: PrepSession) {
            self.homeID = homeID
            savedID = saved.id
            title = saved.title
            picked = saved.recipes.filter { !$0.gone }.map(\.recipeID)
            hasGone = saved.hasGoneRecipe
            if let planned = saved.plannedFor, let date = MealDate.date(planned) {
                plansDay = true
                day = date
            }
            plan = saved.plan
            timeline = PrepTimeline(saved.plan)
        }

        /// The week's dinners first, the rest as they come.
        mutating func rebuildCandidates() {
            let items = allRecipes.map {
                Candidate(id: $0.id, title: $0.title, emoji: $0.emoji, thisWeek: plannedIDs.contains($0.id))
            }
            candidates = items.filter(\.thisWeek) + items.filter { !$0.thisWeek }
        }

        var isSaved: Bool { savedID != nil }
        var canSave: Bool { !picked.isEmpty && !isSaving && !isSaved }
    }

    public struct Candidate: Equatable, Identifiable, Sendable {
        public var id: RecipeID
        public var title: String
        public var emoji: String
        public var thisWeek: Bool
    }

    public enum Action: BindableAction {
        case task
        case plannedLoaded([RecipeID])
        case recipesLoaded([Recipe])
        case toggled(RecipeID)
        case planned(PrepPlan)
        case planFailed(AppError)
        case saveTapped
        case saveFailed(AppError)
        case startTapped
        case cookDismissed
        case binding(BindingAction<State>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {}
        public enum Delegate: Equatable { case saved }
    }

    /// The most recipes one session merges.
    static let limit = 8

    private enum CancelID { case plan }

    @Dependency(\.mealPrep) var mealPrep
    @Dependency(\.recipes) var recipes
    @Dependency(\.paywall) var paywall

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .task:
                let today = Date()
                let week = MealDate.key(Calendar.current.date(byAdding: .day, value: 6, to: today) ?? today)
                let key = MealDate.key(today)
                // The two reads run side by side: what is planned this week,
                // and every recipe the house has.
                return .merge(
                    .run { [homeID = state.homeID] send in
                        if let list = try? await mealPrep.prepList(homeID, key, week).first(where: { _ in true }) {
                            await send(.plannedLoaded(list.days.map(\.recipeID)))
                        }
                    },
                    .run { [homeID = state.homeID] send in
                        for try await all in recipes.byHome(homeID) {
                            await send(.recipesLoaded(all))
                        }
                    } catch: { _, _ in },
                    state.picked.isEmpty ? .none : planEffect(&state)
                )

            case let .plannedLoaded(ids):
                state.plannedIDs = Set(ids)
                state.rebuildCandidates()
                return .none

            case let .recipesLoaded(all):
                state.allRecipes = all.map { Candidate(id: $0.id, title: $0.title, emoji: RecipeEmoji.of($0), thisWeek: false) }
                state.rebuildCandidates()
                return .none

            case let .toggled(id):
                guard !state.isSaved else { return .none }
                if let index = state.picked.firstIndex(of: id) {
                    state.picked.remove(at: index)
                } else if state.picked.count < Self.limit {
                    state.picked.append(id)
                }
                if state.picked.isEmpty {
                    state.plan = nil
                    state.timeline = nil
                    state.isPlanning = false
                    return .cancel(id: CancelID.plan)
                }
                return planEffect(&state)

            case let .planned(plan):
                state.isPlanning = false
                // A saved session keeps its own steps; only the portions are
                // taken from the live plan.
                if state.isSaved, let kept = state.plan {
                    let merged = PrepPlan(
                        steps: kept.steps, totalMinutes: kept.totalMinutes,
                        activeMinutes: kept.activeMinutes, recipes: plan.recipes
                    )
                    state.plan = merged
                    state.timeline = PrepTimeline(merged)
                } else {
                    state.plan = plan
                    state.timeline = PrepTimeline(plan)
                }
                return .none

            case let .planFailed(error):
                state.isPlanning = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .saveTapped:
                guard state.canSave else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                state.isSaving = true
                let title = state.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let fallback = state.candidates.first { $0.id == state.picked.first }?.title ?? ""
                return .run { [homeID = state.homeID, picked = state.picked,
                               planned = state.plansDay ? MealDate.key(state.day) : nil] send in
                    try await mealPrep.createSession(homeID, title.isEmpty ? fallback : title, picked, planned)
                    await send(.delegate(.saved))
                } catch: { error, send in
                    await send(.saveFailed(AppError(error)))
                }

            case let .saveFailed(error):
                state.isSaving = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .startTapped:
                guard state.plan?.steps.isEmpty == false else { return .none }
                state.isCooking = true
                return .none

            case .cookDismissed:
                state.isCooking = false
                return .none

            case .binding, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }

    private func planEffect(_ state: inout State) -> Effect<Action> {
        state.isPlanning = true
        let today = Date()
        let from = MealDate.key(today)
        let to = MealDate.key(Calendar.current.date(byAdding: .day, value: 13, to: today) ?? today)
        return .run { [ids = state.picked] send in
            for try await plan in mealPrep.plan(ids, from, to) {
                await send(.planned(plan))
            }
        } catch: { error, send in
            await send(.planFailed(AppError(error)))
        }
        .cancellable(id: CancelID.plan, cancelInFlight: true)
    }
}

/// The timeline as drawn: every position is a fraction of the whole, worked
/// out here once so the view only places things.
public struct PrepTimeline: Equatable, Sendable {
    struct Lane: Equatable, Identifiable, Sendable {
        var id: RecipeID
        var title: String
        var colour: Int
        var bars: [Bar]
        /// "Mon 3 · 4 portions", one per day the dish is eaten.
        var portions: [String]
    }

    struct Bar: Equatable, Identifiable, Sendable {
        var id: String
        var start: Double
        var width: Double
        var passive: Bool
        var text: String
        var duration: String
    }

    var lanes: [Lane]
    /// Where the minute marks fall, as a fraction, with their labels.
    var ticks: [Tick]
    var total: String
    var active: String

    struct Tick: Equatable, Identifiable, Sendable {
        var id: Int
        var at: Double
        var label: String
    }

    init(_ plan: PrepPlan) {
        let total = max(plan.totalMinutes, plan.steps.map { $0.startAtMinute + $0.durationMinutes }.max() ?? 1, 1)
        let whole = Double(total)
        lanes = plan.recipes.enumerated().map { index, recipe in
            Lane(
                id: recipe.recipeID,
                title: recipe.title,
                colour: index,
                bars: plan.steps.filter { $0.recipeID == recipe.recipeID }.map { step in
                    Bar(
                        id: step.id,
                        start: Double(step.startAtMinute) / whole,
                        width: max(Double(step.durationMinutes) / whole, 0.012),
                        passive: step.passive,
                        text: step.text,
                        duration: PrepFormat.duration(step.durationMinutes)
                    )
                },
                portions: recipe.portions.map { portion in
                    portion.servings.map {
                        String(localized: L10n.prepPortionLabel(PrepFormat.day(portion.date), $0))
                    } ?? PrepFormat.day(portion.date)
                }
            )
        }
        // Marks at a round step: about five of them across the whole.
        let step = [5, 10, 15, 30, 60, 120].first { total / $0 <= 6 } ?? 120
        ticks = stride(from: 0, through: total, by: step).map {
            Tick(id: $0, at: Double($0) / whole, label: PrepFormat.duration($0))
        }
        self.total = PrepFormat.duration(total)
        active = PrepFormat.duration(plan.activeMinutes)
    }
}
