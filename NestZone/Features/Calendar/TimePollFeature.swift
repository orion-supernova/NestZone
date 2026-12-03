import ComposableArchitecture
import Foundation

/// One "When suits everyone?" poll: say yes, maybe or no to each time, see how
/// the house leans, and pick the time that makes the event.
///
/// Answering and picking are never Plus (a house that lapses can still finish
/// what it started); only starting a poll is. Used both as a sheet over the
/// calendar and as a page (a push from a notification).
@Reducer
public struct TimePollFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var pollID: TimePollID
        public var currentUserID: UserID?
        public var poll: TimePoll?
        public var members: IdentifiedArrayOf<User> = []
        public var isLoaded = false
        public var loadFailed: AppError?
        public var isClosing = false
        /// One per pick, for the stamp and its haptic.
        public var stamps = 0
        @Presents public var alert: AlertState<Action.Alert>?

        public init(
            homeID: HomeID,
            pollID: TimePollID,
            currentUserID: UserID?,
            members: IdentifiedArrayOf<User> = [],
            poll: TimePoll? = nil
        ) {
            self.members = members
            self.homeID = homeID
            self.pollID = pollID
            self.currentUserID = currentUserID
            self.poll = poll
            self.isLoaded = poll != nil
        }

        /// The one who started it, or anybody once the starter has left the house.
        public var canDelete: Bool {
            guard let poll, let me = currentUserID else { return false }
            if poll.createdBy == me { return true }
            return !members.isEmpty && members[id: poll.createdBy] == nil
        }
    }

    public enum Action: Equatable {
        case task
        case pollUpdated(TimePoll?)
        case membersUpdated([User])
        case answerTapped(optionID: String, PollAnswer)
        case voteFailed(AppError, optionID: String, previous: PollAnswer?)
        case pollLoadFailed(AppError)
        case pickTapped(optionID: String)
        case picked
        case pickFailed(AppError)
        case deleteTapped
        case deleted
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable { case confirmDelete }
        public enum Delegate: Equatable {
            /// Nothing left to show: picked and done, or deleted.
            case finished
        }
    }

    private enum CancelID: Hashable { case poll, members, vote(String) }

    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.homes) var homes

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                let id = state.pollID
                let homeID = state.homeID
                return .merge(
                    .run { send in
                        for try await poll in calendarPlus.poll(id) {
                            await send(.pollUpdated(poll))
                        }
                    } catch: { error, send in
                        await send(.pollLoadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.poll, cancelInFlight: true),
                    .run { send in
                        for try await members in homes.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.members, cancelInFlight: true)
                )

            case let .pollUpdated(poll):
                state.poll = poll
                state.isLoaded = true
                state.loadFailed = nil
                return .none

            case let .membersUpdated(members):
                state.members = IdentifiedArray(uniqueElements: members)
                return .none

            case let .answerTapped(optionID, answer):
                guard let me = state.currentUserID, let poll = state.poll, !poll.isClosed else { return .none }
                // Tapping the answer you gave takes it back.
                let previous = poll.answer(of: me, for: optionID)
                let next: PollAnswer? = previous == answer ? nil : answer
                state.poll?.apply(next, by: me, to: optionID)
                let id = state.pollID
                return .run { send in
                    try await calendarPlus.vote(id, optionID, next)
                } catch: { error, send in
                    // A newer tap on the same time replaced this write.
                    guard !(error is CancellationError) else { return }
                    // Nothing was written, so no push will correct it: this
                    // time goes back as it was, and only this one.
                    await send(.voteFailed(AppError(error), optionID: optionID, previous: previous))
                }
                .cancellable(id: CancelID.vote(optionID), cancelInFlight: true)

            case let .pollLoadFailed(error):
                state.loadFailed = error
                state.isLoaded = true
                return .none

            case let .voteFailed(error, optionID, previous):
                if let me = state.currentUserID {
                    state.poll?.apply(previous, by: me, to: optionID)
                }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .pickTapped(optionID):
                guard !state.isClosing, state.poll?.isClosed == false else { return .none }
                state.isClosing = true
                let id = state.pollID
                return .run { send in
                    _ = try await calendarPlus.closePoll(id, optionID)
                    await send(.picked)
                } catch: { error, send in
                    await send(.pickFailed(AppError(error)))
                }

            case .picked:
                state.isClosing = false
                state.stamps += 1
                return .none

            case let .pickFailed(error):
                state.isClosing = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .deleteTapped:
                state.alert = AlertState {
                    TextState(String(localized: L10n.pollDeleteTitle))
                } actions: {
                    ButtonState(role: .destructive, action: .confirmDelete) {
                        TextState(String(localized: L10n.commonDelete))
                    }
                    ButtonState(role: .cancel) {
                        TextState(String(localized: L10n.commonCancel))
                    }
                } message: {
                    TextState(String(localized: L10n.pollDeleteMessage))
                }
                return .none

            case .alert(.presented(.confirmDelete)):
                let id = state.pollID
                return .run { send in
                    try await calendarPlus.removePoll(id)
                    await send(.deleted)
                } catch: { error, send in
                    await send(.pickFailed(AppError(error)))
                }

            case .deleted:
                return .send(.delegate(.finished))

            case .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}
