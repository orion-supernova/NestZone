import ComposableArchitecture
import Foundation

/// A read-only link to chosen open problems, for somebody outside the house: the
/// landlord, the agent, the insurer.
///
/// The address is shown once, when it is made: the server keeps only a hash.
/// So the sheet makes the link and opens the share sheet in the same breath,
/// and keeps the address on screen until it is closed, for sharing again.
@Reducer
public struct IssueShareFeature: Sendable {
    @ObservableState
    public struct State: Equatable, Identifiable {
        public struct Item: Equatable, Identifiable, Sendable {
            public var id: IssueID
            public var title: String

            public init(id: IssueID, title: String) {
                self.id = id
                self.title = title
            }
        }

        public var homeID: HomeID
        public var items: [Item]
        public var includeCosts = false
        public var note = ""
        public var days = 30
        public var isCreating = false
        public var created: CreatedShare?
        public var inlineError: String?
        public var shakes = 0

        public var id: String { items.map(\.id.rawValue).joined(separator: ",") }

        /// A link lasts a week, a month or a quarter: the server takes 1 to 90.
        public static let dayChoices = [7, 30, 90]
        public static let maxNote = 300

        public init(homeID: HomeID, items: [Item]) {
            self.homeID = homeID
            self.items = items
        }

        public var canCreate: Bool { !isCreating && !items.isEmpty }
        public var url: URL? { created.flatMap { URL(string: $0.url) } }
    }

    public enum Action: BindableAction {
        case createTapped
        case created(CreatedShare)
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable { case finished }
    }

    @Dependency(\.records) var records
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            if !pro.isPro, case .createTapped = action {
                return .run { _ in paywall.request(.issues) }
            }
            switch action {
            case .createTapped:
                guard state.canCreate else { return .none }
                state.isCreating = true
                state.inlineError = nil
                let homeID = state.homeID
                let ids = state.items.map(\.id)
                let costs = state.includeCosts
                let note = String(state.note.prefix(State.maxNote))
                let days = state.days
                return .run { send in
                    let share = try await records.createShare(homeID, ids, costs, note, days)
                    await send(.created(share))
                } catch: { error, send in await send(.failed(AppError(error))) }

            case let .created(share):
                state.isCreating = false
                state.created = share
                return .none

            case let .failed(error):
                state.isCreating = false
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
