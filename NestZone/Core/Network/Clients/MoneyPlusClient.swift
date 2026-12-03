import ComposableArchitecture
import Foundation
import ConvexMobile

/// Money's second and third waves: the expense page and its comments, saved
/// splits, repeating expenses, display currency, export, charts, the month
/// report and payment requests.
///
/// Kept apart from `FinanceClient`, which is the ledger itself. Every read is a
/// live subscription; the few one-shots (`exportCSV`) are actions or reads of a
/// single answer by nature. Arguments are camelCase, documents snake_case.
@DependencyClient
public struct MoneyPlusClient: Sendable {
    // MARK: One expense

    /// `finance:detail`, live. `nil` once the expense has gone.
    public var detail: @Sendable (ExpenseID)
        -> AsyncThrowingStream<ExpenseDetail?, any Error> = { _ in .never }
    public var comments: @Sendable (ExpenseID)
        -> AsyncThrowingStream<[ExpenseComment], any Error> = { _ in .never }
    public var addComment: @Sendable (ExpenseID, String) async throws -> Void
    public var editComment: @Sendable (ExpenseCommentID, String) async throws -> Void
    public var removeComment: @Sendable (ExpenseCommentID) async throws -> Void

    /// Uploads a receipt photo and its small copy, answering with both ids.
    public var uploadReceipt: @Sendable (HomeID, IssuePhotoUpload) async throws -> IssuePhotoIDs
    public var attachReceipts: @Sendable (ExpenseID, [IssuePhotoIDs]) async throws -> Void
    public var removeReceipt: @Sendable (ExpenseID, String) async throws -> Void
    /// Plus: shopping items an expense paid for.
    public var linkTrip: @Sendable (ExpenseID, [ShoppingItemID]) async throws -> Void
    public var unlinkTrip: @Sendable (HomeID, [ShoppingItemID]) async throws -> Void

    // MARK: Saved splits

    public var presets: @Sendable (HomeID)
        -> AsyncThrowingStream<[SplitPreset], any Error> = { _ in .never }
    public var createPreset: @Sendable (HomeID, String, PresetMode, [UserID], [ExpenseWeight], SpendCategory?) async throws -> Void
    public var removePreset: @Sendable (SplitPresetID) async throws -> Void

    // MARK: Repeating expenses

    public var recurring: @Sendable (HomeID)
        -> AsyncThrowingStream<[RecurringExpense], any Error> = { _ in .never }
    /// Makes an expense repeat. `anchorDay` is the day of the month it belongs
    /// to, for a monthly or yearly one.
    public var setRecurrence: @Sendable (ExpenseID, RecurrenceCycle, Int?) async throws -> Void
    public var pauseRecurrence: @Sendable (RecurrenceID) async throws -> Void
    public var resumeRecurrence: @Sendable (RecurrenceID) async throws -> Void
    public var removeRecurrence: @Sendable (RecurrenceID) async throws -> Void

    // MARK: Display currency, export, insights

    public var convertedBalances: @Sendable (HomeID, String)
        -> AsyncThrowingStream<ConvertedBalances, any Error> = { _, _ in .never }
    /// Plus. An action: the server writes the file, so it can take a moment.
    public var exportCSV: @Sendable (HomeID, String, Date, Date) async throws -> ExportResult
    public var charts: @Sendable (HomeID, CalendarMonth, Int, String?)
        -> AsyncThrowingStream<ChartsPayload, any Error> = { _, _, _, _ in .never }
    public var eventLedger: @Sendable (EventID)
        -> AsyncThrowingStream<EventLedger?, any Error> = { _ in .never }
    public var billsInRange: @Sendable (HomeID, Date, Date)
        -> AsyncThrowingStream<BillsInRange, any Error> = { _, _, _ in .never }
    public var monthReport: @Sendable (HomeID, CalendarMonth, String?)
        -> AsyncThrowingStream<MonthReport, any Error> = { _, _, _ in .never }

    // MARK: Payment requests

    public var requestPayment: @Sendable (HomeID, UserID, Int, String, String?) async throws -> Void
    /// `amount` nil pays what is left; a smaller one leaves the request open.
    public var markRequestPaid: @Sendable (PaymentRequestID, Int?) async throws -> Void
    public var cancelRequest: @Sendable (PaymentRequestID) async throws -> Void
    public var paymentRequest: @Sendable (PaymentRequestID)
        -> AsyncThrowingStream<PaymentRequest?, any Error> = { _ in .never }
}

extension MoneyPlusClient: DependencyKey {
    public static let liveValue = MoneyPlusClient(
        detail: { id in
            ConvexConnection.shared.subscribe(
                to: "finance:detail", args: ["id": id], as: ExpenseDetail?.self
            )
        },
        comments: { id in
            ConvexConnection.shared.subscribe(
                to: "expenseComments:list", args: ["expenseId": id], as: [ExpenseComment].self
            )
        },
        addComment: { id, body in
            try await ConvexConnection.shared.mutate(
                "expenseComments:add", args: ["expenseId": id, "body": body]
            )
        },
        editComment: { id, body in
            try await ConvexConnection.shared.mutate(
                "expenseComments:edit", args: ["id": id, "body": body]
            )
        },
        removeComment: { id in
            try await ConvexConnection.shared.mutate("expenseComments:remove", args: ["id": id])
        },
        uploadReceipt: { homeID, photo in
            async let full = ConvexConnection.shared.upload(
                photo.full.data,
                contentType: photo.full.contentType,
                signedBy: "finance:receiptUploadUrl",
                args: ["homeId": homeID]
            )
            async let thumbnail = ConvexConnection.shared.upload(
                photo.thumbnail.data,
                contentType: photo.thumbnail.contentType,
                signedBy: "finance:receiptUploadUrl",
                args: ["homeId": homeID]
            )
            return try await IssuePhotoIDs(full: full, thumbnail: thumbnail)
        },
        attachReceipts: { id, photos in
            guard !photos.isEmpty else { return }
            try await ConvexConnection.shared.mutate(
                "finance:attachReceipts",
                args: [
                    "id": id,
                    "photos": photos.map { $0.full as ConvexEncodable? },
                    // Same order and length: the server pairs them by index.
                    "thumbs": photos.map { $0.thumbnail as ConvexEncodable? },
                ]
            )
        },
        removeReceipt: { id, storageID in
            try await ConvexConnection.shared.mutate(
                "finance:removeReceipt", args: ["id": id, "storageId": storageID]
            )
        },
        linkTrip: { id, items in
            try await ConvexConnection.shared.mutate(
                "finance:linkShoppingItems",
                args: ["id": id, "itemIds": items.map { $0 as ConvexEncodable? }]
            )
        },
        unlinkTrip: { homeID, items in
            try await ConvexConnection.shared.mutate(
                "finance:unlinkShoppingItems",
                args: ["homeId": homeID, "itemIds": items.map { $0 as ConvexEncodable? }]
            )
        },

        presets: { homeID in
            ConvexConnection.shared.subscribe(
                to: "splitPresets:list", args: ["homeId": homeID], as: [SplitPreset].self
            )
        },
        createPreset: { homeID, name, mode, participants, weights, category in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "name": name,
                "mode": mode.rawValue,
            ]
            switch mode {
            case .equal:
                args["participants"] = participants.map { $0 as ConvexEncodable? }
            case .shares:
                args["weights"] = weights.filter { $0.weight > 0 }.map {
                    PresetWeightArgs(userId: $0.userID, weight: $0.weight) as ConvexEncodable?
                }
            }
            if let category { args["category"] = category.rawValue }
            try await ConvexConnection.shared.mutate("splitPresets:create", args: args)
        },
        removePreset: { id in
            try await ConvexConnection.shared.mutate("splitPresets:remove", args: ["id": id])
        },

        recurring: { homeID in
            ConvexConnection.shared.subscribe(
                to: "financeRecurring:list", args: ["homeId": homeID], as: [RecurringExpense].self
            )
        },
        setRecurrence: { id, cycle, anchorDay in
            var args: [String: ConvexEncodable?] = [
                "expenseId": id,
                "cycle": cycle.rawValue,
                // The phone's own zone, so "the 1st" is the house's 1st.
                "timeZone": TimeZone.current.identifier,
            ]
            if let anchorDay { args["anchorDay"] = anchorDay.convexNumber }
            try await ConvexConnection.shared.mutate("financeRecurring:set", args: args)
        },
        pauseRecurrence: { id in
            try await ConvexConnection.shared.mutate("financeRecurring:pause", args: ["id": id])
        },
        resumeRecurrence: { id in
            try await ConvexConnection.shared.mutate("financeRecurring:resume", args: ["id": id])
        },
        removeRecurrence: { id in
            try await ConvexConnection.shared.mutate("financeRecurring:remove", args: ["id": id])
        },

        convertedBalances: { homeID, currency in
            ConvexConnection.shared.subscribe(
                to: "fx:convertBalances",
                args: ["homeId": homeID, "to": currency],
                as: ConvertedBalances.self
            )
        },
        exportCSV: { homeID, currency, from, to in
            try await ConvexConnection.shared.act(
                "financeExport:csv",
                args: [
                    "homeId": homeID,
                    "currency": currency,
                    "from": from.convexMillis,
                    "to": to.convexMillis,
                    "tzOffsetMinutes": (TimeZone.current.secondsFromGMT() / 60).convexNumber,
                ],
                as: ExportResult.self
            )
        },
        charts: { homeID, month, months, currency in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "year": month.year.convexNumber,
                "month": month.month.convexNumber,
                "months": months.convexNumber,
                "tzOffsetMinutes": (TimeZone.current.secondsFromGMT() / 60).convexNumber,
            ]
            if let currency { args["currency"] = currency }
            return ConvexConnection.shared.subscribe(
                to: "financeInsights:charts", args: args, as: ChartsPayload.self
            )
        },
        eventLedger: { id in
            ConvexConnection.shared.subscribe(
                to: "financeInsights:eventLedger", args: ["eventId": id], as: EventLedger?.self
            )
        },
        billsInRange: { homeID, from, to in
            ConvexConnection.shared.subscribe(
                to: "financeInsights:billsInRange",
                args: ["homeId": homeID, "from": from.convexMillis, "to": to.convexMillis],
                as: BillsInRange.self
            )
        },
        monthReport: { homeID, month, currency in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "year": month.year.convexNumber,
                "month": month.month.convexNumber,
                "tzOffsetMinutes": (TimeZone.current.secondsFromGMT() / 60).convexNumber,
            ]
            if let currency { args["currency"] = currency }
            return ConvexConnection.shared.subscribe(
                to: "financeInsights:monthReport", args: args, as: MonthReport.self
            )
        },

        requestPayment: { homeID, to, amount, currency, note in
            guard amount > 0 else {
                throw AppError.validation(String(localized: L10n.financeErrorAmount))
            }
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "toUserId": to,
                "amount": amount.convexNumber,
                "currency": currency,
            ]
            if let note = note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                args["note"] = note
            }
            try await ConvexConnection.shared.mutate("paymentRequests:create", args: args)
        },
        markRequestPaid: { id, amount in
            var args: [String: ConvexEncodable?] = ["id": id]
            if let amount { args["amount"] = amount.convexNumber }
            try await ConvexConnection.shared.mutate("paymentRequests:markPaid", args: args)
        },
        cancelRequest: { id in
            try await ConvexConnection.shared.mutate("paymentRequests:cancel", args: ["id": id])
        },
        paymentRequest: { id in
            ConvexConnection.shared.subscribe(
                to: "paymentRequests:get", args: ["id": id], as: PaymentRequest?.self
            )
        }
    )

    public static let testValue = MoneyPlusClient()
}

private struct PresetWeightArgs: Encodable, ConvexEncodable {
    let userId: UserID
    let weight: Double
}

extension DependencyValues {
    public var moneyPlus: MoneyPlusClient {
        get { self[MoneyPlusClient.self] }
        set { self[MoneyPlusClient.self] = newValue }
    }
}
