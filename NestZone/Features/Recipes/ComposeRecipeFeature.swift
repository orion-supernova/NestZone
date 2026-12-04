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

        /// The recipe being edited; nil when writing a new one.
        public var editingID: RecipeID?
        /// The recipe as it was opened, so an edit sends only what changed.
        var original: Recipe?
        /// Each ingredient line as the server reads it (amount, unit, name),
        /// keyed by the trimmed line, for the chips under the field.
        var parsedByLine: [String: ParsedIngredient] = [:]

        /// "Paste a link": the address, and whether the server is reading it.
        public var linkText = ""
        public var isImporting = false

        /// "Scan a cookbook page": the page is being read, the first page as a
        /// cover photo (ready once read), and whether the person wants it as
        /// the cover. Off unless they tick it: a page is not a picture of
        /// the dish. `scanReads` and `scanFailed` are what the screen
        /// announces and ticks on.
        var isReadingPage = false
        var pageUpload: PhotoUpload?
        var attachPage = false
        /// The photo the page a web recipe came from carries, and whether to
        /// keep it as the cover. On by default: unlike a scanned page, it is
        /// the page's picture of the dish. Fetched on save, never before.
        var webPhotoURL: URL?
        var attachWebPhoto = true
        var fromScan = false
        var scanFailed = false
        var scanReads = 0
        /// A scan that waits for the person to say it may replace what they
        /// have written.
        var pendingScan: PendingScan?
        var isConfirmingReplace = false
        @Shared(.pro) public var pro: ProStatus

        public init(homeID: HomeID) { self.homeID = homeID }

        /// Opened on a saved recipe, to change it.
        init(homeID: HomeID, editing recipe: Recipe) {
            self.homeID = homeID
            editingID = recipe.id
            original = recipe
            title = recipe.title
            summary = recipe.summary ?? ""
            ingredients = recipe.ingredients.isEmpty ? [""] : recipe.ingredients
            steps = recipe.steps.isEmpty ? [""] : recipe.steps
            tags = recipe.tags
            prepTime = min(max(recipe.prepTime ?? 0, 0), 10080)
            cookTime = min(max(recipe.cookTime ?? 0, 0), 10080)
            servings = min(max(recipe.servings ?? 2, 1), 100)
            difficulty = recipe.difficulty ?? .easy
            origin = recipe.origin
            sourceURL = recipe.sourceURL
            sourceName = recipe.sourceName
        }

        /// Only what differs from the recipe as opened: an untouched field is
        /// never rewritten (a recipe with no difficulty keeps none).
        func edit() -> RecipeEdit {
            guard let old = original else {
                return RecipeEdit(
                    title: title, summary: summary, ingredients: cleanedIngredients, steps: cleanedSteps,
                    tags: tags, prepTime: prepTime, cookTime: cookTime, servings: servings,
                    difficulty: difficulty, structuredIngredients: structured.isEmpty ? nil : structured
                )
            }
            var edit = RecipeEdit()
            if title != old.title { edit.title = title }
            if summary != (old.summary ?? "") { edit.summary = summary }
            let lines = cleanedIngredients
            if lines != old.ingredients {
                edit.ingredients = lines
                edit.structuredIngredients = structured.isEmpty ? nil : structured
            }
            if cleanedSteps != old.steps { edit.steps = cleanedSteps }
            if tags != old.tags { edit.tags = tags }
            if prepTime != min(max(old.prepTime ?? 0, 0), 10080) { edit.prepTime = prepTime }
            if cookTime != min(max(old.cookTime ?? 0, 0), 10080) { edit.cookTime = cookTime }
            if servings != min(max(old.servings ?? 2, 1), 100) { edit.servings = servings }
            if difficulty != (old.difficulty ?? .easy) { edit.difficulty = difficulty }
            return edit
        }

        public var isEditing: Bool { editingID != nil }

        /// The lines as amounts, when the server read every one of them: a
        /// line it could not read is better left to the server to list as
        /// "not counted" than stored as a name with no amount.
        var structured: [StructuredIngredient] {
            let lines = cleanedIngredients
            let read = lines.compactMap { parsedByLine[$0] }
            guard !lines.isEmpty, read.count == lines.count, read.allSatisfy(\.ok) else { return [] }
            return read.map(StructuredIngredient.init)
        }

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
            prepTime = min(max(draft.prepMinutes ?? 0, 0), 10080)
            cookTime = min(max(draft.cookMinutes ?? 0, 0), 10080)
            servings = min(max(draft.servings ?? servings, 1), 100)
            origin = .web
            sourceURL = draft.sourceURL
            sourceName = draft.sourceName
            webPhotoURL = draft.imageURL.flatMap { RecipePhotoFetcher.isFetchable($0) ? $0 : nil }
            attachWebPhoto = true
        }

        /// What a scanned page found goes into the form for checking. A field
        /// the page did not say is left as it is; the lines it did say replace
        /// what was there, and the recipe is the house's own, not a web one.
        mutating func apply(_ scan: ScannedRecipe) {
            if let found = scan.title, !found.isEmpty { title = found }
            if let found = scan.summary, !found.isEmpty { summary = found }
            if !scan.ingredients.isEmpty { ingredients = scan.ingredients }
            if !scan.steps.isEmpty { steps = scan.steps }
            if let found = scan.servings { servings = min(max(found, 1), 100) }
            if let found = scan.prepMinutes { prepTime = min(max(found, 0), 10080) }
            if let found = scan.cookMinutes { cookTime = min(max(found, 0), 10080) }
            origin = .own
            sourceURL = nil
            sourceName = nil
            fromScan = true
        }

        /// Anything the person has already put in the form.
        var hasWriting: Bool {
            !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !cleanedIngredients.isEmpty || !cleanedSteps.isEmpty
        }

        mutating func commit(_ pending: PendingScan) {
            apply(pending.scan)
            pageUpload = pending.upload
            attachPage = false
            webPhotoURL = nil
            scanReads += 1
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
        /// The screen opened: read the lines it already holds.
        case task
        case addIngredientTapped
        case removeIngredient(Int)
        case addStepTapped
        case removeStep(Int)
        case tagToggled(String)
        case importLinkTapped
        case linkImported(RecipeDraft)
        /// A free house tapped "Scan a cookbook page".
        case scanLocked
        case scanStarted
        case scanRead(ScannedRecipe, PhotoUpload?)
        case replaceConfirmed
        case replaceDeclined
        case submitTapped
        case linesParsed([String], [ParsedIngredient])
        case failed(AppError)
        case finished
        /// An edit was saved: the stored recipe.
        case edited(Recipe)
        case binding(BindingAction<State>)
    }

    @Dependency(\.recipes) var recipes
    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall
    @Dependency(\.continuousClock) var clock

    private enum CancelID { case parse }

    public init() {}

    /// Asks the server how it reads these lines, once the typing has stopped.
    private func parse(_ lines: [String], _ state: inout State) -> Effect<Action> {
        guard !lines.isEmpty else {
            state.parsedByLine = [:]
            return .cancel(id: CancelID.parse)
        }
        let asked = Array(lines.prefix(100))
        return .run { send in
            try await clock.sleep(for: .milliseconds(450))
            await send(.linesParsed(asked, try await recipes.parseLines(asked)))
        } catch: { _, _ in
            // A preview that does not arrive is no preview. The server reads
            // the lines itself when the recipe is saved.
        }
        .cancellable(id: CancelID.parse, cancelInFlight: true)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return parse(state.cleanedIngredients, &state)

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

            case .scanLocked:
                return .run { _ in paywall.request(.recipeImport) }

            case .scanStarted:
                state.isReadingPage = true
                state.scanFailed = false
                state.inlineError = nil
                return .none

            case let .scanRead(scan, upload):
                state.isReadingPage = false
                guard !scan.isEmpty else {
                    state.scanFailed = true
                    return .none
                }
                let pending = PendingScan(scan: scan, upload: upload)
                if state.hasWriting {
                    state.pendingScan = pending
                    state.isConfirmingReplace = true
                } else {
                    state.commit(pending)
                }
                return .none

            case .replaceConfirmed:
                if let pending = state.pendingScan { state.commit(pending) }
                state.pendingScan = nil
                return .none

            case .replaceDeclined:
                state.pendingScan = nil
                return .none

            case let .linesParsed(lines, parsed):
                guard lines.count == parsed.count else { return .none }
                state.parsedByLine = Dictionary(zip(lines, parsed), uniquingKeysWith: { first, _ in first })
                return .none

            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                if let id = state.editingID {
                    let edit = state.edit()
                    return .run { send in
                        await send(.edited(try await recipes.update(id, edit)))
                    } catch: { error, send in
                        await send(.failed(AppError(error)))
                    }
                }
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
                    sourceName: state.sourceName,
                    structuredIngredients: state.structured
                )
                let cover = state.attachPage ? state.pageUpload : nil
                let webPhoto = cover == nil && state.attachWebPhoto ? state.webPhotoURL : nil
                return .run { [homeID = state.homeID] send in
                    let created = try await recipes.create(new)
                    // The recipe is saved, so the sheet closes now. A cover is
                    // never waited for: it goes up from work that outlives the
                    // sheet, and one that does not is one the person can add
                    // from the recipe, so it is not an error.
                    await send(.finished)
                    if cover != nil || webPhoto != nil {
                        let recipes = recipes
                        Task.detached(priority: .utility) {
                            if let cover {
                                _ = try? await recipes.setPhoto(homeID, created.id, cover)
                            } else if let webPhoto, let upload = await RecipePhotoFetcher.upload(from: webPhoto) {
                                _ = try? await recipes.setPhoto(homeID, created.id, upload)
                            }
                        }
                    }
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .failed(error):
                state.isSubmitting = false
                state.isImporting = false
                state.inlineError = error.errorDescription
                return .none

            case .finished, .edited, .binding:
                return .none
            }
        }
        // The preview under each ingredient: what the server reads, asked a
        // moment after the typing stops (the sleep is the debounce). On the
        // whole reducer, so adding, removing and typing all count.
        .onChange(of: { $0.cleanedIngredients }) { _, lines in
            Reduce { state, _ in parse(lines, &state) }
        }
    }
}

/// A scan read while the form already holds the person's own words.
struct PendingScan: Equatable {
    var scan: ScannedRecipe
    var upload: PhotoUpload?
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
