import AppIntents

/// The three buttons on the cooking activity. Each performs in the app's
/// process (`LiveActivityIntent`) and does nothing but pass the request to the
/// cook screen, which owns the state and updates the activity itself.
///
/// Not offered in Shortcuts: a step button means nothing outside a cook.
struct CookingNextStepIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("cooking_intent_next", defaultValue: "Next cooking step", table: "CookingActivity")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await CookingActivityChannel.shared.deliver(.nextStep)
        return .result()
    }
}

struct CookingAddMinuteIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("cooking_intent_add_minute", defaultValue: "Add a minute to the cooking timer", table: "CookingActivity")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await CookingActivityChannel.shared.deliver(.addMinute)
        return .result()
    }
}

struct CookingStopTimerIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("cooking_intent_stop_timer", defaultValue: "Stop the cooking timer", table: "CookingActivity")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await CookingActivityChannel.shared.deliver(.stopTimer)
        return .result()
    }
}
