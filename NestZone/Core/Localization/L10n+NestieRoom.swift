import Foundation

/// The words of Nestie's room and of playing with it on Today.
extension L10n {
    private static func r2(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    public static var nestieStopGreen: LocalizedStringResource { r2("nestie_stop_green", "Stop in the green") }
    public static var nestieDinnerTime: LocalizedStringResource { r2("nestie_dinner_time", "Dinner time") }
    public static var nestieWarmMilk: LocalizedStringResource { r2("nestie_warm_milk", "Warm milk") }
    public static var nestieKeepWarm: LocalizedStringResource { r2("nestie_keep_warm", "Keep it warm") }
    public static var nestieLetGo: LocalizedStringResource { r2("nestie_let_go", "Let go to stop") }
    public static var nestieMoveSun: LocalizedStringResource { r2("nestie_move_sun", "Drag the sun to the yellow spot") }
    public static var nestieFeelsRight: LocalizedStringResource { r2("nestie_feels_right", "This feels right") }
    public static var nestiePerfectLight: LocalizedStringResource { r2("nestie_perfect_light", "Perfect light") }
    public static var nestieCosyEnough: LocalizedStringResource { r2("nestie_cosy_enough", "Cosy enough") }
    public static var nestieStrokeTitle: LocalizedStringResource { r2("nestie_stroke_title", "Stroke back and forth") }
    public static var nestieTapToStroke: LocalizedStringResource { r2("nestie_tap_to_stroke", "Or tap to stroke") }
    public static var nestieCatchThree: LocalizedStringResource { r2("nestie_catch_three", "Catch it three times") }
    public static var nestieSingThree: LocalizedStringResource { r2("nestie_sing_three", "Tap the note three times") }
    public static var nestieJustLight: LocalizedStringResource { r2("nestie_just_light", "Or just give it light") }
    public static var nestieJustPlay: LocalizedStringResource { r2("nestie_just_play", "Or just play") }
    public static var nestieJustSing: LocalizedStringResource { r2("nestie_just_sing", "Or just sing to it") }
    public static var nestieWhatAGame: LocalizedStringResource { r2("nestie_what_a_game", "What a game") }
    public static var nestieLovedSong: LocalizedStringResource { r2("nestie_loved_song", "It loved that song") }
    public static var nestieGrowingUp: LocalizedStringResource { r2("nestie_growing_up", "Growing up") }
    public static var nestieMakeCosy: LocalizedStringResource { r2("nestie_make_cosy", "Make it cosy") }
    public static var nestieYourGarden: LocalizedStringResource { r2("nestie_your_garden", "Your garden") }
    public static var nestieGardenEmpty: LocalizedStringResource { r2("nestie_garden_empty", "The ones you raise will stand here.") }
    public static var nestieWholeShop: LocalizedStringResource { r2("nestie_whole_shop", "See the whole shop") }
    public static var nestieLovely: LocalizedStringResource { r2("nestie_lovely", "Lovely") }
    public static var nestieHelloVisitor: LocalizedStringResource { r2("nestie_hello_visitor", "Hello, little visitor") }

    public static func nestieGrewNew(_ name: String) -> LocalizedStringResource { r2("nestie_grew_new", "\(name) grew!") }
    public static func nestieRaisedCount(_ count: Int) -> LocalizedStringResource { r2("nestie_raised_count", "\(count) raised") }
}
