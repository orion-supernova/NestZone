// Places in colour, and Nestie's room (2.3.0).
import Foundation

extension L10n {
    private static func p(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// Paper
    public static var themePaper: LocalizedStringResource {
        p("theme_paper", "Paper")
    }

    /// Places in colour
    public static var settingsPlacesColour: LocalizedStringResource {
        p("settings_places_colour", "Places in colour")
    }

    /// Each place gets its own colour and a little scene.
    public static var settingsPlacesColourFooter: LocalizedStringResource {
        p("settings_places_colour_footer", "Each place gets its own colour and a little scene.")
    }
}
