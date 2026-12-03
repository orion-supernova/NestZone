import ComposableArchitecture
import Foundation
import SwiftUI

/// Writing a new recipe, or checking one that was read off a page or a link
/// before it is saved.
@Reducer
public struct ComposeRecipeFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var title = ""
        public var summary = ""
        public var ingredients: [String] = [""]
        public var steps: [String] = [""]
        public var tags: [String] = []
        public var prepTime = 15
        public var cookTime = 30
        public var servings = 2
        public var difficulty: Recipe.Difficulty = .easy
        public var isSubmitting = false
        public var inlineError: String?

        /// Where it came from, saved with it. A recipe read off a page is
        /// `web`, with the page and the site's name.
        var origin: RecipeOrigin = .own
        var sourceURL: String?
        var sourceName: String?

        /// "Paste a link": the address, and whether the server is reading it.
        public var linkText = ""
        public var isImporting = false
        @Shared(.pro) public var pro: ProStatus

        public init(homeID: HomeID) { self.homeID = homeID }

        /// Opened on a draft the person is to check.
        init(homeID: HomeID, draft: RecipeDraft) {
            self.homeID = homeID
            apply(draft)
        }

        mutating func apply(_ draft: RecipeDraft) {
            title = draft.title
            summary = draft.summary ?? ""
            ingredients = draft.ingredients.isEmpty ? [""] : draft.ingredients
            steps = draft.steps.isEmpty ? [""] : draft.steps
            prepTime = min(max(draft.prepMinutes ?? 0, 0), 240)
            cookTime = min(max(draft.cookMinutes ?? 0, 0), 480)
            servings = min(max(draft.servings ?? servings, 1), 20)
            origin = .web
            sourceURL = draft.sourceURL
            sourceName = draft.sourceName
        }

        public var canSubmit: Bool {
            !isSubmitting && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        public var canImport: Bool {
            !isImporting && Self.url(from: linkText) != nil
        }

        /// What was pasted, as an address: a scheme is added when it is
        /// missing, and only http(s) is an address.
        static func url(from text: String) -> URL? {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
            let full = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
            guard let url = URL(string: full), let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https", let host = url.host(), host.contains(".") else { return nil }
            return url
        }

        /// Blank rows are scaffolding for typing, not content.
        var cleanedIngredients: [String] {
            ingredients.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        var cleanedSteps: [String] {
            steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
    }

    public enum Action: Equatable, BindableAction {
        case addIngredientTapped
        case removeIngredient(Int)
        case addStepTapped
        case removeStep(Int)
        case tagToggled(String)
        case importLinkTapped
        case linkImported(RecipeDraft)
        case submitTapped
        case failed(AppError)
        case finished
        case binding(BindingAction<State>)
    }

    @Dependency(\.recipes) var recipes
    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .addIngredientTapped:
                state.ingredients.append("")
                return .none

            case let .removeIngredient(index):
                guard state.ingredients.indices.contains(index) else { return .none }
                state.ingredients.remove(at: index)
                if state.ingredients.isEmpty { state.ingredients = [""] }
                return .none

            case .addStepTapped:
                state.steps.append("")
                return .none

            case let .removeStep(index):
                guard state.steps.indices.contains(index) else { return .none }
                state.steps.remove(at: index)
                if state.steps.isEmpty { state.steps = [""] }
                return .none

            case let .tagToggled(tag):
                if let index = state.tags.firstIndex(of: tag) {
                    state.tags.remove(at: index)
                } else if state.tags.count < RecipeTag.maxSelectable {
                    state.tags.append(tag)
                }
                return .none

            // A recipe from a link needs the server to fetch the page (this
            // screen has no page loaded), and it is Plus.
            case .importLinkTapped:
                guard let url = State.url(from: state.linkText), !state.isImporting else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.recipeImport) }
                }
                state.isImporting = true
                state.inlineError = nil
                return .run { [homeID = state.homeID] send in
                    let imported = try await calendarPlus.importRecipe(homeID, url.absoluteString)
                    var draft = RecipeDraft(imported, sourceName: url.host().map(RecipeSiteName.display))
                    if draft.sourceURL.isEmpty { draft.sourceURL = url.absoluteString }
                    guard draft.isUsable || imported.complete else {
                        await send(.failed(.refused(.importNoRecipe)))
                        return
                    }
                    await send(.linkImported(draft))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .linkImported(draft):
                state.isImporting = false
                state.linkText = ""
                state.apply(draft)
                return .none

            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                let new = NewRecipe(
                    title: state.title,
                    summary: state.summary.isEmpty ? nil : state.summary,
                    ingredients: state.cleanedIngredients,
                    steps: state.cleanedSteps,
                    tags: state.tags,
                    prepTime: state.prepTime,
                    cookTime: state.cookTime,
                    servings: state.servings,
                    difficulty: state.difficulty,
                    homeID: state.homeID,
                    origin: state.origin,
                    sourceURL: state.sourceURL,
                    sourceName: state.sourceName
                )
                return .run { send in
                    _ = try await recipes.create(new)
                    await send(.finished)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .failed(error):
                state.isSubmitting = false
                state.isImporting = false
                state.inlineError = error.errorDescription
                return .none

            case .finished, .binding:
                return .none
            }
        }
    }
}

/// A site's name as a person would say it: the host, without `www.`.
enum RecipeSiteName {
    static func display(_ host: String) -> String {
        host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

public enum RecipeTag {
    public static let maxSelectable = 5
    public static let suggestions = [
        "breakfast", "lunch", "dinner", "dessert", "snack",
        "vegetarian", "vegan", "quick", "healthy", "comfort",
    ]
}

extension Recipe.Difficulty {
    public var title: LocalizedStringResource {
        switch self {
        case .easy: L10n.recipesDifficultyEasy
        case .medium: L10n.recipesDifficultyMedium
        case .hard: L10n.recipesDifficultyHard
        }
    }

    public var tint: Color {
        switch self {
        case .easy: Palette.success
        case .medium: Palette.warning
        case .hard: Palette.danger
        }
    }
}
