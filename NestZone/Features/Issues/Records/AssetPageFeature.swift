import ComposableArchitecture
import Foundation

/// One appliance as a screen of its own: its photos, its facts and warranty, the
/// problems it has had and what they cost, and the jobs that keep it going.
///
/// Opened by `Route.assetDetail` from the Home face, from a problem that names
/// it, or from a warranty notification. It reads `assets:detail`, which rolls
/// the repair history and the spend up on the server, so the total can never
/// disagree with the rows under it.
@Reducer
public struct AssetPageFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var assetID: AssetID
        public var members: IdentifiedArrayOf<User> = []
        public var detail: AssetDetail?
        public var isLoading = true
        public var isGone = false
        /// Photos on their way up, as a count: the bytes are in flight and
        /// nothing draws them until the server answers with a URL.
        public var uploading = 0
        var manual: WebPage?

        @Presents public var edit: AssetComposerFeature.State?
        @Presents public var jobComposer: MaintenanceComposerFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?
        @Presents public var confirm: ConfirmationDialogState<Action.Confirm>?
        @Presents public var report: ReportFeature.State?
        public var notice: ReportNotice?

        public init(homeID: HomeID, currentUserID: UserID?, assetID: AssetID) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.assetID = assetID
        }

        public var asset: AssetDocument? { detail?.asset }
        public static let maxPhotos = 6
        public var photoRoom: Int { max(0, Self.maxPhotos - (asset?.photos.count ?? 0) - uploading) }
    }

    public enum Action: BindableAction {
        case task
        case detailUpdated(AssetDetail?)
        case membersUpdated([User])
        case loadFailed(AppError)

        case editTapped
        case addJobTapped
        case manualTapped
        case jobTapped(MaintenanceID)
        case repairTapped(IssueID)

        case photosPicked([Data])
        /// A Plus control tapped in a house without Plus.
        case lockedTapped
        case photosEncoded([IssuePhotoUpload])
        case photosFinished
        case photosFailed(AppError)
        case removePhotoTapped(String)
        case removePhotoFailed([AssetPhoto], AppError)
        case reportPhotoTapped(String)
        case noticeExpired

        case deleteTapped
        case deleteFailed(AppError)

        case binding(BindingAction<State>)
        case edit(PresentationAction<AssetComposerFeature.Action>)
        case jobComposer(PresentationAction<MaintenanceComposerFeature.Action>)
        case alert(PresentationAction<Alert>)
        case confirm(PresentationAction<Confirm>)
        case report(PresentationAction<ReportFeature.Action>)
        case delegate(Delegate)

        public enum Alert: Equatable {}
        public enum Confirm: Equatable { case delete }

        public enum Delegate: Equatable {
            case openMaintenance(MaintenanceID)
            case openIssue(IssueID)
        }
    }

    private enum CancelID { case detail, members, notice }

    @Dependency(\.records) var records
    @Dependency(\.homes) var homes
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.paywall) var paywall
    @Dependency(\.continuousClock) var clock
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            if !pro.isPro, Self.writes(action) {
                return .run { _ in paywall.request(.issues) }
            }
            switch action {
            case .lockedTapped:
                return .run { _ in paywall.request(.issues) }

            case .task:
                let id = state.assetID
                let homeID = state.homeID
                return .merge(
                    .run { send in
                        for try await detail in records.assetDetail(id) {
                            await send(.detailUpdated(detail))
                        }
                    } catch: { error, send in await send(.loadFailed(AppError(error))) }
                    .cancellable(id: CancelID.detail, cancelInFlight: true),
                    .run { send in
                        for try await members in homes.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.members, cancelInFlight: true)
                )

            case let .detailUpdated(detail):
                state.isLoading = false
                guard let detail else {
                    state.isGone = true
                    state.detail = nil
                    return .none
                }
                state.isGone = false
                if detail != state.detail { state.detail = detail }
                return .none

            case let .membersUpdated(users):
                let incoming = IdentifiedArray(uniqueElements: users)
                if incoming != state.members { state.members = incoming }
                state.jobComposer?.members = incoming
                return .none

            case let .loadFailed(error):
                state.isLoading = false
                guard state.detail == nil else { return .none }
                state.isGone = true
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .editTapped:
                guard let asset = state.asset else { return .none }
                state.edit = AssetComposerFeature.State(homeID: state.homeID, editing: asset)
                return .none

            case .addJobTapped:
                state.jobComposer = MaintenanceComposerFeature.State(
                    homeID: state.homeID,
                    members: state.members,
                    currentUserID: state.currentUserID,
                    assetID: state.assetID
                )
                return .none

            case .manualTapped:
                if let url = state.asset?.manualLink { state.manual = WebPage(url: url) }
                return .none

            case let .jobTapped(id):
                return .send(.delegate(.openMaintenance(id)))

            case let .repairTapped(id):
                return .send(.delegate(.openIssue(id)))

            case .edit(.presented(.delegate(.saved))):
                state.edit = nil
                return .none

            case .jobComposer(.presented(.delegate(.saved))):
                state.jobComposer = nil
                return .none

            // MARK: Photos

            case let .photosPicked(images):
                guard !images.isEmpty, state.photoRoom > 0 else { return .none }
                let room = state.photoRoom
                state.uploading += min(images.count, room)
                return .run { send in
                    await send(.photosEncoded(RecordPhotos.encode(images, room: room)))
                }

            case let .photosEncoded(photos):
                let id = state.assetID
                let homeID = state.homeID
                return .run { send in
                    var stored: [IssuePhotoIDs] = []
                    for photo in photos { stored.append(try await records.uploadPhoto(homeID, photo)) }
                    try await records.attachAssetPhotos(id, stored)
                    await send(.photosFinished)
                } catch: { error, send in await send(.photosFailed(AppError(error))) }

            case .photosFinished:
                state.uploading = 0
                return .none

            case let .photosFailed(error):
                state.uploading = 0
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // Gone at once; a refusal carries the pictures back.
            case let .removePhotoTapped(storageID):
                guard let before = state.detail?.asset.photos else { return .none }
                state.detail?.asset.photos.removeAll { $0.id == storageID }
                let id = state.assetID
                return .run { _ in
                    try await records.removeAssetPhoto(id, storageID)
                } catch: { error, send in
                    await send(.removePhotoFailed(before, AppError(error)))
                }

            case let .removePhotoFailed(photos, error):
                state.detail?.asset.photos = photos
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .reportPhotoTapped(storageID):
                state.report = ReportFeature.State(subject: ReportSubject(
                    kind: .assetPhoto,
                    targetID: storageID,
                    assetID: state.assetID
                ))
                return .none

            case let .report(.presented(.delegate(.reported(outcome)))):
                let hidden = state.report?.subject.targetID
                state.report = nil
                state.notice = ReportNotice(outcome)
                return .merge(
                    .run { _ in
                        if let hidden { await ModerationDirectory.shared.hidePhoto(hidden) }
                    },
                    .run { send in
                        try await clock.sleep(for: ReportNotice.linger)
                        await send(.noticeExpired)
                    }
                    .cancellable(id: CancelID.notice, cancelInFlight: true)
                )

            case .noticeExpired:
                state.notice = nil
                return .none

            // MARK: Deleting

            case .deleteTapped:
                guard let name = state.asset?.name else { return .none }
                state.confirm = ConfirmationDialogState {
                    TextState(String(localized: L10n.recAssetDeleteTitle(name)))
                } actions: {
                    ButtonState(role: .destructive, action: .delete) {
                        TextState(String(localized: L10n.commonDelete))
                    }
                    ButtonState(role: .cancel) { TextState(String(localized: L10n.commonCancel)) }
                } message: {
                    TextState(String(localized: L10n.recAssetDeleteMessage))
                }
                return .none

            case .confirm(.presented(.delete)):
                let id = state.assetID
                return .run { _ in
                    try await records.removeAsset(id)
                    await dismiss()
                } catch: { error, send in await send(.deleteFailed(AppError(error))) }

            case let .deleteFailed(error):
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .edit, .jobComposer, .alert, .confirm, .report, .delegate:
                return .none
            }
        }
        .ifLet(\.$edit, action: \.edit) { AssetComposerFeature() }
        .ifLet(\.$jobComposer, action: \.jobComposer) { MaintenanceComposerFeature() }
        .ifLet(\.$alert, action: \.alert)
        .ifLet(\.$confirm, action: \.confirm)
        .ifLet(\.$report, action: \.report) { ReportFeature() }
    }

    static func writes(_ action: Action) -> Bool {
        switch action {
        case .editTapped, .addJobTapped, .photosPicked: true
        default: false
        }
    }
}
