import ComposableArchitecture
import Foundation

/// Saved prep sessions: the cooking-ahead plans a house made, newest first,
/// and the way to plan a new one. Reading and deleting are free; saving one
/// is Dinner Plus.
@Reducer
public struct PrepSessionsFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        var stored: [PrepSession] = []
        public var isLoading = true
        public var loadFailed = false
        /// Removed on screen, write not landed.
        var hidden: Set<PrepSessionID> = []
        @Presents public var destination: Destination.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID) { self.homeID = homeID }

        var rows: [Row] {
            stored.filter { !hidden.contains($0.id) }.map { session in
                Row(
                    id: session.id,
                    title: session.title,
                    detail: [
                        session.plannedFor.map(PrepFormat.day),
                        PrepFormat.duration(session.totalMinutes),
                    ].compactMap { $0 }.joined(separator: " · "),
                    recipes: session.recipes.compactMap(\.title).joined(separator: ", "),
                    hasGone: session.hasGoneRecipe
                )
            }
        }
    }

    struct Row: Equatable, Identifiable, Sendable {
        var id: PrepSessionID
        var title: String
        var detail: String
        var recipes: String
        var hasGone: Bool
    }

    @Reducer
    public enum Destination {
        case session(PrepSessionFeature)
    }

    public enum Action: BindableAction {
        case task
        case updated([PrepSession])
        case loadFailed(AppError)
        case newTapped
        case openTapped(PrepSessionID)
        case deleteTapped(PrepSessionID)
        case deleteFailed(PrepSessionID, AppError)
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    @Dependency(\.mealPrep) var mealPrep

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .task:
                return .run { [homeID = state.homeID] send in
                    for try await sessions in mealPrep.sessions(homeID) {
                        await send(.updated(sessions))
                    }
                } catch: { error, send in
                    await send(.loadFailed(AppError(error)))
                }

            case let .updated(sessions):
                state.isLoading = false
                state.loadFailed = false
                state.stored = sessions
                state.hidden.formIntersection(Set(sessions.map(\.id)))
                return .none

            case .loadFailed:
                state.isLoading = false
                state.loadFailed = state.stored.isEmpty
                return .none

            case .newTapped:
                state.destination = .session(PrepSessionFeature.State(homeID: state.homeID))
                return .none

            case let .openTapped(id):
                guard let session = state.stored.first(where: { $0.id == id }) else { return .none }
                state.destination = .session(PrepSessionFeature.State(homeID: state.homeID, saved: session))
                return .none

            // Gone at once; a failure brings it back.
            case let .deleteTapped(id):
                state.hidden.insert(id)
                return .run { _ in
                    try await mealPrep.removeSession(id)
                } catch: { error, send in
                    await send(.deleteFailed(id, AppError(error)))
                }

            case let .deleteFailed(id, error):
                state.hidden.remove(id)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .destination(.presented(.session(.delegate(.saved)))):
                state.destination = nil
                return .none

            case .binding, .destination, .alert:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .ifLet(\.$alert, action: \.alert)
    }
}

extension PrepSessionsFeature.Destination.State: Equatable {}
