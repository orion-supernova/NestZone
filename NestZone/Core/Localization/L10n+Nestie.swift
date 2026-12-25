// Nestie on Today and in the room (2.3.0).
import Foundation

extension L10n {
    private static func n(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// Say hello
    public static var nestieSayHello: LocalizedStringResource {
        n("nestie_say_hello", "Say hello")
    }

    /// Light
    public static var nestieLight: LocalizedStringResource {
        n("nestie_light", "Light")
    }

    /// Feed
    public static var nestieFeed: LocalizedStringResource {
        n("nestie_feed", "Feed")
    }

    /// Play
    public static var nestiePlay: LocalizedStringResource {
        n("nestie_play", "Play")
    }

    /// Stroke
    public static var nestieStroke: LocalizedStringResource {
        n("nestie_stroke", "Stroke")
    }

    /// Warm
    public static var nestieWarm: LocalizedStringResource {
        n("nestie_warm", "Warm")
    }

    /// Sing
    public static var nestieSing: LocalizedStringResource {
        n("nestie_sing", "Sing")
    }

    /// Hold to pour
    public static var nestieHoldPour: LocalizedStringResource {
        n("nestie_hold_pour", "Hold to pour")
    }

    /// Hold to fill the bowl
    public static var nestieHoldFill: LocalizedStringResource {
        n("nestie_hold_fill", "Hold to fill the bowl")
    }

    /// Hold to warm it
    public static var nestieHoldWarm: LocalizedStringResource {
        n("nestie_hold_warm", "Hold to warm it")
    }

    /// Just water it
    public static var nestieJustWater: LocalizedStringResource {
        n("nestie_just_water", "Just water it")
    }

    /// Just feed it
    public static var nestieJustFeed: LocalizedStringResource {
        n("nestie_just_feed", "Just feed it")
    }

    /// Just warm it
    public static var nestieJustWarm: LocalizedStringResource {
        n("nestie_just_warm", "Just warm it")
    }

    /// Drag the sun
    public static var nestieDragSun: LocalizedStringResource {
        n("nestie_drag_sun", "Drag the sun")
    }

    /// A little more next time
    public static var nestiePourLittle: LocalizedStringResource {
        n("nestie_pour_little", "A little more next time")
    }

    /// Just right
    public static var nestiePourRight: LocalizedStringResource {
        n("nestie_pour_right", "Just right")
    }

    /// A bit soggy, but happy
    public static var nestiePourSoggy: LocalizedStringResource {
        n("nestie_pour_soggy", "A bit soggy, but happy")
    }

    /// That's a big bowl
    public static var nestiePourBigBowl: LocalizedStringResource {
        n("nestie_pour_big_bowl", "That's a big bowl")
    }

    /// Cosy enough
    public static var nestiePourCosy: LocalizedStringResource {
        n("nestie_pour_cosy", "Cosy enough")
    }

    /// Big
    public static var nestieSizeBig: LocalizedStringResource {
        n("nestie_size_big", "Big")
    }

    /// Small
    public static var nestieSizeSmall: LocalizedStringResource {
        n("nestie_size_small", "Small")
    }

    /// Off
    public static var nestieSizeOff: LocalizedStringResource {
        n("nestie_size_off", "Off")
    }

    /// Nestie on Today
    public static var nestieSettingTitle: LocalizedStringResource {
        n("nestie_setting_title", "Nestie on Today")
    }

    /// Only on this phone. It keeps growing with the house either way.
    public static var nestieSettingFooter: LocalizedStringResource {
        n("nestie_setting_footer", "Only on this phone. It keeps growing with the house either way.")
    }

    /// Visit
    public static var nestieVisit: LocalizedStringResource {
        n("nestie_visit", "Visit")
    }

    /// Decorate, Album and the jar are in here now.
    public static var nestieMovedHint: LocalizedStringResource {
        n("nestie_moved_hint", "Decorate, Album and the jar are in here now.")
    }

    /// Something wants to grow here
    public static var nestieWantsToGrow: LocalizedStringResource {
        n("nestie_wants_to_grow", "Something wants to grow here")
    }

    /// Pick a seed or an egg and raise it together.
    public static var nestieInviteBody: LocalizedStringResource {
        n("nestie_invite_body", "Pick a seed or an egg and raise it together.")
    }

    /// Pick a seed or an egg. It grows as you look after your home.
    public static var nestieInviteBodyAlone: LocalizedStringResource {
        n("nestie_invite_body_alone", "Pick a seed or an egg. It grows as you look after your home.")
    }

    /// Pick one
    public static var nestiePickOne: LocalizedStringResource {
        n("nestie_pick_one", "Pick one")
    }

    /// Not now
    public static var nestieNotNow: LocalizedStringResource {
        n("nestie_not_now", "Not now")
    }

    /// So content
    public static var nestieSoContent: LocalizedStringResource {
        n("nestie_so_content", "So content")
    }

    /// The soil is getting dry
    public static var nestieSoilDry: LocalizedStringResource {
        n("nestie_soil_dry", "The soil is getting dry")
    }

    /// Someone's hungry
    public static var nestieHungry: LocalizedStringResource {
        n("nestie_hungry", "Someone's hungry")
    }

    /// Having a nap. Say hello to wake it.
    public static var nestieNapping: LocalizedStringResource {
        n("nestie_napping", "Having a nap. Say hello to wake it.")
    }

    /// Raised by the house
    public static var nestieRaisedByHouse: LocalizedStringResource {
        n("nestie_raised_by_house", "Raised by the house")
    }

    /// Raised by you
    public static var nestieRaisedByYou: LocalizedStringResource {
        n("nestie_raised_by_you", "Raised by you")
    }

    /// Give it a name
    public static var nestieGiveName: LocalizedStringResource {
        n("nestie_give_name", "Give it a name")
    }

    /// Change the name
    public static var nestieRename: LocalizedStringResource {
        n("nestie_rename", "Change the name")
    }

    /// Name
    public static var nestieNamePlaceholder: LocalizedStringResource {
        n("nestie_name_placeholder", "Name")
    }

    /// Save
    public static var nestieNameSave: LocalizedStringResource {
        n("nestie_name_save", "Save")
    }

    /// Cancel
    public static var nestieNameCancel: LocalizedStringResource {
        n("nestie_name_cancel", "Cancel")
    }

    /// Close
    public static var nestieClose: LocalizedStringResource {
        n("nestie_close", "Close")
    }

    /// Back to the top
    public static var nestieBackToTop: LocalizedStringResource {
        n("nestie_back_to_top", "Back to the top")
    }

    /// Waiting for today's care
    public static var nestieWaitingCare: LocalizedStringResource {
        n("nestie_waiting_care", "Waiting for today's care")
    }

    /// %@ did some shopping
    public static func nestieMomentShop(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_shop", "\(a0) did some shopping")
    }

    /// %@ finished a chore
    public static func nestieMomentChore(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_chore", "\(a0) finished a chore")
    }

    /// %@ fixed something
    public static func nestieMomentFix(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_fix", "\(a0) fixed something")
    }

    /// %@ stopped by to say hello
    public static func nestieMomentCare(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_care", "\(a0) stopped by to say hello")
    }

    /// Dinner is planned
    public static func nestieMomentDinnerBy(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_dinner_by", "\(a0) planned dinner")
    }

    public static func nestieMomentEventBy(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_event_by", "\(a0) made a plan")
    }

    public static func nestieMomentMovieBy(_ a0: String) -> LocalizedStringResource {
        n("nestie_moment_movie_by", "\(a0) set up movie night")
    }

    public static var nestieMomentDinner: LocalizedStringResource {
        n("nestie_moment_dinner", "Dinner is planned")
    }

    /// Something is on the calendar
    public static var nestieMomentEvent: LocalizedStringResource {
        n("nestie_moment_event", "Something is on the calendar")
    }

    /// Movie night happened
    public static var nestieMomentMovie: LocalizedStringResource {
        n("nestie_moment_movie", "Movie night happened")
    }

    /// While you were out: one thing done
    public static var nestieWhileOutOne: LocalizedStringResource {
        n("nestie_while_out_one", "While you were out: one thing done")
    }

    /// While you were out: %lld things done
    public static func nestieWhileOut(_ a0: Int) -> LocalizedStringResource {
        n("nestie_while_out", "While you were out: \(a0) things done")
    }

    /// %@ finished %lld things
    public static func nestieMomentThings(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        n("nestie_moment_things", "\(a0) finished \(a1) things")
    }

    /// Leave it as %@
    public static func nestieLeaveAs(_ a0: String) -> LocalizedStringResource {
        n("nestie_leave_as", "Leave it as \(a0)")
    }
}
