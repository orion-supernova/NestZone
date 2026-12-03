import ComposableArchitecture
import Foundation

/// "We have at home": the things already in the cupboard, so the week's list
/// does not send anybody out for flour that is in it. An item with no amount
/// means "we have some" and covers any amount a recipe asks for.
///
/// Reading is free; putting things in is Dinner Plus; taking them out never is.
@Reducer
public struct PantryFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        /// As the server last said.
        var stored: [PantryItem] = []
        public var isLoading = true
        public var loadFailed = false
        /// Things added on screen whose write has not landed. The live read
        /// does not have them until it does.
        var pending: [Pending] = []
        /// How many answers the live read has given, so a write can tell
        /// whether one has come in since it was sent.
        var updates = 0
        /// The shelf as drawn, sorted once when anything changes.
        public private(set) var items: [PantryItem] = []
        /// Things removed on screen whose write has not landed.
        var hidden: Set<PantryItemID> = []
        var clearing = false

        public var name = ""
        public var amount = ""
        public var unit = "pc"

        @Shared(.pro) public var pro: ProStatus
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID) { self.homeID = homeID }

        struct Pending: Equatable {
            var item: PantryItem
            /// `updates` when the write was sent.
            var sentAt: Int
            /// The write succeeded; the next live answer replaces this row.
            var confirmed = false
        }

        /// What the server has and what we just added, less what we just
        /// took out, by name.
        mutating func rebuild() {
            guard !clearing else { items = []; return }
            let have = Set(stored.map(\.nameKey))
            let extra = pending.map(\.item).filter { !have.contains($0.nameKey) }
            items = (stored + extra)
                .filter { !hidden.contains($0.id) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }

        /// What was typed, as an amount; nil is "some".
        var typedAmount: Double? {
            let text = amount.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            guard let value = Double(text), value > 0, value < 1_000_000 else { return nil }
            return value
        }

        var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
        public var canAdd: Bool { !trimmedName.isEmpty }
    }

    public enum Action: BindableAction {
        case task
        case itemsUpdated([PantryItem])
        case loadFailed(AppError)
        case addTapped
        case addConfirmed(PantryItemID)
        case addFailed(PantryItem, AppError)
        case removeTapped(PantryItemID)
        case removeFailed(PantryItemID, AppError)
        case clearTapped
        case clearFailed(AppError)
        case binding(BindingAction<State>)
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable { case confirmClear }
    }

    private enum CancelID { case items }

    @Dependency(\.mealPrep) var mealPrep
    @Dependency(\.paywall) var paywall

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .run { [homeID = state.homeID] send in
                    for try await items in mealPrep.pantry(homeID) {
                        await send(.itemsUpdated(items))
                    }
                } catch: { error, send in
                    await send(.loadFailed(AppError(error)))
                }
                .cancellable(id: CancelID.items, cancelInFlight: true)

            case let .itemsUpdated(items):
                state.isLoading = false
                state.loadFailed = false
                state.stored = items
                state.updates += 1
                // An add the server has answered is in this read (or the next
                // one, which is why a pending row waits for it).
                state.pending.removeAll { $0.confirmed }
                state.hidden.formIntersection(Set(items.map(\.id)))
                if state.clearing, items.isEmpty { state.clearing = false }
                state.rebuild()
                return .none

            case .loadFailed:
                state.isLoading = false
                state.loadFailed = state.stored.isEmpty
                return .none

            // Added at once; a failure takes it out again.
            case .addTapped:
                guard state.canAdd else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.mealPlanning) }
                }
                let qty = state.typedAmount
                let unit = qty == nil ? nil : state.unit
                let item = PantryItem(
                    id: PantryItemID("pending-\(UUID().uuidString)"),
                    name: state.trimmedName,
                    qty: qty,
                    unit: unit
                )
                state.pending.removeAll { $0.item.nameKey == item.nameKey }
                state.pending.append(.init(item: item, sentAt: state.updates))
                state.name = ""
                state.amount = ""
                state.rebuild()
                return .run { [homeID = state.homeID] send in
                    try await mealPrep.setPantry(homeID, item.name, item.qty, item.unit)
                    await send(.addConfirmed(item.id))
                } catch: { error, send in
                    await send(.addFailed(item, AppError(error)))
                }

            // Written. If the live read has already answered since it was sent,
            // the real row is there and the stand-in goes now; if not, it goes
            // with the first answer.
            case let .addConfirmed(id):
                guard let index = state.pending.firstIndex(where: { $0.item.id == id }) else { return .none }
                if state.updates > state.pending[index].sentAt {
                    state.pending.remove(at: index)
                } else {
                    state.pending[index].confirmed = true
                }
                state.rebuild()
                return .none

            case let .addFailed(item, error):
                state.pending.removeAll { $0.item.id == item.id }
                state.rebuild()
                // What was typed is put back, so nothing has to be written twice.
                if state.name.isEmpty {
                    state.name = item.name
                    state.amount = item.qty.map(PrepFormat.number) ?? ""
                }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .removeTapped(id):
                guard state.stored.contains(where: { $0.id == id }) else {
                    // Added a moment ago and not confirmed: never sent as a
                    // remove, it just goes.
                    state.pending.removeAll { $0.item.id == id }
                    state.rebuild()
                    return .none
                }
                state.hidden.insert(id)
                state.rebuild()
                return .run { send in
                    try await mealPrep.removePantry(id)
                } catch: { error, send in
                    await send(.removeFailed(id, AppError(error)))
                }

            case let .removeFailed(id, error):
                state.hidden.remove(id)
                state.rebuild()
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .clearTapped:
                guard !state.items.isEmpty else { return .none }
                state.alert = AlertState {
                    TextState(String(localized: L10n.pantryClearTitle))
                } actions: {
                    ButtonState(role: .destructive, action: .confirmClear) {
                        TextState(String(localized: L10n.pantryClearConfirm))
                    }
                    ButtonState(role: .cancel) {
                        TextState(String(localized: L10n.commonCancel))
                    }
                } message: {
                    TextState(String(localized: L10n.pantryClearMessage))
                }
                return .none

            case .alert(.presented(.confirmClear)):
                state.clearing = true
                state.rebuild()
                return .run { [homeID = state.homeID] send in
                    try await mealPrep.clearPantry(homeID)
                } catch: { error, send in
                    await send(.clearFailed(AppError(error)))
                }

            case let .clearFailed(error):
                state.clearing = false
                state.rebuild()
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}
