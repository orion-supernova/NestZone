import Foundation

/// A recipe read off a page or a link, not yet saved: what the composer opens
/// with, for the person to check.
public struct RecipeDraft: Equatable, Sendable {
    var title: String
    var summary: String?
    var ingredients: [String]
    var steps: [String]
    var servings: Int?
    var prepMinutes: Int?
    var cookMinutes: Int?
    var imageURL: URL?
    var sourceURL: String
    var sourceName: String?

    /// Enough to be a recipe at all: a title, two ingredients and two steps.
    /// Anything less is a page that merely mentions one.
    var isUsable: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && ingredients.count >= 2 && steps.count >= 2
    }

    init(
        title: String, summary: String? = nil, ingredients: [String], steps: [String],
        servings: Int? = nil, prepMinutes: Int? = nil, cookMinutes: Int? = nil,
        imageURL: URL? = nil, sourceURL: String, sourceName: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.ingredients = ingredients
        self.steps = steps
        self.servings = servings
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.imageURL = imageURL
        self.sourceURL = sourceURL
        self.sourceName = sourceName
    }

    /// The server's own read of a link, as a draft.
    init(_ imported: ImportedRecipe, sourceName: String? = nil) {
        self.init(
            title: imported.title,
            summary: imported.description,
            ingredients: imported.ingredients,
            steps: imported.steps,
            servings: imported.servings,
            prepMinutes: imported.prepMinutes,
            cookMinutes: imported.cookMinutes,
            imageURL: imported.imageURL,
            sourceURL: imported.sourceURL,
            sourceName: sourceName
        )
    }
}
