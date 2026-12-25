// Money's paper, the scanner and the chats' table.
import Foundation

extension L10n {
    private static func s(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    public static var scanCardTitle: LocalizedStringResource {
        s("scan_card_title", "Scan a receipt or bill")
    }

    public static var scanCardSub: LocalizedStringResource {
        s("scan_card_sub", "Take a photo, we'll split it")
    }

    public static var scanReceipt: LocalizedStringResource {
        s("scan_receipt", "Receipt")
    }

    public static var scanBill: LocalizedStringResource {
        s("scan_bill", "Bill")
    }

    public static var scanFitReceipt: LocalizedStringResource {
        s("scan_fit_receipt", "Fit the whole receipt in the frame")
    }

    public static var scanFitBill: LocalizedStringResource {
        s("scan_fit_bill", "Fit the whole bill in the frame")
    }

    public static var scanReading: LocalizedStringResource {
        s("scan_reading", "Reading it…")
    }

    public static var scanFromPhotos: LocalizedStringResource {
        s("scan_from_photos", "From photos")
    }

    public static var scanTypeIt: LocalizedStringResource {
        s("scan_type_it", "Type it in")
    }

    public static var scanTake: LocalizedStringResource {
        s("scan_take", "Take the photo")
    }

    public static var scanNoCamera: LocalizedStringResource {
        s("scan_no_camera", "No camera here. Pick a photo instead.")
    }

    public static var scanCameraDenied: LocalizedStringResource {
        s("scan_camera_denied", "The camera is off for NestZone. Turn it on in Settings, or pick a photo.")
    }

    public static var scanOpenSettings: LocalizedStringResource {
        s("scan_open_settings", "Open Settings")
    }

    public static var scanOnPhone: LocalizedStringResource {
        s("scan_on_phone", "Read right here on your phone")
    }

    public static var scanReviewTitle: LocalizedStringResource {
        s("scan_review_title", "Check it over")
    }

    public static var scanWeRead: LocalizedStringResource {
        s("scan_we_read", "We read this")
    }

    public static var scanYouType: LocalizedStringResource {
        s("scan_you_type", "Fill it in")
    }

    public static var scanUnread: LocalizedStringResource {
        s("scan_unread", "Couldn't read much of that. Fill in the rest.")
    }

    public static var scanShop: LocalizedStringResource {
        s("scan_shop", "Shop")
    }

    public static var scanFromWho: LocalizedStringResource {
        s("scan_from_who", "Who it's from")
    }

    public static var scanTotal: LocalizedStringResource {
        s("scan_total", "Total")
    }

    public static var scanDate: LocalizedStringResource {
        s("scan_date", "Date")
    }

    public static var scanDue: LocalizedStringResource {
        s("scan_due", "Due date")
    }

    public static var scanDateUnread: LocalizedStringResource {
        s("scan_date_unread", "No date on it, check this one")
    }

    public static var scanDueUnread: LocalizedStringResource {
        s("scan_due_unread", "No due date on it, check this one")
    }

    public static var scanWhoFor: LocalizedStringResource {
        s("scan_who_for", "Who's it for?")
    }

    public static var scanTapChange: LocalizedStringResource {
        s("scan_tap_change", "Tap to change")
    }

    public static var scanShared: LocalizedStringResource {
        s("scan_shared", "Shared")
    }

    public static var scanJustMe: LocalizedStringResource {
        s("scan_just_me", "Just me")
    }

    public static var scanLinesOff: LocalizedStringResource {
        s("scan_lines_off", "The lines don't match the total, so it's split as one sum.")
    }

    public static var scanYourShare: LocalizedStringResource {
        s("scan_your_share", "Your share comes to")
    }

    public static var scanOthersOwe: LocalizedStringResource {
        s("scan_others_owe", "The others owe you")
    }

    public static var scanMonthly: LocalizedStringResource {
        s("scan_monthly", "Comes every month")
    }

    public static var scanRetake: LocalizedStringResource {
        s("scan_retake", "Retake")
    }

    public static var scanAdd: LocalizedStringResource {
        s("scan_add", "Add it")
    }

    public static var scanMore: LocalizedStringResource {
        s("scan_more", "More options")
    }

    public static var scanCategory: LocalizedStringResource {
        s("scan_category", "Category")
    }

    public static var moneyPaidStamp: LocalizedStringResource {
        s("money_paid_stamp", "PAID")
    }

    public static func moneyToPerson(_ a0: String) -> LocalizedStringResource {
        s("money_to_person", "To \(a0), for shared costs")
    }

    public static func moneyFromPerson(_ a0: String) -> LocalizedStringResource {
        s("money_from_person", "From \(a0), for shared costs")
    }

    public static var msgConversations: LocalizedStringResource {
        s("msg_conversations", "Conversations")
    }

    public static var chatEmptyTitle: LocalizedStringResource {
        s("chat_empty_title", "Say hi")
    }

    public static var chatEmptyHint: LocalizedStringResource {
        s("chat_empty_hint", "Nothing here yet. Tap the plane.")
    }

    public static func scanTick(_ a0: Int) -> LocalizedStringResource {
        s("scan_tick_list", "Tick \(a0) things off the shopping list")
    }

    public static var scanLinesOver: LocalizedStringResource {
        s("scan_lines_over", "Your lines come to more than the total. Tap them back or fix the total.")
    }

    public static var scanNeedFields: LocalizedStringResource {
        s("scan_need_fields", "Fill in the name and the total first.")
    }
}
