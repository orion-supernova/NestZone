import Foundation

public enum MoneyFilesTable {}
public typealias MoneyFileID = ConvexID<MoneyFilesTable>

/// What a document hangs off: a bill (the invoice, the lease) or an expense
/// (a PDF receipt). The server keeps one table for both.
public enum MoneyFileParent: Hashable, Sendable {
    case expense(ExpenseID)
    case bill(BillID)

    /// The server's name for the kind.
    public var kind: String {
        switch self {
        case .expense: "expense"
        case .bill: "bill"
        }
    }

    public var rawID: String {
        switch self {
        case let .expense(id): id.rawValue
        case let .bill(id): id.rawValue
        }
    }
}

/// A document on a bill or an expense, with URLs the phone can open.
public struct MoneyFile: Decodable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case image, pdf }

    public let id: MoneyFileID
    /// The file's storage id: what a report and a hide are keyed on.
    public let storageID: String
    public let url: String?
    /// A small picture of it. A PDF attached without one has none.
    public let thumbURL: String?
    public let kind: Kind
    public let name: String?
    public let size: Int
    public let pages: Int?
    public let uploadedBy: UserID?
    /// Whether this person may take it off, as the server decides.
    public let canRemove: Bool

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case storageID = "file"
        case kind = "type"
        case url, thumbUrl, name, size, pages, uploadedBy, canRemove
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(MoneyFileID.self, forKey: .id)
        storageID = try c.decode(String.self, forKey: .storageID)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        thumbURL = try c.decodeIfPresent(String.self, forKey: .thumbUrl)
        // Anything this build does not know is opened as a file, not drawn.
        kind = c.decodeLenient(Kind.self, forKey: .kind, default: .pdf)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        size = c.decodeNumber(forKey: .size)
        pages = c.decodeNumberIfPresent(forKey: .pages)
        uploadedBy = try c.decodeIfPresent(UserID.self, forKey: .uploadedBy)
        canRemove = (try? c.decodeIfPresent(Bool.self, forKey: .canRemove)) ?? false
    }

    public init(
        id: MoneyFileID,
        storageID: String,
        url: String? = nil,
        thumbURL: String? = nil,
        kind: Kind = .image,
        name: String? = nil,
        size: Int = 0,
        pages: Int? = nil,
        uploadedBy: UserID? = nil,
        canRemove: Bool = false
    ) {
        self.id = id
        self.storageID = storageID
        self.url = url
        self.thumbURL = thumbURL
        self.kind = kind
        self.name = name
        self.size = size
        self.pages = pages
        self.uploadedBy = uploadedBy
        self.canRemove = canRemove
    }

    /// "1.2 MB", for the tile and the viewer.
    public var sizeText: String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

/// How many documents one bill or expense keeps. The server's own number
/// (`MAX_MONEY_FILES`); it refuses past it whatever this says.
public enum MoneyFileLimits {
    public static let perParent = 6
    /// A PDF's ceiling, the server's `MAX_PDF_BYTES`.
    public static let pdfBytes = 20 * 1024 * 1024
}
