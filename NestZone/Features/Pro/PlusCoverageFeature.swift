import ComposableArchitecture
import Foundation

/// Putting a person's own Plus on a house it does not cover yet.
///
/// A person's Plus covers two homes. In a third, the answer is not a sale
/// (they already pay) but a choice: with a slot free, add this house; with
/// every slot taken, take Plus off one of the others and move it here. One
/// reducer for both, shown on the paywall's face for such a person and in
/// Settings, so there is a single flow to get right.
///
/// The server does the moving (`pro:moveCoverage`) and the house's Plus turns
/// on through the live `pro:status`; this reducer says what was asked and what
/// came of it, and fakes nothing.
@Reducer
public struct PlusCoverageFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        /// The house that should get the person's Plus. Nil only for a
        /// paywall with no house behind it (the first-run preview).
        public var homeID: HomeID?
        public var houseName: String
        /// The homes the app already has, by id, for rows the server did not
        /// name.
        public var homeNames: [HomeID: String]
        /// `pro:coverage`, once the picker has heard it.
        public var server: ProCoverage?
        /// The covered home Plus would come off.
        public var selectedID: HomeID?
        /// The person chose a row themselves, so a later answer does not
        /// choose again for them.
        public var hasPicked = false
        public var isMoving = false
        /// Each success lands one stamp and one haptic.
        public var stamps = 0
        public var didSucceed = false
        public var message: Message?
        /// `pro:coverage` has not answered for a while.
        public var isStalled = false
        /// Whether the face was full when the person asked, held through the
        /// move and its stamp so a live push cannot swap Add for Move under it.
        var lockedFull: Bool?
        @Shared(.pro) public var status: ProStatus

        public enum Message: Equatable, Sendable {
            /// The move limit is spent; the date a move is allowed again.
            case limit(Date)
            /// The server answered with something that is not a move.
            case retry
            case failed(AppError)
        }

        public init(homeID: HomeID?, houseName: String = "", homeNames: [HomeID: String] = [:]) {
            self.homeID = homeID
            self.houseName = houseName
            self.homeNames = homeNames
        }

        /// Whether every slot is taken, so a home has to give way. Nil until
        /// something has said: the live status knows at once, the picker's
        /// own read a beat later and better.
        public var isFull: Bool? {
            if let lockedFull { return lockedFull }
            if let server { return server.homes.count >= server.limit }
            if let coverage = status.coverage { return coverage.homeIDs.count >= coverage.limit }
            return nil
        }

        /// How many homes the person's Plus covers and how many it may.
        public var slots: (used: Int, limit: Int)? {
            if let server { return (server.homes.count, server.limit) }
            if let coverage = status.coverage { return (coverage.homeIDs.count, coverage.limit) }
            return nil
        }

        public var homes: [ProCoverage.Home] { server?.homes ?? [] }

        /// When a move is allowed again, if it is not now.
        public var nextMoveDate: Date? {
            server?.nextMoveAt.map { Date(timeIntervalSince1970: $0 / 1000) }
        }

        /// Every slot is taken and the moves for the month are spent.
        public var isLimitSpent: Bool {
            isFull == true && (server?.movesLeft ?? 1) <= 0
        }

        /// What the line under the button says: the last answer, or, with the
        /// limit spent, the date a move is allowed again up front.
        public var shownMessage: Message? {
            if let message { return message }
            if isLimitSpent, let date = nextMoveDate { return .limit(date) }
            return nil
        }

        public var canConfirm: Bool {
            guard !isMoving, !didSucceed, homeID != nil, let full = isFull else { return false }
            return full ? selectedID != nil && !homes.isEmpty && !isLimitSpent : true
        }
    }

    public enum Action: Equatable {
        case task
        case coverageUpdated(ProCoverage)
        case homeTapped(HomeID)
        case confirmTapped
        case moveFinished(Result<ProMoveResult, AppError>)
        /// `pro:coverage` has had no first answer for a while.
        case stalled
        case retryTapped
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            /// Plus is on this house now (or already was): a stamp and, for
            /// the host, a close.
            case moved
            /// The stamp has been up long enough: the host may close.
            case finished
            /// The server says the person has no Plus of their own (any
            /// more): the plans are the right face again.
            case noLongerPlus
        }
    }

    private enum CancelID { case coverage, stall, close }

    /// How long `pro:coverage` has to answer before a retry is offered.
    static let stallLimit: Duration = .seconds(12)

    @Dependency(\.pro) var proClient
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                guard let homeID = state.homeID else { return .none }
                state.isStalled = false
                return .merge(
                    .run { send in
                        await Backoff.retrying(clock: clock) { delivered in
                            for try await coverage in proClient.coverage(homeID) {
                                delivered()
                                await send(.coverageUpdated(coverage))
                            }
                        }
                    }
                    .cancellable(id: CancelID.coverage, cancelInFlight: true),
                    .run { send in
                        try await clock.sleep(for: Self.stallLimit)
                        await send(.stalled)
                    }
                    .cancellable(id: CancelID.stall, cancelInFlight: true)
                )

            case .stalled:
                if state.server == nil { state.isStalled = true }
                return .none

            case .retryTapped:
                return .send(.task)

            case let .coverageUpdated(coverage):
                state.isStalled = false
                // Mid-move, or stamped: the face and the choice stay as they
                // were; the push is for the next time the picker opens.
                guard !state.isMoving, !state.didSucceed else { return .cancel(id: CancelID.stall) }
                state.server = coverage
                if !coverage.hasPlus {
                    // No Plus of their own after all: not a choice to make.
                    return .merge(.cancel(id: CancelID.stall), .send(.delegate(.noLongerPlus)))
                }
                if coverage.here {
                    // Already on this house, whoever put it there.
                    return .merge(.cancel(id: CancelID.stall), succeed(&state))
                }
                // A row that is no longer covered cannot be chosen.
                if let selected = state.selectedID, !coverage.homes.contains(where: { $0.id == selected }) {
                    state.selectedID = nil
                    state.hasPicked = false
                }
                // Nothing chosen yet: offer the cheapest, the home that stays
                // Plus through somebody else.
                if !state.hasPicked, state.selectedID == nil {
                    state.selectedID = coverage.homes.first { $0.alsoCarriedBy != nil }?.id
                }
                return .cancel(id: CancelID.stall)

            case let .homeTapped(id):
                guard !state.isMoving, !state.didSucceed else { return .none }
                state.selectedID = id
                state.hasPicked = true
                state.message = nil
                return .none

            case .confirmTapped:
                guard state.canConfirm, let homeID = state.homeID, let full = state.isFull else { return .none }
                let replace = full ? state.selectedID : nil
                state.isMoving = true
                state.lockedFull = full
                state.message = nil
                return .run { send in
                    await send(.moveFinished(Result {
                        try await proClient.moveCoverage(homeID, replace)
                    }.mapError(AppError.init)))
                }

            case let .moveFinished(.success(answer)):
                // Nothing was changed on this side before the answer, so
                // there is nothing to put back: only the spinner stops.
                state.isMoving = false
                switch answer.result {
                case .added, .moved, .already:
                    return succeed(&state)
                case .limit:
                    state.lockedFull = nil
                    let next = answer.nextMoveAt.map { Date(timeIntervalSince1970: $0 / 1000) }
                    state.message = .limit(next ?? state.nextMoveDate ?? now)
                    return .none
                case .notPro:
                    state.lockedFull = nil
                    state.message = nil
                    return .send(.delegate(.noLongerPlus))
                case .chooseOne, .unknown:
                    state.lockedFull = nil
                    state.message = .retry
                    return .none
                }

            case let .moveFinished(.failure(error)):
                state.isMoving = false
                state.lockedFull = nil
                if !error.isSilent { state.message = .failed(error) }
                return .none

            case .delegate:
                return .none
            }
        }
    }

    /// Plus is on this house: one stamp and one haptic, the host told, and
    /// after the linger the host may close. The timer belongs to this
    /// feature, so it ends with it and can never close another sheet.
    private func succeed(_ state: inout State) -> Effect<Action> {
        state.didSucceed = true
        state.stamps += 1
        state.message = nil
        return .merge(
            .send(.delegate(.moved)),
            .run { send in
                try await clock.sleep(for: PaywallFeature.successLinger)
                await send(.delegate(.finished))
            }
            .cancellable(id: CancelID.close, cancelInFlight: true)
        )
    }
}
