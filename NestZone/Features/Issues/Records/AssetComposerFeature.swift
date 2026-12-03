import ComposableArchitecture
import Foundation

/// Adding an appliance, or editing one.
///
/// The name and the kind are the whole of a new record; the make, the room, the
/// warranty and the manual fold under them, because what somebody has in front
/// of them is the machine, not its paperwork. Photos go up with a new one;
/// an existing one's photos are managed on its page, where they are on show.
@Reducer
public struct AssetComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable, Identifiable {
        public var homeID: HomeID
        public var editing: AssetDocument?
        public var fields = AssetFields()
        public var hasBought = false
        public var boughtAt = Date()
        public var hasWarranty = false
        public var warrantyUntil = Date().addingTimeInterval(365 * 24 * 3600)
        public var priceText = ""
        public var currency = CurrencyDefaults.preferred
        public var photos: [IssuePhotoUpload] = []
        public var isPreparingPhotos = false
        public var isSubmitting = false
        public var inlineError: String?
        public var shakes = 0
        public var showsMore = false

        public var id: String { editing?.id.rawValue ?? "new" }
        public var isEditing: Bool { editing != nil }
        public static let maxPhotos = 6

        public init(homeID: HomeID, editing: AssetDocument? = nil) {
            self.homeID = homeID
            self.editing = editing
            guard let editing else { return }
            fields.name = editing.name
            fields.kind = editing.kind
            fields.brand = editing.brand ?? ""
            fields.model = editing.model ?? ""
            fields.serial = editing.serial ?? ""
            fields.room = editing.room ?? ""
            fields.manualURL = editing.manualURL ?? ""
            fields.notes = editing.notes ?? ""
            if let bought = editing.boughtAt { hasBought = true; boughtAt = bought.date }
            if let warranty = editing.warrantyUntil {
                hasWarranty = true
                warrantyUntil = warranty.date
            }
            // The record's own currency wins, as a repair estimate's does.
            currency = editing.currency ?? currency
            if let price = editing.price, price > 0 {
                priceText = Money.editableText(price, currency: currency)
            }
            showsMore = true
        }

        public var canSubmit: Bool {
            !isSubmitting && !isPreparingPhotos
                && !fields.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        public var remainingPhotoSlots: Int { max(0, Self.maxPhotos - photos.count) }

        var payload: AssetFields {
            var out = fields
            out.boughtAt = hasBought ? boughtAt : nil
            out.warrantyUntil = hasWarranty ? warrantyUntil : nil
            out.price = Money.parse(priceText, currency: currency)
            out.currency = currency
            return out
        }
    }

    public enum Action: BindableAction {
        case submitTapped
        case photosPicked([Data])
        case photosPrepared([IssuePhotoUpload])
        case photoRemoved(Int)
        case moreToggled
        case saved(AssetID?)
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case saved(AssetID?)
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
                    state.inlineError = String(localized: L10n.recErrorName)
                    return .none
                }
                state.isSubmitting = true
                state.inlineError = nil
                let fields = state.payload
                if let id = state.editing?.id {
                    return .run { send in
                        try await records.updateAsset(id, fields)
                        await send(.saved(id))
                    } catch: { error, send in await send(.failed(AppError(error))) }
                }
                let homeID = state.homeID
                let photos = state.photos
                return .run { send in
                    // The pictures first, so the record is never written
                    // half-illustrated: a failed upload leaves the sheet, and
                    // everything typed into it, where it was.
                    var stored: [IssuePhotoIDs] = []
                    for photo in photos { stored.append(try await records.uploadPhoto(homeID, photo)) }
                    let id = try await records.createAsset(homeID, fields, stored)
                    await send(.saved(id))
                } catch: { error, send in await send(.failed(AppError(error))) }

            case let .photosPicked(images):
                guard !images.isEmpty else { return .none }
                state.isPreparingPhotos = true
                let room = state.remainingPhotoSlots
                return .run { send in
                    await send(.photosPrepared(RecordPhotos.encode(images, room: room)))
                }

            case let .photosPrepared(images):
                state.isPreparingPhotos = false
                state.photos.append(contentsOf: images.prefix(state.remainingPhotoSlots))
                return .none

            case let .photoRemoved(index):
                guard state.photos.indices.contains(index) else { return .none }
                state.photos.remove(at: index)
                return .none

            case .moreToggled:
                state.showsMore.toggle()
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
