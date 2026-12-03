import ComposableArchitecture
import Foundation

/// "How to pay me": the details a housemate needs to send this person money in
/// their own banking app.
///
/// Used in two places with the same state: Settings, as a page, and the
/// settle-up sheet, when somebody is owed and has nothing to offer yet.
///
/// Every field is checked while it is typed with the same rules the server
/// applies (`PaymentDetail`), so a wrong IBAN is said at the field and not
/// after a round trip. The server's own refusal is still handled, for a rule
/// that moves under an old build.
@Reducer
public struct PaymentProfileFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var iban = ""
        public var holder = ""
        public var revolut = ""
        public var swish = ""
        public var paypal = ""

        /// What the server last held, so Save knows whether there is anything
        /// to say and a field untouched stays untouched.
        public var base = PaymentProfileEdit()
        public var isLoaded = false
        public var isSaving = false
        public var inlineError: String?
        /// Bumped on a refusal, so the page can be felt to say no.
        public var refusals = 0

        public init() {}

        public var edit: PaymentProfileEdit {
            PaymentProfileEdit(iban: iban, accountHolder: holder, revolut: revolut, swish: swish, paypal: paypal)
        }

        // MARK: Live validation. Empty is always fine: a field is optional.

        public var ibanProblem: LocalizedStringResource? {
            guard !iban.trimmed.isEmpty else { return nil }
            return PaymentDetail.normaliseIBAN(iban) == nil ? L10n.moneyPayMeIbanInvalid : nil
        }

        public var holderProblem: LocalizedStringResource? {
            guard !holder.trimmed.isEmpty else { return nil }
            let name = holder.trimmed
            if PaymentDetail.cleanHolder(name) != nil { return nil }
            // A number in a name field is the one thing worth saying plainly.
            return name.contains(where: \.isNumber) ? L10n.moneyPayMeHolderNumber : L10n.moneyPayMeHolderInvalid
        }

        public var revolutProblem: LocalizedStringResource? {
            guard !revolut.trimmed.isEmpty else { return nil }
            return PaymentDetail.normaliseRevolut(revolut) == nil ? L10n.moneyPayMeRevolutInvalid : nil
        }

        public var swishProblem: LocalizedStringResource? {
            guard !swish.trimmed.isEmpty else { return nil }
            return PaymentDetail.normaliseSwish(swish) == nil ? L10n.moneyPayMeSwishInvalid : nil
        }

        public var paypalProblem: LocalizedStringResource? {
            guard !paypal.trimmed.isEmpty else { return nil }
            return PaymentDetail.normalisePayPal(paypal) == nil ? L10n.moneyPayMePaypalInvalid : nil
        }

        public var hasProblem: Bool {
            ibanProblem != nil || holderProblem != nil || revolutProblem != nil
                || swishProblem != nil || paypalProblem != nil
        }

        /// An IBAN without a name cannot fill a payer's transfer in: said, not
        /// refused, because the number alone is still worth copying.
        public var wantsHolder: Bool {
            !iban.trimmed.isEmpty && holder.trimmed.isEmpty
        }

        public var canSave: Bool { isLoaded && !isSaving && !hasProblem && edit != base }
    }

    public enum Action: BindableAction {
        case task
        case loaded(PaymentProfile?)
        case saveTapped
        case saved
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case saved
        }
    }

    @Dependency(\.paymentProfiles) var profiles

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .run { send in
                    for try await mine in profiles.mine() {
                        await send(.loaded(mine))
                    }
                } catch: { _, _ in }

            case let .loaded(profile):
                // Filled once. A later push (our own save coming back) must not
                // overwrite what somebody is typing.
                guard !state.isLoaded else { return .none }
                state.isLoaded = true
                state.iban = PaymentDetail.spacedIBAN(profile?.iban ?? "")
                state.holder = profile?.accountHolder ?? ""
                state.revolut = profile?.revolut ?? ""
                state.swish = profile?.swish ?? ""
                state.paypal = profile?.paypal ?? ""
                state.base = state.edit
                return .none

            case .saveTapped:
                guard state.canSave else { return .none }
                state.isSaving = true
                state.inlineError = nil
                let edit = state.edit
                return .run { send in
                    try await profiles.save(edit)
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .saved:
                state.isSaving = false
                state.base = state.edit
                return .send(.delegate(.saved))

            case let .failed(error):
                // Nothing was changed on the server, and the fields still hold
                // what was typed, so there is nothing to put back: the person
                // corrects it and saves again.
                state.isSaving = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                state.refusals += 1
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
