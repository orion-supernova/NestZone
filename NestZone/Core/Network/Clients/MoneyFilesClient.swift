import ComposableArchitecture
import ConvexMobile
import Foundation

/// Documents on a bill or an expense (`moneyFiles.ts`): photos, scans and
/// PDFs. The read is a live subscription; a document is uploaded straight to
/// storage and only its id reaches a mutation.
@DependencyClient
public struct MoneyFilesClient: Sendable {
    /// `moneyFiles:forParent`, live. Empty once the bill or expense has gone.
    public var files: @Sendable (MoneyFileParent)
        -> AsyncThrowingStream<[MoneyFile], any Error> = { _ in .never }
    /// Uploads each document (and its small copy) and attaches them in one
    /// write. Throws when the server had no room for all of them, so a
    /// document left out is said and never passed over.
    public var add: @Sendable (HomeID, MoneyFileParent, [MoneyFileUpload]) async throws -> Void
    public var remove: @Sendable (MoneyFileID) async throws -> Void
}

extension MoneyFilesClient: DependencyKey {
    public static let liveValue = MoneyFilesClient(
        files: { parent in
            ConvexConnection.shared.subscribe(
                to: "moneyFiles:forParent",
                args: ["parent": parent.kind, "parentId": parent.rawID],
                as: [MoneyFile].self
            )
        },
        add: { homeID, parent, uploads in
            guard !uploads.isEmpty else { return }
            var entries: [ConvexEncodable?] = []
            for upload in uploads {
                async let file = ConvexConnection.shared.upload(
                    upload.file.data,
                    contentType: upload.file.contentType,
                    signedBy: "moneyFiles:uploadUrl",
                    args: ["homeId": homeID]
                )
                var thumb: String?
                if let small = upload.thumbnail {
                    // The small copy is a nicety: a document is never lost
                    // because its thumbnail would not go up.
                    thumb = try? await ConvexConnection.shared.upload(
                        small.data,
                        contentType: small.contentType,
                        signedBy: "moneyFiles:uploadUrl",
                        args: ["homeId": homeID]
                    )
                }
                entries.append(MoneyFileArgs(
                    file: try await file,
                    thumb: thumb,
                    name: upload.name,
                    pages: upload.pages.map(Double.init)
                ))
            }
            let answer = try await ConvexConnection.shared.mutate(
                "moneyFiles:attach",
                args: ["parent": parent.kind, "parentId": parent.rawID, "files": entries],
                as: MoneyFilesAttached.self
            )
            if answer.added < uploads.count { throw AppError.refused(.tooMany) }
        },
        remove: { id in
            try await ConvexConnection.shared.mutate("moneyFiles:remove", args: ["id": id])
        }
    )

    public static let testValue = MoneyFilesClient()
}

extension DependencyValues {
    public var moneyFiles: MoneyFilesClient {
        get { self[MoneyFilesClient.self] }
        set { self[MoneyFilesClient.self] = newValue }
    }
}

/// How many documents `moneyFiles:attach` kept.
private struct MoneyFilesAttached: Decodable, Sendable {
    let added: Int

    enum CodingKeys: String, CodingKey { case added }

    init(from decoder: any Decoder) throws {
        added = try decoder.container(keyedBy: CodingKeys.self).decodeNumber(forKey: .added)
    }
}

/// One entry of `moneyFiles:attach`. Optionals are left out when absent, and
/// the page count goes as a float because `v.number()` is one.
private struct MoneyFileArgs: Encodable, ConvexEncodable {
    let file: String
    let thumb: String?
    let name: String?
    let pages: Double?
}
