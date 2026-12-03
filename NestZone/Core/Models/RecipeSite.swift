import Foundation

/// A recipe site the browser may open (`recipeSites:list`).
public struct RecipeSite: Decodable, Equatable, Hashable, Sendable, Identifiable {
    /// The house's own sites have a document id; the suggested ones do not, so
    /// the domain is the identity everywhere on screen.
    public var id: String { domain }
    public var documentID: RecipeSiteID?
    public var domain: String
    public var name: String
    public var url: URL?
    public var addedBy: UserID?

    public var isHouse: Bool { documentID != nil }

    enum CodingKeys: String, CodingKey {
        case documentID = "_id", domain, name, url
        case addedBy = "added_by"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        documentID = try? c.decodeIfPresent(RecipeSiteID.self, forKey: .documentID)
        domain = try c.decode(String.self, forKey: .domain)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? domain
        url = (try? c.decodeIfPresent(String.self, forKey: .url)).flatMap { URL(string: $0) }
            ?? URL(string: "https://\(domain)")
        addedBy = try? c.decodeIfPresent(UserID.self, forKey: .addedBy)
    }

    public init(domain: String, name: String, url: URL?, documentID: RecipeSiteID? = nil, addedBy: UserID? = nil) {
        self.documentID = documentID
        self.domain = domain
        self.name = name
        self.url = url
        self.addedBy = addedBy
    }
}

/// `recipeSites:list`: the sites to start from, the house's own, and every
/// domain the browser is allowed to follow a link to.
public struct RecipeSites: Decodable, Equatable, Sendable {
    public var suggested: [RecipeSite]
    public var house: [RecipeSite]
    public var allowedDomains: [String]

    enum CodingKeys: String, CodingKey { case suggested, house, allowedDomains }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        suggested = (try? c.decodeIfPresent([RecipeSite].self, forKey: .suggested)) ?? []
        house = (try? c.decodeIfPresent([RecipeSite].self, forKey: .house)) ?? []
        allowedDomains = (try? c.decodeIfPresent([String].self, forKey: .allowedDomains)) ?? []
    }

    public init(suggested: [RecipeSite] = [], house: [RecipeSite] = [], allowedDomains: [String] = []) {
        self.suggested = suggested
        self.house = house
        self.allowedDomains = allowedDomains
    }

    /// The house's sites first, then the suggestions it has not added itself.
    public var all: [RecipeSite] {
        let own = Set(house.map(\.domain))
        return house + suggested.filter { !own.contains($0.domain) }
    }
}
