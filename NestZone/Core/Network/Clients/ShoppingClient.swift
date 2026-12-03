import ComposableArchitecture
import Foundation
import ConvexMobile

@DependencyClient
public struct ShoppingClient: Sendable {
    public var byHome: @Sendable (HomeID) -> AsyncThrowingStream<[ShoppingItem], any Error> = { _ in .never }
    public var create: @Sendable (NewShoppingItem) async throws -> Void
    /// Several items typed at once — "süt, yumurta, ekmek" — in one write, one
    /// live push and one notification. Returns the ids actually inserted: the
    /// server skips anything already on the list and unbought, and anything
    /// typed twice, so the count is what the household actually gained.
    public var createMany: @Sendable (HomeID, [String]) async throws -> [ShoppingItemID]
    /// Sends a recipe's ingredients to the list in one round trip. Returns how
    /// many were added — the server skips anything already outstanding, so the
    /// count is what the person actually gained.
    public var addFromRecipe: @Sendable (RecipeIngredients) async throws -> Int
    public var setPurchased: @Sendable (ShoppingItemID, Bool) async throws -> Void
    public var update: @Sendable (ShoppingItemID, String, Double?, ShoppingItem.Category) async throws -> Void
    public var remove: @Sendable (ShoppingItemID) async throws -> Void
    /// Clears a whole group — an aisle, a meal, the purchased pile — in one
    /// write. One `remove` per row meant one live push per row, so a list that
    /// had optimistically dropped the group watched it come back and then
    /// disappear a row at a time.
    public var removeMany: @Sendable ([ShoppingItemID]) async throws -> Void
    /// Who is out shopping for the house right now. Live.
    public var trips: @Sendable (HomeID) -> AsyncThrowingStream<[ShoppingTrip], any Error> = { _ in .never }
    /// "I'm going shopping": the server tells the house and keeps the trip's
    /// Live Activity up to date. Idempotent for the same person.
    public var startTrip: @Sendable (HomeID) async throws -> ShoppingTripStart
    /// Back home. Ends the trip and its Live Activity everywhere.
    public var endTrip: @Sendable (_ tripID: String) async throws -> Void
}

public struct NewShoppingItem: Equatable, Sendable {
    public var name: String
    public var quantity: Double?
    public var category: ShoppingItem.Category
    public var homeID: HomeID

    public init(
        name: String,
        quantity: Double? = nil,
        category: ShoppingItem.Category = .other,
        homeID: HomeID
    ) {
        self.name = name
        self.quantity = quantity
        self.category = category
        self.homeID = homeID
    }
}

/// A recipe's ingredient lines, on their way to the shopping list.
public struct RecipeIngredients: Equatable, Sendable {
    public var recipeID: RecipeID
    public var recipeTitle: String
    public var names: [String]
    public var homeID: HomeID

    public init(recipeID: RecipeID, recipeTitle: String, names: [String], homeID: HomeID) {
        self.recipeID = recipeID
        self.recipeTitle = recipeTitle
        self.names = names
        self.homeID = homeID
    }
}

extension ShoppingClient: DependencyKey {
    public static let liveValue = ShoppingClient(
        byHome: { homeID in
            ConvexConnection.shared.subscribe(
                to: "shopping:listByHome", args: ["homeId": homeID], as: [ShoppingItem].self
            )
        },
        create: { item in
            let trimmed = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw AppError.validation(String(
                    localized: "validation.itemNameEmpty",
                    defaultValue: "Name the item first."
                ))
            }
            var args: [String: ConvexEncodable?] = [
                "name": trimmed,
                "homeId": item.homeID,
                "category": item.category.rawValue,
            ]
            if let quantity = item.quantity { args["quantity"] = quantity }
            try await ConvexConnection.shared.mutate("shopping:create", args: args)
        },
        createMany: { homeID, names in
            let trimmed = names
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !trimmed.isEmpty else {
                throw AppError.validation(String(
                    localized: "validation.itemNameEmpty",
                    defaultValue: "Name the item first."
                ))
            }
            return try await ConvexConnection.shared.mutate(
                "shopping:createMany",
                args: [
                    "homeId": homeID,
                    // Widened element by element, as `createFromRecipe` does:
                    // `[String]` is not `ConvexEncodable`.
                    "names": trimmed.map { $0 as ConvexEncodable? },
                ],
                as: [ShoppingItemID].self
            )
        },
        addFromRecipe: { batch in
            let names = batch.names
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !names.isEmpty else { return 0 }
            let result = try await ConvexConnection.shared.mutate(
                "shopping:createFromRecipe",
                args: [
                    "homeId": batch.homeID,
                    "recipeId": batch.recipeID,
                    "recipeTitle": batch.recipeTitle,
                    // `[String]` is not `ConvexEncodable` — only `[ConvexEncodable?]`
                    // is, so the array has to be widened element by element.
                    "names": names.map { $0 as ConvexEncodable? },
                ],
                as: AddedCount.self
            )
            return result.added
        },
        setPurchased: { id, isPurchased in
            try await ConvexConnection.shared.mutate(
                "shopping:setPurchased", args: ["id": id, "is_purchased": isPurchased]
            )
        },
        update: { id, name, quantity, category in
            var args: [String: ConvexEncodable?] = [
                "id": id,
                "name": name,
                "category": category.rawValue,
            ]
            if let quantity { args["quantity"] = quantity }
            try await ConvexConnection.shared.mutate("shopping:update", args: args)
        },
        remove: { id in
            try await ConvexConnection.shared.mutate("shopping:remove", args: ["id": id])
        },
        removeMany: { ids in
            guard !ids.isEmpty else { return }
            try await ConvexConnection.shared.mutate(
                "shopping:removeMany",
                // `[ShoppingItemID]` is not `ConvexEncodable` — only
                // `[ConvexEncodable?]` is, so the array is widened element by
                // element, the same way `createFromRecipe` widens its names.
                args: ["ids": ids.map { $0 as ConvexEncodable? }]
            )
        },
        trips: { homeID in
            ConvexConnection.shared.subscribe(
                to: "shopping:trips", args: ["homeId": homeID], as: [ShoppingTrip].self
            )
        },
        startTrip: { homeID in
            try await ConvexConnection.shared.mutate(
                "shopping:startTrip", args: ["homeId": homeID], as: ShoppingTripStart.self
            )
        },
        endTrip: { tripID in
            try await ConvexConnection.shared.mutate("shopping:endTrip", args: ["tripId": tripID])
        }
    )

    public static let testValue = ShoppingClient()
}

/// `shopping:createFromRecipe` answers with what it actually did.
private struct AddedCount: Decodable {
    let added: Int
    let skipped: Int
}

extension DependencyValues {
    public var shopping: ShoppingClient {
        get { self[ShoppingClient.self] }
        set { self[ShoppingClient.self] = newValue }
    }
}
