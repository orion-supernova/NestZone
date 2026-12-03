import ComposableArchitecture
import ConvexMobile
import Foundation

/// Meal prep (2.1.0): the week's ingredient list, the house's pantry and
/// prep sessions. Reads never refuse for a free house. Writing the pantry,
/// saving a session, putting the list on the shopping list and a day's head
/// count past tomorrow are Dinner Plus (`mealPlanning`), which the server
/// answers with `PRO_REQUIRED` (the connection opens the paywall).
@DependencyClient
public struct MealPrepClient: Sendable {
    // MARK: The week's list
    /// Live: the week's ingredients, summed, with what the pantry covers.
    public var prepList: @Sendable (HomeID, _ from: String, _ to: String) -> AsyncThrowingStream<PrepList, any Error> = { _, _, _ in .never }
    /// How many a day's dinner cooks for; nil takes the override off.
    public var setServings: @Sendable (HomeID, _ date: String, Int?) async throws -> Void
    /// What the week's list is missing, onto the shopping list.
    public var addPrepToShopping: @Sendable (HomeID, _ from: String, _ to: String) async throws -> AddPrepResult

    // MARK: Pantry
    public var pantry: @Sendable (HomeID) -> AsyncThrowingStream<[PantryItem], any Error> = { _ in .never }
    public var setPantry: @Sendable (HomeID, _ name: String, _ qty: Double?, _ unit: String?) async throws -> Void
    public var removePantry: @Sendable (PantryItemID) async throws -> Void
    public var clearPantry: @Sendable (HomeID) async throws -> Void

    // MARK: Prep sessions
    /// The recipes' steps merged into one plan (a read, free for everyone).
    public var plan: @Sendable (_ recipes: [RecipeID], _ from: String, _ to: String) -> AsyncThrowingStream<PrepPlan, any Error> = { _, _, _ in .never }
    public var sessions: @Sendable (HomeID) -> AsyncThrowingStream<[PrepSession], any Error> = { _ in .never }
    public var createSession: @Sendable (HomeID, _ title: String, _ recipes: [RecipeID], _ plannedFor: String?) async throws -> Void
    public var removeSession: @Sendable (PrepSessionID) async throws -> Void
}

extension MealPrepClient: DependencyKey {
    public static let liveValue = MealPrepClient(
        prepList: { homeID, from, to in
            ConvexConnection.shared.subscribe(
                to: "meals:prepList",
                args: ["homeId": homeID, "from": from, "to": to],
                as: PrepList.self
            )
        },
        setServings: { homeID, date, servings in
            var args: [String: ConvexEncodable?] = ["homeId": homeID, "date": date]
            // An explicit null takes the override off.
            args.updateValue(servings.map { $0.convexNumber } as ConvexEncodable?, forKey: "servings")
            try await ConvexConnection.shared.mutate("meals:setServings", args: args)
        },
        addPrepToShopping: { homeID, from, to in
            try await ConvexConnection.shared.mutate(
                "meals:addPrepToShopping",
                args: ["homeId": homeID, "from": from, "to": to],
                as: AddPrepResult.self
            )
        },
        pantry: { homeID in
            ConvexConnection.shared.subscribe(
                to: "pantry:list", args: ["homeId": homeID], as: [PantryItem].self
            )
        },
        setPantry: { homeID, name, qty, unit in
            var args: [String: ConvexEncodable?] = ["homeId": homeID, "name": name]
            if let qty, qty > 0 {
                args["qty"] = qty
                if let unit { args["unit"] = unit }
            }
            try await ConvexConnection.shared.mutate("pantry:set", args: args)
        },
        removePantry: { id in
            try await ConvexConnection.shared.mutate("pantry:remove", args: ["id": id])
        },
        clearPantry: { homeID in
            try await ConvexConnection.shared.mutate("pantry:clear", args: ["homeId": homeID])
        },
        plan: { recipes, from, to in
            ConvexConnection.shared.subscribe(
                to: "prep:plan",
                args: [
                    "recipeIds": recipes.map { $0 as ConvexEncodable? },
                    "from": from,
                    "to": to,
                ],
                as: PrepPlan.self
            )
        },
        sessions: { homeID in
            ConvexConnection.shared.subscribe(
                to: "prep:list", args: ["homeId": homeID], as: [PrepSession].self
            )
        },
        createSession: { homeID, title, recipes, plannedFor in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "title": title,
                "recipeIds": recipes.map { $0 as ConvexEncodable? },
            ]
            if let plannedFor { args["plannedFor"] = plannedFor }
            try await ConvexConnection.shared.mutate("prep:create", args: args)
        },
        removeSession: { id in
            try await ConvexConnection.shared.mutate("prep:remove", args: ["id": id])
        }
    )

    public static let testValue = MealPrepClient()
}

extension DependencyValues {
    public var mealPrep: MealPrepClient {
        get { self[MealPrepClient.self] }
        set { self[MealPrepClient.self] = newValue }
    }
}
