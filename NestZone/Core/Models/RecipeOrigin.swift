import Foundation

/// Where a saved recipe came from, said on its card and its page.
///
/// The server stores it (`recipes.origin`) from this release on; a recipe
/// saved before that has none, so it is worked out from what it does have: a
/// source link means the web, nothing means the house wrote it.
public enum RecipeOrigin: String, Codable, CaseIterable, Sendable {
    /// Written by somebody in the house.
    case own
    /// Saved from the Explore collection.
    case explore
    /// Imported from a recipe site.
    case web
}
