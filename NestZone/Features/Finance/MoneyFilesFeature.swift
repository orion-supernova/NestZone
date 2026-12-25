import ComposableArchitecture
import Foundation

/// The documents on one bill or expense: photos, scans and PDFs.
///
/// One feature for every place that keeps them, so the bill editor and the
/// expense page cannot drift apart. With a `parent` it reads them live and
/// every pick goes straight up. Without one (a bill or expense not saved yet)
/// picks wait in `pending`, and the composer sends them once it has an id
/// (`MoneyFilesClient.add`).
@Reducer
public struct MoneyFilesFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var parent: MoneyFileParent?

        public var files: [MoneyFile] = []
        /// Picked for something that has no id yet.
        public var pending: [MoneyFileUpload] = []
        /// Documents on their way up, drawn as placeholders.
        public var uploading = 0
        public var isEncoding = false
        /// Taken off by this person, hidden before the server agrees.
        public var removed: Set<MoneyFileID> = []
        /// Reported by this person just now, by storage id.
        public var reported: Set<String> = []
        public var viewing: MoneyFileID?
        /// Asked for from the viewer, presented once the viewer has gone: a sheet
        /// raised in the action that closes a cover can be dropped.
        public var reportAfterViewer: MoneyFileID?
        /// Why a pick did not land, said under the strip.
        public var notice: String?
        @Presents public var report: ReportFeature.State?

        public init(homeID: HomeID, parent: MoneyFileParent? = nil) {
            self.homeID = homeID
            self.parent = parent
        }

        /// What is drawn: one taken off or reported is gone at once.
        public var shown: [MoneyFile] {
            files.filter { !removed.contains($0.id) && !reported.contains($0.storageID) }
        }

        /// A pick is being read or is on its way up. Saving now would leave it
        /// behind, so a composer waits for it.
        public var isBusy: Bool { isEncoding || uploading > 0 }

        /// How many more this bill or expense will take.
        public var room: Int {
            max(0, MoneyFileLimits.perParent - shown.count - pending.count - uploading)
        }
    }

    public enum Action: BindableAction {
        case task
        case filesUpdated([MoneyFile])
        case encodingBegan
        /// What a pick came to, and how many of it were too large or unreadable.
        case encoded([MoneyFileUpload], tooLarge: Int, unreadable: Int)
        case uploaded(Int)
        case uploadFailed(Int, AppError)
        case pendingRemoved(MoneyFileUpload.ID)
        case removeTapped(MoneyFileID)
        case removeFailed(MoneyFileID, AppError)
        case reportTapped(MoneyFileID)
        case viewerDismissed
        case report(PresentationAction<ReportFeature.Action>)
        case binding(BindingAction<State>)
    }

    private enum CancelID: Hashable { case files(String) }

    @Dependency(\.moneyFiles) var moneyFiles

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                guard let parent = state.parent else { return .none }
                return .run { send in
                    for try await files in moneyFiles.files(parent) {
                        await send(.filesUpdated(files))
                    }
                } catch: { _, _ in
                    // A read that ended (the thing went, or the house did)
                    // leaves what was drawn; the page's own read says so.
                }
                .cancellable(id: CancelID.files(parent.rawID), cancelInFlight: true)

            case let .filesUpdated(files):
                state.files = files
                // A mask only matters while the server still has the row.
                state.removed.formIntersection(Set(files.map(\.id)))
                if let viewing = state.viewing, !state.shown.contains(where: { $0.id == viewing }) {
                    state.viewing = nil
                }
                return .none

            case .encodingBegan:
                state.isEncoding = true
                state.notice = nil
                return .none

            case let .encoded(uploads, tooLarge, unreadable):
                state.isEncoding = false
                let batch = Array(uploads.prefix(state.room))
                if tooLarge > 0 {
                    state.notice = String(localized: L10n.mfTooLarge)
                } else if unreadable > 0 {
                    state.notice = String(localized: L10n.mfUnreadable)
                } else if batch.count < uploads.count {
                    state.notice = String(localized: L10n.mfFull(MoneyFileLimits.perParent))
                }
                guard !batch.isEmpty else { return .none }
                guard let parent = state.parent else {
                    state.pending.append(contentsOf: batch)
                    return .none
                }
                state.uploading += batch.count
                let homeID = state.homeID
                return .run { send in
                    // On a task of its own, so closing the sheet or leaving the
                    // page does not cancel an upload the person has asked for.
                    let upload = Task { try await moneyFiles.add(homeID, parent, batch) }
                    try await upload.value
                    await send(.uploaded(batch.count))
                } catch: { error, send in
                    await send(.uploadFailed(batch.count, AppError(error)))
                }

            case let .uploaded(count):
                // The placeholders go when the answer does; the live read has
                // the rows, or brings them a moment later.
                state.uploading = max(0, state.uploading - count)
                return .none

            case let .uploadFailed(count, error):
                state.uploading = max(0, state.uploading - count)
                if !error.isSilent { state.notice = error.errorDescription }
                return .none

            case let .pendingRemoved(id):
                state.pending.removeAll { $0.id == id }
                return .none

            case let .removeTapped(id):
                state.removed.insert(id)
                state.viewing = nil
                return .run { _ in
                    try await moneyFiles.remove(id)
                } catch: { error, send in
                    await send(.removeFailed(id, AppError(error)))
                }

            case let .removeFailed(id, error):
                // Nothing changed on the server, so no push will bring it back.
                state.removed.remove(id)
                if !error.isSilent { state.notice = error.errorDescription }
                return .none

            case let .reportTapped(id):
                state.reportAfterViewer = id
                state.viewing = nil
                return .none

            case .viewerDismissed:
                guard let id = state.reportAfterViewer else { return .none }
                state.reportAfterViewer = nil
                guard let file = state.files.first(where: { $0.id == id }) else { return .none }
                state.report = ReportFeature.State(
                    subject: ReportSubject(kind: .moneyFile, targetID: file.storageID)
                )
                return .none

            case .report(.presented(.delegate(.reported))):
                // Hidden from this person at once, whatever the server answered.
                if let subject = state.report?.subject { state.reported.insert(subject.targetID) }
                state.report = nil
                return .none

            case .binding, .report:
                return .none
            }
        }
        .ifLet(\.$report, action: \.report) { ReportFeature() }
    }
}
