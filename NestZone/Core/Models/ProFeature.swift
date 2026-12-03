import Foundation

/// Everything NestZone Plus gates, in one list.
///
/// Every gate in the app asks this enum, and the server throws the same names
/// (`ConvexError { code: "PRO_REQUIRED", feature }`), so what is Plus is a
/// decision made here and in `lib/pro.ts` and nowhere else. The raw values are
/// the server's.
public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    /// The shared calendar used to be Plus as a whole. It is free now; this
    /// name stays so an older server's refusal still decodes, and nothing in
    /// the app gates on it (`calendarPlus` is what Plus adds).
    case calendar
    /// What Plus adds to the calendar: your own calendars shared into the
    /// house and a housemate's copied into yours, and money, a menu and
    /// shopping on an event.
    case calendarPlus
    /// Planning dinners past tomorrow, and the week's shopping from them.
    case mealPlanning
    /// Filling a recipe from a link.
    case recipeImport
    case finance
    case shoppingCategories
    case customMovieLists
    case archiveNow
    /// Making an event from somewhere other than the Calendar. Free now, like
    /// the calendar (a dinner party is `calendarPlus`); kept for the same
    /// reason as `calendar`.
    case eventFromElsewhere
    /// Logging money from somewhere other than Money: Add anything, a problem's
    /// cost.
    case expenseFromElsewhere
    /// House problems, as a whole: reporting, moving along, commenting, and
    /// everything a problem's plan books (a visit, parts, a chore).
    case issues
    /// Messages, as a whole: sending, editing, a new conversation. A free house
    /// keeps reading what it has said, and deleting its own words stays.
    case messages
    /// A second home, created or joined. Someone already in two keep them.
    case multipleHomes
    /// A third person in the house. A free house is for two; the card that
    /// joins and the invite that asks for someone both end here.
    case houseSize
    /// Adult titles in the movie catalogue, in search and in the game.
    case matureContent

    public var id: String { rawValue }

    /// An unknown name from a newer server is `nil`, never a crash.
    public init?(serverName: String?) {
        guard let serverName, let feature = Self(rawValue: serverName) else { return nil }
        self = feature
    }

    public var symbol: String {
        switch self {
        case .calendar, .eventFromElsewhere: "calendar.badge.clock"
        case .calendarPlus: "calendar.badge.plus"
        case .mealPlanning: "fork.knife.circle.fill"
        case .recipeImport: "link.badge.plus"
        case .finance, .expenseFromElsewhere: "dollarsign.circle.fill"
        case .shoppingCategories: "cart.fill"
        case .customMovieLists: "film.stack.fill"
        case .archiveNow: "archivebox.fill"
        case .issues: "wrench.adjustable.fill"
        case .messages: "bubble.left.and.bubble.right.fill"
        case .multipleHomes: "house.fill"
        case .houseSize: "person.3.fill"
        case .matureContent: "eye.trianglebadge.exclamationmark"
        }
    }

    /// The modules that are Plus as a whole, as opposed to one control.
    public var module: HubModule? {
        switch self {
        case .finance: .finance
        case .issues: .maintenance
        default: nil
        }
    }
}
