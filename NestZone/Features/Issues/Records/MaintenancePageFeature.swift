import ComposableArchitecture
import Foundation

/// One recurring job as a screen of its own, opened from the Home face, from an
/// appliance, or from the "maintenance is due" notification.
///
/// There is no per-job read: `maintenance:list` is one live query for the whole
/// house, so the page finds its job in it, the way the problem page finds its
/// problem on the board.
@Reducer
public struct MaintenancePageFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var jobID: MaintenanceID
        public var members: IdentifiedArrayOf<User> = []
        public var job: MaintenanceJob?
        public var isLoading = true
        public var isGone = false
        /// The due date a tick was made against, until the live read moves it.
        public var tickedFrom: Timestamp?
        /// A chore was asked for and its answer has not come back.
        public var isMakingChore = false
        /// Bumped on the person's own tick, for the haptic.
        public var ticks = 0

        @Presents public var edit: MaintenanceComposerFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?
        @Presents public var confirm: ConfirmationDialogState<Action.Confirm>?

        public init(homeID: HomeID, currentUserID: UserID?, jobID: MaintenanceID) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.jobID = jobID
        }

        public var names: [UserID: String] {
            var result = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.displayName) })
            if let currentUserID { result[currentUserID] = String(localized: L10n.issuesYou) }
            return result
        }
    }

    public enum Action: BindableAction {
        case task
        case jobsUpdated([MaintenanceJob])
        case membersUpdated([User])
        case loadFailed(AppError)

        case markDoneTapped
        case markDoneFailed(AppError)
        case makeChoreTapped
        case choreFinished
        case choreFailed(AppError)
        case editTapped
        case openAssetTapped
        case deleteTapped
        case deleteFailed(AppError)

        case binding(BindingAction<State>)
        case edit(PresentationAction<MaintenanceComposerFeature.Action>)
        case alert(PresentationAction<Alert>)
        case confirm(PresentationAction<Confirm>)
        case delegate(Delegate)

        public enum Alert: Equatable {}
        public enum Confirm: Equatable { case delete }

        public enum Delegate: Equatable {
            case openAsset(AssetID)
        }
    }

    private enum CancelID { case jobs, members }

    @Dependency(\.records) var records
    @Dependency(\.homes) var homes
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            if !pro.isPro, Self.writes(action) {
                return .run { _ in paywall.request(.issues) }
            }
            switch action {
            case .task:
                let homeID = state.homeID
                return .merge(
                    .run { send in
                        for try await jobs in records.maintenance(homeID) { await send(.jobsUpdated(jobs)) }
                    } catch: { error, send in await send(.loadFailed(AppError(error))) }
                    .cancellable(id: CancelID.jobs, cancelInFlight: true),
                    .run { send in
                        for try await members in homes.members(homeID) { await send(.membersUpdated(members)) }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.members, cancelInFlight: true)
                )

            case let .jobsUpdated(jobs):
                state.isLoading = false
                guard let job = jobs.first(where: { $0.id == state.jobID }) else {
                    state.isGone = true
                    state.job = nil
                    return .none
                }
                state.isGone = false
                if job != state.job { state.job = job }
                if let from = state.tickedFrom, from != job.nextDue { state.tickedFrom = nil }
                if state.isMakingChore, job.taskID != nil { state.isMakingChore = false }
                return .none

            case let .membersUpdated(users):
                let incoming = IdentifiedArray(uniqueElements: users)
                if incoming != state.members { state.members = incoming }
                state.edit?.members = incoming
                return .none

            case let .loadFailed(error):
                state.isLoading = false
                guard state.job == nil else { return .none }
                state.isGone = true
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // The tick shows at once; a refusal takes it back.
            case .markDoneTapped:
                guard let job = state.job, state.tickedFrom == nil else { return .none }
                state.tickedFrom = job.nextDue
                state.ticks += 1
                let id = job.id
                return .run { _ in
                    try await records.markDone(id)
                } catch: { error, send in await send(.markDoneFailed(AppError(error))) }

            case let .markDoneFailed(error):
                state.tickedFrom = nil
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .makeChoreTapped:
                guard let job = state.job, job.taskID == nil, !state.isMakingChore else { return .none }
                state.isMakingChore = true
                let id = job.id
                return .run { send in
                    try await records.makeChore(id, nil)
                    await send(.choreFinished)
                } catch: { error, send in await send(.choreFailed(AppError(error))) }

            case .choreFinished:
                // The live read brings the chore; until it does the button
                // keeps saying so rather than offering a second one.
                return .none

            case let .choreFailed(error):
                state.isMakingChore = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .editTapped:
                guard let job = state.job else { return .none }
                state.edit = MaintenanceComposerFeature.State(
                    homeID: state.homeID,
                    members: state.members,
                    currentUserID: state.currentUserID,
                    editing: job
                )
                return .none

            case .openAssetTapped:
                guard let id = state.job?.assetID else { return .none }
                return .send(.delegate(.openAsset(id)))

            case .edit(.presented(.delegate(.saved))):
                state.edit = nil
                return .none

            case .deleteTapped:
                guard let title = state.job?.title else { return .none }
                state.confirm = ConfirmationDialogState {
                    TextState(String(localized: L10n.recJobDeleteTitle(title)))
                } actions: {
                    ButtonState(role: .destructive, action: .delete) {
                        TextState(String(localized: L10n.commonDelete))
                    }
                    ButtonState(role: .cancel) { TextState(String(localized: L10n.commonCancel)) }
                } message: {
                    TextState(String(localized: L10n.recJobDeleteMessage))
                }
                return .none

            case .confirm(.presented(.delete)):
                let id = state.jobID
                return .run { _ in
                    try await records.removeJob(id)
                    await dismiss()
                } catch: { error, send in await send(.deleteFailed(AppError(error))) }

            case let .deleteFailed(error):
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .edit, .alert, .confirm, .delegate:
                return .none
            }
        }
        .ifLet(\.$edit, action: \.edit) { MaintenanceComposerFeature() }
        .ifLet(\.$alert, action: \.alert)
        .ifLet(\.$confirm, action: \.confirm)
    }

    static func writes(_ action: Action) -> Bool {
        switch action {
        case .markDoneTapped, .makeChoreTapped, .editTapped: true
        default: false
        }
    }
}
