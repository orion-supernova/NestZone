import ComposableArchitecture
import Foundation

/// "I'm away": a run of days the house reads as out (Home for dinner counts
/// you out, Today says so, the clash line names you). Calendar Plus to set,
/// never to take back. After it is set, chores that fall due while you are
/// gone are offered to a housemate, never reassigned on their own.
@Reducer
public struct AwayFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var members: IdentifiedArrayOf<User>
        public var from: Date
        public var to: Date
        public var note = ""
        public var mine: [AwayRun] = []
        public var isSaving = false
        /// Chores due while away, once a run was just set.
        public var cover: [AwayCover.Chore] = []
        public var isHandingOn = false
        /// Runs saved, for the haptic: it follows the result, not the tap.
        public var saves = 0
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, currentUserID: UserID?, members: IdentifiedArrayOf<User>, now: Date = Date()) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.members = members
            self.from = Calendar.current.startOfDay(for: now)
            self.to = Calendar.current.startOfDay(for: now)
        }

        /// The housemates a chore can be handed to.
        public var others: [User] { members.filter { $0.id != currentUserID } }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case task
        case runsUpdated([AwayRun])
        case saveTapped
        case saved
        case coverFound([AwayCover.Chore])
        case failed(AppError)
        case clearTapped(AwayID)
        case handOnTapped(to: UserID)
        case handedOn
        case skipHandOnTapped
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    private enum CancelID { case runs }

    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.tasks) var tasks
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding(\.from):
                if state.to < state.from { state.to = state.from }
                return .none

            case .task:
                let homeID = state.homeID
                let from = MealDate.key(Date().addingTimeInterval(-86_400))
                let to = MealDate.key(Date().addingTimeInterval(90 * 86_400))
                return .run { send in
                    for try await runs in calendarPlus.away(homeID, from, to) {
                        await send(.runsUpdated(runs))
                    }
                } catch: { _, _ in }
                .cancellable(id: CancelID.runs, cancelInFlight: true)

            case let .runsUpdated(runs):
                state.mine = runs.filter { $0.userID == state.currentUserID }
                return .none

            case .saveTapped:
                guard !state.isSaving else { return .none }
                guard pro.isPro else { return .run { _ in paywall.request(.calendarPlus) } }
                state.isSaving = true
                let homeID = state.homeID
                let from = MealDate.key(state.from)
                let to = MealDate.key(state.to)
                let note = state.note
                let me = state.currentUserID
                let offset = TimeZone.current.secondsFromGMT() / 60
                return .run { send in
                    try await calendarPlus.setAway(homeID, from, to, note)
                    await send(.saved)
                    // The chores that now fall in a gap, asked of the server
                    // once. Its own failure says nothing: the run is saved.
                    do {
                        for try await covers in calendarPlus.choresToCover(homeID, from, to, offset) {
                            let mine = covers.filter { $0.userID == me }.flatMap(\.chores)
                            if !mine.isEmpty { await send(.coverFound(mine)) }
                            break
                        }
                    } catch {}
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .saved:
                state.isSaving = false
                state.saves += 1
                state.note = ""
                return .none

            case let .coverFound(chores):
                state.cover = chores
                return .none

            case let .failed(error):
                state.isSaving = false
                state.isHandingOn = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .clearTapped(id):
                // Optimistic: the run leaves the list at once and comes back
                // if the server refuses.
                let removed = state.mine
                state.mine.removeAll { $0.id == id }
                return .run { send in
                    try await calendarPlus.clearAway(id)
                } catch: { error, send in
                    await send(.runsUpdated(removed))
                    await send(.failed(AppError(error)))
                }

            case let .handOnTapped(userID):
                guard !state.isHandingOn else { return .none }
                state.isHandingOn = true
                let chores = state.cover
                return .run { send in
                    for chore in chores {
                        try await tasks.update(chore.id, TaskEdit(assignedTo: userID))
                    }
                    await send(.handedOn)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .handedOn:
                state.isHandingOn = false
                state.cover = []
                return .none

            case .skipHandOnTapped:
                state.cover = []
                return .none

            case .binding, .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}
