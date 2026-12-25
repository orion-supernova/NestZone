import Foundation

/// The words the paper lists added: group headings, the problem board's tiles
/// and the little moments.
extension L10n {
    private static func p(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    public static var listsGroupLate: LocalizedStringResource { p("lists_group_late", "Late") }
    public static var listsGroupToday: LocalizedStringResource { p("lists_group_today", "Today") }
    public static var listsGroupLater: LocalizedStringResource { p("lists_group_later", "Later") }
    public static var listsGroupFinished: LocalizedStringResource { p("lists_group_finished", "Finished lately") }
    public static var listsGroupEverything: LocalizedStringResource { p("lists_group_everything", "Everything") }
    public static var listsAllBought: LocalizedStringResource { p("lists_all_bought", "All in the bag!") }
    public static var listsTileOpen: LocalizedStringResource { p("lists_tile_open", "Open") }
    public static var listsTileFixing: LocalizedStringResource { p("lists_tile_fixing", "Being fixed") }
    public static var listsTileNobody: LocalizedStringResource { p("lists_tile_nobody", "Nobody yet") }
    public static var listsSheetFixing: LocalizedStringResource { p("lists_sheet_fixing", "Being fixed") }
    public static var listsSheetNobody: LocalizedStringResource { p("lists_sheet_nobody", "Nobody's job yet") }
    public static var listsRepaired: LocalizedStringResource { p("lists_repaired", "Fixed!") }
}
