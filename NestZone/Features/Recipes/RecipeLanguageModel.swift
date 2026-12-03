import FoundationModels
import Foundation
import OSLog

/// What the language model fills in. Guided generation: the model cannot
/// answer outside this shape, so there is nothing to parse.
@available(iOS 26.0, *)
@Generable
struct GeneratedRecipePage {
    @Guide(description: "True only when the text holds one complete recipe with a list of ingredients and the steps to make it. False for a list of recipes, an article, a review or a page that only mentions food.")
    var isRecipe: Bool

    @Guide(description: "The recipe's name, as written on the page.")
    var title: String

    @Guide(description: "Every ingredient with its amount, one item each, as written on the page. Never add one that is not there.")
    var ingredients: [String]

    @Guide(description: "The method as separate steps in order, as written on the page. Never add a step that is not there.")
    var steps: [String]

    @Guide(description: "How many servings the recipe makes, only if the page says.")
    var servings: Int?

    @Guide(description: "Total minutes to make it, only if the page says.")
    var minutes: Int?
}

/// Apple's models, behind the one question: is there a recipe in this text?
///
/// Private Cloud Compute (iOS 27) first, when it is available: a page's
/// text is longer than the on-device model's window, and PCC runs on Apple's
/// own servers with no storage. The on-device model is the fallback, and what
/// every iOS 26 phone has.
@available(iOS 26.0, *)
enum RecipeLanguageModel {
    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "RecipeReader")

    private static let instructions = """
    You read the text of a web page. If it holds one complete recipe, copy it out exactly as written: \
    the title, every ingredient with its amount, and every step in order. Never invent, merge or \
    reword anything. If the page is not one recipe, answer isRecipe false.
    """

    static func read(text: String, pageURL: String, siteName: String?) async throws -> RecipeDraft? {
        if #available(iOS 27.0, *) {
            let cloud = PrivateCloudComputeLanguageModel()
            if cloud.isAvailable {
                let session = LanguageModelSession(model: cloud, instructions: instructions)
                if let page = try await respond(session, RecipePageReader.focus(text, limit: 24_000)) {
                    return draft(page, pageURL: pageURL, siteName: siteName)
                }
            }
        }
        let model = SystemLanguageModel.default
        guard model.availability == .available else { return nil }
        let session = LanguageModelSession(model: model, instructions: instructions)
        guard let page = try await respond(session, RecipePageReader.focus(text, limit: 5_500)) else { return nil }
        return draft(page, pageURL: pageURL, siteName: siteName)
    }

    private static func respond(_ session: LanguageModelSession, _ text: String) async throws -> GeneratedRecipePage? {
        do {
            let response = try await session.respond(to: "Page text:\n\(text)", generating: GeneratedRecipePage.self)
            return response.content
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A refusal, a window too small or a model that went away: all
            // read as "this did not work", and the caller moves on.
            log.info("model read failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static func draft(_ page: GeneratedRecipePage, pageURL: String, siteName: String?) -> RecipeDraft? {
        guard page.isRecipe else { return nil }
        let ingredients = page.ingredients.map(RecipeJSONLD.clean).filter { !$0.isEmpty }
        let steps = page.steps.map(RecipeJSONLD.clean).filter { !$0.isEmpty }
        let draft = RecipeDraft(
            title: RecipeJSONLD.clean(page.title),
            ingredients: ingredients,
            steps: steps,
            servings: page.servings.flatMap { $0 > 0 ? $0 : nil },
            cookMinutes: page.minutes.flatMap { $0 > 0 ? $0 : nil },
            sourceURL: pageURL,
            sourceName: siteName
        )
        return draft.isUsable ? draft : nil
    }
}
