import Foundation

// The house's records: what is in it (appliances and fixtures), what has to be
// done to it on a schedule (maintenance), who to call (contacts), and the
// read-only links a landlord is sent. Part of Problems, so Plus to write and
// free to read.
//
// A problem names an appliance and a contact; the link is the whole repair
// history. Rolled-up figures arrive computed (`assets:detail`), as everywhere
// else in the module, because the phone does not hold the ledger.

public enum AssetsTable {}
public enum MaintenanceTable {}
public enum ContactsTable {}
public enum IssueSharesTable {}

public typealias AssetID = ConvexID<AssetsTable>
public typealias MaintenanceID = ConvexID<MaintenanceTable>
public typealias ContactID = ConvexID<ContactsTable>
public typealias IssueShareID = ConvexID<IssueSharesTable>

// MARK: - Vocabulary

public enum AssetKind: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case appliance, fixture, system, other
    public var id: String { rawValue }
}

public enum ContactRole: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case plumber, electrician, landlord, handyman, cleaner, other
    public var id: String { rawValue }
}

public enum EveryUnit: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case day, week, month, year
    public var id: String { rawValue }
}

/// "Every 3 months": how often a job comes round.
public struct Repeat: Codable, Hashable, Sendable {
    public var unit: EveryUnit
    public var n: Int

    public init(unit: EveryUnit, n: Int) {
        self.unit = unit
        self.n = max(1, n)
    }

    enum CodingKeys: String, CodingKey { case unit, n }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unit = c.decodeLenient(EveryUnit.self, forKey: .unit, default: .month)
        n = max(1, c.decodeNumber(forKey: .n, default: 1))
    }
}

// MARK: - Appliances

/// One row of the appliance shelf.
public struct HomeAsset: Codable, Identifiable, Hashable, Sendable {
    public let id: AssetID
    public var name: String
    public var kind: AssetKind
    public var brand: String?
    public var model: String?
    public var room: String?
    public var warrantyUntil: Timestamp?
    public var thumbURL: String?
    public var photoCount: Int

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, kind, brand, model, room
        case warrantyUntil = "warranty_until"
        case thumbURL = "thumb_url"
        case photoCount = "photo_count"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AssetID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = c.decodeLenient(AssetKind.self, forKey: .kind, default: .other)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        room = try c.decodeIfPresent(String.self, forKey: .room)
        warrantyUntil = try c.decodeIfPresent(Timestamp.self, forKey: .warrantyUntil)
        thumbURL = try c.decodeIfPresent(String.self, forKey: .thumbURL)
        photoCount = c.decodeNumber(forKey: .photoCount)
    }

    public init(
        id: AssetID,
        name: String,
        kind: AssetKind = .appliance,
        brand: String? = nil,
        model: String? = nil,
        room: String? = nil,
        warrantyUntil: Timestamp? = nil,
        thumbURL: String? = nil,
        photoCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.brand = brand
        self.model = model
        self.room = room
        self.warrantyUntil = warrantyUntil
        self.thumbURL = thumbURL
        self.photoCount = photoCount
    }

    /// "Samsung WW90", or whichever half there is.
    public var makeAndModel: String? {
        let parts = [brand, model].compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// Where a warranty stands, read against a clock so Today's can move it on
/// without a push.
public enum WarrantyStatus: Equatable, Sendable {
    case none
    case expired
    /// Still covered, for this many whole days.
    case covered(days: Int)

    public init(until: Timestamp?, now: Date = Date()) {
        guard let until else { self = .none; return }
        let calendar = Calendar.current
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: until.date)
        ).day ?? 0
        self = days < 0 ? .expired : .covered(days: days)
    }

    /// Ending inside a month: the stretch in which a household should still
    /// be able to act on it.
    public var isEndingSoon: Bool {
        if case let .covered(days) = self { return days <= 30 }
        return false
    }
}

/// A photo on an appliance: the full picture and the small one.
public struct AssetPhoto: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let url: String
    public let thumbURL: String
    /// Who attached it, from the asset's parallel `photo_uploaders`. Nil when
    /// the server does not say, which the server treats as reportable.
    public var uploader: UserID?

    enum CodingKeys: String, CodingKey {
        case id, url
        case thumbURL = "thumb_url"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        url = try c.decode(String.self, forKey: .url)
        thumbURL = try c.decodeIfPresent(String.self, forKey: .thumbURL) ?? url
    }

    /// What `IssuePhotoStrip` draws.
    public var ref: IssuePhotoRef { IssuePhotoRef(id: id, url: url) }
}

/// An amount in one currency.
public struct MoneyTotal: Codable, Hashable, Sendable, Identifiable {
    public var currency: String
    public var amount: Int
    public var id: String { currency }

    public init(currency: String, amount: Int) {
        self.currency = currency
        self.amount = amount
    }

    enum CodingKeys: String, CodingKey { case currency, amount }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "EUR"
        amount = c.decodeNumber(forKey: .amount)
    }
}

/// One appliance, whole.
public struct AssetDocument: Decodable, Identifiable, Hashable, Sendable {
    public let id: AssetID
    public var name: String
    public var kind: AssetKind
    public var brand: String?
    public var model: String?
    public var serial: String?
    public var room: String?
    public var boughtAt: Timestamp?
    public var warrantyUntil: Timestamp?
    /// Minor units, in `currency`.
    public var price: Int?
    public var currency: String?
    public var manualURL: String?
    public var notes: String?
    public var photos: [AssetPhoto]

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, kind, brand, model, serial, room, price, currency, notes
        case photoIDs = "photos"
        case photoUploaders = "photo_uploaders"
        case boughtAt = "bought_at"
        case warrantyUntil = "warranty_until"
        case manualURL = "manual_url"
        case photos = "photo_refs"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AssetID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = c.decodeLenient(AssetKind.self, forKey: .kind, default: .other)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        serial = try c.decodeIfPresent(String.self, forKey: .serial)
        room = try c.decodeIfPresent(String.self, forKey: .room)
        boughtAt = try c.decodeIfPresent(Timestamp.self, forKey: .boughtAt)
        warrantyUntil = try c.decodeIfPresent(Timestamp.self, forKey: .warrantyUntil)
        price = c.decodeNumberIfPresent(forKey: .price)
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        manualURL = try c.decodeIfPresent(String.self, forKey: .manualURL)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        var refs = (try? c.decodeIfPresent([AssetPhoto].self, forKey: .photos)) ?? []
        // `photo_uploaders` runs parallel to the full-size ids in `photos`
        // (an entry may be null); `photo_refs` is that list minus any photo
        // without a URL, so the match is by id, not by position.
        let ids = (try? c.decodeIfPresent([String].self, forKey: .photoIDs)) ?? []
        let uploaders = (try? c.decodeIfPresent([UserID?].self, forKey: .photoUploaders)) ?? []
        for (index, id) in ids.enumerated() where index < uploaders.count {
            if let at = refs.firstIndex(where: { $0.id == id }) { refs[at].uploader = uploaders[index] }
        }
        photos = refs
    }

    public init(id: AssetID, name: String, kind: AssetKind = .appliance) {
        self.id = id
        self.name = name
        self.kind = kind
        photos = []
    }

    /// An http(s) address a Safari view can take, or nil. A manual somebody
    /// pasted as "bosch.com/manual" still opens.
    public var manualLink: URL? {
        guard let raw = manualURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        let url = URL(string: raw.contains("://") ? raw : "https://\(raw)")
        guard let scheme = url?.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }
}

/// A problem filed against an appliance, as its history lists it.
public struct AssetRepair: Codable, Identifiable, Hashable, Sendable {
    public let id: IssueID
    public var title: String
    public var status: IssueStatus
    public var severity: IssueSeverity
    public var isOpen: Bool
    public var created: Timestamp
    public var resolvedAt: Timestamp?
    public var resolution: String?
    public var spent: [MoneyTotal]

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title, status, severity, created, resolution, spent
        case isOpen = "is_open"
        case resolvedAt = "resolved_at"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(IssueID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        status = c.decodeLenient(IssueStatus.self, forKey: .status, default: .reported)
        severity = c.decodeLenient(IssueSeverity.self, forKey: .severity, default: .minor)
        isOpen = try c.decodeIfPresent(Bool.self, forKey: .isOpen) ?? status.isOpen
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
            ?? Timestamp(milliseconds: 0)
        resolvedAt = try c.decodeIfPresent(Timestamp.self, forKey: .resolvedAt)
        resolution = try c.decodeIfPresent(String.self, forKey: .resolution)
        spent = (try? c.decodeIfPresent([MoneyTotal].self, forKey: .spent)) ?? []
    }
}

/// A scheduled job as the appliance page lists it.
public struct AssetJob: Codable, Identifiable, Hashable, Sendable {
    public let id: MaintenanceID
    public var title: String
    public var every: Repeat
    public var nextDue: Timestamp
    public var lastDoneAt: Timestamp?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title, every
        case nextDue = "next_due"
        case lastDoneAt = "last_done_at"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(MaintenanceID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        every = (try? c.decodeIfPresent(Repeat.self, forKey: .every)) ?? Repeat(unit: .month, n: 1)
        nextDue = try c.decodeIfPresent(Timestamp.self, forKey: .nextDue)
            ?? Timestamp(milliseconds: 0)
        lastDoneAt = try c.decodeIfPresent(Timestamp.self, forKey: .lastDoneAt)
    }
}

/// `assets:detail`: the appliance, what has gone wrong with it, what that cost
/// and what is scheduled for it.
public struct AssetDetail: Decodable, Hashable, Sendable {
    public var asset: AssetDocument
    public var repairs: [AssetRepair]
    /// One total per currency, never added across them.
    public var spent: [MoneyTotal]
    public var repairCount: Int
    public var maintenance: [AssetJob]

    enum CodingKeys: String, CodingKey {
        case asset, repairs, spent, maintenance
        case repairCount = "repair_count"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        asset = try c.decode(AssetDocument.self, forKey: .asset)
        repairs = try c.decodeIfPresent([AssetRepair].self, forKey: .repairs) ?? []
        spent = try c.decodeIfPresent([MoneyTotal].self, forKey: .spent) ?? []
        repairCount = c.decodeNumber(forKey: .repairCount)
        maintenance = try c.decodeIfPresent([AssetJob].self, forKey: .maintenance) ?? []
    }
}

/// The appliance a problem names, as `issues:detail` reads it through.
public struct IssueAssetLink: Codable, Identifiable, Hashable, Sendable {
    public let id: AssetID
    public var name: String
    public var kind: AssetKind
    public var brand: String?
    public var model: String?
    public var warrantyUntil: Timestamp?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, kind, brand, model
        case warrantyUntil = "warranty_until"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AssetID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = c.decodeLenient(AssetKind.self, forKey: .kind, default: .other)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        warrantyUntil = try c.decodeIfPresent(Timestamp.self, forKey: .warrantyUntil)
    }
}

// MARK: - Maintenance

public struct MaintenanceJob: Codable, Identifiable, Hashable, Sendable {
    public let id: MaintenanceID
    public var title: String
    public var assetID: AssetID?
    public var assetName: String?
    public var every: Repeat
    public var nextDue: Timestamp
    public var timeZone: String?
    public var lastDoneAt: Timestamp?
    public var lastDoneBy: UserID?
    public var assignee: UserID?
    public var notes: String?
    public var autoChore: Bool
    public var taskID: TaskID?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title, every, assignee, notes
        case assetID = "asset_id"
        case assetName = "asset_name"
        case nextDue = "next_due"
        case timeZone = "time_zone"
        case lastDoneAt = "last_done_at"
        case lastDoneBy = "last_done_by"
        case autoChore = "auto_chore"
        case taskID = "task_id"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(MaintenanceID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        assetID = try c.decodeIfPresent(AssetID.self, forKey: .assetID)
        assetName = try c.decodeIfPresent(String.self, forKey: .assetName)
        every = (try? c.decodeIfPresent(Repeat.self, forKey: .every)) ?? Repeat(unit: .month, n: 1)
        nextDue = try c.decodeIfPresent(Timestamp.self, forKey: .nextDue)
            ?? Timestamp(milliseconds: 0)
        timeZone = try c.decodeIfPresent(String.self, forKey: .timeZone)
        lastDoneAt = try c.decodeIfPresent(Timestamp.self, forKey: .lastDoneAt)
        lastDoneBy = try c.decodeIfPresent(UserID.self, forKey: .lastDoneBy)
        assignee = try c.decodeIfPresent(UserID.self, forKey: .assignee)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        autoChore = try c.decodeIfPresent(Bool.self, forKey: .autoChore) ?? false
        taskID = try c.decodeIfPresent(TaskID.self, forKey: .taskID)
    }

    public init(
        id: MaintenanceID,
        title: String,
        every: Repeat = Repeat(unit: .month, n: 1),
        nextDue: Timestamp
    ) {
        self.id = id
        self.title = title
        self.every = every
        self.nextDue = nextDue
        autoChore = false
    }

    /// Where it falls against a clock: past, this week, or later.
    public enum Bucket: Int, CaseIterable, Sendable {
        case overdue, thisWeek, later
    }

    public func bucket(now: Date = Date()) -> Bucket {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        if nextDue.date < startOfToday { return .overdue }
        let weekOut = calendar.date(byAdding: .day, value: 7, to: startOfToday) ?? startOfToday
        return nextDue.date < weekOut ? .thisWeek : .later
    }

    /// Whole days from today to the due day; negative once it has passed.
    public func daysUntilDue(now: Date = Date()) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: nextDue.date)
        ).day ?? 0
    }
}

// MARK: - Contacts

public struct HomeContact: Codable, Identifiable, Hashable, Sendable {
    public let id: ContactID
    public var name: String
    public var role: ContactRole
    public var phone: String?
    public var email: String?
    public var notes: String?
    public var rating: Int?
    public var lastUsedAt: Timestamp?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, role, phone, email, notes, rating
        case lastUsedAt = "last_used_at"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(ContactID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = c.decodeLenient(ContactRole.self, forKey: .role, default: .other)
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        rating = c.decodeNumberIfPresent(forKey: .rating)
        lastUsedAt = try c.decodeIfPresent(Timestamp.self, forKey: .lastUsedAt)
    }

    public init(id: ContactID, name: String, role: ContactRole = .other) {
        self.id = id
        self.name = name
        self.role = role
    }

    /// Digits and a leading plus, which is all `tel:` and `sms:` want.
    private var dialable: String? {
        guard let phone else { return nil }
        let digits = phone.filter { "+0123456789".contains($0) }
        return digits.count >= 5 ? digits : nil
    }

    public var callURL: URL? { dialable.flatMap { URL(string: "tel:\($0)") } }
    public var messageURL: URL? { dialable.flatMap { URL(string: "sms:\($0)") } }

    public var mailURL: URL? {
        guard let email = email?.trimmingCharacters(in: .whitespaces), email.contains("@") else {
            return nil
        }
        return URL(string: "mailto:\(email)")
    }
}

/// The contact a problem names, as `issues:detail` reads it through.
public struct IssueContactLink: Codable, Identifiable, Hashable, Sendable {
    public let id: ContactID
    public var name: String
    public var role: ContactRole
    public var phone: String?
    public var email: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, role, phone, email
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(ContactID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = c.decodeLenient(ContactRole.self, forKey: .role, default: .other)
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        email = try c.decodeIfPresent(String.self, forKey: .email)
    }

    /// The same links the book offers, built once.
    public var asContact: HomeContact {
        var contact = HomeContact(id: id, name: name, role: role)
        contact.phone = phone
        contact.email = email
        return contact
    }
}

// MARK: - Landlord links

/// A link still working, as the house lists it. The address is not here: it
/// was shown once, when it was made.
public struct IssueShare: Codable, Identifiable, Hashable, Sendable {
    public struct Item: Codable, Identifiable, Hashable, Sendable {
        public let id: IssueID
        public var title: String

        enum CodingKeys: String, CodingKey {
            case id = "_id"
            case title
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(IssueID.self, forKey: .id)
            title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        }
    }

    public let id: IssueShareID
    public var created: Timestamp
    public var createdBy: UserID?
    public var expiresAt: Timestamp
    public var includesCosts: Bool
    public var note: String?
    public var issues: [Item]

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case created, note, issues
        case createdBy = "created_by"
        case expiresAt = "expires_at"
        case includesCosts = "include_costs"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(IssueShareID.self, forKey: .id)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
            ?? Timestamp(milliseconds: 0)
        createdBy = try c.decodeIfPresent(UserID.self, forKey: .createdBy)
        expiresAt = try c.decodeIfPresent(Timestamp.self, forKey: .expiresAt)
            ?? Timestamp(milliseconds: 0)
        includesCosts = try c.decodeIfPresent(Bool.self, forKey: .includesCosts) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note)
        issues = (try? c.decodeIfPresent([Item].self, forKey: .issues)) ?? []
    }
}

/// What `issueShares:create` hands back, once.
public struct CreatedShare: Codable, Hashable, Sendable {
    public var id: IssueShareID
    public var url: String
    public var expiresAt: Timestamp

    enum CodingKeys: String, CodingKey {
        case id, url
        case expiresAt = "expires_at"
    }
}

// MARK: - Writes

/// Every field of an appliance a person can set. Used for a new one and, with
/// the doubled-optional rule, for an edit: an edit sends all of it, so a field
/// the person emptied is cleared rather than left alone.
public struct AssetFields: Equatable, Sendable {
    public var name = ""
    public var kind: AssetKind = .appliance
    public var brand = ""
    public var model = ""
    public var serial = ""
    public var room = ""
    public var boughtAt: Date?
    public var warrantyUntil: Date?
    /// Minor units; 0 or less is no price.
    public var price = 0
    public var currency = ""
    public var manualURL = ""
    public var notes = ""

    public init() {}
}

public struct ContactFields: Equatable, Sendable {
    public var name = ""
    public var role: ContactRole = .other
    public var phone = ""
    public var email = ""
    public var notes = ""
    public var rating: Int?

    public init() {}
}

public struct MaintenanceFields: Equatable, Sendable {
    public var title = ""
    public var every = Repeat(unit: .month, n: 3)
    public var firstDue = Date()
    public var assetID: AssetID?
    public var assigneeID: UserID?
    public var notes = ""
    public var autoChore = false
    /// The zone an edited job was made in; a new one uses this phone's.
    public var timeZone: String?

    public init() {}
}
