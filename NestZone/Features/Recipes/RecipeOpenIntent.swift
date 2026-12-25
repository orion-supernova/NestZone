import ComposableArchitecture

/// What to do as soon as a recipe's page opens, when it was asked for from
/// tonight's card: start cooking, or put what it needs on the list.
///
/// In memory and used once. The page is built by the tab container from a
/// route that carries only the recipe, so the wish travels beside it.
struct RecipeOpenIntent: Equatable, Sendable {
    enum Act: Equatable, Sendable { case cook, shop }

    var recipeID: RecipeID
    var act: Act
}

extension SharedReaderKey where Self == InMemoryKey<RecipeOpenIntent?>.Default {
    static var recipeOpenIntent: Self { Self[.inMemory("recipeOpenIntent"), default: nil] }
}
