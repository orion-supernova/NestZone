import ComposableArchitecture
import Foundation
import ConvexMobile

/// The household ledger: expenses, bills, budgets and who owes whom.
///
/// Every read is a live subscription, so an expense typed on one phone appears
/// on the other without either of them asking again. `summary` is the one the
/// screen actually draws from — balances, the settle-up plan, the category
/// split, six months of history and the budget progress all arrive computed
/// (see `convex/finance.ts`), rather than the phone downloading the ledger to
/// derive them the way the Home tab's counters used to be derived.
@DependencyClient
public struct FinanceClient: Sendable {
    /// One month of the ledger, newest first.
    public var expenses: @Sendable (HomeID, CalendarMonth)
        -> AsyncThrowingStream<[Expense], any Error> = { _, _ in .never }
    /// Everything the screen draws that is not a row, for one currency.
    ///
    /// Scoped to a currency because adding 500 lira to 20 dollars is not a
    /// number. `nil` asks for whichever the household mostly uses, which is
    /// what the screen opens on; the answer says which one it picked.
    public var summary: @Sendable (HomeID, CalendarMonth, String?)
        -> AsyncThrowingStream<FinanceSummary, any Error> = { _, _, _ in .never }
    /// Live bills, soonest due first.
    public var bills: @Sendable (HomeID) -> AsyncThrowingStream<[Bill], any Error> = { _ in .never }
    public var budgets: @Sendable (HomeID) -> AsyncThrowingStream<[Budget], any Error> = { _ in .never }
    /// The newest `limit` payments, live, in one currency or all of them.
    public var settlements: @Sendable (HomeID, String?, Int)
        -> AsyncThrowingStream<[Settlement], any Error> = { _, _, _ in .never }
    /// One page further back than `last`, fetched once. Paged on the pair
    /// the server orders by (`settled_at`, then creation time), so payments
    /// recorded in the same instant are never skipped.
    public var olderSettlements: @Sendable (HomeID, String?, Settlement, Int) async throws -> [Settlement]
    /// Expenses across the whole history whose title or note matches, best
    /// first, at most fifty.
    public var search: @Sendable (HomeID, String, String?) async throws -> [Expense]

    public var createExpense: @Sendable (NewExpense) async throws -> Void
    /// The same write, answering with the id it made, for the composer that
    /// goes on to repeat it or link shopping to it.
    public var createExpenseWithID: @Sendable (NewExpense) async throws -> ExpenseID
    /// Edits keep the id and re-resolve the split, because changing the total
    /// of an equal split has to move everybody's share with it.
    public var updateExpense: @Sendable (ExpenseID, NewExpense) async throws -> Void
    public var removeExpense: @Sendable (ExpenseID) async throws -> Void

    public var createBill: @Sendable (NewBill) async throws -> Void
    /// The same write, answering with the new bill's id: for a bill that
    /// brings documents, which are attached to it afterwards.
    public var createBillWithID: @Sendable (NewBill) async throws -> BillID
    public var updateBill: @Sendable (BillID, NewBill) async throws -> Void
    /// Writes the expense the bill just became and rolls its schedule forward,
    /// in one mutation. `amount` overrides the bill's own for a variable bill —
    /// power, water — and `paidBy` defaults to whoever tapped.
    ///
    /// `expectedDue` is the due date the person was looking at: a bill that
    /// moved since then is refused (`BILL_CHANGED`), and one already paid for
    /// that date answers `alreadyPaid` with who paid it and writes nothing.
    public var payBill: @Sendable (BillID, UserID?, Int?, Timestamp?) async throws -> BillPayment
    public var removeBill: @Sendable (BillID) async throws -> Void

    /// Sets or replaces the monthly ceiling for one category.
    public var setBudget: @Sendable (HomeID, SpendCategory, Int, String) async throws -> Void
    public var removeBudget: @Sendable (BudgetID) async throws -> Void

    /// Records a payment. Free, and the balances move at once.
    public var settle: @Sendable (NewSettlement) async throws -> SettlementID
    /// Takes a payment back: the undo, or the fix for one recorded by mistake.
    public var removeSettlement: @Sendable (SettlementID) async throws -> Void
    /// The receiver's "got it".
    public var confirmSettlement: @Sendable (SettlementID) async throws -> Void
    /// Reminds somebody that they owe the caller, once a day per pair.
    public var nudge: @Sendable (HomeID, UserID, String) async throws -> NudgeOutcome
}

extension FinanceClient: DependencyKey {
    public static let liveValue = FinanceClient(
        expenses: { homeID, month in
            ConvexConnection.shared.subscribe(
                to: "finance:listExpenses",
                args: monthArgs(homeID, month),
                as: [Expense].self
            )
        },
        summary: { homeID, month, currency in
            var args = monthArgs(homeID, month)
            if let currency { args["currency"] = currency }
            return ConvexConnection.shared.subscribe(
                to: "finance:summary", args: args, as: FinanceSummary.self
            )
        },
        bills: { homeID in
            ConvexConnection.shared.subscribe(
                to: "finance:listBills", args: ["homeId": homeID], as: [Bill].self
            )
        },
        budgets: { homeID in
            ConvexConnection.shared.subscribe(
                to: "finance:listBudgets",
                // Every row: a category can hold one budget per currency.
                args: ["homeId": homeID, "allCurrencies": true],
                as: [Budget].self
            )
        },
        settlements: { homeID, currency, limit in
            ConvexConnection.shared.subscribe(
                to: "finance:listSettlements",
                args: settlementArgs(homeID, currency, limit),
                as: [Settlement].self
            )
        },
        olderSettlements: { homeID, currency, last, limit in
            var args = settlementArgs(homeID, currency, limit)
            args["before"] = last.settledAt.milliseconds
            if let created = last.creationTime { args["beforeCreationTime"] = created }
            return try await ConvexConnection.shared.first(
                "finance:listSettlements", args: args, as: [Settlement].self
            )
        },
        search: { homeID, query, currency in
            var args: [String: ConvexEncodable?] = ["homeId": homeID, "query": query]
            if let currency { args["currency"] = currency }
            return try await ConvexConnection.shared.first(
                "finance:search", args: args, as: [Expense].self
            )
        },

        createExpense: { new in
            try await ConvexConnection.shared.mutate(
                "finance:createExpense", args: try expenseArgs(new, homeID: new.homeID)
            )
        },
        createExpenseWithID: { new in
            try await ConvexConnection.shared.mutate(
                "finance:createExpense",
                args: try expenseArgs(new, homeID: new.homeID),
                as: ExpenseID.self
            )
        },
        updateExpense: { id, new in
            var args = try expenseArgs(new, homeID: nil)
            args["id"] = id
            // An edit says what it means by "one payer" and "no lines": the
            // server reads absent as "keep", and null as "clear".
            if new.payers.count < 2 { args.updateValue(nil, forKey: "payers") }
            if new.items.isEmpty { args.updateValue(nil, forKey: "items") }
            try await ConvexConnection.shared.mutate("finance:updateExpense", args: args)
        },
        removeExpense: { id in
            try await ConvexConnection.shared.mutate("finance:removeExpense", args: ["id": id])
        },

        createBill: { new in
            var args = try billArgs(new, editing: false)
            args["homeId"] = new.homeID
            try await ConvexConnection.shared.mutate("finance:createBill", args: args)
        },
        createBillWithID: { new in
            var args = try billArgs(new, editing: false)
            args["homeId"] = new.homeID
            return try await ConvexConnection.shared.mutate(
                "finance:createBill", args: args, as: BillID.self
            )
        },
        updateBill: { id, new in
            var args = try billArgs(new, editing: true)
            args["id"] = id
            try await ConvexConnection.shared.mutate("finance:updateBill", args: args)
        },
        payBill: { id, paidBy, amount, expectedDue in
            var args: [String: ConvexEncodable?] = ["id": id]
            if let paidBy { args["paidBy"] = paidBy }
            if let amount { args["amount"] = amount.convexNumber }
            if let expectedDue { args["expectedDue"] = expectedDue.milliseconds }
            return try await ConvexConnection.shared.mutate(
                "finance:payBill", args: args, as: BillPayment.self
            )
        },
        removeBill: { id in
            try await ConvexConnection.shared.mutate("finance:removeBill", args: ["id": id])
        },

        setBudget: { homeID, category, limit, currency in
            guard limit > 0 else { throw AppError.validation(String(localized: L10n.financeErrorAmount)) }
            try await ConvexConnection.shared.mutate(
                "finance:setBudget",
                args: [
                    "homeId": homeID,
                    "category": category.rawValue,
                    "limit": limit.convexNumber,
                    "currency": currency,
                ]
            )
        },
        removeBudget: { id in
            try await ConvexConnection.shared.mutate("finance:removeBudget", args: ["id": id])
        },

        settle: { payment in
            guard payment.amount > 0 else {
                throw AppError.validation(String(localized: L10n.financeErrorAmount))
            }
            var args: [String: ConvexEncodable?] = [
                "homeId": payment.homeID,
                "fromUser": payment.from,
                "toUser": payment.to,
                "amount": payment.amount.convexNumber,
                "currency": payment.currency,
            ]
            if let note = payment.note, !note.isEmpty { args["note"] = note }
            return try await ConvexConnection.shared.mutate(
                "finance:settle", args: args, as: SettlementID.self
            )
        },
        removeSettlement: { id in
            try await ConvexConnection.shared.mutate("finance:removeSettlement", args: ["id": id])
        },
        confirmSettlement: { id in
            try await ConvexConnection.shared.mutate("finance:confirmSettlement", args: ["id": id])
        },
        nudge: { homeID, toUser, currency in
            try await ConvexConnection.shared.mutate(
                "finance:nudge",
                args: ["homeId": homeID, "toUserId": toUser, "currency": currency],
                as: NudgeOutcome.self
            )
        }
    )

    public static let testValue = FinanceClient()
}

// MARK: - Argument building

/// The month the query is being asked about, plus the offset it has to be read
/// in.
///
/// The server has no timezone. Without `tzOffsetMinutes` the month boundaries
/// would be UTC's, and a household in UTC+13 would find the first evening of
/// every month filed under the previous one.
private func monthArgs(_ homeID: HomeID, _ month: CalendarMonth) -> [String: ConvexEncodable?] {
    [
        "homeId": homeID,
        // `.convexNumber`, not a bare `Int`: convex-swift encodes an `Int` as
        // int64 and `v.number()` is float64, which the validator rejects
        // outright — the whole request, not just the field.
        "year": month.year.convexNumber,
        "month": month.month.convexNumber,
        "tzOffsetMinutes": (TimeZone.current.secondsFromGMT() / 60).convexNumber,
    ]
}

/// Shapes an expense for the wire.
///
/// Only the fields the chosen split mode actually uses are sent. An exact split
/// carrying leftover equal-split participants would have the server resolve the
/// wrong one of the two, and the amounts a person typed would silently not be
/// the amounts stored.
private func expenseArgs(
    _ new: NewExpense,
    homeID: HomeID?
) throws -> [String: ConvexEncodable?] {
    let title = new.title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else {
        throw AppError.validation(String(localized: L10n.financeErrorTitle))
    }
    guard new.amount > 0 else {
        throw AppError.validation(String(localized: L10n.financeErrorAmount))
    }

    var args: [String: ConvexEncodable?] = [
        "title": title,
        "amount": new.amount.convexNumber,
        "currency": new.currency,
        "category": new.category.rawValue,
        "paidBy": new.paidBy,
        "spentAt": new.spentAt.convexMillis,
        "mode": new.presence == nil ? new.mode.rawValue : "presence",
        // Always sent: the server reads it for an equal split and uses it as
        // the membership check for the others.
        "participants": new.participants.map { $0 as ConvexEncodable? },
    ]
    if let homeID { args["homeId"] = homeID }
    // Only on the way in. An edit that did not come from an event must not
    // silently unlink one that did — `finance:updateExpense` reads an absent
    // `eventId` as "leave it alone" and an explicit null as "unlink", and this
    // composer has no control that means the latter.
    if let eventID = new.eventID { args["eventId"] = eventID }
    // The same, for money spent fixing something.
    if let issueID = new.issueID { args["issueId"] = issueID }

    // Several payers: `paidBy` stays the largest, for builds that only know one.
    if new.payers.count > 1 {
        guard new.payers.reduce(0, { $0 + $1.amount }) == new.amount else {
            throw AppError.validation(String(localized: L10n.mpPayersMismatch))
        }
        args["payers"] = new.payers.map {
            PayerArgs(userId: $0.userID, amount: $0.amount.convexNumber) as ConvexEncodable?
        }
    }
    let lines = new.items.filter { !$0.name.isEmpty || $0.amount != 0 }
    if !lines.isEmpty {
        args["items"] = lines.map {
            ItemArgs(name: $0.name, amount: $0.amount.convexNumber, assignedTo: $0.assignedTo.isEmpty ? nil : $0.assignedTo)
                as ConvexEncodable?
        }
    }
    if !new.receipts.isEmpty {
        args["receipts"] = new.receipts.map { $0.full as ConvexEncodable? }
        args["receiptThumbs"] = new.receipts.map { $0.thumbnail as ConvexEncodable? }
    }
    if let presence = new.presence {
        args["presence"] = PresenceArgs(from: presence.from, to: presence.to)
    }
    if let presetID = new.presetID { args["presetId"] = presetID }
    if homeID != nil, !new.tripItemIDs.isEmpty {
        args["fromShoppingTrip"] = TripArgs(itemIds: new.tripItemIDs)
    }

    switch new.mode {
    case .equal:
        guard !new.participants.isEmpty else {
            throw AppError.validation(String(localized: L10n.financeErrorParticipants))
        }
    case .shares:
        let weights = new.weights.filter { $0.weight > 0 }
        guard !weights.isEmpty else {
            throw AppError.validation(String(localized: L10n.financeErrorShares))
        }
        args["weights"] = weights.map {
            ExpenseWeightArgs(userId: $0.userID, weight: $0.weight) as ConvexEncodable?
        }
    case .exact where lines.contains(where: { !$0.assignedTo.isEmpty }):
        // The assigned lines decide the split; sending the amounts they
        // resolved to would be a second opinion the server has to ignore.
        break
    case .exact:
        let exact = new.exact.filter { $0.amount > 0 }
        let sum = exact.reduce(0) { $0 + $1.amount }
        guard sum == new.amount else {
            throw AppError.validation(String(
                localized: L10n.financeErrorExactMismatch(
                    Money.text(sum, currency: new.currency),
                    Money.text(new.amount, currency: new.currency)
                )
            ))
        }
        args["exact"] = exact.map {
            ExpenseShareArgs(userId: $0.userID, amount: $0.amount.convexNumber) as ConvexEncodable?
        }
    }

    if let note = new.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
        args["note"] = note
    }
    return args
}

private func settlementArgs(
    _ homeID: HomeID,
    _ currency: String?,
    _ limit: Int
) -> [String: ConvexEncodable?] {
    var args: [String: ConvexEncodable?] = ["homeId": homeID, "limit": limit.convexNumber]
    if let currency { args["currency"] = currency }
    return args
}

private func billArgs(_ new: NewBill, editing: Bool) throws -> [String: ConvexEncodable?] {
    let title = new.title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else {
        throw AppError.validation(String(localized: L10n.financeErrorTitle))
    }
    guard new.amount > 0 else {
        throw AppError.validation(String(localized: L10n.financeErrorAmount))
    }
    var args: [String: ConvexEncodable?] = [
        "title": title,
        "amount": new.amount.convexNumber,
        "currency": new.currency,
        "category": new.category.rawValue,
        "cycle": new.cycle.rawValue,
        "dueDate": new.dueDate.convexMillis,
        "autoSplit": new.autoSplit,
        // Always sent, so clearing every reminder actually clears them rather
        // than leaving the previous set standing.
        "reminders": new.reminders
            .sorted(by: >)
            .prefix(Bill.maxReminders)
            .map { $0.convexNumber as ConvexEncodable? },
    ]
    if let responsible = new.responsible { args["responsible"] = responsible }
    // The phone's own zone, so a bill due at local midnight is rolled on the
    // house's calendar and not on the UTC one.
    args["timeZone"] = TimeZone.current.identifier
    // Only said when on, or when an edit turns it off: an older server never
    // sees the field, and a bill that never had it needs nothing.
    if new.splitByAway || editing { args["splitByAway"] = new.splitByAway }
    if let anchorDay = new.anchorDay { args["anchorDay"] = anchorDay.convexNumber }
    switch new.splitMode {
    case .equal:
        args["splitMode"] = BillSplitMode.equal.rawValue
        args["participants"] = new.participants.map { $0 as ConvexEncodable? }
    case .shares:
        args["splitMode"] = BillSplitMode.shares.rawValue
        args["weights"] = new.weights.filter { $0.weight > 0 }.map {
            ExpenseWeightArgs(userId: $0.userID, weight: $0.weight) as ConvexEncodable?
        }
    case nil:
        // An edit that goes back to "everyone, equally" says so with a null;
        // a new bill just leaves it out.
        if editing { args.updateValue(nil, forKey: "splitMode") }
    }
    return args
}

/// The wire shape of one weighted share.
///
/// A dedicated `Encodable` rather than the model type: `ExpenseWeight` codes
/// its key as `user_id`, which is right for a *document* field, and mutation
/// arguments are camelCase. Convex validates strictly and rejects the whole
/// request on a name mismatch.
private struct ExpenseWeightArgs: Encodable, ConvexEncodable {
    let userId: UserID
    let weight: Double
}

private struct PayerArgs: Encodable, ConvexEncodable {
    let userId: UserID
    let amount: Double
}

private struct ItemArgs: Encodable, ConvexEncodable {
    let name: String
    let amount: Double
    let assignedTo: [UserID]?
}

private struct PresenceArgs: Encodable, ConvexEncodable {
    let from: String
    let to: String
}

private struct TripArgs: Encodable, ConvexEncodable {
    let itemIds: [ShoppingItemID]
}

private struct ExpenseShareArgs: Encodable, ConvexEncodable {
    let userId: UserID
    let amount: Double
}

extension DependencyValues {
    public var finance: FinanceClient {
        get { self[FinanceClient.self] }
        set { self[FinanceClient.self] = newValue }
    }
}
