import ComposableArchitecture
import Foundation

/// This week's list: what the planned dinners need, summed by ingredient and
/// grouped by aisle, with what the pantry already covers and what is on the
/// shopping list. Reading it is free for every house; putting what is missing
/// on the shopping list, and telling it what is in the cupboard, is Dinner
/// Plus (the controls wear the lock, the server agrees).
@Reducer
public struct MealPrepFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var from: String
        public var to: String

        /// What the server last said, kept so the screen can be rebuilt when a
        /// mark of ours comes or goes without waiting for another push.
        var list: PrepList?
        public var isLoading = true
        public var loadFailed = false
        var sections: [AisleSection] = []
        var unparsed: [UnparsedLine] = []
        var days: [PlannedDay] = []
        /// Rows opened to show which recipes need them.
        public var expanded: Set<String> = []
        /// How many rows still have to be bought.
        var missingCount = 0
        public var isAdding = false
        /// What the last "add what's missing" did, held for a few seconds.
        public var added: AddPrepResult?
        /// Things marked "we have it" on screen whose write has not landed:
        /// the live read still says otherwise until it does.
        var haveMarked: Set<String> = []
        @Shared(.pro) public var pro: ProStatus

        @Presents public var destination: Destination.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, from: String, to: String) {
            self.homeID = homeID
            self.from = from
            self.to = to
        }

        public var isEmpty: Bool { sections.isEmpty && unparsed.isEmpty && days.isEmpty }
    }

    // MARK: What the screen draws, worked out here and not in a `body`

    public struct AisleSection: Equatable, Identifiable, Sendable {
        public var id: String
        public var rows: [Row]
    }

    public struct Row: Equatable, Identifiable, Sendable {
        public var id: String
        public var key: String
        public var name: String
        /// Everything the week needs of it ("1.5 kg"), if anybody said.
        public var need: String?
        public var status: Status
        /// One quiet line under the name.
        public var detail: String?
        public var sources: [Source]
    }

    public enum Status: Equatable, Sendable {
        case needed, inPantry, onList
    }

    public struct Source: Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var day: String
        public var amount: String?
    }

    public struct UnparsedLine: Equatable, Identifiable, Sendable {
        public var id: String
        public var raw: String
        public var title: String
        public var day: String
    }

    public struct PlannedDay: Equatable, Identifiable, Sendable {
        public var id: String
        public var day: String
        public var title: String
        public var servings: Int?
        public var source: ServingsSource
    }

    @Reducer
    public enum Destination {
        case pantry(PantryFeature)
        case sessions(PrepSessionsFeature)
    }

    public enum Action: BindableAction {
        case task
        case listUpdated(PrepList)
        case loadFailed(AppError)
        case rowTapped(String)
        case addMissingTapped
        case added(AddPrepResult)
        case noticeExpired
        case haveTapped(String)
        case haveFailed(String, AppError)
        case goToShoppingTapped
        case pantryTapped
        case sessionsTapped
        case failed(AppError)
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {}

        @CasePathable
        public enum Delegate: Equatable {
            case openShoppingList
        }
    }

    private enum CancelID { case list, notice }

    @Dependency(\.mealPrep) var mealPrep
    @Dependency(\.paywall) var paywall
    @Dependency(\.continuousClock) var clock

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .run { [homeID = state.homeID, from = state.from, to = state.to] send in
                    for try await list in mealPrep.prepList(homeID, from, to) {
                        await send(.listUpdated(list))
                    }
                } catch: { error, send in
                    await send(.loadFailed(AppError(error)))
                }
                .cancellable(id: CancelID.list, cancelInFlight: true)

            case let .listUpdated(list):
                state.isLoading = false
                state.loadFailed = false
                state.list = list
                rebuild(&state)
                return .none

            case .loadFailed:
                state.isLoading = false
                // A list already on screen stays; only a first read that never
                // arrived says so.
                state.loadFailed = state.list == nil
                return .none

            case let .rowTapped(id):
                if state.expanded.contains(id) { state.expanded.remove(id) } else { state.expanded.insert(id) }
                return .none

            case .addMissingTapped:
                guard !state.isAdding, state.missingCount > 0 else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                state.isAdding = true
                state.added = nil
                return .run { [homeID = state.homeID, from = state.from, to = state.to] send in
                    await send(.added(try await mealPrep.addPrepToShopping(homeID, from, to)))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            // The list will say the same thing in a moment (the rows turn into
            // "on the list"), so this is only the receipt.
            case let .added(result):
                state.isAdding = false
                state.added = result
                return .run { send in
                    try await clock.sleep(for: .seconds(8))
                    await send(.noticeExpired)
                }
                .cancellable(id: CancelID.notice, cancelInFlight: true)

            case .noticeExpired:
                state.added = nil
                return .none

            // "We have it": the row goes green at once, and a failure takes
            // the mark off again, because no push is coming to do it.
            case let .haveTapped(id):
                guard let row = state.sections.flatMap(\.rows).first(where: { $0.id == id }),
                      row.status != .inPantry, !state.haveMarked.contains(row.id) else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                state.haveMarked.insert(row.id)
                rebuild(&state)
                return .run { [homeID = state.homeID, name = row.name] send in
                    try await mealPrep.setPantry(homeID, name, nil, nil)
                } catch: { error, send in
                    await send(.haveFailed(id, AppError(error)))
                }

            case let .haveFailed(id, error):
                state.haveMarked.remove(id)
                rebuild(&state)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .goToShoppingTapped:
                return .send(.delegate(.openShoppingList))

            case .pantryTapped:
                state.destination = .pantry(PantryFeature.State(homeID: state.homeID))
                return .none

            case .sessionsTapped:
                state.destination = .sessions(PrepSessionsFeature.State(homeID: state.homeID))
                return .none

            case let .failed(error):
                state.isAdding = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .destination, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .ifLet(\.$alert, action: \.alert)
    }

    // MARK: Building the screen

    private func rebuild(_ state: inout State) {
        guard let list = state.list else { return }
        var bySection: [String: [Row]] = [:]
        var missing = 0
        var stillMarked = state.haveMarked

        for row in list.rows {
            let marked = state.haveMarked.contains(row.id)
            // A mark is done with once the server agrees.
            if row.inPantry { stillMarked.remove(row.id) }
            let status: Status = row.onList ? .onList : (row.inPantry || marked ? .inPantry : .needed)
            if status == .needed { missing += 1 }
            let aisle = PrepFormat.aisles.contains(row.aisle ?? "") ? (row.aisle ?? "other") : "other"
            bySection[aisle, default: []].append(Row(
                id: row.id,
                key: row.key,
                name: row.name.prefix(1).uppercased() + row.name.dropFirst(),
                need: PrepFormat.amount(row.qty, row.unit),
                status: status,
                detail: Self.detail(for: row, status: status),
                sources: row.fromRecipes.enumerated().map { index, source in
                    Source(
                        id: "\(row.id)#\(index)",
                        title: source.title,
                        day: PrepFormat.day(source.date),
                        amount: PrepFormat.amount(source.qty, source.unit)
                    )
                }
            ))
        }
        state.haveMarked = stillMarked
        state.missingCount = missing
        state.sections = (PrepFormat.aisles + ["other"]).compactMap { id in
            bySection[id].map { AisleSection(id: id, rows: $0) }
        }
        state.unparsed = list.unparsed.enumerated().map { index, line in
            UnparsedLine(
                id: "\(index)|\(line.raw)",
                raw: line.raw,
                title: line.title,
                day: PrepFormat.day(line.date)
            )
        }
        state.days = list.days.enumerated().map { index, day in
            PlannedDay(
                id: "\(index)|\(day.date)|\(day.recipeID.rawValue)",
                day: PrepFormat.day(day.date),
                title: day.title,
                servings: day.servings,
                source: day.source
            )
        }
    }

    /// The quiet line under a row's name.
    private static func detail(for row: PrepRow, status: Status) -> String? {
        switch status {
        case .onList:
            return String(localized: L10n.mealprepRowOnList)
        case .inPantry:
            if let have = PrepFormat.amount(row.pantry?.qty, row.pantry?.unit) {
                return String(localized: L10n.mealprepRowAtHomeAmount(have))
            }
            return String(localized: L10n.mealprepRowAtHome)
        case .needed:
            // The pantry has some, but not enough.
            if let have = PrepFormat.amount(row.pantry?.qty, row.pantry?.unit),
               let missing = PrepFormat.amount(row.missing?.qty, row.missing?.unit) {
                return String(localized: L10n.mealprepRowPartial(have, missing))
            }
            return nil
        }
    }
}

extension MealPrepFeature.Destination.State: Equatable {}
