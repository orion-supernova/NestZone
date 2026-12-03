import ComposableArchitecture
import Foundation

/// A job that comes round: the boiler service, the extractor filter, the smoke
/// alarm batteries. What it is, how often, when it is first due, and which
/// appliance and housemate it belongs to.
@Reducer
public struct MaintenanceComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable, Identifiable {
        public var homeID: HomeID
        public var members: IdentifiedArrayOf<User>
        public var currentUserID: UserID?
        public var editing: MaintenanceJob?
        public var fields = MaintenanceFields()
        /// The appliances to pick from, live.
        public var assets: [HomeAsset] = []
        public var isSubmitting = false
        public var inlineError: String?
        public var shakes = 0

        public var id: String { editing?.id.rawValue ?? "new" }
        public var isEditing: Bool { editing != nil }

        /// The repeats most jobs are, one tap each.
        public static let presets: [Repeat] = [
            Repeat(unit: .month, n: 1), Repeat(unit: .month, n: 3),
            Repeat(unit: .month, n: 6), Repeat(unit: .year, n: 1),
        ]

        public init(
            homeID: HomeID,
            members: IdentifiedArrayOf<User>,
            currentUserID: UserID?,
            editing: MaintenanceJob? = nil,
            assetID: AssetID? = nil
        ) {
            self.homeID = homeID
            self.members = members
            self.currentUserID = currentUserID
            self.editing = editing
            // Tomorrow morning: a job is rarely due in the next hour.
            let calendar = Calendar.current
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
            fields.firstDue = calendar.date(
                bySettingHour: 9, minute: 0, second: 0, of: tomorrow
            ) ?? tomorrow
            fields.assetID = assetID
            if let editing {
                fields.title = editing.title
                fields.every = editing.every
                fields.firstDue = editing.nextDue.date
                fields.assetID = editing.assetID
                fields.assigneeID = editing.assignee
                fields.notes = editing.notes ?? ""
                fields.autoChore = editing.autoChore
                fields.timeZone = editing.timeZone
            }
        }

        public var canSubmit: Bool {
            !isSubmitting && !fields.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        /// Whether saving moves the schedule: only a new repeat or date does.
        var reschedules: Bool {
            guard let editing else { return false }
            return editing.every != fields.every || editing.nextDue.date != fields.firstDue
        }

        public var orderedMembers: [User] {
            members.sorted { lhs, rhs in
                if lhs.id == currentUserID { return true }
                if rhs.id == currentUserID { return false }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                    == .orderedAscending
            }
        }
    }

    public enum Action: BindableAction {
        case task
        case assetsUpdated([HomeAsset])
        case repeatTapped(Repeat)
        case unitTapped(EveryUnit)
        case assetTapped(AssetID?)
        case assigneeTapped(UserID?)
        case submitTapped
        case saved(MaintenanceID?)
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case saved(MaintenanceID?)
        }
    }

    private enum CancelID { case assets }

    @Dependency(\.records) var records
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            if !pro.isPro, case .submitTapped = action {
                return .run { _ in paywall.request(.issues) }
            }
            switch action {
            case .task:
                let homeID = state.homeID
                return .run { send in
                    for try await assets in records.assets(homeID) {
                        await send(.assetsUpdated(assets))
                    }
                } catch: { _, _ in }
                .cancellable(id: CancelID.assets, cancelInFlight: true)

            case let .assetsUpdated(assets):
                if assets != state.assets { state.assets = assets }
                return .none

            case let .repeatTapped(every):
                state.fields.every = every
                return .none

            case let .unitTapped(unit):
                state.fields.every.unit = unit
                return .none

            case let .assetTapped(id):
                state.fields.assetID = state.fields.assetID == id ? nil : id
                return .none

            case let .assigneeTapped(id):
                state.fields.assigneeID = state.fields.assigneeID == id ? nil : id
                return .none

            case .submitTapped:
                guard state.canSubmit else {
                    state.shakes += 1
                    state.inlineError = String(localized: L10n.recErrorJobTitle)
                    return .none
                }
                state.isSubmitting = true
                state.inlineError = nil
                let fields = state.fields
                let homeID = state.homeID
                let editing = state.editing?.id
                let reschedules = state.reschedules
                return .run { send in
                    if let editing {
                        try await records.updateJob(editing, fields, reschedules)
                        await send(.saved(editing))
                    } else {
                        await send(.saved(try await records.createJob(homeID, fields)))
                    }
                } catch: { error, send in await send(.failed(AppError(error))) }

            case let .saved(id):
                state.isSubmitting = false
                return .send(.delegate(.saved(id)))

            case let .failed(error):
                state.isSubmitting = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                state.shakes += 1
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}
