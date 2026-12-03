import ComposableArchitecture
import Foundation

/// Squaring up.
///
/// Opens on the plan the server worked out (the fewest payments that clear
/// every balance), as one card per payment: who pays whom, how much, and what
/// the person being paid has said about how to pay them. NestZone never moves
/// money: the card hands the payer an IBAN to copy, a QR code their bank app
/// reads, a Revolut or PayPal link, and "Mark as paid" is a separate tap that
/// records it.
///
/// Recording is free and moves the balances at once, as a debt is data. What
/// follows is a conversation, not a gate: the payer has a few seconds to take
/// it back, then it reads "Waiting for Ayşe to confirm" until she says she got
/// it (`finance:confirmSettlement`).
@Reducer
public struct SettleUpFeature: Sendable {

    /// A payment made in this sitting. The suggestion it came from leaves the
    /// plan the moment the balances move, so the card is kept here, as a
    /// stamp, instead of vanishing under the person's thumb.
    public struct Payment: Equatable, Identifiable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// "I paid": waits for the other side to say they got it.
            case paid
            /// "I received": recorded by the receiver, so already confirmed.
            case received
            /// Between two other people, typed in by hand.
            case other
        }

        public enum Phase: Equatable, Sendable {
            /// The write is in flight. Drawn as done: it nearly always is.
            case saving
            /// Recorded, and still takeable-back with one tap.
            case undoable
            case filed
        }

        public var id: String
        public var transfer: Transfer
        public var kind: Kind
        public var phase: Phase = .saving
        public var settlementID: SettlementID?
    }

    public enum Nudge: Equatable, Sendable {
        case sending
        case sent
        case tooSoon
        case nothingOwed
    }

    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var currency: String
        public var members: IdentifiedArrayOf<User>
        public var balances: [MemberFinance]
        public var transfers: [Transfer]

        /// How each housemate who has said can be paid.
        public var profiles: [UserID: PaymentProfile] = [:]
        public var hasLoadedProfiles = false
        /// The newest payments, live, for the confirmations.
        public var settlements: [Settlement] = []
        public var payments: IdentifiedArrayOf<Payment> = []
        public var nudges: [String: Nudge] = [:]
        public var confirming: Set<SettlementID> = []

        // The one-off form, for a payment that is not on the plan.
        public var from: UserID?
        public var to: UserID?
        public var amountText = ""
        public var note = ""
        public var isManualOpen = false
        public var isSubmitting = false

        public var inlineError: String?
        /// Own taps, for haptics: a push from somebody else never buzzes.
        public var paidTaps = 0
        public var confirmTaps = 0

        @Presents public var payMe: PaymentProfileFeature.State?

        public init(
            homeID: HomeID,
            currentUserID: UserID?,
            currency: String,
            members: IdentifiedArrayOf<User>,
            balances: [MemberFinance],
            transfers: [Transfer]
        ) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.currency = currency
            self.members = members
            self.balances = balances
            self.transfers = transfers
        }

        public func name(for id: UserID?) -> String {
            guard let id else { return String(localized: L10n.financeSomeone) }
            if id == currentUserID { return String(localized: L10n.financeYou) }
            return members[id: id]?.displayName
                ?? balances.first { $0.userID == id }?.displayName
                ?? String(localized: L10n.memberDeleted)
        }

        public var amountMinor: Int { Money.parse(amountText, currency: currency) }

        public var canSubmitManual: Bool {
            guard !isSubmitting, let from, let to else { return false }
            return from != to && amountMinor > 0
        }

        /// The payments on the plan this person is part of, still open.
        public var myOpen: [Transfer] {
            transfers.filter { isMine($0) && payments[id: $0.id] == nil }
        }

        /// Everybody else's, shown quieter: a tap fills the one-off form.
        public var othersOpen: [Transfer] {
            transfers.filter { !isMine($0) && payments[id: $0.id] == nil }
        }

        func isMine(_ transfer: Transfer) -> Bool {
            transfer.from == currentUserID || transfer.to == currentUserID
        }

        /// "Ayşe says she paid you": recorded by the payer, not yet confirmed.
        public var toConfirm: [Settlement] {
            guard let me = currentUserID else { return [] }
            return settlements.filter {
                $0.toUser == me && !$0.isConfirmed && $0.createdBy != me
                    && $0.currency == currency
            }
        }

        public func settlement(_ id: SettlementID?) -> Settlement? {
            id.flatMap { id in settlements.first { $0.id == id } }
        }

        /// Whether the other side has said they got a payment made here.
        public func isConfirmed(_ payment: Payment) -> Bool {
            switch payment.kind {
            case .received: true
            case .other: false
            case .paid: settlement(payment.settlementID)?.isConfirmed == true
            }
        }

        /// I am owed and have nothing a payer could use.
        public var needsPayMe: Bool {
            guard let me = currentUserID, hasLoadedProfiles else { return false }
            let owed = transfers.contains { $0.to == me }
            return owed && (profiles[me]?.isEmpty ?? true)
        }

        public var isSquare: Bool { balances.allSatisfy(\.isSettled) }
    }

    public enum Action: BindableAction {
        case task
        case profilesUpdated([PaymentProfile])
        case settlementsUpdated([Settlement])

        case markPaidTapped(Transfer)
        case markReceivedTapped(Transfer)
        case recorded(id: String, SettlementID)
        case recordFailed(id: String, AppError)
        case undoTapped(id: String)
        case undoWindowClosed(id: String)
        case undoFailed(Payment, AppError)

        case confirmTapped(SettlementID)
        case confirmFailed(SettlementID, AppError)

        case nudgeTapped(Transfer)
        case nudged(id: String, NudgeOutcome)
        case nudgeFailed(id: String, AppError)

        case payMeTapped
        case payMe(PresentationAction<PaymentProfileFeature.Action>)

        case suggestionTapped(Transfer)
        case swapTapped
        case recordManualTapped
        case manualRecorded(Transfer, SettlementID)
        case manualFailed(AppError)

        case binding(BindingAction<State>)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            /// The balances moved: the screen behind may want to say so.
            case recorded
        }
    }

    private enum CancelID: Hashable {
        case profiles, settlements
        case undo(String)
    }

    /// Long enough to notice a wrong tap, short enough to feel finished.
    private static let undoWindow: Duration = .seconds(6)

    @Dependency(\.finance) var finance
    @Dependency(\.paymentProfiles) var paymentProfiles
    @Dependency(\.continuousClock) var clock

    public init() {}

    /// Free, unless `MoneyPlan` says otherwise.
    @Shared(.pro) var pro: ProStatus
    @Dependency(\.paywall) var paywall

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            if !MoneyPlan.allows(.settleUp, pro: pro), Self.writes(action) {
                return .run { _ in paywall.request(.finance) }
            }
            switch action {
            case .task:
                let (homeID, currency) = (state.homeID, state.currency)
                return .merge(
                    .run { send in
                        for try await rows in paymentProfiles.forHome(homeID) {
                            await send(.profilesUpdated(rows))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.profiles, cancelInFlight: true),
                    .run { send in
                        for try await rows in finance.settlements(homeID, currency, 20) {
                            await send(.settlementsUpdated(rows))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.settlements, cancelInFlight: true)
                )

            case let .profilesUpdated(rows):
                let incoming = Dictionary(rows.map { ($0.userID, $0) }, uniquingKeysWith: { $1 })
                state.hasLoadedProfiles = true
                if incoming != state.profiles { state.profiles = incoming }
                return .none

            case let .settlementsUpdated(rows):
                if rows != state.settlements { state.settlements = rows }
                return .none

            // MARK: Recording

            case let .markPaidTapped(transfer):
                return record(&state, transfer, kind: .paid)

            case let .markReceivedTapped(transfer):
                return record(&state, transfer, kind: .received)

            case let .recorded(id, settlementID):
                guard state.payments[id: id] != nil else {
                    // Taken back while the write was in the air: it landed
                    // anyway, so take it back for real.
                    return .run { _ in try await finance.removeSettlement(settlementID) }
                }
                state.payments[id: id]?.settlementID = settlementID
                state.payments[id: id]?.phase = .undoable
                return .merge(
                    .send(.delegate(.recorded)),
                    .run { send in
                        try await clock.sleep(for: Self.undoWindow)
                        await send(.undoWindowClosed(id: id))
                    }
                    .cancellable(id: CancelID.undo(id), cancelInFlight: true)
                )

            case let .recordFailed(id, error):
                // The write changed nothing, so the card goes back to what it
                // was: an open payment.
                state.payments.remove(id: id)
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            case let .undoWindowClosed(id):
                if state.payments[id: id]?.phase == .undoable {
                    state.payments[id: id]?.phase = .filed
                }
                return .none

            case let .undoTapped(id):
                guard let payment = state.payments[id: id], payment.phase == .undoable,
                      let settlementID = payment.settlementID else { return .none }
                // Back at once; the delete follows and owns its rollback.
                state.payments.remove(id: id)
                state.inlineError = nil
                return .merge(
                    .cancel(id: CancelID.undo(id)),
                    .run { send in
                        try await finance.removeSettlement(settlementID)
                    } catch: { error, send in
                        await send(.undoFailed(payment, AppError(error)))
                    }
                )

            case let .undoFailed(payment, error):
                // The same card was marked again while the delete was in the
                // air: that newer entry is the truth.
                guard state.payments[id: payment.id] == nil else { return .none }
                var restored = payment
                restored.phase = .filed
                state.payments[id: payment.id] = restored
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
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
                state.inlineError = error.errorDescription
                return .none

            // MARK: Nudging

            case let .nudgeTapped(transfer):
                guard state.nudges[transfer.id] != .sending else { return .none }
                state.nudges[transfer.id] = .sending
                let (homeID, currency) = (state.homeID, state.currency)
                let id = transfer.id
                return .run { send in
                    let outcome = try await finance.nudge(homeID, transfer.from, currency)
                    await send(.nudged(id: id, outcome))
                } catch: { error, send in
                    await send(.nudgeFailed(id: id, AppError(error)))
                }

            case let .nudged(id, outcome):
                switch outcome {
                case .sent: state.nudges[id] = .sent
                case .tooSoon: state.nudges[id] = .tooSoon
                case .nothingOwed: state.nudges[id] = .nothingOwed
                }
                return .none

            case let .nudgeFailed(id, error):
                state.nudges[id] = nil
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            // MARK: How to pay me

            case .payMeTapped:
                state.payMe = PaymentProfileFeature.State()
                return .none

            case .payMe(.presented(.delegate(.saved))):
                state.payMe = nil
                return .none

            case .payMe:
                return .none

            // MARK: The one-off form

            case let .suggestionTapped(transfer):
                state.from = transfer.from
                state.to = transfer.to
                state.amountText = Money.editableText(transfer.amount, currency: state.currency)
                state.isManualOpen = true
                state.inlineError = nil
                return .none

            case .swapTapped:
                let from = state.from
                state.from = state.to
                state.to = from
                return .none

            case .recordManualTapped:
                guard state.canSubmitManual, let from = state.from, let to = state.to else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                let transfer = Transfer(from: from, to: to, amount: state.amountMinor)
                let payment = NewSettlement(
                    homeID: state.homeID,
                    from: from,
                    to: to,
                    amount: transfer.amount,
                    currency: state.currency,
                    note: state.note
                )
                return .run { send in
                    let id = try await finance.settle(payment)
                    await send(.manualRecorded(transfer, id))
                } catch: { error, send in
                    await send(.manualFailed(AppError(error)))
                }

            case let .manualRecorded(transfer, settlementID):
                state.isSubmitting = false
                state.amountText = ""
                state.note = ""
                state.paidTaps += 1
                var payment = Payment(id: "manual:\(settlementID.rawValue)", transfer: transfer, kind: .other)
                payment.settlementID = settlementID
                payment.phase = .filed
                state.payments.append(payment)
                return .send(.delegate(.recorded))

            case let .manualFailed(error):
                state.isSubmitting = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            case .binding, .delegate:
                return .none
            }
        }
        .ifLet(\.$payMe, action: \.payMe) { PaymentProfileFeature() }
    }

    /// What starts writing money, which `MoneyPlan` may hold at the paywall.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .markPaidTapped, .markReceivedTapped, .recordManualTapped: true
        default: false
        }
    }

    private func record(
        _ state: inout State,
        _ transfer: Transfer,
        kind: Payment.Kind
    ) -> Effect<Action> {
        guard state.payments[id: transfer.id] == nil, transfer.amount > 0 else { return .none }
        // The plan is live. A card the other person already squared (or that a
        // payment since changed) is not written a second time.
        guard state.transfers.contains(where: { $0.id == transfer.id && $0.amount == transfer.amount }) else {
            state.inlineError = String(localized: L10n.moneyAlreadySettled)
            return .none
        }
        // The card flips to its stamp now, and goes back if the write fails.
        state.payments.append(Payment(id: transfer.id, transfer: transfer, kind: kind))
        state.inlineError = nil
        state.paidTaps += 1
        let new = NewSettlement(
            homeID: state.homeID,
            from: transfer.from,
            to: transfer.to,
            amount: transfer.amount,
            currency: state.currency
        )
        let id = transfer.id
        return .run { send in
            let settlementID = try await finance.settle(new)
            await send(.recorded(id: id, settlementID))
        } catch: { error, send in
            await send(.recordFailed(id: id, AppError(error)))
        }
    }
}
