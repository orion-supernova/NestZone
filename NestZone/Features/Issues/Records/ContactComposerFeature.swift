import ComposableArchitecture
import Foundation

/// Adding somebody to the book, or editing them. People the house calls, not
/// people who sign in: nothing here is anybody's account.
@Reducer
public struct ContactComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable, Identifiable {
        public var homeID: HomeID
        public var editing: HomeContact?
        public var fields = ContactFields()
        public var isSubmitting = false
        public var inlineError: String?
        public var shakes = 0

        public var id: String { editing?.id.rawValue ?? "new" }
        public var isEditing: Bool { editing != nil }

        public init(homeID: HomeID, editing: HomeContact? = nil, role: ContactRole = .plumber) {
            self.homeID = homeID
            self.editing = editing
            if let editing {
                fields.name = editing.name
                fields.role = editing.role
                fields.phone = editing.phone ?? ""
                fields.email = editing.email ?? ""
                fields.notes = editing.notes ?? ""
                fields.rating = editing.rating
            } else {
                fields.role = role
            }
        }

        public var canSubmit: Bool {
            !isSubmitting && !fields.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public enum Action: BindableAction {
        case submitTapped
        case ratingSelected(Int?)
        case saved(ContactID?)
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case saved(ContactID?)
        }
    }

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
            case .submitTapped:
                guard state.canSubmit else {
                    state.shakes += 1
                    state.inlineError = String(localized: L10n.recErrorContactName)
                    return .none
                }
                state.isSubmitting = true
                state.inlineError = nil
                let fields = state.fields
                let homeID = state.homeID
                let editing = state.editing?.id
                return .run { send in
                    if let editing {
                        try await records.updateContact(editing, fields)
                        await send(.saved(editing))
                    } else {
                        await send(.saved(try await records.createContact(homeID, fields)))
                    }
                } catch: { error, send in await send(.failed(AppError(error))) }

            case let .ratingSelected(rating):
                state.fields.rating = rating
                return .none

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
