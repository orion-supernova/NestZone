import ComposableArchitecture
import ConvexMobile
import Foundation

/// The house's records: appliances, maintenance, contacts and the landlord
/// links (`assets`, `maintenance`, `contacts`, `issueShares`).
///
/// Every read is a live subscription. Every write that adds or edits is Plus
/// on the server (`issues`); removes and reads are free.
@DependencyClient
public struct RecordsClient: Sendable {
    public var assets: @Sendable (HomeID) -> AsyncThrowingStream<[HomeAsset], any Error> = { _ in .never }
    public var assetDetail: @Sendable (AssetID) -> AsyncThrowingStream<AssetDetail?, any Error> = { _ in .never }
    public var createAsset: @Sendable (HomeID, AssetFields, [IssuePhotoIDs]) async throws -> AssetID
    public var updateAsset: @Sendable (AssetID, AssetFields) async throws -> Void
    public var attachAssetPhotos: @Sendable (AssetID, [IssuePhotoIDs]) async throws -> Void
    public var removeAssetPhoto: @Sendable (AssetID, String) async throws -> Void
    public var removeAsset: @Sendable (AssetID) async throws -> Void
    /// Photos ride the problems' upload URL: one signed address per size.
    public var uploadPhoto: @Sendable (HomeID, IssuePhotoUpload) async throws -> IssuePhotoIDs

    public var maintenance: @Sendable (HomeID) -> AsyncThrowingStream<[MaintenanceJob], any Error> = { _ in .never }
    public var createJob: @Sendable (HomeID, MaintenanceFields) async throws -> MaintenanceID
    /// `reschedule` only when the repeat, the date or the zone changed: the
    /// server starts the schedule again from the date it is given.
    public var updateJob: @Sendable (MaintenanceID, MaintenanceFields, Bool) async throws -> Void
    public var markDone: @Sendable (MaintenanceID) async throws -> Void
    public var makeChore: @Sendable (MaintenanceID, UserID?) async throws -> Void
    public var removeJob: @Sendable (MaintenanceID) async throws -> Void

    public var contacts: @Sendable (HomeID) -> AsyncThrowingStream<[HomeContact], any Error> = { _ in .never }
    public var createContact: @Sendable (HomeID, ContactFields) async throws -> ContactID
    public var updateContact: @Sendable (ContactID, ContactFields) async throws -> Void
    public var removeContact: @Sendable (ContactID) async throws -> Void

    public var shares: @Sendable (HomeID) -> AsyncThrowingStream<[IssueShare], any Error> = { _ in .never }
    /// The address comes back once; only its hash is kept.
    public var createShare: @Sendable (HomeID, [IssueID], Bool, String?, Int) async throws -> CreatedShare
    public var revokeShare: @Sendable (IssueShareID) async throws -> Void
}

/// Sets `key` to `value`, nil included, which a plain subscript assignment
/// would read as "remove the key".
private func put(_ args: inout [String: ConvexEncodable?], _ key: String, _ value: ConvexEncodable?) {
    args.updateValue(value, forKey: key)
}

/// Text the person typed, or nil when it is only whitespace.
private func trimmed(_ text: String) -> String? {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? nil : value
}

extension AssetFields {
    /// All fields, every one of them present: an emptied field is `null`, which
    /// clears it, where leaving it out would keep the old value.
    fileprivate var editArguments: [String: ConvexEncodable?] {
        var args: [String: ConvexEncodable?] = [:]
        put(&args, "name", name.trimmingCharacters(in: .whitespacesAndNewlines))
        put(&args, "kind", kind.rawValue)
        put(&args, "brand", trimmed(brand))
        put(&args, "model", trimmed(model))
        put(&args, "serial", trimmed(serial))
        put(&args, "room", trimmed(room))
        put(&args, "boughtAt", boughtAt?.convexMillis)
        put(&args, "warrantyUntil", warrantyUntil?.convexMillis)
        put(&args, "price", price > 0 ? price.convexNumber : nil)
        put(&args, "currency", price > 0 ? (trimmed(currency) ?? Money.deviceDefault) : nil)
        put(&args, "manualUrl", trimmed(manualURL).map { $0.contains("://") ? $0 : "https://\($0)" })
        put(&args, "notes", trimmed(notes))
        return args
    }

    /// A create leaves out what is empty; the server has nothing to clear.
    fileprivate var createArguments: [String: ConvexEncodable?] {
        editArguments.filter { $0.value != nil }
    }
}

extension MaintenanceFields {
    fileprivate var everyArgument: [String: ConvexEncodable?] {
        ["unit": every.unit.rawValue, "n": every.n.convexNumber]
    }
}

extension RecordsClient: DependencyKey {
    public static let liveValue = RecordsClient(
        assets: { homeID in
            ConvexConnection.shared.subscribe(
                to: "assets:list", args: ["homeId": homeID], as: [HomeAsset].self
            )
        },
        assetDetail: { id in
            ConvexConnection.shared.subscribe(
                to: "assets:detail", args: ["id": id], as: AssetDetail?.self
            )
        },
        createAsset: { homeID, fields, photos in
            guard trimmed(fields.name) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorName))
            }
            var args = fields.createArguments
            args["homeId"] = homeID
            if !photos.isEmpty {
                args["photos"] = photos.map { $0.full as ConvexEncodable? }
                args["photoThumbs"] = photos.map { $0.thumbnail as ConvexEncodable? }
            }
            return try await ConvexConnection.shared.mutate(
                "assets:create", args: args, as: AssetID.self
            )
        },
        updateAsset: { id, fields in
            guard trimmed(fields.name) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorName))
            }
            var args = fields.editArguments
            args["id"] = id
            try await ConvexConnection.shared.mutate("assets:update", args: args)
        },
        attachAssetPhotos: { id, photos in
            guard !photos.isEmpty else { return }
            try await ConvexConnection.shared.mutate(
                "assets:attachPhotos",
                args: [
                    "id": id,
                    "photos": photos.map { $0.full as ConvexEncodable? },
                    "photoThumbs": photos.map { $0.thumbnail as ConvexEncodable? },
                ]
            )
        },
        removeAssetPhoto: { id, photo in
            try await ConvexConnection.shared.mutate(
                "assets:removePhoto", args: ["id": id, "photo": photo]
            )
        },
        removeAsset: { id in
            try await ConvexConnection.shared.mutate("assets:remove", args: ["id": id])
        },
        uploadPhoto: { homeID, photo in
            async let full = ConvexConnection.shared.upload(
                photo.full.data,
                contentType: photo.full.contentType,
                signedBy: "issues:uploadUrl",
                args: ["homeId": homeID]
            )
            async let thumbnail = ConvexConnection.shared.upload(
                photo.thumbnail.data,
                contentType: photo.thumbnail.contentType,
                signedBy: "issues:uploadUrl",
                args: ["homeId": homeID]
            )
            return try await IssuePhotoIDs(full: full, thumbnail: thumbnail)
        },

        maintenance: { homeID in
            ConvexConnection.shared.subscribe(
                to: "maintenance:list", args: ["homeId": homeID], as: [MaintenanceJob].self
            )
        },
        createJob: { homeID, fields in
            guard trimmed(fields.title) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorJobTitle))
            }
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "title": fields.title.trimmingCharacters(in: .whitespacesAndNewlines),
                "every": fields.everyArgument,
                "firstDue": fields.firstDue.convexMillis,
                "timeZone": TimeZone.current.identifier,
                "autoChore": fields.autoChore,
            ]
            if let asset = fields.assetID { args["assetId"] = asset }
            if let assignee = fields.assigneeID { args["assigneeId"] = assignee }
            if let notes = trimmed(fields.notes) { args["notes"] = notes }
            return try await ConvexConnection.shared.mutate(
                "maintenance:create", args: args, as: MaintenanceID.self
            )
        },
        updateJob: { id, fields, reschedule in
            guard trimmed(fields.title) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorJobTitle))
            }
            var args: [String: ConvexEncodable?] = [
                "id": id,
                "title": fields.title.trimmingCharacters(in: .whitespacesAndNewlines),
                "autoChore": fields.autoChore,
            ]
            if reschedule {
                args["every"] = fields.everyArgument
                args["nextDue"] = fields.firstDue.convexMillis
                args["timeZone"] = fields.timeZone ?? TimeZone.current.identifier
            }
            put(&args, "assetId", fields.assetID)
            put(&args, "assigneeId", fields.assigneeID)
            put(&args, "notes", trimmed(fields.notes))
            try await ConvexConnection.shared.mutate("maintenance:update", args: args)
        },
        markDone: { id in
            try await ConvexConnection.shared.mutate("maintenance:markDone", args: ["id": id])
        },
        makeChore: { id, assignee in
            var args: [String: ConvexEncodable?] = ["id": id]
            if let assignee { args["assignedTo"] = assignee }
            try await ConvexConnection.shared.mutate("maintenance:makeChore", args: args)
        },
        removeJob: { id in
            try await ConvexConnection.shared.mutate("maintenance:remove", args: ["id": id])
        },

        contacts: { homeID in
            ConvexConnection.shared.subscribe(
                to: "contacts:list", args: ["homeId": homeID], as: [HomeContact].self
            )
        },
        createContact: { homeID, fields in
            guard trimmed(fields.name) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorContactName))
            }
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "name": fields.name.trimmingCharacters(in: .whitespacesAndNewlines),
                "role": fields.role.rawValue,
            ]
            if let phone = trimmed(fields.phone) { args["phone"] = phone }
            if let email = trimmed(fields.email) { args["email"] = email }
            if let notes = trimmed(fields.notes) { args["notes"] = notes }
            if let rating = fields.rating { args["rating"] = rating.convexNumber }
            return try await ConvexConnection.shared.mutate(
                "contacts:create", args: args, as: ContactID.self
            )
        },
        updateContact: { id, fields in
            guard trimmed(fields.name) != nil else {
                throw AppError.validation(String(localized: L10n.recErrorContactName))
            }
            var args: [String: ConvexEncodable?] = [
                "id": id,
                "name": fields.name.trimmingCharacters(in: .whitespacesAndNewlines),
                "role": fields.role.rawValue,
            ]
            put(&args, "phone", trimmed(fields.phone))
            put(&args, "email", trimmed(fields.email))
            put(&args, "notes", trimmed(fields.notes))
            put(&args, "rating", fields.rating?.convexNumber)
            try await ConvexConnection.shared.mutate("contacts:update", args: args)
        },
        removeContact: { id in
            try await ConvexConnection.shared.mutate("contacts:remove", args: ["id": id])
        },

        shares: { homeID in
            ConvexConnection.shared.subscribe(
                to: "issueShares:list", args: ["homeId": homeID], as: [IssueShare].self
            )
        },
        createShare: { homeID, issueIDs, includeCosts, note, days in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "issueIds": issueIDs.map { $0 as ConvexEncodable? },
                "includeCosts": includeCosts,
                "days": days.convexNumber,
            ]
            if let note = trimmed(note ?? "") { args["note"] = note }
            return try await ConvexConnection.shared.mutate(
                "issueShares:create", args: args, as: CreatedShare.self
            )
        },
        revokeShare: { id in
            try await ConvexConnection.shared.mutate("issueShares:revoke", args: ["id": id])
        }
    )

    public static let testValue = RecordsClient()
}

extension DependencyValues {
    public var records: RecordsClient {
        get { self[RecordsClient.self] }
        set { self[RecordsClient.self] = newValue }
    }
}
