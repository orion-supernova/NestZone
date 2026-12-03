// Money waves 2 and 3: expense page, composer extras, charts, export, requests.
import Foundation

extension L10n {
    private static func m(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// This expense is gone
    public static var mpGoneTitle: LocalizedStringResource {
        m("mp_gone_title", "This expense is gone")
    }

    /// Somebody removed it from the house.
    public static var mpGoneMessage: LocalizedStringResource {
        m("mp_gone_message", "Somebody removed it from the house.")
    }

    /// Paid by
    public static var mpPaidBy: LocalizedStringResource {
        m("mp_paid_by", "Paid by")
    }

    /// The split
    public static var mpSplit: LocalizedStringResource {
        m("mp_split", "The split")
    }

    /// On the receipt
    public static var mpLines: LocalizedStringResource {
        m("mp_lines", "On the receipt")
    }

    /// Unnamed line
    public static var mpLineUnnamed: LocalizedStringResource {
        m("mp_line_unnamed", "Unnamed line")
    }

    /// Shared by everyone
    public static var mpSharedByAll: LocalizedStringResource {
        m("mp_shared_by_all", "Shared by everyone")
    }

    /// Receipts
    public static var mpReceipts: LocalizedStringResource {
        m("mp_receipts", "Receipts")
    }

    /// Add a photo
    public static var mpAddReceipt: LocalizedStringResource {
        m("mp_add_receipt", "Add a photo")
    }

    /// Scan a receipt
    public static var mpScan: LocalizedStringResource {
        m("mp_scan", "Scan a receipt")
    }

    /// Receipt {0} of {1}
    public static func mpReceiptOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        m("mp_receipt_of", "Receipt \(a0) of \(a1)")
    }

    /// From a shopping trip
    public static var mpTrip: LocalizedStringResource {
        m("mp_trip", "From a shopping trip")
    }

    /// Removed from the list
    public static var mpTripGone: LocalizedStringResource {
        m("mp_trip_gone", "Removed from the list")
    }

    /// Paid for things from the list
    public static var mpFromTrip: LocalizedStringResource {
        m("mp_from_trip", "Paid for things from the list")
    }

    /// Repeat
    public static var mpRepeat: LocalizedStringResource {
        m("mp_repeat", "Repeat")
    }

    /// Never
    public static var mpNever: LocalizedStringResource {
        m("mp_never", "Never")
    }

    /// Make it repeat
    public static var mpMakeRepeat: LocalizedStringResource {
        m("mp_make_repeat", "Make it repeat")
    }

    /// Every week
    public static var mpEveryWeek: LocalizedStringResource {
        m("mp_every_week", "Every week")
    }

    /// Every month
    public static var mpEveryMonth: LocalizedStringResource {
        m("mp_every_month", "Every month")
    }

    /// Every year
    public static var mpEveryYear: LocalizedStringResource {
        m("mp_every_year", "Every year")
    }

    /// Next on {0}
    public static func mpNextOn(_ a0: String) -> LocalizedStringResource {
        m("mp_next_on", "Next on \(a0)")
    }

    /// {0}, next on {1}
    public static func mpCycleNext(_ a0: String, _ a1: String) -> LocalizedStringResource {
        m("mp_cycle_next", "\(a0), next on \(a1)")
    }

    /// Paused
    public static var mpPaused: LocalizedStringResource {
        m("mp_paused", "Paused")
    }

    /// Pause
    public static var mpPause: LocalizedStringResource {
        m("mp_pause", "Pause")
    }

    /// Resume
    public static var mpResume: LocalizedStringResource {
        m("mp_resume", "Resume")
    }

    /// Stop repeating
    public static var mpStopRepeating: LocalizedStringResource {
        m("mp_stop_repeating", "Stop repeating")
    }

    /// More
    public static var mpMore: LocalizedStringResource {
        m("mp_more", "More")
    }

    /// For an event
    public static var mpEventLink: LocalizedStringResource {
        m("mp_event_link", "For an event")
    }

    /// For a problem
    public static var mpIssueLink: LocalizedStringResource {
        m("mp_issue_link", "For a problem")
    }

    /// Comments
    public static var mpComments: LocalizedStringResource {
        m("mp_comments", "Comments")
    }

    /// No comments yet. Say what this was for.
    public static var mpNoComments: LocalizedStringResource {
        m("mp_no_comments", "No comments yet. Say what this was for.")
    }

    /// Add a comment
    public static var mpCommentPlaceholder: LocalizedStringResource {
        m("mp_comment_placeholder", "Add a comment")
    }

    /// Editing your comment
    public static var mpEditingComment: LocalizedStringResource {
        m("mp_editing_comment", "Editing your comment")
    }

    /// Delete this expense?
    public static var mpDeleteTitle: LocalizedStringResource {
        m("mp_delete_title", "Delete this expense?")
    }

    /// It leaves the balances and everyone's share.
    public static var mpDeleteMessage: LocalizedStringResource {
        m("mp_delete_message", "It leaves the balances and everyone's share.")
    }

    /// Has a receipt
    public static var mpHasReceipt: LocalizedStringResource {
        m("mp_has_receipt", "Has a receipt")
    }

    /// {0} comments
    public static func mpHasComments(_ a0: Int) -> LocalizedStringResource {
        m("mp_has_comments", "\(a0) comments")
    }

    /// What the payers put in must add up to the total.
    public static var mpPayersMismatch: LocalizedStringResource {
        m("mp_payers_mismatch", "What the payers put in must add up to the total.")
    }

    /// Several people paid
    public static var mpSeveralPayers: LocalizedStringResource {
        m("mp_several_payers", "Several people paid")
    }

    /// The person chosen as payer covers what is left.
    public static var mpPayersHint: LocalizedStringResource {
        m("mp_payers_hint", "The person chosen as payer covers what is left.")
    }

    /// Split by receipt lines
    public static var mpSplitByLines: LocalizedStringResource {
        m("mp_split_by_lines", "Split by receipt lines")
    }

    /// Tap who had what
    public static var mpSplitByLinesHint: LocalizedStringResource {
        m("mp_split_by_lines_hint", "Tap who had what")
    }

    /// What nobody took is shared like the rest.
    public static var mpLinesRest: LocalizedStringResource {
        m("mp_lines_rest", "What nobody took is shared like the rest.")
    }

    /// Split by who was home
    public static var mpSplitByHome: LocalizedStringResource {
        m("mp_split_by_home", "Split by who was home")
    }

    /// Days people marked as away count for less.
    public static var mpSplitByHomeHint: LocalizedStringResource {
        m("mp_split_by_home_hint", "Days people marked as away count for less.")
    }

    /// Split by days away
    public static var mpSplitByAway: LocalizedStringResource {
        m("mp_split_by_away", "Split by days away")
    }

    /// Each payment counts the days people were home.
    public static var mpSplitByAwayHint: LocalizedStringResource {
        m("mp_split_by_away_hint", "Each payment counts the days people were home.")
    }

    /// Request money
    public static var mpRequestMoney: LocalizedStringResource {
        m("mp_request_money", "Request money")
    }

    /// Payment request
    public static var mpRequestTitle: LocalizedStringResource {
        m("mp_request_title", "Payment request")
    }

    /// Note (optional)
    public static var mpRequestNote: LocalizedStringResource {
        m("mp_request_note", "Note (optional)")
    }

    /// Send
    public static var mpSend: LocalizedStringResource {
        m("mp_send", "Send")
    }

    /// You asked for
    public static var mpYouAsked: LocalizedStringResource {
        m("mp_you_asked", "You asked for")
    }

    /// Asks you for
    public static var mpAsksYou: LocalizedStringResource {
        m("mp_asks_you", "Asks you for")
    }

    /// Mark as paid
    public static var mpMarkPaid: LocalizedStringResource {
        m("mp_mark_paid", "Mark as paid")
    }

    /// Got it
    public static var mpGotIt: LocalizedStringResource {
        m("mp_got_it", "Got it")
    }

    /// Pay a part
    public static var mpPartPayment: LocalizedStringResource {
        m("mp_part_payment", "Pay a part")
    }

    /// Paid
    public static var mpPaid: LocalizedStringResource {
        m("mp_paid", "Paid")
    }

    /// Cancelled
    public static var mpCancelled: LocalizedStringResource {
        m("mp_cancelled", "Cancelled")
    }

    /// Paid {0} of {1}
    public static func mpPaidOf(_ a0: String, _ a1: String) -> LocalizedStringResource {
        m("mp_paid_of", "Paid \(a0) of \(a1)")
    }

    /// {0} left
    public static func mpLeft(_ a0: String) -> LocalizedStringResource {
        m("mp_left", "\(a0) left")
    }

    /// Charts
    public static var mpChartsTitle: LocalizedStringResource {
        m("mp_charts_title", "Charts")
    }

    /// By category
    public static var mpByCategory: LocalizedStringResource {
        m("mp_by_category", "By category")
    }

    /// By person
    public static var mpByPerson: LocalizedStringResource {
        m("mp_by_person", "By person")
    }

    /// {0} months
    public static func mpMonthsCount(_ a0: Int) -> LocalizedStringResource {
        m("mp_months_count", "\(a0) months")
    }

    /// spent in {0} months
    public static func mpTotalInMonths(_ a0: Int) -> LocalizedStringResource {
        m("mp_total_in_months", "spent in \(a0) months")
    }

    /// Only the newest expenses are counted.
    public static var mpChartTruncated: LocalizedStringResource {
        m("mp_chart_truncated", "Only the newest expenses are counted.")
    }

    /// Could not load this
    public static var mpChartsFailedTitle: LocalizedStringResource {
        m("mp_charts_failed_title", "Could not load this")
    }

    /// Check your connection and open it again.
    public static var mpChartsFailedMessage: LocalizedStringResource {
        m("mp_charts_failed_message", "Check your connection and open it again.")
    }

    /// See where the money goes
    public static var mpChartsLockedTitle: LocalizedStringResource {
        m("mp_charts_locked_title", "See where the money goes")
    }

    /// Charts by category and by person, month after month, come with Plus.
    public static var mpChartsLockedMessage: LocalizedStringResource {
        m("mp_charts_locked_message", "Charts by category and by person, month after month, come with Plus.")
    }

    /// See Plus
    public static var mpSeePlus: LocalizedStringResource {
        m("mp_see_plus", "See Plus")
    }

    /// Spent on events
    public static var mpEventsSpend: LocalizedStringResource {
        m("mp_events_spend", "Spent on events")
    }

    /// Spent on problems
    public static var mpIssuesSpend: LocalizedStringResource {
        m("mp_issues_spend", "Spent on problems")
    }

    /// Removed
    public static var mpDeletedItem: LocalizedStringResource {
        m("mp_deleted_item", "Removed")
    }

    /// Show in another currency
    public static var mpDisplayCurrency: LocalizedStringResource {
        m("mp_display_currency", "Show in another currency")
    }

    /// Each in its own currency
    public static var mpDisplayOwn: LocalizedStringResource {
        m("mp_display_own", "Each in its own currency")
    }

    /// In {0}
    public static func mpConvertedTitle(_ a0: String) -> LocalizedStringResource {
        m("mp_converted_title", "In \(a0)")
    }

    /// Approximate, using the ECB rate of {0}. You still settle in the original currency.
    public static func mpConvertedNote(_ a0: String) -> LocalizedStringResource {
        m("mp_converted_note", "Approximate, using the ECB rate of \(a0). You still settle in the original currency.")
    }

    /// No exchange rates yet, so these cannot be converted.
    public static var mpConvertedNoRates: LocalizedStringResource {
        m("mp_converted_no_rates", "No exchange rates yet, so these cannot be converted.")
    }

    /// Left out, no rate: {0}
    public static func mpConvertedLeftOut(_ a0: String) -> LocalizedStringResource {
        m("mp_converted_left_out", "Left out, no rate: \(a0)")
    }

    /// Export
    public static var mpExportTitle: LocalizedStringResource {
        m("mp_export_title", "Export")
    }

    /// Exporting the ledger is part of Plus.
    public static var mpExportLocked: LocalizedStringResource {
        m("mp_export_locked", "Exporting the ledger is part of Plus.")
    }

    /// Range
    public static var mpExportRange: LocalizedStringResource {
        m("mp_export_range", "Range")
    }

    /// Currency
    public static var mpExportCurrency: LocalizedStringResource {
        m("mp_export_currency", "Currency")
    }

    /// From
    public static var mpExportFrom: LocalizedStringResource {
        m("mp_export_from", "From")
    }

    /// To
    public static var mpExportTo: LocalizedStringResource {
        m("mp_export_to", "To")
    }

    /// This month
    public static var mpRangeThisMonth: LocalizedStringResource {
        m("mp_range_this_month", "This month")
    }

    /// Last month
    public static var mpRangeLastMonth: LocalizedStringResource {
        m("mp_range_last_month", "Last month")
    }

    /// Last 3 months
    public static var mpRangeThree: LocalizedStringResource {
        m("mp_range_three", "Last 3 months")
    }

    /// This year
    public static var mpRangeYear: LocalizedStringResource {
        m("mp_range_year", "This year")
    }

    /// Pick dates
    public static var mpRangeCustom: LocalizedStringResource {
        m("mp_range_custom", "Pick dates")
    }

    /// Make the files
    public static var mpExportMake: LocalizedStringResource {
        m("mp_export_make", "Make the files")
    }

    /// Ready, {0} lines
    public static func mpExportReady(_ a0: Int) -> LocalizedStringResource {
        m("mp_export_ready", "Ready, \(a0) lines")
    }

    /// Only the newest lines are included.
    public static var mpExportTruncated: LocalizedStringResource {
        m("mp_export_truncated", "Only the newest lines are included.")
    }

    /// Share as a spreadsheet (CSV)
    public static var mpExportCSV: LocalizedStringResource {
        m("mp_export_c_s_v", "Share as a spreadsheet (CSV)")
    }

    /// Share as a PDF
    public static var mpExportPDF: LocalizedStringResource {
        m("mp_export_p_d_f", "Share as a PDF")
    }

    /// Make another
    public static var mpExportAgain: LocalizedStringResource {
        m("mp_export_again", "Make another")
    }

    /// Could not make the files. Try again.
    public static var mpExportFailed: LocalizedStringResource {
        m("mp_export_failed", "Could not make the files. Try again.")
    }

    /// {0} expenses
    public static func mpPdfSpentIn(_ a0: Int) -> LocalizedStringResource {
        m("mp_pdf_spent_in", "\(a0) expenses")
    }

    /// {0} payments between housemates, {1}
    public static func mpPdfPayments(_ a0: Int, _ a1: String) -> LocalizedStringResource {
        m("mp_pdf_payments", "\(a0) payments between housemates, \(a1)")
    }

    /// Where it went
    public static var mpPdfCategories: LocalizedStringResource {
        m("mp_pdf_categories", "Where it went")
    }

    /// Who paid, who owes
    public static var mpPdfPeople: LocalizedStringResource {
        m("mp_pdf_people", "Who paid, who owes")
    }

    /// Paid / their share
    public static var mpPdfPaidShare: LocalizedStringResource {
        m("mp_pdf_paid_share", "Paid / their share")
    }

    /// Every expense
    public static var mpPdfLines: LocalizedStringResource {
        m("mp_pdf_lines", "Every expense")
    }

    /// Only the newest lines are shown.
    public static var mpPdfTruncated: LocalizedStringResource {
        m("mp_pdf_truncated", "Only the newest lines are shown.")
    }

    /// The month in the house
    public static var mpReportTitle: LocalizedStringResource {
        m("mp_report_title", "The month in the house")
    }

    /// Nothing spent yet this month.
    public static var mpReportEmpty: LocalizedStringResource {
        m("mp_report_empty", "Nothing spent yet this month.")
    }

    /// A short report of the month, with who paid most and what ran over budget, comes with Plus.
    public static var mpReportLocked: LocalizedStringResource {
        m("mp_report_locked", "A short report of the month, with who paid most and what ran over budget, comes with Plus.")
    }

    /// {0}% vs last month
    public static func mpReportChange(_ a0: Int) -> LocalizedStringResource {
        m("mp_report_change", "\(a0)% vs last month")
    }

    /// {0} percent more than last month
    public static func mpReportMore(_ a0: Int) -> LocalizedStringResource {
        m("mp_report_more", "\(a0) percent more than last month")
    }

    /// {0} percent less than last month
    public static func mpReportLess(_ a0: Int) -> LocalizedStringResource {
        m("mp_report_less", "\(a0) percent less than last month")
    }

    /// {0} paid the most, {1}
    public static func mpReportPaidMost(_ a0: String, _ a1: String) -> LocalizedStringResource {
        m("mp_report_paid_most", "\(a0) paid the most, \(a1)")
    }

    /// Bills: {0}, {1} together
    public static func mpReportBills(_ a0: Int, _ a1: String) -> LocalizedStringResource {
        m("mp_report_bills", "Bills: \(a0), \(a1) together")
    }

    /// Over budget: {0}
    public static func mpReportOver(_ a0: String) -> LocalizedStringResource {
        m("mp_report_over", "Over budget: \(a0)")
    }

    /// Repeating expenses
    public static var mpRecurringTitle: LocalizedStringResource {
        m("mp_recurring_title", "Repeating expenses")
    }

    /// Nothing repeats yet
    public static var mpRecurringEmptyTitle: LocalizedStringResource {
        m("mp_recurring_empty_title", "Nothing repeats yet")
    }

    /// Open an expense and choose Repeat to make it come back on its own.
    public static var mpRecurringEmptyMessage: LocalizedStringResource {
        m("mp_recurring_empty_message", "Open an expense and choose Repeat to make it come back on its own.")
    }

    /// Saved splits
    public static var mpPresetsTitle: LocalizedStringResource {
        m("mp_presets_title", "Saved splits")
    }

    /// New saved split
    public static var mpPresetsNew: LocalizedStringResource {
        m("mp_presets_new", "New saved split")
    }

    /// Name, like "Just us two"
    public static var mpPresetsName: LocalizedStringResource {
        m("mp_presets_name", "Name, like \"Just us two\"")
    }

    /// No saved splits
    public static var mpPresetsEmptyTitle: LocalizedStringResource {
        m("mp_presets_empty_title", "No saved splits")
    }

    /// Save a way you often split, then pick it in one tap when adding an expense.
    public static var mpPresetsEmptyMessage: LocalizedStringResource {
        m("mp_presets_empty_message", "Save a way you often split, then pick it in one tap when adding an expense.")
    }

    /// Bills due
    public static var mpBillsDue: LocalizedStringResource {
        m("mp_bills_due", "Bills due")
    }

    /// Who paid for it
    public static var mpEventMoney: LocalizedStringResource {
        m("mp_event_money", "Who paid for it")
    }

    /// Who paid what for an event, and who owes whom, comes with Plus.
    public static var mpEventMoneyLocked: LocalizedStringResource {
        m("mp_event_money_locked", "Who paid what for an event, and who owes whom, comes with Plus.")
    }

    /// {0} owes {1} {2}
    public static func mpEventOwes(_ a0: String, _ a1: String, _ a2: String) -> LocalizedStringResource {
        m("mp_event_owes", "\(a0) owes \(a1) \(a2)")
    }

    /// {0} expenses in another currency are not counted here.
    public static func mpEventOtherCurrency(_ a0: Int) -> LocalizedStringResource {
        m("mp_event_other_currency", "\(a0) expenses in another currency are not counted here.")
    }

    /// the receipt photos
    public static var mpPartReceipt: LocalizedStringResource {
        m("mp_part_receipt", "the receipt photos")
    }

    /// the shopping items
    public static var mpPartTrip: LocalizedStringResource {
        m("mp_part_trip", "the shopping items")
    }

    /// the repeat
    public static var mpPartRepeat: LocalizedStringResource {
        m("mp_part_repeat", "the repeat")
    }

    /// Saved, but {0} did not attach. Open the expense to add it again.
    public static func mpSavedPartly(_ a0: String) -> LocalizedStringResource {
        m("mp_saved_partly", "Saved, but \(a0) did not attach. Open the expense to add it again.")
    }

    /// Pay what is left
    public static var mpPayRemaining: LocalizedStringResource {
        m("mp_pay_remaining", "Pay what is left")
    }

    /// {0} more bills
    public static func mpBillsMore(_ a0: Int) -> LocalizedStringResource {
        m("mp_bills_more", "\(a0) more bills")
    }

}
