// Meal prep, the pantry, prep sessions and recipe covers (2.1.0).
import Foundation

extension L10n {
    private static func m(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// g
    public static var mealprepUnitG: LocalizedStringResource {
        m("mealprep_unit_g", "g")
    }

    /// kg
    public static var mealprepUnitKg: LocalizedStringResource {
        m("mealprep_unit_kg", "kg")
    }

    /// ml
    public static var mealprepUnitMl: LocalizedStringResource {
        m("mealprep_unit_ml", "ml")
    }

    /// l
    public static var mealprepUnitL: LocalizedStringResource {
        m("mealprep_unit_l", "l")
    }

    /// tsp
    public static var mealprepUnitTsp: LocalizedStringResource {
        m("mealprep_unit_tsp", "tsp")
    }

    /// tbsp
    public static var mealprepUnitTbsp: LocalizedStringResource {
        m("mealprep_unit_tbsp", "tbsp")
    }

    /// cup
    public static var mealprepUnitCup: LocalizedStringResource {
        m("mealprep_unit_cup", "cup")
    }

    /// clove
    public static var mealprepUnitClove: LocalizedStringResource {
        m("mealprep_unit_clove", "clove")
    }

    /// can
    public static var mealprepUnitCan: LocalizedStringResource {
        m("mealprep_unit_can", "can")
    }

    /// pack
    public static var mealprepUnitPack: LocalizedStringResource {
        m("mealprep_unit_pack", "pack")
    }

    /// bunch
    public static var mealprepUnitBunch: LocalizedStringResource {
        m("mealprep_unit_bunch", "bunch")
    }

    /// slice
    public static var mealprepUnitSlice: LocalizedStringResource {
        m("mealprep_unit_slice", "slice")
    }

    /// pinch
    public static var mealprepUnitPinch: LocalizedStringResource {
        m("mealprep_unit_pinch", "pinch")
    }

    /// pcs
    public static var mealprepUnitPc: LocalizedStringResource {
        m("mealprep_unit_pc", "pcs")
    }

    /// N min
    public static func mealprepMinutes(_ a0: Int) -> LocalizedStringResource {
        m("mealprep_minutes", "\(a0) min")
    }

    /// N h
    public static func mealprepHours(_ a0: Int) -> LocalizedStringResource {
        m("mealprep_hours", "\(a0) h")
    }

    /// N h M min
    public static func mealprepHoursMinutes(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        m("mealprep_hours_minutes", "\(a0) h \(a1) min")
    }

    /// Fruit and veg
    public static var mealprepAisleProduce: LocalizedStringResource {
        m("mealprep_aisle_produce", "Fruit and veg")
    }

    /// Meat
    public static var mealprepAisleMeat: LocalizedStringResource {
        m("mealprep_aisle_meat", "Meat")
    }

    /// Fish
    public static var mealprepAisleFish: LocalizedStringResource {
        m("mealprep_aisle_fish", "Fish")
    }

    /// Dairy and eggs
    public static var mealprepAisleDairy: LocalizedStringResource {
        m("mealprep_aisle_dairy", "Dairy and eggs")
    }

    /// Bread and bakery
    public static var mealprepAisleBakery: LocalizedStringResource {
        m("mealprep_aisle_bakery", "Bread and bakery")
    }

    /// Pantry
    public static var mealprepAislePantry: LocalizedStringResource {
        m("mealprep_aisle_pantry", "Pantry")
    }

    /// Spices
    public static var mealprepAisleSpices: LocalizedStringResource {
        m("mealprep_aisle_spices", "Spices")
    }

    /// Frozen
    public static var mealprepAisleFrozen: LocalizedStringResource {
        m("mealprep_aisle_frozen", "Frozen")
    }

    /// Other
    public static var mealprepAisleOther: LocalizedStringResource {
        m("mealprep_aisle_other", "Other")
    }

    /// Set by you
    public static var mealprepServingsSourceYours: LocalizedStringResource {
        m("mealprep_servings_source_yours", "Set by you")
    }

    /// From Home for dinner?
    public static var mealprepServingsSourceHome: LocalizedStringResource {
        m("mealprep_servings_source_home", "From Home for dinner?")
    }

    /// From the recipe
    public static var mealprepServingsSourceRecipe: LocalizedStringResource {
        m("mealprep_servings_source_recipe", "From the recipe")
    }

    /// This week's list
    public static var mealprepListButton: LocalizedStringResource {
        m("mealprep_list_button", "This week's list")
    }

    /// What the dinners need, by aisle
    public static var mealprepListHint: LocalizedStringResource {
        m("mealprep_list_hint", "What the dinners need, by aisle")
    }

    /// Plan a dinner and it shows up here
    public static var mealprepListHintEmpty: LocalizedStringResource {
        m("mealprep_list_hint_empty", "Plan a dinner and it shows up here")
    }

    /// This week's list
    public static var mealprepListTitle: LocalizedStringResource {
        m("mealprep_list_title", "This week's list")
    }

    /// N servings
    public static func mealprepServingsLabel(_ a0: Int) -> LocalizedStringResource {
        m("mealprep_servings_label", "\(a0) servings")
    }

    /// Servings not set
    public static var mealprepServingsUnset: LocalizedStringResource {
        m("mealprep_servings_unset", "Servings not set")
    }

    /// Change how many this dinner cooks for
    public static var mealprepServingsHint: LocalizedStringResource {
        m("mealprep_servings_hint", "Change how many this dinner cooks for")
    }

    /// How many for dinner?
    public static var mealprepServingsTitle: LocalizedStringResource {
        m("mealprep_servings_title", "How many for dinner?")
    }

    /// Back to automatic
    public static var mealprepServingsAutomatic: LocalizedStringResource {
        m("mealprep_servings_automatic", "Back to automatic")
    }

    /// Could not load the list
    public static var mealprepLoadFailedTitle: LocalizedStringResource {
        m("mealprep_load_failed_title", "Could not load the list")
    }

    /// Check your connection and try again
    public static var mealprepLoadFailedMessage: LocalizedStringResource {
        m("mealprep_load_failed_message", "Check your connection and try again")
    }

    /// Nothing planned yet
    public static var mealprepEmptyTitle: LocalizedStringResource {
        m("mealprep_empty_title", "Nothing planned yet")
    }

    /// Plan dinners from a recipe and the ingredients add up here
    public static var mealprepEmptyMessage: LocalizedStringResource {
        m("mealprep_empty_message", "Plan dinners from a recipe and the ingredients add up here")
    }

    /// To buy: N
    public static func mealprepToBuy(_ a0: Int) -> LocalizedStringResource {
        m("mealprep_to_buy", "To buy: \(a0)")
    }

    /// Add what's missing to shopping
    public static var mealprepAddMissing: LocalizedStringResource {
        m("mealprep_add_missing", "Add what's missing to shopping")
    }

    /// You have it all
    public static var mealprepNothingToBuy: LocalizedStringResource {
        m("mealprep_nothing_to_buy", "You have it all")
    }

    /// Nothing new to add
    public static var mealprepAddedNothing: LocalizedStringResource {
        m("mealprep_added_nothing", "Nothing new to add")
    }

    /// Added N. M already on the list, K at home.
    public static func mealprepAddedStamp(_ a0: Int, _ a1: Int, _ a2: Int) -> LocalizedStringResource {
        m("mealprep_added_stamp", "Added \(a0). \(a1) already on the list, \(a2) at home.")
    }

    /// On the shopping list
    public static var mealprepRowOnList: LocalizedStringResource {
        m("mealprep_row_on_list", "On the shopping list")
    }

    /// We have it at home
    public static var mealprepRowAtHome: LocalizedStringResource {
        m("mealprep_row_at_home", "We have it at home")
    }

    /// At home: N
    public static func mealprepRowAtHomeAmount(_ a0: String) -> LocalizedStringResource {
        m("mealprep_row_at_home_amount", "At home: \(a0)")
    }

    /// At home N, still need M
    public static func mealprepRowPartial(_ a0: String, _ a1: String) -> LocalizedStringResource {
        m("mealprep_row_partial", "At home \(a0), still need \(a1)")
    }

    /// Shows which dinners need it
    public static var mealprepRowExpandHint: LocalizedStringResource {
        m("mealprep_row_expand_hint", "Shows which dinners need it")
    }

    /// Hides the dinners
    public static var mealprepRowCollapseHint: LocalizedStringResource {
        m("mealprep_row_collapse_hint", "Hides the dinners")
    }

    /// We have this at home
    public static var mealprepHaveIt: LocalizedStringResource {
        m("mealprep_have_it", "We have this at home")
    }

    /// Not counted
    public static var mealprepUnparsedTitle: LocalizedStringResource {
        m("mealprep_unparsed_title", "Not counted")
    }

    /// These lines have no clear amount, so they are not in the totals
    public static var mealprepUnparsedNote: LocalizedStringResource {
        m("mealprep_unparsed_note", "These lines have no clear amount, so they are not in the totals")
    }

    /// N, M
    public static func mealprepUnparsedFrom(_ a0: String, _ a1: String) -> LocalizedStringResource {
        m("mealprep_unparsed_from", "\(a0), \(a1)")
    }

    /// What's cooking
    public static var mealprepCookingTitle: LocalizedStringResource {
        m("mealprep_cooking_title", "What's cooking")
    }

    /// We have at home
    public static var pantryTitle: LocalizedStringResource {
        m("pantry_title", "We have at home")
    }

    /// So the list skips what is already in
    public static var pantryShortcutHint: LocalizedStringResource {
        m("pantry_shortcut_hint", "So the list skips what is already in")
    }

    /// What do we have?
    public static var pantryNameField: LocalizedStringResource {
        m("pantry_name_field", "What do we have?")
    }

    /// Amount (optional)
    public static var pantryAmountField: LocalizedStringResource {
        m("pantry_amount_field", "Amount (optional)")
    }

    /// Unit
    public static var pantryUnitField: LocalizedStringResource {
        m("pantry_unit_field", "Unit")
    }

    /// No amount means we have some, enough for any recipe
    public static var pantryHint: LocalizedStringResource {
        m("pantry_hint", "No amount means we have some, enough for any recipe")
    }

    /// Some
    public static var pantrySome: LocalizedStringResource {
        m("pantry_some", "Some")
    }

    /// The cupboard is not written down
    public static var pantryEmptyTitle: LocalizedStringResource {
        m("pantry_empty_title", "The cupboard is not written down")
    }

    /// Add what you keep at home and the list will skip it
    public static var pantryEmptyMessage: LocalizedStringResource {
        m("pantry_empty_message", "Add what you keep at home and the list will skip it")
    }

    /// Clear everything
    public static var pantryClear: LocalizedStringResource {
        m("pantry_clear", "Clear everything")
    }

    /// Clear the pantry?
    public static var pantryClearTitle: LocalizedStringResource {
        m("pantry_clear_title", "Clear the pantry?")
    }

    /// The list will count everything again
    public static var pantryClearMessage: LocalizedStringResource {
        m("pantry_clear_message", "The list will count everything again")
    }

    /// Clear
    public static var pantryClearConfirm: LocalizedStringResource {
        m("pantry_clear_confirm", "Clear")
    }

    /// Prep sessions
    public static var prepSessionsTitle: LocalizedStringResource {
        m("prep_sessions_title", "Prep sessions")
    }

    /// Cook ahead, several dishes in one go
    public static var prepSessionsShortcutHint: LocalizedStringResource {
        m("prep_sessions_shortcut_hint", "Cook ahead, several dishes in one go")
    }

    /// No prep sessions yet
    public static var prepSessionsEmptyTitle: LocalizedStringResource {
        m("prep_sessions_empty_title", "No prep sessions yet")
    }

    /// Pick a few recipes and cook them in one go
    public static var prepSessionsEmptyMessage: LocalizedStringResource {
        m("prep_sessions_empty_message", "Pick a few recipes and cook them in one go")
    }

    /// New prep session
    public static var prepSessionNew: LocalizedStringResource {
        m("prep_session_new", "New prep session")
    }

    /// Name (optional)
    public static var prepSessionTitleField: LocalizedStringResource {
        m("prep_session_title_field", "Name (optional)")
    }

    /// Pick recipes (up to N)
    public static func prepSessionPick(_ a0: Int) -> LocalizedStringResource {
        m("prep_session_pick", "Pick recipes (up to \(a0))")
    }

    /// On this week's plan
    public static var prepSessionThisWeek: LocalizedStringResource {
        m("prep_session_this_week", "On this week's plan")
    }

    /// Plan it for a day
    public static var prepSessionPlanDay: LocalizedStringResource {
        m("prep_session_plan_day", "Plan it for a day")
    }

    /// Day
    public static var prepSessionDay: LocalizedStringResource {
        m("prep_session_day", "Day")
    }

    /// Save session
    public static var prepSessionSave: LocalizedStringResource {
        m("prep_session_save", "Save session")
    }

    /// A recipe in this session was deleted
    public static var prepSessionGoneNote: LocalizedStringResource {
        m("prep_session_gone_note", "A recipe in this session was deleted")
    }

    /// Start prepping
    public static var prepStart: LocalizedStringResource {
        m("prep_start", "Start prepping")
    }

    /// Done in N
    public static func prepTimelineTotal(_ a0: String) -> LocalizedStringResource {
        m("prep_timeline_total", "Done in \(a0)")
    }

    /// Hands busy N
    public static func prepTimelineActive(_ a0: String) -> LocalizedStringResource {
        m("prep_timeline_active", "Hands busy \(a0)")
    }

    /// Pale bars cook or rest on their own
    public static var prepTimelineLegend: LocalizedStringResource {
        m("prep_timeline_legend", "Pale bars cook or rest on their own")
    }

    /// N: M
    public static func prepPortionLabel(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        m("prep_portion_label", "\(a0): \(a1)")
    }

    /// Step N of M
    public static func prepCookProgress(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        m("prep_cook_progress", "Step \(a0) of \(a1)")
    }

    /// This one cooks or rests on its own
    public static var prepCookPassive: LocalizedStringResource {
        m("prep_cook_passive", "This one cooks or rests on its own")
    }

    /// Start timer, N
    public static func prepCookStartTimer(_ a0: String) -> LocalizedStringResource {
        m("prep_cook_start_timer", "Start timer, \(a0)")
    }

    /// Finish
    public static var prepCookFinish: LocalizedStringResource {
        m("prep_cook_finish", "Finish")
    }

    /// All prepped!
    public static var prepCookDone: LocalizedStringResource {
        m("prep_cook_done", "All prepped!")
    }

    /// Take photo
    public static var recipeCoverTakePhoto: LocalizedStringResource {
        m("recipe_cover_take_photo", "Take photo")
    }

    /// Choose photo
    public static var recipeCoverChoosePhoto: LocalizedStringResource {
        m("recipe_cover_choose_photo", "Choose photo")
    }

    /// Choose icon
    public static var recipeCoverChooseIcon: LocalizedStringResource {
        m("recipe_cover_choose_icon", "Choose icon")
    }

    /// Back to automatic
    public static var recipeCoverAutomatic: LocalizedStringResource {
        m("recipe_cover_automatic", "Back to automatic")
    }

    /// Change cover
    public static var recipeCoverChange: LocalizedStringResource {
        m("recipe_cover_change", "Change cover")
    }

    /// That photo could not be read
    public static var recipeCoverUnreadable: LocalizedStringResource {
        m("recipe_cover_unreadable", "That photo could not be read")
    }

    /// Edit recipe
    public static var recipeEditAction: LocalizedStringResource {
        m("recipe_edit_action", "Edit recipe")
    }

    /// Edit recipe
    public static var recipeEditTitle: LocalizedStringResource {
        m("recipe_edit_title", "Edit recipe")
    }

    /// Amount, unit and name are what the week's list adds up
    public static var recipeComposeReadFooter: LocalizedStringResource {
        m("recipe_compose_read_footer", "Amount, unit and name are what the week's list adds up")
    }

    /// No clear amount, not counted in the week's list
    public static var recipeComposeUnread: LocalizedStringResource {
        m("recipe_compose_unread", "No clear amount, not counted in the week's list")
    }

    /// Photo:
    public static var recipePhotoCreditPrefix: LocalizedStringResource {
        m("recipe_photo_credit_prefix", "Photo:")
    }

    /// cropped
    public static var recipePhotoCreditCropped: LocalizedStringResource {
        m("recipe_photo_credit_cropped", "cropped")
    }

    /// Opens the photo's page or its licence
    public static var recipePhotoCreditHint: LocalizedStringResource {
        m("recipe_photo_credit_hint", "Opens the photo's page or its licence")
    }

    /// Recipe photos
    public static var recipePhotosTitle: LocalizedStringResource {
        m("recipe_photos_title", "Recipe photos")
    }

    /// Sample recipe photos from Wikimedia Commons, under their authors' licences
    public static var recipePhotosFooter: LocalizedStringResource {
        m("recipe_photos_footer", "Sample recipe photos from Wikimedia Commons, under their authors' licences")
    }
}
