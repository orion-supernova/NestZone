// Typed accessors for `Resources/Localizable.xcstrings`.
//
// Originally produced by migrating the old `en.json` / `tr.json` locale files
// into a String Catalog; the catalog is the source of truth now, so add new
// strings by adding a case here and the matching entry in Xcode's String
// Catalog editor.
//
// Every string resolves against `L10n.locale`, which is what makes the in-app
// language picker work without relying on SwiftUI's environment reaching each
// call site.

import Foundation
import Synchronization

public enum L10n {
    private static let storedLocale = Mutex<Locale>(.autoupdatingCurrent)

    /// Language the app renders in. Owned by `AppFeature`, which mirrors it
    /// from persisted settings and re-identifies the root view when it changes.
    ///
    /// Lock-protected rather than `@MainActor`-isolated: reducers build alert
    /// and error copy off the main actor, and a main-actor-only accessor would
    /// put an `await` in front of every string in the app.
    public static var locale: Locale {
        get { storedLocale.withLock { $0 } }
        set { storedLocale.withLock { $0 = newValue } }
    }

    private static func r(
        _ key: StaticString,
        _ value: String.LocalizationValue
    ) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    // MARK: - Names

    /// The app's name. The one place it is written: every sentence that says it
    /// takes it from here, so a rename is a change to this key and nothing else.
    public static var appName: LocalizedStringResource {
        r("app_name", "NestZone")
    }

    /// What the subscription is called on its own ("Plus").
    public static var proName: LocalizedStringResource {
        r("pro_name", "Plus")
    }

    /// The word in the Plus tag. Plain "PLUS" in every language.
    public static var plusTag: LocalizedStringResource {
        r("plus_tag", "PLUS")
    }

    /// What the subscription is called with the app's name in front.
    public static var proFullName: LocalizedStringResource {
        r("pro_full_name", "\(appNameText) Plus")
    }

    /// The name as plain text, for a sentence that holds it as an argument.
    private static var appNameText: String { String(localized: appName) }

    // MARK: - Account and members

    /// Delete account
    public static var settingsDeleteAccountButton: LocalizedStringResource {
        r("settings_delete_account_button", "Delete account")
    }

    /// That's a different Apple ID from the one you signed in with. Nothing was deleted. Try ...
    public static var settingsDeleteAccountWrongApple: LocalizedStringResource {
        r("settings_delete_account_wrong_apple", "That's a different Apple ID from the one you signed in with. Nothing was deleted. Try again with the same one.")
    }

    /// Delete your account?
    public static var settingsDeleteAccountTitle: LocalizedStringResource {
        r("settings_delete_account_title", "Delete your account?")
    }

    /// What goes, and what stays.
    public static var settingsDeleteAccountMessage: LocalizedStringResource {
        r(
            "settings_delete_account_message",
            "Your profile and your place in every house are deleted for good. A house you're the last member of is deleted with everything in it. Things you wrote for the house stay for the others. Apple will ask you to confirm next."
        )
    }

    /// Continue with Apple
    public static var settingsDeleteAccountConfirm: LocalizedStringResource {
        r("settings_delete_account_confirm", "Continue with Apple")
    }

    /// Remove %@?
    public static func settingsRemoveMemberTitle(_ a0: String) -> LocalizedStringResource {
        r("settings_remove_member_title", "Remove \(a0)?")
    }

    /// Remove from house
    public static var settingsRemoveMemberButton: LocalizedStringResource {
        r("settings_remove_member_button", "Remove from house")
    }

    /// %@ will lose access to this house. What they wrote for the house stays.
    public static func settingsRemoveMemberMessage(_ a0: String) -> LocalizedStringResource {
        r("settings_remove_member_message", "\(a0) will lose access to this house. What they wrote for the house stays.")
    }

    /// Options for %@
    public static func settingsMemberOptions(_ a0: String) -> LocalizedStringResource {
        r("settings_member_options", "Options for \(a0)")
    }

    /// Privacy Policy
    public static var settingsPrivacyPolicy: LocalizedStringResource {
        r("settings_privacy_policy", "Privacy Policy")
    }

    /// Terms of Use
    public static var settingsTermsOfUse: LocalizedStringResource {
        r("settings_terms_of_use", "Terms of Use")
    }

    /// Settings
    public static var settingsScreenTitle: LocalizedStringResource {
        r("settings_screen_title", "Settings")
    }

    /// Welcome back!
    public static var settingsProfileWelcomeBack: LocalizedStringResource {
        r("settings_profile_welcome_back", "Welcome back!")
    }

    /// Customize your experience
    public static var settingsProfileCustomizeExperience: LocalizedStringResource {
        r("settings_profile_customize_experience", "Customize your experience")
    }

    /// Home Management
    public static var settingsHomeManagementTitle: LocalizedStringResource {
        r("settings_home_management_title", "Home Management")
    }

    /// Current Home
    public static var settingsCurrentHomeTitle: LocalizedStringResource {
        r("settings_current_home_title", "Current Home")
    }

    /// Invite Code
    public static var settingsInviteCodeTitle: LocalizedStringResource {
        r("settings_invite_code_title", "Invite Code")
    }

    /// Copy
    public static var settingsInviteCodeCopyButton: LocalizedStringResource {
        r("settings_invite_code_copy_button", "Copy")
    }

    /// Share this code with household members so they can join your home
    public static var settingsInviteCodeHelpText: LocalizedStringResource {
        r("settings_invite_code_help_text", "Share this code with household members so they can join your home")
    }

    /// Appearance
    public static var settingsAppearanceTitle: LocalizedStringResource {
        r("settings_appearance_title", "Appearance")
    }

    /// Theme
    public static var settingsThemeTitle: LocalizedStringResource {
        r("settings_theme_title", "Theme")
    }

    /// Language
    public static var settingsLanguageTitle: LocalizedStringResource {
        r("settings_language_title", "Language")
    }

    /// Choose Theme
    public static var settingsThemeChooseTitle: LocalizedStringResource {
        r("settings_theme_choose_title", "Choose Theme")
    }

    /// Choose Language
    public static var settingsLanguageChooseTitle: LocalizedStringResource {
        r("settings_language_choose_title", "Choose Language")
    }

    /// Account
    public static var settingsAccountTitle: LocalizedStringResource {
        r("settings_account_title", "Account")
    }

    /// Profile
    public static var settingsProfileTitle: LocalizedStringResource {
        r("settings_profile_title", "Profile")
    }

    /// Notifications
    public static var settingsNotificationsTitle: LocalizedStringResource {
        r("settings_notifications_title", "Notifications")
    }

    /// General
    public static var settingsGeneralTitle: LocalizedStringResource {
        r("settings_general_title", "General")
    }

    /// Help
    public static var settingsHelpTitle: LocalizedStringResource {
        r("settings_help_title", "Help")
    }

    /// About
    public static var settingsAboutTitle: LocalizedStringResource {
        r("settings_about_title", "About")
    }

    /// Logout
    public static var settingsLogoutButtonTitle: LocalizedStringResource {
        r("settings_logout_button_title", "Logout")
    }

    /// Done
    public static var commonDone: LocalizedStringResource {
        r("common_done", "Done")
    }

    /// Error
    public static var commonErrorTitle: LocalizedStringResource {
        r("common_error_title", "Error")
    }

    /// OK
    public static var commonOkButton: LocalizedStringResource {
        r("common_ok_button", "OK")
    }

    /// Cancel
    public static var commonCancel: LocalizedStringResource {
        r("common_cancel", "Cancel")
    }

    /// Add
    public static var commonAdd: LocalizedStringResource {
        r("common_add", "Add")
    }

    /// Delete
    public static var commonDelete: LocalizedStringResource {
        r("common_delete", "Delete")
    }

    /// Undo
    public static var commonUndo: LocalizedStringResource {
        r("common_undo", "Undo")
    }

    /// Deleted “%@”
    public static func shoppingItemDeleted(_ a0: String) -> LocalizedStringResource {
        r("shopping_item_deleted", "Deleted “\(a0)”")
    }

    /// Going shopping
    public static var shoppingTripStart: LocalizedStringResource {
        r("shopping_trip_start", "Going shopping")
    }

    /// Done shopping
    public static var shoppingTripDone: LocalizedStringResource {
        r("shopping_trip_done", "Done shopping")
    }

    /// You're out shopping
    public static var shoppingTripMine: LocalizedStringResource {
        r("shopping_trip_mine", "You're out shopping")
    }

    /// Your Lock Screen follows the list
    public static var shoppingTripHint: LocalizedStringResource {
        r("shopping_trip_hint", "Your Lock Screen follows the list")
    }

    /// %@ is out shopping
    public static func shoppingTripOther(_ a0: String) -> LocalizedStringResource {
        r("shopping_trip_other", "\(a0) is out shopping")
    }

    /// Back
    public static var commonBack: LocalizedStringResource {
        r("common_back", "Back")
    }

    /// Close
    public static var commonClose: LocalizedStringResource {
        r("common_close", "Close")
    }

    /// Create
    public static var commonCreate: LocalizedStringResource {
        r("common_create", "Create")
    }

    /// Unknown User
    public static var userUnknown: LocalizedStringResource {
        r("user_unknown", "Unknown User")
    }

    /// Today
    public static var tabBarHome: LocalizedStringResource {
        r("tab_bar_home", "Today")
    }


    /// Tasks
    public static var tabBarTasks: LocalizedStringResource {
        r("tab_bar_tasks", "Tasks")
    }

    /// Shopping
    public static var tabBarShopping: LocalizedStringResource {
        r("tab_bar_shopping", "Shopping")
    }

    /// Calendar
    public static var tabBarCalendar: LocalizedStringResource {
        r("tab_bar_calendar", "Calendar")
    }

    /// Meals
    public static var tabBarRecipes: LocalizedStringResource {
        r("tab_bar_recipes", "Meals")
    }

    /// Movies
    public static var tabBarMovies: LocalizedStringResource {
        r("tab_bar_movies", "Movies")
    }

    /// Money
    public static var tabBarFinance: LocalizedStringResource {
        r("tab_bar_finance", "Money")
    }

    /// Problems
    public static var tabBarProblems: LocalizedStringResource {
        r("tab_bar_problems", "Problems")
    }

    /// Notes
    public static var tabBarNotes: LocalizedStringResource {
        r("tab_bar_notes", "Notes")
    }

    /// Messages
    public static var tabBarMessages: LocalizedStringResource {
        r("tab_bar_messages", "Messages")
    }

    /// Settings
    public static var tabBarSettings: LocalizedStringResource {
        r("tab_bar_settings", "Settings")
    }

    /// Loading...
    public static var tabBarLoading: LocalizedStringResource {
        r("tab_bar_loading", "Loading...")
    }




    /// Movie night
    public static var homeMinigamesWatchTitle: LocalizedStringResource {
        r("home_minigames_watch_title", "Movie night")
    }

    /// Can't decide what to watch tonight? Let's play a quick game to pick one!
    public static var homeMinigamesWatchDescription: LocalizedStringResource {
        r("home_minigames_watch_description", "Can't decide what to watch tonight? Let's play a quick game to pick one!")
    }


    /// Notes
    public static var homeStatsNotesTitle: LocalizedStringResource {
        r("home_stats_notes_title", "Notes")
    }

    /// Shopping
    public static var homeStatsShoppingTitle: LocalizedStringResource {
        r("home_stats_shopping_title", "Shopping")
    }

    /// To do
    ///
    /// Open tasks. Replaces two tiles that were both about tasks — "Issues", a
    /// high-priority count that read 0 in any household that never sets
    /// priority, and "Tasks Done", an all-time total that only grew. Named for
    /// the state rather than the noun, so it does not collide with the "Tasks"
    /// section directly below it.
    public static var homeStatsTodoTitle: LocalizedStringResource {
        r("home_stats_todo_title", "To do")
    }

    /// Unread
    public static var homeStatsMessagesTitle: LocalizedStringResource {
        r("home_stats_messages_title", "Unread")
    }

    // MARK: Contributions

    /// Who does what
    public static var contributionsSectionTitle: LocalizedStringResource {
        r("contributions_section_title", "Who's doing what")
    }

    /// Contributions
    public static var contributionsScreenTitle: LocalizedStringResource {
        r("contributions_screen_title", "Who's doing what")
    }

    /// Week
    public static var contributionsWindowWeek: LocalizedStringResource {
        r("contributions_window_week", "Week")
    }

    /// Month
    public static var contributionsWindowMonth: LocalizedStringResource {
        r("contributions_window_month", "Month")
    }

    /// All time
    public static var contributionsWindowAllTime: LocalizedStringResource {
        r("contributions_window_all_time", "All time")
    }

    /// tasks done
    public static var contributionsDonutCaption: LocalizedStringResource {
        r("contributions_donut_caption", "tasks done")
    }

    /// Leaderboard
    public static var contributionsLeaderboardTitle: LocalizedStringResource {
        r("contributions_leaderboard_title", "Leaderboard")
    }

    /// Daily activity
    public static var contributionsActivityTitle: LocalizedStringResource {
        r("contributions_activity_title", "Daily activity")
    }

    /// Tasks finished each day
    public static var contributionsActivitySubtitle: LocalizedStringResource {
        r("contributions_activity_subtitle", "Tasks finished each day")
    }

    /// Busiest day: %lld
    public static func contributionsActivityBusiestDay(_ a0: Int) -> LocalizedStringResource {
        r("contributions_activity_busiest_day", "Busiest day: \(a0)")
    }

    /// Task split
    public static var contributionsShareBarLabel: LocalizedStringResource {
        r("contributions_share_bar_label", "Task split")
    }

    /// You
    public static var contributionsYou: LocalizedStringResource {
        r("contributions_you", "You")
    }

    /// Unassigned
    public static var contributionsUnattributed: LocalizedStringResource {
        r("contributions_unattributed", "Unassigned")
    }

    /// %lld days
    public static func contributionsStreak(_ a0: Int) -> LocalizedStringResource {
        r("contributions_streak", "\(a0) days")
    }

    /// %lld done
    public static func contributionsDoneCount(_ a0: Int) -> LocalizedStringResource {
        r("contributions_done_count", "\(a0) done")
    }

    /// %lld open
    public static func contributionsOpenCount(_ a0: Int) -> LocalizedStringResource {
        r("contributions_open_count", "\(a0) open")
    }

    /// %lld overdue
    public static func contributionsOverdueCount(_ a0: Int) -> LocalizedStringResource {
        r("contributions_overdue_count", "\(a0) overdue")
    }

    /// Nothing done yet
    public static var contributionsEmptyTitle: LocalizedStringResource {
        r("contributions_empty_title", "Nothing done yet")
    }

    /// Tick a task off and this fills in.
    public static var contributionsEmptyMessage: LocalizedStringResource {
        r("contributions_empty_message", "Tick a task off and this fills in.")
    }

    /// Nicely balanced
    public static var contributionsBalanceEvenTitle: LocalizedStringResource {
        r("contributions_balance_even_title", "Nicely balanced")
    }

    /// Everyone is doing about their share. Keep it up.
    public static var contributionsBalanceEvenMessage: LocalizedStringResource {
        r(
            "contributions_balance_even_message",
            "Everyone is doing about their share. Keep it up."
        )
    }

    /// Slightly lopsided
    public static var contributionsBalanceTiltedTitle: LocalizedStringResource {
        r("contributions_balance_tilted_title", "Slightly lopsided")
    }

    /// The split is drifting. Assigning a few tasks would even it out.
    public static var contributionsBalanceTiltedMessage: LocalizedStringResource {
        r(
            "contributions_balance_tilted_message",
            "The split is drifting. Assigning a few tasks would even it out."
        )
    }

    /// Someone is carrying the house
    public static var contributionsBalanceLopsidedTitle: LocalizedStringResource {
        r("contributions_balance_lopsided_title", "Someone is carrying the house")
    }

    /// Almost all of the housework is falling to one person.
    public static var contributionsBalanceLopsidedMessage: LocalizedStringResource {
        r(
            "contributions_balance_lopsided_message",
            "Almost all of the housework is falling to one person."
        )
    }

    /// Notes
    public static var notesScreenTitle: LocalizedStringResource {
        r("notes_screen_title", "Notes")
    }

    /// No Notes Yet
    public static var notesEmptyStateTitle: LocalizedStringResource {
        r("notes_empty_state_title", "No Notes Yet")
    }

    /// Create your first family note and start sharing thoughts
    public static var notesEmptyStateSubtitle: LocalizedStringResource {
        r("notes_empty_state_subtitle", "Create your first family note\nand start sharing thoughts")
    }


    /// Management Hub 🏠
    public static var managementHeaderTitle: LocalizedStringResource {
        r("management_header_title", "Management Hub 🏠")
    }

    /// Manage everything in one place! ✨
    public static var managementHeaderSubtitle: LocalizedStringResource {
        r("management_header_subtitle", "Manage everything in one place! ✨")
    }

    /// Shopping
    public static var managementModuleShoppingTitle: LocalizedStringResource {
        r("management_module_shopping_title", "Shopping")
    }






    /// Problems
    public static var managementModuleMaintenanceTitle: LocalizedStringResource {
        r("management_module_maintenance_title", "Problems")
    }


    /// Money
    public static var managementModuleFinanceTitle: LocalizedStringResource {
        r("management_module_finance_title", "Money")
    }






    /// Calendar
    public static var managementModuleCalendarTitle: LocalizedStringResource {
        r("management_module_calendar_title", "Calendar")
    }


    /// Soon!
    public static var managementComingSoon: LocalizedStringResource {
        r("management_coming_soon", "Soon!")
    }

    /// Shopping Lists
    public static var shoppingScreenTitle: LocalizedStringResource {
        r("shopping_screen_title", "Shopping Lists")
    }

    /// Shopping Lists 🛒
    public static var shoppingHeaderTitle: LocalizedStringResource {
        r("shopping_header_title", "Shopping Lists 🛒")
    }

    /// Let's get everything you need! ✨
    public static var shoppingHeaderSubtitle: LocalizedStringResource {
        r("shopping_header_subtitle", "Let's get everything you need! ✨")
    }

    /// Back
    public static var shoppingBackButton: LocalizedStringResource {
        r("shopping_back_button", "Back")
    }

    /// Shopping Categories
    public static var shoppingCategoriesTitle: LocalizedStringResource {
        r("shopping_categories_title", "Shopping Categories")
    }

    /// All Items
    public static var shoppingAllItemsTitle: LocalizedStringResource {
        r("shopping_all_items_title", "All Items")
    }

    /// List
    public static var shoppingListViewMode: LocalizedStringResource {
        r("shopping_list_view_mode", "List")
    }

    /// Categories
    public static var shoppingCategoriesViewMode: LocalizedStringResource {
        r("shopping_categories_view_mode", "Categories")
    }

    /// Total
    public static var shoppingStatsTotal: LocalizedStringResource {
        r("shopping_stats_total", "Total")
    }

    /// Done
    public static var shoppingStatsDone: LocalizedStringResource {
        r("shopping_stats_done", "Done")
    }

    /// Left
    public static var shoppingStatsLeft: LocalizedStringResource {
        r("shopping_stats_left", "Left")
    }

    /// items
    public static var shoppingItemsCount: LocalizedStringResource {
        r("shopping_items_count", "items")
    }

    /// No items yet
    public static var shoppingEmptyStateTitle: LocalizedStringResource {
        r("shopping_empty_state_title", "No items yet")
    }

    /// Add your first shopping item!
    public static var shoppingEmptyStateSubtitle: LocalizedStringResource {
        r("shopping_empty_state_subtitle", "Add your first shopping item!")
    }

    /// Add Item
    public static var shoppingAddItemTitle: LocalizedStringResource {
        r("shopping_add_item_title", "Add Item")
    }

    /// Delete Item
    public static var shoppingDeleteItemTitle: LocalizedStringResource {
        r("shopping_delete_item_title", "Delete Item")
    }

    /// Are you sure you want to delete this item?
    public static var shoppingDeleteItemMessage: LocalizedStringResource {
        r("shopping_delete_item_message", "Are you sure you want to delete this item?")
    }

    /// Groceries
    public static var shoppingCategoryGroceries: LocalizedStringResource {
        r("shopping_category_groceries", "Groceries")
    }

    /// Household
    public static var shoppingCategoryHousehold: LocalizedStringResource {
        r("shopping_category_household", "Household")
    }

    /// Cleaning
    public static var shoppingCategoryCleaning: LocalizedStringResource {
        r("shopping_category_cleaning", "Cleaning")
    }

    /// Other
    public static var shoppingCategoryOther: LocalizedStringResource {
        r("shopping_category_other", "Other")
    }

    /// Item Details
    public static var shoppingAddItemDetails: LocalizedStringResource {
        r("shopping_add_item_details", "Item Details")
    }

    /// Item Name
    public static var shoppingAddItemName: LocalizedStringResource {
        r("shopping_add_item_name", "Item Name")
    }

    /// Description (Optional)
    public static var shoppingAddItemDescription: LocalizedStringResource {
        r("shopping_add_item_description", "Description (Optional)")
    }

    /// Quantity & Category
    public static var shoppingAddItemQuantityCategory: LocalizedStringResource {
        r("shopping_add_item_quantity_category", "Quantity & Category")
    }

    /// Quantity
    public static var shoppingAddItemQuantity: LocalizedStringResource {
        r("shopping_add_item_quantity", "Quantity")
    }

    /// Category
    public static var shoppingAddItemCategory: LocalizedStringResource {
        r("shopping_add_item_category", "Category")
    }

    /// Cancel
    public static var shoppingAddItemCancel: LocalizedStringResource {
        r("shopping_add_item_cancel", "Cancel")
    }

    /// Add
    public static var shoppingAddItemAdd: LocalizedStringResource {
        r("shopping_add_item_add", "Add")
    }

    /// Explore Recipes
    public static var recipesExploreButton: LocalizedStringResource {
        r("recipes_explore_button", "Explore Recipes")
    }

    /// Delete
    public static var recipesDeleteButton: LocalizedStringResource {
        r("recipes_delete_button", "Delete")
    }

    /// Recipes
    public static var recipesScreenTitle: LocalizedStringResource {
        r("recipes_screen_title", "Meals")
    }

    /// Back
    public static var recipesBackButton: LocalizedStringResource {
        r("recipes_back_button", "Back")
    }

    /// Meal Planning 🍽️
    public static var recipesHeaderTitle: LocalizedStringResource {
        r("recipes_header_title", "Meal Planning 🍽️")
    }

    /// Save and organize your family's favorite meals
    public static var recipesHeaderSubtitle: LocalizedStringResource {
        r("recipes_header_subtitle", "Save and organize your family's favorite meals")
    }

    /// Search recipes, tags…
    public static var recipesSearchPlaceholder: LocalizedStringResource {
        r("recipes_search_placeholder", "Search recipes, tags…")
    }

    /// All
    public static var recipesTagAll: LocalizedStringResource {
        r("recipes_tag_all", "All")
    }

    /// No recipes yet
    public static var recipesEmptyStateTitle: LocalizedStringResource {
        r("recipes_empty_state_title", "No recipes yet")
    }

    /// Add your first recipe and start planning meals!
    public static var recipesEmptyStateSubtitle: LocalizedStringResource {
        r("recipes_empty_state_subtitle", "Add your first recipe and start planning meals!")
    }

    /// Add to My Recipes
    public static var recipesExploreAddToMyRecipes: LocalizedStringResource {
        r("recipes_explore_add_to_my_recipes", "Add to My Recipes")
    }

    /// Explore Recipes
    public static var recipesExploreScreenTitle: LocalizedStringResource {
        r("recipes_explore_screen_title", "Explore Recipes")
    }

    /// Close
    public static var recipesExploreCloseButton: LocalizedStringResource {
        r("recipes_explore_close_button", "Close")
    }

    /// Curated Picks ✨
    public static var recipesExploreHeaderTitle: LocalizedStringResource {
        r("recipes_explore_header_title", "Curated Picks ✨")
    }

    /// Discover global favorites and Turkish classics
    public static var recipesExploreHeaderSubtitle: LocalizedStringResource {
        r("recipes_explore_header_subtitle", "Discover global favorites and Turkish classics")
    }

    /// Filters
    public static var recipesExploreFiltersTitle: LocalizedStringResource {
        r("recipes_explore_filters_title", "Filters")
    }

    /// Clear All
    public static var recipesExploreFiltersClearAll: LocalizedStringResource {
        r("recipes_explore_filters_clear_all", "Clear All")
    }

    /// No recipes found
    public static var recipesExploreFiltersNoRecipesFound: LocalizedStringResource {
        r("recipes_explore_filters_no_recipes_found", "No recipes found")
    }

    /// Try adjusting your filters to see more recipes
    public static var recipesExploreFiltersAdjustMessage: LocalizedStringResource {
        r("recipes_explore_filters_adjust_message", "Try adjusting your filters to see more recipes")
    }

    /// Clear Filters
    public static var recipesExploreFiltersClearButton: LocalizedStringResource {
        r("recipes_explore_filters_clear_button", "Clear Filters")
    }

    /// Filter Recipes
    public static var recipesExploreFilterSheetTitle: LocalizedStringResource {
        r("recipes_explore_filter_sheet_title", "Filter Recipes")
    }

    /// Reset
    public static var recipesExploreFilterSheetReset: LocalizedStringResource {
        r("recipes_explore_filter_sheet_reset", "Reset")
    }

    /// Done
    public static var recipesExploreFilterSheetDone: LocalizedStringResource {
        r("recipes_explore_filter_sheet_done", "Done")
    }

    /// Difficulty Level
    public static var recipesExploreFilterDifficultyTitle: LocalizedStringResource {
        r("recipes_explore_filter_difficulty_title", "Difficulty Level")
    }

    /// Category
    public static var recipesExploreFilterCategoryTitle: LocalizedStringResource {
        r("recipes_explore_filter_category_title", "Category")
    }

    /// Total Time
    public static var recipesExploreFilterTimeTitle: LocalizedStringResource {
        r("recipes_explore_filter_time_title", "Total Time")
    }

    /// Any
    public static var recipesExploreFilterTimeAny: LocalizedStringResource {
        r("recipes_explore_filter_time_any", "Any")
    }

    /// Servings
    public static var recipesExploreFilterServingsTitle: LocalizedStringResource {
        r("recipes_explore_filter_servings_title", "Servings")
    }

    /// Any
    public static var recipesExploreFilterServingsAny: LocalizedStringResource {
        r("recipes_explore_filter_servings_any", "Any")
    }

    /// Max Time
    public static var recipesExploreFilterMaxTimeLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_time_label", "Max Time")
    }

    /// 10m
    public static var recipesExploreFilterMaxTimeMinLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_time_min_label", "10m")
    }

    /// 5h+
    public static var recipesExploreFilterMaxTimeMaxLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_time_max_label", "5h+")
    }

    /// Max Servings
    public static var recipesExploreFilterMaxServingsLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_servings_label", "Max Servings")
    }

    /// 1
    public static var recipesExploreFilterMaxServingsMinLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_servings_min_label", "1")
    }

    /// 20+
    public static var recipesExploreFilterMaxServingsMaxLabel: LocalizedStringResource {
        r("recipes_explore_filter_max_servings_max_label", "20+")
    }

    /// Recipe Title
    public static var recipesNewRecipeTitleField: LocalizedStringResource {
        r("recipes_new_recipe_title_field", "Recipe Title")
    }

    /// e.g., Spaghetti Carbonara
    public static var recipesNewRecipeTitlePlaceholder: LocalizedStringResource {
        r("recipes_new_recipe_title_placeholder", "e.g., Spaghetti Carbonara")
    }

    /// Description
    public static var recipesNewRecipeDescriptionField: LocalizedStringResource {
        r("recipes_new_recipe_description_field", "Description")
    }

    /// Short description (optional)
    public static var recipesNewRecipeDescriptionPlaceholder: LocalizedStringResource {
        r("recipes_new_recipe_description_placeholder", "Short description (optional)")
    }

    /// New Recipe
    public static var recipesNewRecipeScreenTitle: LocalizedStringResource {
        r("recipes_new_recipe_screen_title", "New Recipe")
    }

    /// Add
    public static var recipesNewRecipeAddButton: LocalizedStringResource {
        r("recipes_new_recipe_add_button", "Add")
    }

    /// Create Delicious ✨
    public static var recipesNewRecipeHeaderTitle: LocalizedStringResource {
        r("recipes_new_recipe_header_title", "Create Delicious ✨")
    }

    /// Add a new recipe with tags, timing, ingredients, and steps.
    public static var recipesNewRecipeHeaderSubtitle: LocalizedStringResource {
        r("recipes_new_recipe_header_subtitle", "Add a new recipe with tags, timing, ingredients, and steps.")
    }

    /// Tags
    public static var recipesNewRecipeTagsSectionTitle: LocalizedStringResource {
        r("recipes_new_recipe_tags_section_title", "Tags")
    }

    /// You can select up to %d tags.
    public static func recipesNewRecipeTagsLimitInfo(_ a0: Int) -> LocalizedStringResource {
        r("recipes_new_recipe_tags_limit_info", "You can select up to \(a0) tags.")
    }

    /// Time & Servings
    public static var recipesNewRecipeTimeServingsSectionTitle: LocalizedStringResource {
        r("recipes_new_recipe_time_servings_section_title", "Time & Servings")
    }

    /// Prep (min)
    public static var recipesNewRecipePrepTimePlaceholder: LocalizedStringResource {
        r("recipes_new_recipe_prep_time_placeholder", "Prep (min)")
    }

    /// Cook (min)
    public static var recipesNewRecipeCookTimePlaceholder: LocalizedStringResource {
        r("recipes_new_recipe_cook_time_placeholder", "Cook (min)")
    }

    /// Servings
    public static var recipesNewRecipeServingsPlaceholder: LocalizedStringResource {
        r("recipes_new_recipe_servings_placeholder", "Servings")
    }

    /// Difficulty
    public static var recipesNewRecipeDifficultyPicker: LocalizedStringResource {
        r("recipes_new_recipe_difficulty_picker", "Difficulty")
    }

    /// Ingredients (one per line)
    public static var recipesNewRecipeIngredientsEditorTitle: LocalizedStringResource {
        r("recipes_new_recipe_ingredients_editor_title", "Ingredients (one per line)")
    }

    /// Steps (one per line)
    public static var recipesNewRecipeStepsEditorTitle: LocalizedStringResource {
        r("recipes_new_recipe_steps_editor_title", "Steps (one per line)")
    }

    /// Quit Cooking
    public static var recipesCookingQuitAlertTitle: LocalizedStringResource {
        r("recipes_cooking_quit_alert_title", "Quit Cooking")
    }

    /// Quit
    public static var recipesCookingQuitAlertQuitButton: LocalizedStringResource {
        r("recipes_cooking_quit_alert_quit_button", "Quit")
    }

    /// Are you sure you want to quit cooking? Your progress will be lost.
    public static var recipesCookingQuitAlertMessage: LocalizedStringResource {
        r("recipes_cooking_quit_alert_message", "Are you sure you want to quit cooking? Your progress will be lost.")
    }

    /// Prepare Ingredients
    public static var recipesCookingPrepareIngredients: LocalizedStringResource {
        r("recipes_cooking_prepare_ingredients", "Prepare Ingredients")
    }

    /// Cook Recipe
    public static var recipesCookingCookRecipe: LocalizedStringResource {
        r("recipes_cooking_cook_recipe", "Cook Recipe")
    }

    /// Progress
    public static var recipesCookingProgressLabel: LocalizedStringResource {
        r("recipes_cooking_progress_label", "Progress")
    }

    /// %d/%d ingredients
    public static func recipesCookingIngredientsProgress(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("recipes_cooking_ingredients_progress", "\(a0)/\(a1) ingredients")
    }

    /// Step %d/%d
    public static func recipesCookingStepsProgress(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("recipes_cooking_steps_progress", "Step \(a0)/\(a1)")
    }

    /// Check off each ingredient as you gather it
    public static var recipesCookingCheckIngredientsInstruction: LocalizedStringResource {
        r("recipes_cooking_check_ingredients_instruction", "Check off each ingredient as you gather it")
    }

    /// Start Cooking
    public static var recipesCookingStartCookingButton: LocalizedStringResource {
        r("recipes_cooking_start_cooking_button", "Start Cooking")
    }

    /// Mark all
    public static var recipesCookingMarkAll: LocalizedStringResource {
        r("recipes_cooking_mark_all", "Mark all")
    }

    /// Clear all
    public static var recipesCookingClearAll: LocalizedStringResource {
        r("recipes_cooking_clear_all", "Clear all")
    }

    /// Back
    public static var recipesCookingBackButton: LocalizedStringResource {
        r("recipes_cooking_back_button", "Back")
    }

    /// Finish
    public static var recipesCookingFinishButton: LocalizedStringResource {
        r("recipes_cooking_finish_button", "Finish")
    }

    /// Next Step
    public static var recipesCookingNextStepButton: LocalizedStringResource {
        r("recipes_cooking_next_step_button", "Next Step")
    }

    /// Step %d of %d
    public static func recipesCookingStepCardTitle(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("recipes_cooking_step_card_title", "Step \(a0) of \(a1)")
    }

    /// %dmin
    public static func recipesCardTimeFormat(_ a0: Int) -> LocalizedStringResource {
        r("recipes_card_time_format", "\(a0)min")
    }

    /// –
    public static var recipesCardTimeNotSpecified: LocalizedStringResource {
        r("recipes_card_time_not_specified", "–")
    }

    /// %d min total
    public static func recipesDetailTimeTotalFormat(_ a0: Int) -> LocalizedStringResource {
        r("recipes_detail_time_total_format", "\(a0) min total")
    }

    /// No time specified
    public static var recipesDetailTimeNotSpecified: LocalizedStringResource {
        r("recipes_detail_time_not_specified", "No time specified")
    }

    /// Start Preparing
    public static var recipesDetailStartPreparingButton: LocalizedStringResource {
        r("recipes_detail_start_preparing_button", "Start Preparing")
    }

    /// Delete Recipe
    public static var recipesDetailDeleteAlertTitle: LocalizedStringResource {
        r("recipes_detail_delete_alert_title", "Delete Recipe")
    }

    /// Are you sure you want to delete '%@'? This action cannot be undone.
    public static func recipesDetailDeleteAlertMessage(_ a0: String) -> LocalizedStringResource {
        r("recipes_detail_delete_alert_message", "Are you sure you want to delete '\(a0)'? This action cannot be undone.")
    }

    /// Prep
    public static var recipesDetailInfoCardPrep: LocalizedStringResource {
        r("recipes_detail_info_card_prep", "Prep")
    }

    /// Cook
    public static var recipesDetailInfoCardCook: LocalizedStringResource {
        r("recipes_detail_info_card_cook", "Cook")
    }

    /// Serves
    public static var recipesDetailInfoCardServes: LocalizedStringResource {
        r("recipes_detail_info_card_serves", "Serves")
    }

    /// Level
    public static var recipesDetailInfoCardLevel: LocalizedStringResource {
        r("recipes_detail_info_card_level", "Level")
    }

    /// Ingredients
    public static var recipesDetailIngredientsSectionTitle: LocalizedStringResource {
        r("recipes_detail_ingredients_section_title", "Ingredients")
    }

    /// Instructions
    public static var recipesDetailInstructionsSectionTitle: LocalizedStringResource {
        r("recipes_detail_instructions_section_title", "Instructions")
    }

    /// Easy
    public static var recipesDifficultyEasy: LocalizedStringResource {
        r("recipes_difficulty_easy", "Easy")
    }

    /// Medium
    public static var recipesDifficultyMedium: LocalizedStringResource {
        r("recipes_difficulty_medium", "Medium")
    }

    /// Hard
    public static var recipesDifficultyHard: LocalizedStringResource {
        r("recipes_difficulty_hard", "Hard")
    }

    /// Messages
    public static var messagesScreenTitle: LocalizedStringResource {
        r("messages_screen_title", "Messages")
    }

    /// New Message
    public static var messagesNewMessageButton: LocalizedStringResource {
        r("messages_new_message_button", "New Message")
    }

    /// No Messages Yet
    public static var messagesEmptyStateTitle: LocalizedStringResource {
        r("messages_empty_state_title", "No Messages Yet")
    }

    /// Create a group chat to stay connected with your household
    public static var messagesEmptyStateSubtitle: LocalizedStringResource {
        r("messages_empty_state_subtitle", "Create a group chat to stay connected with your household")
    }

    /// Create Group Chat
    public static var messagesCreateGroupChatButton: LocalizedStringResource {
        r("messages_create_group_chat_button", "Create Group Chat")
    }

    /// No messages yet
    public static var messagesNoMessagesYet: LocalizedStringResource {
        r("messages_no_messages_yet", "No messages yet")
    }

    /// GC
    public static var messagesConversationCardGroupChatInitials: LocalizedStringResource {
        r("messages_conversation_card_group_chat_initials", "GC")
    }

    /// HM
    public static var messagesConversationCardHouseholdMemberInitials: LocalizedStringResource {
        r("messages_conversation_card_household_member_initials", "HM")
    }

    /// Direct Message
    public static var messagesConversationCardDirectMessage: LocalizedStringResource {
        r("messages_conversation_card_direct_message", "Direct Message")
    }

    /// Household Chat
    public static var messagesConversationCardHouseholdChat: LocalizedStringResource {
        r("messages_conversation_card_household_chat", "Household Chat")
    }

    /// Loading conversations...
    public static var messagesLoadingConversations: LocalizedStringResource {
        r("messages_loading_conversations", "Loading conversations...")
    }

    /// New Group Chat
    public static var messagesNewGroupTitle: LocalizedStringResource {
        r("messages_new_group_title", "New Group Chat")
    }

    /// Cancel
    public static var messagesNewGroupCancel: LocalizedStringResource {
        r("messages_new_group_cancel", "Cancel")
    }

    /// Create
    public static var messagesNewGroupCreate: LocalizedStringResource {
        r("messages_new_group_create", "Create")
    }

    /// Household Group Chat
    public static var messagesNewGroupHeaderTitle: LocalizedStringResource {
        r("messages_new_group_header_title", "Household Group Chat")
    }

    /// This chat will include all %d members of %@
    public static func messagesNewGroupDescription(_ a0: Int, _ a1: String) -> LocalizedStringResource {
        r("messages_new_group_description", "This chat will include all \(a0) members of \(a1)")
    }

    /// This chat will include all household members
    public static var messagesNewGroupDescriptionGeneric: LocalizedStringResource {
        r("messages_new_group_description_generic", "This chat will include all household members")
    }

    /// GROUP NAME (OPTIONAL)
    public static var messagesNewGroupNameLabel: LocalizedStringResource {
        r("messages_new_group_name_label", "GROUP NAME (OPTIONAL)")
    }

    /// e.g., Family Chat, House Updates...
    public static var messagesNewGroupNamePlaceholder: LocalizedStringResource {
        r("messages_new_group_name_placeholder", "e.g., Family Chat, House Updates...")
    }

    /// FIRST MESSAGE
    public static var messagesNewGroupFirstMessageLabel: LocalizedStringResource {
        r("messages_new_group_first_message_label", "FIRST MESSAGE")
    }

    /// Say hello to your household...
    public static var messagesNewGroupFirstMessagePlaceholder: LocalizedStringResource {
        r("messages_new_group_first_message_placeholder", "Say hello to your household...")
    }

    /// %d household members will be added to this chat
    public static func messagesNewGroupMembersInfo(_ a0: Int) -> LocalizedStringResource {
        r("messages_new_group_members_info", "\(a0) household members will be added to this chat")
    }

    /// Creating group chat...
    public static var messagesNewGroupCreating: LocalizedStringResource {
        r("messages_new_group_creating", "Creating group chat...")
    }

    /// Missing required information
    public static var messagesNewGroupErrorMissingInfo: LocalizedStringResource {
        r("messages_new_group_error_missing_info", "Missing required information")
    }

    /// Failed to create group chat: %@
    public static func messagesNewGroupErrorCreationFailed(_ a0: String) -> LocalizedStringResource {
        r("messages_new_group_error_creation_failed", "Failed to create group chat: \(a0)")
    }

    /// Back
    public static var messagesChatHeaderBack: LocalizedStringResource {
        r("messages_chat_header_back", "Back")
    }

    /// Loading messages...
    public static var messagesChatLoading: LocalizedStringResource {
        r("messages_chat_loading", "Loading messages...")
    }

    /// Start the conversation
    public static var messagesChatEmptyTitle: LocalizedStringResource {
        r("messages_chat_empty_title", "Start the conversation")
    }

    /// Send your first message to get things started
    public static var messagesChatEmptySubtitle: LocalizedStringResource {
        r("messages_chat_empty_subtitle", "Send your first message to get things started")
    }

    /// Type a message...
    public static var messagesChatInputPlaceholder: LocalizedStringResource {
        r("messages_chat_input_placeholder", "Type a message...")
    }

    /// Send
    public static var messagesChatSendButton: LocalizedStringResource {
        r("messages_chat_send_button", "Send")
    }

    /// Failed to send
    public static var messagesChatMessageFailed: LocalizedStringResource {
        r("messages_chat_message_failed", "Failed to send")
    }

    /// Sending...
    public static var messagesChatMessageSending: LocalizedStringResource {
        r("messages_chat_message_sending", "Sending...")
    }

    /// Error
    public static var messagesChatErrorTitle: LocalizedStringResource {
        r("messages_chat_error_title", "Error")
    }

    /// OK
    public static var messagesChatErrorOk: LocalizedStringResource {
        r("messages_chat_error_ok", "OK")
    }

    /// %d members
    public static func messagesChatMembersCount(_ a0: Int) -> LocalizedStringResource {
        r("messages_chat_members_count", "\(a0) members")
    }

    /// What to watch tonight
    public static var whatToWatchTitle: LocalizedStringResource {
        r("what_to_watch_title", "Movie night tonight")
    }

    /// Swipe right for Yes, left for No
    public static var whatToWatchInPollInstructions: LocalizedStringResource {
        r("what_to_watch_in_poll_instructions", "Swipe right for Yes, left for No")
    }

    /// Create polls and discover movies together
    public static var whatToWatchNoInPollInstructions: LocalizedStringResource {
        r("what_to_watch_no_in_poll_instructions", "Create polls and discover movies together")
    }

    /// Loading Movies
    public static var whatToWatchLoadingMovies: LocalizedStringResource {
        r("what_to_watch_loading_movies", "Loading Movies")
    }

    /// Fetching movie details for your poll...
    public static var whatToWatchLoadingMoviesDetails: LocalizedStringResource {
        r("what_to_watch_loading_movies_details", "Fetching movie details for your poll...")
    }

    /// Creating your movie poll...
    public static var whatToWatchCreatingPoll: LocalizedStringResource {
        r("what_to_watch_creating_poll", "Creating your movie poll...")
    }

    /// This may take a moment while we prepare your personalized movie selection
    public static var whatToWatchCreatingPollDetails: LocalizedStringResource {
        r("what_to_watch_creating_poll_details", "This may take a moment while we prepare your personalized movie selection")
    }

    /// 🎉 We have a winner! 🎉
    public static var whatToWatchWinnerAnnouncement: LocalizedStringResource {
        r("what_to_watch_winner_announcement", "🎉 We have a winner! 🎉")
    }

    /// This movie got the most votes from your house!
    public static var whatToWatchWinnerHouseVotes: LocalizedStringResource {
        r("what_to_watch_winner_house_votes", "This movie got the most votes from your house!")
    }

    /// End Poll
    public static var whatToWatchEndPoll: LocalizedStringResource {
        r("what_to_watch_end_poll", "End Poll")
    }

    /// Start Movie Poll
    public static var whatToWatchStartPoll: LocalizedStringResource {
        r("what_to_watch_start_poll", "Start Movie Poll")
    }

    /// Previous Polls
    public static var whatToWatchPreviousPolls: LocalizedStringResource {
        r("what_to_watch_previous_polls", "Previous Polls")
    }

    /// Poll Complete!
    public static var whatToWatchPollComplete: LocalizedStringResource {
        r("what_to_watch_poll_complete", "Poll Complete!")
    }

    /// All movies have been reviewed
    public static var whatToWatchPollCompleteSubtitle: LocalizedStringResource {
        r("what_to_watch_poll_complete_subtitle", "All movies have been reviewed")
    }

    /// Voting Progress
    public static var whatToWatchVotingProgress: LocalizedStringResource {
        r("what_to_watch_voting_progress", "Voting Progress")
    }

    /// Waiting for voting statistics...
    public static var whatToWatchWaitingStats: LocalizedStringResource {
        r("what_to_watch_waiting_stats", "Waiting for voting statistics...")
    }

    /// %d/%d
    public static func whatToWatchVotingProgressCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("what_to_watch_voting_progress_count", "\(a0)/\(a1)")
    }

    /// Genre
    public static var pollTypeGenre: LocalizedStringResource {
        r("poll_type_genre", "Genre")
    }

    /// Choose movies by genre
    public static var pollTypeGenreDescription: LocalizedStringResource {
        r("poll_type_genre_description", "Choose movies by genre")
    }

    /// Actor
    public static var pollTypeActor: LocalizedStringResource {
        r("poll_type_actor", "Actor")
    }

    /// Pick movies with specific actors
    public static var pollTypeActorDescription: LocalizedStringResource {
        r("poll_type_actor_description", "Pick movies with specific actors")
    }

    /// Director
    public static var pollTypeDirector: LocalizedStringResource {
        r("poll_type_director", "Director")
    }

    /// Select movies by director
    public static var pollTypeDirectorDescription: LocalizedStringResource {
        r("poll_type_director_description", "Select movies by director")
    }

    /// Year
    public static var pollTypeYear: LocalizedStringResource {
        r("poll_type_year", "Year")
    }

    /// Movies from a specific year
    public static var pollTypeYearDescription: LocalizedStringResource {
        r("poll_type_year_description", "Movies from a specific year")
    }

    /// Decade
    public static var pollTypeDecade: LocalizedStringResource {
        r("poll_type_decade", "Decade")
    }

    /// Movies from a decade
    public static var pollTypeDecadeDescription: LocalizedStringResource {
        r("poll_type_decade_description", "Movies from a decade")
    }

    /// Now Playing
    public static var pollTypeNowPlaying: LocalizedStringResource {
        r("poll_type_now_playing", "Now Playing")
    }

    /// Movies currently in theaters
    public static var pollTypeNowPlayingDescription: LocalizedStringResource {
        r("poll_type_now_playing_description", "Movies currently in theaters")
    }

    /// Popular
    public static var pollTypePopular: LocalizedStringResource {
        r("poll_type_popular", "Popular")
    }

    /// Most popular movies right now
    public static var pollTypePopularDescription: LocalizedStringResource {
        r("poll_type_popular_description", "Most popular movies right now")
    }

    /// Top Rated
    public static var pollTypeTopRated: LocalizedStringResource {
        r("poll_type_top_rated", "Top Rated")
    }

    /// Highest rated movies of all time
    public static var pollTypeTopRatedDescription: LocalizedStringResource {
        r("poll_type_top_rated_description", "Highest rated movies of all time")
    }

    /// Upcoming
    public static var pollTypeUpcoming: LocalizedStringResource {
        r("poll_type_upcoming", "Upcoming")
    }

    /// Movies coming soon
    public static var pollTypeUpcomingDescription: LocalizedStringResource {
        r("poll_type_upcoming_description", "Movies coming soon")
    }

    /// Create Movie Poll
    public static var pollTypeSelectionTitle: LocalizedStringResource {
        r("poll_type_selection_title", "Create Movie Poll")
    }

    /// Choose how you'd like to discover movies together
    public static var pollTypeSelectionSubtitle: LocalizedStringResource {
        r("poll_type_selection_subtitle", "Choose how you'd like to discover movies together")
    }

    /// Choose Your Movie Genres
    public static var genreSelectionTitle: LocalizedStringResource {
        r("genre_selection_title", "Choose Your Movie Genres")
    }

    /// Select one or more genres for your movie poll
    public static var genreSelectionSubtitle: LocalizedStringResource {
        r("genre_selection_subtitle", "Select one or more genres for your movie poll")
    }

    /// Selected:
    public static var genreSelectionSelected: LocalizedStringResource {
        r("genre_selection_selected", "Selected:")
    }

    /// Clear All
    public static var genreSelectionClearAll: LocalizedStringResource {
        r("genre_selection_clear_all", "Clear All")
    }

    /// Create Movie Poll
    public static var genreSelectionCreatePoll: LocalizedStringResource {
        r("genre_selection_create_poll", "Create Movie Poll")
    }

    /// Select at least one genre to continue
    public static var genreSelectionSelectOneMessage: LocalizedStringResource {
        r("genre_selection_select_one_message", "Select at least one genre to continue")
    }

    /// Include Adult Content
    public static var genreSelectionIncludeAdult: LocalizedStringResource {
        r("genre_selection_include_adult", "Include Adult Content")
    }

    /// Include movies with mature themes and content
    public static var genreSelectionIncludeAdultDescription: LocalizedStringResource {
        r("genre_selection_include_adult_description", "Include movies with mature themes and content")
    }

    /// Action
    public static var genreAction: LocalizedStringResource {
        r("genre_action", "Action")
    }

    /// Explosions, fights, and thrills
    public static var genreActionDescription: LocalizedStringResource {
        r("genre_action_description", "Explosions, fights, and thrills")
    }

    /// Adventure
    public static var genreAdventure: LocalizedStringResource {
        r("genre_adventure", "Adventure")
    }

    /// Epic journeys and quests
    public static var genreAdventureDescription: LocalizedStringResource {
        r("genre_adventure_description", "Epic journeys and quests")
    }

    /// Comedy
    public static var genreComedy: LocalizedStringResource {
        r("genre_comedy", "Comedy")
    }

    /// Laughs and good times
    public static var genreComedyDescription: LocalizedStringResource {
        r("genre_comedy_description", "Laughs and good times")
    }

    /// Drama
    public static var genreDrama: LocalizedStringResource {
        r("genre_drama", "Drama")
    }

    /// Emotional and compelling stories
    public static var genreDramaDescription: LocalizedStringResource {
        r("genre_drama_description", "Emotional and compelling stories")
    }

    /// Fantasy
    public static var genreFantasy: LocalizedStringResource {
        r("genre_fantasy", "Fantasy")
    }

    /// Magic and mythical worlds
    public static var genreFantasyDescription: LocalizedStringResource {
        r("genre_fantasy_description", "Magic and mythical worlds")
    }

    /// Horror
    public static var genreHorror: LocalizedStringResource {
        r("genre_horror", "Horror")
    }

    /// Scary and spine-chilling
    public static var genreHorrorDescription: LocalizedStringResource {
        r("genre_horror_description", "Scary and spine-chilling")
    }

    /// Romance
    public static var genreRomance: LocalizedStringResource {
        r("genre_romance", "Romance")
    }

    /// Love stories and relationships
    public static var genreRomanceDescription: LocalizedStringResource {
        r("genre_romance_description", "Love stories and relationships")
    }

    /// Sci-Fi
    public static var genreSciFi: LocalizedStringResource {
        r("genre_sci_fi", "Sci-Fi")
    }

    /// Future tech and space adventures
    public static var genreSciFiDescription: LocalizedStringResource {
        r("genre_sci_fi_description", "Future tech and space adventures")
    }

    /// Thriller
    public static var genreThriller: LocalizedStringResource {
        r("genre_thriller", "Thriller")
    }

    /// Suspense and edge-of-your-seat
    public static var genreThrillerDescription: LocalizedStringResource {
        r("genre_thriller_description", "Suspense and edge-of-your-seat")
    }

    /// Animation
    public static var genreAnimation: LocalizedStringResource {
        r("genre_animation", "Animation")
    }

    /// Animated movies and cartoons
    public static var genreAnimationDescription: LocalizedStringResource {
        r("genre_animation_description", "Animated movies and cartoons")
    }

    /// Search by Actor
    public static var actorInputTitle: LocalizedStringResource {
        r("actor_input_title", "Search by Actor")
    }

    /// Enter the name of your favorite actor
    public static var actorInputSubtitle: LocalizedStringResource {
        r("actor_input_subtitle", "Enter the name of your favorite actor")
    }

    /// Actor name (e.g., Tom Hanks)
    public static var actorInputPlaceholder: LocalizedStringResource {
        r("actor_input_placeholder", "Actor name (e.g., Tom Hanks)")
    }

    /// Create Actor Poll
    public static var actorInputCreatePoll: LocalizedStringResource {
        r("actor_input_create_poll", "Create Actor Poll")
    }

    /// Creating Poll...
    public static var actorInputCreatingPoll: LocalizedStringResource {
        r("actor_input_creating_poll", "Creating Poll...")
    }

    /// Search by Director
    public static var directorInputTitle: LocalizedStringResource {
        r("director_input_title", "Search by Director")
    }

    /// Enter the name of a film director
    public static var directorInputSubtitle: LocalizedStringResource {
        r("director_input_subtitle", "Enter the name of a film director")
    }

    /// Director name (e.g., Christopher Nolan)
    public static var directorInputPlaceholder: LocalizedStringResource {
        r("director_input_placeholder", "Director name (e.g., Christopher Nolan)")
    }

    /// Create Director Poll
    public static var directorInputCreatePoll: LocalizedStringResource {
        r("director_input_create_poll", "Create Director Poll")
    }

    /// Creating Poll...
    public static var directorInputCreatingPoll: LocalizedStringResource {
        r("director_input_creating_poll", "Creating Poll...")
    }

    /// Search by Year
    public static var yearInputTitle: LocalizedStringResource {
        r("year_input_title", "Search by Year")
    }

    /// Choose movies from a specific year
    public static var yearInputSubtitle: LocalizedStringResource {
        r("year_input_subtitle", "Choose movies from a specific year")
    }

    /// Selected Year
    public static var yearInputSelectedYear: LocalizedStringResource {
        r("year_input_selected_year", "Selected Year")
    }

    /// Create %d Poll
    public static func yearInputCreatePoll(_ a0: Int) -> LocalizedStringResource {
        r("year_input_create_poll", "Create \(a0) Poll")
    }

    /// Creating Poll...
    public static var yearInputCreatingPoll: LocalizedStringResource {
        r("year_input_creating_poll", "Creating Poll...")
    }

    /// Search by Decade
    public static var decadeInputTitle: LocalizedStringResource {
        r("decade_input_title", "Search by Decade")
    }

    /// Choose movies from a specific decade
    public static var decadeInputSubtitle: LocalizedStringResource {
        r("decade_input_subtitle", "Choose movies from a specific decade")
    }

    /// Selected Decade
    public static var decadeInputSelectedDecade: LocalizedStringResource {
        r("decade_input_selected_decade", "Selected Decade")
    }

    /// Create %ds Poll
    public static func decadeInputCreatePoll(_ a0: Int) -> LocalizedStringResource {
        r("decade_input_create_poll", "Create \(a0)s Poll")
    }

    /// Creating Poll...
    public static var decadeInputCreatingPoll: LocalizedStringResource {
        r("decade_input_creating_poll", "Creating Poll...")
    }

    /// LIKE
    public static var swipeCardLike: LocalizedStringResource {
        r("swipe_card_like", "LIKE")
    }

    /// NOPE
    public static var swipeCardNope: LocalizedStringResource {
        r("swipe_card_nope", "NOPE")
    }

    /// Tap for details
    public static var swipeCardTapForDetails: LocalizedStringResource {
        r("swipe_card_tap_for_details", "Tap for details")
    }

    /// Movie Details
    public static var movieDetailsTitle: LocalizedStringResource {
        r("movie_details_title", "Movie Details")
    }

    /// Genres
    public static var movieDetailsGenres: LocalizedStringResource {
        r("movie_details_genres", "Genres")
    }

    /// Overview
    public static var movieDetailsOverview: LocalizedStringResource {
        r("movie_details_overview", "Overview")
    }

    /// Statistics
    public static var movieDetailsStatistics: LocalizedStringResource {
        r("movie_details_statistics", "Statistics")
    }

    /// Rating
    public static var movieDetailsRating: LocalizedStringResource {
        r("movie_details_rating", "Rating")
    }

    /// Votes
    public static var movieDetailsVotes: LocalizedStringResource {
        r("movie_details_votes", "Votes")
    }

    /// Budget
    public static var movieDetailsBudget: LocalizedStringResource {
        r("movie_details_budget", "Budget")
    }

    /// Revenue
    public static var movieDetailsRevenue: LocalizedStringResource {
        r("movie_details_revenue", "Revenue")
    }

    /// Cast
    public static var movieDetailsCast: LocalizedStringResource {
        r("movie_details_cast", "Cast")
    }

    /// Crew
    public static var movieDetailsCrew: LocalizedStringResource {
        r("movie_details_crew", "Crew")
    }

    /// Director(s)
    public static var movieDetailsDirectors: LocalizedStringResource {
        r("movie_details_directors", "Director(s)")
    }

    /// Writer(s)
    public static var movieDetailsWriters: LocalizedStringResource {
        r("movie_details_writers", "Writer(s)")
    }

    /// Production
    public static var movieDetailsProduction: LocalizedStringResource {
        r("movie_details_production", "Production")
    }

    /// Keywords
    public static var movieDetailsKeywords: LocalizedStringResource {
        r("movie_details_keywords", "Keywords")
    }

    /// Loading details...
    public static var movieDetailsLoadingDetails: LocalizedStringResource {
        r("movie_details_loading_details", "Loading details...")
    }

    /// %d min
    public static func movieDetailsMinutes(_ a0: Int) -> LocalizedStringResource {
        r("movie_details_minutes", "\(a0) min")
    }

    /// Poll Matches
    public static var matchOptionsTitle: LocalizedStringResource {
        r("match_options_title", "Poll Matches")
    }

    /// 🎉 Matches Found! 🎉
    public static var matchOptionsMatchesFound: LocalizedStringResource {
        r("match_options_matches_found", "🎉 Matches Found! 🎉")
    }

    /// These movies got positive votes from your house members
    public static var matchOptionsMatchesDescription: LocalizedStringResource {
        r("match_options_matches_description", "These movies got positive votes from your house members")
    }

    /// Continue Poll
    public static var matchOptionsContinuePoll: LocalizedStringResource {
        r("match_options_continue_poll", "Continue Poll")
    }

    /// Choose "%@" as Winner
    public static func matchOptionsChooseWinner(_ a0: String) -> LocalizedStringResource {
        r("match_options_choose_winner", "Choose \"\(a0)\" as Winner")
    }

    /// End Poll & See All Results
    public static var matchOptionsEndPollSeeResults: LocalizedStringResource {
        r("match_options_end_poll_see_results", "End Poll & See All Results")
    }

    /// Poll Results
    public static var pollSummaryTitle: LocalizedStringResource {
        r("poll_summary_title", "Poll Results")
    }

    /// 🏆 Poll Complete! 🏆
    public static var pollSummaryComplete: LocalizedStringResource {
        r("poll_summary_complete", "🏆 Poll Complete! 🏆")
    }

    /// Here's how your house voted
    public static var pollSummaryDescription: LocalizedStringResource {
        r("poll_summary_description", "Here's how your house voted")
    }

    /// Total Votes
    public static var pollSummaryTotalVotes: LocalizedStringResource {
        r("poll_summary_total_votes", "Total Votes")
    }

    /// Participants
    public static var pollSummaryParticipants: LocalizedStringResource {
        r("poll_summary_participants", "Participants")
    }

    /// Matches
    public static var pollSummaryMatches: LocalizedStringResource {
        r("poll_summary_matches", "Matches")
    }

    /// 🥇 Winner
    public static var pollSummaryWinner: LocalizedStringResource {
        r("poll_summary_winner", "🥇 Winner")
    }

    /// All Matches
    public static var pollSummaryAllMatches: LocalizedStringResource {
        r("poll_summary_all_matches", "All Matches")
    }

    /// Previous Polls
    public static var previousPollsTitle: LocalizedStringResource {
        r("previous_polls_title", "Previous Polls")
    }

    /// Loading previous polls...
    public static var previousPollsLoading: LocalizedStringResource {
        r("previous_polls_loading", "Loading previous polls...")
    }

    /// No Previous Polls
    public static var previousPollsEmpty: LocalizedStringResource {
        r("previous_polls_empty", "No Previous Polls")
    }

    /// Your completed movie polls will appear here
    public static var previousPollsEmptyDescription: LocalizedStringResource {
        r("previous_polls_empty_description", "Your completed movie polls will appear here")
    }

    /// Delete Poll
    public static var previousPollsDeleteAlert: LocalizedStringResource {
        r("previous_polls_delete_alert", "Delete Poll")
    }

    /// Are you sure you want to delete this poll? This action cannot be undone.
    public static var previousPollsDeleteMessage: LocalizedStringResource {
        r("previous_polls_delete_message", "Are you sure you want to delete this poll? This action cannot be undone.")
    }

    /// Delete Error
    public static var previousPollsDeleteError: LocalizedStringResource {
        r("previous_polls_delete_error", "Delete Error")
    }

    /// Movie Poll
    public static var previousPollsMoviePoll: LocalizedStringResource {
        r("previous_polls_movie_poll", "Movie Poll")
    }

    /// Winner:
    public static var previousPollsWinner: LocalizedStringResource {
        r("previous_polls_winner", "Winner:")
    }

    /// No winner determined
    public static var previousPollsNoWinner: LocalizedStringResource {
        r("previous_polls_no_winner", "No winner determined")
    }

    /// Exit Poll
    public static var pollControlsExitPoll: LocalizedStringResource {
        r("poll_controls_exit_poll", "Exit Poll")
    }

    /// Get New Movies
    public static var pollControlsGetNewMovies: LocalizedStringResource {
        r("poll_controls_get_new_movies", "Get New Movies")
    }

    /// Popular Choices
    public static var matchesSectionPopularChoices: LocalizedStringResource {
        r("matches_section_popular_choices", "Popular Choices")
    }

    /// Movies getting positive votes from house members
    public static var matchesSectionDescription: LocalizedStringResource {
        r("matches_section_description", "Movies getting positive votes from house members")
    }

    /// Genre Poll: %@
    public static func pollTitleGenre(_ a0: String) -> LocalizedStringResource {
        r("poll_title_genre", "Genre Poll: \(a0)")
    }

    /// Actor Poll: %@
    public static func pollTitleActor(_ a0: String) -> LocalizedStringResource {
        r("poll_title_actor", "Actor Poll: \(a0)")
    }

    /// Director Poll: %@
    public static func pollTitleDirector(_ a0: String) -> LocalizedStringResource {
        r("poll_title_director", "Director Poll: \(a0)")
    }

    /// Year Poll: %d
    public static func pollTitleYear(_ a0: Int) -> LocalizedStringResource {
        r("poll_title_year", "Year Poll: \(a0)")
    }

    /// Decade Poll: %ds
    public static func pollTitleDecade(_ a0: Int) -> LocalizedStringResource {
        r("poll_title_decade", "Decade Poll: \(a0)s")
    }

    /// Mixed Movie Poll
    public static var pollTitleMixed: LocalizedStringResource {
        r("poll_title_mixed", "Mixed Movie Poll")
    }

    /// Now Playing Movies
    public static var pollTitleNowPlaying: LocalizedStringResource {
        r("poll_title_now_playing", "Now Playing Movies")
    }

    /// Popular Movies
    public static var pollTitlePopular: LocalizedStringResource {
        r("poll_title_popular", "Popular Movies")
    }

    /// Top Rated Movies
    public static var pollTitleTopRated: LocalizedStringResource {
        r("poll_title_top_rated", "Top Rated Movies")
    }

    /// Upcoming Movies
    public static var pollTitleUpcoming: LocalizedStringResource {
        r("poll_title_upcoming", "Upcoming Movies")
    }

    /// Add to Lists
    public static var movieDetailsAddToLists: LocalizedStringResource {
        r("movie_details_add_to_lists", "Add to Lists")
    }

    /// Added to %d
    public static func movieDetailsAddedToList(_ a0: Int) -> LocalizedStringResource {
        r("movie_details_added_to_list", "Added to \(a0)")
    }

    /// List
    public static var movieListsDefaultListName: LocalizedStringResource {
        r("movie_lists_default_list_name", "List")
    }

    /// Year
    public static var yearInputPickerTitle: LocalizedStringResource {
        r("year_input_picker_title", "Year")
    }



    /// Failed to update item: %@
    public static func managementErrorUpdateItem(_ a0: String) -> LocalizedStringResource {
        r("management_error_update_item", "Failed to update item: \(a0)")
    }

    /// Failed to add item: %@
    public static func managementErrorAddItem(_ a0: String) -> LocalizedStringResource {
        r("management_error_add_item", "Failed to add item: \(a0)")
    }

    /// Failed to delete item: %@
    public static func managementErrorDeleteItem(_ a0: String) -> LocalizedStringResource {
        r("management_error_delete_item", "Failed to delete item: \(a0)")
    }

    /// Movie Collections
    public static var movieListsTitle: LocalizedStringResource {
        r("movie_lists_title", "Movies")
    }

    /// Organize your movie watchlists and collections
    public static var movieListsSubtitle: LocalizedStringResource {
        r("movie_lists_subtitle", "Organize your movie watchlists and collections")
    }

    /// Quick Collections
    public static var movieListsQuickCollections: LocalizedStringResource {
        r("movie_lists_quick_collections", "Watchlists")
    }

    /// Wishlist
    public static var movieListsWishlistTitle: LocalizedStringResource {
        r("movie_lists_wishlist_title", "Wishlist")
    }

    /// Movies you want to watch
    public static var movieListsWishlistSubtitle: LocalizedStringResource {
        r("movie_lists_wishlist_subtitle", "Movies you want to watch")
    }

    /// Watched
    public static var movieListsWatchedTitle: LocalizedStringResource {
        r("movie_lists_watched_title", "Watched")
    }

    /// Movies you've seen
    public static var movieListsWatchedSubtitle: LocalizedStringResource {
        r("movie_lists_watched_subtitle", "Movies you've seen")
    }

    /// Custom Lists
    public static var movieListsCustomLists: LocalizedStringResource {
        r("movie_lists_custom_lists", "Your watchlists")
    }

    /// No Custom Lists Yet
    public static var movieListsNoCustomLists: LocalizedStringResource {
        r("movie_lists_no_custom_lists", "No watchlists of your own yet")
    }

    /// Create themed collections like "Horror Movies" or "Rom-Com Classics"
    public static var movieListsNoCustomListsSubtitle: LocalizedStringResource {
        r("movie_lists_no_custom_lists_subtitle", "Make one for a mood or a genre, like \"Horror nights\" or \"Rom-com classics\"")
    }

    /// Create Your First List
    public static var movieListsCreateFirstList: LocalizedStringResource {
        r("movie_lists_create_first_list", "Add the first watchlist")
    }

    /// Create Movie List
    public static var createMovieListTitle: LocalizedStringResource {
        r("create_movie_list_title", "Create Movie List")
    }

    /// Organize movies by theme, genre, or any criteria you want
    public static var createMovieListSubtitle: LocalizedStringResource {
        r("create_movie_list_subtitle", "Organize movies by theme, genre, or any criteria you want")
    }

    /// List Name
    public static var createMovieListNameLabel: LocalizedStringResource {
        r("create_movie_list_name_label", "List Name")
    }

    /// e.g., Horror Classics, Rom-Com Favorites
    public static var createMovieListNamePlaceholder: LocalizedStringResource {
        r("create_movie_list_name_placeholder", "e.g., Horror Classics, Rom-Com Favorites")
    }

    /// Description (Optional)
    public static var createMovieListDescriptionLabel: LocalizedStringResource {
        r("create_movie_list_description_label", "Description (Optional)")
    }

    /// Describe what this list is for...
    public static var createMovieListDescriptionPlaceholder: LocalizedStringResource {
        r("create_movie_list_description_placeholder", "Describe what this list is for...")
    }

    /// movies
    public static var movieListsMoviesCount: LocalizedStringResource {
        r("movie_lists_movies_count", "movies")
    }

    /// Loading movies...
    public static var movieListDetailLoadingMovies: LocalizedStringResource {
        r("movie_list_detail_loading_movies", "Loading movies...")
    }

    /// Delete List
    public static var movieListDetailDeleteList: LocalizedStringResource {
        r("movie_list_detail_delete_list", "Delete List")
    }

    /// This will permanently delete "%@" and cannot be undone.
    public static func movieListDetailDeleteListMessage(_ a0: String) -> LocalizedStringResource {
        r("movie_list_detail_delete_list_message", "This will permanently delete \"\(a0)\" and cannot be undone.")
    }

    /// No Movies Yet
    public static var movieListDetailNoMovies: LocalizedStringResource {
        r("movie_list_detail_no_movies", "No Movies Yet")
    }

    /// Start building your %@ by adding some movies
    public static func movieListDetailNoMoviesSubtitle(_ a0: String) -> LocalizedStringResource {
        r("movie_list_detail_no_movies_subtitle", "Start building your \(a0) by adding some movies")
    }

    /// Add Movies
    public static var movieListDetailAddMovies: LocalizedStringResource {
        r("movie_list_detail_add_movies", "Add Movies")
    }

    /// Remove from List
    public static var movieListDetailRemoveFromList: LocalizedStringResource {
        r("movie_list_detail_remove_from_list", "Remove from List")
    }

    /// Remove Movie
    public static var movieListDetailRemoveMovie: LocalizedStringResource {
        r("movie_list_detail_remove_movie", "Remove Movie")
    }

    /// Remove
    public static var movieListDetailRemove: LocalizedStringResource {
        r("movie_list_detail_remove", "Remove")
    }

    /// Remove "%@" from this list?
    public static func movieListDetailRemoveMovieMessage(_ a0: String) -> LocalizedStringResource {
        r("movie_list_detail_remove_movie_message", "Remove \"\(a0)\" from this list?")
    }

    /// Movies you want to watch someday
    public static var movieListsWishlistDescriptionFull: LocalizedStringResource {
        r("movie_lists_wishlist_description_full", "Movies you want to watch someday")
    }

    /// Movies you've already watched
    public static var movieListsWatchedDescriptionFull: LocalizedStringResource {
        r("movie_lists_watched_description_full", "Movies you've already watched")
    }

    /// Added
    public static var movieSearchRowAdded: LocalizedStringResource {
        r("movie_search_row_added", "Added")
    }

    /// Search movies to add to your list...
    public static var searchHeaderPlaceholder: LocalizedStringResource {
        r("search_header_placeholder", "Search movies to add to your list...")
    }

    /// Add Movies
    public static var searchMoviesTitle: LocalizedStringResource {
        r("search_movies_title", "Add Movies")
    }

    /// Search
    public static var commonSearch: LocalizedStringResource {
        r("common_search", "Search")
    }

    /// Searching movies...
    public static var searchMoviesSearching: LocalizedStringResource {
        r("search_movies_searching", "Searching movies...")
    }

    /// Missing authentication.
    public static var recipeErrorMissingAuth: LocalizedStringResource {
        r("recipe_error_missing_auth", "Missing authentication.")
    }

    /// Failed to add recipe: %@
    public static func recipeErrorAddRecipe(_ a0: String) -> LocalizedStringResource {
        r("recipe_error_add_recipe", "Failed to add recipe: \(a0)")
    }

    /// Failed to delete recipe: %@
    public static func recipeErrorDeleteRecipe(_ a0: String) -> LocalizedStringResource {
        r("recipe_error_delete_recipe", "Failed to delete recipe: \(a0)")
    }

    /// Loading...
    public static var commonLoading: LocalizedStringResource {
        r("common_loading", "Loading...")
    }

    /// %d of %d completed
    public static func shoppingCategoryCompletedItems(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("shopping_category_completed_items", "\(a0) of \(a1) completed")
    }

    /// Sign In
    public static var authSignInTitle: LocalizedStringResource {
        r("auth_sign_in_title", "Sign In")
    }

    /// Create Account
    public static var authCreateAccountTitle: LocalizedStringResource {
        r("auth_create_account_title", "Create Account")
    }

    /// Password looks good!
    public static var authPasswordValid: LocalizedStringResource {
        r("auth_password_valid", "Password looks good!")
    }

    /// Password should be at least 8 characters
    public static var authPasswordTooShort: LocalizedStringResource {
        r("auth_password_too_short", "Password should be at least 8 characters")
    }

    /// Please enter password first
    public static var authConfirmPasswordEmpty: LocalizedStringResource {
        r("auth_confirm_password_empty", "Please enter password first")
    }

    /// Passwords match!
    public static var authPasswordsMatch: LocalizedStringResource {
        r("auth_passwords_match", "Passwords match!")
    }

    /// Passwords don't match
    public static var authPasswordsMismatch: LocalizedStringResource {
        r("auth_passwords_mismatch", "Passwords don't match")
    }

    /// Welcome to %@
    public static var authWelcomeTitle: LocalizedStringResource {
        r("auth_welcome_title", "Welcome to \(appNameText)")
    }

    /// Your home, together
    public static var authHeroTitle: LocalizedStringResource {
        r("auth_hero_title", "Your home, together")
    }

    /// Chores, shopping, plans and money, with everyone at home.
    public static var authHeroSubtitle: LocalizedStringResource {
        r("auth_hero_subtitle", "Chores, shopping, plans and money, with everyone at home.")
    }

    /// Dishes done
    public static var authPreviewChore: LocalizedStringResource {
        r("auth_preview_chore", "Dishes done")
    }

    /// Oat milk
    public static var authPreviewShopping: LocalizedStringResource {
        r("auth_preview_shopping", "Oat milk")
    }

    /// Pasta at 7
    public static var authPreviewDinner: LocalizedStringResource {
        r("auth_preview_dinner", "Pasta at 7")
    }

    /// Movie night
    public static var authPreviewMovie: LocalizedStringResource {
        r("auth_preview_movie", "Movie night")
    }

    /// By continuing you agree to the [Terms](https://walhallaa.com/nestzone-privacy-terms#terms) and [Privacy Policy](https://walhallaa.com/nestzone-privacy-terms).
    public static var authLegal: LocalizedStringResource {
        r("auth_legal", "By continuing you agree to the [Terms](https://walhallaa.com/nestzone-privacy-terms#terms) and [Privacy Policy](https://walhallaa.com/nestzone-privacy-terms).")
    }

    /// Sign in to continue ✨
    public static var authSignInSubtitle: LocalizedStringResource {
        r("auth_sign_in_subtitle", "Sign in to continue ✨")
    }

    /// Create your account ✨
    public static var authCreateAccountSubtitle: LocalizedStringResource {
        r("auth_create_account_subtitle", "Create your account ✨")
    }

    /// Login
    public static var authLoginButton: LocalizedStringResource {
        r("auth_login_button", "Login")
    }

    /// Sign Up
    public static var authSignUpButton: LocalizedStringResource {
        r("auth_sign_up_button", "Sign Up")
    }

    /// Full Name
    public static var authFullNameLabel: LocalizedStringResource {
        r("auth_full_name_label", "Full Name")
    }

    /// Enter your full name
    public static var authFullNamePlaceholder: LocalizedStringResource {
        r("auth_full_name_placeholder", "Enter your full name")
    }

    /// Email
    public static var authEmailLabel: LocalizedStringResource {
        r("auth_email_label", "Email")
    }

    /// Enter your email
    public static var authEmailPlaceholder: LocalizedStringResource {
        r("auth_email_placeholder", "Enter your email")
    }

    /// Password
    public static var authPasswordLabel: LocalizedStringResource {
        r("auth_password_label", "Password")
    }

    /// Enter your password
    public static var authPasswordPlaceholder: LocalizedStringResource {
        r("auth_password_placeholder", "Enter your password")
    }

    /// Confirm Password
    public static var authConfirmPasswordLabel: LocalizedStringResource {
        r("auth_confirm_password_label", "Confirm Password")
    }

    /// Confirm your password
    public static var authConfirmPasswordPlaceholder: LocalizedStringResource {
        r("auth_confirm_password_placeholder", "Confirm your password")
    }

    /// Create Account
    public static var authCreateAccountButton: LocalizedStringResource {
        r("auth_create_account_button", "Create Account")
    }

    /// Let's set up your household
    public static var homeSetupSubtitle: LocalizedStringResource {
        r("home_setup_subtitle", "Let's set up your household")
    }

    /// Create New Home
    public static var homeSetupCreateHomeTitle: LocalizedStringResource {
        r("home_setup_create_home_title", "Create New Home")
    }

    /// Start fresh and invite family members
    public static var homeSetupCreateHomeSubtitle: LocalizedStringResource {
        r("home_setup_create_home_subtitle", "Start fresh and invite family members")
    }

    /// Join Existing Home
    public static var homeSetupJoinHomeTitle: LocalizedStringResource {
        r("home_setup_join_home_title", "Join Existing Home")
    }

    /// Use an invite code from a family member
    public static var homeSetupJoinHomeSubtitle: LocalizedStringResource {
        r("home_setup_join_home_subtitle", "Use an invite code from a family member")
    }

    /// Set up your shared living space
    public static var createHomeSubtitle: LocalizedStringResource {
        r("create_home_subtitle", "Set up your shared living space")
    }

    /// Home Name
    public static var createHomeNameLabel: LocalizedStringResource {
        r("create_home_name_label", "Home Name")
    }

    /// Enter home name
    public static var createHomeNamePlaceholder: LocalizedStringResource {
        r("create_home_name_placeholder", "Enter home name")
    }

    /// Address (Optional)
    public static var createHomeAddressLabel: LocalizedStringResource {
        r("create_home_address_label", "Address (Optional)")
    }

    /// Enter home address
    public static var createHomeAddressPlaceholder: LocalizedStringResource {
        r("create_home_address_placeholder", "Enter home address")
    }

    /// Create Home
    public static var createHomeButton: LocalizedStringResource {
        r("create_home_button", "Create Home")
    }

    /// Home Created!
    public static var createHomeSuccessMessage: LocalizedStringResource {
        r("create_home_success_message", "Home Created!")
    }

    /// Home name cannot be empty
    public static var homeManagementHomeNameEmpty: LocalizedStringResource {
        r("home_management_home_name_empty", "Home name cannot be empty")
    }

    /// Invite code cannot be empty
    public static var homeManagementInviteCodeEmpty: LocalizedStringResource {
        r("home_management_invite_code_empty", "Invite code cannot be empty")
    }

    /// Invalid invite code
    public static var homeManagementInvalidInviteCode: LocalizedStringResource {
        r("home_management_invalid_invite_code", "Invalid invite code")
    }

    /// You're already a member of this home
    public static var homeManagementAlreadyMember: LocalizedStringResource {
        r("home_management_already_member", "You're already a member of this home")
    }

    /// Invite Code
    public static var joinHomeInviteCodeLabel: LocalizedStringResource {
        r("join_home_invite_code_label", "Invite Code")
    }

    /// Enter invite code
    public static var joinHomeInviteCodePlaceholder: LocalizedStringResource {
        r("join_home_invite_code_placeholder", "Enter invite code")
    }

    /// Join Home
    public static var joinHomeButton: LocalizedStringResource {
        r("join_home_button", "Join Home")
    }

    /// Joined Home!
    public static var joinHomeSuccessMessage: LocalizedStringResource {
        r("join_home_success_message", "Joined Home!")
    }

    /// Let's Get Started
    public static var noHomesGetStartedTitle: LocalizedStringResource {
        r("no_homes_get_started_title", "Let's Get Started")
    }

    /// Select Your Home
    public static var homeSelectionTitle: LocalizedStringResource {
        r("home_selection_title", "Select Your Home")
    }

    /// Choose which home you want to manage
    public static var homeSelectionSubtitle: LocalizedStringResource {
        r("home_selection_subtitle", "Choose which home you want to manage")
    }

    /// Switch Home
    public static var homeSelectionSwitchTitle: LocalizedStringResource {
        r("home_selection_switch_title", "Switch Home")
    }

    /// Manage Home
    public static var manageHomesButton: LocalizedStringResource {
        r("manage_homes_button", "Manage Home")
    }

    /// Select a different home to manage
    public static var homeSelectionSwitchSubtitle: LocalizedStringResource {
        r("home_selection_switch_subtitle", "Select a different home to manage")
    }

    /// Join Another Home
    public static var joinAnotherHomeButton: LocalizedStringResource {
        r("join_another_home_button", "Join Another Home")
    }

    /// Done
    public static var commonDoneButton: LocalizedStringResource {
        r("common_done_button", "Done")
    }

    /// Your Name
    public static var profileNameTitle: LocalizedStringResource {
        r("profile_name_title", "Your Name")
    }

    /// Enter your name
    public static var profileNamePlaceholder: LocalizedStringResource {
        r("profile_name_placeholder", "Enter your name")
    }

    /// Apple only shares your name the first time you sign in, so you may need to set it here.
    public static var profileNameFootnote: LocalizedStringResource {
        r("profile_name_footnote", "Apple only shares your name the first time you sign in, so you may need to set it here.")
    }

    /// Add your name
    public static var profileNameAdd: LocalizedStringResource {
        r("profile_name_add", "Add your name")
    }

    /// What should your housemates call you?
    public static var nameAskTitle: LocalizedStringResource {
        r("name_ask_title", "What should your housemates call you?")
    }

    /// Your name
    public static var nameAskField: LocalizedStringResource {
        r("name_ask_field", "Your name")
    }

    /// Continue
    public static var nameAskContinue: LocalizedStringResource {
        r("name_ask_continue", "Continue")
    }

    /// Later
    public static var nameAskLater: LocalizedStringResource {
        r("name_ask_later", "Later")
    }

    /// Your housemates see you as “Someone”
    public static var nameReminderLine: LocalizedStringResource {
        r("name_reminder_line", "Your housemates see you as “Someone”")
    }

    /// Save
    public static var commonSave: LocalizedStringResource {
        r("common_save", "Save")
    }

    /// Basic
    public static var themeBasic: LocalizedStringResource {
        r("theme_basic", "Basic")
    }

    /// Cyberpunk
    public static var themeCyberpunk: LocalizedStringResource {
        r("theme_cyberpunk", "Cyberpunk")
    }

    /// RetroWave
    public static var themeRetrowave: LocalizedStringResource {
        r("theme_retrowave", "RetroWave")
    }

    /// Neon Night
    public static var themeNeonNight: LocalizedStringResource {
        r("theme_neon_night", "Neon Night")
    }

    /// Deep Ocean
    public static var themeDeepOcean: LocalizedStringResource {
        r("theme_deep_ocean", "Deep Ocean")
    }

    /// Leave this home?
    public static var homeLeaveConfirmTitle: LocalizedStringResource {
        r("home_leave_confirm_title", "Leave this home?")
    }

    /// Leave Home
    public static var homeLeaveConfirmAction: LocalizedStringResource {
        r("home_leave_confirm_action", "Leave Home")
    }

    /// You'll lose access to everything shared in %@.
    public static func homeLeaveConfirmMessage(_ a0: String) -> LocalizedStringResource {
        r("home_leave_confirm_message", "You'll lose access to everything shared in \(a0).")
    }

    /// Delete this home?
    public static var homeDeleteConfirmTitle: LocalizedStringResource {
        r("home_delete_confirm_title", "Delete this home?")
    }

    /// Delete Home
    public static var homeDeleteConfirmAction: LocalizedStringResource {
        r("home_delete_confirm_action", "Delete Home")
    }

    /// You're the last member of %@. Leaving deletes it and everything in it: tasks, notes, lists...
    public static func homeDeleteConfirmMessage(_ a0: String) -> LocalizedStringResource {
        r("home_delete_confirm_message", "You're the last member of \(a0). Leaving deletes it and everything in it: tasks, notes, lists, recipes and messages. This can't be undone.")
    }

    /// Members
    public static var homeMembersLabel: LocalizedStringResource {
        r("home_members_label", "Members")
    }

    /// Invite code copied
    public static var homeInviteCodeCopied: LocalizedStringResource {
        r("home_invite_code_copied", "Invite code copied")
    }

    /// Try Again
    public static var commonRetry: LocalizedStringResource {
        r("common_retry", "Try Again")
    }

    /// Switch
    public static var homeSwitchAction: LocalizedStringResource {
        r("home_switch_action", "Switch")
    }

    /// Tasks
    public static var homeTasksTitle: LocalizedStringResource {
        r("home_tasks_title", "Tasks")
    }

    /// Nothing to do
    public static var homeTasksEmptyTitle: LocalizedStringResource {
        r("home_tasks_empty_title", "Nothing to do")
    }

    /// When someone adds a task it shows up here.
    public static var homeTasksEmptyMessage: LocalizedStringResource {
        r("home_tasks_empty_message", "When someone adds a task it shows up here.")
    }

    /// Low
    public static var tasksPriorityLow: LocalizedStringResource {
        r("tasks_priority_low", "Low")
    }

    /// Medium
    public static var tasksPriorityMedium: LocalizedStringResource {
        r("tasks_priority_medium", "Medium")
    }

    /// High
    public static var tasksPriorityHigh: LocalizedStringResource {
        r("tasks_priority_high", "High")
    }

    /// Toggle done
    public static var tasksToggleAction: LocalizedStringResource {
        r("tasks_toggle_action", "Toggle done")
    }

    /// To do
    public static var tasksFilterOpen: LocalizedStringResource {
        r("tasks_filter_open", "To do")
    }

    /// Done
    public static var tasksFilterDone: LocalizedStringResource {
        r("tasks_filter_done", "Done")
    }

    /// All
    public static var tasksFilterAll: LocalizedStringResource {
        r("tasks_filter_all", "All")
    }

    /// New task
    public static var tasksComposeTitle: LocalizedStringResource {
        r("tasks_compose_title", "New task")
    }

    /// Deleted “%@”
    public static func tasksTaskDeleted(_ a0: String) -> LocalizedStringResource {
        r("tasks_task_deleted", "Deleted “\(a0)”")
    }

    /// Finished in the last %lld days. Older and archived chores still count towards contributi...
    public static func tasksDoneWindowNote(_ a0: Int) -> LocalizedStringResource {
        r(
            "tasks_done_window_note",
            "Finished in the last \(a0) days. Older ones move to the Archive, and you can put one there sooner. Either way it still counts towards contributions."
        )
    }

    /// Everything to do, plus what was finished in the last %lld days. Older and archived chores...
    public static func tasksAllWindowNote(_ a0: Int) -> LocalizedStringResource {
        r(
            "tasks_all_window_note",
            "Everything to do, plus what was finished in the last \(a0) days. Older ones are in the Archive and still count."
        )
    }

    /// Nothing finished lately
    public static var tasksDoneEmptyTitle: LocalizedStringResource {
        r("tasks_done_empty_title", "Nothing finished lately")
    }

    /// Chores you tick off land here. Older ones are in History.
    public static var tasksDoneEmptyMessage: LocalizedStringResource {
        r("tasks_done_empty_message", "Chores you tick off land here. Older ones are in History.")
    }

    /// Archived “%@”
    public static func tasksTaskArchived(_ a0: String) -> LocalizedStringResource {
        r("tasks_task_archived", "Archived “\(a0)”")
    }

    /// Archive
    public static var tasksArchiveAction: LocalizedStringResource {
        r("tasks_archive_action", "Archive")
    }

    /// Put back
    public static var taskArchiveRestoreAction: LocalizedStringResource {
        r("task_archive_restore_action", "Put back")
    }

    /// Archive
    public static var tasksArchiveButton: LocalizedStringResource {
        r("tasks_archive_button", "Archive")
    }

    /// Archive
    public static var taskArchiveScreenTitle: LocalizedStringResource {
        r("task_archive_screen_title", "Archive")
    }

    /// Chores finished more than %lld days ago. They still count towards contributions. Deleti...
    public static func taskArchiveNote(_ a0: Int) -> LocalizedStringResource {
        r(
            "task_archive_note",
            "Chores finished more than \(a0) days ago, plus any you put away early. They still count towards contributions. Deleting one is the only thing that changes that."
        )
    }

    /// Nothing here yet
    public static var taskArchiveEmptyTitle: LocalizedStringResource {
        r("task_archive_empty_title", "Nothing here yet")
    }

    /// Finished chores move here %lld days after you tick them off.
    public static func taskArchiveEmptyMessage(_ a0: Int) -> LocalizedStringResource {
        r("task_archive_empty_message", "Finished chores move here \(a0) days after you tick them off.")
    }

    /// Delete “%@” for good?
    public static func taskArchiveDeleteTitle(_ a0: String) -> LocalizedStringResource {
        r("task_archive_delete_title", "Delete “\(a0)” for good?")
    }

    /// This also removes your credit for finishing it, so the contribution split will change. It...
    public static var taskArchiveDeleteMessageMine: LocalizedStringResource {
        r(
            "task_archive_delete_message_mine",
            "This also removes your credit for finishing it, so the contribution split will change. It can't be undone."
        )
    }

    /// This also removes %@'s credit for finishing it, so the contribution split will change. It...
    public static func taskArchiveDeleteMessageOther(_ a0: String) -> LocalizedStringResource {
        r(
            "task_archive_delete_message_other",
            "This also removes \(a0)'s credit for finishing it, so the contribution split will change. It can't be undone."
        )
    }

    /// This also removes it from the contribution split. It can't be undone.
    public static var taskArchiveDeleteMessageUnattributed: LocalizedStringResource {
        r(
            "task_archive_delete_message_unattributed",
            "This also removes it from the contribution split. It can't be undone."
        )
    }

    /// Showing the %lld most recent.
    public static func taskArchiveTruncated(_ a0: Int) -> LocalizedStringResource {
        r("task_archive_truncated", "Showing the \(a0) most recent.")
    }

    /// What needs doing?
    public static var tasksTitleLabel: LocalizedStringResource {
        r("tasks_title_label", "What needs doing?")
    }

    /// Details
    public static var tasksDetailsLabel: LocalizedStringResource {
        r("tasks_details_label", "Details")
    }

    /// Assign to
    public static var tasksAssigneeLabel: LocalizedStringResource {
        r("tasks_assignee_label", "Assign to")
    }

    /// Anyone
    public static var tasksAssigneeNone: LocalizedStringResource {
        r("tasks_assignee_none", "Anyone")
    }

    /// Due date
    public static var tasksDueDateLabel: LocalizedStringResource {
        r("tasks_due_date_label", "Due date")
    }

    /// Priority
    public static var tasksPriorityLabel: LocalizedStringResource {
        r("tasks_priority_label", "Priority")
    }

    /// Type
    public static var tasksKindLabel: LocalizedStringResource {
        r("tasks_kind_label", "Type")
    }

    /// Tasks
    public static var tasksScreenTitle: LocalizedStringResource {
        r("tasks_screen_title", "Tasks")
    }

    /// Cleaning
    public static var tasksKindCleaning: LocalizedStringResource {
        r("tasks_kind_cleaning", "Cleaning")
    }

    /// Shopping
    public static var tasksKindShopping: LocalizedStringResource {
        r("tasks_kind_shopping", "Shopping")
    }

    /// Maintenance
    public static var tasksKindMaintenance: LocalizedStringResource {
        r("tasks_kind_maintenance", "Maintenance")
    }

    /// General
    public static var tasksKindGeneral: LocalizedStringResource {
        r("tasks_kind_general", "General")
    }

    /// See all
    public static var commonSeeAll: LocalizedStringResource {
        r("common_see_all", "See all")
    }

    /// Edit
    public static var commonEdit: LocalizedStringResource {
        r("common_edit", "Edit")
    }

    /// Remove
    public static var commonRemove: LocalizedStringResource {
        r("common_remove", "Remove")
    }

    /// You're offline
    public static var commonOfflineTitle: LocalizedStringResource {
        r("common_offline_title", "You're offline")
    }

    /// You'll need to sign in with Apple again to get back in.
    public static var settingsLogoutConfirmMessage: LocalizedStringResource {
        r("settings_logout_confirm_message", "You'll need to sign in with Apple again to get back in.")
    }

    /// Your name
    public static var settingsEditNameTitle: LocalizedStringResource {
        r("settings_edit_name_title", "Your name")
    }

    /// This is how the rest of your household sees you.
    public static var settingsEditNameMessage: LocalizedStringResource {
        r("settings_edit_name_message", "This is how the rest of your household sees you.")
    }

    /// Themes tint the app. Surfaces stay glass so they pick up what's behind them.
    public static var settingsAppearanceThemeFooter: LocalizedStringResource {
        r("settings_appearance_theme_footer", "Themes tint the app. Surfaces stay glass so they pick up what's behind them.")
    }

    /// Allow mature titles
    public static var settingsAdultTitlesTitle: LocalizedStringResource {
        r("settings_adult_titles_title", "Allow mature titles")
    }

    /// Includes adult results when browsing movies.
    public static var settingsAdultTitlesFooter: LocalizedStringResource {
        r("settings_adult_titles_footer", "Includes adult results when browsing movies.")
    }

    /// You
    public static var notesAuthorYou: LocalizedStringResource {
        r("notes_author_you", "You")
    }

    /// Member
    public static var notesAuthorMember: LocalizedStringResource {
        r("notes_author_member", "Member")
    }

    /// Unknown
    public static var notesAuthorUnknown: LocalizedStringResource {
        r("notes_author_unknown", "Unknown")
    }

    /// Delete this note?
    public static var notesDeleteConfirmTitle: LocalizedStringResource {
        r("notes_delete_confirm_title", "Delete this note?")
    }

    /// It disappears for everyone in the home.
    public static var notesDeleteConfirmMessage: LocalizedStringResource {
        r("notes_delete_confirm_message", "It disappears for everyone in the home.")
    }

    /// New note
    public static var notesComposeTitle: LocalizedStringResource {
        r("notes_compose_title", "New note")
    }

    /// Edit note
    public static var notesEditTitle: LocalizedStringResource {
        r("notes_edit_title", "Edit note")
    }

    /// What's on your mind?
    public static var notesComposePlaceholder: LocalizedStringResource {
        r("notes_compose_placeholder", "What's on your mind?")
    }

    /// Colour
    public static var notesColorLabel: LocalizedStringResource {
        r("notes_color_label", "Colour")
    }

    /// Search notes
    public static var notesSearchPlaceholder: LocalizedStringResource {
        r("notes_search_placeholder", "Search notes")
    }

    /// Coming soon
    public static var hubComingSoon: LocalizedStringResource {
        r("hub_coming_soon", "Coming soon")
    }

    /// Nothing on the list
    public static var shoppingEmptyTitle: LocalizedStringResource {
        r("shopping_empty_title", "Nothing on the list")
    }

    /// Add the first thing you need.
    public static var shoppingEmptyMessage: LocalizedStringResource {
        r("shopping_empty_message", "Add the first thing you need.")
    }

    /// Add an item
    public static var shoppingAddPlaceholder: LocalizedStringResource {
        r("shopping_add_placeholder", "Add an item")
    }

    /// Bought
    public static var shoppingPurchasedSection: LocalizedStringResource {
        r("shopping_purchased_section", "Bought")
    }

    /// Clear bought
    public static var shoppingClearPurchased: LocalizedStringResource {
        r("shopping_clear_purchased", "Clear bought")
    }

    /// Qty
    public static var shoppingQuantityLabel: LocalizedStringResource {
        r("shopping_quantity_label", "Qty")
    }

    /// Ingredients
    public static var recipesDetailIngredientsTitle: LocalizedStringResource {
        r("recipes_detail_ingredients_title", "Ingredients")
    }

    /// Steps
    public static var recipesDetailStepsTitle: LocalizedStringResource {
        r("recipes_detail_steps_title", "Steps")
    }

    /// Start cooking
    public static var recipesDetailStartCooking: LocalizedStringResource {
        r("recipes_detail_start_cooking", "Start cooking")
    }

    /// Start preparing
    public static var recipesDetailStartPreparing: LocalizedStringResource {
        r("recipes_detail_start_preparing", "Start preparing")
    }


    /// Remove all
    public static var shoppingRemoveAll: LocalizedStringResource {
        r("shopping_remove_all", "Remove all")
    }

    /// Remove %lld items?
    public static func shoppingClearGroupTitle(_ a0: Int) -> LocalizedStringResource {
        r("shopping_clear_group_title", "Remove \(a0) items?")
    }

    /// Everything under “%@” leaves the list, bought or not.
    public static func shoppingClearGroupMessage(_ a0: String) -> LocalizedStringResource {
        r("shopping_clear_group_message", "Everything under “\(a0)” leaves the list, bought or not.")
    }

// MARK: - Dinner

    /// How are you deciding?
    public static var dinnerRouteTitle: LocalizedStringResource {
        r("dinner_route_title", "How are you deciding?")
    }

    /// Set it now
    public static var dinnerRouteSet: LocalizedStringResource {
        r("dinner_route_set", "Set it now")
    }

    /// Decide for the household, no vote.
    public static var dinnerRouteSetSubtitle: LocalizedStringResource {
        r("dinner_route_set_subtitle", "Decide for the household, no vote.")
    }

    /// Ask everyone
    public static var dinnerRouteVote: LocalizedStringResource {
        r("dinner_route_vote", "Ask everyone")
    }

    /// Put a few options up and let the house pick.
    public static var dinnerRouteVoteSubtitle: LocalizedStringResource {
        r("dinner_route_vote_subtitle", "Put a few options up and let the house pick.")
    }

    /// Dinner round
    public static var dinnerRoundTitle: LocalizedStringResource {
        r("dinner_round_title", "Dinner round")
    }

    /// Pick what goes on the ballot
    public static var dinnerRoundPickCandidates: LocalizedStringResource {
        r("dinner_round_pick_candidates", "Pick what goes on the ballot")
    }

    /// Start the round
    public static var dinnerRoundStart: LocalizedStringResource {
        r("dinner_round_start", "Start the round")
    }

    /// %lld on the ballot
    public static func dinnerRoundSelected(_ a0: Int) -> LocalizedStringResource {
        r("dinner_round_selected", "\(a0) on the ballot")
    }

    /// Pick at least two
    public static var dinnerRoundNeedsTwo: LocalizedStringResource {
        r("dinner_round_needs_two", "Pick at least two")
    }

    /// Add
    public static var dinnerRoundAddCustom: LocalizedStringResource {
        r("dinner_round_add_custom", "Add")
    }

    /// A round is already running
    public static var dinnerRoundOpen: LocalizedStringResource {
        r("dinner_round_open", "A round is already running")
    }

    /// Open it to cast your vote.
    public static var dinnerRoundOpenHint: LocalizedStringResource {
        r("dinner_round_open_hint", "Open it to cast your vote.")
    }


    /// Something else
    public static var dinnerSourceCustom: LocalizedStringResource {
        r("dinner_source_custom", "Something else")
    }

    /// What are you making?
    public static var dinnerCustomLabel: LocalizedStringResource {
        r("dinner_custom_label", "What are you making?")
    }

    /// Leftovers, pasta, whatever's in the fridge
    public static var dinnerCustomPlaceholder: LocalizedStringResource {
        r("dinner_custom_placeholder", "Leftovers, pasta, whatever's in the fridge")
    }


    /// Your recipes
    public static var dinnerSourceSaved: LocalizedStringResource {
        r("dinner_source_saved", "Your recipes")
    }

    /// Explore
    public static var dinnerSourceExplore: LocalizedStringResource {
        r("dinner_source_explore", "Explore")
    }

    /// Dinner is already decided
    public static var dinnerAlreadyDecided: LocalizedStringResource {
        r("dinner_already_decided", "Dinner is already decided")
    }

    /// Choosing again replaces it.
    public static var dinnerAlreadyDecidedHint: LocalizedStringResource {
        r("dinner_already_decided_hint", "Choosing again replaces it.")
    }

    /// All
    public static var dinnerFilterAll: LocalizedStringResource {
        r("dinner_filter_all", "All")
    }


    /// Tonight
    public static var dinnerTonightTitle: LocalizedStringResource {
        r("dinner_tonight_title", "Tonight")
    }
    /// What's for dinner?
    public static var dinnerEmptyTitle: LocalizedStringResource {
        r("dinner_empty_title", "What's for dinner?")
    }
    /// Cook something, order in, or go out.
    public static var dinnerEmptySubtitle: LocalizedStringResource {
        r("dinner_empty_subtitle", "Cook something, order in, or go out.")
    }
    /// Decide dinner
    public static var dinnerDecideButton: LocalizedStringResource {
        r("dinner_decide_button", "Decide dinner")
    }
    /// Change
    public static var dinnerChangeButton: LocalizedStringResource {
        r("dinner_change_button", "Change")
    }
    /// Clear dinner
    public static var dinnerClearButton: LocalizedStringResource {
        r("dinner_clear_button", "Clear dinner")
    }
    /// Cook at home
    public static var dinnerKindCook: LocalizedStringResource {
        r("dinner_kind_cook", "Cook at home")
    }
    /// Order in
    public static var dinnerKindOrder: LocalizedStringResource {
        r("dinner_kind_order", "Order in")
    }
    /// Go out
    public static var dinnerKindOut: LocalizedStringResource {
        r("dinner_kind_out", "Go out")
    }
    /// Pick something from your recipes
    public static var dinnerKindCookSubtitle: LocalizedStringResource {
        r("dinner_kind_cook_subtitle", "Pick something from your recipes")
    }
    /// Pick a cuisine, and where from
    public static var dinnerKindOrderSubtitle: LocalizedStringResource {
        r("dinner_kind_order_subtitle", "Pick a cuisine, and where from")
    }
    /// Pick a cuisine, and where to
    public static var dinnerKindOutSubtitle: LocalizedStringResource {
        r("dinner_kind_out_subtitle", "Pick a cuisine, and where to")
    }
    /// Choose a cuisine
    public static var dinnerChooseCuisine: LocalizedStringResource {
        r("dinner_choose_cuisine", "Choose a cuisine")
    }
    /// Choose a recipe
    public static var dinnerChooseRecipe: LocalizedStringResource {
        r("dinner_choose_recipe", "Choose a recipe")
    }
    /// Where from
    public static var dinnerPlaceOrder: LocalizedStringResource {
        r("dinner_place_order", "Where from")
    }
    /// Where to
    public static var dinnerPlaceOut: LocalizedStringResource {
        r("dinner_place_out", "Where to")
    }
    /// Optional
    public static var dinnerPlacePlaceholder: LocalizedStringResource {
        r("dinner_place_placeholder", "Optional")
    }
    /// That's dinner
    public static var dinnerSetButton: LocalizedStringResource {
        r("dinner_set_button", "That's dinner")
    }
    /// No recipes saved yet
    public static var dinnerNoRecipes: LocalizedStringResource {
        r("dinner_no_recipes", "No recipes saved yet")
    }
    /// Ordering in
    public static var dinnerOrderingIn: LocalizedStringResource {
        r("dinner_ordering_in", "Ordering in")
    }
    /// Going out
    public static var dinnerGoingOut: LocalizedStringResource {
        r("dinner_going_out", "Going out")
    }
    /// Plan for tonight
    public static var recipesDetailPlanTonight: LocalizedStringResource {
        r("recipes_detail_plan_tonight", "Plan for tonight")
    }
    /// On tonight's menu
    public static var recipesDetailPlannedTonight: LocalizedStringResource {
        r("recipes_detail_planned_tonight", "On tonight's menu")
    }
    /// Turkish
    public static var cuisineTurkish: LocalizedStringResource {
        r("cuisine_turkish", "Turkish")
    }
    /// Italian
    public static var cuisineItalian: LocalizedStringResource {
        r("cuisine_italian", "Italian")
    }
    /// Chinese
    public static var cuisineChinese: LocalizedStringResource {
        r("cuisine_chinese", "Chinese")
    }
    /// Japanese
    public static var cuisineJapanese: LocalizedStringResource {
        r("cuisine_japanese", "Japanese")
    }
    /// Indian
    public static var cuisineIndian: LocalizedStringResource {
        r("cuisine_indian", "Indian")
    }
    /// Mexican
    public static var cuisineMexican: LocalizedStringResource {
        r("cuisine_mexican", "Mexican")
    }
    /// Thai
    public static var cuisineThai: LocalizedStringResource {
        r("cuisine_thai", "Thai")
    }
    /// Mediterranean
    public static var cuisineMediterranean: LocalizedStringResource {
        r("cuisine_mediterranean", "Mediterranean")
    }
    /// American
    public static var cuisineAmerican: LocalizedStringResource {
        r("cuisine_american", "American")
    }
    /// Korean
    public static var cuisineKorean: LocalizedStringResource {
        r("cuisine_korean", "Korean")
    }
    /// Seafood
    public static var cuisineSeafood: LocalizedStringResource {
        r("cuisine_seafood", "Seafood")
    }
    /// Something else
    public static var cuisineOther: LocalizedStringResource {
        r("cuisine_other", "Something else")
    }


    /// Add the missing %lld
    public static func recipesDetailAddMissing(_ a0: Int) -> LocalizedStringResource {
        r("recipes_detail_add_missing", "Add the missing \(a0)")
    }

    /// %1$lld of %2$lld already on your list
    public static func recipesDetailOnListCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("recipes_detail_on_list_count", "\(a0) of \(a1) already on your list")
    }

    /// Go to shopping list
    public static var recipesDetailGoToList: LocalizedStringResource {
        r("recipes_detail_go_to_list", "Go to shopping list")
    }

    /// %lld items added
    public static func recipesDetailAddedCount(_ a0: Int) -> LocalizedStringResource {
        r("recipes_detail_added_count", "\(a0) items added")
    }

    /// Everything is on the list
    public static var recipesDetailAllOnList: LocalizedStringResource {
        r("recipes_detail_all_on_list", "Everything is on the list")
    }

    /// Set it now
    public static var dinnerSetDirectly: LocalizedStringResource {
        r("dinner_set_directly", "Set it now")
    }

    /// Decide for the household, no vote.
    public static var dinnerSetDirectlyHint: LocalizedStringResource {
        r("dinner_set_directly_hint", "Decide for the household, no vote.")
    }

    /// Add to shopping list
    public static var recipesDetailAddToShopping: LocalizedStringResource {
        r("recipes_detail_add_to_shopping", "Add to shopping list")
    }

    /// Added to the list
    public static var recipesDetailAddedToShopping: LocalizedStringResource {
        r("recipes_detail_added_to_shopping", "Added to the list")
    }

    /// Already on the list
    public static var recipesDetailAlreadyOnList: LocalizedStringResource {
        r("recipes_detail_already_on_list", "Already on the list")
    }

    /// For %@
    public static func shoppingForRecipe(_ a0: String) -> LocalizedStringResource {
        r("shopping_for_recipe", "For \(a0)")
    }

    /// Servings
    public static var recipesNewRecipeServingsPicker: LocalizedStringResource {
        r("recipes_new_recipe_servings_picker", "Servings")
    }

    /// New recipe
    public static var recipesComposeTitle: LocalizedStringResource {
        r("recipes_compose_title", "New recipe")
    }

    /// Description
    public static var recipesComposeSummaryLabel: LocalizedStringResource {
        r("recipes_compose_summary_label", "Description")
    }

    /// Add ingredient
    public static var recipesComposeAddIngredient: LocalizedStringResource {
        r("recipes_compose_add_ingredient", "Add ingredient")
    }

    /// Add step
    public static var recipesComposeAddStep: LocalizedStringResource {
        r("recipes_compose_add_step", "Add step")
    }

    /// Tags
    public static var recipesComposeTagsLabel: LocalizedStringResource {
        r("recipes_compose_tags_label", "Tags")
    }

    /// Prep time
    public static var recipesNewRecipePrepTimePicker: LocalizedStringResource {
        r("recipes_new_recipe_prep_time_picker", "Prep time")
    }

    /// Cook time
    public static var recipesNewRecipeCookTimePicker: LocalizedStringResource {
        r("recipes_new_recipe_cook_time_picker", "Cook time")
    }

    /// Search movies
    public static var moviesSearchPlaceholder: LocalizedStringResource {
        r("movies_search_placeholder", "Search movies")
    }

    /// Add to list
    public static var moviesAddToList: LocalizedStringResource {
        r("movies_add_to_list", "Add to list")
    }

    /// On a list
    public static var moviesInList: LocalizedStringResource {
        r("movies_in_list", "On a list")
    }

    /// Nothing here yet
    public static var moviesEmptyListTitle: LocalizedStringResource {
        r("movies_empty_list_title", "Nothing here yet")
    }

    /// Search for a film and add it to this list.
    public static var moviesEmptyListMessage: LocalizedStringResource {
        r("movies_empty_list_message", "Search for a film and add it to this list.")
    }

    /// New list
    public static var moviesNewListTitle: LocalizedStringResource {
        r("movies_new_list_title", "New list")
    }

    /// List name
    public static var moviesListNameLabel: LocalizedStringResource {
        r("movies_list_name_label", "List name")
    }

    /// The list goes away. The films stay on any other list they're on.
    public static var moviesDeleteListMessage: LocalizedStringResource {
        r("movies_delete_list_message", "The list goes away. The films stay on any other list they're on.")
    }

    /// What to watch
    public static var movienightTitle: LocalizedStringResource {
        r("movienight_title", "Movie night")
    }

    /// Start a round
    public static var movienightStart: LocalizedStringResource {
        r("movienight_start", "Start a round")
    }

    /// Swipe right if you'd watch it, left if you wouldn't.
    public static var movienightSwipeHint: LocalizedStringResource {
        r("movienight_swipe_hint", "Swipe right if you'd watch it, left if you wouldn't.")
    }

    /// Waiting for the others…
    public static var movienightWaiting: LocalizedStringResource {
        r("movienight_waiting", "Waiting for the others…")
    }

    /// Everyone said yes
    public static var movienightMatchesTitle: LocalizedStringResource {
        r("movienight_matches_title", "Everyone said yes")
    }

    /// No match yet
    public static var movienightNoMatches: LocalizedStringResource {
        r("movienight_no_matches", "No match yet")
    }

    /// Keep swiping, or add more films to the round.
    public static var movienightNoMatchesMessage: LocalizedStringResource {
        r("movienight_no_matches_message", "Keep swiping, or add more films to the round.")
    }

    /// Pick a genre
    public static var movienightPickGenre: LocalizedStringResource {
        r("movienight_pick_genre", "Pick a genre")
    }

    /// End round
    public static var movienightClosePoll: LocalizedStringResource {
        r("movienight_close_poll", "End for everyone")
    }

    /// Ending the round closes it for the whole home. Anyone still swiping stops where they are.
    public static var movienightCloseMessage: LocalizedStringResource {
        r(
            "movienight_close_message",
            "Ending the round closes it for the whole home. Anyone still swiping stops where they are."
        )
    }

    /// Everyone has finished
    public static var movienightEveryoneDone: LocalizedStringResource {
        r("movienight_everyone_done", "Everyone has finished")
    }

    /// %1$lld of %2$lld have finished
    public static func movienightFinishedCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("movienight_finished_count", "\(a0) of \(a1) have finished")
    }

    /// Previous rounds
    public static var movienightPreviousRounds: LocalizedStringResource {
        r("movienight_previous_rounds", "Previous rounds")
    }

    /// Rounding up the films…
    public static var movienightBuildingDeck: LocalizedStringResource {
        r("movienight_building_deck", "Rounding up the films…")
    }

    /// %1$lld/%2$lld
    public static func movienightPosition(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("movienight_position", "\(a0)/\(a1)")
    }

    /// Film %1$lld of %2$lld
    public static func movienightPositionLabel(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("movienight_position_label", "Film \(a0) of \(a1)")
    }

    /// Undo
    public static var movienightUndo: LocalizedStringResource {
        r("movienight_undo", "Undo")
    }

    /// Pass
    public static var movienightPass: LocalizedStringResource {
        r("movienight_pass", "Pass")
    }

    /// Would watch
    public static var movienightWouldWatch: LocalizedStringResource {
        r("movienight_would_watch", "Would watch")
    }

    /// No one agreed. Best was %1$lld of %2$lld
    public static func previousPollsClosest(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("previous_polls_closest", "No one agreed. Best was \(a0) of \(a1)")
    }

    /// Nobody swiped right on anything
    public static var previousPollsNothing: LocalizedStringResource {
        r("previous_polls_nothing", "Nobody swiped right on anything")
    }

    /// Only %1$lld of %2$lld people voted
    public static func previousPollsTurnout(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("previous_polls_turnout", "Only \(a0) of \(a1) people voted")
    }

    /// Save to a list
    public static var moviesSaveToList: LocalizedStringResource {
        r("movies_save_to_list", "Save to a list")
    }

    /// Conversation
    public static var messagesConversationUntitled: LocalizedStringResource {
        r("messages_conversation_untitled", "Conversation")
    }

    /// Message
    public static var messagesComposePlaceholder: LocalizedStringResource {
        r("messages_compose_placeholder", "Message")
    }

    /// New conversation
    public static var messagesNewConversationTitle: LocalizedStringResource {
        r("messages_new_conversation_title", "New conversation")
    }

    /// Who's in it?
    public static var messagesPickPeople: LocalizedStringResource {
        r("messages_pick_people", "Who's in it?")
    }

    public static func messagesGroupDefaultTitle(_ a0: String) -> LocalizedStringResource {
        r("messages_group_default_title", "\(a0) Chat")
    }

    public static var messagesEditingBanner: LocalizedStringResource {
        r("messages_editing_banner", "Editing message")
    }

    public static var messagesRenameTitle: LocalizedStringResource {
        r("messages_rename_title", "Rename chat")
    }

    public static var messagesRenameMessage: LocalizedStringResource {
        r("messages_rename_message", "Leave it empty to go back to the default name.")
    }

    public static var messagesRenamePlaceholder: LocalizedStringResource {
        r("messages_rename_placeholder", "Chat name")
    }

    public static var messagesNobodyToMessage: LocalizedStringResource {
        r("messages_nobody_to_message", "You're the only one here. Invite someone from Settings and they'll show up in this list.")
    }

    /// Group name (optional)
    public static var messagesGroupNameOptional: LocalizedStringResource {
        r("messages_group_name_optional", "Group name (optional)")
    }

    /// Read
    public static var messagesReadBy: LocalizedStringResource {
        r("messages_read_by", "Read")
    }

    /// We'll catch up as soon as you're back.
    public static var commonOfflineMessage: LocalizedStringResource {
        r("common_offline_message", "We'll catch up as soon as you're back.")
    }

    /// %lld members
    public static func settingsMembersCount(_ a0: Int) -> LocalizedStringResource {
        r("settings_members_count", "\(a0) members")
    }

    /// %lld recipes found
    public static func recipesExploreFilterRecipeFoundCount(_ a0: Int) -> LocalizedStringResource {
        r("recipes_explore_filter_recipe_found_count", "\(a0) recipes found")
    }

    /// No matches
    public static var notesSearchEmptyTitle: LocalizedStringResource {
        r("notes_search_empty_title", "No matches")
    }

    /// Try a different word.
    public static var notesSearchEmptyMessage: LocalizedStringResource {
        r("notes_search_empty_message", "Try a different word.")
    }

    /// Touch and hold to edit
    public static var notesEditHint: LocalizedStringResource {
        r("notes_edit_hint", "Touch and hold to edit")
    }

    /// Preview
    public static var notesPreviewLabel: LocalizedStringResource {
        r("notes_preview_label", "Preview")
    }

    /// Your note will appear here…
    public static var notesPreviewPlaceholder: LocalizedStringResource {
        r("notes_preview_placeholder", "Your note will appear here…")
    }

    /// Now
    public static var notesPreviewNow: LocalizedStringResource {
        r("notes_preview_now", "Now")
    }

    /// Sunny Yellow
    public static var notesColorYellow: LocalizedStringResource {
        r("notes_color_yellow", "Sunny Yellow")
    }

    /// Vibrant Orange
    public static var notesColorOrange: LocalizedStringResource {
        r("notes_color_orange", "Vibrant Orange")
    }

    /// Sweet Pink
    public static var notesColorPink: LocalizedStringResource {
        r("notes_color_pink", "Sweet Pink")
    }

    /// Warm Red
    public static var notesColorRed: LocalizedStringResource {
        r("notes_color_red", "Warm Red")
    }

    /// Fresh Green
    public static var notesColorGreen: LocalizedStringResource {
        r("notes_color_green", "Fresh Green")
    }

    /// Ocean Blue
    public static var notesColorBlue: LocalizedStringResource {
        r("notes_color_blue", "Ocean Blue")
    }

    /// Royal Purple
    public static var notesColorPurple: LocalizedStringResource {
        r("notes_color_purple", "Royal Purple")
    }

    /// Timer
    public static var recipesTimerTitle: LocalizedStringResource {
        r("recipes_timer_title", "Timer")
    }

    /// Start timer
    public static var recipesTimerStart: LocalizedStringResource {
        r("recipes_timer_start", "Start timer")
    }

    /// Stop
    public static var recipesTimerStop: LocalizedStringResource {
        r("recipes_timer_stop", "Stop")
    }

    /// Time's up
    public static var recipesTimerDoneTitle: LocalizedStringResource {
        r("recipes_timer_done_title", "Time's up")
    }

    /// Your timer for this step has finished.
    public static var recipesTimerDoneMessage: LocalizedStringResource {
        r("recipes_timer_done_message", "Your timer for this step has finished.")
    }

    /// This step mentions %@. Start a timer?
    public static func recipesTimerSuggested(_ a0: String) -> LocalizedStringResource {
        r("recipes_timer_suggested", "This step mentions \(a0). Start a timer?")
    }

    /// Custom
    public static var recipesTimerCustom: LocalizedStringResource {
        r("recipes_timer_custom", "Custom")
    }

    /// %lld min
    public static func recipesTimerMinutes(_ a0: Int) -> LocalizedStringResource {
        r("recipes_timer_minutes", "\(a0) min")
    }

    /// About this film
    public static var moviesDetailTitle: LocalizedStringResource {
        r("movies_detail_title", "About this film")
    }

    /// Cast
    public static var moviesDetailCast: LocalizedStringResource {
        r("movies_detail_cast", "Cast")
    }

    /// Directed by
    public static var moviesDetailDirector: LocalizedStringResource {
        r("movies_detail_director", "Directed by")
    }

    /// Runtime
    public static var moviesDetailRuntime: LocalizedStringResource {
        r("movies_detail_runtime", "Runtime")
    }

    /// Rating
    public static var moviesDetailRating: LocalizedStringResource {
        r("movies_detail_rating", "Rating")
    }

    /// Search for a film to add
    public static var moviesSearchPrompt: LocalizedStringResource {
        r("movies_search_prompt", "Search for a film to add")
    }

    /// Previous rounds
    public static var movienightHistoryTitle: LocalizedStringResource {
        r("movienight_history_title", "Previous rounds")
    }

    /// Household activity
    public static var settingsNotificationsToggle: LocalizedStringResource {
        r("settings_notifications_toggle", "Household activity")
    }

    /// Get a notification when someone adds a task, a shopping item, a note, a recipe or a film, plans dinner, finishes a task or joins the home.
    public static var settingsNotificationsFooter: LocalizedStringResource {
        r("settings_notifications_footer", "Get a notification when someone adds a task, a shopping item, a note, a recipe or a film, plans dinner, finishes a task or joins the home.")
    }

    /// Notifications are off for %@. Turn them on in Settings.
    public static var settingsNotificationsDenied: LocalizedStringResource {
        r("settings_notifications_denied", "Notifications are off for \(appNameText). Turn them on in Settings.")
    }

    /// Open Settings
    public static var settingsNotificationsOpenSettings: LocalizedStringResource {
        r("settings_notifications_open_settings", "Open Settings")
    }

    /// Send a test notification
    public static var settingsNotificationsSendTest: LocalizedStringResource {
        r("settings_notifications_send_test", "Send a test notification")
    }

    /// This device
    public static var settingsNotificationsDevice: LocalizedStringResource {
        r("settings_notifications_device", "This device")
    }

    /// Not registered
    public static var settingsNotificationsNoDevice: LocalizedStringResource {
        r("settings_notifications_no_device", "Not registered")
    }

    /// Registered
    public static var settingsNotificationsDeviceRegistered: LocalizedStringResource {
        r("settings_notifications_device_registered", "Registered")
    }

    /// Registering…
    public static var settingsNotificationsDevicePending: LocalizedStringResource {
        r("settings_notifications_device_pending", "Registering\u{2026}")
    }

    /// %lld bytes · %@
    public static func settingsNotificationsDeviceDetail(
        _ a0: Int, _ a1: String
    ) -> LocalizedStringResource {
        r("settings_notifications_device_detail", "\(a0) bytes · \(a1)")
    }

    /// Registration failed
    public static var settingsNotificationsDeviceFailed: LocalizedStringResource {
        r("settings_notifications_device_failed", "Registration failed")
    }

    /// No device is registered to receive it. %@ will try again next time you open the app.
    public static var settingsNotificationsTestNoDevices: LocalizedStringResource {
        r(
            "settings_notifications_test_no_devices",
            "No device is registered to receive it. \(appNameText) will try again next time you open the app."
        )
    }

    /// Apple rejected every device registered to this account, so they have been removed. Reopen %@ to register this one again.
    public static var settingsNotificationsTestDropped: LocalizedStringResource {
        r(
            "settings_notifications_test_dropped",
            "Apple rejected every device registered to this account, so they have been removed. Reopen \(appNameText) to register this one again."
        )
    }

    // MARK: - Relative time

    /// Just now
    public static var timeJustNow: LocalizedStringResource {
        r("time_just_now", "Just now")
    }

    /// %lld min ago
    public static func timeMinutesAgo(_ a0: Int) -> LocalizedStringResource {
        r("time_minutes_ago", "\(a0) min ago")
    }

    /// %lld h ago
    public static func timeHoursAgo(_ a0: Int) -> LocalizedStringResource {
        r("time_hours_ago", "\(a0) h ago")
    }

    /// %lld d ago
    public static func timeDaysAgo(_ a0: Int) -> LocalizedStringResource {
        r("time_days_ago", "\(a0) d ago")
    }

    // MARK: - Notification permission prompt

    /// Keep up with the household?
    public static var notificationsPromptTitle: LocalizedStringResource {
        r("notifications_prompt_title", "Keep up with the household?")
    }

    /// Get a notification when someone adds a task, a shopping item, a note or plans dinner. You can change this any time in Settings.
    public static var notificationsPromptMessage: LocalizedStringResource {
        r("notifications_prompt_message", "Get a notification when someone adds a task, a shopping item, a note or plans dinner. You can change this any time in Settings.")
    }

    /// Turn on
    public static var notificationsPromptAllow: LocalizedStringResource {
        r("notifications_prompt_allow", "Turn on")
    }

    /// Not now
    public static var notificationsPromptNotNow: LocalizedStringResource {
        r("notifications_prompt_not_now", "Not now")
    }

    // MARK: - Bills & Finance
    //
    // The household ledger. Amounts themselves are never strings here — they
    // are formatted by `Money`, which knows the currency each figure was
    // written in — so every parameter below that looks like money arrives
    // already formatted.

    /// Overview
    public static var financeSectionOverview: LocalizedStringResource {
        r("finance_section_overview", "Overview")
    }

    /// Expenses
    public static var financeSectionLedger: LocalizedStringResource {
        r("finance_section_ledger", "Expenses")
    }

    /// Bills
    public static var financeSectionBills: LocalizedStringResource {
        r("finance_section_bills", "Bills")
    }

    /// Budgets
    public static var financeSectionBudgets: LocalizedStringResource {
        r("finance_section_budgets", "Budgets")
    }

    /// You
    public static var financeYou: LocalizedStringResource {
        r("finance_you", "You")
    }

    /// Someone
    public static var financeSomeone: LocalizedStringResource {
        r("finance_someone", "Someone")
    }

    /// You’re owed
    public static var financeYouAreOwed: LocalizedStringResource {
        r("finance_you_are_owed", "You’re owed")
    }

    /// You owe
    public static var financeYouOwe: LocalizedStringResource {
        r("finance_you_owe", "You owe")
    }

    /// All square
    public static var financeAllSquareTitle: LocalizedStringResource {
        r("finance_all_square_title", "All square")
    }

    /// Nobody owes anybody a thing.
    public static var financeAllSquareMessage: LocalizedStringResource {
        r("finance_all_square_message", "Nobody owes anybody a thing.")
    }

    /// You owe %@
    public static func financeYouOwePerson(_ a0: String) -> LocalizedStringResource {
        r("finance_you_owe_person", "You owe \(a0)")
    }

    /// %@ owes you
    public static func financePersonOwesYou(_ a0: String) -> LocalizedStringResource {
        r("finance_person_owes_you", "\(a0) owes you")
    }

    /// Settle up
    public static var financeSettleUp: LocalizedStringResource {
        r("finance_settle_up", "Settle up")
    }

    /// Spent this month
    public static var financeSpentThisMonth: LocalizedStringResource {
        r("finance_spent_this_month", "Spent this month")
    }

    /// Six months
    public static var financeTrendTitle: LocalizedStringResource {
        r("finance_trend_title", "Six months")
    }

    /// Up on last month
    public static var financeTrendUp: LocalizedStringResource {
        r("finance_trend_up", "Up on last month")
    }

    /// Down on last month
    public static var financeTrendDown: LocalizedStringResource {
        r("finance_trend_down", "Down on last month")
    }

    /// Where it went
    public static var financeCategoriesTitle: LocalizedStringResource {
        r("finance_categories_title", "Where it went")
    }

    /// This month
    public static var financeDonutCaption: LocalizedStringResource {
        r("finance_donut_caption", "This month")
    }

    /// Who’s up, who’s down
    public static var financeBalancesTitle: LocalizedStringResource {
        r("finance_balances_title", "Who’s up, who’s down")
    }

    /// Across everything, not just this month
    public static var financeBalancesSubtitle: LocalizedStringResource {
        r("finance_balances_subtitle", "Across everything, not just this month")
    }

    /// Paid this month
    public static var financePaidThisMonth: LocalizedStringResource {
        r("finance_paid_this_month", "Paid this month")
    }

    /// is owed %@
    public static func financeIsOwedAmount(_ a0: String) -> LocalizedStringResource {
        r("finance_is_owed_amount", "is owed \(a0)")
    }

    /// owes %@
    public static func financeOwesAmount(_ a0: String) -> LocalizedStringResource {
        r("finance_owes_amount", "owes \(a0)")
    }

    /// Needs paying
    public static var financeBillsDueTitle: LocalizedStringResource {
        r("finance_bills_due_title", "Needs paying")
    }

    /// Coming up
    public static var financeBillsUpcomingTitle: LocalizedStringResource {
        r("finance_bills_upcoming_title", "Coming up")
    }

    /// Committed each month
    public static var financeCommittedMonthly: LocalizedStringResource {
        r("finance_committed_monthly", "Committed each month")
    }

    /// Nothing due
    public static var financeNothingDue: LocalizedStringResource {
        r("finance_nothing_due", "Nothing due")
    }

    /// Due today
    public static var financeDueToday: LocalizedStringResource {
        r("finance_due_today", "Due today")
    }

    /// Mark paid
    public static var financeMarkPaid: LocalizedStringResource {
        r("finance_mark_paid", "Mark paid")
    }

    /// Pay %@ now
    public static func financePayNow(_ a0: String) -> LocalizedStringResource {
        r("finance_pay_now", "Pay \(a0) now")
    }

    /// Pay
    public static var financePayAction: LocalizedStringResource {
        r("finance_pay_action", "Pay")
    }

    /// Budgets
    public static var financeBudgetsTitle: LocalizedStringResource {
        r("finance_budgets_title", "Budgets")
    }

    /// %@ left
    public static func financeBudgetLeft(_ a0: String) -> LocalizedStringResource {
        r("finance_budget_left", "\(a0) left")
    }

    /// %@ over
    public static func financeBudgetOverBy(_ a0: String) -> LocalizedStringResource {
        r("finance_budget_over_by", "\(a0) over")
    }

    /// %@ of %@
    public static func financeBudgetSpentOf(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("finance_budget_spent_of", "\(a0) of \(a1)")
    }

    /// A monthly ceiling for this category.
    public static var financeBudgetHint: LocalizedStringResource {
        r("finance_budget_hint", "A monthly ceiling for this category.")
    }

    /// Add expense
    public static var financeAddExpense: LocalizedStringResource {
        r("finance_add_expense", "Add expense")
    }

    /// Add bill
    public static var financeAddBill: LocalizedStringResource {
        r("finance_add_bill", "Add bill")
    }

    /// Set a budget
    public static var financeAddBudget: LocalizedStringResource {
        r("finance_add_budget", "Set a budget")
    }

    /// Add the first one
    public static var financeAddFirstExpense: LocalizedStringResource {
        r("finance_add_first_expense", "Add the first expense")
    }

    /// Edit expense
    public static var financeEditExpenseTitle: LocalizedStringResource {
        r("finance_edit_expense_title", "Edit expense")
    }

    /// Edit bill
    public static var financeEditBillTitle: LocalizedStringResource {
        r("finance_edit_bill_title", "Edit bill")
    }

    /// Edit budget
    public static var financeEditBudgetTitle: LocalizedStringResource {
        r("finance_edit_budget_title", "Edit budget")
    }

    /// Delete expense
    public static var financeDeleteExpense: LocalizedStringResource {
        r("finance_delete_expense", "Delete expense")
    }

    /// Delete bill
    public static var financeDeleteBill: LocalizedStringResource {
        r("finance_delete_bill", "Delete bill")
    }

    /// Remove budget
    public static var financeRemoveBudget: LocalizedStringResource {
        r("finance_remove_budget", "Remove budget")
    }

    /// Delete this bill?
    public static var financeDeleteBillTitle: LocalizedStringResource {
        r("finance_delete_bill_title", "Delete this bill?")
    }

    /// The schedule goes. Everything already paid stays in the ledger.
    public static var financeDeleteBillMessage: LocalizedStringResource {
        r("finance_delete_bill_message", "The schedule goes. Everything already paid stays in the ledger.")
    }

    /// Deleted “%@”
    public static func financeExpenseDeleted(_ a0: String) -> LocalizedStringResource {
        r("finance_expense_deleted", "Deleted “\(a0)”")
    }

    /// Amount
    public static var financeAmountLabel: LocalizedStringResource {
        r("finance_amount_label", "Amount")
    }

    /// What was it for?
    public static var financeTitlePlaceholder: LocalizedStringResource {
        r("finance_title_placeholder", "What was it for?")
    }

    /// Rent, power, internet…
    public static var financeBillTitlePlaceholder: LocalizedStringResource {
        r("finance_bill_title_placeholder", "Rent, power, internet…")
    }

    /// Add a note
    public static var financeNotePlaceholder: LocalizedStringResource {
        r("finance_note_placeholder", "Add a note")
    }

    /// Category
    public static var financeCategoryLabel: LocalizedStringResource {
        r("finance_category_label", "Category")
    }

    /// Paid by
    public static var financePaidByLabel: LocalizedStringResource {
        r("finance_paid_by_label", "Paid by")
    }

    /// Paid by %@
    public static func financePaidBy(_ a0: String) -> LocalizedStringResource {
        r("finance_paid_by", "Paid by \(a0)")
    }

    /// Date
    public static var financeDateLabel: LocalizedStringResource {
        r("finance_date_label", "Date")
    }

    /// Repeats
    public static var financeCycleLabel: LocalizedStringResource {
        r("finance_cycle_label", "Repeats")
    }

    /// Next due
    public static var financeDueDateLabel: LocalizedStringResource {
        r("finance_due_date_label", "Next due")
    }

    /// Whose job
    public static var financeResponsibleLabel: LocalizedStringResource {
        r("finance_responsible_label", "Whose job")
    }

    /// Nobody
    public static var financeNobody: LocalizedStringResource {
        r("finance_nobody", "Nobody")
    }

    /// Split with the house
    public static var financeAutoSplitLabel: LocalizedStringResource {
        r("finance_auto_split_label", "Split with the house")
    }

    /// Everyone pays a share
    public static var financeAutoSplitOn: LocalizedStringResource {
        r("finance_auto_split_on", "Everyone pays a share")
    }

    /// One person carries it
    public static var financeAutoSplitOff: LocalizedStringResource {
        r("finance_auto_split_off", "One person carries it")
    }

    /// Equally
    public static var financeSplitEqual: LocalizedStringResource {
        r("finance_split_equal", "Equally")
    }

    /// By shares
    public static var financeSplitShares: LocalizedStringResource {
        r("finance_split_shares", "By shares")
    }

    /// Exact
    public static var financeSplitExact: LocalizedStringResource {
        r("finance_split_exact", "Exact")
    }

    /// Split between
    public static var financeSplitBetween: LocalizedStringResource {
        r("finance_split_between", "Split between")
    }

    /// Everyone
    public static var financeEveryone: LocalizedStringResource {
        r("finance_everyone", "Everyone")
    }

    /// Only me
    public static var financeOnlyMe: LocalizedStringResource {
        r("finance_only_me", "Only me")
    }

    /// Two shares for a couple, one for a lodger.
    public static var financeSharesHint: LocalizedStringResource {
        r("finance_shares_hint", "Two shares for a couple, one for a lodger.")
    }

    /// Left to assign
    public static var financeExactRemaining: LocalizedStringResource {
        r("finance_exact_remaining", "Left to assign")
    }

    /// Full name
    public static var financeFullName: LocalizedStringResource {
        r("finance_full_name", "Full name")
    }

    /// Over by
    public static var financeExactOver: LocalizedStringResource {
        r("finance_exact_over", "Over by")
    }

    /// All assigned
    public static var financeExactBalanced: LocalizedStringResource {
        r("finance_exact_balanced", "All assigned")
    }

    /// The shares are %@ short of the total.
    public static func financeExactOff(_ a0: String) -> LocalizedStringResource {
        r("finance_exact_off", "The shares are \(a0) short of the total.")
    }

    /// The shares come to %@ more than the total.
    public static func financeExactOffOver(_ a0: String) -> LocalizedStringResource {
        r("finance_exact_off_over", "The shares come to \(a0) more than the total.")
    }

    /// That is as long as an amount can be.
    public static var financeAmountLimit: LocalizedStringResource {
        r("finance_amount_limit", "That is as long as an amount can be.")
    }

    /// Search expenses
    public static var financeSearchPlaceholder: LocalizedStringResource {
        r("finance_search_placeholder", "Search expenses")
    }

    /// Filtered total
    public static var financeFilteredTotal: LocalizedStringResource {
        r("finance_filtered_total", "Filtered total")
    }

    /// This month
    public static var financeMonthTotal: LocalizedStringResource {
        r("finance_month_total", "This month")
    }

    /// Today
    public static var financeToday: LocalizedStringResource {
        r("finance_today", "Today")
    }

    /// From a bill
    public static var financeFromBill: LocalizedStringResource {
        r("finance_from_bill", "From a bill")
    }

    /// You lent %@
    public static func financeYouLent(_ a0: String) -> LocalizedStringResource {
        r("finance_you_lent", "You lent \(a0)")
    }

    /// You owe %@
    public static func financeYouBorrowed(_ a0: String) -> LocalizedStringResource {
        r("finance_you_borrowed", "You owe \(a0)")
    }

    /// Previous month
    public static var financePreviousMonth: LocalizedStringResource {
        r("finance_previous_month", "Previous month")
    }

    /// Next month
    public static var financeNextMonth: LocalizedStringResource {
        r("finance_next_month", "Next month")
    }

    /// Back to this month
    public static var financeBackToThisMonth: LocalizedStringResource {
        r("finance_back_to_this_month", "Back to this month")
    }

    /// No money tracked yet
    public static var financeEmptyTitle: LocalizedStringResource {
        r("finance_empty_title", "No money tracked yet")
    }

    /// Add an expense and the household ledger starts here.
    public static var financeEmptyMessage: LocalizedStringResource {
        r("finance_empty_message", "Add an expense and the household ledger starts here.")
    }

    /// Nothing this month
    public static var financeNoExpensesTitle: LocalizedStringResource {
        r("finance_no_expenses_title", "Nothing this month")
    }

    /// Nothing has been spent in this month yet.
    public static var financeNoExpensesMessage: LocalizedStringResource {
        r("finance_no_expenses_message", "Nothing has been spent in this month yet.")
    }

    /// No matches
    public static var financeNoMatchesTitle: LocalizedStringResource {
        r("finance_no_matches_title", "No matches")
    }

    /// Try a different search, or clear the filter.
    public static var financeNoMatchesMessage: LocalizedStringResource {
        r("finance_no_matches_message", "Try a different search, or clear the filter.")
    }

    /// No bills yet
    public static var financeNoBillsTitle: LocalizedStringResource {
        r("finance_no_bills_title", "No bills yet")
    }

    /// Add the rent, the power, the subscription nobody admits to.
    public static var financeNoBillsMessage: LocalizedStringResource {
        r("finance_no_bills_message", "Add the rent, the power, the subscription nobody admits to.")
    }

    /// No budgets yet
    public static var financeNoBudgetsTitle: LocalizedStringResource {
        r("finance_no_budgets_title", "No budgets yet")
    }

    /// Set a monthly ceiling and watch it fill.
    public static var financeNoBudgetsMessage: LocalizedStringResource {
        r("finance_no_budgets_message", "Set a monthly ceiling and watch it fill.")
    }

    /// Suggested payments
    public static var financeSuggestedTitle: LocalizedStringResource {
        r("finance_suggested_title", "Suggested payments")
    }

    /// The fewest payments that clear everything
    public static var financeSuggestedSubtitle: LocalizedStringResource {
        r("finance_suggested_subtitle", "The fewest payments that clear everything")
    }

    /// %@ pays %@
    public static func financeTransferLine(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("finance_transfer_line", "\(a0) pays \(a1)")
    }

    /// From
    public static var financeFromLabel: LocalizedStringResource {
        r("finance_from_label", "From")
    }

    /// To
    public static var financeToLabel: LocalizedStringResource {
        r("finance_to_label", "To")
    }

    /// Swap direction
    public static var financeSwapDirection: LocalizedStringResource {
        r("finance_swap_direction", "Swap direction")
    }

    /// Record payment
    public static var financeRecordPayment: LocalizedStringResource {
        r("finance_record_payment", "Record payment")
    }

    /// Each of you pays
    public static var financeEachPays: LocalizedStringResource {
        r("finance_each_pays", "Each of you pays")
    }

    /// %@ more than usual
    public static func financeMoreThanUsual(_ a0: String) -> LocalizedStringResource {
        r("finance_more_than_usual", "\(a0) more than usual")
    }

    /// %@ less than usual
    public static func financeLessThanUsual(_ a0: String) -> LocalizedStringResource {
        r("finance_less_than_usual", "\(a0) less than usual")
    }

    /// A one-off is finished once it’s paid.
    public static var financePayOnceHint: LocalizedStringResource {
        r("finance_pay_once_hint", "A one-off is finished once it’s paid.")
    }

    /// Logs the expense and moves the bill to its next date.
    public static var financePayRecurringHint: LocalizedStringResource {
        r("finance_pay_recurring_hint", "Logs the expense and moves the bill to its next date.")
    }

    /// Give it a name first.
    public static var financeErrorTitle: LocalizedStringResource {
        r("finance_error_title", "Give it a name first.")
    }

    /// Enter an amount above zero.
    public static var financeErrorAmount: LocalizedStringResource {
        r("finance_error_amount", "Enter an amount above zero.")
    }

    /// Choose who this is split between.
    public static var financeErrorParticipants: LocalizedStringResource {
        r("finance_error_participants", "Choose who this is split between.")
    }

    /// Give at least one person a share.
    public static var financeErrorShares: LocalizedStringResource {
        r("finance_error_shares", "Give at least one person a share.")
    }

    /// The shares add up to %@, not %@.
    public static func financeErrorExactMismatch(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("finance_error_exact_mismatch", "The shares add up to \(a0), not \(a1).")
    }

    /// Groceries
    public static var financeCategoryGroceries: LocalizedStringResource {
        r("finance_category_groceries", "Groceries")
    }

    /// Utilities
    public static var financeCategoryUtilities: LocalizedStringResource {
        r("finance_category_utilities", "Utilities")
    }

    /// Rent
    public static var financeCategoryRent: LocalizedStringResource {
        r("finance_category_rent", "Rent")
    }

    /// Household
    public static var financeCategoryHousehold: LocalizedStringResource {
        r("finance_category_household", "Household")
    }

    /// Eating out
    public static var financeCategoryDining: LocalizedStringResource {
        r("finance_category_dining", "Eating out")
    }

    /// Transport
    public static var financeCategoryTransport: LocalizedStringResource {
        r("finance_category_transport", "Transport")
    }

    /// Health
    public static var financeCategoryHealth: LocalizedStringResource {
        r("finance_category_health", "Health")
    }

    /// Fun
    public static var financeCategoryEntertainment: LocalizedStringResource {
        r("finance_category_entertainment", "Fun")
    }

    /// Subscriptions
    public static var financeCategorySubscriptions: LocalizedStringResource {
        r("finance_category_subscriptions", "Subscriptions")
    }

    /// Other
    public static var financeCategoryOther: LocalizedStringResource {
        r("finance_category_other", "Other")
    }

    /// One-off
    public static var financeCycleOnce: LocalizedStringResource {
        r("finance_cycle_once", "One-off")
    }

    /// Weekly
    public static var financeCycleWeekly: LocalizedStringResource {
        r("finance_cycle_weekly", "Weekly")
    }

    /// Every two weeks
    public static var financeCycleBiweekly: LocalizedStringResource {
        r("finance_cycle_biweekly", "Every two weeks")
    }

    /// Monthly
    public static var financeCycleMonthly: LocalizedStringResource {
        r("finance_cycle_monthly", "Monthly")
    }

    /// Every three months
    public static var financeCycleQuarterly: LocalizedStringResource {
        r("finance_cycle_quarterly", "Every three months")
    }

    /// Yearly
    public static var financeCycleYearly: LocalizedStringResource {
        r("finance_cycle_yearly", "Yearly")
    }

    /// %d expenses
    public static func financeExpenseCount(_ a0: Int) -> LocalizedStringResource {
        r("finance_expense_count", "\(a0) expenses")
    }

    /// %d overdue
    public static func financeOverdueCount(_ a0: Int) -> LocalizedStringResource {
        r("finance_overdue_count", "\(a0) overdue")
    }

    /// %d due soon
    public static func financeDueSoonCount(_ a0: Int) -> LocalizedStringResource {
        r("finance_due_soon_count", "\(a0) due soon")
    }

    /// Due in %d days
    public static func financeDueIn(_ a0: Int) -> LocalizedStringResource {
        r("finance_due_in", "Due in \(a0) days")
    }

    /// %d days late
    public static func financeOverdueBy(_ a0: Int) -> LocalizedStringResource {
        r("finance_overdue_by", "\(a0) days late")
    }

    /// Currency
    public static var financeCurrencyLabel: LocalizedStringResource {
        r("finance_currency_label", "Currency")
    }

    /// Shares for %@
    public static func financeSharesFor(_ a0: String) -> LocalizedStringResource {
        r("finance_shares_for", "Shares for \(a0)")
    }

    /// Remind the house
    public static var financeRemindersLabel: LocalizedStringResource {
        r("finance_reminders_label", "Remind the house")
    }

    /// Up to three nudges before it is due.
    public static var financeRemindersHint: LocalizedStringResource {
        r("finance_reminders_hint", "Up to three nudges before it is due.")
    }

    /// On the day
    public static var financeReminderOnDay: LocalizedStringResource {
        r("finance_reminder_on_day", "On the day")
    }

    /// A week before
    public static var financeReminderWeekBefore: LocalizedStringResource {
        r("finance_reminder_week_before", "A week before")
    }

    /// No reminders
    public static var financeRemindersOff: LocalizedStringResource {
        r("finance_reminders_off", "No reminders")
    }

    /// %d days before
    public static func financeReminderDaysBefore(_ a0: Int) -> LocalizedStringResource {
        r("finance_reminder_days_before", "\(a0) days before")
    }

    /// %d reminders
    public static func financeReminderCount(_ a0: Int) -> LocalizedStringResource {
        r("finance_reminder_count", "\(a0) reminders")
    }

    // MARK: - Calendar & Events

    /// More
    public static var commonMore: LocalizedStringResource {
        r("common_more", "More")
    }

    /// For %@
    public static func shoppingForEvent(_ a0: String) -> LocalizedStringResource {
        r("shopping_for_event", "For \(a0)")
    }

    /// Month
    public static var calendarModeMonth: LocalizedStringResource {
        r("calendar_mode_month", "Month")
    }

    /// Week
    public static var calendarModeWeek: LocalizedStringResource {
        r("calendar_mode_week", "Week")
    }

    /// Agenda
    public static var calendarModeAgenda: LocalizedStringResource {
        r("calendar_mode_agenda", "Agenda")
    }

    /// Previous month
    public static var calendarPreviousMonth: LocalizedStringResource {
        r("calendar_previous_month", "Previous month")
    }

    /// Next month
    public static var calendarNextMonth: LocalizedStringResource {
        r("calendar_next_month", "Next month")
    }

    /// Jump to today
    public static var calendarJumpToToday: LocalizedStringResource {
        r("calendar_jump_to_today", "Jump to today")
    }

    /// Search events
    public static var calendarSearchPlaceholder: LocalizedStringResource {
        r("calendar_search_placeholder", "Search events")
    }

    /// Today
    public static var calendarToday: LocalizedStringResource {
        r("calendar_today", "Today")
    }

    /// Tomorrow
    public static var calendarTomorrowLabel: LocalizedStringResource {
        r("calendar_tomorrow_label", "Tomorrow")
    }

    /// Yesterday
    public static var calendarYesterday: LocalizedStringResource {
        r("calendar_yesterday", "Yesterday")
    }

    /// All day
    public static var calendarAllDay: LocalizedStringResource {
        r("calendar_all_day", "All day")
    }

    /// Nothing on
    public static var calendarNothingOn: LocalizedStringResource {
        r("calendar_nothing_on", "Nothing on")
    }

    /// Nothing matches that
    public static var calendarNoMatches: LocalizedStringResource {
        r("calendar_no_matches", "Nothing matches that")
    }

    /// %lld scheduled
    public static func calendarEventCount(_ a0: Int) -> LocalizedStringResource {
        r("calendar_event_count", "\(a0) scheduled")
    }

    /// Next up
    public static var calendarNextUp: LocalizedStringResource {
        r("calendar_next_up", "Next up")
    }

    /// Happening now
    public static var calendarHappeningNow: LocalizedStringResource {
        r("calendar_happening_now", "Happening now")
    }

    /// Starting now
    public static var calendarStartingNow: LocalizedStringResource {
        r("calendar_starting_now", "Starting now")
    }

    /// Tomorrow
    public static var calendarTomorrow: LocalizedStringResource {
        r("calendar_tomorrow", "Tomorrow")
    }

    /// in %lld min
    public static func calendarInMinutes(_ a0: Int) -> LocalizedStringResource {
        r("calendar_in_minutes", "in \(a0) min")
    }

    /// in %lld h
    public static func calendarInHours(_ a0: Int) -> LocalizedStringResource {
        r("calendar_in_hours", "in \(a0) h")
    }

    /// in %lld days
    public static func calendarInDays(_ a0: Int) -> LocalizedStringResource {
        r("calendar_in_days", "in \(a0) days")
    }

    /// in %lld months
    public static func calendarInMonths(_ a0: Int) -> LocalizedStringResource {
        r("calendar_in_months", "in \(a0) months")
    }

    /// Nothing planned yet
    public static var calendarEmptyTitle: LocalizedStringResource {
        r("calendar_empty_title", "Nothing planned yet")
    }

    /// Add a dinner, a birthday, a concert, anything the house should know about.
    public static var calendarEmptyMessage: LocalizedStringResource {
        r("calendar_empty_message", "Add a dinner, a birthday, a concert, anything the house should know about.")
    }

    /// Add an event
    public static var calendarAddFirstEvent: LocalizedStringResource {
        r("calendar_add_first_event", "Add an event")
    }

    /// Deleted %@
    public static func calendarEventDeleted(_ a0: String) -> LocalizedStringResource {
        r("calendar_event_deleted", "Deleted \(a0)")
    }

    /// Someone
    public static var calendarSomeone: LocalizedStringResource {
        r("calendar_someone", "Someone")
    }

    /// Event
    public static var calendarKindGeneral: LocalizedStringResource {
        r("calendar_kind_general", "Event")
    }

    /// House party
    public static var calendarKindHouseParty: LocalizedStringResource {
        r("calendar_kind_house_party", "House party")
    }

    /// Dinner party
    public static var calendarKindDinnerParty: LocalizedStringResource {
        r("calendar_kind_dinner_party", "Dinner party")
    }

    /// Movie night
    public static var calendarKindMovieNight: LocalizedStringResource {
        r("calendar_kind_movie_night", "Movie night")
    }

    /// Game night
    public static var calendarKindGameNight: LocalizedStringResource {
        r("calendar_kind_game_night", "Game night")
    }

    /// Guests
    public static var calendarKindVisit: LocalizedStringResource {
        r("calendar_kind_visit", "Guests")
    }

    /// Chore
    public static var calendarKindChore: LocalizedStringResource {
        r("calendar_kind_chore", "Chore")
    }

    /// Restaurant
    public static var calendarKindDining: LocalizedStringResource {
        r("calendar_kind_dining", "Restaurant")
    }

    /// Concert
    public static var calendarKindConcert: LocalizedStringResource {
        r("calendar_kind_concert", "Concert")
    }

    /// Cinema
    public static var calendarKindCinema: LocalizedStringResource {
        r("calendar_kind_cinema", "Cinema")
    }

    /// Theatre
    public static var calendarKindTheatre: LocalizedStringResource {
        r("calendar_kind_theatre", "Theatre")
    }

    /// Sports
    public static var calendarKindSports: LocalizedStringResource {
        r("calendar_kind_sports", "Sports")
    }

    /// Picnic
    public static var calendarKindPicnic: LocalizedStringResource {
        r("calendar_kind_picnic", "Picnic")
    }

    /// Trip
    public static var calendarKindTrip: LocalizedStringResource {
        r("calendar_kind_trip", "Trip")
    }

    /// Birthday
    public static var calendarKindBirthday: LocalizedStringResource {
        r("calendar_kind_birthday", "Birthday")
    }

    /// Anniversary
    public static var calendarKindAnniversary: LocalizedStringResource {
        r("calendar_kind_anniversary", "Anniversary")
    }

    /// Holiday
    public static var calendarKindHoliday: LocalizedStringResource {
        r("calendar_kind_holiday", "Holiday")
    }

    /// Appointment
    public static var calendarKindAppointment: LocalizedStringResource {
        r("calendar_kind_appointment", "Appointment")
    }

    /// Deadline
    public static var calendarKindDeadline: LocalizedStringResource {
        r("calendar_kind_deadline", "Deadline")
    }

    /// At home
    public static var calendarGroupAtHome: LocalizedStringResource {
        r("calendar_group_at_home", "At home")
    }

    /// Going out
    public static var calendarGroupGoingOut: LocalizedStringResource {
        r("calendar_group_going_out", "Going out")
    }

    /// Occasions
    public static var calendarGroupOccasions: LocalizedStringResource {
        r("calendar_group_occasions", "Occasions")
    }

    /// Admin
    public static var calendarGroupAdmin: LocalizedStringResource {
        r("calendar_group_admin", "Admin")
    }

    /// Going
    public static var calendarRsvpGoing: LocalizedStringResource {
        r("calendar_rsvp_going", "Going")
    }

    /// Maybe
    public static var calendarRsvpMaybe: LocalizedStringResource {
        r("calendar_rsvp_maybe", "Maybe")
    }

    /// Can't
    public static var calendarRsvpDeclined: LocalizedStringResource {
        r("calendar_rsvp_declined", "Can't")
    }

    /// Are you coming?
    public static var calendarAreYouComing: LocalizedStringResource {
        r("calendar_are_you_coming", "Are you coming?")
    }

    /// Who's coming
    public static var calendarWhoIsComing: LocalizedStringResource {
        r("calendar_who_is_coming", "Who's coming")
    }

    /// No answer yet
    public static var calendarNoAnswer: LocalizedStringResource {
        r("calendar_no_answer", "No answer yet")
    }

    /// Everyone
    public static var calendarEveryone: LocalizedStringResource {
        r("calendar_everyone", "Everyone")
    }

    /// Clear
    public static var calendarClearAll: LocalizedStringResource {
        r("calendar_clear_all", "Clear")
    }

    /// New event
    public static var calendarAddEvent: LocalizedStringResource {
        r("calendar_add_event", "New event")
    }

    /// Edit event
    public static var calendarEditEvent: LocalizedStringResource {
        r("calendar_edit_event", "Edit event")
    }

    /// What's happening?
    public static var calendarTitlePlaceholder: LocalizedStringResource {
        r("calendar_title_placeholder", "What's happening?")
    }

    /// Notes
    public static var calendarNotesPlaceholder: LocalizedStringResource {
        r("calendar_notes_placeholder", "Notes")
    }

    /// Notes
    public static var calendarNotes: LocalizedStringResource {
        r("calendar_notes", "Notes")
    }

    /// Where?
    public static var calendarLocationPlaceholder: LocalizedStringResource {
        r("calendar_location_placeholder", "Where?")
    }

    /// All day
    public static var calendarAllDayToggle: LocalizedStringResource {
        r("calendar_all_day_toggle", "All day")
    }

    /// Starts
    public static var calendarStarts: LocalizedStringResource {
        r("calendar_starts", "Starts")
    }

    /// Ends
    public static var calendarEnds: LocalizedStringResource {
        r("calendar_ends", "Ends")
    }

    /// Repeats
    public static var calendarRepeats: LocalizedStringResource {
        r("calendar_repeats", "Repeats")
    }

    /// How often
    public static var calendarRepeatFrequency: LocalizedStringResource {
        r("calendar_repeat_frequency", "How often")
    }

    /// Every
    public static var calendarRepeatEvery: LocalizedStringResource {
        r("calendar_repeat_every", "Every")
    }

    /// Stops on a date
    public static var calendarRepeatEnds: LocalizedStringResource {
        r("calendar_repeat_ends", "Stops on a date")
    }

    /// Until
    public static var calendarRepeatUntil: LocalizedStringResource {
        r("calendar_repeat_until", "Until")
    }

    /// Doesn't repeat
    public static var calendarRepeatNever: LocalizedStringResource {
        r("calendar_repeat_never", "Doesn't repeat")
    }

    /// Every day
    public static var calendarRepeatDaily: LocalizedStringResource {
        r("calendar_repeat_daily", "Every day")
    }

    /// Every week
    public static var calendarRepeatWeekly: LocalizedStringResource {
        r("calendar_repeat_weekly", "Every week")
    }

    /// Every month
    public static var calendarRepeatMonthly: LocalizedStringResource {
        r("calendar_repeat_monthly", "Every month")
    }

    /// Every year
    public static var calendarRepeatYearly: LocalizedStringResource {
        r("calendar_repeat_yearly", "Every year")
    }

    /// Every %lld days
    public static func calendarRepeatEveryNDays(_ a0: Int) -> LocalizedStringResource {
        r("calendar_repeat_every_n_days", "Every \(a0) days")
    }

    /// Every %lld weeks
    public static func calendarRepeatEveryNWeeks(_ a0: Int) -> LocalizedStringResource {
        r("calendar_repeat_every_n_weeks", "Every \(a0) weeks")
    }

    /// Every %lld months
    public static func calendarRepeatEveryNMonths(_ a0: Int) -> LocalizedStringResource {
        r("calendar_repeat_every_n_months", "Every \(a0) months")
    }

    /// Every %lld years
    public static func calendarRepeatEveryNYears(_ a0: Int) -> LocalizedStringResource {
        r("calendar_repeat_every_n_years", "Every \(a0) years")
    }

    /// Daily
    public static var calendarFrequencyDaily: LocalizedStringResource {
        r("calendar_frequency_daily", "Daily")
    }

    /// Weekly
    public static var calendarFrequencyWeekly: LocalizedStringResource {
        r("calendar_frequency_weekly", "Weekly")
    }

    /// Monthly
    public static var calendarFrequencyMonthly: LocalizedStringResource {
        r("calendar_frequency_monthly", "Monthly")
    }

    /// Yearly
    public static var calendarFrequencyYearly: LocalizedStringResource {
        r("calendar_frequency_yearly", "Yearly")
    }

    /// Remind the house
    public static var calendarRemindMe: LocalizedStringResource {
        r("calendar_remind_me", "Remind the house")
    }

    /// At the time
    public static var calendarReminderAtTime: LocalizedStringResource {
        r("calendar_reminder_at_time", "At the time")
    }

    /// 10 min before
    public static var calendarReminderTenMinutes: LocalizedStringResource {
        r("calendar_reminder_ten_minutes", "10 min before")
    }

    /// 30 min before
    public static var calendarReminderThirtyMinutes: LocalizedStringResource {
        r("calendar_reminder_thirty_minutes", "30 min before")
    }

    /// 1 hour before
    public static var calendarReminderOneHour: LocalizedStringResource {
        r("calendar_reminder_one_hour", "1 hour before")
    }

    /// 2 hours before
    public static var calendarReminderTwoHours: LocalizedStringResource {
        r("calendar_reminder_two_hours", "2 hours before")
    }

    /// A day before
    public static var calendarReminderOneDay: LocalizedStringResource {
        r("calendar_reminder_one_day", "A day before")
    }

    /// 2 days before
    public static var calendarReminderTwoDays: LocalizedStringResource {
        r("calendar_reminder_two_days", "2 days before")
    }

    /// A week before
    public static var calendarReminderOneWeek: LocalizedStringResource {
        r("calendar_reminder_one_week", "A week before")
    }

    /// Three reminders is the most an event can have.
    public static var calendarReminderLimit: LocalizedStringResource {
        r("calendar_reminder_limit", "Three reminders is the most an event can have.")
    }

    /// The event ends before it starts.
    public static var calendarErrorEndsBeforeStart: LocalizedStringResource {
        r("calendar_error_ends_before_start", "The event ends before it starts.")
    }

    /// Budget
    public static var calendarPlanBudget: LocalizedStringResource {
        r("calendar_plan_budget", "Budget")
    }

    /// Shopping
    public static var calendarPlanShopping: LocalizedStringResource {
        r("calendar_plan_shopping", "Shopping")
    }

    /// Menu
    public static var calendarPlanMenu: LocalizedStringResource {
        r("calendar_plan_menu", "Menu")
    }

    /// Tickets
    public static var calendarPlanTickets: LocalizedStringResource {
        r("calendar_plan_tickets", "Tickets")
    }

    /// Add to the plan
    public static var calendarAddToPlan: LocalizedStringResource {
        r("calendar_add_to_plan", "Add to the plan")
    }

    /// Remove from the plan
    public static var calendarRemoveFromPlan: LocalizedStringResource {
        r("calendar_remove_from_plan", "Remove from the plan")
    }

    /// Anything you log against this event counts towards it.
    public static var calendarBudgetHint: LocalizedStringResource {
        r("calendar_budget_hint", "Anything you log against this event counts towards it.")
    }

    /// Meeting
    public static var calendarKindMeeting: LocalizedStringResource {
        r("calendar_kind_meeting", "Meeting")
    }

    /// Meeting link
    public static var meetingLinkTitle: LocalizedStringResource {
        r("meeting_link_title", "Meeting link")
    }

    /// Paste a Meet, Zoom or Teams link
    public static var meetingLinkPlaceholder: LocalizedStringResource {
        r("meeting_link_placeholder", "Paste a Meet, Zoom or Teams link")
    }

    /// Video call
    public static var meetingServiceOther: LocalizedStringResource {
        r("meeting_service_other", "Video call")
    }

    /// Join
    public static var meetingJoin: LocalizedStringResource {
        r("meeting_join", "Join")
    }

    /// Link to the tickets or booking
    public static var calendarTicketsPlaceholder: LocalizedStringResource {
        r("calendar_tickets_placeholder", "Link to the tickets or booking")
    }

    /// Kept here so nobody has to scroll back through the chat for it.
    public static var calendarTicketsHint: LocalizedStringResource {
        r("calendar_tickets_hint", "Kept here so nobody has to scroll back through the chat for it.")
    }

    /// Nothing on the menu yet.
    public static var calendarMenuEmpty: LocalizedStringResource {
        r("calendar_menu_empty", "Nothing on the menu yet.")
    }

    /// Pick recipes
    public static var calendarPickRecipes: LocalizedStringResource {
        r("calendar_pick_recipes", "Pick recipes")
    }

    /// Edit the menu
    public static var calendarEditMenu: LocalizedStringResource {
        r("calendar_edit_menu", "Edit the menu")
    }

    /// Search recipes
    public static var calendarSearchRecipes: LocalizedStringResource {
        r("calendar_search_recipes", "Search recipes")
    }

    /// No recipes yet
    public static var calendarNoRecipes: LocalizedStringResource {
        r("calendar_no_recipes", "No recipes yet")
    }

    /// Save a recipe first and it'll show up here.
    public static var calendarNoRecipesMessage: LocalizedStringResource {
        r("calendar_no_recipes_message", "Save a recipe first and it'll show up here.")
    }

    /// %lld recipes · %lld ingredients
    public static func calendarMenuSummary(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("calendar_menu_summary", "\(a0) recipes · \(a1) ingredients")
    }

    /// %lld ingredients
    public static func calendarIngredientCount(_ a0: Int) -> LocalizedStringResource {
        r("calendar_ingredient_count", "\(a0) ingredients")
    }

    /// %lld min
    public static func calendarMinutes(_ a0: Int) -> LocalizedStringResource {
        r("calendar_minutes", "\(a0) min")
    }

    /// Serves %lld
    public static func calendarServes(_ a0: Int) -> LocalizedStringResource {
        r("calendar_serves", "Serves \(a0)")
    }

    /// Send it all to the shopping list
    public static var calendarStockUp: LocalizedStringResource {
        r("calendar_stock_up", "Send it all to the shopping list")
    }

    /// Top up the shopping list
    public static var calendarStockUpAgain: LocalizedStringResource {
        r("calendar_stock_up_again", "Top up the shopping list")
    }

    /// %lld added to the list
    public static func calendarItemsAdded(_ a0: Int) -> LocalizedStringResource {
        r("calendar_items_added", "\(a0) added to the list")
    }

    /// %lld added · %lld already listed
    public static func calendarItemsAddedSkipped(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("calendar_items_added_skipped", "\(a0) added · \(a1) already listed")
    }

    /// Everything's already on the list.
    public static var calendarAllAlreadyListed: LocalizedStringResource {
        r("calendar_all_already_listed", "Everything's already on the list.")
    }

    /// %lld of %lld bought
    public static func calendarBoughtOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("calendar_bought_of", "\(a0) of \(a1) bought")
    }

    /// Add something to buy
    public static var calendarAddItemPlaceholder: LocalizedStringResource {
        r("calendar_add_item_placeholder", "Add something to buy")
    }

    /// +%lld more items
    public static func calendarMoreItems(_ a0: Int) -> LocalizedStringResource {
        r("calendar_more_items", "+\(a0) more items")
    }

    /// +%lld more
    public static func calendarMoreExpenses(_ a0: Int) -> LocalizedStringResource {
        r("calendar_more_expenses", "+\(a0) more")
    }

    /// Log what it cost
    public static var calendarLogSpend: LocalizedStringResource {
        r("calendar_log_spend", "Log what it cost")
    }

    /// of %@
    public static func calendarOfBudget(_ a0: String) -> LocalizedStringResource {
        r("calendar_of_budget", "of \(a0)")
    }

    /// %@ over
    public static func calendarOverBudget(_ a0: String) -> LocalizedStringResource {
        r("calendar_over_budget", "\(a0) over")
    }

    /// %@ left
    public static func calendarLeftToSpend(_ a0: String) -> LocalizedStringResource {
        r("calendar_left_to_spend", "\(a0) left")
    }

    /// Some of this was paid in another currency and isn't in the total.
    public static var calendarMixedCurrencies: LocalizedStringResource {
        r("calendar_mixed_currencies", "Some of this was paid in another currency and isn't in the total.")
    }

    /// Plan it out
    public static var calendarPlanInvitation: LocalizedStringResource {
        r("calendar_plan_invitation", "Plan it out")
    }

    /// Give it a budget, a menu, a shopping list or a ticket link. The house can see all of it.
    public static var calendarPlanInvitationMessage: LocalizedStringResource {
        r("calendar_plan_invitation_message", "Give it a budget, a menu, a shopping list or a ticket link. The house can see all of it.")
    }

    /// This event repeats
    public static var calendarScopeEditTitle: LocalizedStringResource {
        r("calendar_scope_edit_title", "This event repeats")
    }

    /// Change just this one, or every one of them?
    public static var calendarScopeEditMessage: LocalizedStringResource {
        r("calendar_scope_edit_message", "Change just this one, or every one of them?")
    }

    /// This event repeats
    public static var calendarScopeDeleteTitle: LocalizedStringResource {
        r("calendar_scope_delete_title", "This event repeats")
    }

    /// Delete just this one, or every one of them?
    public static var calendarScopeDeleteMessage: LocalizedStringResource {
        r("calendar_scope_delete_message", "Delete just this one, or every one of them?")
    }

    /// Just this one
    public static var calendarScopeThisEvent: LocalizedStringResource {
        r("calendar_scope_this_event", "Just this one")
    }

    /// All of them
    public static var calendarScopeAllEvents: LocalizedStringResource {
        r("calendar_scope_all_events", "All of them")
    }

    /// Skip this one
    public static var calendarSkipThisOne: LocalizedStringResource {
        r("calendar_skip_this_one", "Skip this one")
    }

    /// Delete all events
    public static var calendarDeleteSeries: LocalizedStringResource {
        r("calendar_delete_series", "Delete all events")
    }

    /// Delete event
    public static var calendarDeleteEvent: LocalizedStringResource {
        r("calendar_delete_event", "Delete event")
    }

    /// Delete this event…
    public static var calendarDeleteEventRepeating: LocalizedStringResource {
        r("calendar_delete_event_repeating", "Delete this event…")
    }

    /// Your recipes
    public static var calendarYourRecipes: LocalizedStringResource {
        r("calendar_your_recipes", "Your recipes")
    }

    /// Explore
    public static var calendarExploreRecipes: LocalizedStringResource {
        r("calendar_explore_recipes", "Explore")
    }

    /// %lld will be saved to your recipes
    public static func calendarWillSaveToHome(_ a0: Int) -> LocalizedStringResource {
        r("calendar_will_save_to_home", "\(a0) will be saved to your recipes")
    }

    /// These land on the household's shopping list, tagged for this event.
    public static var calendarShoppingHint: LocalizedStringResource {
        r("calendar_shopping_hint", "These land on the household's shopping list, tagged for this event.")
    }

    /// Extras only. The menu's ingredients are one tap away once this is saved.
    public static var calendarShoppingHintWithMenu: LocalizedStringResource {
        r("calendar_shopping_hint_with_menu", "Extras only. The menu's ingredients are one tap away once this is saved.")
    }

    /// Nothing to buy yet
    public static var calendarNothingToBuyYet: LocalizedStringResource {
        r("calendar_nothing_to_buy_yet", "Nothing to buy yet")
    }

    /// Events
    public static var homeStatsEventsTitle: LocalizedStringResource {
        r("home_stats_events_title", "Events")
    }

    /// Now
    public static var calendarNowBadge: LocalizedStringResource {
        r("calendar_now_badge", "Now")
    }

    /// Coming up
    public static var homeUpNextTitle: LocalizedStringResource {
        r("home_up_next_title", "Coming up")
    }

    /// Make it dinner that day
    public static var calendarMakeItDinner: LocalizedStringResource {
        r("calendar_make_it_dinner", "Make it dinner that day")
    }

    /// This is dinner that day
    public static var calendarIsDinner: LocalizedStringResource {
        r("calendar_is_dinner", "This is dinner that day")
    }

    /// Make it an occasion
    public static var dinnerMakeItAnOccasion: LocalizedStringResource {
        r("dinner_make_it_an_occasion", "Make it an occasion")
    }

    /// Adds it to the calendar with a menu, so it can carry a shopping list and a budget.
    public static var dinnerMakeItAnOccasionHint: LocalizedStringResource {
        r("dinner_make_it_an_occasion_hint", "Adds it to the calendar with a menu, so it can carry a shopping list and a budget.")
    }

    /// Dinner
    public static var dinnerOccasionFallbackTitle: LocalizedStringResource {
        r("dinner_occasion_fallback_title", "Dinner")
    }

    /// Part of %@
    public static func homeTonightPartOf(_ a0: String) -> LocalizedStringResource {
        r("home_tonight_part_of", "Part of \(a0)")
    }

    /// Starts at
    public static var dinnerOccasionStarts: LocalizedStringResource {
        r("dinner_occasion_starts", "Starts at")
    }

    /// Make an evening of it
    public static var dinnerMakeAnEveningOfIt: LocalizedStringResource {
        r("dinner_make_an_evening_of_it", "Make an evening of it")
    }

    /// Show less
    public static var calendarShowLess: LocalizedStringResource {
        r("calendar_show_less", "Show less")
    }

    /// End the round
    public static var dinnerRoundEnd: LocalizedStringResource {
        r("dinner_round_end", "End the round")
    }

    /// This closes the vote for everyone and leaves dinner undecided.
    public static var dinnerRoundEndMessage: LocalizedStringResource {
        r(
            "dinner_round_end_message",
            "This closes the vote for everyone and leaves dinner undecided."
        )
    }

    /// From the calendar
    public static var financeEventsTitle: LocalizedStringResource {
        r("finance_events_title", "From the calendar")
    }

    /// Monthly ceilings
    public static var financeBudgetCeilingsTitle: LocalizedStringResource {
        r("finance_budget_ceilings_title", "Monthly ceilings")
    }

    /// Event budgets
    public static var financeEventBudgetsTitle: LocalizedStringResource {
        r("finance_event_budgets_title", "Event budgets")
    }

    /// Repair estimates
    public static var financeRepairEstimatesTitle: LocalizedStringResource {
        r("finance_repair_estimates_title", "Repair estimates")
    }

    /// Currency
    public static var currencyPickerTitle: LocalizedStringResource {
        r("currency_picker_title", "Currency")
    }

    /// Search currencies
    public static var currencySearchPlaceholder: LocalizedStringResource {
        r("currency_search_placeholder", "Search currencies")
    }

    /// Recent
    public static var currencyRecent: LocalizedStringResource {
        r("currency_recent", "Recent")
    }

    /// In this home
    public static var currencyInThisHome: LocalizedStringResource {
        r("currency_in_this_home", "In this home")
    }

    /// All currencies
    public static var currencyAll: LocalizedStringResource {
        r("currency_all", "All currencies")
    }

    /// What the house is costing
    public static var financeRepairsTitle: LocalizedStringResource {
        r("finance_repairs_title", "What the house is costing")
    }

    /// of %@ estimated
    public static func financeRepairOfEstimate(_ a0: String) -> LocalizedStringResource {
        r("finance_repair_of_estimate", "of \(a0) estimated")
    }

    /// of %@
    public static func financeEventOfBudget(_ a0: String) -> LocalizedStringResource {
        r("finance_event_of_budget", "of \(a0)")
    }

    /// %lld expenses
    public static func financeEventExpenses(_ a0: Int) -> LocalizedStringResource {
        r("finance_event_expenses", "\(a0) expenses")
    }

    /// Dinner on %@
    public static func calendarIsDinnerOn(_ a0: String) -> LocalizedStringResource {
        r("calendar_is_dinner_on", "Dinner on \(a0)")
    }

    /// Make it dinner on %@
    public static func calendarMakeItDinnerOn(_ a0: String) -> LocalizedStringResource {
        r("calendar_make_it_dinner_on", "Make it dinner on \(a0)")
    }

    /// Sets this date only. Other repeats stay open.
    public static var calendarDinnerThisDateOnly: LocalizedStringResource {
        r(
            "calendar_dinner_this_date_only",
            "Sets this date only. Other repeats stay open."
        )
    }

    /// Clear filters
    public static var calendarClearFilters: LocalizedStringResource {
        r("calendar_clear_filters", "Clear filters")
    }

    /// Showing %1$lld of %2$lld
    public static func calendarFilterCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("calendar_filter_count", "Showing \(a0) of \(a1)")
    }

    /// Every event here is hidden by a filter.
    public static var calendarNoMatchesMessage: LocalizedStringResource {
        r("calendar_no_matches_message", "Every event here is hidden by a filter.")
    }

    /// %lld recipes on the menu
    public static func homeDinnerFromEventMenu(_ a0: Int) -> LocalizedStringResource {
        r("home_dinner_from_event_menu", "\(a0) recipes on the menu")
    }

    /// Make it tonight's dinner
    public static var homeDinnerFromEventAction: LocalizedStringResource {
        r("home_dinner_from_event_action", "Make it tonight's dinner")
    }

    /// Decide something else
    public static var homeDinnerFromEventOther: LocalizedStringResource {
        r("home_dinner_from_event_other", "Decide something else")
    }

    /// %lld results
    public static func calendarSearchResults(_ a0: Int) -> LocalizedStringResource {
        r("calendar_search_results", "\(a0) results")
    }

    /// Nothing in this window matches what you typed.
    public static var calendarSearchNoMatchesMessage: LocalizedStringResource {
        r(
            "calendar_search_no_matches_message",
            "Nothing in this window matches what you typed."
        )
    }

    /// Needs an answer
    public static var calendarFilterNeedsAnswer: LocalizedStringResource {
        r("calendar_filter_needs_answer", "Needs an answer")
    }

    /// Has a plan
    public static var calendarFilterHasPlan: LocalizedStringResource {
        r("calendar_filter_has_plan", "Has a plan")
    }

    /// Open
    public static var commonOpen: LocalizedStringResource {
        r("common_open", "Open")
    }

    /// Problems
    public static var homeStatsIssuesTitle: LocalizedStringResource {
        r("home_stats_issues_title", "Problems")
    }

    /// To fix %@
    public static func shoppingForRepair(_ a0: String) -> LocalizedStringResource {
        r("shopping_for_repair", "To fix \(a0)")
    }

    /// Board
    public static var issuesSectionBoard: LocalizedStringResource {
        r("issues_section_board", "Board")
    }

    /// List
    public static var issuesSectionList: LocalizedStringResource {
        r("issues_section_list", "List")
    }

    /// Rooms
    public static var issuesSectionRooms: LocalizedStringResource {
        r("issues_section_rooms", "Rooms")
    }

    /// History
    public static var issuesSectionHistory: LocalizedStringResource {
        r("issues_section_history", "History")
    }

    /// Report
    public static var issuesReport: LocalizedStringResource {
        r("issues_report", "Report")
    }

    /// Report a problem
    public static var issuesReportTitle: LocalizedStringResource {
        r("issues_report_title", "Report a problem")
    }

    /// Edit problem
    public static var issuesEditTitle: LocalizedStringResource {
        r("issues_edit_title", "Edit problem")
    }

    /// Report the first one
    public static var issuesReportFirst: LocalizedStringResource {
        r("issues_report_first", "Add the first problem")
    }

    /// Reported
    public static var issuesStatusReported: LocalizedStringResource {
        r("issues_status_reported", "Reported")
    }

    /// Seen
    public static var issuesStatusAcknowledged: LocalizedStringResource {
        r("issues_status_acknowledged", "Seen")
    }

    /// Booked
    public static var issuesStatusScheduled: LocalizedStringResource {
        r("issues_status_scheduled", "Booked")
    }

    /// Underway
    public static var issuesStatusInProgress: LocalizedStringResource {
        r("issues_status_in_progress", "Underway")
    }

    /// Stuck
    public static var issuesStatusBlocked: LocalizedStringResource {
        r("issues_status_blocked", "Stuck")
    }

    /// Fixed
    public static var issuesStatusFixed: LocalizedStringResource {
        r("issues_status_fixed", "Fixed")
    }

    /// Living with it
    public static var issuesStatusWontFix: LocalizedStringResource {
        r("issues_status_wont_fix", "Living with it")
    }

    /// We've seen it
    public static var issuesActionAcknowledge: LocalizedStringResource {
        r("issues_action_acknowledge", "We've seen it")
    }

    /// Book it in
    public static var issuesActionSchedule: LocalizedStringResource {
        r("issues_action_schedule", "Book it in")
    }

    /// Start work
    public static var issuesActionStart: LocalizedStringResource {
        r("issues_action_start", "Start work")
    }

    /// Back on it
    public static var issuesActionResume: LocalizedStringResource {
        r("issues_action_resume", "Back on it")
    }

    /// Mark it fixed
    public static var issuesActionMarkFixed: LocalizedStringResource {
        r("issues_action_mark_fixed", "Mark it fixed")
    }

    /// Open it again
    public static var issuesActionReopen: LocalizedStringResource {
        r("issues_action_reopen", "Open it again")
    }

    /// Cosmetic
    public static var issuesSeverityCosmetic: LocalizedStringResource {
        r("issues_severity_cosmetic", "Cosmetic")
    }

    /// Minor
    public static var issuesSeverityMinor: LocalizedStringResource {
        r("issues_severity_minor", "Minor")
    }

    /// Major
    public static var issuesSeverityMajor: LocalizedStringResource {
        r("issues_severity_major", "Major")
    }

    /// Urgent
    public static var issuesSeverityUrgent: LocalizedStringResource {
        r("issues_severity_urgent", "Urgent")
    }

    /// Annoying to look at. Nothing stops working.
    public static var issuesSeverityCosmeticHint: LocalizedStringResource {
        r("issues_severity_cosmetic_hint", "Annoying to look at. Nothing stops working.")
    }

    /// Needs doing at some point. Nobody's week changes.
    public static var issuesSeverityMinorHint: LocalizedStringResource {
        r("issues_severity_minor_hint", "Needs doing at some point. Nobody's week changes.")
    }

    /// Needs doing soon. Something people use is affected.
    public static var issuesSeverityMajorHint: LocalizedStringResource {
        r("issues_severity_major_hint", "Needs doing soon. Something people use is affected.")
    }

    /// Do not wait. It's unsafe, spreading, or costing money.
    public static var issuesSeverityUrgentHint: LocalizedStringResource {
        r("issues_severity_urgent_hint", "Do not wait. It's unsafe, spreading, or costing money.")
    }

    /// Kitchen
    public static var issuesAreaKitchen: LocalizedStringResource {
        r("issues_area_kitchen", "Kitchen")
    }

    /// Bathroom
    public static var issuesAreaBathroom: LocalizedStringResource {
        r("issues_area_bathroom", "Bathroom")
    }

    /// Bedroom
    public static var issuesAreaBedroom: LocalizedStringResource {
        r("issues_area_bedroom", "Bedroom")
    }

    /// Living room
    public static var issuesAreaLiving: LocalizedStringResource {
        r("issues_area_living", "Living room")
    }

    /// Hallway
    public static var issuesAreaHallway: LocalizedStringResource {
        r("issues_area_hallway", "Hallway")
    }

    /// Laundry
    public static var issuesAreaLaundry: LocalizedStringResource {
        r("issues_area_laundry", "Laundry")
    }

    /// Garage
    public static var issuesAreaGarage: LocalizedStringResource {
        r("issues_area_garage", "Garage")
    }

    /// Garden
    public static var issuesAreaGarden: LocalizedStringResource {
        r("issues_area_garden", "Garden")
    }

    /// Balcony
    public static var issuesAreaBalcony: LocalizedStringResource {
        r("issues_area_balcony", "Balcony")
    }

    /// Basement
    public static var issuesAreaBasement: LocalizedStringResource {
        r("issues_area_basement", "Basement")
    }

    /// Roof
    public static var issuesAreaRoof: LocalizedStringResource {
        r("issues_area_roof", "Roof")
    }

    /// Outside
    public static var issuesAreaExterior: LocalizedStringResource {
        r("issues_area_exterior", "Outside")
    }

    /// Whole home
    public static var issuesAreaWhole: LocalizedStringResource {
        r("issues_area_whole", "Whole home")
    }

    /// Somewhere else
    public static var issuesAreaOther: LocalizedStringResource {
        r("issues_area_other", "Somewhere else")
    }

    /// Inside
    public static var issuesRoomsIndoors: LocalizedStringResource {
        r("issues_rooms_indoors", "Inside")
    }

    /// Outside and shared
    public static var issuesRoomsOutdoors: LocalizedStringResource {
        r("issues_rooms_outdoors", "Outside and shared")
    }

    /// Plumbing
    public static var issuesCategoryPlumbing: LocalizedStringResource {
        r("issues_category_plumbing", "Plumbing")
    }

    /// Electrical
    public static var issuesCategoryElectrical: LocalizedStringResource {
        r("issues_category_electrical", "Electrical")
    }

    /// Heating & cooling
    public static var issuesCategoryHeating: LocalizedStringResource {
        r("issues_category_heating", "Heating & cooling")
    }

    /// Appliance
    public static var issuesCategoryAppliance: LocalizedStringResource {
        r("issues_category_appliance", "Appliance")
    }

    /// Furniture
    public static var issuesCategoryFurniture: LocalizedStringResource {
        r("issues_category_furniture", "Furniture")
    }

    /// Structural
    public static var issuesCategoryStructural: LocalizedStringResource {
        r("issues_category_structural", "Structural")
    }

    /// Internet & tech
    public static var issuesCategoryInternet: LocalizedStringResource {
        r("issues_category_internet", "Internet & tech")
    }

    /// Pests
    public static var issuesCategoryPest: LocalizedStringResource {
        r("issues_category_pest", "Pests")
    }

    /// Damp & mould
    public static var issuesCategoryDamp: LocalizedStringResource {
        r("issues_category_damp", "Damp & mould")
    }

    /// Safety
    public static var issuesCategorySafety: LocalizedStringResource {
        r("issues_category_safety", "Safety")
    }

    /// Paint & finish
    public static var issuesCategoryCosmetic: LocalizedStringResource {
        r("issues_category_cosmetic", "Paint & finish")
    }

    /// Something else
    public static var issuesCategoryOther: LocalizedStringResource {
        r("issues_category_other", "Something else")
    }

    /// open
    public static var issuesOpenLabel: LocalizedStringResource {
        r("issues_open_label", "open")
    }

    /// How the house is holding up
    public static var issuesHealthLabel: LocalizedStringResource {
        r("issues_health_label", "How the house is holding up")
    }

    /// %lld things to sort out
    public static func issuesOpenTitle(_ a0: Int) -> LocalizedStringResource {
        r("issues_open_title", "\(a0) things to sort out")
    }

    /// Everything the household has said is broken and not yet fixed.
    public static var issuesOpenMessage: LocalizedStringResource {
        r("issues_open_message", "Everything the household has said is broken and not yet fixed.")
    }

    /// Nothing broken
    public static var issuesAllClearTitle: LocalizedStringResource {
        r("issues_all_clear_title", "Nothing broken")
    }

    /// Every problem anyone reported has been dealt with. Enjoy it while it lasts.
    public static var issuesAllClearMessage: LocalizedStringResource {
        r("issues_all_clear_message", "Every problem anyone reported has been dealt with. Enjoy it while it lasts.")
    }

    /// %lld urgent
    public static func issuesUrgentCount(_ a0: Int) -> LocalizedStringResource {
        r("issues_urgent_count", "\(a0) urgent")
    }

    /// %lld overdue
    public static func issuesOverdueCount(_ a0: Int) -> LocalizedStringResource {
        r("issues_overdue_count", "\(a0) overdue")
    }

    /// %lld unclaimed
    public static func issuesUnassignedCount(_ a0: Int) -> LocalizedStringResource {
        r("issues_unassigned_count", "\(a0) unclaimed")
    }

    /// %lld fixed this month
    public static func issuesFixedThisMonth(_ a0: Int) -> LocalizedStringResource {
        r("issues_fixed_this_month", "\(a0) fixed this month")
    }

    /// Needs you
    public static var issuesAttentionTitle: LocalizedStringResource {
        r("issues_attention_title", "Needs you")
    }

    /// Worst first, then whatever is late
    public static var issuesAttentionSubtitle: LocalizedStringResource {
        r("issues_attention_subtitle", "Worst first, then whatever is late")
    }

    /// Gone quiet
    public static var issuesQuietTitle: LocalizedStringResource {
        r("issues_quiet_title", "Gone quiet")
    }

    /// Nobody has touched these in a week
    public static var issuesQuietSubtitle: LocalizedStringResource {
        r("issues_quiet_subtitle", "Nobody has touched these in a week")
    }

    /// Nobody's job yet
    public static var issuesUnassignedTitle: LocalizedStringResource {
        r("issues_unassigned_title", "Nobody's job yet")
    }

    /// Put a name against one and it starts moving
    public static var issuesUnassignedSubtitle: LocalizedStringResource {
        r("issues_unassigned_subtitle", "Put a name against one and it starts moving")
    }

    /// Keeps happening
    public static var issuesRepeatsTitle: LocalizedStringResource {
        r("issues_repeats_title", "Keeps happening")
    }

    /// Same room, same kind of fault
    public static var issuesRepeatsSubtitle: LocalizedStringResource {
        r("issues_repeats_subtitle", "Same room, same kind of fault")
    }

    /// %lld times
    public static func issuesRepeatsCount(_ a0: Int) -> LocalizedStringResource {
        r("issues_repeats_count", "\(a0) times")
    }

    /// Search problems, rooms, trades
    public static var issuesSearchPlaceholder: LocalizedStringResource {
        r("issues_search_placeholder", "Search problems, rooms, trades")
    }

    /// Mine
    public static var issuesFilterMine: LocalizedStringResource {
        r("issues_filter_mine", "Mine")
    }

    /// Still open
    public static var issuesFilterOpen: LocalizedStringResource {
        r("issues_filter_open", "Still open")
    }

    /// Filter by status
    public static var issuesFilterStatusLabel: LocalizedStringResource {
        r("issues_filter_status_label", "Filter by status")
    }

    /// Sort
    public static var issuesSortLabel: LocalizedStringResource {
        r("issues_sort_label", "Sort")
    }

    /// Needs attention
    public static var issuesSortAttention: LocalizedStringResource {
        r("issues_sort_attention", "Needs attention")
    }

    /// Newest
    public static var issuesSortNewest: LocalizedStringResource {
        r("issues_sort_newest", "Newest")
    }

    /// Longest standing
    public static var issuesSortOldest: LocalizedStringResource {
        r("issues_sort_oldest", "Longest standing")
    }

    /// By deadline
    public static var issuesSortDue: LocalizedStringResource {
        r("issues_sort_due", "By deadline")
    }

    /// How bad
    public static var issuesSortSeverity: LocalizedStringResource {
        r("issues_sort_severity", "How bad")
    }

    /// Showing
    public static var issuesShowingCount: LocalizedStringResource {
        r("issues_showing_count", "Showing")
    }

    /// Matches
    public static var issuesFilteredCount: LocalizedStringResource {
        r("issues_filtered_count", "Matches")
    }

    /// Clear
    public static var issuesClearFilters: LocalizedStringResource {
        r("issues_clear_filters", "Clear")
    }

    /// Nothing matches
    public static var issuesNoMatchesTitle: LocalizedStringResource {
        r("issues_no_matches_title", "Nothing matches")
    }

    /// No problem fits what you're filtering for.
    public static var issuesNoMatchesMessage: LocalizedStringResource {
        r("issues_no_matches_message", "No problem fits what you're filtering for.")
    }

    /// All sorted
    public static var issuesNothingOpenTitle: LocalizedStringResource {
        r("issues_nothing_open_title", "All sorted")
    }

    /// Nothing is outstanding right now.
    public static var issuesNothingOpenMessage: LocalizedStringResource {
        r("issues_nothing_open_message", "Nothing is outstanding right now.")
    }

    /// Nothing reported yet
    public static var issuesEmptyTitle: LocalizedStringResource {
        r("issues_empty_title", "Nothing reported yet")
    }

    /// When something breaks, put it here. The household sees it, and it stops living in somebody's head.
    public static var issuesEmptyMessage: LocalizedStringResource {
        r("issues_empty_message", "When something breaks, put it here. The household sees it, and it stops living in somebody's head.")
    }

    /// Deleted %@
    public static func issuesDeleted(_ a0: String) -> LocalizedStringResource {
        r("issues_deleted", "Deleted \(a0)")
    }

    /// %lldd old
    public static func issuesAgeDays(_ a0: Int) -> LocalizedStringResource {
        r("issues_age_days", "\(a0)d old")
    }

    /// Due today
    public static var issuesDueToday: LocalizedStringResource {
        r("issues_due_today", "Due today")
    }

    /// in %lldd
    public static func issuesDueIn(_ a0: Int) -> LocalizedStringResource {
        r("issues_due_in", "in \(a0)d")
    }

    /// By %@
    public static func issuesDueOn(_ a0: String) -> LocalizedStringResource {
        r("issues_due_on", "By \(a0)")
    }

    /// %lldd late
    public static func issuesOverdueBy(_ a0: Int) -> LocalizedStringResource {
        r("issues_overdue_by", "\(a0)d late")
    }

    /// %lld parts
    public static func issuesPartsPending(_ a0: Int) -> LocalizedStringResource {
        r("issues_parts_pending", "\(a0) parts")
    }

    /// chore
    public static var issuesHasChore: LocalizedStringResource {
        r("issues_has_chore", "chore")
    }

    /// booked
    public static var issuesHasVisit: LocalizedStringResource {
        r("issues_has_visit", "booked")
    }

    /// Under warranty
    public static var issuesUnderWarranty: LocalizedStringResource {
        r("issues_under_warranty", "Under warranty")
    }

    /// %lld
    public static func issuesMeTooCount(_ a0: Int) -> LocalizedStringResource {
        r("issues_me_too_count", "\(a0)")
    }

    /// Happening to me too
    public static var issuesMeTooAccessibility: LocalizedStringResource {
        r("issues_me_too_accessibility", "Happening to me too")
    }

    /// Happening to me too
    public static var issuesMeTooAdd: LocalizedStringResource {
        r("issues_me_too_add", "Happening to me too")
    }

    /// Not happening to me
    public static var issuesMeTooUndo: LocalizedStringResource {
        r("issues_me_too_undo", "Not happening to me")
    }

    /// Around the house
    public static var issuesRoomsTitle: LocalizedStringResource {
        r("issues_rooms_title", "Around the house")
    }

    /// Where things keep going wrong
    public static var issuesRoomsSubtitle: LocalizedStringResource {
        r("issues_rooms_subtitle", "Where things keep going wrong")
    }

    /// Nothing outstanding in the %@.
    public static func issuesRoomClear(_ a0: String) -> LocalizedStringResource {
        r("issues_room_clear", "Nothing outstanding in the \(a0).")
    }

    /// Already dealt with
    public static var issuesHistoryTitle: LocalizedStringResource {
        r("issues_history_title", "Already dealt with")
    }

    /// Nothing settled yet
    public static var issuesHistoryEmptyTitle: LocalizedStringResource {
        r("issues_history_empty_title", "Nothing settled yet")
    }

    /// Fixed problems land here, with what fixed them.
    public static var issuesHistoryEmptyMessage: LocalizedStringResource {
        r("issues_history_empty_message", "Fixed problems land here, with what fixed them.")
    }

    /// What this house costs
    public static var issuesUpkeepTitle: LocalizedStringResource {
        r("issues_upkeep_title", "What this house costs")
    }

    /// Repairs over the last year
    public static var issuesUpkeepSubtitle: LocalizedStringResource {
        r("issues_upkeep_subtitle", "Repairs over the last year")
    }

    /// Fixed this month
    public static var issuesDigestFixedMonth: LocalizedStringResource {
        r("issues_digest_fixed_month", "Fixed this month")
    }

    /// Typical time to fix
    public static var issuesDigestTypicalFix: LocalizedStringResource {
        r("issues_digest_typical_fix", "Typical time to fix")
    }

    /// Spent this year
    public static var issuesDigestSpentYear: LocalizedStringResource {
        r("issues_digest_spent_year", "Spent this year")
    }

    /// %lld days
    public static func issuesDigestDays(_ a0: Int) -> LocalizedStringResource {
        r("issues_digest_days", "\(a0) days")
    }

    /// %@ of that was this month.
    public static func issuesDigestSpentMonth(_ a0: String) -> LocalizedStringResource {
        r("issues_digest_spent_month", "\(a0) of that was this month.")
    }

    /// Reported by %@ · %@
    public static func issuesReportedBy(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("issues_reported_by", "Reported by \(a0) · \(a1)")
    }

    /// Assign
    public static var issuesAssign: LocalizedStringResource {
        r("issues_assign", "Assign")
    }

    /// Take the name off
    public static var issuesUnassign: LocalizedStringResource {
        r("issues_unassign", "Take the name off")
    }

    /// You
    public static var issuesYou: LocalizedStringResource {
        r("issues_you", "You")
    }

    /// Someone
    public static var issuesSomeone: LocalizedStringResource {
        r("issues_someone", "Someone")
    }

    /// Nobody yet
    public static var issuesNobody: LocalizedStringResource {
        r("issues_nobody", "Nobody yet")
    }

    /// Covered to %@
    public static func issuesWarrantyUntil(_ a0: String) -> LocalizedStringResource {
        r("issues_warranty_until", "Covered to \(a0)")
    }

    /// Move to
    public static var issuesMoveTo: LocalizedStringResource {
        r("issues_move_to", "Move to")
    }

    /// Delete this problem?
    public static var issuesDeleteTitle: LocalizedStringResource {
        r("issues_delete_title", "Delete this problem?")
    }

    /// Its history goes with it. Parts on the shopping list and money in the ledger stay where they are.
    public static var issuesDeleteMessage: LocalizedStringResource {
        r("issues_delete_message", "Its history goes with it. Parts on the shopping list and money in the ledger stay where they are.")
    }

    /// The chore is done
    public static var issuesVerdictTitle: LocalizedStringResource {
        r("issues_verdict_title", "The chore is done")
    }

    /// Somebody finished the chore for this. Did it actually fix the problem?
    public static var issuesVerdictMessage: LocalizedStringResource {
        r("issues_verdict_message", "Somebody finished the chore for this. Did it actually fix the problem?")
    }

    /// Yes, fixed
    public static var issuesVerdictFixed: LocalizedStringResource {
        r("issues_verdict_fixed", "Yes, fixed")
    }

    /// Not yet
    public static var issuesVerdictNotYet: LocalizedStringResource {
        r("issues_verdict_not_yet", "Not yet")
    }

    /// The plan
    public static var issuesPlanTitle: LocalizedStringResource {
        r("issues_plan_title", "The plan")
    }

    /// Nothing arranged yet
    public static var issuesPlanSubtitle: LocalizedStringResource {
        r("issues_plan_subtitle", "Nothing arranged yet")
    }

    /// Chore
    public static var issuesPlanChore: LocalizedStringResource {
        r("issues_plan_chore", "Chore")
    }

    /// Make it a chore
    public static var issuesPlanMakeChore: LocalizedStringResource {
        r("issues_plan_make_chore", "Make it a chore")
    }

    /// Done
    public static var issuesChoreDone: LocalizedStringResource {
        r("issues_chore_done", "Done")
    }

    /// Visit
    public static var issuesPlanVisit: LocalizedStringResource {
        r("issues_plan_visit", "Visit")
    }

    /// Book a visit
    public static var issuesPlanBookVisit: LocalizedStringResource {
        r("issues_plan_book_visit", "Book a visit")
    }

    /// Move the visit
    public static var issuesPlanMoveVisit: LocalizedStringResource {
        r("issues_plan_move_visit", "Move the visit")
    }

    /// Parts
    public static var issuesPlanParts: LocalizedStringResource {
        r("issues_plan_parts", "Parts")
    }

    /// Add parts
    public static var issuesPlanAddParts: LocalizedStringResource {
        r("issues_plan_add_parts", "Add parts")
    }

    /// %lld of %lld bought
    public static func issuesPartsProgress(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("issues_parts_progress", "\(a0) of \(a1) bought")
    }

    /// What it cost
    public static var issuesPlanCost: LocalizedStringResource {
        r("issues_plan_cost", "What it cost")
    }

    /// Log what it cost
    public static var issuesPlanLogCost: LocalizedStringResource {
        r("issues_plan_log_cost", "Log what it cost")
    }

    /// %@ of %@
    public static func issuesCostOfEstimate(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("issues_cost_of_estimate", "\(a0) of \(a1)")
    }

    /// Estimated %@
    public static func issuesEstimateOnly(_ a0: String) -> LocalizedStringResource {
        r("issues_estimate_only", "Estimated \(a0)")
    }

    /// Who to call
    public static var issuesVendorTitle: LocalizedStringResource {
        r("issues_vendor_title", "Who to call")
    }

    /// Website
    public static var issuesVendorWebsite: LocalizedStringResource {
        r("issues_vendor_website", "Website")
    }

    /// Plumber, electrician, landlord…
    public static var issuesVendorNamePlaceholder: LocalizedStringResource {
        r("issues_vendor_name_placeholder", "Plumber, electrician, landlord…")
    }

    /// Phone number
    public static var issuesVendorPhonePlaceholder: LocalizedStringResource {
        r("issues_vendor_phone_placeholder", "Phone number")
    }

    /// Website or booking link
    public static var issuesVendorUrlPlaceholder: LocalizedStringResource {
        r("issues_vendor_url_placeholder", "Website or booking link")
    }

    /// Last time this went
    public static var issuesPreviouslyTitle: LocalizedStringResource {
        r("issues_previously_title", "Last time this went")
    }

    /// Same room, same kind of fault
    public static var issuesPreviouslySubtitle: LocalizedStringResource {
        r("issues_previously_subtitle", "Same room, same kind of fault")
    }

    /// What's happened
    public static var issuesTimelineTitle: LocalizedStringResource {
        r("issues_timeline_title", "What's happened")
    }

    /// Add a note…
    public static var issuesCommentPlaceholder: LocalizedStringResource {
        r("issues_comment_placeholder", "Add a note…")
    }

    /// Post
    public static var issuesPostComment: LocalizedStringResource {
        r("issues_post_comment", "Post")
    }

    /// Moved it to %@
    public static func issuesMovedTo(_ a0: String) -> LocalizedStringResource {
        r("issues_moved_to", "Moved it to \(a0)")
    }

    /// Moved it from %@ to %@
    public static func issuesMovedFromTo(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("issues_moved_from_to", "Moved it from \(a0) to \(a1)")
    }

    /// Uploading %lld photos…
    public static func issuesUploading(_ a0: Int) -> LocalizedStringResource {
        r("issues_uploading", "Uploading \(a0) photos…")
    }

    /// Photos
    public static var issuesPhotosTitle: LocalizedStringResource {
        r("issues_photos_title", "Photos")
    }

    /// A picture saves a paragraph, and the plumber will ask for one
    public static var issuesPhotosSubtitle: LocalizedStringResource {
        r("issues_photos_subtitle", "A picture saves a paragraph, and the plumber will ask for one")
    }

    /// Add
    public static var issuesAddPhoto: LocalizedStringResource {
        r("issues_add_photo", "Add")
    }

    /// Remove photo
    public static var issuesPhotoRemove: LocalizedStringResource {
        r("issues_photo_remove", "Remove photo")
    }

    /// %lld photos
    public static func issuesPhotosAccessibility(_ a0: Int) -> LocalizedStringResource {
        r("issues_photos_accessibility", "\(a0) photos")
    }

    /// What's wrong?
    public static var issuesTitlePlaceholder: LocalizedStringResource {
        r("issues_title_placeholder", "What's wrong?")
    }

    /// Anything that would help whoever fixes it
    public static var issuesDetailsPlaceholder: LocalizedStringResource {
        r("issues_details_placeholder", "Anything that would help whoever fixes it")
    }

    /// How bad is it?
    public static var issuesHowBadTitle: LocalizedStringResource {
        r("issues_how_bad_title", "How bad is it?")
    }

    /// Where is it?
    public static var issuesWhereTitle: LocalizedStringResource {
        r("issues_where_title", "Where is it?")
    }

    /// What kind of problem?
    public static var issuesWhatKindTitle: LocalizedStringResource {
        r("issues_what_kind_title", "What kind of problem?")
    }

    /// Really: who would you call about it
    public static var issuesWhatKindSubtitle: LocalizedStringResource {
        r("issues_what_kind_subtitle", "Really: who would you call about it")
    }

    /// Whose job is it?
    public static var issuesWhoTitle: LocalizedStringResource {
        r("issues_who_title", "Whose job is it?")
    }

    /// Deadline, cost, who to call
    public static var issuesMoreTitle: LocalizedStringResource {
        r("issues_more_title", "Deadline, cost, who to call")
    }

    /// Has a deadline
    public static var issuesDeadlineTitle: LocalizedStringResource {
        r("issues_deadline_title", "Has a deadline")
    }

    /// Sorted by
    public static var issuesDeadlineBy: LocalizedStringResource {
        r("issues_deadline_by", "Sorted by")
    }

    /// What might it cost?
    public static var issuesEstimateTitle: LocalizedStringResource {
        r("issues_estimate_title", "What might it cost?")
    }

    /// A guess is fine. Receipts logged against this are totalled separately.
    public static var issuesEstimateHint: LocalizedStringResource {
        r("issues_estimate_hint", "A guess is fine. Receipts logged against this are totalled separately.")
    }

    /// Still under warranty
    public static var issuesWarrantyTitle: LocalizedStringResource {
        r("issues_warranty_title", "Still under warranty")
    }

    /// Worth knowing before anybody pays for it
    public static var issuesWarrantyHint: LocalizedStringResource {
        r("issues_warranty_hint", "Worth knowing before anybody pays for it")
    }

    /// Covered until
    public static var issuesWarrantyUntilLabel: LocalizedStringResource {
        r("issues_warranty_until_label", "Covered until")
    }

    /// Say what's wrong first.
    public static var issuesErrorTitle: LocalizedStringResource {
        r("issues_error_title", "Say what's wrong first.")
    }

    /// Write something first.
    public static var issuesErrorComment: LocalizedStringResource {
        r("issues_error_comment", "Write something first.")
    }

    /// The visit ends before it starts.
    public static var issuesErrorVisitOrder: LocalizedStringResource {
        r("issues_error_visit_order", "The visit ends before it starts.")
    }

    /// What fixed it?
    public static var issuesResolutionPrompt: LocalizedStringResource {
        r("issues_resolution_prompt", "What fixed it?")
    }

    /// Replaced the washer, took ten minutes
    public static var issuesResolutionPlaceholder: LocalizedStringResource {
        r("issues_resolution_placeholder", "Replaced the washer, took ten minutes")
    }

    /// What is it waiting for?
    public static var issuesBlockedPrompt: LocalizedStringResource {
        r("issues_blocked_prompt", "What is it waiting for?")
    }

    /// Waiting on the landlord to call back
    public static var issuesBlockedPlaceholder: LocalizedStringResource {
        r("issues_blocked_placeholder", "Waiting on the landlord to call back")
    }

    /// Anything to add?
    public static var issuesStatusNotePrompt: LocalizedStringResource {
        r("issues_status_note_prompt", "Anything to add?")
    }

    /// Optional
    public static var issuesStatusNotePlaceholder: LocalizedStringResource {
        r("issues_status_note_placeholder", "Optional")
    }

    /// You can leave this blank. The move is recorded either way.
    public static var issuesStatusNoteOptional: LocalizedStringResource {
        r("issues_status_note_optional", "You can leave this blank. The move is recorded either way.")
    }

    /// Parts to buy
    public static var issuesPartsTitle: LocalizedStringResource {
        r("issues_parts_title", "Parts to buy")
    }

    /// One per line. They go on the household shopping list under this repair.
    public static var issuesPartsHint: LocalizedStringResource {
        r("issues_parts_hint", "One per line. They go on the household shopping list under this repair.")
    }

    /// Washer PTFE tape New trap
    public static var issuesPartsPlaceholder: LocalizedStringResource {
        r("issues_parts_placeholder", "Washer\nPTFE tape\nNew trap")
    }

    /// Anything already on the list is skipped.
    public static var issuesPartsSkipNote: LocalizedStringResource {
        r("issues_parts_skip_note", "Anything already on the list is skipped.")
    }

    /// Already on the list
    public static var issuesPartsAlreadyTitle: LocalizedStringResource {
        r("issues_parts_already_title", "Already on the list")
    }

    /// All %lld were already on the shopping list.
    public static func issuesPartsAlreadyMessage(_ a0: Int) -> LocalizedStringResource {
        r("issues_parts_already_message", "All \(a0) were already on the shopping list.")
    }

    /// Book a visit
    public static var issuesVisitTitle: LocalizedStringResource {
        r("issues_visit_title", "Book a visit")
    }

    /// Book
    public static var issuesVisitBook: LocalizedStringResource {
        r("issues_visit_book", "Book")
    }

    /// When
    public static var issuesVisitWhen: LocalizedStringResource {
        r("issues_visit_when", "When")
    }

    /// How long to keep free
    public static var issuesVisitLength: LocalizedStringResource {
        r("issues_visit_length", "How long to keep free")
    }

    /// %lld min
    public static func issuesVisitMinutes(_ a0: Int) -> LocalizedStringResource {
        r("issues_visit_minutes", "\(a0) min")
    }

    /// Who's coming
    public static var issuesVisitWhoPlaceholder: LocalizedStringResource {
        r("issues_visit_who_placeholder", "Who's coming")
    }

    /// Where to meet them
    public static var issuesVisitWherePlaceholder: LocalizedStringResource {
        r("issues_visit_where_placeholder", "Where to meet them")
    }

    /// Remind the household
    public static var issuesVisitRemindTitle: LocalizedStringResource {
        r("issues_visit_remind_title", "Remind the household")
    }

    /// No reminder
    public static var issuesRemindNone: LocalizedStringResource {
        r("issues_remind_none", "No reminder")
    }

    /// An hour before
    public static var issuesRemindHour: LocalizedStringResource {
        r("issues_remind_hour", "An hour before")
    }

    /// Four hours before
    public static var issuesRemindFourHours: LocalizedStringResource {
        r("issues_remind_four_hours", "Four hours before")
    }

    /// The day before
    public static var issuesRemindDayBefore: LocalizedStringResource {
        r("issues_remind_day_before", "The day before")
    }

    // MARK: Profile photo

    /// Profile Photo
    public static var avatarDialogTitle: LocalizedStringResource {
        r("avatar_dialog_title", "Profile Photo")
    }

    /// Choose Photo
    public static var avatarChoosePhoto: LocalizedStringResource {
        r("avatar_choose_photo", "Choose Photo")
    }

    /// Remove Photo
    public static var avatarRemovePhoto: LocalizedStringResource {
        r("avatar_remove_photo", "Remove Photo")
    }

    /// Change profile photo
    public static var avatarChangePhoto: LocalizedStringResource {
        r("avatar_change_photo", "Change profile photo")
    }

    /// Add a profile photo
    public static var avatarAddPhoto: LocalizedStringResource {
        r("avatar_add_photo", "Add a profile photo")
    }

    /// That photo could not be opened. Try another one.
    public static var avatarUnreadable: LocalizedStringResource {
        r("avatar_unreadable", "That photo could not be opened. Try another one.")
    }

    /// Move and Scale
    public static var avatarCropTitle: LocalizedStringResource {
        r("avatar_crop_title", "Move and Scale")
    }

    /// Drag to move the photo, pinch to zoom.
    public static var avatarCropHint: LocalizedStringResource {
        r("avatar_crop_hint", "Drag to move the photo, pinch to zoom.")
    }

    /// Use Photo
    public static var avatarCropConfirm: LocalizedStringResource {
        r("avatar_crop_confirm", "Use Photo")
    }

    /// That photo could not be prepared. Try another one.
    public static var avatarCropFailedMessage: LocalizedStringResource {
        r("avatar_crop_failed_message", "That photo could not be prepared. Try another one.")
    }

    /// Photo position
    public static var avatarCropAccessibilityLabel: LocalizedStringResource {
        r("avatar_crop_accessibility_label", "Photo position")
    }

    /// Zoomed to 120 percent
    public static func avatarCropAccessibilityValue(_ a0: Int) -> LocalizedStringResource {
        r("avatar_crop_accessibility_value", "Zoomed to \(a0) percent")
    }

    /// 4 members
    public static func membersAccessibility(_ a0: Int) -> LocalizedStringResource {
        r("members_accessibility", "\(a0) members")
    }

    /// Take Photo
    public static var avatarTakePhoto: LocalizedStringResource {
        r("avatar_take_photo", "Take Photo")
    }

    /// Use the camera now
    public static var avatarTakePhotoDetail: LocalizedStringResource {
        r("avatar_take_photo_detail", "Use the camera now")
    }

    /// Pick one you already have
    public static var avatarChoosePhotoDetail: LocalizedStringResource {
        r("avatar_choose_photo_detail", "Pick one you already have")
    }

    /// View Photo
    public static var avatarViewPhoto: LocalizedStringResource {
        r("avatar_view_photo", "View Photo")
    }

    /// See it full screen
    public static var avatarViewPhotoDetail: LocalizedStringResource {
        r("avatar_view_photo_detail", "See it full screen")
    }

    /// Go back to your initials
    public static var avatarRemovePhotoDetail: LocalizedStringResource {
        r("avatar_remove_photo_detail", "Go back to your initials")
    }

    /// Someone
    public static var avatarSomeone: LocalizedStringResource {
        r("avatar_someone", "Someone")
    }

    /// Photo of Ada
    public static func avatarViewerAccessibility(_ a0: String) -> LocalizedStringResource {
        r("avatar_viewer_accessibility", "Photo of \(a0)")
    }

    // MARK: - Notifications and updates

    /// Notifications
    public static var inboxTitle: LocalizedStringResource {
        r("inbox_title", "Notifications")
    }

    /// Notifications and updates
    public static var inboxOpenPanel: LocalizedStringResource {
        r("inbox_open_panel", "Notifications and updates")
    }

    /// Nothing new
    public static var inboxNothingNew: LocalizedStringResource {
        r("inbox_nothing_new", "Nothing new")
    }

    /// Activity
    public static var inboxTabActivity: LocalizedStringResource {
        r("inbox_tab_activity", "Activity")
    }

    /// Updates
    public static var inboxTabUpdates: LocalizedStringResource {
        r("inbox_tab_updates", "Updates")
    }

    /// Mark all as read
    public static var inboxMarkAllRead: LocalizedStringResource {
        r("inbox_mark_all_read", "Mark all as read")
    }

    /// Manage updates
    public static var inboxAdminOpen: LocalizedStringResource {
        r("inbox_admin_open", "Manage updates")
    }

    /// All
    public static var inboxFilterAll: LocalizedStringResource {
        r("inbox_filter_all", "All")
    }

    /// Unread
    public static var inboxFilterUnread: LocalizedStringResource {
        r("inbox_filter_unread", "Unread")
    }

    /// Clear filters
    public static var inboxClearFilters: LocalizedStringResource {
        r("inbox_clear_filters", "Clear filters")
    }

    /// Today
    public static var inboxDayToday: LocalizedStringResource {
        r("inbox_day_today", "Today")
    }

    /// Yesterday
    public static var inboxDayYesterday: LocalizedStringResource {
        r("inbox_day_yesterday", "Yesterday")
    }

    /// Nothing has happened yet
    public static var inboxEmptyActivityTitle: LocalizedStringResource {
        r("inbox_empty_activity_title", "Nothing has happened yet")
    }

    /// When somebody adds to the shopping, ticks off a chore or reports a problem, it shows up here.
    public static var inboxEmptyActivityMessage: LocalizedStringResource {
        r("inbox_empty_activity_message", "When somebody adds to the shopping, ticks off a chore or reports a problem, it shows up here.")
    }

    /// Nothing matches
    public static var inboxEmptyFilteredTitle: LocalizedStringResource {
        r("inbox_empty_filtered_title", "Nothing matches")
    }

    /// There is more here. This filter is just hiding it.
    public static var inboxEmptyFilteredMessage: LocalizedStringResource {
        r("inbox_empty_filtered_message", "There is more here. This filter is just hiding it.")
    }

    /// No updates yet
    public static var inboxEmptyUpdatesTitle: LocalizedStringResource {
        r("inbox_empty_updates_title", "No updates yet")
    }

    /// New features and fixes will be announced here.
    public static var inboxEmptyUpdatesMessage: LocalizedStringResource {
        r("inbox_empty_updates_message", "New features and fixes will be announced here.")
    }

    /// New
    public static var inboxNew: LocalizedStringResource {
        r("inbox_new", "New")
    }

    /// Pinned
    public static var inboxPinned: LocalizedStringResource {
        r("inbox_pinned", "Pinned")
    }

    /// Coming soon
    public static var inboxComingSoon: LocalizedStringResource {
        r("inbox_coming_soon", "Coming soon")
    }

    /// Chores
    public static var inboxCategoryTasks: LocalizedStringResource {
        r("inbox_category_tasks", "Chores")
    }

    /// Shopping
    public static var inboxCategoryShopping: LocalizedStringResource {
        r("inbox_category_shopping", "Shopping")
    }

    /// Money
    public static var inboxCategoryFinance: LocalizedStringResource {
        r("inbox_category_finance", "Money")
    }

    /// Calendar
    public static var inboxCategoryCalendar: LocalizedStringResource {
        r("inbox_category_calendar", "Calendar")
    }

    /// Problems
    public static var inboxCategoryIssues: LocalizedStringResource {
        r("inbox_category_issues", "Problems")
    }

    /// Notes
    public static var inboxCategoryNotes: LocalizedStringResource {
        r("inbox_category_notes", "Notes")
    }

    /// Messages
    public static var inboxCategoryMessages: LocalizedStringResource {
        r("inbox_category_messages", "Messages")
    }

    /// Films
    public static var inboxCategoryMovies: LocalizedStringResource {
        r("inbox_category_movies", "Films")
    }

    /// Meals
    public static var inboxCategoryMeals: LocalizedStringResource {
        r("inbox_category_meals", "Meals")
    }

    /// Recipes
    public static var inboxCategoryRecipes: LocalizedStringResource {
        r("inbox_category_recipes", "Recipes")
    }

    /// Votes
    public static var inboxCategoryPolls: LocalizedStringResource {
        r("inbox_category_polls", "Votes")
    }

    /// Household
    public static var inboxCategoryHome: LocalizedStringResource {
        r("inbox_category_home", "Household")
    }

    /// Other
    public static var inboxCategoryOther: LocalizedStringResource {
        r("inbox_category_other", "Other")
    }

    /// Feature
    public static var inboxKindFeature: LocalizedStringResource {
        r("inbox_kind_feature", "Feature")
    }

    /// Improvement
    public static var inboxKindImprovement: LocalizedStringResource {
        r("inbox_kind_improvement", "Improvement")
    }

    /// Fix
    public static var inboxKindFix: LocalizedStringResource {
        r("inbox_kind_fix", "Fix")
    }

    /// News
    public static var inboxKindAnnouncement: LocalizedStringResource {
        r("inbox_kind_announcement", "News")
    }

    /// Updates
    public static var inboxAdminTitle: LocalizedStringResource {
        r("inbox_admin_title", "Updates")
    }

    /// Write an update
    public static var inboxAdminNew: LocalizedStringResource {
        r("inbox_admin_new", "Write an update")
    }

    /// New update
    public static var inboxAdminNewTitle: LocalizedStringResource {
        r("inbox_admin_new_title", "New update")
    }

    /// Edit update
    public static var inboxAdminEditTitle: LocalizedStringResource {
        r("inbox_admin_edit_title", "Edit update")
    }

    /// Nothing written yet
    public static var inboxAdminEmptyTitle: LocalizedStringResource {
        r("inbox_admin_empty_title", "Nothing written yet")
    }

    /// Release notes you write here show up on everybody's Updates tab.
    public static var inboxAdminEmptyMessage: LocalizedStringResource {
        r("inbox_admin_empty_message", "Release notes you write here show up on everybody's Updates tab.")
    }

    /// Drafts
    public static var inboxAdminDrafts: LocalizedStringResource {
        r("inbox_admin_drafts", "Drafts")
    }

    /// Nobody can see these yet
    public static var inboxAdminDraftsNote: LocalizedStringResource {
        r("inbox_admin_drafts_note", "Nobody can see these yet")
    }

    /// Draft
    public static var inboxAdminDraft: LocalizedStringResource {
        r("inbox_admin_draft", "Draft")
    }

    /// Published
    public static var inboxAdminPublished: LocalizedStringResource {
        r("inbox_admin_published", "Published")
    }

    /// Publish
    public static var inboxAdminPublish: LocalizedStringResource {
        r("inbox_admin_publish", "Publish")
    }

    /// Unpublish
    public static var inboxAdminUnpublish: LocalizedStringResource {
        r("inbox_admin_unpublish", "Unpublish")
    }

    /// Save and publish
    public static var inboxAdminSavePublish: LocalizedStringResource {
        r("inbox_admin_save_publish", "Save and publish")
    }

    /// Save as draft
    public static var inboxAdminSaveDraft: LocalizedStringResource {
        r("inbox_admin_save_draft", "Save as draft")
    }

    /// What kind of update
    public static var inboxAdminKind: LocalizedStringResource {
        r("inbox_admin_kind", "What kind of update")
    }

    /// Headline
    public static var inboxAdminFieldTitle: LocalizedStringResource {
        r("inbox_admin_field_title", "Headline")
    }

    /// Version (optional)
    public static var inboxAdminFieldVersion: LocalizedStringResource {
        r("inbox_admin_field_version", "Version (optional)")
    }

    /// What changed
    public static var inboxAdminFieldBody: LocalizedStringResource {
        r("inbox_admin_field_body", "What changed")
    }

    /// Highlights
    public static var inboxAdminHighlights: LocalizedStringResource {
        r("inbox_admin_highlights", "Highlights")
    }

    /// Short bullets, up to twelve
    public static var inboxAdminHighlightsNote: LocalizedStringResource {
        r("inbox_admin_highlights_note", "Short bullets, up to twelve")
    }

    /// Add a highlight
    public static var inboxAdminHighlightAdd: LocalizedStringResource {
        r("inbox_admin_highlight_add", "Add a highlight")
    }

    /// One short line
    public static var inboxAdminHighlightPlaceholder: LocalizedStringResource {
        r("inbox_admin_highlight_placeholder", "One short line")
    }

    /// Pin to the top
    public static var inboxAdminPin: LocalizedStringResource {
        r("inbox_admin_pin", "Pin to the top")
    }

    /// Stays above everything else until unpinned
    public static var inboxAdminPinNote: LocalizedStringResource {
        r("inbox_admin_pin_note", "Stays above everything else until unpinned")
    }

    /// Delete this update?
    public static var inboxAdminDeleteTitle: LocalizedStringResource {
        r("inbox_admin_delete_title", "Delete this update?")
    }

    /// Written in the repository
    public static var inboxAdminSyncTitle: LocalizedStringResource {
        r("inbox_admin_sync_title", "Written in the repository")
    }

    /// Release notes live in backend/changelog.json and are synced on deploy. Anything typed here is a one-off.
    public static var inboxAdminSyncNote: LocalizedStringResource {
        r("inbox_admin_sync_note", "Release notes live in backend/changelog.json and are synced on deploy. Anything typed here is a one-off.")
    }

    /// Give the update a headline first.
    public static var inboxAdminErrorTitle: LocalizedStringResource {
        r("inbox_admin_error_title", "Give the update a headline first.")
    }

    /// Say what changed.
    public static var inboxAdminErrorBody: LocalizedStringResource {
        r("inbox_admin_error_body", "Say what changed.")
    }

    /// v%@
    public static func inboxVersionChip(_ a0: String) -> LocalizedStringResource {
        r("inbox_version_chip", "v\(a0)")
    }

    /// You are on version %@
    public static func inboxVersionFooter(_ a0: String) -> LocalizedStringResource {
        r("inbox_version_footer", "You are on version \(a0)")
    }

    /// You're on %@
    public static func inboxYouAreOn(_ a0: String) -> LocalizedStringResource {
        r("inbox_you_are_on", "You're on \(a0)")
    }

    /// The app version this ships in. Anyone on an older build sees it as “coming soon”. You are on %@.
    public static func inboxAdminVersionHelp(_ a0: String) -> LocalizedStringResource {
        r("inbox_admin_version_help", "The app version this ships in. Anyone on an older build sees it as “coming soon”. You are on \(a0).")
    }

    /// “%@” will be gone for everybody. This cannot be undone.
    public static func inboxAdminDeleteMessage(_ a0: String) -> LocalizedStringResource {
        r("inbox_admin_delete_message", "“\(a0)” will be gone for everybody. This cannot be undone.")
    }

    /// 1 unread
    public static func inboxUnreadCount(_ a0: Int) -> LocalizedStringResource {
        r("inbox_unread_count", "\(a0) unread")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunShoppingAdded(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_shopping_added", "\(a0) added \(a1) things to Shopping")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunTasksAdded(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_tasks_added", "\(a0) added \(a1) chores")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunTasksDone(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_tasks_done", "\(a0) finished \(a1) chores")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunCalendarAdded(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_calendar_added", "\(a0) added \(a1) events")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunMoviesAdded(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_movies_added", "\(a0) added \(a1) films")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunRecipesAdded(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_recipes_added", "\(a0) added \(a1) recipes")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunNotesLeft(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_notes_left", "\(a0) left \(a1) notes")
    }

    /// A run of two or more by one person. Never one, so no singular form.
    public static func inboxRunMessages(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("inbox_run_messages", "\(a0) sent \(a1) messages")
    }

    /// %1$@ did %2$lld things in %3$@
    public static func inboxRunGeneric(_ a0: String, _ a1: Int, _ a2: String) -> LocalizedStringResource {
        r("inbox_run_generic", "\(a0) made \(a1) updates in \(a2)")
    }

    /// %lld updates
    public static func inboxUpdatesCount(_ a0: Int) -> LocalizedStringResource {
        r("inbox_updates_count", "\(a0) updates")
    }

    /// +%lld more
    public static func inboxMoreCount(_ a0: Int) -> LocalizedStringResource {
        r("inbox_more_count", "+\(a0) more")
    }

    /// Activity is kept for 1 day
    public static func inboxRetentionNote(_ a0: Int) -> LocalizedStringResource {
        r("inbox_retention_note", "Activity is kept for \(a0) days")
    }

    /// Your account id
    public static var inboxAdminYourID: LocalizedStringResource {
        r("inbox_admin_your_id", "Your account id")
    }

    /// Version
    public static var settingsVersionTitle: LocalizedStringResource {
        r("settings_version_title", "Version")
    }

    /// Check for updates
    public static var settingsCheckUpdates: LocalizedStringResource {
        r("settings_check_updates", "Check for updates")
    }

    /// You have the latest version
    public static var settingsUpToDate: LocalizedStringResource {
        r("settings_up_to_date", "You have the latest version")
    }

    /// Couldn't reach the App Store. Try again in a moment.
    public static var settingsCheckFailed: LocalizedStringResource {
        r("settings_check_failed", "Couldn't reach the App Store. Try again in a moment.")
    }

    /// Version %@ is available
    public static func settingsUpdateAvailable(_ a0: String) -> LocalizedStringResource {
        r("settings_update_available", "Version \(a0) is available")
    }

    /// Version %@ is on the way
    public static func settingsUpdateComing(_ a0: String) -> LocalizedStringResource {
        r("settings_update_coming", "Version \(a0) is on the way")
    }

    /// Checked at %@
    public static func settingsCheckedAt(_ a0: String) -> LocalizedStringResource {
        r("settings_checked_at", "Checked at \(a0)")
    }

    /// Leave blank to fall back to the English above
    public static var inboxAdminTranslationNote: LocalizedStringResource {
        r("inbox_admin_translation_note", "Leave blank to show the English version instead")
    }

    /// In %@
    public static func inboxAdminTranslation(_ a0: String) -> LocalizedStringResource {
        r("inbox_admin_translation", "In \(a0)")
    }

    /// Edit the series
    public static var calendarEditSeries: LocalizedStringResource {
        r("calendar_edit_series", "Edit the series")
    }

    /// Past
    public static var calendarRecapBadge: LocalizedStringResource {
        r("calendar_recap_badge", "Past")
    }

    /// Who was coming
    public static var calendarRecapWhoWasComing: LocalizedStringResource {
        r("calendar_recap_who_was_coming", "Who was coming")
    }

    /// %@ under
    public static func calendarUnderBudget(_ a0: String) -> LocalizedStringResource {
        r("calendar_under_budget", "\(a0) under")
    }

    /// Remove unbought (%lld)
    public static func calendarLeftoversClear(_ a0: Int) -> LocalizedStringResource {
        r("calendar_leftovers_clear", "Remove unbought (\(a0))")
    }

    /// Take them off the shopping list?
    public static var calendarLeftoversConfirmTitle: LocalizedStringResource {
        r("calendar_leftovers_confirm_title", "Take them off the shopping list?")
    }

    /// Remove
    public static var calendarLeftoversConfirmAction: LocalizedStringResource {
        r("calendar_leftovers_confirm_action", "Remove")
    }

    /// Everything still unbought for “%@” comes off the list. Anything someone still needs can be added again.
    public static func calendarLeftoversConfirmMessage(_ a0: String) -> LocalizedStringResource {
        r("calendar_leftovers_confirm_message", "Everything still unbought for “\(a0)” comes off the list. Anything someone still needs can be added again.")
    }

    /// How it went
    public static var calendarRecapTitle: LocalizedStringResource {
        r("calendar_recap_title", "How it went")
    }

    /// Spent
    public static var calendarRecapSpent: LocalizedStringResource {
        r("calendar_recap_spent", "Spent")
    }

    /// No budget set
    public static var calendarRecapNoBudget: LocalizedStringResource {
        r("calendar_recap_no_budget", "No budget set")
    }

    /// Said yes
    public static var calendarRecapSaidYes: LocalizedStringResource {
        r("calendar_recap_said_yes", "Said yes")
    }

    /// of %lld
    public static func calendarRecapAsked(_ a0: Int) -> LocalizedStringResource {
        r("calendar_recap_asked", "of \(a0)")
    }

    /// Bought
    public static var calendarRecapBought: LocalizedStringResource {
        r("calendar_recap_bought", "Bought")
    }

    /// All of it
    public static var calendarRecapAllBought: LocalizedStringResource {
        r("calendar_recap_all_bought", "All of it")
    }

    /// Not bought: %lld
    public static func calendarRecapNotBought(_ a0: Int) -> LocalizedStringResource {
        r("calendar_recap_not_bought", "Not bought: \(a0)")
    }

    /// On the menu
    public static var calendarRecapMenu: LocalizedStringResource {
        r("calendar_recap_menu", "On the menu")
    }

    /// Past events
    public static var calendarHistoryTitle: LocalizedStringResource {
        r("calendar_history_title", "Past events")
    }

    /// Nothing here yet
    public static var calendarHistoryEmptyTitle: LocalizedStringResource {
        r("calendar_history_empty_title", "Nothing here yet")
    }

    /// Events land here once they're over, with what they cost.
    public static var calendarHistoryEmptyMessage: LocalizedStringResource {
        r("calendar_history_empty_message", "Events land here once they're over, with what they cost.")
    }

    /// Last %lld months
    public static func calendarHistoryWindow(_ a0: Int) -> LocalizedStringResource {
        r("calendar_history_window", "Last \(a0) months")
    }

    /// Events held
    public static var calendarHistoryHeld: LocalizedStringResource {
        r("calendar_history_held", "Events held")
    }

    /// Over budget
    public static var calendarHistoryOverBudget: LocalizedStringResource {
        r("calendar_history_over_budget", "Over budget")
    }

    /// Also spent: %@
    public static func calendarHistoryAlsoSpent(_ a0: String) -> LocalizedStringResource {
        r("calendar_history_also_spent", "Also spent: \(a0)")
    }

    /// %lld times · last on %@
    public static func calendarHistoryTimes(_ a0: Int, _ a1: String) -> LocalizedStringResource {
        r("calendar_history_times", "\(a0) times · last on \(a1)")
    }

    /// Needs you
    public static var homeNeedsYouTitle: LocalizedStringResource {
        r("home_needs_you_title", "Needs you")
    }

    /// Overdue
    public static var homeNeedsYouOverdue: LocalizedStringResource {
        r("home_needs_you_overdue", "Overdue")
    }

    /// Urgent
    public static var homeNeedsYouUrgent: LocalizedStringResource {
        r("home_needs_you_urgent", "Urgent")
    }

    /// Due today
    public static var homeNeedsYouDueToday: LocalizedStringResource {
        r("home_needs_you_due_today", "Due today")
    }

    /// Due %@
    public static func homeNeedsYouDue(_ a0: String) -> LocalizedStringResource {
        r("home_needs_you_due", "Due \(a0)")
    }


    /// Customize
    public static var customizeTitle: LocalizedStringResource {
        r("customize_title", "Customize")
    }




    /// Restore defaults
    public static var customizeReset: LocalizedStringResource {
        r("customize_reset", "Restore defaults")
    }





    /// Show on Today
    public static var customizeTodayTitle: LocalizedStringResource {
        r("customize_today_title", "Show on Today")
    }

    /// Automatic shows a section only when there's something in it. Drag to reorder. Turning one off doesn't remove anything: it's all still in Lists, Plans and House.
    public static var customizeTodayFooter: LocalizedStringResource {
        r("customize_today_footer", "Automatic shows a section only when there's something in it. Drag to reorder. Turning one off doesn't remove anything: it's all still in Lists, Plans and House.")
    }






    /// At a glance
    public static var hubStatsTitle: LocalizedStringResource {
        r("hub_stats_title", "At a glance")
    }


    /// Customize Today
    public static var settingsCustomizeTitle: LocalizedStringResource {
        r("settings_customize_title", "Customize Today")
    }

    // MARK: - Tabs, Today and the dock

    /// Lists
    public static var tabBarLists: LocalizedStringResource {
        r("tab_bar_lists", "Lists")
    }

    /// Plans
    public static var tabBarPlans: LocalizedStringResource {
        r("tab_bar_plans", "Plans")
    }

    /// House
    public static var tabBarHouse: LocalizedStringResource {
        r("tab_bar_house", "House")
    }

    /// Automatic
    public static var customizeVisibilityAutomatic: LocalizedStringResource {
        r("customize_visibility_automatic", "Automatic")
    }

    /// Always
    public static var customizeVisibilityAlways: LocalizedStringResource {
        r("customize_visibility_always", "Always")
    }

    /// Off
    public static var customizeVisibilityOff: LocalizedStringResource {
        r("customize_visibility_off", "Off")
    }

    /// Shows dinner once somebody has decided it. In the evening, the bar above the tabs asks.
    public static var customizeAutoTonight: LocalizedStringResource {
        r("customize_auto_tonight", "Shows dinner once somebody has decided it. In the evening, the bar above the tabs asks.")
    }

    /// Shows urgent repairs and bills due in the next few days.
    public static var customizeAutoNeedsYou: LocalizedStringResource {
        r("customize_auto_needs_you", "Shows urgent repairs and bills due in the next few days.")
    }

    /// Shows what's next in the calendar.
    public static var customizeAutoUpNext: LocalizedStringResource {
        r("customize_auto_up_next", "Shows what's next in the calendar.")
    }

    /// Shows chores that are due, yours, and ones nobody has taken yet.
    public static var customizeAutoTasks: LocalizedStringResource {
        r("customize_auto_tasks", "Shows chores that are due, yours, and ones nobody has taken yet.")
    }

    /// Shows only the counts that need something, like what's left to buy. Always shows every counter.
    public static var customizeAutoStats: LocalizedStringResource {
        r("customize_auto_stats", "Shows only the counts that need something, like what's left to buy. Always shows every counter.")
    }

    /// Shows up on Friday and Saturday evenings, and while a round is open.
    public static var customizeAutoMovieNight: LocalizedStringResource {
        r("customize_auto_movie_night", "Shows up on Friday and Saturday evenings, and while a round is open.")
    }

    /// Add anything…
    public static var dockAddPlaceholder: LocalizedStringResource {
        r("dock_add_placeholder", "Add anything…")
    }

    /// Tonight: %@
    public static func dockTonight(_ a0: String) -> LocalizedStringResource {
        r("dock_tonight", "Tonight: \(a0)")
    }

    /// Tonight's dinner
    public static var dockTonightSubtitle: LocalizedStringResource {
        r("dock_tonight_subtitle", "Tonight's dinner")
    }

    /// Make it tonight's dinner?
    public static var dockSuggestionSubtitle: LocalizedStringResource {
        r("dock_suggestion_subtitle", "Make it tonight's dinner?")
    }

    /// On now · until %@
    public static func dockHappeningUntil(_ a0: String) -> LocalizedStringResource {
        r("dock_happening_until", "On now · until \(a0)")
    }

    /// Movie night is on
    public static var dockMovieRoundTitle: LocalizedStringResource {
        r("dock_movie_round_title", "Movie night is on")
    }

    /// Swipe to vote
    public static var dockMovieRoundSubtitle: LocalizedStringResource {
        r("dock_movie_round_subtitle", "Swipe to vote")
    }

    /// Waiting for %@
    public static func dockMovieRoundWaiting(_ a0: String) -> LocalizedStringResource {
        r("dock_movie_round_waiting", "Waiting for \(a0)")
    }

    /// See the results so far
    public static var dockMovieRoundWaitingSubtitle: LocalizedStringResource {
        r("dock_movie_round_waiting_subtitle", "See the results so far")
    }

    /// Everyone has swiped
    public static var dockMovieRoundDecidedSubtitle: LocalizedStringResource {
        r("dock_movie_round_decided_subtitle", "Everyone has swiped")
    }

    /// Most yeses: %@
    public static func dockMovieRoundClosest(_ a0: String) -> LocalizedStringResource {
        r("dock_movie_round_closest", "Most yeses: \(a0)")
    }

    /// No match this time
    public static var dockMovieRoundNoMatch: LocalizedStringResource {
        r("dock_movie_round_no_match", "No match this time")
    }

    /// Dock
    public static var dockSettingTitle: LocalizedStringResource {
        r("dock_setting_title", "Dock")
    }

    /// Show in the dock
    public static var dockSettingLabel: LocalizedStringResource {
        r("dock_setting_label", "Shows")
    }

    /// Show in the dock
    public static var dockMenuTitle: LocalizedStringResource {
        r("dock_menu_title", "Show in the dock")
    }

    /// Edit Today…
    public static var dockMenuEditToday: LocalizedStringResource {
        r("dock_menu_edit_today", "Edit Today…")
    }

    /// Dock is off. Turn it back on in Edit Today.
    public static var dockOffNotice: LocalizedStringResource {
        r("dock_off_notice", "Dock is off. Turn it back on in Edit Today.")
    }

    /// Which one
    public static var dockThingLabel: LocalizedStringResource {
        r("dock_thing_label", "Which one")
    }

    /// Automatic
    public static var dockModeAutomatic: LocalizedStringResource {
        r("dock_mode_automatic", "Automatic")
    }

    /// Always the same thing
    public static var dockModeAlways: LocalizedStringResource {
        r("dock_mode_always", "Always one thing")
    }

    /// Only Add anything
    public static var dockModeAddOnly: LocalizedStringResource {
        r("dock_mode_add_only", "Add only")
    }

    /// Off
    public static var dockModeOff: LocalizedStringResource {
        r("dock_mode_off", "Off")
    }

    /// Dinner
    public static var dockThingDinner: LocalizedStringResource {
        r("dock_thing_dinner", "Dinner")
    }

    /// Next event
    public static var dockThingEvent: LocalizedStringResource {
        r("dock_thing_event", "Next event")
    }

    /// Movie night
    public static var dockThingMovieRound: LocalizedStringResource {
        r("dock_thing_movie_round", "Movie night")
    }

    /// Shows what's on right now: an event, tonight's dinner or a movie round.
    public static var dockMeaningAutomatic: LocalizedStringResource {
        r("dock_meaning_automatic", "Shows what's on right now: an event, tonight's dinner or a movie round.")
    }

    /// Always shows this one. When there's nothing yet, it asks instead.
    public static var dockMeaningAlways: LocalizedStringResource {
        r("dock_meaning_always", "Always shows this one. When there's nothing yet, it asks instead.")
    }

    /// Just the bar with the +, nothing else.
    public static var dockMeaningAddOnly: LocalizedStringResource {
        r("dock_meaning_add_only", "Just the bar with the +, nothing else.")
    }

    /// No bar. Add anything moves to the + at the top.
    public static var dockMeaningOff: LocalizedStringResource {
        r("dock_meaning_off", "No bar. Add anything moves to the + at the top.")
    }

    /// The next event is a Plus thing. Until then the dock stays automatic.
    public static var dockNeedsPlus: LocalizedStringResource {
        r("dock_needs_plus", "The next event is a Plus thing. Until then the dock stays automatic.")
    }

    /// Saved on this phone, for this house only.
    public static var dockSettingFooter: LocalizedStringResource {
        r("dock_setting_footer", "Saved on this phone, for this house only.")
    }

    /// Nothing planned yet
    public static var dockNoEventTitle: LocalizedStringResource {
        r("dock_no_event_title", "Nothing planned yet")
    }

    /// Open the calendar
    public static var dockNoEventSubtitle: LocalizedStringResource {
        r("dock_no_event_subtitle", "Open the calendar")
    }

    /// No movie night yet
    public static var dockNoMovieTitle: LocalizedStringResource {
        r("dock_no_movie_title", "No movie night yet")
    }

    /// Start one
    public static var dockNoMovieSubtitle: LocalizedStringResource {
        r("dock_no_movie_subtitle", "Start one")
    }

    /// %@ morning
    public static func homeDayMorning(_ a0: String) -> LocalizedStringResource {
        r("home_day_morning", "\(a0) morning")
    }

    /// %@ afternoon
    public static func homeDayAfternoon(_ a0: String) -> LocalizedStringResource {
        r("home_day_afternoon", "\(a0) afternoon")
    }

    /// %@ evening
    public static func homeDayEvening(_ a0: String) -> LocalizedStringResource {
        r("home_day_evening", "\(a0) evening")
    }

    /// %@ night
    public static func homeDayNight(_ a0: String) -> LocalizedStringResource {
        r("home_day_night", "\(a0) night")
    }

    /// Hi %@
    public static func homeHi(_ a0: String) -> LocalizedStringResource {
        r("home_hi", "Hi \(a0)")
    }

    /// All clear. Nothing needs anybody today.
    public static var glanceAllClear: LocalizedStringResource {
        r("glance_all_clear", "All clear. Nothing needs anybody today.")
    }

    /// %@ needs fixing
    public static func glanceIssue(_ a0: String) -> LocalizedStringResource {
        r("glance_issue", "\(a0) needs fixing")
    }

    /// %@ is a day late
    public static func glanceBillLateOneDay(_ a0: String) -> LocalizedStringResource {
        r("glance_bill_late_one_day", "\(a0) is a day late")
    }

    /// %1$@ is %2$lld days late
    public static func glanceBillLateDays(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("glance_bill_late_days", "\(a0) is \(a1) days late")
    }

    /// %@ is due today
    public static func glanceBillToday(_ a0: String) -> LocalizedStringResource {
        r("glance_bill_today", "\(a0) is due today")
    }

    /// %1$@ due %2$@
    public static func glanceBillDue(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("glance_bill_due", "\(a0) due \(a1)")
    }

    /// %@ is on now
    public static func glanceHappening(_ a0: String) -> LocalizedStringResource {
        r("glance_happening", "\(a0) is on now")
    }

    /// %1$@ at %2$@
    public static func glanceEventToday(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("glance_event_today", "\(a0) at \(a1)")
    }

    /// %@ for dinner
    public static func glanceTonight(_ a0: String) -> LocalizedStringResource {
        r("glance_tonight", "\(a0) for dinner")
    }

    /// %lld chores
    public static func glanceChores(_ a0: Int) -> LocalizedStringResource {
        r("glance_chores", "\(a0) chores")
    }

    /// %@ tomorrow
    public static func glanceNextTomorrow(_ a0: String) -> LocalizedStringResource {
        r("glance_next_tomorrow", "\(a0) tomorrow")
    }

    /// %1$@ on %2$@
    public static func glanceNextOn(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("glance_next_on", "\(a0) on \(a1)")
    }

    /// Nothing urgent
    public static var homeNeedsYouClear: LocalizedStringResource {
        r("home_needs_you_clear", "Nothing urgent")
    }

    /// Nothing due today
    public static var homeTasksClear: LocalizedStringResource {
        r("home_tasks_clear", "Nothing due today")
    }

    /// Nothing in the calendar
    public static var homeUpNextClear: LocalizedStringResource {
        r("home_up_next_clear", "Nothing in the calendar")
    }

    /// Due today
    public static var homeChoreDueToday: LocalizedStringResource {
        r("home_chore_due_today", "Due today")
    }

    /// %lld more
    public static func homeMoreChores(_ a0: Int) -> LocalizedStringResource {
        r("home_more_chores", "\(a0) more")
    }

    /// Getting started
    public static var homeSetupTitle: LocalizedStringResource {
        r("home_setup_title", "Getting started")
    }

    /// Invite your housemates
    public static var homeSetupInvite: LocalizedStringResource {
        r("home_setup_invite", "Invite your housemates")
    }

    /// Add your first chore
    public static var homeSetupFirstChore: LocalizedStringResource {
        r("home_setup_first_chore", "Add your first chore")
    }

    /// Decide tonight's dinner
    public static var homeSetupDinner: LocalizedStringResource {
        r("home_setup_dinner", "Decide tonight's dinner")
    }

    /// Choose what Today shows
    public static var homeSetupCustomize: LocalizedStringResource {
        r("home_setup_customize", "Choose what Today shows")
    }

    /// Urgent
    public static var homeHeroUrgent: LocalizedStringResource {
        r("home_hero_urgent", "Urgent")
    }

    /// Overdue
    public static var homeHeroOverdue: LocalizedStringResource {
        r("home_hero_overdue", "Overdue")
    }

    /// nobody's on it
    public static var homeHeroNobody: LocalizedStringResource {
        r("home_hero_nobody", "nobody's on it")
    }

    /// you're on it
    public static var homeHeroYou: LocalizedStringResource {
        r("home_hero_you", "you're on it")
    }

    /// %@ is on it
    public static func homeHeroSomeone(_ a0: String) -> LocalizedStringResource {
        r("home_hero_someone", "\(a0) is on it")
    }

    /// I'll handle it
    public static var homeHeroClaim: LocalizedStringResource {
        r("home_hero_claim", "I'll handle it")
    }

    /// %lld things to buy
    public static func homeCounterShopping(_ a0: Int) -> LocalizedStringResource {
        r("home_counter_shopping", "\(a0) things to buy")
    }

    /// %lld unread
    public static func homeCounterUnread(_ a0: Int) -> LocalizedStringResource {
        r("home_counter_unread", "\(a0) unread")
    }

    /// %lld open problems
    public static func homeCounterProblems(_ a0: Int) -> LocalizedStringResource {
        r("home_counter_problems", "\(a0) open problems")
    }

    /// %lld events this week
    public static func homeCounterEvents(_ a0: Int) -> LocalizedStringResource {
        r("home_counter_events", "\(a0) events this week")
    }

    /// A round is open, go vote
    public static var homeMovieRoundOpen: LocalizedStringResource {
        r("home_movie_round_open", "A round is open, go vote")
    }

    /// All chores
    public static var homeShelfAllChores: LocalizedStringResource {
        r("home_shelf_all_chores", "All chores")
    }

    /// Who's doing what
    public static var homeShelfContributions: LocalizedStringResource {
        r("home_shelf_contributions", "Who's doing what")
    }

    /// Edit Today
    public static var homeShelfEditToday: LocalizedStringResource {
        r("home_shelf_edit_today", "Edit Today")
    }

    // MARK: - Add anything

    /// Add anything
    public static var captureTitle: LocalizedStringResource {
        r("capture_title", "Add anything")
    }

    /// Milk, eggs… anything really
    public static var capturePlaceholder: LocalizedStringResource {
        r("capture_placeholder", "Milk, eggs… anything really")
    }

    /// What do you want to add?
    public static var captureFieldLabel: LocalizedStringResource {
        r("capture_field_label", "What do you want to add?")
    }

    /// Shopping
    public static var captureKindShopping: LocalizedStringResource {
        r("capture_kind_shopping", "Shopping")
    }

    /// Chore
    public static var captureKindChore: LocalizedStringResource {
        r("capture_kind_chore", "Chore")
    }

    /// Note
    public static var captureKindNote: LocalizedStringResource {
        r("capture_kind_note", "Note")
    }

    /// Problem
    public static var captureKindProblem: LocalizedStringResource {
        r("capture_kind_problem", "Problem")
    }

    /// Event
    public static var captureKindEvent: LocalizedStringResource {
        r("capture_kind_event", "Event")
    }

    /// Expense
    public static var captureKindExpense: LocalizedStringResource {
        r("capture_kind_expense", "Expense")
    }

    /// Add
    public static var captureAdd: LocalizedStringResource {
        r("capture_add", "Add")
    }

    /// Add %lld to Shopping
    public static func captureAddShopping(_ a0: Int) -> LocalizedStringResource {
        r("capture_add_shopping", "Add \(a0) to Shopping")
    }

    /// Add chore
    public static var captureAddChore: LocalizedStringResource {
        r("capture_add_chore", "Add chore")
    }

    /// Add note
    public static var captureAddNote: LocalizedStringResource {
        r("capture_add_note", "Add note")
    }

    /// Continue
    public static var captureContinue: LocalizedStringResource {
        r("capture_continue", "Continue")
    }

    /// You'll finish it in the full form
    public static var captureContinuesInForm: LocalizedStringResource {
        r("capture_continues_in_form", "You'll finish it in the full form")
    }

    /// Say what needs doing
    public static var captureChoreNeedsWords: LocalizedStringResource {
        r("capture_chore_needs_words", "Say what needs doing")
    }

    /// Paid by %@
    public static func capturePaidBy(_ a0: String) -> LocalizedStringResource {
        r("capture_paid_by", "Paid by \(a0)")
    }

    /// For %@
    public static func captureFor(_ a0: String) -> LocalizedStringResource {
        r("capture_for", "For \(a0)")
    }

    /// Added %lld to Shopping
    public static func captureAddedShopping(_ a0: Int) -> LocalizedStringResource {
        r("capture_added_shopping", "Added \(a0) to Shopping")
    }

    /// Already on the list
    public static var captureAlreadyListed: LocalizedStringResource {
        r("capture_already_listed", "Already on the list")
    }

    /// Chore added
    public static var captureAddedChore: LocalizedStringResource {
        r("capture_added_chore", "Chore added")
    }

    /// Note added
    public static var captureAddedNote: LocalizedStringResource {
        r("capture_added_note", "Note added")
    }

    /// Problem reported
    public static var captureAddedProblem: LocalizedStringResource {
        r("capture_added_problem", "Problem reported")
    }

    /// Event added
    public static var captureAddedEvent: LocalizedStringResource {
        r("capture_added_event", "Event added")
    }

    /// Expense added
    public static var captureAddedExpense: LocalizedStringResource {
        r("capture_added_expense", "Expense added")
    }

    /// Milk, eggs, bread...
    public static var capturePlaceholderShopping: LocalizedStringResource {
        r("capture_placeholder_shopping", "Milk, eggs, bread...")
    }

    /// Take out the trash tomorrow...
    public static var capturePlaceholderChore: LocalizedStringResource {
        r("capture_placeholder_chore", "Take out the trash tomorrow...")
    }

    /// Wi-Fi password, gate code...
    public static var capturePlaceholderNote: LocalizedStringResource {
        r("capture_placeholder_note", "Wi-Fi password, gate code...")
    }

    /// Kitchen sink is leaking...
    public static var capturePlaceholderProblem: LocalizedStringResource {
        r("capture_placeholder_problem", "Kitchen sink is leaking...")
    }

    /// Dinner on Friday at 8pm...
    public static var capturePlaceholderEvent: LocalizedStringResource {
        r("capture_placeholder_event", "Dinner on Friday at 8pm...")
    }

    /// Groceries 450₺ paid by me...
    public static var capturePlaceholderExpense: LocalizedStringResource {
        r("capture_placeholder_expense", "Groceries 450₺ paid by me...")
    }

    // MARK: - Dev & Updates

    /// Dev
    public static var settingsDevTitle: LocalizedStringResource {
        r("settings_dev_title", "Dev")
    }

    /// Preview paywall
    public static var settingsDevPreviewPaywall: LocalizedStringResource {
        r("settings_dev_preview_paywall", "Preview paywall")
    }

    /// Test update sheet
    public static var settingsDevTestUpdate: LocalizedStringResource {
        r("settings_dev_test_update", "Test update sheet")
    }

    /// Test force update
    public static var settingsDevTestForceUpdate: LocalizedStringResource {
        r("settings_dev_test_force_update", "Test force update")
    }

    /// Dismiss preview (Dev)
    public static var settingsDevDismissPreview: LocalizedStringResource {
        r("settings_dev_dismiss_preview", "Dismiss preview (Dev)")
    }

    /// Update available
    public static var updateAvailableTitle: LocalizedStringResource {
        r("update_available_title", "Update available")
    }

    /// NestZone %@ is ready with new improvements and fixes.
    public static func updateAvailableMessage(_ a0: String) -> LocalizedStringResource {
        r("update_available_message", "NestZone \(a0) is ready with new improvements and fixes.")
    }

    /// Update required
    public static var updateForceTitle: LocalizedStringResource {
        r("update_force_title", "Update required")
    }

    /// Please update to NestZone %@ to continue using the app.
    public static func updateForceMessage(_ a0: String) -> LocalizedStringResource {
        r("update_force_message", "Please update to NestZone \(a0) to continue using the app.")
    }

    /// Update in TestFlight
    public static var updateOpenTestFlight: LocalizedStringResource {
        r("update_open_testflight", "Update in TestFlight")
    }

    /// Update in App Store
    public static var updateOpenAppStore: LocalizedStringResource {
        r("update_open_appstore", "Update in App Store")
    }

    /// Later
    public static var updateLater: LocalizedStringResource {
        r("update_later", "Later")
    }

    // MARK: - Companion (Nestie)

    /// Nestie
    public static var companionBrand: LocalizedStringResource {
        r("companion_brand", "Nestie")
    }

    /// %@, stage %lld of %lld
    public static func companionStageOf(_ a0: String, _ a1: Int, _ a2: Int) -> LocalizedStringResource {
        r("companion_stage_of", "\(a0), stage \(a1) of \(a2)")
    }

    /// Meet %@
    public static func companionMeetTitle(_ a0: String) -> LocalizedStringResource {
        r("companion_meet_title", "Meet \(a0)")
    }

    /// The house's very own plant or pet
    public static var companionMeetBody: LocalizedStringResource {
        r("companion_meet_body", "The house's very own plant or pet")
    }

    /// Who's next?
    public static var companionNextTitle: LocalizedStringResource {
        r("companion_next_title", "Who's next?")
    }

    /// Let's pick the next one
    public static var companionNextBody: LocalizedStringResource {
        r("companion_next_body", "Let's pick the next one")
    }

    /// Pick one
    public static var companionChoose: LocalizedStringResource {
        r("companion_choose", "Pick one")
    }

    /// day %lld
    public static func companionDay(_ a0: Int) -> LocalizedStringResource {
        r("companion_day", "day \(a0)")
    }

    /// Next: %@
    public static func companionNext(_ a0: String) -> LocalizedStringResource {
        r("companion_next", "Next: \(a0)")
    }

    /// All grown up!
    public static var companionReady: LocalizedStringResource {
        r("companion_ready", "All grown up!")
    }

    /// Celebrate
    public static var companionCelebrate: LocalizedStringResource {
        r("companion_celebrate", "Celebrate")
    }

    /// Water
    public static var companionWater: LocalizedStringResource {
        r("companion_water", "Water")
    }

    /// Pet
    public static var companionPet: LocalizedStringResource {
        r("companion_pet", "Pet")
    }

    /// Counts once a day from each phone.
    public static var companionCareHint: LocalizedStringResource {
        r("companion_care_hint", "Counts once a day from each phone.")
    }

    /// Done today
    public static var companionCareDone: LocalizedStringResource {
        r("companion_care_done", "Done today")
    }

    /// Opens the shop
    public static var companionJarHint: LocalizedStringResource {
        r("companion_jar_hint", "Opens the shop")
    }

    /// Decorate
    public static var companionDecorate: LocalizedStringResource {
        r("companion_decorate", "Decorate")
    }

    /// Album
    public static var companionAlbum: LocalizedStringResource {
        r("companion_album", "Album")
    }

    /// Holidays
    public static var companionHolidays: LocalizedStringResource {
        r("companion_holidays", "Holidays")
    }

    /// House jar
    public static var companionJar: LocalizedStringResource {
        r("companion_jar", "House jar")
    }


    /// +%lld
    public static func companionPay(_ a0: Int) -> LocalizedStringResource {
        r("companion_pay", "+\(a0)")
    }


    /// %1$@, %2$@, %3$lld percent grown, %4$@
    public static func companionSceneLabel(_ a0: String, _ a1: String, _ a2: Int, _ a3: String) -> LocalizedStringResource {
        r("companion_scene_label", "\(a0), \(a1), \(a2) percent grown, \(a3)")
    }

    /// Tap to give it some love
    public static var companionSceneHint: LocalizedStringResource {
        r("companion_scene_hint", "Tap to give it some love")
    }

    /// Grows from chores and care · about two weeks
    public static var chooseHint: LocalizedStringResource {
        r("choose_hint", "Grows from chores and care · about two weeks")
    }

    /// Plants
    public static var choosePlants: LocalizedStringResource {
        r("choose_plants", "Plants")
    }

    /// Pets
    public static var choosePets: LocalizedStringResource {
        r("choose_pets", "Pets")
    }

    /// Decorate
    public static var decorateTitle: LocalizedStringResource {
        r("decorate_title", "Decorate")
    }

    /// Tap a glowing spot
    public static var decoratePickSpot: LocalizedStringResource {
        r("decorate_pick_spot", "Tap a glowing spot")
    }


    /// Up to four
    public static var decorateTreeLimit: LocalizedStringResource {
        r("decorate_tree_limit", "Up to four")
    }

    /// One per spot
    public static var decorateOneThing: LocalizedStringResource {
        r("decorate_one_thing", "One per spot")
    }

    /// Placed
    public static var decoratePlaced: LocalizedStringResource {
        r("decorate_placed", "Placed")
    }

    /// In the house
    public static var decorateYours: LocalizedStringResource {
        r("decorate_yours", "In the house")
    }

    /// Free today
    public static var decorateFree: LocalizedStringResource {
        r("decorate_free", "Free today")
    }


    /// Trying it on
    public static var decoratePreview: LocalizedStringResource {
        r("decorate_preview", "Trying it on")
    }



    /// Put out a whole set
    public static var decorateSets: LocalizedStringResource {
        r("decorate_sets", "Put out a whole set")
    }

    /// Empty
    public static var decorateEmpty: LocalizedStringResource {
        r("decorate_empty", "Empty")
    }

    /// Our album
    public static var albumTitle: LocalizedStringResource {
        r("album_title", "Our album")
    }

    /// Everything you grow ends up here
    public static var albumEmpty: LocalizedStringResource {
        r("album_empty", "Everything you grow ends up here")
    }

    /// %lld days
    public static func albumDays(_ a0: Int) -> LocalizedStringResource {
        r("album_days", "\(a0) days")
    }



    /// Stick it in the album
    public static var ceremonyAlbum: LocalizedStringResource {
        r("ceremony_album", "Stick it in the album")
    }

    /// Our holidays
    public static var holidaysTitle: LocalizedStringResource {
        r("holidays_title", "Our holidays")
    }

    /// When the day comes, the scene dresses up by itself
    public static var holidaysHint: LocalizedStringResource {
        r("holidays_hint", "When the day comes, the scene dresses up by itself")
    }

    /// Use the suggestions for here
    public static var holidaysSuggested: LocalizedStringResource {
        r("holidays_suggested", "Use the suggestions for here")
    }

    /// Now
    public static var holidayNow: LocalizedStringResource {
        r("holiday_now", "Now")
    }

    /// Next: %@
    public static func holidayNext(_ a0: String) -> LocalizedStringResource {
        r("holiday_next", "Next: \(a0)")
    }

    /// Around the world
    public static var holidayFamilyWorldwide: LocalizedStringResource {
        r("holiday_family_worldwide", "Around the world")
    }

    /// Christian
    public static var holidayFamilyChristian: LocalizedStringResource {
        r("holiday_family_christian", "Christian")
    }

    /// Muslim
    public static var holidayFamilyMuslim: LocalizedStringResource {
        r("holiday_family_muslim", "Muslim")
    }

    /// Jewish
    public static var holidayFamilyJewish: LocalizedStringResource {
        r("holiday_family_jewish", "Jewish")
    }

    /// Hindu
    public static var holidayFamilyHindu: LocalizedStringResource {
        r("holiday_family_hindu", "Hindu")
    }

    /// Sikh
    public static var holidayFamilySikh: LocalizedStringResource {
        r("holiday_family_sikh", "Sikh")
    }

    /// Buddhist
    public static var holidayFamilyBuddhist: LocalizedStringResource {
        r("holiday_family_buddhist", "Buddhist")
    }

    /// East Asian
    public static var holidayFamilyEastAsian: LocalizedStringResource {
        r("holiday_family_east_asian", "East Asian")
    }

    /// Persian
    public static var holidayFamilyPersian: LocalizedStringResource {
        r("holiday_family_persian", "Persian")
    }

    /// Turkish
    public static var holidayFamilyTurkish: LocalizedStringResource {
        r("holiday_family_turkish", "Turkish")
    }

    /// National days
    public static var holidayFamilyNational: LocalizedStringResource {
        r("holiday_family_national", "National days")
    }

    /// New Year
    public static var holidayNewYear: LocalizedStringResource {
        r("holiday_new_year", "New Year")
    }

    /// Valentine's Day
    public static var holidayValentines: LocalizedStringResource {
        r("holiday_valentines", "Valentine's Day")
    }

    /// Women's Day
    public static var holidayWomensDay: LocalizedStringResource {
        r("holiday_womens_day", "Women's Day")
    }

    /// St Patrick's Day
    public static var holidayStPatricks: LocalizedStringResource {
        r("holiday_st_patricks", "St Patrick's Day")
    }

    /// Carnival
    public static var holidayCarnival: LocalizedStringResource {
        r("holiday_carnival", "Carnival")
    }

    /// Earth Day
    public static var holidayEarthDay: LocalizedStringResource {
        r("holiday_earth_day", "Earth Day")
    }

    /// Mother's Day
    public static var holidayMothersDay: LocalizedStringResource {
        r("holiday_mothers_day", "Mother's Day")
    }

    /// Father's Day
    public static var holidayFathersDay: LocalizedStringResource {
        r("holiday_fathers_day", "Father's Day")
    }

    /// Midsummer
    public static var holidayMidsummer: LocalizedStringResource {
        r("holiday_midsummer", "Midsummer")
    }

    /// Halloween
    public static var holidayHalloween: LocalizedStringResource {
        r("holiday_halloween", "Halloween")
    }

    /// Day of the Dead
    public static var holidayDayOfTheDead: LocalizedStringResource {
        r("holiday_day_of_the_dead", "Day of the Dead")
    }

    /// Bonfire Night
    public static var holidayBonfireNight: LocalizedStringResource {
        r("holiday_bonfire_night", "Bonfire Night")
    }

    /// Thanksgiving (US)
    public static var holidayThanksgivingUS: LocalizedStringResource {
        r("holiday_thanksgiving_u_s", "Thanksgiving (US)")
    }

    /// Thanksgiving (Canada)
    public static var holidayThanksgivingCA: LocalizedStringResource {
        r("holiday_thanksgiving_c_a", "Thanksgiving (Canada)")
    }

    /// Kwanzaa
    public static var holidayKwanzaa: LocalizedStringResource {
        r("holiday_kwanzaa", "Kwanzaa")
    }

    /// Three Kings' Day
    public static var holidayEpiphany: LocalizedStringResource {
        r("holiday_epiphany", "Three Kings' Day")
    }

    /// Orthodox Christmas
    public static var holidayOrthodoxChristmas: LocalizedStringResource {
        r("holiday_orthodox_christmas", "Orthodox Christmas")
    }

    /// Easter
    public static var holidayEaster: LocalizedStringResource {
        r("holiday_easter", "Easter")
    }

    /// Orthodox Easter
    public static var holidayOrthodoxEaster: LocalizedStringResource {
        r("holiday_orthodox_easter", "Orthodox Easter")
    }

    /// Christmas
    public static var holidayChristmas: LocalizedStringResource {
        r("holiday_christmas", "Christmas")
    }

    /// Ramadan
    public static var holidayRamadan: LocalizedStringResource {
        r("holiday_ramadan", "Ramadan")
    }

    /// Eid al-Fitr
    public static var holidayEidAlFitr: LocalizedStringResource {
        r("holiday_eid_al_fitr", "Eid al-Fitr")
    }

    /// Eid al-Adha
    public static var holidayEidAlAdha: LocalizedStringResource {
        r("holiday_eid_al_adha", "Eid al-Adha")
    }

    /// Islamic New Year
    public static var holidayIslamicNewYear: LocalizedStringResource {
        r("holiday_islamic_new_year", "Islamic New Year")
    }

    /// Mawlid
    public static var holidayMawlid: LocalizedStringResource {
        r("holiday_mawlid", "Mawlid")
    }

    /// Rosh Hashanah
    public static var holidayRoshHashanah: LocalizedStringResource {
        r("holiday_rosh_hashanah", "Rosh Hashanah")
    }

    /// Sukkot
    public static var holidaySukkot: LocalizedStringResource {
        r("holiday_sukkot", "Sukkot")
    }

    /// Hanukkah
    public static var holidayHanukkah: LocalizedStringResource {
        r("holiday_hanukkah", "Hanukkah")
    }

    /// Purim
    public static var holidayPurim: LocalizedStringResource {
        r("holiday_purim", "Purim")
    }

    /// Passover
    public static var holidayPassover: LocalizedStringResource {
        r("holiday_passover", "Passover")
    }

    /// Makar Sankranti
    public static var holidayMakarSankranti: LocalizedStringResource {
        r("holiday_makar_sankranti", "Makar Sankranti")
    }

    /// Holi
    public static var holidayHoli: LocalizedStringResource {
        r("holiday_holi", "Holi")
    }

    /// Diwali
    public static var holidayDiwali: LocalizedStringResource {
        r("holiday_diwali", "Diwali")
    }

    /// Vaisakhi
    public static var holidayVaisakhi: LocalizedStringResource {
        r("holiday_vaisakhi", "Vaisakhi")
    }

    /// Guru Nanak Jayanti
    public static var holidayGuruNanakJayanti: LocalizedStringResource {
        r("holiday_guru_nanak_jayanti", "Guru Nanak Jayanti")
    }

    /// Vesak
    public static var holidayVesak: LocalizedStringResource {
        r("holiday_vesak", "Vesak")
    }

    /// Lunar New Year
    public static var holidayLunarNewYear: LocalizedStringResource {
        r("holiday_lunar_new_year", "Lunar New Year")
    }

    /// Dragon Boat Festival
    public static var holidayDragonBoat: LocalizedStringResource {
        r("holiday_dragon_boat", "Dragon Boat Festival")
    }

    /// Tanabata
    public static var holidayTanabata: LocalizedStringResource {
        r("holiday_tanabata", "Tanabata")
    }

    /// Mid-Autumn Festival
    public static var holidayMidAutumn: LocalizedStringResource {
        r("holiday_mid_autumn", "Mid-Autumn Festival")
    }

    /// Nowruz
    public static var holidayNowruz: LocalizedStringResource {
        r("holiday_nowruz", "Nowruz")
    }

    /// Yalda Night
    public static var holidayYalda: LocalizedStringResource {
        r("holiday_yalda", "Yalda Night")
    }

    /// Hıdırellez
    public static var holidayHidirellez: LocalizedStringResource {
        r("holiday_hidirellez", "Hıdırellez")
    }

    /// Children's Day (23 April)
    public static var holidayChildrensDayTR: LocalizedStringResource {
        r("holiday_childrens_day_t_r", "Children's Day (23 April)")
    }

    /// Republic Day (Turkey)
    public static var holidayRepublicDayTR: LocalizedStringResource {
        r("holiday_republic_day_t_r", "Republic Day (Turkey)")
    }

    /// Canada Day
    public static var holidayCanadaDay: LocalizedStringResource {
        r("holiday_canada_day", "Canada Day")
    }

    /// Independence Day (US)
    public static var holidayIndependenceUS: LocalizedStringResource {
        r("holiday_independence_u_s", "Independence Day (US)")
    }

    /// Bastille Day
    public static var holidayBastilleDay: LocalizedStringResource {
        r("holiday_bastille_day", "Bastille Day")
    }

    /// Mexican Independence Day
    public static var holidayIndependenceMX: LocalizedStringResource {
        r("holiday_independence_m_x", "Mexican Independence Day")
    }

    /// bright
    public static var moodBright: LocalizedStringResource {
        r("mood_bright", "bright")
    }

    /// content
    public static var moodContent: LocalizedStringResource {
        r("mood_content", "content")
    }

    /// thirsty
    public static var moodThirsty: LocalizedStringResource {
        r("mood_thirsty", "thirsty")
    }

    /// sleepy
    public static var moodSleepy: LocalizedStringResource {
        r("mood_sleepy", "sleepy")
    }

    /// dozing
    public static var moodDozing: LocalizedStringResource {
        r("mood_dozing", "dozing")
    }

    /// Seed
    public static var plantStageSeed: LocalizedStringResource {
        r("plant_stage_seed", "Seed")
    }

    /// Sprout
    public static var plantStageSprout: LocalizedStringResource {
        r("plant_stage_sprout", "Sprout")
    }

    /// Seedling
    public static var plantStageSeedling: LocalizedStringResource {
        r("plant_stage_seedling", "Seedling")
    }

    /// Leafing
    public static var plantStageLeafing: LocalizedStringResource {
        r("plant_stage_leafing", "Leafing")
    }

    /// Budding
    public static var plantStageBudding: LocalizedStringResource {
        r("plant_stage_budding", "Budding")
    }

    /// Sapling
    public static var plantStageSapling: LocalizedStringResource {
        r("plant_stage_sapling", "Sapling")
    }

    /// Young tree
    public static var plantStageYoung: LocalizedStringResource {
        r("plant_stage_young", "Young tree")
    }

    /// Tree
    public static var plantStageTree: LocalizedStringResource {
        r("plant_stage_tree", "Tree")
    }

    /// In bloom
    public static var plantStageBloom: LocalizedStringResource {
        r("plant_stage_bloom", "In bloom")
    }

    /// Filling out
    public static var plantStageFilling: LocalizedStringResource {
        r("plant_stage_filling", "Filling out")
    }

    /// Lush
    public static var plantStageLush: LocalizedStringResource {
        r("plant_stage_lush", "Lush")
    }

    /// Shaping up
    public static var plantStageShaping: LocalizedStringResource {
        r("plant_stage_shaping", "Shaping up")
    }

    /// Fruiting
    public static var plantStageFruiting: LocalizedStringResource {
        r("plant_stage_fruiting", "Fruiting")
    }

    /// Ripe
    public static var plantStageRipe: LocalizedStringResource {
        r("plant_stage_ripe", "Ripe")
    }

    /// All grown
    public static var plantStageGrown: LocalizedStringResource {
        r("plant_stage_grown", "All grown")
    }

    /// Egg
    public static var petStageEgg: LocalizedStringResource {
        r("pet_stage_egg", "Egg")
    }

    /// Wobbly egg
    public static var petStageWobbly: LocalizedStringResource {
        r("pet_stage_wobbly", "Wobbly egg")
    }

    /// Hatchling
    public static var petStageHatchling: LocalizedStringResource {
        r("pet_stage_hatchling", "Hatchling")
    }

    /// Baby
    public static var petStageBaby: LocalizedStringResource {
        r("pet_stage_baby", "Baby")
    }

    /// Little one
    public static var petStageLittle: LocalizedStringResource {
        r("pet_stage_little", "Little one")
    }

    /// Young
    public static var petStageYoung: LocalizedStringResource {
        r("pet_stage_young", "Young")
    }

    /// All grown
    public static var petStageGrown: LocalizedStringResource {
        r("pet_stage_grown", "All grown")
    }

    /// Magnolia
    public static var speciesMagnolia: LocalizedStringResource {
        r("species_magnolia", "Magnolia")
    }

    /// Cherry blossom
    public static var speciesCherry: LocalizedStringResource {
        r("species_cherry", "Cherry blossom")
    }

    /// Pomegranate
    public static var speciesPomegranate: LocalizedStringResource {
        r("species_pomegranate", "Pomegranate")
    }

    /// Azalea
    public static var speciesAzalea: LocalizedStringResource {
        r("species_azalea", "Azalea")
    }

    /// Lemon tree
    public static var speciesLemon: LocalizedStringResource {
        r("species_lemon", "Lemon tree")
    }

    /// Olive tree
    public static var speciesOlive: LocalizedStringResource {
        r("species_olive", "Olive tree")
    }

    /// Duckling
    public static var speciesDuckling: LocalizedStringResource {
        r("species_duckling", "Duckling")
    }

    /// Overhead
    public static var spotAbove: LocalizedStringResource {
        r("spot_above", "Overhead")
    }

    /// Sky
    public static var spotSky: LocalizedStringResource {
        r("spot_sky", "Sky")
    }

    /// Weather
    public static var spotWeather: LocalizedStringResource {
        r("spot_weather", "Weather")
    }

    /// On the tree
    public static var spotTree: LocalizedStringResource {
        r("spot_tree", "On the tree")
    }

    /// Pot
    public static var spotPot: LocalizedStringResource {
        r("spot_pot", "Pot")
    }

    /// Floor, left
    public static var spotLeft: LocalizedStringResource {
        r("spot_left", "Floor, left")
    }

    /// Floor, right
    public static var spotRight: LocalizedStringResource {
        r("spot_right", "Floor, right")
    }

    /// Rug
    public static var spotGround: LocalizedStringResource {
        r("spot_ground", "Rug")
    }

    /// Bunting
    public static var decorBunting: LocalizedStringResource {
        r("decor_bunting", "Bunting")
    }

    /// Fairy lights
    public static var decorFairyLights: LocalizedStringResource {
        r("decor_fairy_lights", "Fairy lights")
    }

    /// Paper lantern
    public static var decorPaperLantern: LocalizedStringResource {
        r("decor_paper_lantern", "Paper lantern")
    }

    /// Watering can
    public static var decorWateringCan: LocalizedStringResource {
        r("decor_watering_can", "Watering can")
    }

    /// Kilim
    public static var decorKilim: LocalizedStringResource {
        r("decor_kilim", "Kilim")
    }

    /// Terracotta pot
    public static var decorTerracotta: LocalizedStringResource {
        r("decor_terracotta", "Terracotta pot")
    }

    /// Blue glazed pot
    public static var decorGlazedPot: LocalizedStringResource {
        r("decor_glazed_pot", "Blue glazed pot")
    }

    /// Golden pot
    public static var decorGoldPot: LocalizedStringResource {
        r("decor_gold_pot", "Golden pot")
    }

    /// Dusk
    public static var decorDusk: LocalizedStringResource {
        r("decor_dusk", "Dusk")
    }

    /// Ornaments
    public static var decorOrnaments: LocalizedStringResource {
        r("decor_ornaments", "Ornaments")
    }

    /// Tree-top star
    public static var decorTreeStar: LocalizedStringResource {
        r("decor_tree_star", "Tree-top star")
    }

    /// Gift box
    public static var decorGiftBox: LocalizedStringResource {
        r("decor_gift_box", "Gift box")
    }

    /// Snowfall
    public static var decorSnowfall: LocalizedStringResource {
        r("decor_snowfall", "Snowfall")
    }

    /// Heart garland
    public static var decorHeartGarland: LocalizedStringResource {
        r("decor_heart_garland", "Heart garland")
    }

    /// Flowers
    public static var decorBouquet: LocalizedStringResource {
        r("decor_bouquet", "Flowers")
    }

    /// Jack-o'-lantern
    public static var decorPumpkin: LocalizedStringResource {
        r("decor_pumpkin", "Jack-o'-lantern")
    }

    /// Bats
    public static var decorBats: LocalizedStringResource {
        r("decor_bats", "Bats")
    }

    /// Full moon night
    public static var decorFullMoon: LocalizedStringResource {
        r("decor_full_moon", "Full moon night")
    }

    /// Halloween bunting
    public static var decorSpookyBunting: LocalizedStringResource {
        r("decor_spooky_bunting", "Halloween bunting")
    }

    /// Papel picado
    public static var decorPapelPicado: LocalizedStringResource {
        r("decor_papel_picado", "Papel picado")
    }

    /// Marigolds
    public static var decorMarigolds: LocalizedStringResource {
        r("decor_marigolds", "Marigolds")
    }

    /// Kinara
    public static var decorKinara: LocalizedStringResource {
        r("decor_kinara", "Kinara")
    }

    /// Confetti
    public static var decorConfetti: LocalizedStringResource {
        r("decor_confetti", "Confetti")
    }

    /// Shamrocks
    public static var decorShamrocks: LocalizedStringResource {
        r("decor_shamrocks", "Shamrocks")
    }

    /// Fireworks
    public static var decorFireworks: LocalizedStringResource {
        r("decor_fireworks", "Fireworks")
    }

    /// Falling leaves
    public static var decorAutumnLeaves: LocalizedStringResource {
        r("decor_autumn_leaves", "Falling leaves")
    }

    /// Egg basket
    public static var decorEggBasket: LocalizedStringResource {
        r("decor_egg_basket", "Egg basket")
    }

    /// Falling petals
    public static var decorPetals: LocalizedStringResource {
        r("decor_petals", "Falling petals")
    }

    /// Ramadan lantern
    public static var decorRamadanLantern: LocalizedStringResource {
        r("decor_ramadan_lantern", "Ramadan lantern")
    }

    /// Crescent and stars
    public static var decorCrescentGarland: LocalizedStringResource {
        r("decor_crescent_garland", "Crescent and stars")
    }

    /// Candy bowl
    public static var decorCandyBowl: LocalizedStringResource {
        r("decor_candy_bowl", "Candy bowl")
    }

    /// Oil lamps
    public static var decorOilLamps: LocalizedStringResource {
        r("decor_oil_lamps", "Oil lamps")
    }

    /// Pomegranates
    public static var decorPomegranates: LocalizedStringResource {
        r("decor_pomegranates", "Pomegranates")
    }

    /// Menorah
    public static var decorMenorah: LocalizedStringResource {
        r("decor_menorah", "Menorah")
    }

    /// Colour powder
    public static var decorColourPowder: LocalizedStringResource {
        r("decor_colour_powder", "Colour powder")
    }

    /// Kites
    public static var decorKites: LocalizedStringResource {
        r("decor_kites", "Kites")
    }

    /// Red lanterns
    public static var decorRedLanterns: LocalizedStringResource {
        r("decor_red_lanterns", "Red lanterns")
    }

    /// Harvest moon
    public static var decorHarvestMoon: LocalizedStringResource {
        r("decor_harvest_moon", "Harvest moon")
    }

    /// Wish notes
    public static var decorWishNotes: LocalizedStringResource {
        r("decor_wish_notes", "Wish notes")
    }

    /// Sabzeh
    public static var decorSabzeh: LocalizedStringResource {
        r("decor_sabzeh", "Sabzeh")
    }

    /// %@ flags
    public static func decorFlags(_ a0: String) -> LocalizedStringResource {
        r("decor_flags", "\(a0) flags")
    }

    // MARK: - Companion (Nestie)

    // MARK: - Companion (Nestie)

    /// %1$@ grew up in %2$lld days
    public static func ceremonyGrownIn(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("ceremony_grown_in", "\(a0) grew up in \(a1) days")
    }

    // MARK: - Companion (Nestie)

    /// %1$lld Leaves, %2$lld Sparkles
    public static func companionJarBoth(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("companion_jar_both", "\(a0) Leaves, \(a1) Sparkles")
    }

    /// %lld Sparkles
    public static func decoratePriceSparkles(_ a0: Int) -> LocalizedStringResource {
        r("decorate_price_sparkles", "\(a0) Sparkles")
    }



    /// +%1$lld Leaves · +%2$lld Sparkles
    public static func ceremonyCoins(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("ceremony_coins", "+\(a0) Leaves · +\(a1) Sparkles")
    }

    /// A housewarming gift!
    public static var welcomeTitle: LocalizedStringResource {
        r("welcome_title", "A housewarming gift!")
    }

    /// Enough to grab something, with change to spare
    public static var welcomeBody: LocalizedStringResource {
        r("welcome_body", "Enough to grab something, with change to spare")
    }

    /// Let's decorate
    public static var welcomeDecorate: LocalizedStringResource {
        r("welcome_decorate", "Let's decorate")
    }

    /// Maybe later
    public static var welcomeLater: LocalizedStringResource {
        r("welcome_later", "Maybe later")
    }

    // MARK: - Companion (Nestie)

    // MARK: - Companion · the catalog, the shop and Sparkles

    /// Basil
    public static var speciesBasil: LocalizedStringResource {
        r("species_basil", "Basil")
    }

    /// Sunflower
    public static var speciesSunflower: LocalizedStringResource {
        r("species_sunflower", "Sunflower")
    }

    /// Cactus
    public static var speciesCactus: LocalizedStringResource {
        r("species_cactus", "Cactus")
    }

    /// Daisy
    public static var speciesDaisy: LocalizedStringResource {
        r("species_daisy", "Daisy")
    }

    /// Mint
    public static var speciesMint: LocalizedStringResource {
        r("species_mint", "Mint")
    }

    /// Rosemary
    public static var speciesRosemary: LocalizedStringResource {
        r("species_rosemary", "Rosemary")
    }

    /// Snake plant
    public static var speciesSnakePlant: LocalizedStringResource {
        r("species_snake_plant", "Snake plant")
    }

    /// Fern
    public static var speciesFern: LocalizedStringResource {
        r("species_fern", "Fern")
    }

    /// Lavender
    public static var speciesLavender: LocalizedStringResource {
        r("species_lavender", "Lavender")
    }

    /// Peony
    public static var speciesPeony: LocalizedStringResource {
        r("species_peony", "Peony")
    }

    /// Monstera
    public static var speciesMonstera: LocalizedStringResource {
        r("species_monstera", "Monstera")
    }

    /// Rose
    public static var speciesRose: LocalizedStringResource {
        r("species_rose", "Rose")
    }

    /// Orchid
    public static var speciesOrchid: LocalizedStringResource {
        r("species_orchid", "Orchid")
    }

    /// Bonsai
    public static var speciesBonsai: LocalizedStringResource {
        r("species_bonsai", "Bonsai")
    }

    /// Tulip
    public static var speciesTulip: LocalizedStringResource {
        r("species_tulip", "Tulip")
    }

    /// Maple
    public static var speciesMaple: LocalizedStringResource {
        r("species_maple", "Maple")
    }

    /// Pumpkin
    public static var speciesPumpkin: LocalizedStringResource {
        r("species_pumpkin", "Pumpkin")
    }

    /// Pine tree
    public static var speciesPine: LocalizedStringResource {
        r("species_pine", "Pine tree")
    }

    /// Snowdrop
    public static var speciesSnowdrop: LocalizedStringResource {
        r("species_snowdrop", "Snowdrop")
    }

    /// Kitten
    public static var speciesKitten: LocalizedStringResource {
        r("species_kitten", "Kitten")
    }

    /// Hedgehog
    public static var speciesHedgehog: LocalizedStringResource {
        r("species_hedgehog", "Hedgehog")
    }

    /// Hamster
    public static var speciesHamster: LocalizedStringResource {
        r("species_hamster", "Hamster")
    }

    /// Turtle
    public static var speciesTurtle: LocalizedStringResource {
        r("species_turtle", "Turtle")
    }

    /// Goldfish
    public static var speciesGoldfish: LocalizedStringResource {
        r("species_goldfish", "Goldfish")
    }

    /// Puppy
    public static var speciesPuppy: LocalizedStringResource {
        r("species_puppy", "Puppy")
    }

    /// Bunny
    public static var speciesBunny: LocalizedStringResource {
        r("species_bunny", "Bunny")
    }

    /// Fox
    public static var speciesFox: LocalizedStringResource {
        r("species_fox", "Fox")
    }

    /// Owl
    public static var speciesOwl: LocalizedStringResource {
        r("species_owl", "Owl")
    }

    /// Deer
    public static var speciesDeer: LocalizedStringResource {
        r("species_deer", "Deer")
    }

    /// Penguin
    public static var speciesPenguin: LocalizedStringResource {
        r("species_penguin", "Penguin")
    }

    /// Snow fox
    public static var speciesSnowFox: LocalizedStringResource {
        r("species_snow_fox", "Snow fox")
    }

    /// Polar bear cub
    public static var speciesPolarCub: LocalizedStringResource {
        r("species_polar_cub", "Polar bear cub")
    }

    /// Forest friends
    public static var packForestFriends: LocalizedStringResource {
        r("pack_forest_friends", "Forest friends")
    }

    /// Snow friends
    public static var packSnowFriends: LocalizedStringResource {
        r("pack_snow_friends", "Snow friends")
    }

    /// Windowsill
    public static var decorWindowsill: LocalizedStringResource {
        r("decor_windowsill", "Windowsill")
    }

    /// Balcony
    public static var decorBalcony: LocalizedStringResource {
        r("decor_balcony", "Balcony")
    }

    /// Starry rooftop
    public static var decorStarryRooftop: LocalizedStringResource {
        r("decor_starry_rooftop", "Starry rooftop")
    }

    /// Winter sky
    public static var decorWinterSky: LocalizedStringResource {
        r("decor_winter_sky", "Winter sky")
    }

    /// Wind chime
    public static var decorWindChime: LocalizedStringResource {
        r("decor_wind_chime", "Wind chime")
    }

    /// Bow
    public static var decorBow: LocalizedStringResource {
        r("decor_bow", "Bow")
    }

    /// Scarf
    public static var decorScarf: LocalizedStringResource {
        r("decor_scarf", "Scarf")
    }

    /// Party hat
    public static var decorPartyHat: LocalizedStringResource {
        r("decor_party_hat", "Party hat")
    }

    /// Tiny crown
    public static var decorTinyCrown: LocalizedStringResource {
        r("decor_tiny_crown", "Tiny crown")
    }

    /// Bird feeder
    public static var decorBirdFeeder: LocalizedStringResource {
        r("decor_bird_feeder", "Bird feeder")
    }

    /// Watermelon
    public static var decorWatermelon: LocalizedStringResource {
        r("decor_watermelon", "Watermelon")
    }

    /// Wearing
    public static var spotWearing: LocalizedStringResource {
        r("spot_wearing", "Wearing")
    }

    /// Shop
    public static var shopTitle: LocalizedStringResource {
        r("shop_title", "Shop")
    }

    /// Decor
    public static var shopDecor: LocalizedStringResource {
        r("shop_decor", "Decor")
    }

    /// Add Sparkles
    public static var shopAddSparkles: LocalizedStringResource {
        r("shop_add_sparkles", "Add Sparkles")
    }

    /// Sky and scenes
    public static var shopShelfScenes: LocalizedStringResource {
        r("shop_shelf_scenes", "Sky and scenes")
    }

    /// Floor
    public static var shopShelfFloor: LocalizedStringResource {
        r("shop_shelf_floor", "Floor")
    }

    /// From the holidays
    public static var shopShelfHolidays: LocalizedStringResource {
        r("shop_shelf_holidays", "From the holidays")
    }

    /// Free
    public static var standingFree: LocalizedStringResource {
        r("standing_free", "Free")
    }

    /// Free now
    public static var standingSeasonFree: LocalizedStringResource {
        r("standing_season_free", "Free now")
    }


    /// Back in %@
    public static func standingBack(_ a0: String) -> LocalizedStringResource {
        r("standing_back", "Back in \(a0)")
    }


    /// Comes with holidays
    public static var standingHolidays: LocalizedStringResource {
        r("standing_holidays", "Comes with holidays")
    }

    /// %lld in the album
    public static func standingAlbum(_ a0: Int) -> LocalizedStringResource {
        r("standing_album", "\(a0) in the album")
    }

    /// On birthdays
    public static var standingBirthdays: LocalizedStringResource {
        r("standing_birthdays", "On birthdays")
    }

    /// Grow them all
    public static var standingGrowAll: LocalizedStringResource {
        r("standing_grow_all", "Grow them all")
    }

    /// Buy %@?
    public static func buyConfirmTitle(_ a0: String) -> LocalizedStringResource {
        r("buy_confirm_title", "Buy \(a0)?")
    }




    /// %lld Leaves short
    public static func buyShortLeavesTitle(_ a0: Int) -> LocalizedStringResource {
        r("buy_short_leaves_title", "\(a0) Leaves short")
    }



    /// Not enough in the jar
    public static var buyShortTitle: LocalizedStringResource {
        r("buy_short_title", "Not enough in the jar")
    }






    /// Sparkles go in the house jar, for anyone in the house to spend. They never expire.
    public static var storeNote: LocalizedStringResource {
        r("store_note", "Sparkles go in the house jar, for anyone in the house to spend. They never expire.")
    }

    /// Test store · nothing is charged
    public static var storeTest: LocalizedStringResource {
        r("store_test", "Test store · nothing is charged")
    }

    /// Free test
    public static var storeTestPrice: LocalizedStringResource {
        r("store_test_price", "Free test")
    }


    // MARK: - Companion · not enough Leaves

    // MARK: - Companion · the purchase card and the store

    /// For the whole house
    public static var shopSubtitle: LocalizedStringResource {
        r("shop_subtitle", "For the whole house")
    }

    /// Till %@
    public static func saleUntil(_ a0: String) -> LocalizedStringResource {
        r("sale_until", "Till \(a0)")
    }

    /// %lld Leaves
    public static func shopLeavesCount(_ a0: Int) -> LocalizedStringResource {
        r("shop_leaves_count", "\(a0) Leaves")
    }

    /// %lld Sparkles
    public static func shopSparklesCount(_ a0: Int) -> LocalizedStringResource {
        r("shop_sparkles_count", "\(a0) Sparkles")
    }

    /// Price
    public static var cardPrice: LocalizedStringResource {
        r("card_price", "Price")
    }

    /// Jar after
    public static var cardJarAfter: LocalizedStringResource {
        r("card_jar_after", "Jar after")
    }

    /// Buy
    public static var cardBuy: LocalizedStringResource {
        r("card_buy", "Buy")
    }

    /// Pay
    public static var cardPay: LocalizedStringResource {
        r("card_pay", "Pay")
    }

    /// Not now
    public static var cardNotNow: LocalizedStringResource {
        r("card_not_now", "Not now")
    }

    /// From the house jar. Everyone here shares it.
    public static var cardFromJar: LocalizedStringResource {
        r("card_from_jar", "From the house jar. Everyone here shares it.")
    }

    /// from the jar, all of them
    public static var cardFromJarAll: LocalizedStringResource {
        r("card_from_jar_all", "from the jar, all of them")
    }

    /// makes up the rest
    public static var cardMakesUp: LocalizedStringResource {
        r("card_makes_up", "makes up the rest")
    }

    /// 1 Sparkle covers 1 Leaf
    public static var cardRate: LocalizedStringResource {
        r("card_rate", "1 Sparkle covers 1 Leaf")
    }

    /// Save up instead
    public static var cardSaveUp: LocalizedStringResource {
        r("card_save_up", "Save up instead")
    }

    /// %1$@ is %2$lld Leaves. The jar has %3$lld Leaves and %4$lld Sparkles: %5$lld Sparkles short.
    public static func cardShortSumLeaves(_ a0: String, _ a1: Int, _ a2: Int, _ a3: Int, _ a4: Int) -> LocalizedStringResource {
        r("card_short_sum_leaves", "\(a0) is \(a1) Leaves. The jar has \(a2) Leaves and \(a3) Sparkles: \(a4) Sparkles short.")
    }

    /// %1$@ is %2$lld Sparkles. The jar has %3$lld: %4$lld short.
    public static func cardShortSumSparkles(_ a0: String, _ a1: Int, _ a2: Int, _ a3: Int) -> LocalizedStringResource {
        r("card_short_sum_sparkles", "\(a0) is \(a1) Sparkles. The jar has \(a2): \(a3) short.")
    }

    /// %1$lld of %2$lld
    public static func cardOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("card_of", "\(a0) of \(a1)")
    }

    /// %1$lld of %2$@ (spoken: "300 of 500 Sparkles")
    public static func cardOfSpoken(_ a0: Int, _ a1: String) -> LocalizedStringResource {
        r("card_of_spoken", "\(a0) of \(a1)")
    }

    /// See Sparkle packs
    public static var cardSeePacks: LocalizedStringResource {
        r("card_see_packs", "See Sparkle packs")
    }

    /// It's in the house!
    public static var cardHooray: LocalizedStringResource {
        r("card_hooray", "It's in the house!")
    }

    /// %@ is yours now.
    public static func cardNowYours(_ a0: String) -> LocalizedStringResource {
        r("card_now_yours", "\(a0) is yours now.")
    }

    /// Put it out
    public static var cardPutOut: LocalizedStringResource {
        r("card_put_out", "Put it out")
    }

    /// Keep shopping
    public static var cardKeepShopping: LocalizedStringResource {
        r("card_keep_shopping", "Keep shopping")
    }

    /// Starts growing right away
    public static var cardStartsGrowing: LocalizedStringResource {
        r("card_starts_growing", "Starts growing right away")
    }

    /// Changes the sky
    public static var forSky: LocalizedStringResource {
        r("for_sky", "Changes the sky")
    }

    /// Hangs overhead
    public static var forAbove: LocalizedStringResource {
        r("for_above", "Hangs overhead")
    }

    /// Goes on the tree
    public static var forTree: LocalizedStringResource {
        r("for_tree", "Goes on the tree")
    }

    /// Something to wear
    public static var forWearing: LocalizedStringResource {
        r("for_wearing", "Something to wear")
    }

    /// A new pot
    public static var forPot: LocalizedStringResource {
        r("for_pot", "A new pot")
    }

    /// For a corner of the floor
    public static var forFloor: LocalizedStringResource {
        r("for_floor", "For a corner of the floor")
    }

    /// Goes under the pot
    public static var forGround: LocalizedStringResource {
        r("for_ground", "Goes under the pot")
    }

    /// Changes the weather
    public static var forWeather: LocalizedStringResource {
        r("for_weather", "Changes the weather")
    }

    /// A plant to grow next
    public static var forPlant: LocalizedStringResource {
        r("for_plant", "A plant to grow next")
    }

    /// A pet to raise next
    public static var forPet: LocalizedStringResource {
        r("for_pet", "A pet to raise next")
    }

    /// Every house has one. Put it out in Decorate.
    public static var infoFree: LocalizedStringResource {
        r("info_free", "Every house has one. Put it out in Decorate.")
    }

    /// It's in the house. Put it out in Decorate.
    public static var infoHave: LocalizedStringResource {
        r("info_have", "It's in the house. Put it out in Decorate.")
    }

    /// Yours to grow. Pick it next time you choose.
    public static var infoYoursToGrow: LocalizedStringResource {
        r("info_yours_to_grow", "Yours to grow. Pick it next time you choose.")
    }

    /// Free to grow while its season lasts. Pick it next time you choose.
    public static var infoSeasonFree: LocalizedStringResource {
        r("info_season_free", "Free to grow while its season lasts. Pick it next time you choose.")
    }

    /// Free while the day lasts. Put it out in Decorate.
    public static var infoFreeToday: LocalizedStringResource {
        r("info_free_today", "Free while the day lasts. Put it out in Decorate.")
    }

    /// Back in %@, free to grow while it lasts.
    public static func infoSeason(_ a0: String) -> LocalizedStringResource {
        r("info_season", "Back in \(a0), free to grow while it lasts.")
    }

    /// Comes with %@, free while it lasts.
    public static func infoHoliday(_ a0: String) -> LocalizedStringResource {
        r("info_holiday", "Comes with \(a0), free while it lasts.")
    }

    /// Comes with the holidays this house celebrates, free while they last.
    public static var infoHolidays: LocalizedStringResource {
        r("info_holidays", "Comes with the holidays this house celebrates, free while they last.")
    }

    /// Unlocks when %lld have grown up in your album.
    public static func infoAlbum(_ a0: Int) -> LocalizedStringResource {
        r("info_album", "Unlocks when \(a0) have grown up in your album.")
    }

    /// Free on any day with a birthday in the house calendar.
    public static var infoBirthday: LocalizedStringResource {
        r("info_birthday", "Free on any day with a birthday in the house calendar.")
    }

    /// For growing every plant and pet that's free.
    public static var infoGrowAll: LocalizedStringResource {
        r("info_grow_all", "For growing every plant and pet that's free.")
    }

    /// Sparkles in the house jar
    public static var storeHero: LocalizedStringResource {
        r("store_hero", "Sparkles in the house jar")
    }

    /// %1$@ needs %2$lld more Sparkles
    public static func storeGoal(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("store_goal", "\(a0) needs \(a1) more Sparkles")
    }

    /// Enough for %@
    public static func storeEnoughFor(_ a0: String) -> LocalizedStringResource {
        r("store_enough_for", "Enough for \(a0)")
    }

    /// +%lld in the jar
    public static func storeLanded(_ a0: Int) -> LocalizedStringResource {
        r("store_landed", "+\(a0) in the jar")
    }

    /// Enough for %@ now
    public static func storeEnoughNow(_ a0: String) -> LocalizedStringResource {
        r("store_enough_now", "Enough for \(a0) now")
    }

    /// Waiting for approval
    public static var storeWaiting: LocalizedStringResource {
        r("store_waiting", "Waiting for approval")
    }

    /// Couldn't verify it. Nothing added.
    public static var storeUnverified: LocalizedStringResource {
        r("store_unverified", "Couldn't verify it. Nothing added.")
    }

    /// Not confirmed yet. We'll retry.
    public static var storeRetrying: LocalizedStringResource {
        r("store_retrying", "Not confirmed yet. We'll retry.")
    }

    /// Couldn't reach the App Store.
    public static var storeUnavailable: LocalizedStringResource {
        r("store_unavailable", "Couldn't reach the App Store.")
    }

    /// Try again
    public static var storeRetry: LocalizedStringResource {
        r("store_retry", "Try again")
    }

    /// Didn't go through. Try again.
    public static var storeDidnt: LocalizedStringResource {
        r("store_didnt", "Didn't go through. Try again.")
    }

    /// Sparkles
    public static var storePackUnit: LocalizedStringResource {
        r("store_pack_unit", "Sparkles")
    }

    // MARK: - Sparkles store · pack cards

    /// +%lld% more
    public static func storeBonus(_ a0: Int) -> LocalizedStringResource {
        r("store_bonus", "+\(a0)% more")
    }

    /// Starter
    public static var storeStarter: LocalizedStringResource {
        r("store_starter", "Starter")
    }

    // MARK: - Companion · best value

    /// Best value
    public static var storeBestValue: LocalizedStringResource {
        r("store_best_value", "Best value")
    }

    // MARK: - Nestie on the server

    /// Not for sale right now
    public static var cardUnavailableTitle: LocalizedStringResource {
        r("card_unavailable_title", "Not for sale right now")
    }

    /// It isn't on sale today, so nothing was spent.
    public static var cardUnavailableLine: LocalizedStringResource {
        r("card_unavailable_line", "It isn't on sale today, so nothing was spent.")
    }

    /// Couldn't buy it
    public static var cardOfflineTitle: LocalizedStringResource {
        r("card_offline_title", "Couldn't buy it")
    }

    /// Nothing was spent. Check your connection and try again.
    public static var cardOfflineLine: LocalizedStringResource {
        r("card_offline_line", "Nothing was spent. Check your connection and try again.")
    }

    // MARK: - Nestie, step 2 review

    /// Nestie couldn't be read just now
    public static var companionUnreadable: LocalizedStringResource {
        r("companion_unreadable", "Nestie couldn't be read just now")
    }

    /// Ready on %1$@
    public static func companionReadyOn(_ a0: String) -> LocalizedStringResource {
        r("companion_ready_on", "Ready on \(a0)")
    }

    // MARK: - Nestie, step 3: the house votes on the next one

    /// A new seed
    public static var voteSeedTitle: LocalizedStringResource {
        r("vote_seed_title", "A new seed")
    }

    /// The house is picking
    public static var voteSeedSubtitle: LocalizedStringResource {
        r("vote_seed_subtitle", "The house is picking")
    }

    /// Vote
    public static var voteVote: LocalizedStringResource {
        r("vote_vote", "Vote")
    }

    /// Change my votes
    public static var voteChange: LocalizedStringResource {
        r("vote_change", "Change my votes")
    }

    /// %1$lld of %2$lld have answered
    public static func voteAnswered(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("vote_answered", "\(a0) of \(a1) have answered")
    }

    /// Closes
    public static var voteCloses: LocalizedStringResource {
        r("vote_closes", "Closes")
    }

    /// Nobody said yes to any of them. Pick one yourself.
    public static var voteNobody: LocalizedStringResource {
        r("vote_nobody", "Nobody said yes to any of them. Pick one yourself.")
    }

    /// Getting the options
    public static var voteLoading: LocalizedStringResource {
        r("vote_loading", "Getting the options")
    }

    /// %@, you said yes
    public static func voteYouYes(_ a0: String) -> LocalizedStringResource {
        r("vote_you_yes", "\(a0), you said yes")
    }

    /// %@, you said no
    public static func voteYouNo(_ a0: String) -> LocalizedStringResource {
        r("vote_you_no", "\(a0), you said no")
    }

    /// %@, not answered yet
    public static func voteNotAnswered(_ a0: String) -> LocalizedStringResource {
        r("vote_not_answered", "\(a0), not answered yet")
    }

    /// Say yes or no to each one. The one with the most yeses wins.
    public static var voteHint: LocalizedStringResource {
        r("vote_hint", "Say yes or no to each one. The one with the most yeses wins.")
    }

    /// Yes
    public static var voteYes: LocalizedStringResource {
        r("vote_yes", "Yes")
    }

    /// No
    public static var voteNo: LocalizedStringResource {
        r("vote_no", "No")
    }

    /// Yes to %@
    public static func voteYesFor(_ a0: String) -> LocalizedStringResource {
        r("vote_yes_for", "Yes to \(a0)")
    }

    /// No to %@
    public static func voteNoFor(_ a0: String) -> LocalizedStringResource {
        r("vote_no_for", "No to \(a0)")
    }

    /// %1$lld yes · %2$lld no
    public static func voteCounts(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("vote_counts", "\(a0) yes · \(a1) no")
    }

    /// Already in your album
    public static var voteInAlbum: LocalizedStringResource {
        r("vote_in_album", "Already in your album")
    }

    /// Plant
    public static var voteKindPlant: LocalizedStringResource {
        r("vote_kind_plant", "Plant")
    }

    /// Pet
    public static var voteKindPet: LocalizedStringResource {
        r("vote_kind_pet", "Pet")
    }

    /// Settle it now
    public static var voteSettle: LocalizedStringResource {
        r("vote_settle", "Settle it now")
    }

    /// Counts the answers so far and picks the winner.
    public static var voteSettleHint: LocalizedStringResource {
        r("vote_settle_hint", "Counts the answers so far and picks the winner.")
    }

    /// Nobody else has answered yet, so there's nothing to count. Pick one yourself, or give the others a little longer.
    public static var voteNoteAlone: LocalizedStringResource {
        r("vote_note_alone", "Nobody else has answered yet, so there's nothing to count. Pick one yourself, or give the others a little longer.")
    }

    /// Nobody has said yes to anything yet. Say yes to the ones you like, or wait for the others.
    public static var voteNoteNoYes: LocalizedStringResource {
        r("vote_note_no_yes", "Nobody has said yes to anything yet. Say yes to the ones you like, or wait for the others.")
    }

    /// Pick one yourself
    public static var votePickInstead: LocalizedStringResource {
        r("vote_pick_instead", "Pick one yourself")
    }

    /// The house picked %@
    public static func voteResultTitle(_ a0: String) -> LocalizedStringResource {
        r("vote_result_title", "The house picked \(a0)")
    }

    /// A new kind
    public static var voteUnknownKind: LocalizedStringResource {
        r("vote_unknown_kind", "A new kind")
    }

    /// The house is voting on this one now. Say yes or no to each, or settle it.
    public static var voteRefusedVoting: LocalizedStringResource {
        r("vote_refused_voting", "The house is voting on this one now. Say yes or no to each, or settle it.")
    }

    /// The house already chose. The new one will show up in a moment.
    public static var voteRefusedChose: LocalizedStringResource {
        r("vote_refused_chose", "The house already chose. The new one will show up in a moment.")
    }

    /// That vote is over.
    public static var voteRefusedOver: LocalizedStringResource {
        r("vote_refused_over", "That vote is over.")
    }

    /// That isn't one of the options.
    public static var voteRefusedOption: LocalizedStringResource {
        r("vote_refused_option", "That isn't one of the options.")
    }

    /// Opening the vote
    public static var voteOpening: LocalizedStringResource {
        r("vote_opening", "Opening the vote")
    }

    // MARK: - Nestie, step 6: the finale

    /// %1$@ · %2$@
    public static func companionColoured(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("companion_coloured", "\(a0) · \(a1)")
    }

    /// You've grown them all
    public static var finaleTitle: LocalizedStringResource {
        r("finale_title", "You've grown them all")
    }

    /// The tiny crown is yours now
    public static var finaleCrown: LocalizedStringResource {
        r("finale_crown", "The tiny crown is yours now")
    }

    /// Grow a favourite again, in a new colour
    public static var finaleDoor: LocalizedStringResource {
        r("finale_door", "Grow a favourite again, in a new colour")
    }

    /// On we go
    public static var finaleDone: LocalizedStringResource {
        r("finale_done", "On we go")
    }

    /// %lld grown
    public static func finaleCount(_ a0: Int) -> LocalizedStringResource {
        r("finale_count", "\(a0) grown")
    }

    /// %@, in a new colour
    public static func colourPickTitle(_ a0: String) -> LocalizedStringResource {
        r("colour_pick_title", "\(a0), in a new colour")
    }

    /// Every colour can be grown once
    public static var colourPickHint: LocalizedStringResource {
        r("colour_pick_hint", "Every colour can be grown once")
    }

    /// The usual colours
    public static var colourPickOriginal: LocalizedStringResource {
        r("colour_pick_original", "The usual colours")
    }

    /// Grown
    public static var colourGrown: LocalizedStringResource {
        r("colour_grown", "Grown")
    }

    /// That colour isn't open yet, or you've grown it already.
    public static var colourRefusedLocked: LocalizedStringResource {
        r("colour_refused_locked", "That colour isn't open yet, or you've grown it already.")
    }

    /// There's no such colour.
    public static var colourRefusedNone: LocalizedStringResource {
        r("colour_refused_none", "There's no such colour.")
    }

    // The names are the colourway tables in Docs/Companion/art/RULES.md, section 17
    // (English here, Turkish in the catalog).
    /// The name of one species' new colour (1-3), for its card and its swatch.
    public static func companionColour(_ species: Species, _ colour: Int) -> LocalizedStringResource {
        switch (species, colour) {
        case (.magnolia, 1): r("companion_colour_magnolia_1", "White")
        case (.magnolia, 2): r("companion_colour_magnolia_2", "Black Tulip")
        case (.magnolia, 3): r("companion_colour_magnolia_3", "Yellow")
        case (.cherry, 1): r("companion_colour_cherry_1", "White Yoshino")
        case (.cherry, 2): r("companion_colour_cherry_2", "Weeping pink")
        case (.cherry, 3): r("companion_colour_cherry_3", "Deep Kanzan")
        case (.pomegranate, 1): r("companion_colour_pomegranate_1", "White bloom")
        case (.pomegranate, 2): r("companion_colour_pomegranate_2", "Dark dwarf")
        case (.pomegranate, 3): r("companion_colour_pomegranate_3", "Golden")
        case (.azalea, 1): r("companion_colour_azalea_1", "White")
        case (.azalea, 2): r("companion_colour_azalea_2", "Flame orange")
        case (.azalea, 3): r("companion_colour_azalea_3", "Violet")
        case (.lemon, 1): r("companion_colour_lemon_1", "Pink eureka")
        case (.lemon, 2): r("companion_colour_lemon_2", "Lime")
        case (.lemon, 3): r("companion_colour_lemon_3", "Blood orange")
        case (.olive, 1): r("companion_colour_olive_1", "Manzanilla")
        case (.olive, 2): r("companion_colour_olive_2", "Golden bronze")
        case (.olive, 3): r("companion_colour_olive_3", "Silver ruby")
        case (.basil, 1): r("companion_colour_basil_1", "Dark Opal")
        case (.basil, 2): r("companion_colour_basil_2", "Lemon")
        case (.basil, 3): r("companion_colour_basil_3", "Variegated")
        case (.sunflower, 1): r("companion_colour_sunflower_1", "Velvet Queen")
        case (.sunflower, 2): r("companion_colour_sunflower_2", "Lemon")
        case (.sunflower, 3): r("companion_colour_sunflower_3", "Italian white")
        case (.cactus, 1): r("companion_colour_cactus_1", "Blue torch")
        case (.cactus, 2): r("companion_colour_cactus_2", "Golden barrel")
        case (.cactus, 3): r("companion_colour_cactus_3", "Prickly pear")
        case (.daisy, 1): r("companion_colour_daisy_1", "English pink")
        case (.daisy, 2): r("companion_colour_daisy_2", "Golden")
        case (.daisy, 3): r("companion_colour_daisy_3", "Blue felicia")
        case (.mint, 1): r("companion_colour_mint_1", "Chocolate")
        case (.mint, 2): r("companion_colour_mint_2", "Pineapple")
        case (.mint, 3): r("companion_colour_mint_3", "Apple")
        case (.rosemary, 1): r("companion_colour_rosemary_1", "Pink flowers")
        case (.rosemary, 2): r("companion_colour_rosemary_2", "White flowers")
        case (.rosemary, 3): r("companion_colour_rosemary_3", "Golden")
        case (.snakePlant, 1): r("companion_colour_snake_plant_1", "Moonshine")
        case (.snakePlant, 2): r("companion_colour_snake_plant_2", "Black gold")
        case (.snakePlant, 3): r("companion_colour_snake_plant_3", "Lime")
        case (.fern, 1): r("companion_colour_fern_1", "Silver lady")
        case (.fern, 2): r("companion_colour_fern_2", "Lemon button")
        case (.fern, 3): r("companion_colour_fern_3", "Autumn")
        case (.lavender, 1): r("companion_colour_lavender_1", "White")
        case (.lavender, 2): r("companion_colour_lavender_2", "Pink")
        case (.lavender, 3): r("companion_colour_lavender_3", "Hidcote")
        case (.peony, 1): r("companion_colour_peony_1", "White")
        case (.peony, 2): r("companion_colour_peony_2", "Coral")
        case (.peony, 3): r("companion_colour_peony_3", "Crimson")
        case (.monstera, 1): r("companion_colour_monstera_1", "Albo variegata")
        case (.monstera, 2): r("companion_colour_monstera_2", "Constellation")
        case (.monstera, 3): r("companion_colour_monstera_3", "Mint")
        case (.rose, 1): r("companion_colour_rose_1", "White")
        case (.rose, 2): r("companion_colour_rose_2", "Peach")
        case (.rose, 3): r("companion_colour_rose_3", "Burgundy")
        case (.orchid, 1): r("companion_colour_orchid_1", "Butter yellow")
        case (.orchid, 2): r("companion_colour_orchid_2", "Violet")
        case (.orchid, 3): r("companion_colour_orchid_3", "Pure white")
        case (.bonsai, 1): r("companion_colour_bonsai_1", "Autumn gold")
        case (.bonsai, 2): r("companion_colour_bonsai_2", "In blossom")
        case (.bonsai, 3): r("companion_colour_bonsai_3", "Silver olive")
        case (.tulip, 1): r("companion_colour_tulip_1", "Rembrandt")
        case (.tulip, 2): r("companion_colour_tulip_2", "Queen of Night")
        case (.tulip, 3): r("companion_colour_tulip_3", "Apricot")
        case (.maple, 1): r("companion_colour_maple_1", "Golden")
        case (.maple, 2): r("companion_colour_maple_2", "Spring green")
        case (.maple, 3): r("companion_colour_maple_3", "Bloodgood")
        case (.pumpkin, 1): r("companion_colour_pumpkin_1", "Lumina")
        case (.pumpkin, 2): r("companion_colour_pumpkin_2", "Jarrahdale")
        case (.pumpkin, 3): r("companion_colour_pumpkin_3", "Cinderella")
        case (.pine, 1): r("companion_colour_pine_1", "Blue spruce")
        case (.pine, 2): r("companion_colour_pine_2", "Golden")
        case (.pine, 3): r("companion_colour_pine_3", "Frosted")
        case (.snowdrop, 1): r("companion_colour_snowdrop_1", "Yellow")
        case (.snowdrop, 2): r("companion_colour_snowdrop_2", "Green-tipped")
        case (.snowdrop, 3): r("companion_colour_snowdrop_3", "Glaucous")
        case (.duckling, 1): r("companion_colour_duckling_1", "Mallard")
        case (.duckling, 2): r("companion_colour_duckling_2", "Pied")
        case (.duckling, 3): r("companion_colour_duckling_3", "Blue")
        case (.kitten, 1): r("companion_colour_kitten_1", "Silver tabby")
        case (.kitten, 2): r("companion_colour_kitten_2", "Tuxedo")
        case (.kitten, 3): r("companion_colour_kitten_3", "Calico")
        case (.hedgehog, 1): r("companion_colour_hedgehog_1", "Albino")
        case (.hedgehog, 2): r("companion_colour_hedgehog_2", "Cinnamon")
        case (.hedgehog, 3): r("companion_colour_hedgehog_3", "Salt & pepper")
        case (.hamster, 1): r("companion_colour_hamster_1", "Winter white")
        case (.hamster, 2): r("companion_colour_hamster_2", "Chocolate")
        case (.hamster, 3): r("companion_colour_hamster_3", "Dalmatian")
        case (.turtle, 1): r("companion_colour_turtle_1", "Tortoise")
        case (.turtle, 2): r("companion_colour_turtle_2", "Painted")
        case (.turtle, 3): r("companion_colour_turtle_3", "Albino")
        case (.goldfish, 1): r("companion_colour_goldfish_1", "Calico")
        case (.goldfish, 2): r("companion_colour_goldfish_2", "White oranda")
        case (.goldfish, 3): r("companion_colour_goldfish_3", "Black moor")
        case (.puppy, 1): r("companion_colour_puppy_1", "Chocolate lab")
        case (.puppy, 2): r("companion_colour_puppy_2", "Border collie")
        case (.puppy, 3): r("companion_colour_puppy_3", "Cream")
        case (.bunny, 1): r("companion_colour_bunny_1", "Himalayan")
        case (.bunny, 2): r("companion_colour_bunny_2", "Chestnut")
        case (.bunny, 3): r("companion_colour_bunny_3", "Lilac")
        case (.fox, 1): r("companion_colour_fox_1", "Silver")
        case (.fox, 2): r("companion_colour_fox_2", "Cross")
        case (.fox, 3): r("companion_colour_fox_3", "Golden")
        case (.owl, 1): r("companion_colour_owl_1", "Snowy")
        case (.owl, 2): r("companion_colour_owl_2", "Barn")
        case (.owl, 3): r("companion_colour_owl_3", "Red screech")
        case (.deer, 1): r("companion_colour_deer_1", "Sika")
        case (.deer, 2): r("companion_colour_deer_2", "Fallow")
        case (.deer, 3): r("companion_colour_deer_3", "White fallow")
        case (.penguin, 1): r("companion_colour_penguin_1", "Little blue")
        case (.penguin, 2): r("companion_colour_penguin_2", "Rockhopper")
        case (.penguin, 3): r("companion_colour_penguin_3", "Isabelline")
        case (.snowFox, 1): r("companion_colour_snow_fox_1", "Arctic dusk")
        case (.snowFox, 2): r("companion_colour_snow_fox_2", "Summer coat")
        case (.snowFox, 3): r("companion_colour_snow_fox_3", "Lilac pearl")
        case (.polarCub, 1): r("companion_colour_polar_cub_1", "Cinnamon")
        case (.polarCub, 2): r("companion_colour_polar_cub_2", "Panda")
        case (.polarCub, 3): r("companion_colour_polar_cub_3", "Black bear")
        default: r("companion_colour_generic", "Colour \(colour)")
        }
    }

    // MARK: - NestZone Plus

    /// That's part of NestZone Plus.
    public static var proRequiredMessage: LocalizedStringResource {
        r("pro_required_message", "That's part of NestZone Plus.")
    }

    /// Deleted member
    public static var memberDeleted: LocalizedStringResource {
        r("member_deleted", "Deleted member")
    }

    /// The calendar is part of Plus
    public static var paywallTitleCalendar: LocalizedStringResource {
        r("paywall_title_calendar", "The calendar is part of Plus")
    }

    /// Calendar superpowers come with Plus
    public static var paywallTitleCalendarPlus: LocalizedStringResource {
        r("paywall_title_calendar_plus", "Calendar superpowers come with Plus")
    }

    /// Money is part of Plus
    public static var paywallTitleFinance: LocalizedStringResource {
        r("paywall_title_finance", "Money is part of Plus")
    }

    /// Shopping by aisle is part of Plus
    public static var paywallTitleShoppingCategories: LocalizedStringResource {
        r("paywall_title_shopping_categories", "Shopping by aisle is part of Plus")
    }

    /// Your own movie lists are part of Plus
    public static var paywallTitleCustomMovieLists: LocalizedStringResource {
        r("paywall_title_custom_movie_lists", "Your own movie lists are part of Plus")
    }

    /// Archive now is part of Plus
    public static var paywallTitleArchiveNow: LocalizedStringResource {
        r("paywall_title_archive_now", "Archive now is part of Plus")
    }

    /// Adding events is part of Plus
    public static var paywallTitleEventFromElsewhere: LocalizedStringResource {
        r("paywall_title_event_elsewhere", "Adding events is part of Plus")
    }

    /// Logging money is part of Plus
    public static var paywallTitleExpenseFromElsewhere: LocalizedStringResource {
        r("paywall_title_expense_elsewhere", "Logging money is part of Plus")
    }

    /// Problems are part of Plus
    public static var paywallTitleIssues: LocalizedStringResource {
        r("paywall_title_issues", "Problems are part of Plus")
    }

    /// Messages are part of Plus
    public static var paywallTitleMessages: LocalizedStringResource {
        r("paywall_title_messages", "Messages are part of Plus")
    }

    /// Chat with the house: messages, group chats and polls
    public static var paywallBenefitMessages: LocalizedStringResource {
        r("paywall_benefit_messages", "Messages: chat with the house, group chats and polls")
    }

    /// Got bread
    public static var proPreviewMessageBread: LocalizedStringResource {
        r("pro_preview_message_bread", "Got bread 🥖")
    }

    /// Movie at 8?
    public static var proPreviewMessageMovie: LocalizedStringResource {
        r("pro_preview_message_movie", "Movie at 8 tonight?")
    }

    /// Sounds good
    public static var proPreviewMessageYes: LocalizedStringResource {
        r("pro_preview_message_yes", "Sounds good!")
    }

    /// More than one home is part of Plus
    public static var paywallTitleMultipleHomes: LocalizedStringResource {
        r("paywall_title_multiple_homes", "More than one home is part of Plus")
    }

    /// Mature titles are part of Plus
    public static var paywallTitleMatureContent: LocalizedStringResource {
        r("paywall_title_mature_content", "Mature titles are part of Plus")
    }

    /// Plus for the whole house
    public static var paywallTitleGeneral: LocalizedStringResource {
        r("paywall_title_general", "Plus for the whole house")
    }

    /// Everything you've already written stays yours and readable, whatever you choose.
    public static var paywallSubtitle: LocalizedStringResource {
        r("paywall_subtitle", "Everything you've already written stays yours and readable, whatever you choose.")
    }

    /// One subscription covers everyone in %@
    public static func paywallCoversHouse(_ a0: String) -> LocalizedStringResource {
        r("paywall_covers_house", "One subscription covers everyone in \(a0)")
    }

    /// %@'s Plus covers this house.
    public static func paywallCarriedBy(_ a0: String) -> LocalizedStringResource {
        r("paywall_carried_by", "\(a0)'s Plus covers this house.")
    }

    /// Your Plus covers this house.
    public static var paywallCarriedByYou: LocalizedStringResource {
        r("paywall_carried_by_you", "Your Plus covers this house.")
    }

    /// Calendar and events: parties, reminders, who's coming
    public static var paywallBenefitCalendar: LocalizedStringResource {
        r("paywall_benefit_calendar", "Calendar and events: parties, reminders, who's coming")
    }

    /// Money: shared expenses, bills and settling up
    public static var paywallBenefitMoney: LocalizedStringResource {
        r("paywall_benefit_money", "Money: shared expenses, bills and settling up")
    }

    /// Shopping by aisle, and clearing a whole aisle at once
    public static var paywallBenefitShopping: LocalizedStringResource {
        r("paywall_benefit_shopping", "Shopping by aisle, and clearing a whole aisle at once")
    }

    /// Your own movie lists, and Archive now for finished chores
    public static var paywallBenefitMore: LocalizedStringResource {
        r("paywall_benefit_more", "Your own movie lists, and Archive now for finished chores")
    }

    /// Best value
    public static var paywallBestValue: LocalizedStringResource {
        r("paywall_best_value", "Best value")
    }

    /// Yearly
    public static var paywallYearly: LocalizedStringResource {
        r("paywall_yearly", "Yearly")
    }

    /// Monthly
    public static var paywallMonthly: LocalizedStringResource {
        r("paywall_monthly", "Monthly")
    }

    /// %@/year
    public static func paywallPricePerYear(_ a0: String) -> LocalizedStringResource {
        r("paywall_price_per_year", "\(a0)/year")
    }

    /// %@/month
    public static func paywallPricePerMonth(_ a0: String) -> LocalizedStringResource {
        r("paywall_price_per_month", "\(a0)/month")
    }

    /// That's %@ a month
    public static func paywallThatIsPerMonth(_ a0: String) -> LocalizedStringResource {
        r("paywall_that_is_per_month", "That's \(a0) a month")
    }

    /// %@, then %@
    public static func paywallTrialThen(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("paywall_trial_then", "\(a0), then \(a1)")
    }

    /// %lld week free
    public static func paywallWeeksFree(_ a0: Int) -> LocalizedStringResource {
        r("paywall_weeks_free", "\(a0) week free")
    }

    /// %lld day free
    public static func paywallDaysFree(_ a0: Int) -> LocalizedStringResource {
        r("paywall_days_free", "\(a0) day free")
    }

    /// Try it free
    public static var paywallStartTrial: LocalizedStringResource {
        r("paywall_start_trial", "Try it free")
    }

    /// Subscribe
    public static var paywallSubscribe: LocalizedStringResource {
        r("paywall_subscribe", "Subscribe")
    }

    /// Billed yearly · renews automatically · about %@/month
    public static func paywallBilledYearlyNote(_ a0: String) -> LocalizedStringResource {
        r("paywall_billed_yearly_note", "Billed yearly · renews automatically · about \(a0)/month")
    }

    /// Billed yearly · renews automatically
    public static var paywallBilledYearlyPlain: LocalizedStringResource {
        r("paywall_billed_yearly_plain", "Billed yearly · renews automatically")
    }

    /// Billed monthly · renews automatically
    public static var paywallBilledMonthlyNote: LocalizedStringResource {
        r("paywall_billed_monthly_note", "Billed monthly · renews automatically")
    }

    /// Start %lld-day free trial
    public static func paywallStartTrialDays(_ a0: Int) -> LocalizedStringResource {
        r("paywall_start_trial_days", "Start \(a0)-day free trial")
    }

    /// Renews automatically. Cancel anytime in Settings.
    public static var paywallRenewsNote: LocalizedStringResource {
        r("paywall_renews_note", "Renews automatically. Cancel anytime in Settings.")
    }

    /// Payment is charged to your Apple Account when you confirm the purchase...
    public static var paywallDisclosureFull: LocalizedStringResource {
        r("paywall_disclosure_full", "Payment is charged to your Apple Account when you confirm the purchase. The subscription renews automatically unless you cancel it at least 24 hours before the end of the current period, and your account is charged for the renewal within 24 hours before the period ends. You can manage or cancel it any time in your Apple Account settings. Any unused part of a free trial is forfeited when you buy a subscription.")
    }

    /// Restore purchases
    public static var paywallRestore: LocalizedStringResource {
        r("paywall_restore", "Restore purchases")
    }

    /// Payment is charged to your Apple ID when you confirm. The subscription renews by itself...
    public static var paywallDisclosure: LocalizedStringResource {
        r("paywall_disclosure", "Payment is charged to your Apple ID when you confirm. The subscription renews by itself unless you cancel it at least 24 hours before the period ends, and you can manage or cancel it any time in your Apple ID settings. A free trial turns into a paid subscription when it ends.")
    }

    /// Plans aren't available right now
    public static var paywallUnavailableTitle: LocalizedStringResource {
        r("paywall_unavailable_title", "Plans aren't available right now")
    }

    /// We couldn't load them. Check your connection and try again.
    public static var paywallUnavailableMessage: LocalizedStringResource {
        r("paywall_unavailable_message", "We couldn't load them. Check your connection and try again.")
    }

    // MARK: - Plus preview samples

    // Short, generic sample rows drawn inside the paywall's feature preview.

    /// Dishes
    public static var proPreviewDishes: LocalizedStringResource {
        r("pro_preview_dishes", "Dishes")
    }

    /// Take out the bins
    public static var proPreviewBins: LocalizedStringResource {
        r("pro_preview_bins", "Take out the bins")
    }

    /// Archived
    public static var proPreviewArchived: LocalizedStringResource {
        r("pro_preview_archived", "Archived")
    }

    /// Groceries
    public static var proPreviewGroceries: LocalizedStringResource {
        r("pro_preview_groceries", "Groceries")
    }

    /// Electricity
    public static var proPreviewElectricity: LocalizedStringResource {
        r("pro_preview_electricity", "Electricity")
    }

    /// Paid by you
    public static var proPreviewPaidByYou: LocalizedStringResource {
        r("pro_preview_paid_by_you", "Paid by you")
    }

    /// Paid by a housemate
    public static var proPreviewPaidByHousemate: LocalizedStringResource {
        r("pro_preview_paid_by_housemate", "Paid by a housemate")
    }

    /// $34.00
    public static var proPreviewAmountGroceries: LocalizedStringResource {
        r("pro_preview_amount_groceries", "$34.00")
    }

    /// $61.50
    public static var proPreviewAmountBill: LocalizedStringResource {
        r("pro_preview_amount_bill", "$61.50")
    }

    /// Dinner party
    public static var proPreviewDinnerParty: LocalizedStringResource {
        r("pro_preview_dinner_party", "Dinner party")
    }

    /// Plumber visit
    public static var proPreviewPlumber: LocalizedStringResource {
        r("pro_preview_plumber", "Plumber visit")
    }

    /// Sat · 19:00
    public static var proPreviewSaturday: LocalizedStringResource {
        r("pro_preview_saturday", "Sat · 19:00")
    }

    /// Mon · 10:00
    public static var proPreviewMonday: LocalizedStringResource {
        r("pro_preview_monday", "Mon · 10:00")
    }

    /// Kitchen tap is dripping
    public static var proPreviewTap: LocalizedStringResource {
        r("pro_preview_tap", "Kitchen tap is dripping")
    }

    /// Hallway light is out
    public static var proPreviewBulb: LocalizedStringResource {
        r("pro_preview_bulb", "Hallway light is out")
    }

    /// Urgent
    public static var proPreviewUrgent: LocalizedStringResource {
        r("pro_preview_urgent", "Urgent")
    }

    /// Open
    public static var proPreviewOpen: LocalizedStringResource {
        r("pro_preview_open", "Open")
    }

    /// Fruit & veg
    public static var proPreviewFruitVeg: LocalizedStringResource {
        r("pro_preview_fruit_veg", "Fruit & veg")
    }

    /// Bakery
    public static var proPreviewBakery: LocalizedStringResource {
        r("pro_preview_bakery", "Bakery")
    }

    /// Apples
    public static var proPreviewApples: LocalizedStringResource {
        r("pro_preview_apples", "Apples")
    }

    /// Spinach
    public static var proPreviewSpinach: LocalizedStringResource {
        r("pro_preview_spinach", "Spinach")
    }

    /// Bread
    public static var proPreviewBread: LocalizedStringResource {
        r("pro_preview_bread", "Bread")
    }

    /// Friday night
    public static var proPreviewListFriday: LocalizedStringResource {
        r("pro_preview_list_friday", "Friday night")
    }

    /// Must watch
    public static var proPreviewListMust: LocalizedStringResource {
        r("pro_preview_list_must", "Must watch")
    }

    /// Our flat
    public static var proPreviewHomeFlat: LocalizedStringResource {
        r("pro_preview_home_flat", "Our flat")
    }

    /// Weekend cabin
    public static var proPreviewHomeCabin: LocalizedStringResource {
        r("pro_preview_home_cabin", "Weekend cabin")
    }

    /// Plus can't be bought just yet. Try again in a little while.
    public static var paywallNoPlansMessage: LocalizedStringResource {
        r("paywall_no_plans_message", "Plus can't be bought just yet. Try again in a little while.")
    }

    /// Your purchase is waiting for approval. Plus turns on as soon as it's approved.
    public static var paywallPending: LocalizedStringResource {
        r("paywall_pending", "Your purchase is waiting for approval. Plus turns on as soon as it's approved.")
    }

    /// Your payment went through, but Plus is taking a moment to show up. It turns on by itsel...
    public static var paywallNotYetCredited: LocalizedStringResource {
        r("paywall_not_yet_credited", "Your payment went through, but Plus is taking a moment to show up. We check again each time you come back to the app, or you can tap Restore purchases.")
    }

    /// There's no Plus subscription on this Apple ID.
    public static var paywallNothingToRestore: LocalizedStringResource {
        r("paywall_nothing_to_restore", "There's no Plus subscription on this Apple ID.")
    }

    /// You're all set
    public static var paywallSuccessTitle: LocalizedStringResource {
        r("paywall_success_title", "You're all set")
    }

    /// Plus is on for the whole house.
    public static var paywallSuccessMessage: LocalizedStringResource {
        r("paywall_success_message", "Plus is on for the whole house.")
    }

    /// Close
    public static var paywallClose: LocalizedStringResource {
        r("paywall_close", "Close")
    }

    /// Needs NestZone Plus. Opens the plans.
    public static var proLockedHint: LocalizedStringResource {
        r("pro_locked_hint", "Needs NestZone Plus. Opens the plans.")
    }

    /// See Plus
    public static var proLockedUpgrade: LocalizedStringResource {
        r("pro_locked_upgrade", "See Plus")
    }

    /// Nothing is lost. Plus turns it on for everyone in the house.
    public static var proLockedSubtitle: LocalizedStringResource {
        r("pro_locked_subtitle", "Nothing is lost. Plus turns it on for everyone in the house.")
    }

    /// Read-only. Adding more needs Plus.
    public static var proReadOnlyBanner: LocalizedStringResource {
        r("pro_read_only_banner", "Read-only. Adding more needs Plus.")
    }

    /// Upgrade
    public static var proReadOnlyUpgrade: LocalizedStringResource {
        r("pro_read_only_upgrade", "Upgrade")
    }

    /// Plus
    public static var proTeaserValue: LocalizedStringResource {
        r("pro_teaser_value", "Plus")
    }

    /// Subscription
    public static var plusSettingsTitle: LocalizedStringResource {
        r("plus_settings_title", "Subscription")
    }

    /// On
    public static var plusStatusOn: LocalizedStringResource {
        r("plus_status_on", "On")
    }

    /// Not on
    public static var plusStatusOff: LocalizedStringResource {
        r("plus_status_off", "Not on")
    }

    /// Renews %@
    public static func plusRenews(_ a0: String) -> LocalizedStringResource {
        r("plus_renews", "Renews \(a0)")
    }

    /// Ends %@
    public static func plusEnds(_ a0: String) -> LocalizedStringResource {
        r("plus_ends", "Ends \(a0)")
    }

    /// No end date
    public static var plusNoEnd: LocalizedStringResource {
        r("plus_no_end", "No end date")
    }

    /// Manage subscription
    public static var plusManage: LocalizedStringResource {
        r("plus_manage", "Manage subscription")
    }

    /// See plans
    public static var plusSeePlans: LocalizedStringResource {
        r("plus_see_plans", "See plans")
    }

    /// Plus is back on
    public static var plusRestoredOn: LocalizedStringResource {
        r("plus_restored_on", "Plus is back on")
    }

    /// Everything in Plus
    public static var plusDetailsTitle: LocalizedStringResource {
        r("plus_details_title", "Everything in Plus")
    }

    /// Plus is one subscription for the whole house. Here is everything it adds.
    public static var plusDetailsSubtitle: LocalizedStringResource {
        r("plus_details_subtitle", "Plus is one subscription for the whole house. Here is everything it adds.")
    }

    /// The quiet line at the foot of a mostly-free screen with Plus extras
    public static var plusKeyAll: LocalizedStringResource {
        r("plus_key_all", "The whole screen is Plus")
    }

    public static var plusKeySome: LocalizedStringResource {
        r("plus_key_some", "Free, with a few Plus extras")
    }

    public static var plusKeyLocked: LocalizedStringResource {
        r("plus_key_locked", "Opens when your house has Plus")
    }

    public static func plusWholeSubtitle(_ screen: String) -> LocalizedStringResource {
        r("plus_whole_subtitle", "\(screen) comes with Plus, for everyone in the house.")
    }

    public static var plusFootnote: LocalizedStringResource {
        r("plus_footnote", "Includes Plus extras")
    }

    /// VoiceOver hint on that line
    public static var plusFootnoteHint: LocalizedStringResource {
        r("plus_footnote_hint", "Shows what Plus adds on this screen.")
    }

    /// Heading of one screen's Plus extras: "Plus in Calendar"
    public static func plusExtrasTitle(_ a0: String) -> LocalizedStringResource {
        r("plus_extras_title", "Plus in \(a0)")
    }

    /// Under it: the screen is free, these are the extras
    public static func plusExtrasSubtitle(_ a0: String) -> LocalizedStringResource {
        r("plus_extras_subtitle", "\(a0) is free for the whole house. These are the extras Plus adds to it.")
    }

    /// See everything in Plus
    public static var plusSeeEverything: LocalizedStringResource {
        r("plus_see_everything", "See everything in Plus")
    }

    /// Plan together
    public static var plusGroupPlan: LocalizedStringResource {
        r("plus_group_plan", "Plan together")
    }

    /// Money
    public static var plusGroupMoney: LocalizedStringResource {
        r("plus_group_money", "Money")
    }

    /// Around the house
    public static var plusGroupHouse: LocalizedStringResource {
        r("plus_group_house", "Around the house")
    }

    /// Movies
    public static var plusGroupMovies: LocalizedStringResource {
        r("plus_group_movies", "Movies")
    }

    /// More than one home
    public static var plusGroupHomes: LocalizedStringResource {
        r("plus_group_homes", "More than one home")
    }

    /// Shared calendar
    public static var plusFeatureCalendarTitle: LocalizedStringResource {
        r("plus_feature_calendar_title", "Shared calendar")
    }

    /// One calendar for the house. Invite housemates, see who's coming and get a reminder before it starts.
    public static var plusFeatureCalendarText: LocalizedStringResource {
        r("plus_feature_calendar_text", "One calendar for the house. Invite housemates, see who's coming and get a reminder before it starts.")
    }

    /// Add events from anywhere
    public static var plusFeatureEventTitle: LocalizedStringResource {
        r("plus_feature_event_title", "Add events from anywhere")
    }

    /// Turn a dinner into an occasion, or file an event from the + button, without opening the Calendar.
    public static var plusFeatureEventText: LocalizedStringResource {
        r("plus_feature_event_text", "Turn a dinner into an occasion, or file an event from the + button, without opening the Calendar.")
    }

    /// Plan the whole party
    public static var plusFeatureCalendarPlanTitle: LocalizedStringResource {
        r("plus_feature_calendar_plan_title", "Plan the whole party")
    }

    /// Put a budget, a menu and a shopping list on an event, and turn tonight's dinner into a dinner party.
    public static var plusFeatureCalendarPlanText: LocalizedStringResource {
        r("plus_feature_calendar_plan_text", "Put a budget, a menu and a shopping list on an event, and turn tonight's dinner into a dinner party.")
    }

    /// Shared money
    public static var plusFeatureMoneyTitle: LocalizedStringResource {
        r("plus_feature_money_title", "Shared money")
    }

    /// Log shared expenses, see who owes whom, settle up, and keep track of bills and budgets.
    public static var plusFeatureMoneyText: LocalizedStringResource {
        r("plus_feature_money_text", "Log shared expenses, see who owes whom, settle up, and keep track of bills and budgets.")
    }

    /// Log money from anywhere
    public static var plusFeatureExpenseTitle: LocalizedStringResource {
        r("plus_feature_expense_title", "Log money from anywhere")
    }

    /// Add an expense from the + button or from a problem's cost, not only from Money.
    public static var plusFeatureExpenseText: LocalizedStringResource {
        r("plus_feature_expense_text", "Add an expense from the + button or from a problem's cost, not only from Money.")
    }

    /// House problems
    public static var plusFeatureIssuesTitle: LocalizedStringResource {
        r("plus_feature_issues_title", "House problems")
    }

    /// Keep track of what's broken. Add photos, costs and parts, hand it to someone and book a visit.
    public static var plusFeatureIssuesText: LocalizedStringResource {
        r("plus_feature_issues_text", "Keep track of what's broken. Add photos, costs and parts, hand it to someone and book a visit.")
    }

    /// House chat
    public static var plusFeatureMessagesTitle: LocalizedStringResource {
        r("plus_feature_messages_title", "House chat")
    }

    /// Talk with the whole house or in smaller groups, and put a question to a vote with a poll.
    public static var plusFeatureMessagesText: LocalizedStringResource {
        r("plus_feature_messages_text", "Talk with the whole house or in smaller groups, and put a question to a vote with a poll.")
    }

    /// Shopping by aisle
    public static var plusFeatureShoppingTitle: LocalizedStringResource {
        r("plus_feature_shopping_title", "Shopping by aisle")
    }

    /// Group the shopping list by aisle, and clear a whole aisle at once.
    public static var plusFeatureShoppingText: LocalizedStringResource {
        r("plus_feature_shopping_text", "Group the shopping list by aisle, and clear a whole aisle at once.")
    }

    /// Archive now
    public static var plusFeatureArchiveTitle: LocalizedStringResource {
        r("plus_feature_archive_title", "Archive now")
    }

    /// Put finished chores away yourself, instead of waiting for them to move to the Archive on their own.
    public static var plusFeatureArchiveText: LocalizedStringResource {
        r("plus_feature_archive_text", "Put finished chores away yourself, instead of waiting for them to move to the Archive on their own.")
    }

    /// Your own movie lists
    public static var plusFeatureListsTitle: LocalizedStringResource {
        r("plus_feature_lists_title", "Your own movie lists")
    }

    /// Make lists beyond Watchlist and Watched, like Friday night picks.
    public static var plusFeatureListsText: LocalizedStringResource {
        r("plus_feature_lists_text", "Make lists beyond Watchlist and Watched, like Friday night picks.")
    }

    /// Mature titles
    public static var plusFeatureMatureTitle: LocalizedStringResource {
        r("plus_feature_mature_title", "Mature titles")
    }

    /// Include mature titles when you browse and search for movies, and in the movie game.
    public static var plusFeatureMatureText: LocalizedStringResource {
        r("plus_feature_mature_text", "Include mature titles when you browse and search for movies, and in the movie game.")
    }

    /// More than one home
    public static var plusFeatureHomesTitle: LocalizedStringResource {
        r("plus_feature_homes_title", "More than one home")
    }

    /// Create or join a second home. One subscription covers up to two homes.
    public static var plusFeatureHomesText: LocalizedStringResource {
        r("plus_feature_homes_text", "Create or join a second home. One subscription covers up to two homes.")
    }

    /// Yours
    public static var plusYours: LocalizedStringResource {
        r("plus_yours", "Yours")
    }

    /// From %@
    public static func plusFrom(_ a0: String) -> LocalizedStringResource {
        r("plus_from", "From \(a0)")
    }

    /// Covers %@
    public static func plusCoversNames(_ a0: String) -> LocalizedStringResource {
        r("plus_covers_names", "Covers \(a0)")
    }

    /// Covers %lld of %lld homes
    public static func plusCoversCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("plus_covers_count", "Covers \(a0) of \(a1) homes")
    }

    /// Covers this house
    public static var plusCoversThisHouse: LocalizedStringResource {
        r("plus_covers_this_house", "Covers this house")
    }

    /// Your Plus covers %lld of %lld homes: %@
    public static func plusCoverage(_ a0: Int, _ a1: Int, _ a2: String) -> LocalizedStringResource {
        r("plus_coverage", "Your Plus covers \(a0) of \(a1) homes: \(a2)")
    }

    /// Your Plus covers %lld of %lld homes.
    public static func plusCoverageCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("plus_coverage_count", "Your Plus covers \(a0) of \(a1) homes.")
    }

    /// you
    public static var plusCarrierYou: LocalizedStringResource {
        r("plus_carrier_you", "you")
    }

    /// Plus from %@
    public static func paywallPlusFrom(_ a0: String) -> LocalizedStringResource {
        r("paywall_plus_from", "Plus from \(a0)")
    }

    /// Plus from you and %@ (the others who carry it)
    public static func paywallPlusFromYouAnd(_ a0: String) -> LocalizedStringResource {
        r("paywall_plus_from_you_and", "Plus from you and \(a0)")
    }

    /// From you and %@ (the others who carry it)
    public static func plusFromYouAnd(_ a0: String) -> LocalizedStringResource {
        r("plus_from_you_and", "From you and \(a0)")
    }

    /// Add your Plus to %@
    public static func plusCoverAddTitle(_ a0: String) -> LocalizedStringResource {
        r("plus_cover_add_title", "Add your Plus to \(a0)")
    }

    /// You already have Plus. It covers %lld of %lld homes, so there's room for this one.
    public static func plusCoverAddMessage(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("plus_cover_add_message", "You already have Plus. It covers \(a0) of \(a1) homes, so there's room for this one.")
    }

    /// Add Plus to this house
    public static var plusCoverAddButton: LocalizedStringResource {
        r("plus_cover_add_button", "Add Plus to this house")
    }

    /// Move Plus here
    public static var plusCoverMoveTitle: LocalizedStringResource {
        r("plus_cover_move_title", "Move Plus here")
    }

    /// Your Plus already covers as many homes as it can. Pick one to take it off, and %@ gets it instead.
    public static func plusCoverMoveMessage(_ a0: String) -> LocalizedStringResource {
        r("plus_cover_move_message", "Your Plus already covers as many homes as it can. Pick one to take it off, and \(a0) gets it instead.")
    }

    /// Move Plus
    public static var plusCoverMoveButton: LocalizedStringResource {
        r("plus_cover_move_button", "Move Plus")
    }

    /// Stays on Plus through %@
    public static func plusCoverStays(_ a0: String) -> LocalizedStringResource {
        r("plus_cover_stays", "Stays on Plus through \(a0)")
    }

    /// Loses Plus
    public static var plusCoverLoses: LocalizedStringResource {
        r("plus_cover_loses", "Loses Plus")
    }

    /// %lld of %lld moves left in 30 days
    public static func plusCoverMovesLeft(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("plus_cover_moves_left", "\(a0) of \(a1) moves left in 30 days")
    }

    /// You can move Plus again on %@.
    public static func plusCoverLimit(_ a0: String) -> LocalizedStringResource {
        r("plus_cover_limit", "You can move Plus again on \(a0).")
    }

    /// Plus wasn't moved. Please try again.
    public static var plusCoverRetry: LocalizedStringResource {
        r("plus_cover_retry", "Plus wasn't moved. Please try again.")
    }

    /// Or ask a housemate to get Plus for this house.
    public static var plusCoverHousemate: LocalizedStringResource {
        r("plus_cover_housemate", "Or ask a housemate to get Plus for this house.")
    }

    /// Plus is on
    public static var plusCoverDoneTitle: LocalizedStringResource {
        r("plus_cover_done_title", "Plus is on")
    }

    /// %@ is on Plus now.
    public static func plusCoverDoneMessage(_ a0: String) -> LocalizedStringResource {
        r("plus_cover_done_message", "\(a0) is on Plus now.")
    }

    /// Your other home
    public static var plusCoverUnnamedHome: LocalizedStringResource {
        r("plus_cover_unnamed_home", "Your other home")
    }

    /// Cover another home
    public static var plusCoverChange: LocalizedStringResource {
        r("plus_cover_change", "Cover another home")
    }

    /// What stays free
    public static var plusFreeTitle: LocalizedStringResource {
        r("plus_free_title", "What stays free")
    }

    /// Everything you've already written stays yours and readable, even without Plus.
    public static var plusFreeReadable: LocalizedStringResource {
        r("plus_free_readable", "Everything you've already written stays yours and readable, even without Plus.")
    }

    /// Tasks and chores
    public static var plusFreeTasks: LocalizedStringResource {
        r("plus_free_tasks", "Tasks and chores")
    }

    /// Notes
    public static var plusFreeNotes: LocalizedStringResource {
        r("plus_free_notes", "Notes")
    }

    /// The shared calendar, and sharing your own
    public static var plusFreeCalendar: LocalizedStringResource {
        r("plus_free_calendar", "The shared calendar, and sharing your own")
    }

    /// Recipes and Meals
    public static var plusFreeRecipes: LocalizedStringResource {
        r("plus_free_recipes", "Recipes and Meals")
    }

    /// Movie Watchlist and Watched, and the movie game
    public static var plusFreeMovies: LocalizedStringResource {
        r("plus_free_movies", "Movie Watchlist and Watched, and the movie game")
    }

    /// Nestie, your house's plant or pet
    public static var plusFreeNestie: LocalizedStringResource {
        r("plus_free_nestie", "Nestie, your house's plant or pet")
    }

    /// One subscription covers everyone in the house.
    public static var plusFooter: LocalizedStringResource {
        r("plus_footer", "One subscription covers everyone in the house.")
    }

    /// An Apple subscription keeps billing until you cancel it in your Apple ID settings.
    public static var settingsDeleteAccountSubscriptionNote: LocalizedStringResource {
        r("settings_delete_account_subscription_note", "An Apple subscription keeps billing until you cancel it in your Apple ID settings.")
    }

    // MARK: - Chat, reporting, blocking and moderation

    /// That reaction isn't available.
    public static var refusalInvalidReaction: LocalizedStringResource {
        r("refusal_invalid_reaction", "That reaction isn't available.")
    }

    /// You can only reply to a message in the same chat.
    public static var refusalReplyElsewhere: LocalizedStringResource {
        r("refusal_reply_elsewhere", "You can only reply to a message in the same chat.")
    }

    /// That's gone. It may have been deleted.
    public static var refusalNotFound: LocalizedStringResource {
        r("refusal_not_found", "That's gone. It may have been deleted.")
    }

    /// You can't message this person
    public static var refusalBlocked: LocalizedStringResource {
        r("refusal_blocked", "You can't message this person")
    }

    /// Your chat is paused by a moderator. You can still read.
    public static var refusalChatSuspended: LocalizedStringResource {
        r("refusal_chat_suspended", "Your chat is paused by a moderator. You can still read.")
    }

    /// You've blocked as many people as you can. Unblock someone first.
    public static var refusalBlockLimit: LocalizedStringResource {
        r("refusal_block_limit", "You've blocked as many people as you can. Unblock someone first.")
    }

    /// You can't do that.
    public static var refusalForbidden: LocalizedStringResource {
        r("refusal_forbidden", "You can't do that.")
    }

    /// They're the only person left in that house, so they can't be removed.
    public static var refusalLastMember: LocalizedStringResource {
        r("refusal_last_member", "They're the only person left in that house, so they can't be removed.")
    }

    /// That isn't possible here.
    public static var refusalInvalid: LocalizedStringResource {
        r("refusal_invalid", "That isn't possible here.")
    }

    /// Report
    public static var reportTitle: LocalizedStringResource {
        r("report_title", "Report")
    }

    /// Send
    public static var reportSend: LocalizedStringResource {
        r("report_send", "Send")
    }

    /// You're reporting
    public static var reportSubjectHeader: LocalizedStringResource {
        r("report_subject_header", "You're reporting")
    }

    /// What's wrong?
    public static var reportReasonHeader: LocalizedStringResource {
        r("report_reason_header", "What's wrong?")
    }

    /// Abuse
    public static var reportReasonAbuse: LocalizedStringResource {
        r("report_reason_abuse", "Abuse")
    }

    /// Harassment
    public static var reportReasonHarassment: LocalizedStringResource {
        r("report_reason_harassment", "Harassment")
    }

    /// Sexual content
    public static var reportReasonSexual: LocalizedStringResource {
        r("report_reason_sexual", "Sexual content")
    }

    /// Spam
    public static var reportReasonSpam: LocalizedStringResource {
        r("report_reason_spam", "Spam")
    }

    /// Other
    public static var reportReasonOther: LocalizedStringResource {
        r("report_reason_other", "Other")
    }

    /// Anything else? (optional)
    public static var reportNoteHeader: LocalizedStringResource {
        r("report_note_header", "Anything else? (optional)")
    }

    /// Add a note
    public static var reportNotePlaceholder: LocalizedStringResource {
        r("report_note_placeholder", "Add a note")
    }

    /// A moderator will look at this within 24 hours. It's hidden for you right away.
    public static var reportFooter: LocalizedStringResource {
        r("report_footer", "A moderator will look at this within 24 hours. It's hidden for you right away.")
    }

    /// Thanks. A moderator will look within 24 hours.
    public static var reportThanks: LocalizedStringResource {
        r("report_thanks", "Thanks. A moderator will look within 24 hours.")
    }

    /// You've reported a lot today; it's hidden for you.
    public static var reportLimited: LocalizedStringResource {
        r("report_limited", "You've reported a lot today; it's hidden for you.")
    }

    /// Report photo
    public static var reportPhoto: LocalizedStringResource {
        r("report_photo", "Report photo")
    }

    /// Photo
    public static var messagesPhoto: LocalizedStringResource {
        r("messages_photo", "Photo")
    }

    /// Reply
    public static var messagesReply: LocalizedStringResource {
        r("messages_reply", "Reply")
    }

    /// Copy
    public static var messagesCopy: LocalizedStringResource {
        r("messages_copy", "Copy")
    }

    /// Pin
    public static var messagesPin: LocalizedStringResource {
        r("messages_pin", "Pin")
    }

    /// Unpin
    public static var messagesUnpin: LocalizedStringResource {
        r("messages_unpin", "Unpin")
    }

    /// Report
    public static var messagesReport: LocalizedStringResource {
        r("messages_report", "Report")
    }

    /// %@ %lld
    public static func reactionChip(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("reaction_chip", "\(a0) \(a1)")
    }

    /// %@ %lld, you reacted
    public static func reactionChipMine(_ a0: String, _ a1: Int) -> LocalizedStringResource {
        r("reaction_chip_mine", "\(a0) \(a1), you reacted")
    }

    /// React with %@
    public static func reactionPickerAdd(_ a0: String) -> LocalizedStringResource {
        r("reaction_picker_add", "React with \(a0)")
    }

    /// Remove your %@ reaction
    public static func reactionPickerMine(_ a0: String) -> LocalizedStringResource {
        r("reaction_picker_mine", "Remove your \(a0) reaction")
    }

    /// Reply to %@: %@
    public static func replyQuoteAccessibility(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("reply_quote_accessibility", "Reply to \(a0): \(a1)")
    }

    /// Replying to %@
    public static func chatReplyingTo(_ a0: String) -> LocalizedStringResource {
        r("chat_replying_to", "Replying to \(a0)")
    }

    /// Pinned message from %@: %@
    public static func pinnedBarAccessibility(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("pinned_bar_accessibility", "Pinned message from \(a0): \(a1)")
    }

    /// Unpin message
    public static var pinnedBarUnpin: LocalizedStringResource {
        r("pinned_bar_unpin", "Unpin message")
    }

    /// Search in chat
    public static var chatSearch: LocalizedStringResource {
        r("chat_search", "Search in chat")
    }

    /// Search messages
    public static var chatSearchPlaceholder: LocalizedStringResource {
        r("chat_search_placeholder", "Search messages")
    }

    /// Close search
    public static var chatSearchClose: LocalizedStringResource {
        r("chat_search_close", "Close search")
    }

    /// Nothing here matches. Only the latest messages are searched.
    public static var chatSearchNoResults: LocalizedStringResource {
        r("chat_search_no_results", "Nothing here matches. Only the latest messages are searched.")
    }

    /// Mention %@
    public static func chatMentionAccessibility(_ a0: String) -> LocalizedStringResource {
        r("chat_mention_accessibility", "Mention \(a0)")
    }

    /// Block
    public static var chatBlock: LocalizedStringResource {
        r("chat_block", "Block")
    }

    /// Unblock
    public static var chatUnblock: LocalizedStringResource {
        r("chat_unblock", "Unblock")
    }

    /// Block %@?
    public static func chatBlockTitle(_ a0: String) -> LocalizedStringResource {
        r("chat_block_title", "Block \(a0)?")
    }

    /// You won't see their messages or hear from them, and you can't message each other. You can undo this in Settings.
    public static var chatBlockMessage: LocalizedStringResource {
        r("chat_block_message", "You won't see their messages or hear from them, and you can't message each other. You can undo this in Settings.")
    }

    /// Block
    public static var chatBlockConfirm: LocalizedStringResource {
        r("chat_block_confirm", "Block")
    }

    /// You blocked %@
    public static func chatBlockedBanner(_ a0: String) -> LocalizedStringResource {
        r("chat_blocked_banner", "You blocked \(a0)")
    }

    /// Privacy and safety
    public static var settingsPrivacyTitle: LocalizedStringResource {
        r("settings_privacy_title", "Privacy and safety")
    }

    /// Blocked people
    public static var settingsBlockedPeople: LocalizedStringResource {
        r("settings_blocked_people", "Blocked people")
    }

    /// People you block can't message you, and you won't see what they write.
    public static var settingsBlockedPeopleHelp: LocalizedStringResource {
        r("settings_blocked_people_help", "People you block can't message you, and you won't see what they write.")
    }

    /// Blocked people
    public static var blockedPeopleTitle: LocalizedStringResource {
        r("blocked_people_title", "Blocked people")
    }

    /// Nobody blocked
    public static var blockedPeopleEmptyTitle: LocalizedStringResource {
        r("blocked_people_empty_title", "Nobody blocked")
    }

    /// People you block from a chat or from Settings show up here.
    public static var blockedPeopleEmptyMessage: LocalizedStringResource {
        r("blocked_people_empty_message", "People you block from a chat or from Settings show up here.")
    }

    /// Unblocking lets you message each other again.
    public static var blockedPeopleFooter: LocalizedStringResource {
        r("blocked_people_footer", "Unblocking lets you message each other again.")
    }

    /// Unblock %@
    public static func blockedPeopleUnblockAccessibility(_ a0: String) -> LocalizedStringResource {
        r("blocked_people_unblock_accessibility", "Unblock \(a0)")
    }

    /// Reports
    public static var moderationOpen: LocalizedStringResource {
        r("moderation_open", "Reports")
    }

    /// Reports
    public static var moderationTitle: LocalizedStringResource {
        r("moderation_title", "Reports")
    }

    /// All clear
    public static var moderationQueueEmptyTitle: LocalizedStringResource {
        r("moderation_queue_empty_title", "All clear")
    }

    /// No reports are waiting.
    public static var moderationQueueEmptyMessage: LocalizedStringResource {
        r("moderation_queue_empty_message", "No reports are waiting.")
    }

    /// Message
    public static var moderationKindMessage: LocalizedStringResource {
        r("moderation_kind_message", "Message")
    }

    /// Problem photo
    public static var moderationKindPhoto: LocalizedStringResource {
        r("moderation_kind_photo", "Problem photo")
    }

    /// Profile photo
    public static var moderationKindFace: LocalizedStringResource {
        r("moderation_kind_face", "Profile photo")
    }

    /// %@ → %@
    public static func moderationRowWho(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("moderation_row_who", "\(a0) → \(a1)")
    }

    /// Waiting more than 12 hours
    public static var moderationOverdue: LocalizedStringResource {
        r("moderation_overdue", "Waiting more than 12 hours")
    }

    /// Note from the reporter
    public static var moderationNoteHeader: LocalizedStringResource {
        r("moderation_note_header", "Note from the reporter")
    }

    /// The reported photo
    public static var moderationPhotoAccessibility: LocalizedStringResource {
        r("moderation_photo_accessibility", "The reported photo")
    }

    /// On the problem “%@”
    public static func moderationOnProblem(_ a0: String) -> LocalizedStringResource {
        r("moderation_on_problem", "On the problem “\(a0)”")
    }

    /// This has already been deleted.
    public static var moderationAlreadyGone: LocalizedStringResource {
        r("moderation_already_gone", "This has already been deleted.")
    }

    /// They're not in the house any more.
    public static var moderationNotInHome: LocalizedStringResource {
        r("moderation_not_in_home", "They're not in the house any more.")
    }

    /// Their chat is paused.
    public static var moderationChatPaused: LocalizedStringResource {
        r("moderation_chat_paused", "Their chat is paused.")
    }

    /// Dismiss
    public static var moderationDismiss: LocalizedStringResource {
        r("moderation_dismiss", "Dismiss")
    }

    /// Delete content
    public static var moderationDelete: LocalizedStringResource {
        r("moderation_delete", "Delete content")
    }

    /// Delete this?
    public static var moderationDeleteTitle: LocalizedStringResource {
        r("moderation_delete_title", "Delete this?")
    }

    /// It's removed for everyone and can't be brought back. Every open report about it is closed.
    public static var moderationDeleteMessage: LocalizedStringResource {
        r("moderation_delete_message", "It's removed for everyone and can't be brought back. Every open report about it is closed.")
    }

    /// Remove from home
    public static var moderationRemove: LocalizedStringResource {
        r("moderation_remove", "Remove from home")
    }

    /// Remove from home?
    public static var moderationRemoveTitle: LocalizedStringResource {
        r("moderation_remove_title", "Remove from home?")
    }

    /// %@ is removed from %@ and the invite code changes. The house is told someone was removed.
    public static func moderationRemoveMessage(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("moderation_remove_message", "\(a0) is removed from \(a1) and the invite code changes. The house is told someone was removed.")
    }

    /// Suspend chat
    public static var moderationSuspend: LocalizedStringResource {
        r("moderation_suspend", "Suspend chat")
    }

    /// Pause their chat?
    public static var moderationSuspendTitle: LocalizedStringResource {
        r("moderation_suspend_title", "Pause their chat?")
    }

    /// They can still read, but can't send messages in any house until you unsuspend them.
    public static var moderationSuspendMessage: LocalizedStringResource {
        r("moderation_suspend_message", "They can still read, but can't send messages in any house until you unsuspend them.")
    }

    /// Unsuspend chat
    public static var moderationUnsuspend: LocalizedStringResource {
        r("moderation_unsuspend", "Unsuspend chat")
    }

    /// Let them write again?
    public static var moderationUnsuspendTitle: LocalizedStringResource {
        r("moderation_unsuspend_title", "Let them write again?")
    }

    /// Their chat works again right away.
    public static var moderationUnsuspendMessage: LocalizedStringResource {
        r("moderation_unsuspend_message", "Their chat works again right away.")
    }

    /// Handled by %@
    public static func moderationResolvedBy(_ a0: String) -> LocalizedStringResource {
        r("moderation_resolved_by", "Handled by \(a0)")
    }

    /// %lld results
    public static func chatSearchResults(_ a0: Int) -> LocalizedStringResource {
        r("chat_search_results", "\(a0) results")
    }

    // MARK: - Chat menu additions

    /// That message is older than what's loaded.
    public static var chatMessageNotLoaded: LocalizedStringResource {
        r("chat_message_not_loaded", "That message is older than what's loaded.")
    }

    /// Go to quoted message
    public static var chatGoToQuoted: LocalizedStringResource {
        r("chat_go_to_quoted", "Go to quoted message")
    }

    /// Block %@
    public static func messagesBlockSender(_ a0: String) -> LocalizedStringResource {
        r("messages_block_sender", "Block \(a0)")
    }
}

// MARK: - Calendar: people, copies and the person's own calendars

extension L10n {
    /// Everyone
    public static var calendarFilterEveryone: LocalizedStringResource {
        r("calendar_filter_everyone", "Everyone")
    }

    /// Me
    public static var calendarFilterMe: LocalizedStringResource {
        r("calendar_filter_me", "Me")
    }

    /// On
    public static var calendarRowOn: LocalizedStringResource {
        r("calendar_row_on", "On")
    }

    /// Sharing
    public static var calendarRowSharing: LocalizedStringResource {
        r("calendar_row_sharing", "Sharing")
    }

    /// Off
    public static var calendarCopyOff: LocalizedStringResource {
        r("calendar_copy_off", "Off")
    }

    /// Only the ones I add
    public static var calendarCopyOnlyMine: LocalizedStringResource {
        r("calendar_copy_only_mine", "Only the ones I add")
    }

    /// Everything I'm in
    public static var calendarCopyInvolvingMe: LocalizedStringResource {
        r("calendar_copy_involving_me", "Everything I'm in")
    }

    /// Everything in the house
    public static var calendarCopyEverything: LocalizedStringResource {
        r("calendar_copy_everything", "Everything in the house")
    }

    /// Edit this in NestZone.
    public static var calendarCopyNotesLine: LocalizedStringResource {
        r("calendar_copy_notes_line", "Edit this in NestZone.")
    }

    /// Use your calendars
    public static var calendarAccessTitle: LocalizedStringResource {
        r("calendar_access_title", "Use your calendars")
    }

    /// NestZone can put house events in the calendars you choose, and show your housemates the calendars you pick to share. Copies stay on your phone. Only calendars you share are sent, and with Busy only that is nothing but the times.
    public static var calendarAccessBody: LocalizedStringResource {
        r("calendar_access_body", "NestZone can put house events in the calendars you choose, and show your housemates the calendars you pick to share. Copies stay on your phone. Only calendars you share are sent, and with Busy only that is nothing but the times.")
    }

    /// Continue
    public static var calendarAccessContinue: LocalizedStringResource {
        r("calendar_access_continue", "Continue")
    }

    /// Not now
    public static var calendarAccessNotNow: LocalizedStringResource {
        r("calendar_access_not_now", "Not now")
    }

    /// Also add to
    public static var calendarAlsoAddTitle: LocalizedStringResource {
        r("calendar_also_add_title", "Also add to")
    }

    /// Only on this phone. Housemates choose their own.
    public static var calendarAlsoAddFooter: LocalizedStringResource {
        r("calendar_also_add_footer", "Only on this phone. Housemates choose their own.")
    }

    /// Connect
    public static var calendarAlsoAddConnect: LocalizedStringResource {
        r("calendar_also_add_connect", "Connect")
    }

    /// Calendar
    public static var calendarSettingsTitle: LocalizedStringResource {
        r("calendar_settings_title", "Calendar")
    }

    /// Add house plans to my calendar
    public static var calendarCopyTitle: LocalizedStringResource {
        r("calendar_copy_title", "Add house plans to my calendar")
    }

    /// House plans copied into your iPhone Calendar.
    public static var calendarCopyFooter: LocalizedStringResource {
        r("calendar_copy_footer", "House plans copied into your iPhone Calendar.")
    }

    /// NestZone needs full access to your calendars to let you choose. You can change it in Settings.
    public static var calendarAccessDenied: LocalizedStringResource {
        r("calendar_access_denied", "NestZone needs full access to your calendars to let you choose. You can change it in Settings.")
    }

    /// Calendar access is restricted on this phone.
    public static var calendarAccessRestricted: LocalizedStringResource {
        r("calendar_access_restricted", "Calendar access is restricted on this phone.")
    }

    /// Open Settings
    public static var calendarAccessOpenSettings: LocalizedStringResource {
        r("calendar_access_open_settings", "Open Settings")
    }

    /// Which plans
    public static var calendarCopyWhatHeader: LocalizedStringResource {
        r("calendar_copy_what_header", "Which plans")
    }

    /// Into
    public static var calendarCopyIntoHeader: LocalizedStringResource {
        r("calendar_copy_into_header", "Into")
    }

    /// Pick as many calendars as you like, from any account.
    public static var calendarCopyIntoFooter: LocalizedStringResource {
        r("calendar_copy_into_footer", "Pick as many calendars as you like, from any account.")
    }

    /// Include reminders
    public static var calendarCopyReminders: LocalizedStringResource {
        r("calendar_copy_reminders", "Include reminders")
    }

    /// %lld of %lld
    public static func calendarShareCountOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("calendar_share_count_of", "\(a0) of \(a1)")
    }

    /// Sharing %lld calendars
    public static func calendarShareStatusCalendars(_ a0: Int) -> LocalizedStringResource {
        r("calendar_share_status_calendars", "Sharing \(a0) calendars")
    }

    /// %lld plans
    public static func calendarShareStatusPlans(_ a0: Int) -> LocalizedStringResource {
        r("calendar_share_status_plans", "\(a0) plans")
    }

    /// NestZone in your calendar
    public static var calendarCopyHeader: LocalizedStringResource {
        r("calendar_copy_header", "NestZone in your calendar")
    }

    /// Calendar settings
    public static var calendarSettingsMenu: LocalizedStringResource {
        r("calendar_settings_menu", "Calendar settings")
    }

    /// Show your own calendars here
    public static var calendarShareNudge: LocalizedStringResource {
        r("calendar_share_nudge", "Show your own calendars here")
    }

    /// Sync
    public static var calendarSyncHeader: LocalizedStringResource {
        r("calendar_sync_header", "Sync")
    }

    /// Sync now
    public static var calendarSyncNow: LocalizedStringResource {
        r("calendar_sync_now", "Sync now")
    }

    /// Syncs when you open NestZone, when your calendars change, and now and then in the background.
    public static var calendarSyncFooter: LocalizedStringResource {
        r("calendar_sync_footer", "Syncs when you open NestZone, when your calendars change, and now and then in the background.")
    }

    /// Allow calendar access
    public static var calendarAccessAllow: LocalizedStringResource {
        r("calendar_access_allow", "Allow calendar access")
    }

    /// Last synced
    public static var calendarCopyLastSynced: LocalizedStringResource {
        r("calendar_copy_last_synced", "Last synced")
    }

    /// Not yet
    public static var calendarCopyNeverSynced: LocalizedStringResource {
        r("calendar_copy_never_synced", "Not yet")
    }

    /// Remove the copies from your calendars?
    public static var calendarCopyRemoveTitle: LocalizedStringResource {
        r("calendar_copy_remove_title", "Remove the copies from your calendars?")
    }

    /// If you keep them, they stay where they are but stop following the house.
    public static var calendarCopyRemoveMessage: LocalizedStringResource {
        r("calendar_copy_remove_message", "If you keep them, they stay where they are but stop following the house.")
    }

    /// Remove
    public static var calendarCopyRemove: LocalizedStringResource {
        r("calendar_copy_remove", "Remove")
    }

    /// Keep
    public static var calendarCopyKeep: LocalizedStringResource {
        r("calendar_copy_keep", "Keep")
    }

    /// Off
    public static var calendarShareLevelOff: LocalizedStringResource {
        r("calendar_share_level_off", "Off")
    }

    /// Busy only
    public static var calendarShareLevelBusy: LocalizedStringResource {
        r("calendar_share_level_busy", "Busy only")
    }

    /// Title and place
    public static var calendarShareLevelDetails: LocalizedStringResource {
        r("calendar_share_level_details", "Title and place")
    }

    /// Show my calendars in NestZone
    public static var calendarShareToggle: LocalizedStringResource {
        r("calendar_share_toggle", "Show my calendars in NestZone")
    }

    /// Your calendars in NestZone
    public static var calendarShareHeader: LocalizedStringResource {
        r("calendar_share_header", "Your calendars in NestZone")
    }

    /// Your plans from your iPhone, in NestZone's Calendar for you and the house.
    public static var calendarShareOffFooter: LocalizedStringResource {
        r("calendar_share_off_footer", "Your plans from your iPhone, in NestZone's Calendar for you and the house.")
    }

    /// Calendars
    public static var calendarShareCalendarsHeader: LocalizedStringResource {
        r("calendar_share_calendars_header", "Calendars")
    }

    /// Default for new calendars
    public static var calendarShareDefaultTitle: LocalizedStringResource {
        r("calendar_share_default_title", "Default for new calendars")
    }

    /// How far ahead
    public static var calendarShareWindowTitle: LocalizedStringResource {
        r("calendar_share_window_title", "How far ahead")
    }

    /// %lld weeks
    public static func calendarShareWeeks(_ a0: Int) -> LocalizedStringResource {
        r("calendar_share_weeks", "\(a0) weeks")
    }

    /// Busy only: they see when you're busy, not why. Title and place: they see those too, never notes, people or links. Updates whenever you open NestZone.
    public static var calendarShareFooter: LocalizedStringResource {
        r("calendar_share_footer", "Busy only: they see when you're busy, not why. Title and place: they see those too, never notes, people or links. Updates whenever you open NestZone.")
    }

    /// %@ · busy
    public static func calendarSharedBusyLine(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_busy_line", "\(a0) · busy")
    }

    /// From your calendar
    public static var calendarSharedMineTitle: LocalizedStringResource {
        r("calendar_shared_mine_title", "From your calendar")
    }

    /// You're busy
    public static var calendarSharedMineBusy: LocalizedStringResource {
        r("calendar_shared_mine_busy", "You're busy")
    }

    /// The house sees this
    public static var calendarSharedMineDetails: LocalizedStringResource {
        r("calendar_shared_mine_details", "The house sees this: the time, the title and the place.")
    }

    /// The house sees only that you're busy
    public static var calendarSharedMineBusyOnly: LocalizedStringResource {
        r("calendar_shared_mine_busy_only", "The house sees this as busy, nothing more.")
    }

    /// %@ is busy
    public static func calendarSharedBusyIs(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_busy_is", "\(a0) is busy")
    }

    /// Shared by %@ from their calendar
    public static func calendarSharedBy(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_by", "Shared by \(a0) from their calendar")
    }

    /// You can see this, but not change it.
    public static var calendarSharedReadOnly: LocalizedStringResource {
        r("calendar_shared_read_only", "You can see this, but not change it.")
    }

    /// From their calendar
    public static var calendarSharedSheetTitle: LocalizedStringResource {
        r("calendar_shared_sheet_title", "From a housemate's calendar")
    }

    /// Report
    public static var calendarSharedReport: LocalizedStringResource {
        r("calendar_shared_report", "Report")
    }

    /// From personal calendars
    public static var calendarSharedHeading: LocalizedStringResource {
        r("calendar_shared_heading", "From personal calendars")
    }

    /// Personal calendars
    public static var calendarFilterTheirs: LocalizedStringResource {
        r("calendar_filter_theirs", "Personal calendars")
    }

    /// +%lld from personal calendars
    public static func calendarFilterCountShared(_ a0: Int) -> LocalizedStringResource {
        r("calendar_filter_count_shared", "+\(a0) from personal calendars")
    }

    /// Shared calendar item
    public static var moderationKindCalendar: LocalizedStringResource {
        r("moderation_kind_calendar", "Shared calendar item")
    }

    /// Given to you
    public static var notifTopicTasksAssigned: LocalizedStringResource {
        r("notif_topic_tasks_assigned", "Given to you")
    }

    /// New tasks
    public static var notifTopicTasksNew: LocalizedStringResource {
        r("notif_topic_tasks_new", "New tasks")
    }

    /// Someone finished one
    public static var notifTopicTasksDone: LocalizedStringResource {
        r("notif_topic_tasks_done", "Someone finished one")
    }

    /// Added to the list
    public static var notifTopicShoppingAdded: LocalizedStringResource {
        r("notif_topic_shopping_added", "Added to the list")
    }

    /// Bought
    public static var notifTopicShoppingBought: LocalizedStringResource {
        r("notif_topic_shopping_bought", "Bought")
    }

    /// New and changed events
    public static var notifTopicCalendarEvents: LocalizedStringResource {
        r("notif_topic_calendar_events", "New and changed events")
    }

    /// Answers to your events
    public static var notifTopicCalendarRSVP: LocalizedStringResource {
        r("notif_topic_calendar_rsvp", "Answers to your events")
    }

    /// Reminders
    public static var notifTopicReminders: LocalizedStringResource {
        r("notif_topic_reminders", "Reminders")
    }

    /// Movie nights and rounds
    public static var notifTopicMovies: LocalizedStringResource {
        r("notif_topic_movies", "Movie nights and rounds")
    }

    /// Expenses, bills and settling up
    public static var notifTopicFinanceExpenses: LocalizedStringResource {
        r("notif_topic_finance_expenses", "Expenses, bills and settling up")
    }

    /// Bill reminders
    public static var notifTopicFinanceReminders: LocalizedStringResource {
        r("notif_topic_finance_reminders", "Bill reminders")
    }

    /// New problems
    public static var notifTopicIssuesNew: LocalizedStringResource {
        r("notif_topic_issues_new", "New problems")
    }

    /// Updates on problems
    public static var notifTopicIssuesUpdates: LocalizedStringResource {
        r("notif_topic_issues_updates", "Updates on problems")
    }

    /// Chats with one person
    public static var notifTopicMessagesDirect: LocalizedStringResource {
        r("notif_topic_messages_direct", "Chats with one person")
    }

    /// Group chats
    public static var notifTopicMessagesGroup: LocalizedStringResource {
        r("notif_topic_messages_group", "Group chats")
    }

    /// When you're mentioned
    public static var notifTopicMessagesMentions: LocalizedStringResource {
        r("notif_topic_messages_mentions", "When you're mentioned")
    }

    /// Polls
    public static var notifTopicPolls: LocalizedStringResource {
        r("notif_topic_polls", "Polls")
    }

    /// Ready to grow
    public static var notifTopicCompanionReady: LocalizedStringResource {
        r("notif_topic_companion_ready", "Ready to grow")
    }

    /// The vote
    public static var notifTopicCompanionVote: LocalizedStringResource {
        r("notif_topic_companion_vote", "The vote")
    }

    /// A new one arrives
    public static var notifTopicCompanionNew: LocalizedStringResource {
        r("notif_topic_companion_new", "A new one arrives")
    }

    /// Watered or petted
    public static var notifTopicCompanionCare: LocalizedStringResource {
        r("notif_topic_companion_care", "Watered or petted")
    }

    /// Needs some love
    public static var notifTopicCompanionThirsty: LocalizedStringResource {
        r("notif_topic_companion_thirsty", "Needs some love")
    }

    /// Don't see your Google or work calendar?
    public static var calendarShareMissingFooter: LocalizedStringResource {
        r("calendar_share_missing_footer", "Don't see your Google or work calendar? NestZone reads the iPhone's Calendar, not the Google Calendar app. Add the account in Settings → Apps → Calendar → Calendar Accounts and it shows up here.")
    }

    /// People joining and leaving
    public static var notifTopicHomeMembers: LocalizedStringResource {
        r("notif_topic_home_members", "People joining and leaving")
    }

    /// Nestie
    public static var notifGroupNestie: LocalizedStringResource {
        r("notif_group_nestie", "Nestie")
    }

    /// Around the house
    public static var notifGroupAround: LocalizedStringResource {
        r("notif_group_around", "Around the house")
    }

    /// %lld of %lld on
    public static func notifGroupCount(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("notif_group_count", "\(a0) of \(a1) on")
    }

    /// These need NestZone Plus.
    public static var notifNeedsPlus: LocalizedStringResource {
        r("notif_needs_plus", "These need NestZone Plus.")
    }

    /// See NestZone Plus
    public static var notifSeePlus: LocalizedStringResource {
        r("notif_see_plus", "See NestZone Plus")
    }

    /// A mention still arrives when group chats are off.
    public static var notifMentionsFooter: LocalizedStringResource {
        r("notif_mentions_footer", "A mention still arrives when group chats are off.")
    }

    /// This only changes what buzzes your phone. The bell on every tab keeps everything. Your choices follow you to every phone and every home.
    public static var notifFeedFooter: LocalizedStringResource {
        r("notif_feed_footer", "This only changes what buzzes your phone. The bell on every tab keeps everything. Your choices follow you to every phone and every home.")
    }

    /// Quiet hours
    public static var notifQuietTitle: LocalizedStringResource {
        r("notif_quiet_title", "Quiet hours")
    }

    /// From
    public static var notifQuietFrom: LocalizedStringResource {
        r("notif_quiet_from", "From")
    }

    /// Until
    public static var notifQuietUntil: LocalizedStringResource {
        r("notif_quiet_until", "Until")
    }

    /// Notifications still arrive, silently, and wait in Notification Center.
    public static var notifQuietFooter: LocalizedStringResource {
        r("notif_quiet_footer", "Notifications still arrive, silently, and wait in Notification Center.")
    }

    /// Notifications are off
    public static var notifSystemOffTitle: LocalizedStringResource {
        r("notif_system_off_title", "Notifications are off")
    }

    /// NestZone can't send you anything until you allow notifications in iOS Settings.
    public static var notifSystemDenied: LocalizedStringResource {
        r("notif_system_denied", "NestZone can't send you anything until you allow notifications in iOS Settings.")
    }

    /// Turn them on to hear when the house needs you.
    public static var notifSystemUndetermined: LocalizedStringResource {
        r("notif_system_undetermined", "Turn them on to hear when the house needs you.")
    }

    /// Turn on notifications
    public static var notifSystemTurnOn: LocalizedStringResource {
        r("notif_system_turn_on", "Turn on notifications")
    }

    /// Your choices below are saved, but nothing arrives until notifications are on.
    public static var notifSystemFooter: LocalizedStringResource {
        r("notif_system_footer", "Your choices below are saved, but nothing arrives until notifications are on.")
    }

    /// On
    public static var notifRowOn: LocalizedStringResource {
        r("notif_row_on", "On")
    }

    /// Off
    public static var notifRowOff: LocalizedStringResource {
        r("notif_row_off", "Off")
    }

    /// Coming up
    public static var holidaysComingUp: LocalizedStringResource {
        r("holidays_coming_up", "Coming up")
    }

    /// All
    public static var holidaysFilterAll: LocalizedStringResource {
        r("holidays_filter_all", "All")
    }

    /// Celebrating
    public static var holidaysFilterCelebrating: LocalizedStringResource {
        r("holidays_filter_celebrating", "Celebrating")
    }

    /// Nothing picked yet. Start from the days around where you live.
    public static var holidaysNoneCelebrated: LocalizedStringResource {
        r("holidays_none_celebrated", "Nothing picked yet. Start from the days around where you live.")
    }

    /// Search holidays
    public static var holidaysSearchPrompt: LocalizedStringResource {
        r("holidays_search_prompt", "Search holidays")
    }

    /// Turn all off
    public static var holidaysTurnAllOff: LocalizedStringResource {
        r("holidays_turn_all_off", "Turn all off")
    }

    /// Turn all on
    public static var holidaysTurnAllOn: LocalizedStringResource {
        r("holidays_turn_all_on", "Turn all on")
    }

    /// Less
    public static var inboxShowLess: LocalizedStringResource {
        r("inbox_show_less", "Less")
    }

    /// Written
    public static var inboxAdminLangWritten: LocalizedStringResource {
        r("inbox_admin_lang_written", "Written")
    }

    /// Not written yet
    public static var inboxAdminLangMissing: LocalizedStringResource {
        r("inbox_admin_lang_missing", "Not written yet")
    }

    // MARK: - Navigation (1.13.0)

    /// Search tasks
    public static var tasksSearchPlaceholder: LocalizedStringResource {
        r("tasks_search_placeholder", "Search tasks")
    }

    /// Search watchlists
    public static var movieListsSearchPlaceholder: LocalizedStringResource {
        r("movie_lists_search_placeholder", "Search watchlists")
    }

    /// Nothing found
    public static var commonSearchEmptyTitle: LocalizedStringResource {
        r("common_search_empty_title", "Nothing found")
    }

    /// Try a different word.
    public static var commonSearchEmptyMessage: LocalizedStringResource {
        r("common_search_empty_message", "Try a different word.")
    }

    /// Add the first note
    public static var notesAddFirst: LocalizedStringResource {
        r("notes_add_first", "Add the first note")
    }

    /// Add the first task
    public static var tasksAddFirst: LocalizedStringResource {
        r("tasks_add_first", "Add the first task")
    }

    /// Add the first recipe
    public static var recipesAddFirst: LocalizedStringResource {
        r("recipes_add_first", "Add the first recipe")
    }

    /// Ours
    public static var recipesTabOurs: LocalizedStringResource {
        r("recipes_tab_ours", "Ours")
    }

    /// Explore
    public static var recipesTabExplore: LocalizedStringResource {
        r("recipes_tab_explore", "Explore")
    }

    /// Pin
    public static var notesPin: LocalizedStringResource {
        r("notes_pin", "Pin")
    }

    /// Unpin
    public static var notesUnpin: LocalizedStringResource {
        r("notes_unpin", "Unpin")
    }

    /// Pinned note
    public static var homePinnedNoteTitle: LocalizedStringResource {
        r("home_pinned_note_title", "Pinned note")
    }

    /// Nothing pinned. Long-press a note to pin it.
    public static var homePinnedNoteQuiet: LocalizedStringResource {
        r("home_pinned_note_quiet", "Nothing pinned. Long-press a note to pin it.")
    }

    /// %lld more in Notes
    public static func homePinnedMore(_ a0: Int) -> LocalizedStringResource {
        r("home_pinned_more", "\(a0) more in Notes")
    }

    /// Shows the notes your house has pinned.
    public static var customizeAutoPinnedNote: LocalizedStringResource {
        r("customize_auto_pinned_note", "Shows the notes your house has pinned.")
    }

    /// That event is gone
    public static var calendarEventGoneTitle: LocalizedStringResource {
        r("calendar_event_gone_title", "That event is gone")
    }

    /// It was deleted or moved to another day.
    public static var calendarEventGoneMessage: LocalizedStringResource {
        r("calendar_event_gone_message", "It was deleted or moved to another day.")
    }

    /// That problem is gone
    public static var issuesGoneTitle: LocalizedStringResource {
        r("issues_gone_title", "That problem is gone")
    }

    /// It was deleted, or fixed a long time ago.
    public static var issuesGoneMessage: LocalizedStringResource {
        r("issues_gone_message", "It was deleted, or fixed a long time ago.")
    }

    /// Add the first event
    public static var calendarAddFirst: LocalizedStringResource {
        r("calendar_add_first", "Add the first event")
    }

    /// Housemates can add them to their phone
    public static var calendarShareAllowCopy: LocalizedStringResource {
        r("calendar_share_allow_copy", "Housemates can add them to their phone")
    }

    /// Housemates' calendars
    public static var calendarCopyHousematesHeader: LocalizedStringResource {
        r("calendar_copy_housemates_header", "Housemates' calendars")
    }

    /// Each one gets its own calendar on your phone, named “NestZone · Name”, so you can hide it with one tap in any calendar app.
    public static var calendarCopyHousematesFooter: LocalizedStringResource {
        r("calendar_copy_housemates_footer", "Each one gets its own calendar on your phone, named “NestZone · Name”, so you can hide it with one tap in any calendar app.")
    }

    /// Show in my iPhone Calendar
    public static var calendarCopyHousemateToggle: LocalizedStringResource {
        r("calendar_copy_housemate_toggle", "Show in my iPhone Calendar")
    }

    /// %@ keeps theirs in NestZone only
    public static func calendarCopyHousemateNotAllowed(_ a0: String) -> LocalizedStringResource {
        r("calendar_copy_housemate_not_allowed", "\(a0) keeps theirs in NestZone only")
    }

    /// Show in NestZone
    public static var calendarHousemateShowToggle: LocalizedStringResource {
        r("calendar_housemate_show_toggle", "Show in NestZone")
    }

    /// Also in my iPhone Calendar
    public static var calendarHousemateAlsoIPhone: LocalizedStringResource {
        r("calendar_housemate_also_iphone", "Also in my iPhone Calendar")
    }

    /// Needs calendar access
    public static var calendarHousemateNeedsAccess: LocalizedStringResource {
        r("calendar_housemate_needs_access", "Needs calendar access")
    }

    /// What housemates share from their own calendars. Turn someone off and their plans stay out of your NestZone. They won't be told.
    public static var calendarHousematesShowFooter: LocalizedStringResource {
        r("calendar_housemates_show_footer", "What housemates share from their own calendars. Turn someone off and their plans stay out of your NestZone. They won't be told.")
    }

    /// Hide %@'s calendar
    public static func calendarSharedHide(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_hide", "Hide \(a0)'s calendar")
    }

    /// Hidden. Turn it back on in Calendar settings.
    public static var calendarSharedHiddenToast: LocalizedStringResource {
        r("calendar_shared_hidden_toast", "Hidden. Turn it back on in Calendar settings.")
    }

    /// NestZone · %@
    public static func calendarSharedCopyCalendarName(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_copy_calendar_name", "NestZone · \(a0)")
    }

    /// %@ · busy
    public static func calendarSharedCopyBusy(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_copy_busy", "\(a0) · busy")
    }

    /// A copy of %@'s shared calendar. NestZone keeps it up to date.
    public static func calendarSharedCopyNote(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_copy_note", "A copy of \(a0)'s shared calendar. NestZone keeps it up to date.")
    }

    /// Remove %@'s calendar from your phone?
    public static func calendarSharedCopyRemoveTitle(_ a0: String) -> LocalizedStringResource {
        r("calendar_shared_copy_remove_title", "Remove \(a0)'s calendar from your phone?")
    }

    /// The calendar and everything in it goes. You can add it again any time.
    public static var calendarSharedCopyRemoveMessage: LocalizedStringResource {
        r("calendar_shared_copy_remove_message", "The calendar and everything in it goes. You can add it again any time.")
    }

    /// Remove calendar
    public static var calendarSharedCopyRemove: LocalizedStringResource {
        r("calendar_shared_copy_remove", "Remove calendar")
    }

    // MARK: - Onboarding, first win, and the Plus offer after them

    /// Continue
    public static var onboardingContinue: LocalizedStringResource {
        r("onboarding_continue", "Continue")
    }

    /// Skip
    public static var onboardingSkip: LocalizedStringResource {
        r("onboarding_skip", "Skip")
    }

    /// Step %@ of %@
    public static func onboardingProgress(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("onboarding_progress", "Step \(a0) of \(a1)")
    }

    /// One home, everyone on the same page
    public static var onboardingWelcomeTitle: LocalizedStringResource {
        r("onboarding_welcome_title", "One home, everyone on the same page")
    }

    /// Chores, shopping, plans and money for the people you live with, all in one place.
    public static var onboardingWelcomeText: LocalizedStringResource {
        r("onboarding_welcome_text", "Chores, shopping, plans and money for the people you live with, all in one place.")
    }

    /// Who do you live with?
    public static var onboardingHouseholdTitle: LocalizedStringResource {
        r("onboarding_household_title", "Who do you live with?")
    }

    /// It stays on this phone and only helps us get the tone right.
    public static var onboardingHouseholdText: LocalizedStringResource {
        r("onboarding_household_text", "It stays on this phone and only helps us get the tone right.")
    }

    /// My partner
    public static var onboardingHouseholdPartner: LocalizedStringResource {
        r("onboarding_household_partner", "My partner")
    }

    /// Flatmates
    public static var onboardingHouseholdFlatmates: LocalizedStringResource {
        r("onboarding_household_flatmates", "Flatmates")
    }

    /// My family
    public static var onboardingHouseholdFamily: LocalizedStringResource {
        r("onboarding_household_family", "My family")
    }

    /// Just me for now
    public static var onboardingHouseholdSolo: LocalizedStringResource {
        r("onboarding_household_solo", "Just me for now")
    }

    /// Everyone knows who's doing what
    public static var onboardingListsTitle: LocalizedStringResource {
        r("onboarding_lists_title", "Everyone knows who's doing what")
    }

    /// Tick off chores, keep one shopping list and see how the work is split.
    public static var onboardingListsText: LocalizedStringResource {
        r("onboarding_lists_text", "Tick off chores, keep one shopping list and see how the work is split.")
    }

    /// Plan the fun stuff too
    public static var onboardingPlansTitle: LocalizedStringResource {
        r("onboarding_plans_title", "Plan the fun stuff too")
    }

    /// A calendar for the house, tonight's dinner and a movie night everyone can vote on.
    public static var onboardingPlansText: LocalizedStringResource {
        r("onboarding_plans_text", "A calendar for the house, tonight's dinner and a movie night everyone can vote on.")
    }

    /// The boring bits, handled
    public static var onboardingHouseTitle: LocalizedStringResource {
        r("onboarding_house_title", "The boring bits, handled")
    }

    /// Notes for the Wi-Fi and bin day, bills split and settled up, and a place to report what's broken.
    public static var onboardingHouseText: LocalizedStringResource {
        r("onboarding_house_text", "Notes for the Wi-Fi and bin day, bills split and settled up, and a place to report what's broken.")
    }

    /// Meet Nestie
    public static var onboardingNestieTitle: LocalizedStringResource {
        r("onboarding_nestie_title", "Meet Nestie")
    }

    /// A plant or pet your house grows together, just by getting things done.
    public static var onboardingNestieText: LocalizedStringResource {
        r("onboarding_nestie_text", "A plant or pet your house grows together, just by getting things done.")
    }

    /// Ready to start?
    public static var onboardingStartTitle: LocalizedStringResource {
        r("onboarding_start_title", "Ready to start?")
    }

    /// Make a home for your people, or join the one they already have.
    public static var onboardingStartText: LocalizedStringResource {
        r("onboarding_start_text", "Make a home for your people, or join the one they already have.")
    }

    /// Start a new home
    public static var onboardingStartCreate: LocalizedStringResource {
        r("onboarding_start_create", "Start a new home")
    }

    /// I have an invite code
    public static var onboardingStartJoin: LocalizedStringResource {
        r("onboarding_start_join", "I have an invite code")
    }

    /// You're all set
    public static var onboardingDoneTitle: LocalizedStringResource {
        r("onboarding_done_title", "You're all set")
    }

    /// You can take the tour again any time from Settings.
    public static var onboardingDoneText: LocalizedStringResource {
        r("onboarding_done_text", "You can take the tour again any time from Settings.")
    }

    /// Welcome
    public static var onboardingEyebrowWelcome: LocalizedStringResource {
        r("onboarding_eyebrow_welcome", "Welcome")
    }

    /// Quick question
    public static var onboardingEyebrowHousehold: LocalizedStringResource {
        r("onboarding_eyebrow_household", "Quick question")
    }

    /// Lists
    public static var onboardingEyebrowLists: LocalizedStringResource {
        r("onboarding_eyebrow_lists", "Lists")
    }

    /// Plans
    public static var onboardingEyebrowPlans: LocalizedStringResource {
        r("onboarding_eyebrow_plans", "Plans")
    }

    /// House
    public static var onboardingEyebrowHouse: LocalizedStringResource {
        r("onboarding_eyebrow_house", "House")
    }

    /// Nestie
    public static var onboardingEyebrowNestie: LocalizedStringResource {
        r("onboarding_eyebrow_nestie", "Nestie")
    }

    /// Let's go
    public static var onboardingEyebrowStart: LocalizedStringResource {
        r("onboarding_eyebrow_start", "Let's go")
    }

    /// All set
    public static var onboardingEyebrowDone: LocalizedStringResource {
        r("onboarding_eyebrow_done", "All set")
    }

    /// Unlocked
    public static var onboardingEyebrowPlus: LocalizedStringResource {
        r("onboarding_eyebrow_plus", "Unlocked")
    }

    /// One place for the whole house
    public static var onboardingBenefitWelcomeOne: LocalizedStringResource {
        r("onboarding_benefit_welcome_one", "One place for the whole house")
    }

    /// Everyone sees the same thing, live
    public static var onboardingBenefitWelcomeTwo: LocalizedStringResource {
        r("onboarding_benefit_welcome_two", "Everyone sees the same thing, live")
    }

    /// Only the people you invite
    public static var onboardingBenefitWelcomeThree: LocalizedStringResource {
        r("onboarding_benefit_welcome_three", "Only the people you invite")
    }

    /// Chores, split fairly
    public static var onboardingBenefitListsOne: LocalizedStringResource {
        r("onboarding_benefit_lists_one", "Chores, split fairly")
    }

    /// One shopping list, always in sync
    public static var onboardingBenefitListsTwo: LocalizedStringResource {
        r("onboarding_benefit_lists_two", "One shopping list, always in sync")
    }

    /// A nudge when something's due
    public static var onboardingBenefitListsThree: LocalizedStringResource {
        r("onboarding_benefit_lists_three", "A nudge when something's due")
    }

    /// A shared calendar for the house
    public static var onboardingBenefitPlansOne: LocalizedStringResource {
        r("onboarding_benefit_plans_one", "A shared calendar for the house")
    }

    /// Tonight's dinner, planned together
    public static var onboardingBenefitPlansTwo: LocalizedStringResource {
        r("onboarding_benefit_plans_two", "Tonight's dinner, planned together")
    }

    /// Movie night everyone votes on
    public static var onboardingBenefitPlansThree: LocalizedStringResource {
        r("onboarding_benefit_plans_three", "Movie night everyone votes on")
    }

    /// Notes for the Wi-Fi and bin day
    public static var onboardingBenefitHouseOne: LocalizedStringResource {
        r("onboarding_benefit_house_one", "Notes for the Wi-Fi and bin day")
    }

    /// Split bills and settle up
    public static var onboardingBenefitHouseTwo: LocalizedStringResource {
        r("onboarding_benefit_house_two", "Split bills and settle up")
    }

    /// Report what's broken
    public static var onboardingBenefitHouseThree: LocalizedStringResource {
        r("onboarding_benefit_house_three", "Report what's broken")
    }

    /// Grows when the house gets things done
    public static var onboardingBenefitNestieOne: LocalizedStringResource {
        r("onboarding_benefit_nestie_one", "Grows when the house gets things done")
    }

    /// A plant or a pet, your pick
    public static var onboardingBenefitNestieTwo: LocalizedStringResource {
        r("onboarding_benefit_nestie_two", "A plant or a pet, your pick")
    }

    /// Leaves to decorate with
    public static var onboardingBenefitNestieThree: LocalizedStringResource {
        r("onboarding_benefit_nestie_three", "Leaves to decorate with")
    }

    /// Invite your people from Settings
    public static var onboardingBenefitDoneOne: LocalizedStringResource {
        r("onboarding_benefit_done_one", "Invite your people from Settings")
    }

    /// Grow Nestie together
    public static var onboardingBenefitDoneTwo: LocalizedStringResource {
        r("onboarding_benefit_done_two", "Grow Nestie together")
    }

    /// Take out the bins
    public static var onboardingSampleChoreBins: LocalizedStringResource {
        r("onboarding_sample_chore_bins", "Take out the bins")
    }

    /// Vacuum the lounge
    public static var onboardingSampleChoreVacuum: LocalizedStringResource {
        r("onboarding_sample_chore_vacuum", "Vacuum the lounge")
    }

    /// Do the dishes
    public static var onboardingSampleChoreDishes: LocalizedStringResource {
        r("onboarding_sample_chore_dishes", "Do the dishes")
    }

    /// Game night
    public static var onboardingSampleEvent: LocalizedStringResource {
        r("onboarding_sample_event", "Game night")
    }

    /// Tonight
    public static var onboardingSampleTonight: LocalizedStringResource {
        r("onboarding_sample_tonight", "Tonight")
    }

    /// Lasagne
    public static var onboardingSampleDinner: LocalizedStringResource {
        r("onboarding_sample_dinner", "Lasagne")
    }

    /// You owe Ada %@
    public static func onboardingSampleOwe(_ a0: String) -> LocalizedStringResource {
        r("onboarding_sample_owe", "You owe Ada \(a0)")
    }

    /// Bins out Sunday night
    public static var onboardingSampleNote: LocalizedStringResource {
        r("onboarding_sample_note", "Bins out Sunday night")
    }

    /// Leaky kitchen tap
    public static var onboardingSampleProblem: LocalizedStringResource {
        r("onboarding_sample_problem", "Leaky kitchen tap")
    }

    /// Plumber on Thursday
    public static var onboardingSampleProblemStatus: LocalizedStringResource {
        r("onboarding_sample_problem_status", "Plumber on Thursday")
    }

    /// +5 Leaves
    public static var onboardingSampleNestieLeaves: LocalizedStringResource {
        r("onboarding_sample_nestie_leaves", "+5 Leaves")
    }

    /// Nestie grew!
    public static var onboardingSampleNestieGrew: LocalizedStringResource {
        r("onboarding_sample_nestie_grew", "Nestie grew!")
    }

    /// You're on Plus
    public static var plusWelcomeTitle: LocalizedStringResource {
        r("plus_welcome_title", "You're on Plus")
    }

    /// Everything in NestZone is open for your house.
    public static var plusWelcomeText: LocalizedStringResource {
        r("plus_welcome_text", "Everything in NestZone is open for your house.")
    }

    /// Everything in NestZone is open for %@.
    public static func plusWelcomeTextHouse(_ a0: String) -> LocalizedStringResource {
        r("plus_welcome_text_house", "Everything in NestZone is open for \(a0).")
    }

    /// Preview the first run
    public static var settingsPreviewFirstRun: LocalizedStringResource {
        r("settings_preview_first_run", "Preview the first run")
    }

    /// Eggs
    public static var firstWinEggs: LocalizedStringResource {
        r("first_win_eggs", "Eggs")
    }

    /// Coffee
    public static var firstWinCoffee: LocalizedStringResource {
        r("first_win_coffee", "Coffee")
    }

    /// Bananas
    public static var firstWinBananas: LocalizedStringResource {
        r("first_win_bananas", "Bananas")
    }

    /// Take the tour
    public static var settingsTakeTour: LocalizedStringResource {
        r("settings_take_tour", "Take the tour")
    }

    /// Let's add your first shopping item
    public static var firstWinTitle: LocalizedStringResource {
        r("first_win_title", "Let's add your first shopping item")
    }

    /// It goes on your shared list, and everyone in the house sees it.
    public static var firstWinText: LocalizedStringResource {
        r("first_win_text", "It goes on your shared list, and everyone in the house sees it.")
    }

    /// Something you need
    public static var firstWinField: LocalizedStringResource {
        r("first_win_field", "Something you need")
    }

    /// Milk
    public static var firstWinMilk: LocalizedStringResource {
        r("first_win_milk", "Milk")
    }

    /// Bread
    public static var firstWinBread: LocalizedStringResource {
        r("first_win_bread", "Bread")
    }

    /// Toilet paper
    public static var firstWinToiletPaper: LocalizedStringResource {
        r("first_win_toilet_paper", "Toilet paper")
    }

    /// Add to the list
    public static var firstWinAdd: LocalizedStringResource {
        r("first_win_add", "Add to the list")
    }

    /// Later
    public static var firstWinLater: LocalizedStringResource {
        r("first_win_later", "Later")
    }

    /// Your house is ready
    public static var firstWinReadyTitle: LocalizedStringResource {
        r("first_win_ready_title", "Your house is ready")
    }

    /// “%@” is on your shared list.
    public static func firstWinReadyText(_ a0: String) -> LocalizedStringResource {
        r("first_win_ready_text", "“\(a0)” is on your shared list.")
    }

    /// See the list
    public static var firstWinOpenList: LocalizedStringResource {
        r("first_win_open_list", "See the list")
    }

    /// Make %@ a Plus home
    public static func paywallOnboardingTitle(_ a0: String) -> LocalizedStringResource {
        r("paywall_onboarding_title", "Make \(a0) a Plus home")
    }

    /// Everything your house needs to run smoothly, for everyone who lives there.
    public static var paywallOnboardingSubtitle: LocalizedStringResource {
        r("paywall_onboarding_subtitle", "Everything your house needs to run smoothly, for everyone who lives there.")
    }

    /// Never double-book the house
    public static var paywallWinCalendar: LocalizedStringResource {
        r("paywall_win_calendar", "Never double-book the house")
    }

    /// Split costs fairly and settle up in a tap
    public static var paywallWinMoney: LocalizedStringResource {
        r("paywall_win_money", "Split costs fairly and settle up in a tap")
    }

    /// Report what's broken and see who's on it
    public static var paywallWinProblems: LocalizedStringResource {
        r("paywall_win_problems", "Report what's broken and see who's on it")
    }

    /// Chat and polls just for your house
    public static var paywallWinMessages: LocalizedStringResource {
        r("paywall_win_messages", "Chat and polls just for your house")
    }

    /// Shopping by aisle, so nobody wanders
    public static var paywallWinShopping: LocalizedStringResource {
        r("paywall_win_shopping", "Shopping by aisle, so nobody wanders")
    }

    /// One subscription covers up to two of your homes.
    public static var paywallCoversTwoHomes: LocalizedStringResource {
        r("paywall_covers_two_homes", "One subscription covers up to two of your homes.")
    }

    /// Save %@ vs monthly
    public static func paywallSaveVsMonthly(_ a0: String) -> LocalizedStringResource {
        r("paywall_save_vs_monthly", "Save \(a0) vs monthly")
    }

    /// Today
    public static var paywallTimelineTodayTitle: LocalizedStringResource {
        r("paywall_timeline_today_title", "Today")
    }

    /// Everything in Plus unlocks. You pay nothing now.
    public static var paywallTimelineTodayText: LocalizedStringResource {
        r("paywall_timeline_today_text", "Everything in Plus unlocks. You pay nothing now.")
    }

    /// Any time before day %@
    public static func paywallTimelineCancelTitle(_ a0: String) -> LocalizedStringResource {
        r("paywall_timeline_cancel_title", "Any time before day \(a0)")
    }

    /// Cancel in Settings and you won't be charged.
    public static var paywallTimelineCancelText: LocalizedStringResource {
        r("paywall_timeline_cancel_text", "Cancel in Settings and you won't be charged.")
    }

    /// Day %@
    public static func paywallTimelineEndTitle(_ a0: String) -> LocalizedStringResource {
        r("paywall_timeline_end_title", "Day \(a0)")
    }

    /// Your free trial ends, then %@.
    public static func paywallTimelineEndText(_ a0: String) -> LocalizedStringResource {
        r("paywall_timeline_end_text", "Your free trial ends, then \(a0).")
    }

    /// Start my free week
    public static var paywallStartFreeWeek: LocalizedStringResource {
        r("paywall_start_free_week", "Start my free week")
    }

    /// Continue · %@
    public static func paywallContinuePrice(_ a0: String) -> LocalizedStringResource {
        r("paywall_continue_price", "Continue · \(a0)")
    }

    /// Nothing to pay today
    public static var paywallNothingDueToday: LocalizedStringResource {
        r("paywall_nothing_due_today", "Nothing to pay today")
    }

    // MARK: - Invites by link and QR code

    /// Invite someone
    public static var inviteTitle: LocalizedStringResource {
        r("invite_title", "Invite someone")
    }

    /// Room for everyone
    public static var paywallTitleHouseSize: LocalizedStringResource {
        r("paywall_title_house_size", "Room for everyone")
    }

    /// More than two people in the house
    public static var plusFeatureHouseSizeTitle: LocalizedStringResource {
        r("plus_feature_house_size_title", "More than two people in the house")
    }

    /// Free houses are for two. With Plus, everyone you live with can join.
    public static var plusFeatureHouseSizeText: LocalizedStringResource {
        r("plus_feature_house_size_text", "Free houses are for two. With Plus, everyone you live with can join.")
    }

    /// This house is full
    public static var inviteHouseFullTitle: LocalizedStringResource {
        r("invite_house_full_title", "This house is full")
    }

    /// Free houses are for two. Ask someone in the house to get Plus, then try the link again.
    public static var inviteHouseFullBody: LocalizedStringResource {
        r("invite_house_full_body", "Free houses are for two. Ask someone in the house to get Plus, then try the link again.")
    }

    /// Get Plus myself
    public static var inviteGetPlusMyself: LocalizedStringResource {
        r("invite_get_plus_myself", "Get Plus myself")
    }

    /// Free houses are for two
    public static var inviteFreeHouseHelp: LocalizedStringResource {
        r("invite_free_house_help", "Free houses are for two")
    }

    /// This house is full. Free houses are for two; ask someone there to get Plus.
    public static var joinHouseFull: LocalizedStringResource {
        r("join_house_full", "This house is full. Free houses are for two; ask someone there to get Plus.")
    }

    /// Free houses are for two. The next person needs Plus: the house's or their own.
    public static var inviteFullHouseNote: LocalizedStringResource {
        r("invite_full_house_note", "Free houses are for two. The next person needs Plus: the house's or their own.")
    }

    /// Get Plus
    public static var inviteGetPlus: LocalizedStringResource {
        r("invite_get_plus", "Get Plus")
    }

    /// There's room now. Tap Join to try again.
    public static var inviteRoomNow: LocalizedStringResource {
        r("invite_room_now", "There's room now. Tap Join to try again.")
    }

    /// Show a QR code or send a link
    public static var inviteSettingsHelp: LocalizedStringResource {
        r("invite_settings_help", "Show a QR code or send a link")
    }

    /// Or share the code
    public static var inviteOrShareCode: LocalizedStringResource {
        r("invite_or_share_code", "Or share the code")
    }

    /// Ask them to scan this with their camera
    public static var inviteScanHint: LocalizedStringResource {
        r("invite_scan_hint", "Ask them to scan this with their camera")
    }

    /// QR code to join %@
    public static func inviteQRLabel(_ a0: String) -> LocalizedStringResource {
        r("invite_qr_label", "QR code to join \(a0)")
    }

    /// Getting it ready
    public static var invitePreparing: LocalizedStringResource {
        r("invite_preparing", "Getting it ready")
    }

    /// Tap for a new code
    public static var inviteTapForNew: LocalizedStringResource {
        r("invite_tap_for_new", "Tap for a new code")
    }

    /// Joined!
    public static var inviteJoinedPop: LocalizedStringResource {
        r("invite_joined_pop", "Joined!")
    }

    /// Changes in
    public static var inviteChangesIn: LocalizedStringResource {
        r("invite_changes_in", "Changes in")
    }

    /// How many people can join
    public static var inviteUsesTitle: LocalizedStringResource {
        r("invite_uses_title", "How many people can join")
    }

    /// 1
    public static var inviteLimitOne: LocalizedStringResource {
        r("invite_limit_one", "1")
    }

    /// 3
    public static var inviteLimitThree: LocalizedStringResource {
        r("invite_limit_three", "3")
    }

    /// 5
    public static var inviteLimitFive: LocalizedStringResource {
        r("invite_limit_five", "5")
    }

    /// Anyone
    public static var inviteLimitAnyone: LocalizedStringResource {
        r("invite_limit_anyone", "Anyone")
    }

    /// %1$@ of %2$@ joined
    public static func inviteJoinedOf(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("invite_joined_of", "\(a0) of \(a1) joined")
    }

    /// %@ joined
    public static func inviteJoinedCount(_ a0: String) -> LocalizedStringResource {
        r("invite_joined_count", "\(a0) joined")
    }

    /// Share link
    public static var inviteShareLink: LocalizedStringResource {
        r("invite_share_link", "Share link")
    }

    /// Join our home “%1$@” on NestZone: %2$@
    public static func inviteShareMessage(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("invite_share_message", "Join our home “\(a0)” on NestZone: \(a1)")
    }

    /// Join %@?
    public static func inviteJoinTitle(_ a0: String) -> LocalizedStringResource {
        r("invite_join_title", "Join \(a0)?")
    }

    /// %@ invited you
    public static func inviteJoinInvitedBy(_ a0: String) -> LocalizedStringResource {
        r("invite_join_invited_by", "\(a0) invited you")
    }

    /// %@ people live here
    public static func inviteJoinMembers(_ a0: String) -> LocalizedStringResource {
        r("invite_join_members", "\(a0) people live here")
    }

    /// Join
    public static var inviteJoinButton: LocalizedStringResource {
        r("invite_join_button", "Join")
    }

    /// Not now
    public static var inviteNotNow: LocalizedStringResource {
        r("invite_not_now", "Not now")
    }

    /// You're in!
    public static var inviteJoinedSuccess: LocalizedStringResource {
        r("invite_joined_success", "You're in!")
    }

    /// This invite has expired
    public static var inviteStateExpired: LocalizedStringResource {
        r("invite_state_expired", "This invite has expired")
    }

    /// This invite has been used up
    public static var inviteStateFull: LocalizedStringResource {
        r("invite_state_full", "This invite has been used up")
    }

    /// This invite was cancelled
    public static var inviteStateRevoked: LocalizedStringResource {
        r("invite_state_revoked", "This invite was cancelled")
    }

    /// We can't find this invite
    public static var inviteStateInvalid: LocalizedStringResource {
        r("invite_state_invalid", "We can't find this invite")
    }

    /// Ask for a new invite
    public static var inviteAskForNew: LocalizedStringResource {
        r("invite_ask_for_new", "Ask for a new invite")
    }

    /// Got it
    public static var inviteGotIt: LocalizedStringResource {
        r("invite_got_it", "Got it")
    }

    /// Try again
    public static var inviteTryAgain: LocalizedStringResource {
        r("invite_try_again", "Try again")
    }

    /// Invite link or code
    public static var joinHomeLinkOrCodeLabel: LocalizedStringResource {
        r("join_home_link_or_code_label", "Invite link or code")
    }

    /// Scan QR code
    public static var joinScanButton: LocalizedStringResource {
        r("join_scan_button", "Scan QR code")
    }

    /// Point the camera at the invite's QR code
    public static var joinScanHint: LocalizedStringResource {
        r("join_scan_hint", "Point the camera at the invite's QR code")
    }

    /// Scanning isn't available on this device. Paste the link or type the code instead.
    public static var joinScanUnavailable: LocalizedStringResource {
        r("join_scan_unavailable", "Scanning isn't available on this device. Paste the link or type the code instead.")
    }

    /// Camera access is off. You can turn it on in Settings, or paste the link instead.
    public static var joinScanDenied: LocalizedStringResource {
        r("join_scan_denied", "Camera access is off. You can turn it on in Settings, or paste the link instead.")
    }

    /// That's not a NestZone invite
    public static var joinScanWrong: LocalizedStringResource {
        r("join_scan_wrong", "That's not a NestZone invite")
    }

    /// Sign in to join your invite
    public static var authPendingInvite: LocalizedStringResource {
        r("auth_pending_invite", "Sign in to join your invite")
    }

    /// Find a time
    public static var calendarPlusFindTime: LocalizedStringResource {
        r("calendar_plus_find_time", "Find a time")
    }

    /// When suits everyone?
    public static var calendarPlusPoll: LocalizedStringResource {
        r("calendar_plus_poll", "When suits everyone?")
    }

    /// I'm away
    public static var calendarPlusAway: LocalizedStringResource {
        r("calendar_plus_away", "I'm away")
    }

    /// Who's coming?
    public static var findTimeWho: LocalizedStringResource {
        r("find_time_who", "Who's coming?")
    }

    /// How long?
    public static var findTimeLength: LocalizedStringResource {
        r("find_time_length", "How long?")
    }

    /// No time when everyone is free in the next two weeks.
    public static var findTimeNone: LocalizedStringResource {
        r("find_time_none", "No time when everyone is free in the next two weeks.")
    }

    /// %@ doesn't share a calendar, so they're not counted.
    public static func findTimeUnknown(_ a0: String) -> LocalizedStringResource {
        r("find_time_unknown", "\(a0) doesn't share a calendar, so they're not counted.")
    }

    /// Yes
    public static var pollYes: LocalizedStringResource {
        r("poll_yes", "Yes")
    }

    /// Maybe
    public static var pollMaybe: LocalizedStringResource {
        r("poll_maybe", "Maybe")
    }

    /// No
    public static var pollNo: LocalizedStringResource {
        r("poll_no", "No")
    }

    /// %lld yes · %lld maybe · %lld no
    public static func pollTally(_ a0: Int, _ a1: Int, _ a2: Int) -> LocalizedStringResource {
        r("poll_tally", "\(a0) yes · \(a1) maybe · \(a2) no")
    }

    /// %lld of %lld have answered
    public static func pollAnswered(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("poll_answered", "\(a0) of \(a1) have answered")
    }

    /// Best fit
    public static var pollBest: LocalizedStringResource {
        r("poll_best", "Best fit")
    }

    /// Pick this time
    public static var pollPick: LocalizedStringResource {
        r("poll_pick", "Pick this time")
    }

    /// It's set
    public static var pollSet: LocalizedStringResource {
        r("poll_set", "It's set")
    }

    /// This poll is gone.
    public static var pollGone: LocalizedStringResource {
        r("poll_gone", "This poll is gone.")
    }

    /// Delete this poll?
    public static var pollDeleteTitle: LocalizedStringResource {
        r("poll_delete_title", "Delete this poll?")
    }

    /// Everyone's answers go with it.
    public static var pollDeleteMessage: LocalizedStringResource {
        r("poll_delete_message", "Everyone's answers go with it.")
    }

    /// What's it for?
    public static var pollTitlePlaceholder: LocalizedStringResource {
        r("poll_title_placeholder", "What's it for?")
    }

    /// Add a time
    public static var pollAddTime: LocalizedStringResource {
        r("poll_add_time", "Add a time")
    }

    /// Ask the house
    public static var pollSend: LocalizedStringResource {
        r("poll_send", "Ask the house")
    }

    /// Propose times
    public static var pollComposerTitle: LocalizedStringResource {
        r("poll_composer_title", "Propose times")
    }

    /// Let the house vote on a time
    public static var pollQuietRow: LocalizedStringResource {
        r("poll_quiet_row", "Let the house vote on a time")
    }

    /// From
    public static var awayFrom: LocalizedStringResource {
        r("away_from", "From")
    }

    /// Until
    public static var awayTo: LocalizedStringResource {
        r("away_to", "Until")
    }

    /// Note (optional)
    public static var awayNote: LocalizedStringResource {
        r("away_note", "Note (optional)")
    }

    /// Mark me away
    public static var awaySave: LocalizedStringResource {
        r("away_save", "Mark me away")
    }

    /// Your trips
    public static var awayYours: LocalizedStringResource {
        r("away_yours", "Your trips")
    }

    /// I'm back
    public static var awayBack: LocalizedStringResource {
        r("away_back", "I'm back")
    }

    /// Hand these on?
    public static var awayHandOnTitle: LocalizedStringResource {
        r("away_hand_on_title", "Hand these on?")
    }

    /// Chores due while you're away: %lld
    public static func awayHandOnBody(_ a0: Int) -> LocalizedStringResource {
        r("away_hand_on_body", "Chores due while you're away: \(a0)")
    }

    /// Give to…
    public static var awayHandOnChoose: LocalizedStringResource {
        r("away_hand_on_choose", "Give to…")
    }

    /// Keep them
    public static var awayHandOnSkip: LocalizedStringResource {
        r("away_hand_on_skip", "Keep them")
    }

    /// %@ is away till %@
    public static func awayLine(_ a0: String, _ a1: String) -> LocalizedStringResource {
        r("away_line", "\(a0) is away till \(a1)")
    }

    /// Home for dinner?
    public static var presenceTitle: LocalizedStringResource {
        r("presence_title", "Home for dinner?")
    }

    /// Home
    public static var presenceHome: LocalizedStringResource {
        r("presence_home", "Home")
    }

    /// Late
    public static var presenceLate: LocalizedStringResource {
        r("presence_late", "Late")
    }

    /// Out
    public static var presenceOut: LocalizedStringResource {
        r("presence_out", "Out")
    }

    /// %lld for dinner
    public static func presenceCount(_ a0: Int) -> LocalizedStringResource {
        r("presence_count", "\(a0) for dinner")
    }

    /// %lld haven't said
    public static func presenceWaiting(_ a0: Int) -> LocalizedStringResource {
        r("presence_waiting", "\(a0) haven't said")
    }

    /// %@ is busy then
    public static func clashBusy(_ a0: String) -> LocalizedStringResource {
        r("clash_busy", "\(a0) is busy then")
    }

    /// %@ has another event then
    public static func clashEvent(_ a0: String) -> LocalizedStringResource {
        r("clash_event", "\(a0) has another event then")
    }

    /// %@ is away
    public static func clashAway(_ a0: String) -> LocalizedStringResource {
        r("clash_away", "\(a0) is away")
    }

    /// %lld people can't make it then
    public static func clashMany(_ a0: Int) -> LocalizedStringResource {
        r("clash_many", "\(a0) people can't make it then")
    }

    /// Someone
    public static var clashSomeone: LocalizedStringResource {
        r("clash_someone", "Someone")
    }

    /// Shows once someone has answered, or someone is away
    public static var customizeAutoPresence: LocalizedStringResource {
        r("customize_auto_presence", "Shows once someone has answered or is away, and in the afternoon so you can answer")
    }

    /// Sunday digest
    public static var notifTopicHomeDigest: LocalizedStringResource {
        r("notif_topic_home_digest", "Sunday digest")
    }

    /// Sunday evening: a short look at the week ahead. Part of Plus.
    public static var notifDigestFooter: LocalizedStringResource {
        r("notif_digest_footer", "Sunday evening: a short look at the week ahead. Part of Plus.")
    }

    /// Someone's out shopping
    public static var notifTopicShoppingTrip: LocalizedStringResource {
        r("notif_topic_shopping_trip", "Someone's out shopping")
    }

    /// Tonight on your Lock Screen
    public static var notifTopicTonightLive: LocalizedStringResource {
        r("notif_topic_tonight_live", "Tonight on your Lock Screen")
    }

    /// Shopping trips, movie nights and tonight's plan can also show as Live Activities on your Lock Screen. You can switch them off in the Settings app.
    public static var notifLiveFooter: LocalizedStringResource {
        r("notif_live_footer", "Shopping trips, movie nights and tonight's plan can also show as Live Activities on your Lock Screen. You can switch them off in the Settings app.")
    }

    /// Planning the week is part of Plus
    public static var paywallTitleMealPlanning: LocalizedStringResource {
        r("paywall_title_meal_planning", "Planning the week is part of Plus")
    }

    /// Importing recipes is part of Plus
    public static var paywallTitleRecipeImport: LocalizedStringResource {
        r("paywall_title_recipe_import", "Importing recipes is part of Plus")
    }

    /// Find a time that works
    public static var plusFeatureFindTimeTitle: LocalizedStringResource {
        r("plus_feature_find_time_title", "Find a time that works")
    }

    /// See when everyone is free, or let the house vote on a few times.
    public static var plusFeatureFindTimeText: LocalizedStringResource {
        r("plus_feature_find_time_text", "See when everyone is free, or let the house vote on a few times.")
    }

    /// Home for dinner?
    public static var plusFeatureHomeDinnerTitle: LocalizedStringResource {
        r("plus_feature_home_dinner_title", "Home for dinner?")
    }

    /// Everyone answers with a tap, so you know how many to cook for.
    public static var plusFeatureHomeDinnerText: LocalizedStringResource {
        r("plus_feature_home_dinner_text", "Everyone answers with a tap, so you know how many to cook for.")
    }

    /// Away, and heads-ups
    public static var plusFeatureAwayTitle: LocalizedStringResource {
        r("plus_feature_away_title", "Away, and heads-ups")
    }

    /// Mark the days you're away, and get a heads-up when a time clashes with someone's day.
    public static var plusFeatureAwayText: LocalizedStringResource {
        r("plus_feature_away_text", "Mark the days you're away, and get a heads-up when a time clashes with someone's day.")
    }

    // MARK: - Recipes: cookbook, browser, Dinner Plus

    /// This week
    public static var dinnerWeekTitle: LocalizedStringResource {
        r("dinner_week_title", "This week")
    }

    /// Add the week's ingredients
    public static var dinnerWeekShopButton: LocalizedStringResource {
        r("dinner_week_shop_button", "Add the week's ingredients")
    }

    /// No recipes planned this week yet.
    public static var dinnerWeekShopNothing: LocalizedStringResource {
        r("dinner_week_shop_nothing", "No recipes planned this week yet.")
    }

    /// Added %lld · %lld already on the list · %lld recipes
    public static func dinnerWeekShopDone(_ a0: Int, _ a1: Int, _ a2: Int) -> LocalizedStringResource {
        r("dinner_week_shop_done", "Added \(a0) · \(a1) already on the list · \(a2) recipes")
    }

    /// Plan
    public static var dinnerWeekEmpty: LocalizedStringResource {
        r("dinner_week_empty", "Plan")
    }

    /// By %@
    public static func recipesOriginBy(_ a0: String) -> LocalizedStringResource {
        r("recipes_origin_by", "By \(a0)")
    }

    /// Written by us
    public static var recipesOriginOwn: LocalizedStringResource {
        r("recipes_origin_own", "Written by us")
    }

    /// From Explore
    public static var recipesOriginExplore: LocalizedStringResource {
        r("recipes_origin_explore", "From Explore")
    }

    /// From the web
    public static var recipesOriginWeb: LocalizedStringResource {
        r("recipes_origin_web", "From the web")
    }

    /// Our cookbook
    public static var recipesTabCookbook: LocalizedStringResource {
        r("recipes_tab_cookbook", "Our cookbook")
    }

    /// All
    public static var recipesFilterAll: LocalizedStringResource {
        r("recipes_filter_all", "All")
    }

    /// Written by us
    public static var recipesFilterOwn: LocalizedStringResource {
        r("recipes_filter_own", "Written by us")
    }

    /// Saved
    public static var recipesFilterSaved: LocalizedStringResource {
        r("recipes_filter_saved", "Saved")
    }

    /// Imported
    public static var recipesFilterImported: LocalizedStringResource {
        r("recipes_filter_imported", "Imported")
    }

    /// Write a recipe
    public static var recipesAddWrite: LocalizedStringResource {
        r("recipes_add_write", "Write a recipe")
    }

    /// Find on the web
    public static var recipesAddFindOnWeb: LocalizedStringResource {
        r("recipes_add_find_on_web", "Find on the web")
    }

    /// Save to our cookbook
    public static var recipesSaveToCookbook: LocalizedStringResource {
        r("recipes_save_to_cookbook", "Save to our cookbook")
    }

    /// Find on the web
    public static var recipesBrowserTitle: LocalizedStringResource {
        r("recipes_browser_title", "Find on the web")
    }

    /// Sites
    public static var recipesBrowserSites: LocalizedStringResource {
        r("recipes_browser_sites", "Sites")
    }

    /// Browse a recipe site and add the one you like to your cookbook.
    public static var recipesBrowserIntro: LocalizedStringResource {
        r("recipes_browser_intro", "Browse a recipe site and add the one you like to your cookbook.")
    }

    /// Our sites
    public static var recipesBrowserOurSites: LocalizedStringResource {
        r("recipes_browser_our_sites", "Our sites")
    }

    /// Suggested
    public static var recipesBrowserSuggested: LocalizedStringResource {
        r("recipes_browser_suggested", "Suggested")
    }

    /// Paste a site's address
    public static var recipesBrowserAddField: LocalizedStringResource {
        r("recipes_browser_add_field", "Paste a site's address")
    }

    /// Add a site
    public static var recipesBrowserAddButton: LocalizedStringResource {
        r("recipes_browser_add_button", "Add a site")
    }

    /// Remove site
    public static var recipesBrowserRemoveSite: LocalizedStringResource {
        r("recipes_browser_remove_site", "Remove site")
    }

    /// No recipe on this page
    public static var recipesBrowserNoRecipe: LocalizedStringResource {
        r("recipes_browser_no_recipe", "No recipe on this page")
    }

    /// Forward
    public static var recipesBrowserForward: LocalizedStringResource {
        r("recipes_browser_forward", "Forward")
    }

    /// Add to our recipes
    public static var recipesBrowserAddToRecipes: LocalizedStringResource {
        r("recipes_browser_add_to_recipes", "Add to our recipes")
    }

    /// From a link
    public static var recipesComposeLinkHeader: LocalizedStringResource {
        r("recipes_compose_link_header", "From a link")
    }

    /// Paste a recipe link
    public static var recipesComposeLinkField: LocalizedStringResource {
        r("recipes_compose_link_field", "Paste a recipe link")
    }

    /// Import
    public static var recipesComposeLinkButton: LocalizedStringResource {
        r("recipes_compose_link_button", "Import")
    }

    /// From a cookbook page
    public static var recipesScanHeader: LocalizedStringResource {
        r("recipes_scan_header", "From a cookbook page")
    }

    /// Scan a cookbook page
    public static var recipesScanButton: LocalizedStringResource {
        r("recipes_scan_button", "Scan a cookbook page")
    }

    /// Scan with the camera
    public static var recipesScanCamera: LocalizedStringResource {
        r("recipes_scan_camera", "Scan with the camera")
    }

    /// Choose photos
    public static var recipesScanLibrary: LocalizedStringResource {
        r("recipes_scan_library", "Choose photos")
    }

    /// Reading the page…
    public static var recipesScanReading: LocalizedStringResource {
        r("recipes_scan_reading", "Reading the page…")
    }

    /// The page is read on your phone. Check every line before you save.
    public static var recipesScanFooter: LocalizedStringResource {
        r("recipes_scan_footer", "The page is read on your phone. Check every line before you save.")
    }

    /// Read from a scanned page. Check it over before you save.
    public static var recipesScanFromPage: LocalizedStringResource {
        r("recipes_scan_from_page", "Read from a scanned page. Check it over before you save.")
    }

    /// Use the photo from the page
    public static var recipesComposeWebPhoto: LocalizedStringResource {
        r("recipes_compose_web_photo", "Use the photo from the page")
    }

    /// Use the page as the recipe photo
    public static var recipesScanUsePhoto: LocalizedStringResource {
        r("recipes_scan_use_photo", "Use the page as the recipe photo")
    }

    /// Off by default. A page is not a picture of the dish.
    public static var recipesScanUsePhotoHint: LocalizedStringResource {
        r("recipes_scan_use_photo_hint", "Off by default. A page is not a picture of the dish.")
    }

    /// Couldn't find a recipe on that page. Try again in good light, flat and straight on.
    public static var recipesScanNothing: LocalizedStringResource {
        r("recipes_scan_nothing", "Couldn't find a recipe on that page. Try again in good light, flat and straight on.")
    }

    /// Page read: %lld ingredients and %lld steps. Check them before you save.
    public static func recipesScanDone(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("recipes_scan_done", "Page read: \(a0) ingredients and \(a1) steps. Check them before you save.")
    }

    /// Replace what you've written?
    public static var recipesScanReplaceTitle: LocalizedStringResource {
        r("recipes_scan_replace_title", "Replace what you've written?")
    }

    /// The scanned page replaces the title, ingredients and steps in this form.
    public static var recipesScanReplaceMessage: LocalizedStringResource {
        r("recipes_scan_replace_message", "The scanned page replaces the title, ingredients and steps in this form.")
    }

    /// Replace
    public static var recipesScanReplaceConfirm: LocalizedStringResource {
        r("recipes_scan_replace_confirm", "Replace")
    }

    /// From %@. Check it over before you save.
    public static func recipesComposeFromSource(_ a0: String) -> LocalizedStringResource {
        r("recipes_compose_from_source", "From \(a0). Check it over before you save.")
    }

    /// Tick what you already have. The rest can go on the shopping list.
    public static var recipesDetailTickHint: LocalizedStringResource {
        r("recipes_detail_tick_hint", "Tick what you already have. The rest can go on the shopping list.")
    }

    /// Fewer servings
    public static var recipesDetailFewer: LocalizedStringResource {
        r("recipes_detail_fewer", "Fewer servings")
    }

    /// More servings
    public static var recipesDetailMore: LocalizedStringResource {
        r("recipes_detail_more", "More servings")
    }

    /// From who's home for dinner tonight
    public static var recipesDetailServingsFromHome: LocalizedStringResource {
        r("recipes_detail_servings_from_home", "From who's home for dinner tonight")
    }

    /// The screen stays on while you cook
    public static var recipesCookingScreenOn: LocalizedStringResource {
        r("recipes_cooking_screen_on", "The screen stays on while you cook")
    }

    /// Enjoy your meal!
    public static var recipesCookingEnjoy: LocalizedStringResource {
        r("recipes_cooking_enjoy", "Enjoy your meal!")
    }

    /// Done
    public static var recipesCookingDone: LocalizedStringResource {
        r("recipes_cooking_done", "Done")
    }

    /// From step %lld
    public static func recipesTimerFromStep(_ a0: Int) -> LocalizedStringResource {
        r("recipes_timer_from_step", "From step \(a0)")
    }

    /// That doesn't look like a website address.
    public static var refusalSiteInvalid: LocalizedStringResource {
        r("refusal_site_invalid", "That doesn't look like a website address.")
    }

    /// That site can't be added.
    public static var refusalSiteBlocked: LocalizedStringResource {
        r("refusal_site_blocked", "That site can't be added.")
    }

    /// That site doesn't seem to have recipes.
    public static var refusalSiteNoRecipe: LocalizedStringResource {
        r("refusal_site_no_recipe", "That site doesn't seem to have recipes.")
    }

    /// You've added as many sites as fit. Remove one first.
    public static var refusalSiteLimit: LocalizedStringResource {
        r("refusal_site_limit", "You've added as many sites as fit. Remove one first.")
    }

    /// Too many tries just now. Give it a minute.
    public static var refusalRateLimited: LocalizedStringResource {
        r("refusal_rate_limited", "Too many tries just now. Give it a minute.")
    }

    /// That site doesn't allow importing.
    public static var refusalImportBlocked: LocalizedStringResource {
        r("refusal_import_blocked", "That site doesn't allow importing.")
    }

    /// Couldn't read that page. Try again in a bit.
    public static var refusalImportFailed: LocalizedStringResource {
        r("refusal_import_failed", "Couldn't read that page. Try again in a bit.")
    }

    /// No recipe on that page.
    public static var refusalImportNoRecipe: LocalizedStringResource {
        r("refusal_import_no_recipe", "No recipe on that page.")
    }

    /// %lld home for dinner
    public static func dinnerEatingAtHome(_ a0: Int) -> LocalizedStringResource {
        r("dinner_eating_at_home", "\(a0) home for dinner")
    }

    /// Plan the week
    public static var plusFeatureMealPlanTitle: LocalizedStringResource {
        r("plus_feature_meal_plan_title", "Plan the week")
    }

    /// Plan dinners more than a day ahead, and put the week's ingredients on the shopping list in one tap.
    public static var plusFeatureMealPlanText: LocalizedStringResource {
        r("plus_feature_meal_plan_text", "Plan dinners more than a day ahead, and put the week's ingredients on the shopping list in one tap.")
    }

    /// Recipes from the web
    public static var plusFeatureRecipeImportTitle: LocalizedStringResource {
        r("plus_feature_recipe_import_title", "Recipes from the web")
    }

    /// Browse recipe sites in the app and add a recipe to your cookbook with one tap.
    public static var plusFeatureRecipeImportText: LocalizedStringResource {
        r("plus_feature_recipe_import_text", "Browse recipe sites in the app and add a recipe to your cookbook with one tap.")
    }

    // MARK: Swipe deck (Movie night and dinner)

    /// %1$lld of %2$lld
    public static func deckPosition(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("deck_position", "\(a0) of \(a1)")
    }

    /// YES
    public static var movienightStampYes: LocalizedStringResource {
        r("movienight_stamp_yes", "YES")
    }

    /// NOPE
    public static var movienightStampNo: LocalizedStringResource {
        r("movienight_stamp_no", "NOPE")
    }

    /// YUM
    public static var dinnerStampYes: LocalizedStringResource {
        r("dinner_stamp_yes", "YUM")
    }

    /// NAH
    public static var dinnerStampNo: LocalizedStringResource {
        r("dinner_stamp_no", "NAH")
    }

    /// Would eat
    public static var dinnerWouldEat: LocalizedStringResource {
        r("dinner_would_eat", "Would eat")
    }

    /// Dish %1$lld of %2$lld
    public static func dinnerPositionLabel(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        r("dinner_position_label", "Dish \(a0) of \(a1)")
    }

    /// It's a match!
    public static var deckMatchTitle: LocalizedStringResource {
        r("deck_match_title", "It's a match!")
    }

    /// Keep swiping
    public static var deckMatchKeepSwiping: LocalizedStringResource {
        r("deck_match_keep_swiping", "Keep swiping")
    }

    /// See the film
    public static var deckMatchOpenFilm: LocalizedStringResource {
        r("deck_match_open_film", "See the film")
    }

    /// Everyone's up for it.
    public static var deckMatchDinnerHint: LocalizedStringResource {
        r("deck_match_dinner_hint", "Everyone's up for it.")
    }
}
