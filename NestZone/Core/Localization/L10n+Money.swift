// Generated from a string spec; hand-edit freely afterwards.
import Foundation

extension L10n {
    private static func m(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// How to pay me
    public static var moneyPayMeTitle: LocalizedStringResource {
        m("money_pay_me_title", "How to pay me")
    }

    /// IBAN
    public static var moneyPayMeIban: LocalizedStringResource {
        m("money_pay_me_iban", "IBAN")
    }

    /// That IBAN does not look right
    public static var moneyPayMeIbanInvalid: LocalizedStringResource {
        m("money_pay_me_iban_invalid", "That IBAN does not look right")
    }

    /// Name on the account
    public static var moneyPayMeHolder: LocalizedStringResource {
        m("money_pay_me_holder", "Name on the account")
    }

    /// Add the name on the account
    public static var moneyPayMeHolderInvalid: LocalizedStringResource {
        m("money_pay_me_holder_invalid", "Add the name on the account")
    }

    /// Your housemates need it to send the money
    public static var moneyPayMeHolderHint: LocalizedStringResource {
        m("money_pay_me_holder_hint", "Your housemates need it to send the money")
    }

    /// Bank account
    public static var moneyPayMeBankTitle: LocalizedStringResource {
        m("money_pay_me_bank_title", "Bank account")
    }

    /// For euros, a QR code your housemates scan in their bank app is made from this.
    public static var moneyPayMeBankFooter: LocalizedStringResource {
        m("money_pay_me_bank_footer", "For euros, a QR code your housemates scan in their bank app is made from this.")
    }

    /// Payment apps
    public static var moneyPayMeAppsTitle: LocalizedStringResource {
        m("money_pay_me_apps_title", "Payment apps")
    }

    /// Only people in your homes can see this. NestZone never moves money; it just shows your housemates where to send it.
    public static var moneyPayMePrivacy: LocalizedStringResource {
        m("money_pay_me_privacy", "Only people in your homes can see this. NestZone never moves money; it just shows your housemates where to send it.")
    }

    /// Revolut username
    public static var moneyPayMeRevolut: LocalizedStringResource {
        m("money_pay_me_revolut", "Revolut username")
    }

    /// Use just the username, like anna123
    public static var moneyPayMeRevolutInvalid: LocalizedStringResource {
        m("money_pay_me_revolut_invalid", "Use just the username, like anna123")
    }

    /// PayPal.me name
    public static var moneyPayMePaypal: LocalizedStringResource {
        m("money_pay_me_paypal", "PayPal.me name")
    }

    /// Use just the name after paypal.me/
    public static var moneyPayMePaypalInvalid: LocalizedStringResource {
        m("money_pay_me_paypal_invalid", "Use just the name after paypal.me/")
    }

    /// Swish number
    public static var moneyPayMeSwish: LocalizedStringResource {
        m("money_pay_me_swish", "Swish number")
    }

    /// That does not look like a Swish number
    public static var moneyPayMeSwishInvalid: LocalizedStringResource {
        m("money_pay_me_swish_invalid", "That does not look like a Swish number")
    }

    /// Add how to pay me
    public static var moneyPayMeAdd: LocalizedStringResource {
        m("money_pay_me_add", "Add how to pay me")
    }

    /// Tell them how to pay you
    public static var moneyPayMePromptTitle: LocalizedStringResource {
        m("money_pay_me_prompt_title", "Tell them how to pay you")
    }

    /// You are owed money. Add your IBAN or a payment app so the card shows your housemates where to send it.
    public static var moneyPayMePromptText: LocalizedStringResource {
        m("money_pay_me_prompt_text", "You are owed money. Add your IBAN or a payment app so the card shows your housemates where to send it.")
    }

    /// One of those payment details is not valid. Check it and try again.
    public static var refusalInvalidPaymentDetail: LocalizedStringResource {
        m("refusal_invalid_payment_detail", "One of those payment details is not valid. Check it and try again.")
    }

    /// This bill changed while you were looking. Take another look.
    public static var refusalBillChanged: LocalizedStringResource {
        m("refusal_bill_changed", "This bill changed while you were looking. Take another look.")
    }

    /// Mark as paid
    public static var moneyMarkPaid: LocalizedStringResource {
        m("money_mark_paid", "Mark as paid")
    }

    /// I got it
    public static var moneyMarkReceived: LocalizedStringResource {
        m("money_mark_received", "I got it")
    }

    /// Got it
    public static var moneyGotIt: LocalizedStringResource {
        m("money_got_it", "Got it")
    }

    /// You got it
    public static var moneyYouGotIt: LocalizedStringResource {
        m("money_you_got_it", "You got it")
    }

    /// Recorded
    public static var moneyRecorded: LocalizedStringResource {
        m("money_recorded", "Recorded")
    }

    /// Waiting for {0} to confirm
    public static func moneyWaitingFor(_ a0: String) -> LocalizedStringResource {
        m("money_waiting_for", "Waiting for \(a0) to confirm")
    }

    /// {0} got it
    public static func moneyConfirmed(_ a0: String) -> LocalizedStringResource {
        m("money_confirmed", "\(a0) got it")
    }

    /// not confirmed yet
    public static var moneyNotConfirmedYet: LocalizedStringResource {
        m("money_not_confirmed_yet", "not confirmed yet")
    }

    /// {0} says they paid you
    public static func moneySaysPaid(_ a0: String) -> LocalizedStringResource {
        m("money_says_paid", "\(a0) says they paid you")
    }

    /// Nudge
    public static var moneyNudge: LocalizedStringResource {
        m("money_nudge", "Nudge")
    }

    /// Nudged
    public static var moneyNudgeSent: LocalizedStringResource {
        m("money_nudge_sent", "Nudged")
    }

    /// Nudged lately
    public static var moneyNudgeTooSoon: LocalizedStringResource {
        m("money_nudge_too_soon", "Nudged lately")
    }

    /// Nothing owed
    public static var moneyNudgeNothing: LocalizedStringResource {
        m("money_nudge_nothing", "Nothing owed")
    }

    /// How to pay
    public static var moneyHowToPay: LocalizedStringResource {
        m("money_how_to_pay", "How to pay")
    }

    /// Copy IBAN
    public static var moneyCopyIban: LocalizedStringResource {
        m("money_copy_iban", "Copy IBAN")
    }

    /// Copy number
    public static var moneyCopySwish: LocalizedStringResource {
        m("money_copy_swish", "Copy number")
    }

    /// Copied
    public static var moneyCopied: LocalizedStringResource {
        m("money_copied", "Copied")
    }

    /// Show QR
    public static var moneyShowQr: LocalizedStringResource {
        m("money_show_qr", "Show QR")
    }

    /// Hide QR
    public static var moneyHideQr: LocalizedStringResource {
        m("money_hide_qr", "Hide QR")
    }

    /// Scan it in your bank app. The amount is filled in.
    public static var moneyQrHint: LocalizedStringResource {
        m("money_qr_hint", "Scan it in your bank app. The amount is filled in.")
    }

    /// Open Revolut
    public static var moneyOpenRevolut: LocalizedStringResource {
        m("money_open_revolut", "Open Revolut")
    }

    /// Open PayPal
    public static var moneyOpenPaypal: LocalizedStringResource {
        m("money_open_paypal", "Open PayPal")
    }

    /// Open Swish
    public static var moneyOpenSwish: LocalizedStringResource {
        m("money_open_swish", "Open Swish")
    }

    /// NestZone
    public static var moneyTransferReference: LocalizedStringResource {
        m("money_transfer_reference", "NestZone")
    }

    /// {0} has not said how to pay yet. You can still mark it paid when it is done.
    public static func moneyNoPayInfo(_ a0: String) -> LocalizedStringResource {
        m("money_no_pay_info", "\(a0) has not said how to pay yet. You can still mark it paid when it is done.")
    }

    /// Between others
    public static var moneyOthersTitle: LocalizedStringResource {
        m("money_others_title", "Between others")
    }

    /// Record a different payment
    public static var moneyElseTitle: LocalizedStringResource {
        m("money_else_title", "Record a different payment")
    }

    /// Payments
    public static var moneyPaymentHistory: LocalizedStringResource {
        m("money_payment_history", "Payments")
    }

    /// No payments yet
    public static var moneyHistoryEmptyTitle: LocalizedStringResource {
        m("money_history_empty_title", "No payments yet")
    }

    /// When housemates pay each other back, it shows up here.
    public static var moneyHistoryEmptyMessage: LocalizedStringResource {
        m("money_history_empty_message", "When housemates pay each other back, it shows up here.")
    }

    /// Show older payments
    public static var moneyHistoryLoadMore: LocalizedStringResource {
        m("money_history_load_more", "Show older payments")
    }

    /// Payment removed
    public static var moneyPaymentRemoved: LocalizedStringResource {
        m("money_payment_removed", "Payment removed")
    }

    /// Bills and reminders are part of Plus.
    public static var moneyPlusBills: LocalizedStringResource {
        m("money_plus_bills", "Bills and reminders are part of Plus.")
    }

    /// Budgets are part of Plus.
    public static var moneyPlusBudgets: LocalizedStringResource {
        m("money_plus_budgets", "Budgets are part of Plus.")
    }

    /// Charts and history beyond this month are part of Plus.
    public static var moneyPlusCharts: LocalizedStringResource {
        m("money_plus_charts", "Charts and history beyond this month are part of Plus.")
    }

    /// See Plus
    public static var moneyPlusSee: LocalizedStringResource {
        m("money_plus_see", "See Plus")
    }

    /// Split
    public static var moneySplitLabel: LocalizedStringResource {
        m("money_split_label", "Split")
    }

    /// Percent
    public static var moneySplitPercent: LocalizedStringResource {
        m("money_split_percent", "Percent")
    }

    /// Adjust
    public static var moneySplitAdjust: LocalizedStringResource {
        m("money_split_adjust", "Adjust")
    }

    /// Adds up to 100%
    public static var moneyPercentBalanced: LocalizedStringResource {
        m("money_percent_balanced", "Adds up to 100%")
    }

    /// Left to hand out
    public static var moneyPercentRemaining: LocalizedStringResource {
        m("money_percent_remaining", "Left to hand out")
    }

    /// Over 100%
    public static var moneyPercentOverLabel: LocalizedStringResource {
        m("money_percent_over_label", "Over 100%")
    }

    /// The percentages are {0} over 100. Bring them down.
    public static func moneyPercentOver(_ a0: String) -> LocalizedStringResource {
        m("money_percent_over", "The percentages are \(a0) over 100. Bring them down.")
    }

    /// The percentages are {0} short of 100. Fill the rest.
    public static func moneyPercentShort(_ a0: String) -> LocalizedStringResource {
        m("money_percent_short", "The percentages are \(a0) short of 100. Fill the rest.")
    }

    /// Split evenly among the people ticked, then add or take off for somebody. Use a minus for less.
    public static var moneyAdjustHint: LocalizedStringResource {
        m("money_adjust_hint", "Split evenly among the people ticked, then add or take off for somebody. Use a minus for less.")
    }

    /// The adjustments are more than the total. Make them smaller.
    public static var moneyAdjustTooBig: LocalizedStringResource {
        m("money_adjust_too_big", "The adjustments are more than the total. Make them smaller.")
    }

    /// Last day of the month
    public static var moneyLastDay: LocalizedStringResource {
        m("money_last_day", "Last day of the month")
    }

    /// Stays on the 31st, even after a short month
    public static var moneyLastDayHint: LocalizedStringResource {
        m("money_last_day_hint", "Stays on the 31st, even after a short month")
    }

    /// This bill changed, take a look.
    public static var moneyBillChanged: LocalizedStringResource {
        m("money_bill_changed", "This bill changed, take a look.")
    }

    /// {0} already paid this bill.
    public static func moneyBillAlreadyPaid(_ a0: String) -> LocalizedStringResource {
        m("money_bill_already_paid", "\(a0) already paid this bill.")
    }

    /// Somebody already paid this bill.
    public static var moneyBillAlreadyPaidSomeone: LocalizedStringResource {
        m("money_bill_already_paid_someone", "Somebody already paid this bill.")
    }

    /// Already settled. Somebody got there first.
    public static var moneyAlreadySettled: LocalizedStringResource {
        m("money_already_settled", "Already settled. Somebody got there first.")
    }

    /// Leave out account or card numbers, just the name
    public static var moneyPayMeHolderNumber: LocalizedStringResource {
        m("money_pay_me_holder_number", "Leave out account or card numbers, just the name")
    }

}
