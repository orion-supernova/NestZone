import ComposableArchitecture
import Foundation
import ConvexMobile

@DependencyClient
public struct RecipesClient: Sendable {
    public var byHome: @Sendable (HomeID) -> AsyncThrowingStream<[Recipe], any Error> = { _ in .never }
    /// Creates a recipe and hands back the stored document. The id matters when
    /// something has to point at it straight away — planning an Explore recipe
    /// for tonight saves it first, then plans the copy that now has an id.
    public var create: @Sendable (NewRecipe) async throws -> Recipe
    /// Adopts a bundled Explore recipe into the home, or hands back the copy
    /// the home already has. Every path that adopted one used to insert a fresh
    /// row, so cooking the same dish twice left it on the shelf twice.
    public var adopt: @Sendable (NewRecipe) async throws -> Recipe
    public var remove: @Sendable (RecipeID) async throws -> Void
    /// A recipe and its duplicate copies, in one write — one push instead of
    /// one per row.
    public var removeMany: @Sendable ([RecipeID]) async throws -> Void
    /// The starter recipes bundled with the app, in the current language.
    public var samples: @Sendable () async -> [Recipe] = { [] }
}

public struct NewRecipe: Equatable, Sendable {
    public var title: String
    public var summary: String?
    public var ingredients: [String]
    public var steps: [String]
    public var tags: [String]
    public var prepTime: Int?
    public var cookTime: Int?
    public var servings: Int?
    public var difficulty: Recipe.Difficulty?
    public var homeID: HomeID
    /// Where it came from. `own` is the default and is not sent: only a
    /// recipe saved from Explore or imported from the web says so.
    public var origin: RecipeOrigin
    /// A web recipe's page and the site's name. Importing is Plus.
    public var sourceURL: String?
    public var sourceName: String?

    public init(
        title: String,
        summary: String? = nil,
        ingredients: [String] = [],
        steps: [String] = [],
        tags: [String] = [],
        prepTime: Int? = nil,
        cookTime: Int? = nil,
        servings: Int? = nil,
        difficulty: Recipe.Difficulty? = nil,
        homeID: HomeID,
        origin: RecipeOrigin = .own,
        sourceURL: String? = nil,
        sourceName: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.ingredients = ingredients
        self.steps = steps
        self.tags = tags
        self.prepTime = prepTime
        self.cookTime = cookTime
        self.servings = servings
        self.difficulty = difficulty
        self.homeID = homeID
        self.origin = origin
        self.sourceURL = sourceURL
        self.sourceName = sourceName
    }
}

/// The one place `recipes:create` is called from.
///
/// `dedupeByTitle` separates the two things a create can mean: writing a recipe
/// somebody typed, which may legitimately share a title with another, and
/// adopting a bundled one into the home, where a second copy is never what was
/// wanted.
private func createRecipe(_ recipe: NewRecipe, dedupeByTitle: Bool) async throws -> Recipe {
    let trimmed = recipe.title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        throw AppError.validation(String(
            localized: "validation.recipeTitleEmpty",
            defaultValue: "Give the recipe a title."
        ))
    }
    var args: [String: ConvexEncodable?] = [
        "title": trimmed,
        "homeId": recipe.homeID,
        "ingredients": recipe.ingredients.map { $0 as ConvexEncodable? },
        "steps": recipe.steps.map { $0 as ConvexEncodable? },
        "tags": recipe.tags.map { $0 as ConvexEncodable? },
    ]
    if let summary = recipe.summary, !summary.isEmpty { args["description"] = summary }
    if let prep = recipe.prepTime { args["prep_time"] = prep.convexNumber }
    if let cook = recipe.cookTime { args["cook_time"] = cook.convexNumber }
    if let servings = recipe.servings { args["servings"] = servings.convexNumber }
    if let difficulty = recipe.difficulty { args["difficulty"] = difficulty.rawValue }
    if dedupeByTitle { args["dedupeByTitle"] = true }
    if recipe.origin != .own { args["origin"] = recipe.origin.rawValue }
    if let url = recipe.sourceURL, !url.isEmpty { args["sourceUrl"] = url }
    if let name = recipe.sourceName, !name.isEmpty { args["sourceName"] = name }
    return try await ConvexConnection.shared.mutate(
        "recipes:create", args: args, as: Recipe.self
    )
}

extension RecipesClient: DependencyKey {
    public static let liveValue = RecipesClient(
        byHome: { homeID in
            ConvexConnection.shared.subscribe(
                to: "recipes:listByHome", args: ["homeId": homeID], as: [Recipe].self
            )
        },
        create: { try await createRecipe($0, dedupeByTitle: false) },
        // Adopting is only ever done from the bundled collection, so it is
        // where a copy says it came from Explore.
        adopt: { recipe in
            var copy = recipe
            if copy.origin == .own { copy.origin = .explore }
            return try await createRecipe(copy, dedupeByTitle: true)
        },
        remove: { id in
            try await ConvexConnection.shared.mutate("recipes:remove", args: ["id": id])
        },
        removeMany: { ids in
            guard !ids.isEmpty else { return }
            try await ConvexConnection.shared.mutate(
                "recipes:removeMany",
                args: ["ids": ids.map { $0 as ConvexEncodable? }]
            )
        },
        samples: { await SampleRecipeLoader.load() }
    )

    public static let testValue = RecipesClient()
}

extension DependencyValues {
    public var recipes: RecipesClient {
        get { self[RecipesClient.self] }
        set { self[RecipesClient.self] = newValue }
    }
}
