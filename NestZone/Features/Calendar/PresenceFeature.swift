import ComposableArchitecture
import Foundation

/// "Home for dinner?": tonight's yes, late or out for each person, and who is
/// away. Read by everyone, answered with one tap; answering is Calendar Plus.
///
/// Self-contained on purpose: Today and Dinner both draw it from a home, a
/// person and the members, and neither owns its subscription.
@Reducer
public struct PresenceFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var members: IdentifiedArrayOf<User>
        public var day: String
        public var rows: [PresenceRow] = []
        public var awayIDs: [UserID] = []
        public var runs: [AwayRun] = []
        public var isLoaded = false
        public var taps = 0
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, currentUserID: UserID?, members: IdentifiedArrayOf<User>, day: String = MealDate.today) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.members = members
            self.day = day
        }

        public func row(of id: UserID) -> PresenceRow? {
            rows.first { $0.userID == id && $0.day == day }
        }

        public func status(of id: UserID) -> PresenceStatus? { row(of: id)?.status }

        public var mine: PresenceStatus? { currentUserID.flatMap(status(of:)) }

        public var isAway: Set<UserID> { Set(awayIDs) }

        /// Plates to cook for: the ones who said home or late, and their guests.
        public var eating: Int {
            rows.filter { $0.day == day && ($0.status == .home || $0.status == .late) }
                .reduce(0) { $0 + 1 + $1.guests }
        }

        public var homeCount: Int { rows.filter { $0.day == day && $0.status == .home }.count }
        public var lateCount: Int { rows.filter { $0.day == day && $0.status == .late }.count }
        public var outCount: Int { rows.filter { $0.day == day && $0.status == .out }.count }

        /// Everyone answered or away.
        public var waiting: [User] {
            members.filter { status(of: $0.id) == nil && !isAway.contains($0.id) }
        }

        public var someoneAnswered: Bool { rows.contains { $0.day == day && $0.status != nil } }

        /// Away runs that cover today, other people's first.
        public var awayToday: [AwayRun] {
            runs.filter { $0.from <= day && $0.to >= day }
        }
    }

    public enum Action: Equatable {
        case task
        case rangeUpdated(PresenceRange)
        case runsUpdated([AwayRun])
        case membersChanged(IdentifiedArrayOf<User>)
        case answerTapped(PresenceStatus)
        case failed(AppError, restoring: [PresenceRow])
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    private enum CancelID { case range, away }

    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                let homeID = state.homeID
                let day = state.day
                let end = MealDate.key(Date().addingTimeInterval(14 * 86_400))
                return .merge(
                    .run { send in
                        for try await range in calendarPlus.presence(homeID, day, day) {
                            await send(.rangeUpdated(range))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.range, cancelInFlight: true),
                    .run { send in
                        for try await runs in calendarPlus.away(homeID, day, end) {
                            await send(.runsUpdated(runs))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.away, cancelInFlight: true)
                )

            case let .rangeUpdated(range):
                state.rows = range.rows
                state.awayIDs = range.day(state.day)?.awayIDs ?? []
                state.isLoaded = true
                return .none

            case let .runsUpdated(runs):
                state.runs = runs
                return .none

            case let .membersChanged(members):
                state.members = members
                return .none

            case let .answerTapped(answer):
                guard let me = state.currentUserID else { return .none }
                guard pro.isPro else { return .run { _ in paywall.request(.calendarPlus) } }
                let previous = state.rows
                let guests = state.row(of: me)?.guests ?? 0
                // Tapping what you said takes it back.
                let next: PresenceStatus? = state.mine == answer ? nil : answer
                let today = state.day
                state.rows.removeAll { $0.userID == me && $0.day == today }
                if let next {
                    state.rows.append(PresenceRow(userID: me, day: today, status: next, guests: guests))
                }
                state.taps += 1
                let homeID = state.homeID
                let day = state.day
                return .run { _ in
                    try await calendarPlus.setPresence(homeID, day, next, guests)
                } catch: { error, send in
                    // Nothing was written, so no push will correct it.
                    await send(.failed(AppError(error), restoring: previous))
                }

            case let .failed(error, restoring):
                state.rows = restoring
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}
