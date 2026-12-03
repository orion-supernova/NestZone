import Foundation

/// The words on the shopping, movie night and Tonight activities, in
/// `LiveActivities.xcstrings`. The same rules as `CookingActivityText`: nothing
/// visible is a literal, Turkish is written as Turkish, and each resource is
/// built for the locale it is told (`...Attributes.locale`), because the
/// extension cannot read the in-app language picker.
enum LiveActivityText {
    private static func r(
        _ key: StaticString,
        _ value: String.LocalizationValue,
        _ locale: Locale
    ) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, table: "LiveActivities", locale: locale, bundle: .main)
    }

    // MARK: Shopping trip

    static func shopTitle(_ l: Locale) -> LocalizedStringResource { r("live_shop_title", "Shopping trip", l) }
    static func shopLeft(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_shop_left", "\(n) left", l) }
    static func shopBought(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_shop_bought", "\(n) bought", l) }
    static func shopNext(_ l: Locale) -> LocalizedStringResource { r("live_shop_next", "Next up", l) }
    static func shopFinish(_ l: Locale) -> LocalizedStringResource { r("live_shop_finish", "Done shopping", l) }
    static func shopAllBought(_ l: Locale) -> LocalizedStringResource { r("live_shop_all_bought", "Everything's bought", l) }
    static func shopEnded(_ l: Locale) -> LocalizedStringResource { r("live_shop_ended", "Shopping done", l) }
    static func shopA11y(left: Int, bought: Int, _ l: Locale) -> LocalizedStringResource {
        r("live_shop_a11y", "Shopping trip, \(left) left, \(bought) bought", l)
    }

    // MARK: Movie night

    static func movieTitle(_ l: Locale) -> LocalizedStringResource { r("live_movie_title", "Movie night", l) }
    static func movieVoted(_ voted: Int, of members: Int, _ l: Locale) -> LocalizedStringResource {
        r("live_movie_voted", "\(voted) of \(members) have voted", l)
    }
    static func movieNoVotes(_ l: Locale) -> LocalizedStringResource { r("live_movie_no_votes", "No votes yet", l) }
    static func movieLeading(_ title: String, _ l: Locale) -> LocalizedStringResource { r("live_movie_leading", "Leading: \(title)", l) }
    static func movieYes(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_movie_yes", "\(n) yes", l) }
    static func movieMatch(_ l: Locale) -> LocalizedStringResource { r("live_movie_match", "It's a match!", l) }
    static func movieSwipe(_ l: Locale) -> LocalizedStringResource { r("live_movie_swipe", "Keep swiping", l) }
    static func movieOpen(_ l: Locale) -> LocalizedStringResource { r("live_movie_open", "Open", l) }
    static func movieA11y(_ title: String, voted: Int, members: Int, _ l: Locale) -> LocalizedStringResource {
        r("live_movie_a11y", "\(title), \(voted) of \(members) have voted", l)
    }
    static func movieNoVotesA11y(_ title: String, _ l: Locale) -> LocalizedStringResource {
        r("live_movie_no_votes_a11y", "\(title), no votes yet", l)
    }
    static func movieMatchA11y(_ title: String, _ l: Locale) -> LocalizedStringResource {
        r("live_movie_match_a11y", "Movie night match: \(title)", l)
    }

    // MARK: Tonight

    static func tonightTitle(_ l: Locale) -> LocalizedStringResource { r("live_tonight_title", "Tonight", l) }
    static func tonightCook(_ title: String?, _ l: Locale) -> LocalizedStringResource {
        guard let title else { return r("live_tonight_cook", "Cooking at home", l) }
        return r("live_tonight_cook_titled", "\(title) at home", l)
    }
    static func tonightOrder(_ title: String?, _ l: Locale) -> LocalizedStringResource {
        guard let title else { return r("live_tonight_order", "Ordering in", l) }
        return r("live_tonight_order_titled", "Ordering \(title)", l)
    }
    static func tonightOut(_ title: String?, _ l: Locale) -> LocalizedStringResource {
        guard let title else { return r("live_tonight_out", "Eating out", l) }
        return r("live_tonight_out_titled", "Out at \(title)", l)
    }
    static func tonightNoPlan(_ l: Locale) -> LocalizedStringResource { r("live_tonight_no_plan", "No dinner plan yet", l) }
    static func tonightEating(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_tonight_eating", "\(n) for dinner", l) }
    static func tonightLate(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_tonight_late", "\(n) of them late", l) }
    static func tonightWaiting(_ n: Int, _ l: Locale) -> LocalizedStringResource { r("live_tonight_waiting", "\(n) haven't answered", l) }
    static func tonightNobody(_ l: Locale) -> LocalizedStringResource { r("live_tonight_nobody", "Nobody's answered yet", l) }
    static func tonightNobodyHome(_ l: Locale) -> LocalizedStringResource { r("live_tonight_nobody_home", "Nobody's home for dinner", l) }
    static func tonightA11y(_ summary: String, _ l: Locale) -> LocalizedStringResource {
        r("live_tonight_a11y", "Tonight: \(summary)", l)
    }
}
