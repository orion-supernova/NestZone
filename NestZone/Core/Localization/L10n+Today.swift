// Today's cards, tiles and the dock (2.3.0).
import Foundation

extension L10n {
    private static func t(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    public static var todayClaim: LocalizedStringResource { t("today_claim", "I'll do it") }
    public static var todayPaidStamp: LocalizedStringResource { t("today_paid_stamp", "PAID") }
    public static var todayYoursNow: LocalizedStringResource { t("today_yours_now", "Yours") }
    public static var todayUnclaimed: LocalizedStringResource { t("today_unclaimed", "Nobody's on it yet") }

    public static func todayChoreYours(_ when: String) -> LocalizedStringResource {
        t("today_chore_yours", "Yours, \(when)")
    }

    public static func todayChoreNobody(_ when: String) -> LocalizedStringResource {
        t("today_chore_nobody", "Nobody's taken it, \(when)")
    }

    public static func todayMoreCards(_ count: Int) -> LocalizedStringResource {
        t("today_more_cards", "\(count) more")
    }

    public static var todayTonight: LocalizedStringResource { t("today_tonight", "Tonight") }

    public static func todayFilmsLeft(_ count: Int) -> LocalizedStringResource {
        t("today_films_left", "Films left: \(count)")
    }

    public static var todaySeeMatches: LocalizedStringResource { t("today_see_matches", "See matches") }
    public static var todayPickTogether: LocalizedStringResource { t("today_pick_together", "Pick one together") }
    public static var todayUseMenu: LocalizedStringResource { t("today_use_menu", "Make it dinner") }

    public static var dockCook: LocalizedStringResource { t("dock_cook", "Cook") }
    public static var dockVote: LocalizedStringResource { t("dock_vote", "Vote") }
    public static var dockUse: LocalizedStringResource { t("dock_use", "Yes") }

    public static func dockPage(_ index: Int, _ count: Int) -> LocalizedStringResource {
        t("dock_page", "\(index) of \(count)")
    }
}
