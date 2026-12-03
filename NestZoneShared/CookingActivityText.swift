import Foundation

/// The words on the cooking activity, in `CookingActivity.xcstrings`.
///
/// The widget extension cannot see `L10n` (it is the app's), so what it says
/// lives here, in a catalog of its own that both targets carry. The same rules
/// hold: nothing visible is a literal, Turkish is written as Turkish, and each
/// resource is built for the locale it is told (`CookingActivityAttributes.locale`)
/// because the extension cannot read the in-app language picker.
enum CookingActivityText {
    private static func r(
        _ key: StaticString,
        _ value: String.LocalizationValue,
        _ locale: Locale
    ) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, table: "CookingActivity", locale: locale, bundle: .main)
    }

    /// Step 3 of 7
    static func stepOf(_ step: Int, _ count: Int, _ locale: Locale) -> LocalizedStringResource {
        r("cooking_step_of", "Step \(step) of \(count)", locale)
    }

    /// Step 3. Where a timer was started.
    static func timerStep(_ step: Int, _ locale: Locale) -> LocalizedStringResource {
        r("cooking_timer_step", "Step \(step)", locale)
    }

    /// Next
    static func next(_ locale: Locale) -> LocalizedStringResource { r("cooking_next", "Next", locale) }
    /// Next step
    static func nextA11y(_ locale: Locale) -> LocalizedStringResource { r("cooking_next_a11y", "Next step", locale) }
    /// Finish. The last step's button.
    static func finish(_ locale: Locale) -> LocalizedStringResource { r("cooking_finish", "Finish", locale) }
    /// +1 min
    static func addMinute(_ locale: Locale) -> LocalizedStringResource { r("cooking_add_minute", "+1 min", locale) }
    /// Add one minute
    static func addMinuteA11y(_ locale: Locale) -> LocalizedStringResource { r("cooking_add_minute_a11y", "Add one minute", locale) }
    /// Stop
    static func stop(_ locale: Locale) -> LocalizedStringResource { r("cooking_stop", "Stop", locale) }
    /// Stop timer
    static func stopA11y(_ locale: Locale) -> LocalizedStringResource { r("cooking_stop_a11y", "Stop timer", locale) }
    /// Time's up
    static func timesUp(_ locale: Locale) -> LocalizedStringResource { r("cooking_times_up", "Time's up", locale) }
    /// Enjoy your meal!
    static func enjoy(_ locale: Locale) -> LocalizedStringResource { r("cooking_enjoy", "Enjoy your meal!", locale) }
    /// Cooking Lasagne, step 3 of 7
    static func summaryA11y(_ title: String, _ step: Int, _ count: Int, _ locale: Locale) -> LocalizedStringResource {
        r("cooking_summary_a11y", "Cooking \(title), step \(step) of \(count)", locale)
    }
    /// Finished cooking Lasagne
    static func finishedA11y(_ title: String, _ locale: Locale) -> LocalizedStringResource {
        r("cooking_finished_a11y", "Finished cooking \(title)", locale)
    }
}
