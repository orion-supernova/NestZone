import Foundation

// The household's money.
//
// Three shapes, deliberately kept apart:
//
//   `Expense`    — money that left the house, and who it left on behalf of
//   `Settlement` — money moved *between* members to square up. Never a spend,
//                  so it must never reach a category total or a budget
//   `Bill`       — a schedule, not a spend. Paying one writes an `Expense`
//
// Everything is in **minor units** — whole cents, kuruş, pence — as `Int`.
// Splitting is why: a three-way division of 10.00 has to come out as
// 3.34 + 3.33 + 3.33, and in `Double` euros it does not. The server owns that
// arithmetic (see `convex/finance.ts`); this side only ever displays it.

// MARK: - Money

/// Formatting and parsing for amounts held as whole minor units.
///
/// Not a wrapper type: an amount and its currency arrive as two fields on the
/// wire, arithmetic happens on the server, and a `Money` struct would only add
/// a box around an `Int` that every call site would immediately unwrap.
public enum Money {

    /// Currencies with no subunit at all. A yen amount of `1200` is ¥1,200, not
    /// ¥12.00, and dividing it by 100 would quietly make the household a
    /// hundred times poorer.
    ///
    /// Foundation exposes no public "minor units for this code" lookup, so this
    /// is the short list that actually turns up. Anything unknown gets two
    /// digits, which is right for all but a handful of currencies.
    private static let zeroDecimal: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
        "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF",
    ]

    /// Currencies with three subunit digits rather than two.
    private static let threeDecimal: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]

    public static func fractionDigits(for currency: String) -> Int {
        let code = currency.uppercased()
        if zeroDecimal.contains(code) { return 0 }
        if threeDecimal.contains(code) { return 3 }
        return 2
    }

    /// The scale factor between the stored integer and the displayed amount.
    public static func scale(for currency: String) -> Decimal {
        Decimal(sign: .plus, exponent: fractionDigits(for: currency), significand: 1)
    }

    /// The displayable amount — `1234` in EUR becomes `12.34`.
    public static func decimal(_ minorUnits: Int, currency: String) -> Decimal {
        Decimal(minorUnits) / scale(for: currency)
    }

    /// The largest amount this app will carry, in minor units.
    ///
    /// Not an arbitrary tidiness limit. Amounts cross the wire as `v.number()`,
    /// which is float64 and exact only to 2^53, and the server does integer
    /// arithmetic on them — splitting, summing balances, totalling a month. A
    /// value past that stops adding up silently, which is the worst way for a
    /// ledger to fail. This sits three orders of magnitude below the limit and
    /// is still ten billion in any major unit.
    public static let maximumMinorUnits = 1_000_000_000_000

    /// How many characters an amount field will accept, which is what actually
    /// stops somebody reaching the cap. Room for the largest allowed amount
    /// plus its separator and subunits.
    public static let maximumInputLength = 15

    /// The other direction, rounded to the nearest whole minor unit and clamped
    /// to what the wire can carry.
    ///
    /// `NSDecimalRound` rather than `Int(truncating:)`: a typed 12.34 can land
    /// as 12.339999… once it has been through a text field, and truncation
    /// turns that into 1233 — an expense a cent short of what the person typed,
    /// every time, in one direction.
    ///
    /// The clamp is not decoration either: `NSDecimalNumber.intValue` on a
    /// value past `Int.max` returns nonsense rather than failing, so a pasted
    /// seventy-digit number would otherwise become an arbitrary amount.
    public static func minorUnits(_ amount: Decimal, currency: String) -> Int {
        var raw = amount * scale(for: currency)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        if rounded <= 0 { return 0 }
        if rounded >= Decimal(maximumMinorUnits) { return maximumMinorUnits }
        return NSDecimalNumber(decimal: rounded).intValue
    }

    /// The full form: `€12.34`.
    public static func text(_ minorUnits: Int, currency: String) -> String {
        decimal(minorUnits, currency: currency)
            .formatted(.currency(code: currency).locale(L10n.locale))
    }

    /// The same amount with the subunits dropped — `€12`.
    ///
    /// For the places where the cents are noise rather than information: a
    /// six-month bar chart's axis, a category legend, a tile on the Hub. Never
    /// for a row in the ledger, where the exact figure is the whole point.
    public static func compactText(_ minorUnits: Int, currency: String) -> String {
        decimal(minorUnits, currency: currency)
            .formatted(
                .currency(code: currency)
                    .locale(L10n.locale)
                    .precision(.fractionLength(0))
            )
    }

    /// Reads what somebody actually typed into an amount field.
    ///
    /// Deliberately forgiving. The field is a `decimalPad`, so the separator a
    /// person gets depends on their locale — and a shared household can have
    /// two locales on two phones. Everything but digits and separators is
    /// dropped, and the **last** separator is taken as the decimal point, which
    /// reads "1.234,56" and "1,234.56" identically. Grouping separators are not
    /// typed on a number pad, so there is nothing ambiguous left to lose.
    ///
    /// Anything unreadable comes back as zero rather than throwing: the save
    /// button is already disabled at zero, which is a better answer than an
    /// error message about a field somebody is still halfway through.
    public static func parse(_ text: String, currency: String) -> Int {
        let kept = text.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard !kept.isEmpty else { return 0 }

        var normalised = kept
        if let separator = kept.lastIndex(where: { $0 == "." || $0 == "," }) {
            let whole = kept[..<separator].filter(\.isNumber)
            let fraction = kept[kept.index(after: separator)...].filter(\.isNumber)
            normalised = "\(whole).\(fraction)"
        }
        guard let value = Decimal(string: normalised, locale: Locale(identifier: "en_US_POSIX")) else {
            return 0
        }
        return minorUnits(value, currency: currency)
    }

    /// The plain form for an editable field: no symbol, no grouping, and the
    /// locale's own decimal separator so the keyboard and the text agree.
    public static func editableText(_ minorUnits: Int, currency: String) -> String {
        guard minorUnits != 0 else { return "" }
        return decimal(minorUnits, currency: currency).formatted(
            .number
                .locale(L10n.locale)
                .grouping(.never)
                .precision(.fractionLength(0...fractionDigits(for: currency)))
        )
    }

    /// What a household writes its money in, when nothing has been written yet.
    public static var deviceDefault: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    /// The codes a picker should offer, in the order somebody would look for
    /// them: what this household already uses, then this device's own, then
    /// everything else alphabetically.
    ///
    /// `commonISOCurrencyCodes` rather than the full ISO list — the full one
    /// includes funds and metals, and nobody splits a dinner in palladium.
    public static func pickerCodes(used: [String]) -> [String] {
        var seen = Set<String>()
        var codes: [String] = []
        for code in used + [deviceDefault] where seen.insert(code).inserted {
            codes.append(code)
        }
        for code in Locale.commonISOCurrencyCodes.sorted() where seen.insert(code).inserted {
            codes.append(code)
        }
        return codes
    }

    /// A currency's name in the reader's language, for a picker row that has to
    /// distinguish "SEK" from "SGD" at a glance.
    public static func name(for currency: String) -> String {
        L10n.locale.localizedString(forCurrencyCode: currency) ?? currency
    }

    /// A currency's symbol, for a picker row that can show one. `nil` when the
    /// locale has nothing better than the code itself — "TRY · TRY" is a column
    /// of noise, and the caller drops it rather than printing it twice.
    public static func symbol(for currency: String) -> String? {
        // `Locale.currencySymbol` is about the *locale's own* currency, so the
        // symbol for an arbitrary code has to come from a formatter pinned to
        // it. Cheap enough for a list this size.
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = L10n.locale
        formatter.currencyCode = currency
        guard let candidate = formatter.currencySymbol, !candidate.isEmpty else { return nil }
        return candidate
    }
}

// MARK: - Category

/// Where a household's money goes.
///
/// Shared by expenses, bills and budgets — a budget that could name a category
/// no expense can carry would silently never fill. Presentation (colour,
/// symbol, title) lives in `Design`, the same way a contribution slice's colour
/// does.
public enum SpendCategory: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case groceries, utilities, rent, household, dining
    case transport, health, entertainment, subscriptions, other

    public var id: String { rawValue }
}

/// How an expense was divided.
public enum SplitMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    /// Straight down the middle, between whoever was picked.
    case equal
    /// Weighted — two shares for the couple, one for the lodger.
    case shares
    /// Typed amounts that have to add up to the total.
    case exact

    public var id: String { rawValue }
}

/// How often a bill comes round.
public enum BillCycle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case once, weekly, biweekly, monthly, quarterly, yearly

    public var id: String { rawValue }

    /// What this cycle costs per month, for the "committed each month" figure.
    /// A one-off commits nothing: it is a single date, not a standing cost.
    public func monthlyEquivalent(of amount: Int) -> Int {
        switch self {
        case .once: 0
        case .weekly: Int((Double(amount) * 52 / 12).rounded())
        case .biweekly: Int((Double(amount) * 26 / 12).rounded())
        case .monthly: amount
        case .quarterly: Int((Double(amount) / 3).rounded())
        case .yearly: Int((Double(amount) / 12).rounded())
        }
    }
}

// MARK: - Expense

public struct ExpenseSplit: Codable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    /// This person's share, in minor units.
    public var amount: Int

    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case amount
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        amount = c.decodeNumber(forKey: .amount)
    }

    public init(userID: UserID, amount: Int) {
        self.userID = userID
        self.amount = amount
    }
}

/// What a split was *authored* as, so reopening the editor shows the two shares
/// somebody typed rather than the amounts those resolved to.
public struct ExpenseWeight: Codable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    public var weight: Double

    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case weight
    }

    public init(userID: UserID, weight: Double) {
        self.userID = userID
        self.weight = weight
    }
}

public struct Expense: Codable, Identifiable, Hashable, Sendable {
    public let id: ExpenseID
    public var title: String
    /// Total, in minor units.
    public var amount: Int
    public var currency: String
    public var category: SpendCategory
    /// Who actually put the money down.
    public var paidBy: UserID
    /// The resolved shares. Sums to `amount` exactly — the server sees to that.
    public var splits: [ExpenseSplit]
    public var splitMode: SplitMode
    public var weights: [ExpenseWeight]?
    public var note: String?
    /// When the money was spent, which is not always when it was entered.
    public var spentAt: Timestamp
    /// Set when this expense was logged by paying a recurring bill.
    public var billID: BillID?
    /// Set when the money was spent *on* something in the calendar — the
    /// caterer for Saturday's party, the tickets for the gig. A link, not an
    /// owner: deleting the event clears this and leaves the expense alone,
    /// because the money still moved.
    public var eventID: EventID?
    /// What that event is called, read through by `finance:listExpenses` on the
    /// way out. Not stored on the expense: the ledger reads its rows anyway, so
    /// one lookup per distinct event buys the label without a copy that goes
    /// stale when the party is renamed. `nil` when the event has since been
    /// deleted — the money still moved, so the row stays and only its label
    /// goes.
    public var eventTitle: String?
    /// Set when the money was spent *fixing* something — the plumber, the part,
    /// the replacement kettle. The same shape of link as `eventID` above and it
    /// keeps the same promise: closing the problem never touches the ledger,
    /// because the money moved whatever the household later decided.
    public var issueID: IssueID?
    /// What that problem is called, read through by `finance:listExpenses` the
    /// same way `eventTitle` is — so a plumber's invoice is a line the ledger
    /// can explain rather than one nobody remembers.
    public var issueTitle: String?
    public var createdBy: UserID?
    public var created: Timestamp?
    public var updated: Timestamp?
    /// Several people paid: each part, summing to `amount`. Empty when
    /// `paidBy` put it all down.
    public var payers: [ExpensePayer] = []
    /// The receipt's lines, when it was itemized.
    public var items: [ExpenseItem] = []
    /// A small copy of the first receipt photo, for the ledger row.
    public var receiptThumbURL: String?
    /// Documents on an expense with no receipt photo, counted by the server.
    public var fileCount = 0
    public var commentCount: Int = 0

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title, amount, currency, category, splits, note, payers, items
        case receiptThumbURL = "receipt_thumb_url"
        case fileCount = "file_count"
        case commentCount = "comment_count"
        case paidBy = "paid_by"
        case splitMode = "split_mode"
        case weights
        case spentAt = "spent_at"
        case billID = "bill_id"
        case eventID = "event_id"
        case eventTitle = "event_title"
        case issueID = "issue_id"
        case issueTitle = "issue_title"
        case createdBy = "created_by"
        case created, updated
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(ExpenseID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        amount = c.decodeNumber(forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        paidBy = try c.decode(UserID.self, forKey: .paidBy)
        splits = try c.decodeIfPresent([ExpenseSplit].self, forKey: .splits) ?? []
        splitMode = c.decodeLenient(SplitMode.self, forKey: .splitMode, default: .equal)
        weights = try c.decodeIfPresent([ExpenseWeight].self, forKey: .weights)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        spentAt = try c.decodeIfPresent(Timestamp.self, forKey: .spentAt)
            ?? Timestamp(milliseconds: 0)
        billID = try c.decodeIfPresent(BillID.self, forKey: .billID)
        eventID = try c.decodeIfPresent(EventID.self, forKey: .eventID)
        eventTitle = try c.decodeIfPresent(String.self, forKey: .eventTitle)
        issueID = try c.decodeIfPresent(IssueID.self, forKey: .issueID)
        issueTitle = try c.decodeIfPresent(String.self, forKey: .issueTitle)
        createdBy = try c.decodeIfPresent(UserID.self, forKey: .createdBy)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        updated = try c.decodeIfPresent(Timestamp.self, forKey: .updated)
        // Wave 2's fields: each optional, and one that cannot be read degrades
        // to "none" rather than blanking the whole ledger.
        payers = (try? c.decodeIfPresent([ExpensePayer].self, forKey: .payers)) ?? []
        items = (try? c.decodeIfPresent([ExpenseItem].self, forKey: .items)) ?? []
        receiptThumbURL = try? c.decodeIfPresent(String.self, forKey: .receiptThumbURL)
        fileCount = c.decodeNumber(forKey: .fileCount)
        commentCount = c.decodeNumber(forKey: .commentCount)
    }

    public init(
        id: ExpenseID,
        title: String,
        amount: Int,
        currency: String = "EUR",
        category: SpendCategory = .other,
        paidBy: UserID,
        splits: [ExpenseSplit] = [],
        splitMode: SplitMode = .equal,
        weights: [ExpenseWeight]? = nil,
        note: String? = nil,
        spentAt: Timestamp = Timestamp(Date()),
        billID: BillID? = nil,
        eventID: EventID? = nil,
        eventTitle: String? = nil,
        issueID: IssueID? = nil,
        issueTitle: String? = nil,
        createdBy: UserID? = nil,
        created: Timestamp? = nil,
        updated: Timestamp? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.currency = currency
        self.category = category
        self.paidBy = paidBy
        self.splits = splits
        self.splitMode = splitMode
        self.weights = weights
        self.note = note
        self.spentAt = spentAt
        self.billID = billID
        self.eventID = eventID
        self.eventTitle = eventTitle
        self.issueID = issueID
        self.issueTitle = issueTitle
        self.createdBy = createdBy
        self.created = created
        self.updated = updated
    }
}

extension Expense {
    /// What one person carries of this expense.
    public func share(of userID: UserID) -> Int {
        splits.first { $0.userID == userID }?.amount ?? 0
    }

    /// Whether somebody is on the hook for any of it.
    public func involves(_ userID: UserID) -> Bool {
        paidBy == userID || splits.contains { $0.userID == userID && $0.amount != 0 }
    }

    /// The effect on one person's balance: positive if the house owes them for
    /// this, negative if they owe the house.
    public func impact(on userID: UserID) -> Int {
        (paidBy == userID ? amount : 0) - share(of: userID)
    }

    /// Came from paying a recurring bill rather than being typed by hand.
    public var isFromBill: Bool { billID != nil }

    /// Spent on something in the calendar.
    public var isForEvent: Bool { eventID != nil }

    /// Whether this expense was spent fixing something.
    public var isForIssue: Bool { issueID != nil }
}

// MARK: - Settlement

/// A payment between two members, squaring up what the expenses say they owe.
public struct Settlement: Codable, Identifiable, Hashable, Sendable {
    public let id: SettlementID
    public var fromUser: UserID
    public var toUser: UserID
    public var amount: Int
    public var currency: String
    public var note: String?
    public var settledAt: Timestamp
    public var created: Timestamp?
    /// Who typed it in. Whoever was paid, whoever paid or whoever recorded
    /// it may take it back.
    public var createdBy: UserID?
    /// The receiver's "got it". A record, not a gate: the balances moved when
    /// the payment was recorded.
    public var confirmedAt: Timestamp?
    public var confirmedBy: UserID?
    /// The row's own creation time, which the history pages back on together
    /// with `settledAt` so payments recorded in the same instant are never
    /// skipped.
    public var creationTime: Double?

    /// Whether the other side has answered. A payment older than thirty days
    /// with no answer counts as confirmed: nobody is waiting on it any more,
    /// and rows from before confirming existed have none.
    public var isConfirmed: Bool {
        confirmedAt != nil || settledAt.date < Date().addingTimeInterval(-30 * 86_400)
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case fromUser = "from_user"
        case toUser = "to_user"
        case amount, currency, note
        case settledAt = "settled_at"
        case created
        case createdBy = "created_by"
        case confirmedAt = "confirmed_at"
        case confirmedBy = "confirmed_by"
        case creationTime = "_creationTime"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(SettlementID.self, forKey: .id)
        fromUser = try c.decode(UserID.self, forKey: .fromUser)
        toUser = try c.decode(UserID.self, forKey: .toUser)
        amount = c.decodeNumber(forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        note = try c.decodeIfPresent(String.self, forKey: .note)
        settledAt = try c.decodeIfPresent(Timestamp.self, forKey: .settledAt)
            ?? Timestamp(milliseconds: 0)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        createdBy = try c.decodeIfPresent(UserID.self, forKey: .createdBy)
        confirmedAt = try c.decodeIfPresent(Timestamp.self, forKey: .confirmedAt)
        confirmedBy = try c.decodeIfPresent(UserID.self, forKey: .confirmedBy)
        creationTime = try? c.decodeIfPresent(Double.self, forKey: .creationTime)
    }

    public init(
        id: SettlementID,
        fromUser: UserID,
        toUser: UserID,
        amount: Int,
        currency: String = "EUR",
        note: String? = nil,
        settledAt: Timestamp = Timestamp(Date()),
        created: Timestamp? = nil,
        createdBy: UserID? = nil,
        confirmedAt: Timestamp? = nil,
        confirmedBy: UserID? = nil
    ) {
        self.createdBy = createdBy
        self.confirmedAt = confirmedAt
        self.confirmedBy = confirmedBy
        self.id = id
        self.fromUser = fromUser
        self.toUser = toUser
        self.amount = amount
        self.currency = currency
        self.note = note
        self.settledAt = settledAt
        self.created = created
    }
}

// MARK: - Bill

/// How a bill's payment is shared when it is not the whole house, equally.
public enum BillSplitMode: String, Codable, Hashable, Sendable {
    case equal, shares
}

public struct Bill: Codable, Identifiable, Hashable, Sendable {
    public let id: BillID
    public var title: String
    public var amount: Int
    public var currency: String
    public var category: SpendCategory
    public var cycle: BillCycle
    /// Next payment due.
    public var dueDate: Timestamp
    /// Whose job it is to actually pay it.
    public var responsible: UserID?
    /// Whether paying it splits equally across the household.
    public var autoSplit: Bool
    public var isArchived: Bool
    /// Whole days before `dueDate` to nudge the household, e.g. `[3, 1, 0]`.
    /// At most three — a bill that pings four times is a bill people mute.
    public var reminders: [Int]
    public var lastPaidAt: Timestamp?
    /// The day of the month it belongs to, for a monthly, quarterly or yearly
    /// bill. Absent on bills from before the server kept one.
    public var anchorDay: Int?
    /// Who shares a payment, when it is not "everyone, equally".
    public var splitMode: BillSplitMode?
    public var splitParticipants: [UserID]
    public var splitWeights: [ExpenseWeight]
    /// Each payment is split by who was home in the cycle it covers (Plus).
    public var splitByAway = false
    /// How many documents it carries (the invoice, the contract). Absent from
    /// a server that predates them.
    public var fileCount = 0
    public var created: Timestamp?
    public var updated: Timestamp?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case splitByAway = "split_by_away"
        case fileCount = "file_count"
        case title, amount, currency, category, cycle, responsible, reminders
        case anchorDay = "anchor_day"
        case splitMode = "split_mode"
        case splitParticipants = "split_participants"
        case splitWeights = "split_weights"
        case dueDate = "due_date"
        case autoSplit = "auto_split"
        case isArchived = "is_archived"
        case lastPaidAt = "last_paid_at"
        case created, updated
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(BillID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        amount = c.decodeNumber(forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        cycle = c.decodeLenient(BillCycle.self, forKey: .cycle, default: .monthly)
        dueDate = try c.decodeIfPresent(Timestamp.self, forKey: .dueDate)
            ?? Timestamp(milliseconds: 0)
        responsible = try c.decodeIfPresent(UserID.self, forKey: .responsible)
        autoSplit = try c.decodeIfPresent(Bool.self, forKey: .autoSplit) ?? true
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        // `v.number()` is float64, so the day offsets arrive as doubles.
        reminders = ((try? c.decodeIfPresent([Double].self, forKey: .reminders)) ?? [])?
            .map { Int($0.rounded()) } ?? []
        lastPaidAt = try c.decodeIfPresent(Timestamp.self, forKey: .lastPaidAt)
        anchorDay = c.decodeNumberIfPresent(forKey: .anchorDay)
        splitMode = c.decodeLenientIfPresent(BillSplitMode.self, forKey: .splitMode)
        splitParticipants = (try? c.decodeIfPresent([UserID].self, forKey: .splitParticipants)) ?? []
        splitWeights = (try? c.decodeIfPresent([ExpenseWeight].self, forKey: .splitWeights)) ?? []
        splitByAway = (try? c.decodeIfPresent(Bool.self, forKey: .splitByAway)) ?? false
        fileCount = c.decodeNumber(forKey: .fileCount)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        updated = try c.decodeIfPresent(Timestamp.self, forKey: .updated)
    }

    public init(
        id: BillID,
        title: String,
        amount: Int,
        currency: String = "EUR",
        category: SpendCategory = .utilities,
        cycle: BillCycle = .monthly,
        dueDate: Timestamp = Timestamp(Date()),
        responsible: UserID? = nil,
        autoSplit: Bool = true,
        isArchived: Bool = false,
        reminders: [Int] = [],
        lastPaidAt: Timestamp? = nil,
        anchorDay: Int? = nil,
        splitMode: BillSplitMode? = nil,
        splitParticipants: [UserID] = [],
        splitWeights: [ExpenseWeight] = [],
        created: Timestamp? = nil,
        updated: Timestamp? = nil
    ) {
        self.anchorDay = anchorDay
        self.splitMode = splitMode
        self.splitParticipants = splitParticipants
        self.splitWeights = splitWeights
        self.id = id
        self.title = title
        self.amount = amount
        self.currency = currency
        self.category = category
        self.cycle = cycle
        self.dueDate = dueDate
        self.responsible = responsible
        self.autoSplit = autoSplit
        self.isArchived = isArchived
        self.reminders = reminders
        self.lastPaidAt = lastPaidAt
        self.created = created
        self.updated = updated
    }
}

extension Bill {
    /// The offsets a reminder may be set to, furthest out first. Not a free
    /// number field: "remind me 11 days before" is a setting nobody wants, and
    /// every extra option is one more thing to read past.
    public static let reminderChoices = [7, 3, 2, 1, 0]

    /// A bill that pings four times is a bill people mute.
    public static let maxReminders = 3

    /// How urgent this bill is right now.
    ///
    /// Measured in whole days rather than in hours, because that is the unit
    /// the copy uses: a bill due in nine hours is "due today", and a countdown
    /// that flips to "overdue" at midnight is telling the truth.
    public enum Urgency: Int, Comparable, Hashable, Sendable {
        case overdue, dueToday, dueSoon, upcoming

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Days from `now` until it is due; negative once it is late.
    public func daysUntilDue(now: Date = Date()) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let due = calendar.startOfDay(for: dueDate.date)
        return calendar.dateComponents([.day], from: today, to: due).day ?? 0
    }

    /// Anything landing inside this many days reads as "due soon".
    public static let dueSoonWindow = 7

    public func urgency(now: Date = Date()) -> Urgency {
        let days = daysUntilDue(now: now)
        if days < 0 { return .overdue }
        if days == 0 { return .dueToday }
        if days <= Self.dueSoonWindow { return .dueSoon }
        return .upcoming
    }

    /// What this bill commits the household to every month.
    public var monthlyCost: Int { cycle.monthlyEquivalent(of: amount) }
}

// MARK: - Budget

public struct Budget: Codable, Identifiable, Hashable, Sendable {
    public let id: BudgetID
    public var category: SpendCategory
    /// Monthly ceiling, in minor units.
    public var limit: Int
    public var currency: String

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case category, limit, currency
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(BudgetID.self, forKey: .id)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        limit = c.decodeNumber(forKey: .limit)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
    }

    public init(id: BudgetID, category: SpendCategory, limit: Int, currency: String = "EUR") {
        self.id = id
        self.category = category
        self.limit = limit
        self.currency = currency
    }
}

// MARK: - Summary

/// Everything the Finance screen draws, computed server-side in one pass.
///
/// Balances are all-time and the spend figures are month-scoped, and that
/// asymmetry is the point: what you owe somebody does not reset in January, but
/// what the household spent very much does.
public struct FinanceSummary: Codable, Hashable, Sendable {
    public var year: Int
    public var month: Int
    /// What the household actually writes its money in, taken from the ledger
    /// rather than from this device's locale — so two members on two phones
    /// read the same number the same way. `nil` until anything has been logged.
    public var currency: String?
    /// Every currency the household actually writes in, most-used first. The
    /// screen offers these and nothing else — a picker of 150 ISO codes is a
    /// worse answer than the three a household really uses.
    public var currencies: [String]
    public var monthTotal: Int
    public var previousMonthTotal: Int
    public var expenseCount: Int
    public var members: [MemberFinance]
    /// The fewest payments that would clear every balance.
    public var transfers: [Transfer]
    public var series: [SpendPoint]
    public var categories: [CategoryTotal]
    public var budgets: [BudgetProgress]
    /// Every budget with its spend, keyed by `budgetID`: one row per category
    /// *and currency*. Empty from a server that predates it, which is why
    /// `budgets` stays.
    public var budgetsAll: [BudgetProgress]
    /// What the calendar is costing: one row per event that has been budgeted
    /// or spent on, in this screen's currency.
    ///
    /// Not month-scoped, unlike everything above it. An expense for an event is
    /// dated to the event, so a deposit paid in March for an April party falls
    /// in neither month somebody would think to look in. What a party cost is a
    /// total over the party, not over whichever month the scrubber is on.
    public var events: [EventSpend]
    /// What the house's problems are costing, on the same terms as `events`:
    /// the estimate lives on the problem's own document, the money spent is
    /// ordinary ledger rows carrying an `issue_id`, and neither reached this
    /// screen before. Not month-scoped, for the same reason — a repair is a
    /// thing with a beginning and an end, and the deposit paid to the plumber
    /// in March and the balance paid in May are one repair, not two months.
    public var repairs: [RepairSpend]

    enum CodingKeys: String, CodingKey {
        case year, month, currency, currencies, monthTotal, previousMonthTotal, expenseCount
        case members, transfers, series, categories, budgets, budgetsAll, events, repairs
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = c.decodeNumber(forKey: .year)
        month = c.decodeNumber(forKey: .month)
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        currencies = try c.decodeIfPresent([String].self, forKey: .currencies) ?? []
        monthTotal = c.decodeNumber(forKey: .monthTotal)
        previousMonthTotal = c.decodeNumber(forKey: .previousMonthTotal)
        expenseCount = c.decodeNumber(forKey: .expenseCount)
        members = try c.decodeIfPresent([MemberFinance].self, forKey: .members) ?? []
        transfers = try c.decodeIfPresent([Transfer].self, forKey: .transfers) ?? []
        series = try c.decodeIfPresent([SpendPoint].self, forKey: .series) ?? []
        categories = try c.decodeIfPresent([CategoryTotal].self, forKey: .categories) ?? []
        budgets = try c.decodeIfPresent([BudgetProgress].self, forKey: .budgets) ?? []
        budgetsAll = (try? c.decodeIfPresent([BudgetProgress].self, forKey: .budgetsAll)) ?? []
        events = (try? c.decodeIfPresent([EventSpend].self, forKey: .events)) ?? []
        repairs = (try? c.decodeIfPresent([RepairSpend].self, forKey: .repairs)) ?? []
    }

    public init(
        year: Int = 0,
        month: Int = 0,
        currency: String? = nil,
        currencies: [String] = [],
        monthTotal: Int = 0,
        previousMonthTotal: Int = 0,
        expenseCount: Int = 0,
        members: [MemberFinance] = [],
        transfers: [Transfer] = [],
        series: [SpendPoint] = [],
        categories: [CategoryTotal] = [],
        budgets: [BudgetProgress] = [],
        budgetsAll: [BudgetProgress] = [],
        events: [EventSpend] = [],
        repairs: [RepairSpend] = []
    ) {
        self.year = year
        self.month = month
        self.currency = currency
        self.currencies = currencies
        self.monthTotal = monthTotal
        self.previousMonthTotal = previousMonthTotal
        self.expenseCount = expenseCount
        self.members = members
        self.transfers = transfers
        self.series = series
        self.categories = categories
        self.budgets = budgets
        self.budgetsAll = budgetsAll
        self.events = events
        self.repairs = repairs
    }

    public static let empty = FinanceSummary()
}

/// What one event in the calendar has cost the household.
///
/// The bridge between the two halves of the app that both hold money and never
/// showed each other's: an event keeps its cap on its own document, its spend
/// lives in the ledger as ordinary expenses carrying an `event_id`, and until
/// this row existed neither was visible from Finance.
public struct EventSpend: Codable, Identifiable, Hashable, Sendable {
    public let eventID: EventID
    public var title: String
    public var startsAt: Timestamp
    public var kind: EventKind
    /// The event's own currency, which is the one this row's figures are in.
    public var currency: String
    /// What the household means to spend on it, in minor units. `nil` when no
    /// cap was set — the row is then a total, not a target.
    public var budget: Int?
    /// Minor units, scoped to `currency`.
    public var spent: Int
    /// Every linked expense, whatever currency it was written in. A count, not
    /// a sum, so it is not scoped — the same asymmetry the overdue-bills badge
    /// follows.
    public var expenseCount: Int

    public var id: EventID { eventID }

    enum CodingKeys: String, CodingKey {
        case eventID = "eventId"
        case title, kind, currency, budget, spent, expenseCount
        case startsAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        eventID = try c.decode(EventID.self, forKey: .eventID)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        startsAt = try c.decodeIfPresent(Timestamp.self, forKey: .startsAt)
            ?? Timestamp(milliseconds: 0)
        kind = c.decodeLenient(EventKind.self, forKey: .kind, default: .general)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        budget = c.decodeNumberIfPresent(forKey: .budget)
        spent = c.decodeNumber(forKey: .spent)
        expenseCount = c.decodeNumber(forKey: .expenseCount)
    }

    public init(
        eventID: EventID,
        title: String,
        startsAt: Timestamp = Timestamp(milliseconds: 0),
        kind: EventKind = .general,
        currency: String = "EUR",
        budget: Int? = nil,
        spent: Int = 0,
        expenseCount: Int = 0
    ) {
        self.eventID = eventID
        self.title = title
        self.startsAt = startsAt
        self.kind = kind
        self.currency = currency
        self.budget = budget
        self.spent = spent
        self.expenseCount = expenseCount
    }

    /// How full the budget is, 0...1 and clamped so an overspend fills the ring
    /// rather than overflowing it. `nil` when there is no budget to be a
    /// fraction of.
    public var progress: Double? {
        guard let budget, budget > 0 else { return nil }
        return min(Double(spent) / Double(budget), 1)
    }

    public var remaining: Int? { budget.map { $0 - spent } }

    public var isOverBudget: Bool {
        guard let budget else { return false }
        return spent > budget
    }

    /// The day this event's sheet should open on.
    public var day: CalendarDay { CalendarDay(startsAt.date) }
}

/// What one house problem has cost the household.
///
/// `EventSpend`'s twin, and it exists for the same reason. A problem carries
/// `cost_estimate` on its own document, in its own currency; the money spent
/// fixing it is ordinary ledger rows carrying an `issue_id`. The ledger already
/// labelled those rows with the problem's title, so the money was explainable —
/// what it could not say was whether the boiler had eaten its estimate.
///
/// Kept separate from `EventSpend` rather than made generic over the two: the
/// ids are different types, a party is budgeted while a repair is *estimated*
/// — a guess at what somebody else will charge, not a decision about what the
/// household will spend — and a repair carries its severity, which is the thing
/// that decides whether an overrun matters.
public struct RepairSpend: Codable, Identifiable, Hashable, Sendable {
    public let issueID: IssueID
    public var title: String
    public var severity: IssueSeverity
    public var isOpen: Bool
    /// The problem's own currency, which is the one this row's figures are in.
    public var currency: String
    /// What the household expects it to cost, in minor units. `nil` when nobody
    /// has guessed yet — the row is then a total, not a target.
    public var estimate: Int?
    /// Minor units, scoped to `currency`.
    public var spent: Int
    /// Every linked expense, whatever currency it was written in. A count, not
    /// a sum, so it is not scoped.
    public var expenseCount: Int
    /// Last time anything happened to it, which is what this row sorts on.
    public var lastActivityAt: Timestamp

    public var id: IssueID { issueID }

    enum CodingKeys: String, CodingKey {
        case issueID = "issueId"
        case title, severity, currency, estimate, spent, expenseCount
        case isOpen, lastActivityAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        issueID = try c.decode(IssueID.self, forKey: .issueID)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        severity = c.decodeLenient(IssueSeverity.self, forKey: .severity, default: .minor)
        isOpen = try c.decodeIfPresent(Bool.self, forKey: .isOpen) ?? true
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        estimate = c.decodeNumberIfPresent(forKey: .estimate)
        spent = c.decodeNumber(forKey: .spent)
        expenseCount = c.decodeNumber(forKey: .expenseCount)
        lastActivityAt = try c.decodeIfPresent(Timestamp.self, forKey: .lastActivityAt)
            ?? Timestamp(milliseconds: 0)
    }

    public init(
        issueID: IssueID,
        title: String,
        severity: IssueSeverity = .minor,
        isOpen: Bool = true,
        currency: String = "EUR",
        estimate: Int? = nil,
        spent: Int = 0,
        expenseCount: Int = 0,
        lastActivityAt: Timestamp = Timestamp(milliseconds: 0)
    ) {
        self.issueID = issueID
        self.title = title
        self.severity = severity
        self.isOpen = isOpen
        self.currency = currency
        self.estimate = estimate
        self.spent = spent
        self.expenseCount = expenseCount
        self.lastActivityAt = lastActivityAt
    }

    /// How far into the estimate the repair has gone, 0...1 and clamped so an
    /// overrun fills the ring rather than overflowing it. `nil` when there is
    /// no estimate to be a fraction of.
    public var progress: Double? {
        guard let estimate, estimate > 0 else { return nil }
        return min(Double(spent) / Double(estimate), 1)
    }

    public var remaining: Int? { estimate.map { $0 - spent } }

    /// Over the guess, which for a repair is a milder statement than for a
    /// budget: somebody else set this price. It is still worth seeing.
    public var isOverEstimate: Bool {
        guard let estimate else { return false }
        return spent > estimate
    }
}

/// One person's standing in the household ledger.
public struct MemberFinance: Codable, Identifiable, Hashable, Sendable {
    public let userID: UserID
    public var name: String?
    public var email: String?
    /// False for somebody who has left but still owes or is owed. Their balance
    /// stays visible rather than walking out of the house with them.
    public var isMember: Bool
    /// All-time, in minor units.
    public var paid: Int
    public var owed: Int
    /// Positive means the household owes them.
    public var net: Int
    public var paidThisMonth: Int
    public var shareThisMonth: Int

    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "userId"
        case name, email, isMember, paid, owed, net, paidThisMonth, shareThisMonth
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        isMember = try c.decodeIfPresent(Bool.self, forKey: .isMember) ?? true
        paid = c.decodeNumber(forKey: .paid)
        owed = c.decodeNumber(forKey: .owed)
        net = c.decodeNumber(forKey: .net)
        paidThisMonth = c.decodeNumber(forKey: .paidThisMonth)
        shareThisMonth = c.decodeNumber(forKey: .shareThisMonth)
    }

    public init(
        userID: UserID,
        name: String? = nil,
        email: String? = nil,
        isMember: Bool = true,
        paid: Int = 0,
        owed: Int = 0,
        net: Int = 0,
        paidThisMonth: Int = 0,
        shareThisMonth: Int = 0
    ) {
        self.userID = userID
        self.name = name
        self.email = email
        self.isMember = isMember
        self.paid = paid
        self.owed = owed
        self.net = net
        self.paidThisMonth = paidThisMonth
        self.shareThisMonth = shareThisMonth
    }
}

extension MemberFinance {
    /// The same fallback chain as `User.displayName`, so the same person is
    /// named the same way on every screen.
    ///
    /// A member who deleted their account keeps their balance with no name and
    /// no email, and is drawn as "Deleted member" rather than "Someone".
    public var displayName: String {
        if let persona = StoreDemo.personaName(for: userID) { return persona }
        let hasName = !(name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !hasName, (email ?? "").isEmpty, !isMember { return String(localized: L10n.memberDeleted) }
        return User.displayName(name: name, email: email)
    }
    public var initials: String { User.initials(from: displayName) }
    public var isSettled: Bool { net == 0 }
}

/// One payment that would move the household closer to square.
public struct Transfer: Codable, Identifiable, Hashable, Sendable {
    public let from: UserID
    public let to: UserID
    public var amount: Int

    public var id: String { "\(from.rawValue)->\(to.rawValue)" }

    enum CodingKeys: String, CodingKey { case from, to, amount }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = try c.decode(UserID.self, forKey: .from)
        to = try c.decode(UserID.self, forKey: .to)
        amount = c.decodeNumber(forKey: .amount)
    }

    public init(from: UserID, to: UserID, amount: Int) {
        self.from = from
        self.to = to
        self.amount = amount
    }
}

/// One bar of the six-month spend chart.
public struct SpendPoint: Codable, Identifiable, Hashable, Sendable {
    public var year: Int
    public var month: Int
    public var total: Int

    public var id: String { "\(year)-\(month)" }

    enum CodingKeys: String, CodingKey { case year, month, total }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = c.decodeNumber(forKey: .year)
        month = c.decodeNumber(forKey: .month)
        total = c.decodeNumber(forKey: .total)
    }

    public init(year: Int, month: Int, total: Int) {
        self.year = year
        self.month = month
        self.total = total
    }

    /// First of the month, for formatting the label.
    public var date: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }
}

public struct CategoryTotal: Codable, Identifiable, Hashable, Sendable {
    public var category: SpendCategory
    public var total: Int

    public var id: SpendCategory { category }

    enum CodingKeys: String, CodingKey { case category, total }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        total = c.decodeNumber(forKey: .total)
    }

    public init(category: SpendCategory, total: Int) {
        self.category = category
        self.total = total
    }
}

/// A budget and how much of it the month has eaten.
public struct BudgetProgress: Codable, Identifiable, Hashable, Sendable {
    /// The budget it is the progress of. A category can hold one budget per
    /// currency, so the category alone no longer says which. Absent from an
    /// older server, which sent one row per category.
    public var budgetID: BudgetID?
    public var category: SpendCategory
    public var limit: Int
    public var spent: Int
    /// The budget's own currency, which is not necessarily the one the screen
    /// is showing: a grocery budget set in lira is about lira groceries, and it
    /// must not fill up because somebody bought coffee in euros.
    public var currency: String

    public var id: String { budgetID?.rawValue ?? "\(category.rawValue)|\(currency)" }

    enum CodingKeys: String, CodingKey { case budgetID = "budgetId", category, limit, spent, currency }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        budgetID = try c.decodeIfPresent(BudgetID.self, forKey: .budgetID)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        limit = c.decodeNumber(forKey: .limit)
        spent = c.decodeNumber(forKey: .spent)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
    }

    public init(
        budgetID: BudgetID? = nil,
        category: SpendCategory,
        limit: Int,
        spent: Int,
        currency: String = "EUR"
    ) {
        self.budgetID = budgetID
        self.category = category
        self.limit = limit
        self.spent = spent
        self.currency = currency
    }

    /// How much of the ceiling is used, uncapped — a ring needs to know it is
    /// at 140%, not that it is full.
    public var progress: Double {
        limit > 0 ? Double(spent) / Double(limit) : 0
    }

    public var remaining: Int { limit - spent }
    public var isOver: Bool { spent > limit }

    /// The band the ring draws in. `.close` starts at four fifths, which is far
    /// enough in to be a warning and late enough not to cry wolf all month.
    public enum Health: Hashable, Sendable {
        case healthy, close, over

        init(progress: Double) {
            switch progress {
            case ..<0.8: self = .healthy
            case 0.8..<1: self = .close
            default: self = .over
            }
        }
    }

    public var health: Health { Health(progress: progress) }
}

// MARK: - Derived

extension FinanceSummary {
    /// Nothing has been spent in the selected month *and* nobody owes anybody —
    /// i.e. there is genuinely nothing to draw, rather than a quiet month.
    public var isEmpty: Bool {
        monthTotal == 0 && members.allSatisfy(\.isSettled)
    }

    /// The currency to format in. Falls back to the device only while the
    /// ledger is empty and has nothing to say about it.
    public var displayCurrency: String { currency ?? Money.deviceDefault }

    public func member(_ userID: UserID?) -> MemberFinance? {
        userID.flatMap { id in members.first { $0.userID == id } }
    }

    /// One person's balance: positive if the house owes them.
    public func net(for userID: UserID?) -> Int { member(userID)?.net ?? 0 }

    /// Everyone the viewer is square with, dropped — a settled household shows
    /// one calm line rather than four zeroes.
    public var outstanding: [MemberFinance] {
        members
            .filter { !$0.isSettled }
            .sorted { $0.net > $1.net }
    }

    public var isSquare: Bool { outstanding.isEmpty }

    /// Month-over-month change as a fraction. `nil` when the previous month was
    /// empty, where a percentage would be either infinite or a lie.
    public var monthChange: Double? {
        guard previousMonthTotal > 0 else { return nil }
        return Double(monthTotal - previousMonthTotal) / Double(previousMonthTotal)
    }

    /// The tallest bar in the six-month chart. At least 1, so an empty history
    /// draws a flat baseline rather than dividing by zero.
    public var busiestMonth: Int { max(series.map(\.total).max() ?? 0, 1) }

    /// The month the screen is showing, as a date, for formatting its name.
    public var monthDate: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }

    /// Category shares of the month's spend, biggest first, as fractions of 1.
    public var categoryShares: [(total: CategoryTotal, share: Double)] {
        guard monthTotal > 0 else { return [] }
        return categories.map { ($0, Double($0.total) / Double(monthTotal)) }
    }

    /// Everyone who put money down this month, biggest first. Ties break on
    /// name so the order never flickers between two people on the same figure.
    public var payers: [MemberFinance] {
        members
            .filter { $0.paidThisMonth > 0 }
            .sorted {
                $0.paidThisMonth != $1.paidThisMonth
                    ? $0.paidThisMonth > $1.paidThisMonth
                    : $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
    }

    /// The biggest single share of this month's spend, for scaling the bars.
    public var topPayment: Int { max(payers.first?.paidThisMonth ?? 0, 1) }

    /// Budgets in the order they matter: the ones in trouble first.
    public var rankedBudgets: [BudgetProgress] {
        budgets.sorted {
            $0.progress != $1.progress
                ? $0.progress > $1.progress
                : $0.category.rawValue < $1.category.rawValue
        }
    }

    /// Transfers that involve one particular person, which is the only part of
    /// the settle-up plan most people ever act on.
    public func transfers(involving userID: UserID?) -> [Transfer] {
        guard let userID else { return transfers }
        return transfers.filter { $0.from == userID || $0.to == userID }
    }
}

// MARK: - Month

/// A year and a month, which is the unit this screen navigates in.
///
/// Not a `Date`: "September 2026" is a calendar page, not an instant, and every
/// bug in a month scrubber comes from picking an instant inside the month and
/// then watching a timezone or a 31st push it into a neighbour. Arithmetic goes
/// through `Calendar`, so December advances to January of the next year.
public struct CalendarMonth: Hashable, Sendable, Comparable, Identifiable, Codable {
    public var year: Int
    /// 1-12.
    public var month: Int

    public var id: String { "\(year)-\(month)" }

    public init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    public init(containing date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.year, .month], from: date)
        self.year = parts.year ?? 1970
        self.month = parts.month ?? 1
    }

    public static var current: Self { Self(containing: Date()) }

    /// First instant of the month, local — for formatting its name.
    public var date: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }

    /// `offset` months later; negative goes back.
    public func advanced(by offset: Int) -> Self {
        let calendar = Calendar.current
        guard let moved = calendar.date(byAdding: .month, value: offset, to: date) else {
            return self
        }
        return Self(containing: moved, calendar: calendar)
    }

    public var isCurrent: Bool { self == .current }

    /// Whether this month has not happened yet. The scrubber refuses to go
    /// past it — a ledger has no future to show.
    public var isInFuture: Bool { self > .current }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.year != rhs.year ? lhs.year < rhs.year : lhs.month < rhs.month
    }
}

// MARK: - Writes

/// Everything needed to write an expense. The split is described rather than
/// resolved: the server does the arithmetic, so no client version can write a
/// ledger whose shares do not add up to its total.
public struct NewExpense: Equatable, Sendable {
    public var homeID: HomeID
    public var title: String
    /// Minor units.
    public var amount: Int
    public var currency: String
    public var category: SpendCategory
    public var paidBy: UserID
    public var spentAt: Date
    public var mode: SplitMode
    /// Who it is split between, for an equal split.
    public var participants: [UserID]
    /// Weights, for a share split.
    public var weights: [ExpenseWeight]
    /// Typed amounts, for an exact split. Must add up to `amount`.
    public var exact: [ExpenseSplit]
    public var note: String?
    /// The event this was spent on, when the composer was opened from one.
    /// Carried through the composer untouched — the sheet never shows it,
    /// because "which event" was answered by where the button was.
    public var eventID: EventID?
    /// The problem this was spent fixing, when the composer was opened from
    /// one. Carried through on exactly the same terms as `eventID`.
    public var issueID: IssueID?
    // Wave 2 (all optional on the wire, so an older server never sees them).
    /// Several payers, parts summing to `amount`. Fewer than two means
    /// `paidBy` paid it all.
    public var payers: [ExpensePayer] = []
    /// The receipt's lines. When any names people, the lines decide the split.
    public var items: [ExpenseItem] = []
    /// Receipt photos already uploaded: full and 320 px copy, in step.
    public var receipts: [IssuePhotoIDs] = []
    /// Split by who was home over these days (Plus). Sent as `mode: presence`.
    public var presence: DayRange?
    /// A saved split of the house (Plus); it wins over `mode`.
    public var presetID: SplitPresetID?
    /// The shopping items this paid for (Plus).
    public var tripItemIDs: [ShoppingItemID] = []

    public init(
        homeID: HomeID,
        title: String,
        amount: Int,
        currency: String,
        category: SpendCategory = .other,
        paidBy: UserID,
        spentAt: Date = Date(),
        mode: SplitMode = .equal,
        participants: [UserID] = [],
        weights: [ExpenseWeight] = [],
        exact: [ExpenseSplit] = [],
        note: String? = nil,
        eventID: EventID? = nil,
        issueID: IssueID? = nil
    ) {
        self.homeID = homeID
        self.title = title
        self.amount = amount
        self.currency = currency
        self.category = category
        self.paidBy = paidBy
        self.spentAt = spentAt
        self.mode = mode
        self.participants = participants
        self.weights = weights
        self.exact = exact
        self.note = note
        self.eventID = eventID
        self.issueID = issueID
    }
}

/// A run of the house's days, `YYYY-MM-DD`, both ends included.
public struct DayRange: Equatable, Hashable, Sendable {
    public var from: String
    public var to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }

    public init(from: Date, to: Date) {
        self.from = Self.text(from)
        self.to = Self.text(to)
    }

    private static func text(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }
}

public struct NewBill: Equatable, Sendable {
    public var homeID: HomeID
    public var title: String
    public var amount: Int
    public var currency: String
    public var category: SpendCategory
    public var cycle: BillCycle
    public var dueDate: Date
    public var responsible: UserID?
    public var autoSplit: Bool
    /// Whole days before the due date to nudge the household.
    public var reminders: [Int]
    /// The day of the month it belongs to, sent with the due date so a bill
    /// on the 31st comes back to the 31st after a short month.
    public var anchorDay: Int?
    /// Who shares a payment. `nil` is everyone, equally.
    public var splitMode: BillSplitMode?
    public var participants: [UserID]
    public var weights: [ExpenseWeight]
    /// Split each payment by the days people were home (Plus).
    public var splitByAway = false

    public init(
        homeID: HomeID,
        title: String,
        amount: Int,
        currency: String,
        category: SpendCategory = .utilities,
        cycle: BillCycle = .monthly,
        dueDate: Date = Date(),
        responsible: UserID? = nil,
        autoSplit: Bool = true,
        reminders: [Int] = [],
        anchorDay: Int? = nil,
        splitMode: BillSplitMode? = nil,
        participants: [UserID] = [],
        weights: [ExpenseWeight] = []
    ) {
        self.anchorDay = anchorDay
        self.splitMode = splitMode
        self.participants = participants
        self.weights = weights
        self.homeID = homeID
        self.title = title
        self.amount = amount
        self.currency = currency
        self.category = category
        self.cycle = cycle
        self.dueDate = dueDate
        self.responsible = responsible
        self.autoSplit = autoSplit
        self.reminders = reminders
    }
}

public struct NewSettlement: Equatable, Sendable {
    public var homeID: HomeID
    public var from: UserID
    public var to: UserID
    public var amount: Int
    public var currency: String
    public var note: String?

    public init(
        homeID: HomeID,
        from: UserID,
        to: UserID,
        amount: Int,
        currency: String,
        note: String? = nil
    ) {
        self.homeID = homeID
        self.from = from
        self.to = to
        self.amount = amount
        self.currency = currency
        self.note = note
    }
}

// MARK: - Splitting

/// The division of an expense across a household.
///
/// The server owns the split that gets *stored* — no client version can write a
/// ledger whose shares do not add up to its total (see `convex/finance.ts`).
/// This is the same arithmetic, on this side, for one job only: showing the
/// composer what it is about to save. A preview that disagreed with the result
/// by a cent would be worse than no preview at all, so the two implementations
/// are deliberately the same algorithm rather than merely both "fair".
public enum SplitMath {

    /// Divides `total` as evenly as it goes, handing the remainder out one
    /// minor unit at a time.
    ///
    /// The parts always sum to `total`. Rounding each share independently does
    /// not: three ways of 10.00 rounds to 3.33 each and loses a cent.
    public static func evenly(_ total: Int, among people: [UserID]) -> [ExpenseSplit] {
        guard !people.isEmpty else { return [] }
        let base = total / people.count
        let remainder = total - base * people.count
        return people.enumerated().map { index, id in
            ExpenseSplit(userID: id, amount: base + (index < remainder ? 1 : 0))
        }
    }

    /// The largest of `ways` equal shares.
    ///
    /// What one person carries when a bill splits evenly — the figure people
    /// want before they agree to pay it. The largest share rather than the
    /// average, because that is the one somebody might actually be asked for.
    public static func evenShare(_ total: Int, ways: Int) -> Int {
        guard ways > 0 else { return total }
        let base = total / ways
        return total - base * ways > 0 ? base + 1 : base
    }

    /// Divides `total` in proportion to weights, by largest remainder.
    ///
    /// Each share is floored, then the minor units that fall out of the
    /// flooring go to the shares that lost the most to it — so the parts sum to
    /// `total` and the person rounded down hardest is the one rounded back up.
    public static func byWeight(_ total: Int, weights: [ExpenseWeight]) -> [ExpenseSplit] {
        let positive = weights.filter { $0.weight > 0 }
        let sum = positive.reduce(0) { $0 + $1.weight }
        guard sum > 0 else { return [] }

        var parts = positive.enumerated().map { index, weight -> (index: Int, id: UserID, amount: Int, fraction: Double) in
            let exact = Double(total) * weight.weight / sum
            let floor = Int(exact.rounded(.down))
            return (index, weight.userID, floor, exact - Double(floor))
        }

        var remainder = total - parts.reduce(0) { $0 + $1.amount }
        // Biggest loser to the flooring first; ties by original order, so the
        // same input always produces the same split on both sides of the wire.
        let order = parts
            .sorted { $0.fraction != $1.fraction ? $0.fraction > $1.fraction : $0.index < $1.index }
            .map(\.index)
        for index in order {
            guard remainder > 0 else { break }
            if let slot = parts.firstIndex(where: { $0.index == index }) {
                parts[slot].amount += 1
                remainder -= 1
            }
        }

        return parts.map { ExpenseSplit(userID: $0.id, amount: $0.amount) }
    }
}

// MARK: - What the server answers

/// `finance:nudge`: a reminder that a debt is still open.
public enum NudgeOutcome: Equatable, Sendable, Decodable {
    case sent(amount: Int)
    /// Once a day per pair and currency; `nextAt` is when another may go.
    case tooSoon(nextAt: Timestamp)
    case nothingOwed

    private enum Keys: String, CodingKey { case status, amount, nextAt }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .status) {
        case "sent": self = .sent(amount: c.decodeNumber(forKey: .amount))
        case "tooSoon":
            let at = (try? c.decodeIfPresent(Double.self, forKey: .nextAt)) ?? nil
            self = .tooSoon(nextAt: Timestamp(milliseconds: at ?? 0))
        default: self = .nothingOwed
        }
    }
}

/// `finance:payBill`'s answer. `alreadyPaid` means nothing was written: the
/// bill had been paid for that date, by `paidBy`.
public struct BillPayment: Decodable, Equatable, Sendable {
    public var alreadyPaid: Bool
    public var paidBy: UserID?
    public var paidAt: Timestamp?
    public var dueDate: Timestamp?

    enum CodingKeys: String, CodingKey { case alreadyPaid, paidBy, paidAt, dueDate }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        alreadyPaid = (try? c.decodeIfPresent(Bool.self, forKey: .alreadyPaid)) ?? false
        paidBy = (try? c.decodeIfPresent(UserID.self, forKey: .paidBy)) ?? nil
        paidAt = (try? c.decodeIfPresent(Timestamp.self, forKey: .paidAt)) ?? nil
        dueDate = (try? c.decodeIfPresent(Timestamp.self, forKey: .dueDate)) ?? nil
    }

    public init(alreadyPaid: Bool, paidBy: UserID? = nil, paidAt: Timestamp? = nil, dueDate: Timestamp? = nil) {
        self.alreadyPaid = alreadyPaid
        self.paidBy = paidBy
        self.paidAt = paidAt
        self.dueDate = dueDate
    }
}
