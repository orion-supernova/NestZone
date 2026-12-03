import Foundation

/// What a button on the lock screen or the Dynamic Island asks the cook screen
/// to do. The intents post these; `RecipeDetailFeature` does them, so the
/// screen and the activity never disagree about which step it is.
public enum CookingCommand: String, Codable, Sendable {
    case nextStep
    case addMinute
    case stopTimer
}
