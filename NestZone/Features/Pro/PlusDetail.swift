import SwiftUI

/// One thing Plus adds, as the details page lists it: a symbol in its tint, a
/// one-line title and what a person can do with it.
///
/// A table built once, not in a `body`: the colours are `Palette` constants
/// and the copy is resolved where it is drawn.
struct PlusDetail: Identifiable {
    let feature: ProFeature
    let symbol: String
    let tint: Color
    let title: LocalizedStringResource
    let text: LocalizedStringResource

    /// One feature may be several rows (Calendar Plus is three), so the symbol
    /// is part of the identity.
    var id: String { feature.rawValue + symbol }
}

/// The page's sections, in reading order. Every `ProFeature` that still gates
/// something has a line (`PlusDetail.groups` is checked against
/// `ProFeature.allCases` in Debug), so a new gate cannot ship without a line
/// saying what it is.
struct PlusDetailGroup: Identifiable {
    let title: LocalizedStringResource
    let details: [PlusDetail]

    var id: ProFeature { details[0].feature }
}

extension PlusDetail {
    static let groups: [PlusDetailGroup] = {
        let groups = [
            PlusDetailGroup(title: L10n.plusGroupPlan, details: [
                PlusDetail(feature: .calendarPlus, symbol: "calendar.badge.plus", tint: Palette.eventParty,
                           title: L10n.plusFeatureCalendarPlanTitle, text: L10n.plusFeatureCalendarPlanText),
                PlusDetail(feature: .calendarPlus, symbol: "clock.badge.questionmark", tint: Palette.cyan,
                           title: L10n.plusFeatureFindTimeTitle, text: L10n.plusFeatureFindTimeText),
                PlusDetail(feature: .calendarPlus, symbol: "fork.knife", tint: Palette.amber,
                           title: L10n.plusFeatureHomeDinnerTitle, text: L10n.plusFeatureHomeDinnerText),
                PlusDetail(feature: .calendarPlus, symbol: "airplane", tint: Palette.violet,
                           title: L10n.plusFeatureAwayTitle, text: L10n.plusFeatureAwayText),
                PlusDetail(feature: .mealPlanning, symbol: "calendar.badge.clock", tint: Palette.amber,
                           title: L10n.plusFeatureMealPlanTitle, text: L10n.plusFeatureMealPlanText),
                PlusDetail(feature: .recipeImport, symbol: "link.badge.plus", tint: Palette.cyan,
                           title: L10n.plusFeatureRecipeImportTitle, text: L10n.plusFeatureRecipeImportText),
            ]),
            PlusDetailGroup(title: L10n.plusGroupMoney, details: [
                PlusDetail(feature: .finance, symbol: "dollarsign.circle.fill", tint: Palette.indigo,
                           title: L10n.plusFeatureMoneyTitle, text: L10n.plusFeatureMoneyText),
                PlusDetail(feature: .expenseFromElsewhere, symbol: "plus.circle.fill", tint: Palette.cyan,
                           title: L10n.plusFeatureExpenseTitle, text: L10n.plusFeatureExpenseText),
            ]),
            PlusDetailGroup(title: L10n.plusGroupHouse, details: [
                PlusDetail(feature: .issues, symbol: "wrench.adjustable.fill", tint: Palette.eventOutdoor,
                           title: L10n.plusFeatureIssuesTitle, text: L10n.plusFeatureIssuesText),
                PlusDetail(feature: .messages, symbol: "bubble.left.and.bubble.right.fill", tint: Palette.amber,
                           title: L10n.plusFeatureMessagesTitle, text: L10n.plusFeatureMessagesText),
                PlusDetail(feature: .shoppingCategories, symbol: "cart.fill", tint: Palette.success,
                           title: L10n.plusFeatureShoppingTitle, text: L10n.plusFeatureShoppingText),
                PlusDetail(feature: .archiveNow, symbol: "archivebox.fill", tint: Palette.eventChore,
                           title: L10n.plusFeatureArchiveTitle, text: L10n.plusFeatureArchiveText),
            ]),
            PlusDetailGroup(title: L10n.plusGroupMovies, details: [
                PlusDetail(feature: .customMovieLists, symbol: "film.stack.fill", tint: Palette.violet,
                           title: L10n.plusFeatureListsTitle, text: L10n.plusFeatureListsText),
                PlusDetail(feature: .matureContent, symbol: "eye.trianglebadge.exclamationmark", tint: Palette.eventDeadline,
                           title: L10n.plusFeatureMatureTitle, text: L10n.plusFeatureMatureText),
            ]),
            PlusDetailGroup(title: L10n.plusGroupHomes, details: [
                PlusDetail(feature: .multipleHomes, symbol: "house.fill", tint: Palette.oceanBlue,
                           title: L10n.plusFeatureHomesTitle, text: L10n.plusFeatureHomesText),
                PlusDetail(feature: .houseSize, symbol: "person.3.fill", tint: Palette.hotPink,
                           title: L10n.plusFeatureHouseSizeTitle, text: L10n.plusFeatureHouseSizeText),
            ]),
        ]
        #if DEBUG
        // The two the calendar's going free retired are kept only to decode.
        let retired: Set<ProFeature> = [.calendar, .eventFromElsewhere]
        let listed = Set(groups.flatMap(\.details).map(\.feature))
        assert(listed == Set(ProFeature.allCases).subtracting(retired), "A Plus feature has no line on the details page.")
        #endif
        return groups
    }()
}
