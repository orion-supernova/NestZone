import ComposableArchitecture
import Foundation

/// Every payment between housemates, newest first, in one currency.
///
/// The newest page is live (a payment recorded or confirmed on another phone
/// moves here at once); older pages are fetched as they are asked for, on the
/// pair the server orders by, so two payments recorded in the same instant are
/// never skipped. Removing a payment is held for an undo window like a deleted
/// expense, and a failed write puts the row back.
@Reducer
public struct PaymentHistoryFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var members: IdentifiedArrayOf<User>
        public var currency: String
        /// The currencies this house writes in; a switch only when several.
        public var currencies: [String]

        public var head: [Settlement] = []
        public var older: [Settlement] = []
        public var hasLoaded = false
        public var isLoadingMore = false
        /// Whether the last page asked for came back full.
        public var canLoadMore = false

        /// Gone from the list while its delete sits out the undo window.
        public var hidden: Set<SettlementID> = []
        public var pendingDeletion: Settlement?
        public var confirming: Set<SettlementID> = []
        public var confirmTaps = 0
        @Presents public var alert: AlertState<Action.Alert>?

        public init(
            homeID: HomeID,
            currentUserID: UserID?,
            members: IdentifiedArrayOf<User>,
            currency: String,
            currencies: [String]
        ) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.members = members
            self.currency = currency
            self.currencies = currencies
        }

        public var hasSeveralCurrencies: Bool { currencies.count > 1 }

        public func name(for id: UserID) -> String {
            if id == currentUserID { return String(localized: L10n.financeYou) }
            return members[id: id]?.displayName ?? String(localized: L10n.memberDeleted)
        }

        /// What is drawn: the live head and the pages after it, once each.
        public var rows: [Settlement] {
            var seen = Set<SettlementID>()
            return (head + older).filter { !hidden.contains($0.id) && seen.insert($0.id).inserted }
        }

        /// The rows under month headings, newest month first.
        public var months: [(month: CalendarMonth, rows: [Settlement])] {
            let calendar = Calendar.current
            let grouped = Dictionary(grouping: rows) {
                CalendarMonth(containing: $0.settledAt.date, calendar: calendar)
            }
            return grouped
                .map { ($0.key, $0.value.sorted { $0.settledAt > $1.settledAt }) }
                .sorted { $0.0 > $1.0 }
        }

        /// Who may take a payment back: the payer, the payee, or whoever
        /// recorded it. The server decides too.
        public func canRemove(_ settlement: Settlement) -> Bool {
            guard let me = currentUserID else { return false }
            return settlement.fromUser == me || settlement.toUser == me || settlement.createdBy == me
        }

        /// The payee's "got it" is theirs to give, and only once.
        public func canConfirm(_ settlement: Settlement) -> Bool {
            settlement.toUser == currentUserID && !settlement.isConfirmed
        }
    }

    public enum Action {
        case task
        case headUpdated([Settlement])
        case loadFailed(AppError)
        case loadMoreFailed(AppError)
        case disappeared
        case loadMoreTapped
        case olderLoaded([Settlement])
        case currencySelected(String)

        case removeTapped(SettlementID)
        case undoTapped
        case undoWindowClosed(SettlementID)
        case removeFailed(Settlement, AppError)

        case confirmTapped(SettlementID)
        case confirmFailed(SettlementID, AppError)

        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    private enum CancelID { case head, undo, more }

    private static let pageSize = 30
    private static let undoWindow: Duration = .seconds(5)

    @Dependency(\.finance) var finance
    @Dependency(\.continuousClock) var clock

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return subscribe(state)

            case let .headUpdated(rows):
                state.hasLoaded = true
                // Anything the server has dropped no longer needs hiding.
                state.hidden = state.hidden.intersection(Set(rows.map(\.id) + state.older.map(\.id)))
                // A new payment pushes the oldest of the head off its end. It
                // belongs to the older pages now, not nowhere: a row that has
                // merely fallen off is older than the head's last, where one
                // that was deleted is not.
                if !state.older.isEmpty, rows.count >= Self.pageSize, let tail = rows.last {
                    let kept = Set(rows.map(\.id))
                    let known = Set(state.older.map(\.id))
                    let fallen = state.head.filter {
                        !kept.contains($0.id) && !known.contains($0.id) && $0.isOlder(than: tail)
                    }
                    state.older = (fallen + state.older).sorted { $1.isOlder(than: $0) }
                }
                if rows != state.head { state.head = rows }
                // A full first page may have more behind it; once older pages
                // are in, only the page that came last says so.
                if state.older.isEmpty { state.canLoadMore = rows.count >= Self.pageSize }
                return .none

            case let .loadFailed(error):
                state.hasLoaded = true
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .loadMoreTapped:
                guard state.canLoadMore, !state.isLoadingMore, let last = (state.head + state.older).last else {
                    return .none
                }
                state.isLoadingMore = true
                let (homeID, currency) = (state.homeID, state.currency)
                return .run { send in
                    let page = try await finance.olderSettlements(homeID, currency, last, Self.pageSize)
                    await send(.olderLoaded(page))
                } catch: { error, send in
                    await send(.loadMoreFailed(AppError(error)))
                }
                .cancellable(id: CancelID.more, cancelInFlight: true)

            case let .loadMoreFailed(error):
                // Only the spinner: the list is as it was, and the button is
                // still there to try again.
                state.isLoadingMore = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .olderLoaded(page):
                state.isLoadingMore = false
                let known = Set((state.head + state.older).map(\.id))
                state.older += page.filter { !known.contains($0.id) }
                state.canLoadMore = page.count >= Self.pageSize
                return .none

            case let .currencySelected(currency):
                guard currency != state.currency else { return .none }
                state.currency = currency
                state.head = []
                state.older = []
                state.hasLoaded = false
                state.canLoadMore = false
                state.isLoadingMore = false
                return .merge(.cancel(id: CancelID.more), subscribe(state))

            // MARK: Removing

            case let .removeTapped(id):
                guard let settlement = state.rows.first(where: { $0.id == id }),
                      state.canRemove(settlement) else { return .none }
                // Gone now; the write waits out the undo window, so undo
                // cancels it rather than reversing it.
                state.hidden.insert(id)
                let superseded = state.pendingDeletion
                state.pendingDeletion = settlement
                return .merge(
                    superseded.map { commit($0) } ?? .none,
                    .run { send in
                        try await clock.sleep(for: Self.undoWindow)
                        await send(.undoWindowClosed(id))
                    }
                    .cancellable(id: CancelID.undo, cancelInFlight: true)
                )

            case .undoTapped:
                guard let settlement = state.pendingDeletion else { return .none }
                state.pendingDeletion = nil
                state.hidden.remove(settlement.id)
                return .cancel(id: CancelID.undo)

            case let .undoWindowClosed(id):
                guard let settlement = state.pendingDeletion, settlement.id == id else { return .none }
                state.pendingDeletion = nil
                return commit(settlement)

            // Leaving the screen ends the offer: a delete still waiting out its
            // window is sent now rather than dropped with the effect.
            case .disappeared:
                guard let settlement = state.pendingDeletion else { return .none }
                state.pendingDeletion = nil
                return .merge(.cancel(id: CancelID.undo), commit(settlement))

            case let .removeFailed(settlement, error):
                // The write changed nothing: the row comes back.
                state.hidden.remove(settlement.id)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // MARK: Confirming

            case let .confirmTapped(id):
                guard state.confirming.insert(id).inserted else { return .none }
                state.confirmTaps += 1
                return .run { send in
                    try await finance.confirmSettlement(id)
                } catch: { error, send in
                    await send(.confirmFailed(id, AppError(error)))
                }

            case let .confirmFailed(id, error):
                state.confirming.remove(id)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }

    private func subscribe(_ state: State) -> Effect<Action> {
        let (homeID, currency) = (state.homeID, state.currency)
        return .run { send in
            for try await rows in finance.settlements(homeID, currency, Self.pageSize) {
                await send(.headUpdated(rows))
            }
        } catch: { error, send in
            await send(.loadFailed(AppError(error)))
        }
        .cancellable(id: CancelID.head, cancelInFlight: true)
    }

    private func commit(_ settlement: Settlement) -> Effect<Action> {
        .run { send in
            try await finance.removeSettlement(settlement.id)
        } catch: { error, send in
            await send(.removeFailed(settlement, AppError(error)))
        }
    }
}

extension Settlement {
    /// Newest first is the order the server pages in: the settled time, then
    /// the row's own creation time.
    func isOlder(than other: Settlement) -> Bool {
        if settledAt != other.settledAt { return settledAt < other.settledAt }
        return (creationTime ?? 0) < (other.creationTime ?? 0)
    }
}
