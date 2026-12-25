// Movie night's card in the Movies place.
import Foundation

extension L10n {
    private static func m(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// %lld left for you
    public static func movienightLeftForYou(_ count: Int) -> LocalizedStringResource {
        m("movienight_left_for_you", "\(count) left for you")
    }

    /// %lld finished
    public static func movienightPeopleDone(_ count: Int) -> LocalizedStringResource {
        m("movienight_people_done", "\(count) finished")
    }

    /// Keep choosing
    public static var movienightKeepChoosing: LocalizedStringResource {
        m("movienight_keep_choosing", "Keep choosing")
    }

    /// Add missing
    public static var mealsAddMissingShort: LocalizedStringResource {
        m("meals_add_missing_short", "Add missing")
    }
}
