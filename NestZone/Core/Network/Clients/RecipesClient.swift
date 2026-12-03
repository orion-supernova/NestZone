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
    /// Edits a recipe the house owns, and hands back the stored copy.
    public var update: @Sendable (RecipeID, RecipeEdit) async throws -> Recipe
    /// Sends a cover photo up and sets it on the recipe in one go, handing back
    /// the stored recipe (whose `imageURL` is the new picture).
    public var setPhoto: @Sendable (HomeID, RecipeID, PhotoUpload) async throws -> Recipe
    /// Takes the cover photo off.
    public var removePhoto: @Sendable (RecipeID) async throws -> Recipe
    /// Ingredient lines as the server reads them, for the editor's preview.
    public var parseLines: @Sendable ([String]) async throws -> [ParsedIngredient]
}

/// What an edit changes. Absent fields are left alone, as `recipes:update`
/// reads them.
public struct RecipeEdit: Equatable, Sendable {
    public var title: String?
    public var summary: String?
    public var ingredients: [String]?
    public var steps: [String]?
    public var tags: [String]?
    public var prepTime: Int?
    public var cookTime: Int?
    public var servings: Int?
    public var difficulty: Recipe.Difficulty?
    /// With `ingredients`: the lines as amounts. Without it, replacing the
    /// lines drops the stored amounts (the server then reads the lines).
    public var structuredIngredients: [StructuredIngredient]?
    /// `.some(nil)` takes the icon off.
    public var icon: String??

    public init(
        title: String? = nil, summary: String? = nil, ingredients: [String]? = nil,
        steps: [String]? = nil, tags: [String]? = nil, prepTime: Int? = nil,
        cookTime: Int? = nil, servings: Int? = nil, difficulty: Recipe.Difficulty? = nil,
        structuredIngredients: [StructuredIngredient]? = nil, icon: String?? = nil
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
        self.structuredIngredients = structuredIngredients
        self.icon = icon
    }
}

/// The compression plan for a recipe's cover photo.
///
/// HEIC is allowed, as for faces and unlike a problem's photo: a recipe's
/// picture is drawn by this app and nothing else, so it never has to open in
/// a browser that cannot decode it. The hero is the largest it is ever drawn
/// (430 points, about 1300 pixels on a 3x phone), so 1600 is the ceiling.
public enum RecipePhoto {
    public static let plan = PhotoCompressionPlan(
        byteBudget: 260 * 1024,
        qualitySteps: [0.75, 0.6, 0.5, 0.4],
        edgeLadder: [1600, 1200, 900],
        allowsHEIC: true
    )
}

extension StructuredIngredient {
    /// As `recipes:create` and `recipes:update` take it.
    var wire: ConvexEncodable? {
        var entry: [String: ConvexEncodable?] = ["name": name, "raw": raw]
        if let qty { entry["qty"] = qty }
        if let unit { entry["unit"] = unit }
        if let note { entry["note"] = note }
        return entry
    }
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
    /// The ingredient lines as amounts, so the week's list can sum them.
    public var structuredIngredients: [StructuredIngredient]
    /// One emoji for the cover.
    public var icon: String?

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
        sourceName: String? = nil,
        structuredIngredients: [StructuredIngredient] = [],
        icon: String? = nil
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
        self.structuredIngredients = structuredIngredients
        self.icon = icon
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
    if !recipe.structuredIngredients.isEmpty {
        args["structuredIngredients"] = recipe.structuredIngredients.map(\.wire)
    }
    if let icon = recipe.icon, !icon.isEmpty { args["icon"] = icon }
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
        samples: { await SampleRecipeLoader.load() },
        update: { id, edit in
            var args: [String: ConvexEncodable?] = ["id": id]
            if let title = edit.title { args["title"] = title }
            if let summary = edit.summary { args["description"] = summary }
            if let lines = edit.ingredients { args["ingredients"] = lines.map { $0 as ConvexEncodable? } }
            if let steps = edit.steps { args["steps"] = steps.map { $0 as ConvexEncodable? } }
            if let tags = edit.tags { args["tags"] = tags.map { $0 as ConvexEncodable? } }
            if let prep = edit.prepTime { args["prep_time"] = prep.convexNumber }
            if let cook = edit.cookTime { args["cook_time"] = cook.convexNumber }
            if let servings = edit.servings { args["servings"] = servings.convexNumber }
            if let difficulty = edit.difficulty { args["difficulty"] = difficulty.rawValue }
            if let structured = edit.structuredIngredients {
                args["structuredIngredients"] = structured.map(\.wire)
            }
            // The doubled optional: the outer is "was it mentioned", the inner
            // the value, and an explicit null takes the icon off.
            if let icon = edit.icon { args.updateValue(icon as ConvexEncodable?, forKey: "icon") }
            return try await ConvexConnection.shared.mutate("recipes:update", args: args, as: Recipe.self)
        },
        setPhoto: { homeID, id, photo in
            let storageID = try await ConvexConnection.shared.upload(
                photo.data,
                contentType: photo.contentType,
                signedBy: "recipes:uploadUrl",
                args: ["homeId": homeID]
            )
            return try await ConvexConnection.shared.mutate(
                "recipes:setImage", args: ["id": id, "image": storageID], as: Recipe.self
            )
        },
        removePhoto: { id in
            try await ConvexConnection.shared.mutate(
                "recipes:setImage", args: ["id": id, "image": nil], as: Recipe.self
            )
        },
        parseLines: { lines in
            let sent = lines.map { $0 as ConvexEncodable? }
            return try await ConvexConnection.shared.first(
                "recipes:parseLines", args: ["lines": sent], as: [ParsedIngredient].self
            )
        }
    )

    public static let testValue = RecipesClient()
}

extension DependencyValues {
    public var recipes: RecipesClient {
        get { self[RecipesClient.self] }
        set { self[RecipesClient.self] = newValue }
    }
}
