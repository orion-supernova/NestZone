import Foundation

public struct Recipe: Codable, Identifiable, Hashable, Sendable {
    public let id: RecipeID
    public var title: String
    public var summary: String?
    public var ingredients: [String]
    public var steps: [String]
    public var tags: [String]
    public var prepTime: Int?
    public var cookTime: Int?
    public var servings: Int?
    public var difficulty: Difficulty?
    public var image: String?
    /// A picture's address, when the server sends one beside the storage id.
    public var imageURL: URL?
    /// One emoji the house picked for the cover, which wins over the one the
    /// dish's name suggests (`RecipeEmoji`).
    public var icon: String?
    /// A photo bundled with the app (an asset name) and its credit: only the
    /// Explore recipes have one. Not on the wire.
    public var sampleImage: String?
    public var imageCredit: ImageCredit?
    /// Where it came from. Read leniently: a recipe saved before the server
    /// kept an origin is `web` when it has a source link and `own` otherwise.
    public var origin: RecipeOrigin
    /// The page an imported recipe came from, and that site's name.
    public var sourceURL: String?
    public var sourceName: String?
    public var homeID: HomeID?
    public var createdBy: UserID?
    public var created: Timestamp?
    public var updated: Timestamp?

    public enum Difficulty: String, Codable, CaseIterable, Sendable {
        case easy, medium, hard
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title
        case summary = "description"
        case ingredients, steps, tags
        case prepTime = "prep_time"
        case cookTime = "cook_time"
        case servings, difficulty, image
        case imageURL = "image_url"
        case icon
        case origin
        case sourceURL = "source_url"
        case sourceName = "source_name"
        case homeID = "home_id"
        case createdBy = "created_by"
        case created, updated
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(RecipeID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        ingredients = try c.decodeIfPresent([String].self, forKey: .ingredients) ?? []
        steps = try c.decodeIfPresent([String].self, forKey: .steps) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        prepTime = try c.decodeIfPresent(Int.self, forKey: .prepTime)
        cookTime = try c.decodeIfPresent(Int.self, forKey: .cookTime)
        servings = try c.decodeIfPresent(Int.self, forKey: .servings)
        difficulty = (try? c.decodeIfPresent(String.self, forKey: .difficulty))
            .flatMap { Difficulty(rawValue: $0) }
        image = try c.decodeIfPresent(String.self, forKey: .image)
        imageURL = (try? c.decodeIfPresent(String.self, forKey: .imageURL)).flatMap { URL(string: $0) }
        icon = (try? c.decodeIfPresent(String.self, forKey: .icon)).flatMap { $0.isEmpty ? nil : $0 }
        sourceURL = (try? c.decodeIfPresent(String.self, forKey: .sourceURL)).flatMap { $0.isEmpty ? nil : $0 }
        sourceName = (try? c.decodeIfPresent(String.self, forKey: .sourceName)).flatMap { $0.isEmpty ? nil : $0 }
        origin = (try? c.decodeIfPresent(String.self, forKey: .origin)).flatMap(RecipeOrigin.init(rawValue:))
            ?? (sourceURL == nil ? .own : .web)
        homeID = try c.decodeIfPresent(HomeID.self, forKey: .homeID)
        createdBy = try c.decodeIfPresent(UserID.self, forKey: .createdBy)
        created = try c.decodeIfPresent(Timestamp.self, forKey: .created)
        updated = try c.decodeIfPresent(Timestamp.self, forKey: .updated)
    }

    public init(
        id: RecipeID,
        title: String,
        summary: String? = nil,
        ingredients: [String] = [],
        steps: [String] = [],
        tags: [String] = [],
        prepTime: Int? = nil,
        cookTime: Int? = nil,
        servings: Int? = nil,
        difficulty: Difficulty? = nil,
        image: String? = nil,
        imageURL: URL? = nil,
        icon: String? = nil,
        sampleImage: String? = nil,
        imageCredit: ImageCredit? = nil,
        origin: RecipeOrigin = .own,
        sourceURL: String? = nil,
        sourceName: String? = nil,
        homeID: HomeID? = nil,
        createdBy: UserID? = nil,
        created: Timestamp? = nil,
        updated: Timestamp? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.ingredients = ingredients
        self.steps = steps
        self.tags = tags
        self.prepTime = prepTime
        self.cookTime = cookTime
        self.servings = servings
        self.difficulty = difficulty
        self.image = image
        self.imageURL = imageURL
        self.icon = icon
        self.sampleImage = sampleImage
        self.imageCredit = imageCredit
        self.origin = origin
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.homeID = homeID
        self.createdBy = createdBy
        self.created = created
        self.updated = updated
    }
}

extension Recipe {
    /// Prep + cook, when either is known.
    public var totalMinutes: Int? {
        switch (prepTime, cookTime) {
        case let (p?, c?): p + c
        case let (p?, nil): p
        case let (nil, c?): c
        case (nil, nil): nil
        }
    }
}

extension Recipe {
    /// The site's name for a web recipe: the stored name, else the link's host.
    public var sourceLabel: String? {
        if let sourceName { return sourceName }
        guard let sourceURL, let host = URL(string: sourceURL)?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
