import Foundation

/// Words and numbers for meal prep, built in reducers (never in a `body`).
enum PrepFormat {
    /// The units a pantry item can be counted in, in the order the picker
    /// offers them.
    static let units = [
        "pc", "g", "kg", "ml", "l", "tsp", "tbsp", "cup",
        "clove", "can", "pack", "bunch", "slice", "pinch",
    ]

    /// A short word for a unit ("tbsp", "yemek k.", "msk").
    static func unit(_ unit: String) -> String {
        String(localized: unitResource(unit))
    }

    static func unitResource(_ unit: String) -> LocalizedStringResource {
        switch unit {
        case "g": L10n.mealprepUnitG
        case "kg": L10n.mealprepUnitKg
        case "ml": L10n.mealprepUnitMl
        case "l": L10n.mealprepUnitL
        case "tsp": L10n.mealprepUnitTsp
        case "tbsp": L10n.mealprepUnitTbsp
        case "cup": L10n.mealprepUnitCup
        case "clove": L10n.mealprepUnitClove
        case "can": L10n.mealprepUnitCan
        case "pack": L10n.mealprepUnitPack
        case "bunch": L10n.mealprepUnitBunch
        case "slice": L10n.mealprepUnitSlice
        case "pinch": L10n.mealprepUnitPinch
        default: L10n.mealprepUnitPc
        }
    }

    /// A number as a person writes it: no trailing zeros, at most two places,
    /// in the app's language.
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(L10n.locale))
    }

    /// "500 g", "1.5 kg", "3" (pieces carry no word), nil with no amount.
    static func amount(_ qty: Double?, _ unit: String?) -> String? {
        guard let qty else { return nil }
        let value = number(qty)
        guard let unit, unit != "pc" else { return value }
        return "\(value) \(Self.unit(unit))"
    }

    /// "Mon 3" for a `YYYY-MM-DD` day key, in the device's calendar.
    static func day(_ key: String) -> String {
        guard let date = MealDate.date(key) else { return key }
        return date.formatted(.dateTime.weekday(.abbreviated).day().locale(L10n.locale))
    }

    /// "1 h 20 min" or "25 min".
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return String(localized: L10n.mealprepMinutes(rest)) }
        if rest == 0 { return String(localized: L10n.mealprepHours(hours)) }
        return String(localized: L10n.mealprepHoursMinutes(hours, rest))
    }

    /// The aisle's order on the list, by the server's own keys.
    static let aisles = ["produce", "meat", "fish", "dairy", "bakery", "pantry", "spices", "frozen"]

    static func aisleTitle(_ aisle: String?) -> LocalizedStringResource {
        switch aisle {
        case "produce": L10n.mealprepAisleProduce
        case "meat": L10n.mealprepAisleMeat
        case "fish": L10n.mealprepAisleFish
        case "dairy": L10n.mealprepAisleDairy
        case "bakery": L10n.mealprepAisleBakery
        case "pantry": L10n.mealprepAislePantry
        case "spices": L10n.mealprepAisleSpices
        case "frozen": L10n.mealprepAisleFrozen
        default: L10n.mealprepAisleOther
        }
    }

    /// Where a day's head count came from, in a few words.
    static func sourceLabel(_ source: ServingsSource) -> LocalizedStringResource {
        switch source {
        case .override: L10n.mealprepServingsSourceYours
        case .presence: L10n.mealprepServingsSourceHome
        case .recipe: L10n.mealprepServingsSourceRecipe
        }
    }
}
