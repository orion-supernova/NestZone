import ComposableArchitecture
import Foundation

/// "Find a time": pick people and a length, and the free stretches in
/// everyone's shared calendars come back, evenings and weekends first.
/// Calendar Plus. Only the free result is shown, never anybody's busy blocks;
/// a person with no shared calendar is named, not left out silently.
@Reducer
public struct FindTimeFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var members: IdentifiedArrayOf<User>
        public var currentUserID: UserID?
        public var chosen: Set<UserID>
        public var minutes = 60
        public var result: FreeSlots?
        public var isLoading = true
        public var failed: AppError?

        public static let lengths = [30, 60, 120, 180]
        /// How far ahead the search looks.
        static let horizonDays = 14

        public init(homeID: HomeID, members: IdentifiedArrayOf<User>, currentUserID: UserID?) {
            self.homeID = homeID
            self.members = members
            self.currentUserID = currentUserID
            self.chosen = Set(members.ids)
        }

        /// The names of the people the house cannot see for, for the note.
        public var unknownNames: String {
            let names = (result?.unknown ?? []).compactMap { members[id: $0]?.displayName }
            return names.formatted(.list(type: .and, width: .narrow))
        }
    }

    public enum Action: Equatable {
        case task
        case memberToggled(UserID)
        case lengthPicked(Int)
        case search
        case loaded(FreeSlots)
        case failed(AppError)
        case slotTapped(FreeSlot)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            /// A slot was picked: the event composer opens on it.
            case picked(FreeSlot, people: Set<UserID>)
        }
    }

    private enum CancelID { case search }

    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .send(.search)

            case let .memberToggled(id):
                // Never nobody: a search for no one finds no one.
                if state.chosen.contains(id) {
                    guard state.chosen.count > 1 else { return .none }
                    state.chosen.remove(id)
                } else {
                    state.chosen.insert(id)
                }
                return .send(.search)

            case let .lengthPicked(minutes):
                guard minutes != state.minutes else { return .none }
                state.minutes = minutes
                return .send(.search)

            case .search:
                state.isLoading = true
                state.failed = nil
                let homeID = state.homeID
                let minutes = state.minutes
                let people = Array(state.chosen)
                let from = now
                let to = from.addingTimeInterval(Double(State.horizonDays) * 86_400)
                let offset = TimeZone.current.secondsFromGMT(for: from) / 60
                return .run { send in
                    // A beat, so two quick taps on the people make one search.
                    try await clock.sleep(for: .milliseconds(250))
                    let found = try await calendarPlus.freeSlots(homeID, from, to, minutes, people, offset)
                    await send(.loaded(found))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }
                .cancellable(id: CancelID.search, cancelInFlight: true)

            case let .loaded(found):
                state.result = found
                state.isLoading = false
                return .none

            case let .failed(error):
                state.failed = error
                state.isLoading = false
                return .none

            case let .slotTapped(slot):
                return .send(.delegate(.picked(slot, people: state.chosen)))

            case .delegate:
                return .none
            }
        }
    }
}
