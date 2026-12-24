import ComposableArchitecture
import Foundation

/// One expense as a screen of its own (`Route.expenseDetail`): who paid, the
/// split, the receipts, the lines, what it paid for in the shop, whether it
/// repeats, and the house talking about it.
///
/// Opened from the ledger, from search and from a push (`expense:<id>`). Every
/// read is live (`finance:detail`, `expenseComments:list`); every write is
/// optimistic and owns its rollback, because a failed write changes nothing on
/// the server and no push is coming to say so.
@Reducer
public struct ExpensePageFeature: Sendable {
    /// A comment sent and not yet answered by the live list.
    public struct PendingComment: Equatable, Identifiable, Sendable {
        public let id: UUID
        public let body: String
    }

    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var expenseID: ExpenseID
        public var members: IdentifiedArrayOf<User> = []
        public var detail: ExpenseDetail?
        public var comments: [ExpenseComment] = []
        public var isGone = false

        // Comments: the composer, and what is in flight.
        public var draft = ""
        public var pending: [PendingComment] = []
        public var editingComment: ExpenseCommentID?
        public var editedBodies: [ExpenseCommentID: String] = [:]
        public var removedComments: Set<ExpenseCommentID> = []
        public var reportedComments: Set<ExpenseCommentID> = []

        // Receipts.
        public var uploadingReceipts = 0
        public var removedReceipts: Set<String> = []
        public var viewingReceipt: Int?
        /// Its documents: a PDF receipt, an invoice. Photos stay above.
        public var documents: MoneyFilesFeature.State

        public var isPlus: Bool { pro.isPro }
        @Shared(.pro) var pro: ProStatus

        @Presents public var compose: ExpenseComposerFeature.State?
        @Presents public var report: ReportFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, currentUserID: UserID?, expenseID: ExpenseID) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.expenseID = expenseID
            self.documents = MoneyFilesFeature.State(homeID: homeID, parent: .expense(expenseID))
        }

        public func name(for id: UserID?) -> String {
            guard let id else { return String(localized: L10n.issuesSomeone) }
            if id == currentUserID { return String(localized: L10n.issuesYou) }
            return members[id: id]?.displayName ?? String(localized: L10n.issuesSomeone)
        }

        /// The receipts still drawn: one taken off is gone at once.
        public var receipts: [ReceiptPhoto] {
            (detail?.receipts ?? []).filter { !removedReceipts.contains($0.id) }
        }

        /// The comments to draw: the server's, with this person's edits and
        /// removals laid over them, minus ones they reported.
        public var visibleComments: [ExpenseComment] {
            comments.compactMap { comment in
                guard !removedComments.contains(comment.id),
                      !reportedComments.contains(comment.id) else { return nil }
                var shown = comment
                if let edited = editedBodies[comment.id] { shown.body = edited }
                return shown
            }
        }

        public var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        /// Who may take a receipt off: the one who attached it, whoever wrote
        /// the expense, or a payer. The server decides; this only decides
        /// whether to offer.
        public func canRemove(_ photo: ReceiptPhoto) -> Bool {
            guard let me = currentUserID, let detail else { return false }
            return photo.uploadedBy == me
                || detail.expense.createdBy == me
                || detail.payers.contains { $0.userID == me }
        }
    }

    public enum Action: BindableAction {
        case task
        case detailUpdated(ExpenseDetail?)
        case commentsUpdated([ExpenseComment])
        case membersUpdated([User])
        case loadFailed(AppError)
        case writeFailed(AppError)

        case editTapped
        case deleteTapped

        case sendTapped
        case commentSent(UUID)
        case commentFailed(UUID, AppError)
        case editCommentTapped(ExpenseCommentID)
        case editCommentSaved(ExpenseCommentID, String)
        case editCommentFailed(ExpenseCommentID, String, AppError)
        case removeCommentTapped(ExpenseCommentID)
        case removeCommentFailed(ExpenseCommentID, AppError)
        case reportCommentTapped(ExpenseCommentID)

        case receiptsPicked([IssuePhotoUpload])
        case receiptUploaded
        case receiptFailed(AppError)
        case removeReceiptTapped(String)
        case removeReceiptFailed(String, AppError)
        case reportReceiptTapped(String)

        case repeatChosen(RecurrenceCycle)
        case pauseRepeatTapped(RecurrenceID)
        case resumeRepeatTapped(RecurrenceID)
        case stopRepeatTapped(RecurrenceID)

        case eventTapped(EventID)
        case issueTapped(IssueID)

        case binding(BindingAction<State>)
        case compose(PresentationAction<ExpenseComposerFeature.Action>)
        case report(PresentationAction<ReportFeature.Action>)
        case documents(MoneyFilesFeature.Action)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable { case confirmDelete }

        public enum Delegate: Equatable {
            case openEvent(EventID, CalendarDay)
            case openIssue(IssueID)
        }
    }

    static let commentLimit = 1000

    private enum CancelID { case detail, comments, members }

    @Dependency(\.moneyPlus) var moneyPlus
    @Dependency(\.finance) var finance
    @Dependency(\.homes) var homes
    @Dependency(\.paywall) var paywall
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.uuid) var uuid

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.documents, action: \.documents) { MoneyFilesFeature() }
        Reduce { state, action in
            switch action {
            case .task:
                let homeID = state.homeID
                let id = state.expenseID
                return .merge(
                    .run { send in
                        for try await detail in moneyPlus.detail(id) {
                            await send(.detailUpdated(detail))
                        }
                    } catch: { error, send in
                        await send(.loadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.detail, cancelInFlight: true),
                    .run { send in
                        for try await rows in moneyPlus.comments(id) {
                            await send(.commentsUpdated(rows))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.comments, cancelInFlight: true),
                    .run { send in
                        for try await members in homes.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.members, cancelInFlight: true)
                )

            case let .detailUpdated(detail):
                state.detail = detail
                state.isGone = detail == nil
                // What the server now lists is no longer "removed locally".
                let live = Set(detail?.receipts.map(\.id) ?? [])
                state.removedReceipts.formIntersection(live)
                return .none

            case let .commentsUpdated(rows):
                state.comments = rows
                let live = Set(rows.map(\.id))
                state.removedComments.formIntersection(live)
                state.editedBodies = state.editedBodies.filter { id, body in
                    live.contains(id) && rows.first { $0.id == id }?.body != body
                }
                // A pending comment that now appears in the list is its echo.
                let me = state.currentUserID
                state.pending.removeAll { pending in
                    rows.contains { $0.authorID == me && $0.body == pending.body }
                }
                return .none

            case let .membersUpdated(users):
                state.members = IdentifiedArray(uniqueElements: users)
                return .none

            case let .loadFailed(error):
                guard state.detail == nil else { return .none }
                state.isGone = true
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .writeFailed(error):
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // MARK: Edit and delete

            case .editTapped:
                guard let expense = state.detail?.expense else { return .none }
                state.compose = ExpenseComposerFeature.State(
                    homeID: state.homeID,
                    members: state.members,
                    currentUserID: state.currentUserID,
                    currency: expense.currency,
                    knownCurrencies: [expense.currency],
                    editing: expense
                )
                return .none

            case .compose(.presented(.delegate(.saved))):
                state.compose = nil
                return .none

            case let .compose(.presented(.delegate(.deleteRequested(id)))):
                guard id == state.expenseID else { return .none }
                state.compose = nil
                return .send(.deleteTapped)

            case .deleteTapped:
                state.alert = AlertState {
                    TextState(String(localized: L10n.mpDeleteTitle))
                } actions: {
                    ButtonState(role: .destructive, action: .confirmDelete) {
                        TextState(String(localized: L10n.commonDelete))
                    }
                    ButtonState(role: .cancel) { TextState(String(localized: L10n.commonCancel)) }
                } message: {
                    TextState(String(localized: L10n.mpDeleteMessage))
                }
                return .none

            case .alert(.presented(.confirmDelete)):
                let id = state.expenseID
                return .run { send in
                    try await finance.removeExpense(id)
                    await dismiss()
                } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            // MARK: Comments

            case .sendTapped:
                let body = String(state.draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.commentLimit))
                guard !body.isEmpty else { return .none }
                let id = state.expenseID
                if let editing = state.editingComment {
                    state.editingComment = nil
                    state.draft = ""
                    return .send(.editCommentSaved(editing, body))
                }
                let token = uuid()
                state.pending.append(PendingComment(id: token, body: body))
                state.draft = ""
                return .run { send in
                    try await moneyPlus.addComment(id, body)
                    await send(.commentSent(token))
                } catch: { error, send in
                    await send(.commentFailed(token, AppError(error)))
                }

            case .commentSent:
                // Kept until the live list echoes it; nothing to do.
                return .none

            case let .commentFailed(token, error):
                // Put the words back where they were typed.
                if let lost = state.pending.first(where: { $0.id == token }) {
                    if state.draft.isEmpty { state.draft = lost.body }
                    state.pending.removeAll { $0.id == token }
                }
                return .send(.writeFailed(error))

            case let .editCommentTapped(id):
                guard let comment = state.comments.first(where: { $0.id == id }) else { return .none }
                state.editingComment = id
                state.draft = state.editedBodies[id] ?? comment.body
                return .none

            case let .editCommentSaved(id, body):
                guard state.comments.contains(where: { $0.id == id }) else { return .none }
                state.editedBodies[id] = body
                return .run { send in
                    try await moneyPlus.editComment(id, body)
                } catch: { error, send in
                    await send(.editCommentFailed(id, body, AppError(error)))
                }

            case let .editCommentFailed(id, body, error):
                state.editedBodies[id] = nil
                // Put the words back where they were typed.
                if state.draft.isEmpty { state.draft = body; state.editingComment = id }
                return .send(.writeFailed(error))

            case let .removeCommentTapped(id):
                state.removedComments.insert(id)
                return .run { send in
                    try await moneyPlus.removeComment(id)
                } catch: { error, send in
                    await send(.removeCommentFailed(id, AppError(error)))
                }

            case let .removeCommentFailed(id, error):
                state.removedComments.remove(id)
                return .send(.writeFailed(error))

            case let .reportCommentTapped(id):
                guard let comment = state.comments.first(where: { $0.id == id }) else { return .none }
                state.report = ReportFeature.State(
                    subject: ReportSubject(
                        kind: .expenseComment, targetID: id.rawValue, expenseID: state.expenseID
                    ),
                    preview: comment.body
                )
                return .none

            // MARK: Receipts

            case let .receiptsPicked(photos):
                guard !photos.isEmpty else { return .none }
                let room = max(0, 4 - state.receipts.count - state.uploadingReceipts)
                let batch = Array(photos.prefix(room))
                guard !batch.isEmpty else { return .none }
                state.uploadingReceipts += batch.count
                let homeID = state.homeID
                let id = state.expenseID
                return .run { send in
                    var ids: [IssuePhotoIDs] = []
                    for photo in batch { ids.append(try await moneyPlus.uploadReceipt(homeID, photo)) }
                    try await moneyPlus.attachReceipts(id, ids)
                    await send(.receiptUploaded)
                } catch: { error, send in
                    await send(.receiptFailed(AppError(error)))
                }

            case .receiptUploaded:
                state.uploadingReceipts = 0
                return .none

            case let .receiptFailed(error):
                state.uploadingReceipts = 0
                return .send(.writeFailed(error))

            case let .removeReceiptTapped(id):
                state.removedReceipts.insert(id)
                state.viewingReceipt = nil
                let expenseID = state.expenseID
                return .run { send in
                    try await moneyPlus.removeReceipt(expenseID, id)
                } catch: { error, send in
                    await send(.removeReceiptFailed(id, AppError(error)))
                }

            case let .removeReceiptFailed(id, error):
                state.removedReceipts.remove(id)
                return .send(.writeFailed(error))

            case let .reportReceiptTapped(id):
                state.viewingReceipt = nil
                state.report = ReportFeature.State(subject: ReportSubject(
                    kind: .expenseReceipt, targetID: id, expenseID: state.expenseID
                ))
                return .none

            case let .report(.presented(.delegate(.reported))):
                // Hidden from this person at once, whatever the server answered.
                if let subject = state.report?.subject {
                    switch subject.kind {
                    case .expenseReceipt:
                        state.removedReceipts.insert(subject.targetID)
                        let target = subject.targetID
                        state.report = nil
                        return .run { _ in
                            await MainActor.run { ModerationDirectory.shared.hidePhoto(target) }
                        }
                    default:
                        state.reportedComments.insert(ExpenseCommentID(rawValue: subject.targetID))
                    }
                }
                state.report = nil
                return .none

            // MARK: Repeating

            case let .repeatChosen(cycle):
                guard state.isPlus else {
                    return .run { _ in paywall.request(.finance) }
                }
                let id = state.expenseID
                let day = state.detail.map { Calendar.current.component(.day, from: $0.expense.spentAt.date) }
                return .run { send in
                    try await moneyPlus.setRecurrence(id, cycle, cycle == .weekly ? nil : day)
                } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .pauseRepeatTapped(id):
                return .run { send in try await moneyPlus.pauseRecurrence(id) } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .resumeRepeatTapped(id):
                guard state.isPlus else { return .run { _ in paywall.request(.finance) } }
                return .run { send in try await moneyPlus.resumeRecurrence(id) } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .stopRepeatTapped(id):
                return .run { send in try await moneyPlus.removeRecurrence(id) } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .eventTapped(id):
                let day = state.detail.map { CalendarDay($0.expense.spentAt.date) } ?? CalendarDay(Date())
                return .send(.delegate(.openEvent(id, day)))

            case let .issueTapped(id):
                return .send(.delegate(.openIssue(id)))

            case .binding, .compose, .report, .alert, .delegate, .documents:
                return .none
            }
        }
        .ifLet(\.$compose, action: \.compose) { ExpenseComposerFeature() }
        .ifLet(\.$report, action: \.report) { ReportFeature() }
    }
}
