import Foundation

extension ProFeature {
    /// "Money is part of Plus": what the paywall and a locked screen lead with.
    var paywallTitle: LocalizedStringResource {
        switch self {
        case .calendar: L10n.paywallTitleCalendar
        case .calendarPlus: L10n.paywallTitleCalendarPlus
        case .mealPlanning: L10n.paywallTitleMealPlanning
        case .recipeImport: L10n.paywallTitleRecipeImport
        case .finance: L10n.paywallTitleFinance
        case .shoppingCategories: L10n.paywallTitleShoppingCategories
        case .customMovieLists: L10n.paywallTitleCustomMovieLists
        case .archiveNow: L10n.paywallTitleArchiveNow
        case .eventFromElsewhere: L10n.paywallTitleEventFromElsewhere
        case .expenseFromElsewhere: L10n.paywallTitleExpenseFromElsewhere
        case .issues: L10n.paywallTitleIssues
        case .messages: L10n.paywallTitleMessages
        case .multipleHomes: L10n.paywallTitleMultipleHomes
        case .houseSize: L10n.paywallTitleHouseSize
        case .matureContent: L10n.paywallTitleMatureContent
        }
    }
}
