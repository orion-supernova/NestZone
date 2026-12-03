import Foundation

/// Someone out shopping for the house (`shopping:trips`). A trip is what the
/// "is shopping" notification and the Shopping Live Activity hang on.
public struct ShoppingTrip: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    public var userID: UserID
    /// The shopper's first name, `nil` when they have none.
    public var name: String?
    public var startedAt: Double
    /// Whether the signed-in person is the shopper.
    public var isMine: Bool

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case userID = "user_id"
        case name
        case startedAt = "started_at"
        case isMine = "mine"
    }

    public init(id: String, userID: UserID, name: String? = nil, startedAt: Double = 0, isMine: Bool = false) {
        self.id = id
        self.userID = userID
        self.name = name
        self.startedAt = startedAt
        self.isMine = isMine
    }
}

/// `shopping:startTrip`'s answer: the trip, and whether this call made it (a
/// second tap, or a second phone, gets the open one back with `created` false).
public struct ShoppingTripStart: Decodable, Equatable, Sendable {
    public let tripId: String
    public let created: Bool
}
