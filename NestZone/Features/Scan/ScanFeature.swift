import ComposableArchitecture
import Foundation
import UIKit

/// The scanner: a picture of a receipt or a bill, read on the phone, checked
/// over, and added.
///
/// It writes nothing itself. The review fills in the ordinary expense or bill
/// composer and sends that composer's own save, so the upload of the picture,
/// the Plus gate, the server's split and every refusal behave as they do from
/// the composer sheet.
@Reducer
public struct ScanFeature: Sendable {
    public enum Step: Equatable, Sendable {
        case camera, reading, review
    }

    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var members: IdentifiedArrayOf<User>
        public var currentUserID: UserID?
        public var currency: String
        public var knownCurrencies: [String]
        public var kind: ScanParser.Kind
        public var step: Step = .camera
        /// The picture being read, or the one the review was filled from.
        public var picture: Data?
        /// What was read; `nil` when the person chose to type it in.
        public var draft: ScanDraft?
        public var expense: ExpenseComposerFeature.State?
        public var bill: BillComposerFeature.State?
        /// The shopping list's open things, to offer ticking what was bought.
        public var openItems: [ShoppingItem] = []
        public var ticksList = true

        public init(
            homeID: HomeID, members: IdentifiedArrayOf<User>, currentUserID: UserID?,
            currency: String, knownCurrencies: [String], kind: ScanParser.Kind = .receipt
        ) {
            self.homeID = homeID
            self.members = members
            self.currentUserID = currentUserID
            self.currency = currency
            self.knownCurrencies = knownCurrencies
            self.kind = kind
        }

        public var isSaving: Bool { expense?.isSubmitting == true || bill?.isSubmitting == true }

        /// Open shopping items a line of this receipt names.
        public var bought: [ShoppingItem] {
            guard let lines = draft?.lines, !lines.isEmpty, expense != nil else { return [] }
            return openItems.filter { item in
                lines.contains { ScanParser.names($0.name, item: item.name) }
            }
        }

        /// Lines can be made somebody's own only when they fit inside the
        /// total: otherwise the rest would be shared out below nothing.
        public var linesAreAssignable: Bool {
            guard let expense, !expense.items.isEmpty else { return false }
            return expense.items.reduce(0) { $0 + $1.amount } <= expense.amountMinor
        }

        public var canAdd: Bool {
            if let expense {
                return expense.canSubmit && expense.preview.allSatisfy { $0.amount >= 0 }
            }
            return bill?.canSubmit == true
        }
    }

    public enum Action: BindableAction {
        case task
        case shoppingLoaded([ShoppingItem])
        case kindSelected(ScanParser.Kind)
        case pictureTaken(Data)
        case read(ScanDraft, receipt: IssuePhotoUpload?, document: MoneyFileUpload?)
        case typeItTapped
        case retakeTapped
        case addTapped
        case doneTapped
        case closeTapped
        case expense(ExpenseComposerFeature.Action)
        case bill(BillComposerFeature.Action)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case close
            case saved(ScanParser.Kind)
        }
    }

    private enum CancelID { case reading, shopping }

    @Dependency(\.shopping) var shopping
    @Dependency(\.continuousClock) var clock

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                let home = state.homeID
                return .run { send in
                    for try await items in shopping.byHome(home) {
                        await send(.shoppingLoaded(items.filter { !$0.isPurchased }))
                    }
                } catch: { _, _ in }
                    .cancellable(id: CancelID.shopping, cancelInFlight: true)

            case let .shoppingLoaded(items):
                state.openItems = items
                return .none

            case let .kindSelected(kind):
                state.kind = kind
                return .none

            case let .pictureTaken(data):
                // A picked photo can arrive late, after "Type it in" or a
                // first picture: it must not write over what is on screen.
                guard state.step == .camera else { return .none }
                state.picture = data
                state.step = .reading
                let kind = state.kind
                return .run { send in
                    // Long enough for the light to cross the paper once.
                    async let beat: Void = clock.sleep(for: .seconds(1.2))
                    let work = Task.detached(priority: .userInitiated) {
                        () -> (ScanDraft, IssuePhotoUpload?, MoneyFileUpload?) in
                        guard let image = IssuePhoto.upright(data) else { return (ScanDraft(), nil, nil) }
                        let rows = await ReceiptReader.read([image])
                        return (
                            ScanParser.parse(rows: rows, kind: kind),
                            kind == .receipt ? ReceiptPhotoEncoding.encode(image) : nil,
                            kind == .bill ? MoneyFileEncoding.photo(image) : nil
                        )
                    }
                    let (draft, receipt, document) = await work.value
                    try await beat
                    await send(.read(draft, receipt: receipt, document: document))
                }
                .cancellable(id: CancelID.reading, cancelInFlight: true)

            case let .read(draft, receipt, document):
                state.draft = draft
                state.fill(from: draft, receipt: receipt, document: document)
                state.step = .review
                return .none

            case .typeItTapped:
                state.picture = nil
                state.draft = nil
                state.fill(from: ScanDraft(), receipt: nil, document: nil)
                state.step = .review
                return .none

            case .retakeTapped:
                state.picture = nil
                state.draft = nil
                state.expense = nil
                state.bill = nil
                state.step = .camera
                return .cancel(id: CancelID.reading)

            case .addTapped:
                guard state.canAdd else { return .none }
                return state.bill != nil ? .send(.bill(.submitTapped)) : .send(.expense(.submitTapped))

            case .expense(.delegate(.saved)):
                return .merge(tick(state), .send(.delegate(.saved(.receipt))))

            case .bill(.delegate(.saved)):
                return .send(.delegate(.saved(.bill)))

            // The composer wrote the thing but not all that came with it, and
            // says so; this is the way out without saving a second one.
            case .doneTapped:
                return .merge(tick(state), .send(.delegate(.saved(state.bill != nil ? .bill : .receipt))))

            case .closeTapped:
                return .send(.delegate(.close))

            case .expense, .bill, .binding, .delegate:
                return .none
            }
        }
        .ifLet(\.expense, action: \.expense) { ExpenseComposerFeature() }
        .ifLet(\.bill, action: \.bill) { BillComposerFeature() }
    }

    /// Ticks what the receipt paid for, if the person left that on.
    private func tick(_ state: State) -> Effect<Action> {
        let bought = state.ticksList ? state.bought.map(\.id) : []
        guard !bought.isEmpty else { return .none }
        return .run { _ in
            // On a task of its own: leaving the scanner must not cancel a
            // tick the person asked for. Nothing is drawn from it here, so a
            // failed one leaves nothing to undo.
            let ticking = Task {
                for id in bought { try? await shopping.setPurchased(id, true) }
            }
            await ticking.value
        }
    }
}

extension ScanFeature.State {
    /// Puts what was read into the composer. What was not read stays empty.
    mutating func fill(from draft: ScanDraft, receipt: IssuePhotoUpload?, document: MoneyFileUpload?) {
        let code = ScanParser.currency(of: draft, house: currency)
        let digits = Money.fractionDigits(for: code)
        func minor(_ hundredths: Int) -> Int {
            digits == 0 ? hundredths / 100 : digits == 3 ? hundredths * 10 : hundredths
        }
        let total = draft.total.map { Money.editableText(minor($0), currency: code) } ?? ""

        switch kind {
        case .receipt:
            var composer = ExpenseComposerFeature.State(
                homeID: homeID, members: members, currentUserID: currentUserID,
                currency: code, knownCurrencies: knownCurrencies
            )
            composer.title = draft.merchant ?? ""
            composer.amountText = total
            if let date = draft.date { composer.spentAt = date }
            // The server takes 200 lines at most (`MAX_ITEMS`); a longer receipt
            // is kept whole as its total rather than split with some missing.
            let lines = draft.lines.count <= 200 ? draft.lines : []
            composer.items = lines.map { ExpenseItem(name: $0.name, amount: minor($0.amount)) }
            if let receipt { composer.receiptShots = [receipt] }
            expense = composer
            bill = nil
        case .bill:
            var composer = BillComposerFeature.State(
                homeID: homeID, members: members, currency: code, knownCurrencies: knownCurrencies
            )
            composer.title = draft.merchant ?? ""
            composer.amountText = total
            if let due = draft.dueDate { composer.dueDate = due }
            if let document { composer.documents.pending = [document] }
            bill = composer
            expense = nil
        }
    }
}
