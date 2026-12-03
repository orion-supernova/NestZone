import Foundation

// Money, waves 2 and 3: the shapes the new `finance*`, `expenseComments`,
// `splitPresets`, `fx`, `paymentRequests` functions answer with.
//
// Server documents arrive snake_case (`author_id`), computed answers camelCase
// (`isNext`), so each type says which it is. Every whole number goes through
// `Whole`, because `v.number()` is a float64 on the wire and a bare `Int`
// refuses `1200.0`.

// MARK: - Ids

public enum ExpenseCommentsTable {}
public enum SplitPresetsTable {}
public enum RecurrencesTable {}
public enum PaymentRequestsTable {}
public typealias ExpenseCommentID = ConvexID<ExpenseCommentsTable>
public typealias SplitPresetID = ConvexID<SplitPresetsTable>
public typealias RecurrenceID = ConvexID<RecurrencesTable>
public typealias PaymentRequestID = ConvexID<PaymentRequestsTable>

// MARK: - Lenient numbers

/// A whole number that survives arriving as `1200.0`, and as nothing at all.
@propertyWrapper
public struct Whole: Codable, Hashable, Sendable {
    public var wrappedValue: Int
    public init(wrappedValue: Int) { self.wrappedValue = wrappedValue }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let exact = try? c.decode(Int.self) {
            wrappedValue = exact
        } else if let loose = try? c.decode(Double.self), loose.isFinite {
            wrappedValue = Int(loose.rounded())
        } else {
            wrappedValue = 0
        }
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

/// The same, for a number that may be absent or null.
@propertyWrapper
public struct WholeOrNil: Codable, Hashable, Sendable {
    public var wrappedValue: Int?
    public init(wrappedValue: Int?) { self.wrappedValue = wrappedValue }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let exact = try? c.decode(Int.self) {
            wrappedValue = exact
        } else if let loose = try? c.decode(Double.self), loose.isFinite {
            wrappedValue = Int(loose.rounded())
        } else {
            wrappedValue = nil
        }
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: Whole.Type, forKey key: Key) throws -> Whole {
        (try? decodeIfPresent(Whole.self, forKey: key)) ?? Whole(wrappedValue: 0)
    }

    func decode(_ type: WholeOrNil.Type, forKey key: Key) throws -> WholeOrNil {
        (try? decodeIfPresent(WholeOrNil.self, forKey: key)) ?? WholeOrNil(wrappedValue: nil)
    }
}

// MARK: - An expense, in full

/// One payer's part of an expense. One person paying is the plain `paidBy`.
public struct ExpensePayer: Codable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    @Whole public var amount: Int
    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey { case userID = "user_id", amount }

    public init(userID: UserID, amount: Int) {
        self.userID = userID
        self.amount = amount
    }
}

/// One line of a receipt. Negative is a discount.
public struct ExpenseItem: Codable, Hashable, Sendable {
    public var name: String
    @Whole public var amount: Int
    public var assignedTo: [UserID]

    enum CodingKeys: String, CodingKey { case name, amount, assignedTo = "assigned_to" }

    public init(name: String, amount: Int, assignedTo: [UserID] = []) {
        self.name = name
        self.amount = amount
        self.assignedTo = assignedTo
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        _amount = try c.decode(Whole.self, forKey: .amount)
        assignedTo = try c.decodeIfPresent([UserID].self, forKey: .assignedTo) ?? []
    }
}

/// A receipt photo with a URL the phone can draw.
public struct ReceiptPhoto: Decodable, Hashable, Sendable, Identifiable {
    public let id: String
    public let thumbID: String
    public let url: String?
    public let thumbURL: String?
    public let uploadedBy: UserID?

    enum CodingKeys: String, CodingKey { case id, thumbId, url, thumbUrl, uploadedBy }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        thumbID = try c.decodeIfPresent(String.self, forKey: .thumbId) ?? id
        url = try c.decodeIfPresent(String.self, forKey: .url)
        thumbURL = try c.decodeIfPresent(String.self, forKey: .thumbUrl) ?? url
        uploadedBy = try c.decodeIfPresent(UserID.self, forKey: .uploadedBy)
    }
}

/// A shopping item an expense paid for.
public struct TripItem: Decodable, Hashable, Sendable, Identifiable {
    public let itemID: ShoppingItemID
    public let name: String?
    public let isPurchased: Bool?
    public var id: ShoppingItemID { itemID }

    enum CodingKeys: String, CodingKey { case itemID = "itemId", name, isPurchased }
}

public enum RecurrenceCycle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case weekly, monthly, yearly
    public var id: String { rawValue }
}

/// The rule that wrote (or will write) an expense, as the expense page draws it.
public struct RecurrenceBrief: Decodable, Hashable, Sendable {
    public let id: RecurrenceID
    public let cycle: RecurrenceCycle
    public let nextAt: Timestamp
    public let active: Bool

    enum CodingKeys: String, CodingKey { case id, cycle, nextAt, active }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(RecurrenceID.self, forKey: .id)
        cycle = c.decodeLenient(RecurrenceCycle.self, forKey: .cycle, default: .monthly)
        nextAt = try c.decodeIfPresent(Timestamp.self, forKey: .nextAt) ?? Timestamp(milliseconds: 0)
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? true
    }
}

/// `finance:detail`: everything the expense page draws.
public struct ExpenseDetail: Decodable, Equatable, Sendable {
    public let expense: Expense
    public let payers: [ExpensePayer]
    public let receipts: [ReceiptPhoto]
    public let tripItems: [TripItem]
    public let recurrence: RecurrenceBrief?
    @Whole public var commentCount: Int

    enum CodingKeys: String, CodingKey { case expense, payers, receipts, tripItems, recurrence, commentCount }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        expense = try c.decode(Expense.self, forKey: .expense)
        payers = try c.decodeIfPresent([ExpensePayer].self, forKey: .payers) ?? []
        receipts = try c.decodeIfPresent([ReceiptPhoto].self, forKey: .receipts) ?? []
        tripItems = try c.decodeIfPresent([TripItem].self, forKey: .tripItems) ?? []
        recurrence = try? c.decodeIfPresent(RecurrenceBrief.self, forKey: .recurrence)
        _commentCount = try c.decode(Whole.self, forKey: .commentCount)
    }
}

// MARK: - Comments

public struct ExpenseComment: Decodable, Hashable, Sendable, Identifiable {
    public let id: ExpenseCommentID
    public let authorID: UserID?
    public var body: String
    public let created: Timestamp?
    public var updated: Timestamp?

    enum CodingKeys: String, CodingKey { case id = "_id", authorID = "author_id", body, created, updated }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(ExpenseCommentID.self, forKey: .id)
        authorID = try c.decodeIfPresent(UserID.self, forKey: .authorID)
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        updated = try c.decodeIfPresent(Timestamp.self, forKey: .updated)
    }
}

// MARK: - Saved splits

public enum PresetMode: String, Codable, Hashable, Sendable { case equal, shares }

public struct SplitPreset: Decodable, Hashable, Sendable, Identifiable {
    public let id: SplitPresetID
    public var name: String
    public var mode: PresetMode
    public var participants: [UserID]
    public var weights: [ExpenseWeight]
    public var category: SpendCategory?

    enum CodingKeys: String, CodingKey { case id = "_id", name, mode, participants, weights, category }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(SplitPresetID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        mode = c.decodeLenient(PresetMode.self, forKey: .mode, default: .equal)
        participants = try c.decodeIfPresent([UserID].self, forKey: .participants) ?? []
        weights = try c.decodeIfPresent([ExpenseWeight].self, forKey: .weights) ?? []
        category = c.decodeLenientIfPresent(SpendCategory.self, forKey: .category)
    }

    /// Everybody the split names, whichever way it was authored.
    public var people: [UserID] { mode == .equal ? participants : weights.map(\.userID) }
}

// MARK: - Repeating expenses

public struct RecurringExpense: Decodable, Hashable, Sendable, Identifiable {
    public let id: RecurrenceID
    public var title: String
    @Whole public var amount: Int
    public var currency: String
    public var category: SpendCategory
    public var paidBy: UserID?
    public var cycle: RecurrenceCycle
    public var nextAt: Timestamp
    public var active: Bool

    enum CodingKeys: String, CodingKey {
        case id = "_id", title, amount, currency, category, cycle, active
        case paidBy = "paid_by", nextAt = "next_at"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(RecurrenceID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        _amount = try c.decode(Whole.self, forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        paidBy = try c.decodeIfPresent(UserID.self, forKey: .paidBy)
        cycle = c.decodeLenient(RecurrenceCycle.self, forKey: .cycle, default: .monthly)
        nextAt = try c.decodeIfPresent(Timestamp.self, forKey: .nextAt) ?? Timestamp(milliseconds: 0)
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? true
    }
}

// MARK: - Display currency

public struct ConvertedPart: Decodable, Hashable, Sendable {
    public let currency: String
    @Whole public var net: Int
}

public struct ConvertedMember: Decodable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    public let isMember: Bool
    @Whole public var net: Int
    public let parts: [ConvertedPart]
    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey { case userID = "userId", isMember, net, parts }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        isMember = try c.decodeIfPresent(Bool.self, forKey: .isMember) ?? true
        _net = try c.decode(Whole.self, forKey: .net)
        parts = try c.decodeIfPresent([ConvertedPart].self, forKey: .parts) ?? []
    }
}

/// `fx:convertBalances`: the house's balances in one currency, for looking at.
/// Display only: nobody settles in a converted figure.
public struct ConvertedBalances: Decodable, Equatable, Sendable {
    public let to: String
    /// The ECB's day, `YYYY-MM-DD`, or nil when no rates have arrived.
    public let date: String?
    public let plus: Bool
    public let members: [ConvertedMember]
    public let transfers: [Transfer]
    public let unconverted: [String]
}

// MARK: - Export

public struct ExportReport: Decodable, Equatable, Sendable {
    public struct CategoryLine: Decodable, Equatable, Sendable {
        public let category: String
        @Whole public var total: Int
    }
    public struct PersonLine: Decodable, Equatable, Sendable {
        public let userId: String
        public let name: String
        @Whole public var paid: Int
        @Whole public var share: Int
    }
    public struct RowLine: Decodable, Equatable, Sendable {
        public let date: String
        public let title: String
        public let category: String
        @Whole public var amount: Int
        public let paidBy: String
    }

    public let title: String
    public let from: String
    public let to: String
    public let currency: String
    @Whole public var total: Int
    @Whole public var expenseCount: Int
    @Whole public var paymentCount: Int
    @Whole public var paymentsTotal: Int
    public let categories: [CategoryLine]
    public let people: [PersonLine]
    public let rows: [RowLine]
    public let rowsTruncated: Bool
}

public struct ExportResult: Decodable, Equatable, Sendable {
    public let url: String?
    public let fileName: String
    @Whole public var rows: Int
    public let truncated: Bool
    public let report: ExportReport?

    enum CodingKeys: String, CodingKey { case url, fileName, rows, truncated, report }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        fileName = try c.decodeIfPresent(String.self, forKey: .fileName) ?? "NestZone.csv"
        _rows = try c.decode(Whole.self, forKey: .rows)
        truncated = try c.decodeIfPresent(Bool.self, forKey: .truncated) ?? false
        report = try? c.decodeIfPresent(ExportReport.self, forKey: .report)
    }
}

// MARK: - Charts

public struct ChartPerson: Decodable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    @Whole public var paid: Int
    @Whole public var share: Int
    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey { case userID = "userId", paid, share }
}

public struct ChartCategory: Decodable, Hashable, Sendable {
    public let category: SpendCategory
    @Whole public var total: Int

    enum CodingKeys: String, CodingKey { case category, total }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        _total = try c.decode(Whole.self, forKey: .total)
    }
}

public struct ChartMonth: Decodable, Hashable, Sendable, Identifiable {
    @Whole public var year: Int
    @Whole public var month: Int
    @Whole public var total: Int
    @Whole public var count: Int
    public let categories: [ChartCategory]
    public let people: [ChartPerson]

    public var id: Int { year * 100 + month }
    public var date: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }
}

/// Spend on one event or one problem across the chart's window.
public struct ChartLink: Decodable, Hashable, Sendable, Identifiable {
    public let eventID: EventID?
    public let issueID: IssueID?
    public let title: String?
    @Whole public var spent: Int
    public var id: String { eventID?.rawValue ?? issueID?.rawValue ?? title ?? "" }

    enum CodingKeys: String, CodingKey { case eventID = "eventId", issueID = "issueId", title, spent }
}

/// `financeInsights:charts`.
public struct ChartsPayload: Decodable, Equatable, Sendable {
    public let currency: String
    public let currencies: [String]
    public let months: [ChartMonth]
    public let events: [ChartLink]
    public let issues: [ChartLink]
    public let truncated: Bool
    public let plus: Bool
}

// MARK: - An event's money

public struct EventLedgerPerson: Decodable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    @Whole public var paid: Int
    @Whole public var share: Int
    @Whole public var net: Int
    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey { case userID = "userId", paid, share, net }
}

public struct EventLedger: Decodable, Equatable, Sendable {
    public let currency: String
    @WholeOrNil public var budget: Int?
    @Whole public var spent: Int
    @WholeOrNil public var left: Int?
    public let people: [EventLedgerPerson]
    public let transfers: [Transfer]
    @Whole public var otherCurrencyCount: Int
    public let plus: Bool

    enum CodingKeys: String, CodingKey {
        case currency, budget, spent, left, people, transfers, otherCurrencyCount, plus
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        _budget = try c.decode(WholeOrNil.self, forKey: .budget)
        _spent = try c.decode(Whole.self, forKey: .spent)
        _left = try c.decode(WholeOrNil.self, forKey: .left)
        people = try c.decodeIfPresent([EventLedgerPerson].self, forKey: .people) ?? []
        transfers = try c.decodeIfPresent([Transfer].self, forKey: .transfers) ?? []
        _otherCurrencyCount = try c.decode(Whole.self, forKey: .otherCurrencyCount)
        plus = try c.decodeIfPresent(Bool.self, forKey: .plus) ?? false
    }
}

// MARK: - Bills on the calendar

public struct BillOccurrence: Decodable, Hashable, Sendable, Identifiable {
    public let billID: BillID
    public let title: String
    @Whole public var amount: Int
    public let currency: String
    public let category: SpendCategory
    public let dueAt: Timestamp
    public let isNext: Bool
    public let overdue: Bool
    public let responsible: UserID?

    public var id: String { "\(billID.rawValue)@\(Int(dueAt.milliseconds))" }

    enum CodingKeys: String, CodingKey {
        case billID = "billId", title, amount, currency, category, dueAt, isNext, overdue, responsible
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        billID = try c.decode(BillID.self, forKey: .billID)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        _amount = try c.decode(Whole.self, forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        dueAt = try c.decode(Timestamp.self, forKey: .dueAt)
        isNext = try c.decodeIfPresent(Bool.self, forKey: .isNext) ?? false
        overdue = try c.decodeIfPresent(Bool.self, forKey: .overdue) ?? false
        responsible = try c.decodeIfPresent(UserID.self, forKey: .responsible)
    }
}

/// `financeInsights:billsInRange`: `{ bills, plus }`.
public struct BillsInRange: Decodable, Equatable, Sendable {
    public let bills: [BillOccurrence]
    public let plus: Bool
}

// MARK: - The month report

public struct ReportCategory: Decodable, Hashable, Sendable, Identifiable {
    public let category: SpendCategory
    @Whole public var total: Int
    @Whole public var previous: Int
    @WholeOrNil public var change: Int?
    public var id: SpendCategory { category }

    enum CodingKeys: String, CodingKey { case category, total, previous, change }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        _total = try c.decode(Whole.self, forKey: .total)
        _previous = try c.decode(Whole.self, forKey: .previous)
        _change = try c.decode(WholeOrNil.self, forKey: .change)
    }
}

public struct ReportPerson: Decodable, Hashable, Sendable, Identifiable {
    public let userID: UserID
    @Whole public var paid: Int
    @Whole public var share: Int
    @Whole public var net: Int
    public var id: UserID { userID }

    enum CodingKeys: String, CodingKey { case userID = "userId", paid, share, net }
}

public struct ReportBudget: Decodable, Hashable, Sendable, Identifiable {
    public let category: SpendCategory
    @Whole public var limit: Int
    @Whole public var spent: Int
    public let over: Bool
    public var id: SpendCategory { category }

    enum CodingKeys: String, CodingKey { case category, limit, spent, over }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = c.decodeLenient(SpendCategory.self, forKey: .category, default: .other)
        _limit = try c.decode(Whole.self, forKey: .limit)
        _spent = try c.decode(Whole.self, forKey: .spent)
        over = try c.decodeIfPresent(Bool.self, forKey: .over) ?? false
    }
}

public struct ReportCount: Decodable, Hashable, Sendable {
    @Whole public var count: Int
    @Whole public var total: Int
}

/// `financeInsights:monthReport`.
public struct MonthReport: Decodable, Equatable, Sendable {
    @Whole public var year: Int
    @Whole public var month: Int
    public let currency: String
    @Whole public var total: Int
    @Whole public var count: Int
    @Whole public var previousTotal: Int
    @WholeOrNil public var change: Int?
    public let categories: [ReportCategory]
    public let people: [ReportPerson]
    public let bills: ReportCount
    public let settlements: ReportCount
    public let budgets: [ReportBudget]
    public let plus: Bool

    public var calendarMonth: CalendarMonth { CalendarMonth(year: year, month: month) }
}

// MARK: - Payment requests

public enum PaymentRequestStatus: String, Codable, Hashable, Sendable { case open, paid, cancelled }

/// "Please pay me": a request from one person to another, and what became of it.
public struct PaymentRequest: Decodable, Hashable, Sendable, Identifiable {
    public let id: PaymentRequestID
    public let fromUser: UserID
    public let toUser: UserID
    @Whole public var amount: Int
    public let currency: String
    public let note: String?
    public var status: PaymentRequestStatus
    public let created: Timestamp?
    /// What has been paid so far; a part payment leaves the request open.
    public var paidAmount: Int = 0

    public var remaining: Int { max(0, amount - paidAmount) }

    enum CodingKeys: String, CodingKey {
        case paidAmount = "paid_amount"
        case id = "_id", fromUser = "from_user", toUser = "to_user", amount, currency, note, status, created
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(PaymentRequestID.self, forKey: .id)
        fromUser = try c.decode(UserID.self, forKey: .fromUser)
        toUser = try c.decode(UserID.self, forKey: .toUser)
        _amount = try c.decode(Whole.self, forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? Money.deviceDefault
        note = try c.decodeIfPresent(String.self, forKey: .note)
        status = c.decodeLenient(PaymentRequestStatus.self, forKey: .status, default: .open)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        paidAmount = c.decodeNumber(forKey: .paidAmount)
    }

    public init(
        id: PaymentRequestID, fromUser: UserID, toUser: UserID, amount: Int, currency: String,
        note: String? = nil, status: PaymentRequestStatus = .open, created: Timestamp? = nil
    ) {
        self.id = id
        self.fromUser = fromUser
        self.toUser = toUser
        self.amount = amount
        self.currency = currency
        self.note = note
        self.status = status
        self.created = created
    }
}

/// `paymentRequests:mine`.
public struct MyPaymentRequests: Decodable, Equatable, Sendable {
    public let asked: [PaymentRequest]
    public let owed: [PaymentRequest]
}
