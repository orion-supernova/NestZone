import Foundation

/// What of Money is free and what is Plus, in one place.
///
/// Owner's decision (2026-12-03): all of Money is Plus. Settle up, the payment
/// history, how to pay me, the nudge and the confirm stay free whatever the
/// plan says, because a debt is data: a house that lapses can still read what
/// it owes and square it up, it just cannot add to the ledger.
///
/// To flip it, change `basicsAreFree` and nothing else: every gate in
/// Finance asks `feature(for:)`. The server's gates are a separate matter
/// (`requirePro(..., "finance")`, no-ops until `PRO_ENFORCE`); the two have
/// to agree before enforcement is turned on.
enum MoneyPlan {

    /// `true` would make expenses, splits, balances and search free again.
    static let basicsAreFree = false

    /// A thing Money does, as far as the plan is concerned.
    enum Part: Sendable {
        // Free while `basicsAreFree`.
        case expenses, split, balances, search
        // Free whatever `basicsAreFree` says: a debt is data, and squaring
        // it up, answering for it and saying how to be paid are never sold.
        case settleUp, paymentHistory, payMe, nudge, confirm
        // Plus either way.
        case bills, budgets, trend
    }

    /// The Plus feature a part needs, or `nil` when it is free.
    static func feature(for part: Part) -> ProFeature? {
        switch part {
        case .bills, .budgets, .trend:
            .finance
        case .settleUp, .paymentHistory, .payMe, .nudge, .confirm:
            nil
        case .expenses, .split, .balances, .search:
            basicsAreFree ? nil : .finance
        }
    }

    /// Whether this house may use it now. True until the server has answered,
    /// like every gate (`ProStatus.isPro`).
    static func allows(_ part: Part, pro: ProStatus) -> Bool {
        feature(for: part) == nil || pro.isPro
    }

    /// The Plus lock to wear on a control, `nil` when it is free.
    static func lock(for part: Part) -> ProFeature? { feature(for: part) }
}
