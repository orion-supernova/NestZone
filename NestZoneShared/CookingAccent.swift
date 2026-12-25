import SwiftUI
import UIKit

/// The household's accent, as the cooking activity wears it.
///
/// The extension cannot reach `AppTheme` or `Palette` (they pull in the whole
/// design system), so this is the five themes' accent *as words and glyphs*
/// (`AppTheme.ink`) and *as a fill under white* (`AppTheme.accentFill`), copied
/// by value and kept as stored constants, never built in a `body`. When a
/// theme's colours change in `Palette`, change them here too.
enum CookingAccent {
    struct Set {
        /// Rings, bars and glyphs: legible on the lock screen in both looks.
        let ink: Color
        /// A button that carries white words.
        let fill: Color
    }

    static func set(for themeID: String) -> Set {
        switch themeID {
        case "paper": paper
        case "cyberpunk": cyberpunk
        case "retroWave": retroWave
        case "neonNight": neonNight
        case "deepOcean": deepOcean
        default: basic
        }
    }

    // Light, dark, and each under Increase Contrast: the same four faces as
    // `Palette.ink*` and `Palette.fill*`.
    // The activity's button writes in white, so the fill stays aubergine.
    private static let paper = Set(ink: face("4A1F55", "F3DFC1", "2A1730", "FFEFD8"), fill: face("5B2A66", "7A3D88", "45194F", "5B2A66"))
    private static let basic = Set(ink: face("7B38ED", "B792F5", "5913D0", "D4BFF9"), fill: face("7C3AED", "7C3AED", "681CEA", "681CEA"))
    private static let cyberpunk = Set(ink: face("C80060", "FF7CBB", "980049", "FFB9DB"), fill: face("E5006D", "E5006D", "AF0054", "AF0054"))
    private static let retroWave = Set(ink: face("CD004A", "FF8CB5", "9C0038", "FFC6DB"), fill: face("E80053", "E80053", "B10040", "B10040"))
    private static let neonNight = Set(ink: face("0A7552", "12D091", "08583D", "7BF4CB"), fill: face("0C855D", "0C855D", "096446", "096446"))
    private static let deepOcean = Set(ink: face("1D4ED8", "839FEE", "1840B1", "B3C5F5"), fill: face("1D4ED8", "1D4ED8", "1C4BCF", "1C4BCF"))

    private static func face(_ light: String, _ dark: String, _ lightHigh: String, _ darkHigh: String) -> Color {
        let colors = [light, dark, lightHigh, darkHigh].map { UIColor(Color(hex: UInt32($0, radix: 16) ?? 0)) }
        return Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            return traits.userInterfaceStyle == .dark ? colors[high ? 3 : 1] : colors[high ? 2 : 0]
        })
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
