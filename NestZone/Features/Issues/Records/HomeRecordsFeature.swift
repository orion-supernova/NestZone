import ComposableArchitecture
import Foundation

/// The Home face of Problems: the house's appliances, what has to be done to it
/// on a schedule, and who to call.
///
/// A child of `IssuesFeature`, started the first time the face is shown: the
/// four live reads cost nothing for a person who never opens it, and the board
/// does not wait on them. Each section is its own read, so a late contacts
/// answer does not hold the appliances back.
@Reducer
public struct HomeRecordsFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        public var members: IdentifiedArrayOf<User> = []

        public var assets: IdentifiedArrayOf<HomeAsset> = []
        public var jobs: IdentifiedArrayOf<MaintenanceJob> = []
        public var contacts: IdentifiedArrayOf<HomeContact> = []
        public var shares: IdentifiedArrayOf<IssueShare> = []
        public var hasLoadedAssets = false
        public var hasLoadedJobs = false
        public var hasLoadedContacts = false

        /// Jobs ticked off whose answer has not come back yet, with the due
        /// date they had. The tick shows at once; the live read brings the
        /// next date and the entry goes when the date has moved (or the write
        /// failed, which puts the row back itself).
        public var ticked: [MaintenanceID: Timestamp] = [:]

        @Presents public var assetComposer: AssetComposerFeature.State?
        @Presents public var jobComposer: MaintenanceComposerFeature.State?
        @Presents public var contactComposer: ContactComposerFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?
        /// The contact whose card is open.
        public var openContact: OpenContact?

        public struct OpenContact: Equatable, Identifiable, Sendable {
            public var id: ContactID
        }

        public init(homeID: HomeID, currentUserID: UserID? = nil) {
            self.homeID = homeID
            self.currentUserID = currentUserID
        }

        public var isEmpty: Bool { assets.isEmpty && jobs.isEmpty && contacts.isEmpty }
        public var hasLoaded: Bool { hasLoadedAssets && hasLoadedJobs && hasLoadedContacts }

        /// Soonest first, in the three bands the list is drawn in.
        public func jobs(in bucket: MaintenanceJob.Bucket, now: Date = Date()) -> [MaintenanceJob] {
            jobs.filter { $0.bucket(now: now) == bucket }
                .sorted { $0.nextDue != $1.nextDue ? $0.nextDue < $1.nextDue : $0.id.rawValue < $1.id.rawValue }
        }

        /// The three bands the jobs are drawn in, empty ones left out.
        public var jobBands: [JobBand] {
            let now = Date()
            var bands: [JobBand] = []
            for bucket in MaintenanceJob.Bucket.allCases {
                let rows = jobs(in: bucket, now: now)
                if !rows.isEmpty { bands.append(JobBand(bucket: bucket, jobs: rows)) }
            }
            return bands
        }

        public struct JobBand: Identifiable {
            public let bucket: MaintenanceJob.Bucket
            public let jobs: [MaintenanceJob]
            public var id: Int { bucket.rawValue }
        }

        /// Who is who, for a job's "assigned to".
        public var names: [UserID: String] {
            var result = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.displayName) })
            if let currentUserID { result[currentUserID] = String(localized: L10n.issuesYou) }
            return result
        }
    }

    public enum Action: BindableAction {
        case task
        case assetsUpdated([HomeAsset])
        case jobsUpdated([MaintenanceJob])
        case contactsUpdated([HomeContact])
        case sharesUpdated([IssueShare])
        case loadFailed(AppError)

        case addAssetTapped
        case addJobTapped
        case addContactTapped
        case assetTapped(AssetID)
        case jobTapped(MaintenanceID)
        case contactTapped(ContactID)
        case editContactTapped(ContactID)
        case deleteContactTapped(ContactID)
        case deleteContactFailed(HomeContact, Int, AppError)
        case presentContactEditor(ContactID)

        case markDoneTapped(MaintenanceID)
        case markDoneFailed(MaintenanceID, AppError)

        case revokeShareTapped(IssueShareID)
        case revokeShareFailed(IssueShare, Int, AppError)

        case binding(BindingAction<State>)
        case assetComposer(PresentationAction<AssetComposerFeature.Action>)
        case jobComposer(PresentationAction<MaintenanceComposerFeature.Action>)
        case contactComposer(PresentationAction<ContactComposerFeature.Action>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {}

        public enum Delegate: Equatable {
            case openAsset(AssetID)
            case openMaintenance(MaintenanceID)
        }
    }

    private enum CancelID { case assets, jobs, contacts, shares, handoff }

    /// Roughly one sheet dismissal: a sheet presented in the action that
    /// dismisses another is dropped.
    private static let unwind: Duration = .milliseconds(350)

    @Dependency(\.records) var records
    @Dependency(\.paywall) var paywall
    @Dependency(\.continuousClock) var clock
    /// Reading is free; adding, editing and ticking ask for the paywall.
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
                // Started each time the face appears: the view's task ends when
                // it goes, and `cancelInFlight` makes a restart safe. What was
                // loaded stays, so a return shows rows at once.
                let homeID = state.homeID
                return .merge(
                    .run { send in
                        for try await rows in records.assets(homeID) { await send(.assetsUpdated(rows)) }
                    } catch: { error, send in await send(.loadFailed(AppError(error))) }
                    .cancellable(id: CancelID.assets, cancelInFlight: true),
                    .run { send in
                        for try await rows in records.maintenance(homeID) { await send(.jobsUpdated(rows)) }
                    } catch: { error, send in await send(.loadFailed(AppError(error))) }
                    .cancellable(id: CancelID.jobs, cancelInFlight: true),
                    .run { send in
                        for try await rows in records.contacts(homeID) { await send(.contactsUpdated(rows)) }
                    } catch: { error, send in await send(.loadFailed(AppError(error))) }
                    .cancellable(id: CancelID.contacts, cancelInFlight: true),
                    .run { send in
                        for try await rows in records.shares(homeID) { await send(.sharesUpdated(rows)) }
                    } catch: { _, _ in }
                    .cancellable(id: CancelID.shares, cancelInFlight: true)
                )

            // Live pushes land far more often than the data changes; compare
            // before writing so an identical one invalidates nothing.
            case let .assetsUpdated(rows):
                let incoming = IdentifiedArray(rows, uniquingIDsWith: { first, _ in first })
                if incoming != state.assets { state.assets = incoming }
                state.hasLoadedAssets = true
                return .none

            case let .jobsUpdated(rows):
                let incoming = IdentifiedArray(rows, uniquingIDsWith: { first, _ in first })
                if incoming != state.jobs { state.jobs = incoming }
                state.hasLoadedJobs = true
                // A tick is over once the date it was made against has moved
                // on, or the job is gone.
                let settled = state.ticked.filter { id, was in
                    incoming[id: id].map { $0.nextDue != was } ?? true
                }
                for id in settled.keys { state.ticked[id] = nil }
                return .none

            case let .contactsUpdated(rows):
                let incoming = IdentifiedArray(rows, uniquingIDsWith: { first, _ in first })
                if incoming != state.contacts { state.contacts = incoming }
                state.hasLoadedContacts = true
                return .none

            case let .sharesUpdated(rows):
                let incoming = IdentifiedArray(rows, uniquingIDsWith: { first, _ in first })
                if incoming != state.shares { state.shares = incoming }
                return .none

            case let .loadFailed(error):
                // A read that has not answered must not leave the screen on a
                // skeleton for ever.
                state.hasLoadedAssets = true
                state.hasLoadedJobs = true
                state.hasLoadedContacts = true
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // MARK: Adding

            case .addAssetTapped:
                state.assetComposer = AssetComposerFeature.State(homeID: state.homeID)
                return .none

            case .addJobTapped:
                state.jobComposer = MaintenanceComposerFeature.State(
                    homeID: state.homeID,
                    members: state.members,
                    currentUserID: state.currentUserID
                )
                return .none

            case .addContactTapped:
                state.contactComposer = ContactComposerFeature.State(homeID: state.homeID)
                return .none

            case .assetComposer(.presented(.delegate(.saved))):
                state.assetComposer = nil
                return .none

            case .jobComposer(.presented(.delegate(.saved))):
                state.jobComposer = nil
                return .none

            case .contactComposer(.presented(.delegate(.saved))):
                state.contactComposer = nil
                return .none

            // MARK: Opening

            case let .assetTapped(id):
                return .send(.delegate(.openAsset(id)))

            case let .jobTapped(id):
                return .send(.delegate(.openMaintenance(id)))

            case let .contactTapped(id):
                state.openContact = State.OpenContact(id: id)
                return .none

            // Close the card, wait out its dismissal, then present the editor.
            case let .editContactTapped(id):
                guard state.contacts[id: id] != nil else { return .none }
                state.openContact = nil
                return .run { send in
                    try await clock.sleep(for: Self.unwind)
                    await send(.presentContactEditor(id))
                }
                .cancellable(id: CancelID.handoff, cancelInFlight: true)

            case let .presentContactEditor(id):
                guard let contact = state.contacts[id: id] else { return .none }
                state.contactComposer = ContactComposerFeature.State(
                    homeID: state.homeID, editing: contact
                )
                return .none

            // The card has already asked ("Delete?" is its own dialog). The
            // person is gone from the list at once and a failure carries them
            // back to where they were.
            case let .deleteContactTapped(id):
                guard let index = state.contacts.index(id: id) else { return .none }
                let contact = state.contacts[index]
                state.contacts.remove(id: id)
                state.openContact = nil
                return .run { send in
                    try await records.removeContact(id)
                } catch: { error, send in
                    await send(.deleteContactFailed(contact, index, AppError(error)))
                }

            case let .deleteContactFailed(contact, index, error):
                state.contacts.insert(contact, at: min(index, state.contacts.count))
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // MARK: Ticking a job off

            case let .markDoneTapped(id):
                guard let job = state.jobs[id: id], state.ticked[id] == nil else { return .none }
                state.ticked[id] = job.nextDue
                return .run { _ in
                    try await records.markDone(id)
                } catch: { error, send in
                    await send(.markDoneFailed(id, AppError(error)))
                }

            case let .markDoneFailed(id, error):
                state.ticked[id] = nil
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // MARK: Landlord links

            case let .revokeShareTapped(id):
                guard let index = state.shares.index(id: id) else { return .none }
                let share = state.shares[index]
                state.shares.remove(id: id)
                return .run { _ in
                    try await records.revokeShare(id)
                } catch: { error, send in
                    await send(.revokeShareFailed(share, index, AppError(error)))
                }

            case let .revokeShareFailed(share, index, error):
                state.shares.insert(share, at: min(index, state.shares.count))
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .assetComposer, .jobComposer, .contactComposer, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$assetComposer, action: \.assetComposer) { AssetComposerFeature() }
        .ifLet(\.$jobComposer, action: \.jobComposer) { MaintenanceComposerFeature() }
        .ifLet(\.$contactComposer, action: \.contactComposer) { ContactComposerFeature() }
        .ifLet(\.$alert, action: \.alert)
    }

    /// What a house without Plus is asked to upgrade for.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .addAssetTapped, .addJobTapped, .addContactTapped, .editContactTapped, .markDoneTapped: true
        default: false
        }
    }
}
