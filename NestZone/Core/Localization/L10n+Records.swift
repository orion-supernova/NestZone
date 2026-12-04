import Foundation

// The house's records: appliances, maintenance, contacts, landlord links. Kept
// beside the main accessors rather than in them, so the records work touches no
// shared file; the entries are in the same String Catalog.

extension L10n {
    private static func rec(
        _ key: StaticString,
        _ value: String.LocalizationValue
    ) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// Add
    static var recAdd: LocalizedStringResource {
        rec("rec_add", "Add")
    }

    /// Add to Things
    static var recAddToHome: LocalizedStringResource {
        rec("rec_add_to_home", "Add to Things")
    }

    /// Add photos
    static var recAssetAddPhotos: LocalizedStringResource {
        rec("rec_asset_add_photos", "Add photos")
    }

    /// Bought on
    static var recAssetBoughtOn: LocalizedStringResource {
        rec("rec_asset_bought_on", "Bought on")
    }

    /// I know when I bought it
    static var recAssetBoughtTitle: LocalizedStringResource {
        rec("rec_asset_bought_title", "I know when I bought it")
    }

    /// Brand
    static var recAssetBrandPlaceholder: LocalizedStringResource {
        rec("rec_asset_brand_placeholder", "Brand")
    }

    /// Its photos go with it. Problems and jobs that mention it stay, just without the link.
    static var recAssetDeleteMessage: LocalizedStringResource {
        rec("rec_asset_delete_message", "Its photos go with it. Problems and jobs that mention it stay, just without the link.")
    }

    /// Delete %@?
    static func recAssetDeleteTitle(_ a0: String) -> LocalizedStringResource {
        rec("rec_asset_delete_title", "Delete \(a0)?")
    }

    /// Edit appliance
    static var recAssetEditTitle: LocalizedStringResource {
        rec("rec_asset_edit_title", "Edit appliance")
    }

    /// Someone in the house deleted it.
    static var recAssetGoneMessage: LocalizedStringResource {
        rec("rec_asset_gone_message", "Someone in the house deleted it.")
    }

    /// Not here any more
    static var recAssetGoneTitle: LocalizedStringResource {
        rec("rec_asset_gone_title", "Not here any more")
    }

    /// Open the manual
    static var recAssetManual: LocalizedStringResource {
        rec("rec_asset_manual", "Open the manual")
    }

    /// Link to the manual
    static var recAssetManualPlaceholder: LocalizedStringResource {
        rec("rec_asset_manual_placeholder", "Link to the manual")
    }

    /// Model
    static var recAssetModelPlaceholder: LocalizedStringResource {
        rec("rec_asset_model_placeholder", "Model")
    }

    /// More details
    static var recAssetMoreTitle: LocalizedStringResource {
        rec("rec_asset_more_title", "More details")
    }

    /// Name, like Washing machine
    static var recAssetNamePlaceholder: LocalizedStringResource {
        rec("rec_asset_name_placeholder", "Name, like Washing machine")
    }

    /// New appliance
    static var recAssetNewTitle: LocalizedStringResource {
        rec("rec_asset_new_title", "New appliance")
    }

    /// No jobs yet. Add one, like a yearly service.
    static var recAssetNoJobs: LocalizedStringResource {
        rec("rec_asset_no_jobs", "No jobs yet. Add one, like a yearly service.")
    }

    /// Photos
    static var recAssetPhotosTitle: LocalizedStringResource {
        rec("rec_asset_photos_title", "Photos")
    }

    /// Price
    static var recAssetPriceTitle: LocalizedStringResource {
        rec("rec_asset_price_title", "Price")
    }

    /// Room
    static var recAssetRoomPlaceholder: LocalizedStringResource {
        rec("rec_asset_room_placeholder", "Room")
    }

    /// Add the first appliance
    static var recAssetsEmptyAction: LocalizedStringResource {
        rec("rec_assets_empty_action", "Add the first appliance")
    }

    /// Keep the warranty, the manual and every repair in one place.
    static var recAssetsEmptyMessage: LocalizedStringResource {
        rec("rec_assets_empty_message", "Keep the warranty, the manual and every repair in one place.")
    }

    /// No appliances yet
    static var recAssetsEmptyTitle: LocalizedStringResource {
        rec("rec_assets_empty_title", "No appliances yet")
    }

    /// Serial number
    static var recAssetSerialPlaceholder: LocalizedStringResource {
        rec("rec_asset_serial_placeholder", "Serial number")
    }

    /// Warranties, manuals and repairs
    static var recAssetsSubtitle: LocalizedStringResource {
        rec("rec_assets_subtitle", "Warranties, manuals and repairs")
    }

    /// Appliances
    static var recAssetsTitle: LocalizedStringResource {
        rec("rec_assets_title", "Appliances")
    }

    /// We remind you before it ends.
    static var recAssetWarrantyHint: LocalizedStringResource {
        rec("rec_asset_warranty_hint", "We remind you before it ends.")
    }

    /// Later
    static var recBucketLater: LocalizedStringResource {
        rec("rec_bucket_later", "Later")
    }

    /// Overdue
    static var recBucketOverdue: LocalizedStringResource {
        rec("rec_bucket_overdue", "Overdue")
    }

    /// This week
    static var recBucketThisWeek: LocalizedStringResource {
        rec("rec_bucket_this_week", "This week")
    }

    /// Call %@
    static func recCall(_ a0: String) -> LocalizedStringResource {
        rec("rec_call", "Call \(a0)")
    }

    /// They are removed from the book. Visits already booked stay.
    static var recContactDeleteMessage: LocalizedStringResource {
        rec("rec_contact_delete_message", "They are removed from the book. Visits already booked stay.")
    }

    /// Delete %@?
    static func recContactDeleteTitle(_ a0: String) -> LocalizedStringResource {
        rec("rec_contact_delete_title", "Delete \(a0)?")
    }

    /// Edit contact
    static var recContactEditTitle: LocalizedStringResource {
        rec("rec_contact_edit_title", "Edit contact")
    }

    /// Email
    static var recContactEmailPlaceholder: LocalizedStringResource {
        rec("rec_contact_email_placeholder", "Email")
    }

    /// Name
    static var recContactNamePlaceholder: LocalizedStringResource {
        rec("rec_contact_name_placeholder", "Name")
    }

    /// New contact
    static var recContactNewTitle: LocalizedStringResource {
        rec("rec_contact_new_title", "New contact")
    }

    /// Phone
    static var recContactPhonePlaceholder: LocalizedStringResource {
        rec("rec_contact_phone_placeholder", "Phone")
    }

    /// How were they?
    static var recContactRatingTitle: LocalizedStringResource {
        rec("rec_contact_rating_title", "How were they?")
    }

    /// What they do
    static var recContactRoleTitle: LocalizedStringResource {
        rec("rec_contact_role_title", "What they do")
    }

    /// Add the first contact
    static var recContactsEmptyAction: LocalizedStringResource {
        rec("rec_contacts_empty_action", "Add the first contact")
    }

    /// The plumber, the landlord, the one who always comes.
    static var recContactsEmptyMessage: LocalizedStringResource {
        rec("rec_contacts_empty_message", "The plumber, the landlord, the one who always comes.")
    }

    /// No contacts yet
    static var recContactsEmptyTitle: LocalizedStringResource {
        rec("rec_contacts_empty_title", "No contacts yet")
    }

    /// Who to call when something breaks
    static var recContactsSubtitle: LocalizedStringResource {
        rec("rec_contacts_subtitle", "Who to call when something breaks")
    }

    /// Contacts
    static var recContactsTitle: LocalizedStringResource {
        rec("rec_contacts_title", "Contacts")
    }

    /// %lld days late
    static func recDaysLate(_ a0: Int) -> LocalizedStringResource {
        rec("rec_days_late", "\(a0) days late")
    }

    /// Due today
    static var recDueToday: LocalizedStringResource {
        rec("rec_due_today", "Due today")
    }

    /// Give them a name.
    static var recErrorContactName: LocalizedStringResource {
        rec("rec_error_contact_name", "Give them a name.")
    }

    /// Say what needs doing.
    static var recErrorJobTitle: LocalizedStringResource {
        rec("rec_error_job_title", "Say what needs doing.")
    }

    /// Give it a name.
    static var recErrorName: LocalizedStringResource {
        rec("rec_error_name", "Give it a name.")
    }

    /// Every %lld days
    static func recEveryDay(_ a0: Int) -> LocalizedStringResource {
        rec("rec_every_day", "Every \(a0) days")
    }

    /// Every %lld weeks
    static func recEveryWeek(_ a0: Int) -> LocalizedStringResource {
        rec("rec_every_week", "Every \(a0) weeks")
    }

    /// Every %lld months
    static func recEveryMonth(_ a0: Int) -> LocalizedStringResource {
        rec("rec_every_month", "Every \(a0) months")
    }

    /// Every %lld years
    static func recEveryYear(_ a0: Int) -> LocalizedStringResource {
        rec("rec_every_year", "Every \(a0) years")
    }

    /// Bought
    static var recFactBought: LocalizedStringResource {
        rec("rec_fact_bought", "Bought")
    }

    /// Brand
    static var recFactBrand: LocalizedStringResource {
        rec("rec_fact_brand", "Brand")
    }

    /// Model
    static var recFactModel: LocalizedStringResource {
        rec("rec_fact_model", "Model")
    }

    /// Price
    static var recFactPrice: LocalizedStringResource {
        rec("rec_fact_price", "Price")
    }

    /// Room
    static var recFactRoom: LocalizedStringResource {
        rec("rec_fact_room", "Room")
    }

    /// Serial
    static var recFactSerial: LocalizedStringResource {
        rec("rec_fact_serial", "Serial")
    }

    /// Which appliance
    static var recIssueAsset: LocalizedStringResource {
        rec("rec_issue_asset", "Which appliance")
    }

    /// Who's fixing it
    static var recIssueContact: LocalizedStringResource {
        rec("rec_issue_contact", "Who's fixing it")
    }

    /// Appliance
    static var recJobAssetTitle: LocalizedStringResource {
        rec("rec_job_asset_title", "Appliance")
    }

    /// Whose job
    static var recJobAssignee: LocalizedStringResource {
        rec("rec_job_assignee", "Whose job")
    }

    /// Add it to the chores
    static var recJobAutoChore: LocalizedStringResource {
        rec("rec_job_auto_chore", "Add it to the chores")
    }

    /// A chore appears each time it comes due.
    static var recJobAutoChoreHint: LocalizedStringResource {
        rec("rec_job_auto_chore_hint", "A chore appears each time it comes due.")
    }

    /// Becomes a chore each time it is due
    static var recJobAutoChoreOn: LocalizedStringResource {
        rec("rec_job_auto_chore_on", "Becomes a chore each time it is due")
    }

    /// The history goes with it. Chores already made stay.
    static var recJobDeleteMessage: LocalizedStringResource {
        rec("rec_job_delete_message", "The history goes with it. Chores already made stay.")
    }

    /// Delete %@?
    static func recJobDeleteTitle(_ a0: String) -> LocalizedStringResource {
        rec("rec_job_delete_title", "Delete \(a0)?")
    }

    /// Mark done
    static var recJobDone: LocalizedStringResource {
        rec("rec_job_done", "Mark done")
    }

    /// Done
    static var recJobDoneNow: LocalizedStringResource {
        rec("rec_job_done_now", "Done")
    }

    /// Edit job
    static var recJobEditTitle: LocalizedStringResource {
        rec("rec_job_edit_title", "Edit job")
    }

    /// First due
    static var recJobFirstDue: LocalizedStringResource {
        rec("rec_job_first_due", "First due")
    }

    /// Someone in the house deleted it.
    static var recJobGoneMessage: LocalizedStringResource {
        rec("rec_job_gone_message", "Someone in the house deleted it.")
    }

    /// Not here any more
    static var recJobGoneTitle: LocalizedStringResource {
        rec("rec_job_gone_title", "Not here any more")
    }

    /// Make it a chore
    static var recJobMakeChore: LocalizedStringResource {
        rec("rec_job_make_chore", "Make it a chore")
    }

    /// New job
    static var recJobNewTitle: LocalizedStringResource {
        rec("rec_job_new_title", "New job")
    }

    /// Next due
    static var recJobNextDue: LocalizedStringResource {
        rec("rec_job_next_due", "Next due")
    }

    /// Nobody yet
    static var recJobNobody: LocalizedStringResource {
        rec("rec_job_nobody", "Nobody yet")
    }

    /// On the chore list
    static var recJobOnChoreList: LocalizedStringResource {
        rec("rec_job_on_chore_list", "On the chore list")
    }

    /// Repeats
    static var recJobRepeatTitle: LocalizedStringResource {
        rec("rec_job_repeat_title", "Repeats")
    }

    /// What needs doing, like Service the boiler
    static var recJobTitlePlaceholder: LocalizedStringResource {
        rec("rec_job_title_placeholder", "What needs doing, like Service the boiler")
    }

    /// Appliance
    static var recKindAppliance: LocalizedStringResource {
        rec("rec_kind_appliance", "Appliance")
    }

    /// Fixture
    static var recKindFixture: LocalizedStringResource {
        rec("rec_kind_fixture", "Fixture")
    }

    /// Other
    static var recKindOther: LocalizedStringResource {
        rec("rec_kind_other", "Other")
    }

    /// System
    static var recKindSystem: LocalizedStringResource {
        rec("rec_kind_system", "System")
    }

    /// Last done %@
    static func recLastDone(_ a0: String) -> LocalizedStringResource {
        rec("rec_last_done", "Last done \(a0)")
    }

    /// Last done %@ by %@
    static func recLastDoneBy(_ a0: String, _ a1: String) -> LocalizedStringResource {
        rec("rec_last_done_by", "Last done \(a0) by \(a1)")
    }

    /// Add the first job
    static var recMaintenanceEmptyAction: LocalizedStringResource {
        rec("rec_maintenance_empty_action", "Add the first job")
    }

    /// Boiler service, filters, smoke alarm batteries.
    static var recMaintenanceEmptyMessage: LocalizedStringResource {
        rec("rec_maintenance_empty_message", "Boiler service, filters, smoke alarm batteries.")
    }

    /// No jobs yet
    static var recMaintenanceEmptyTitle: LocalizedStringResource {
        rec("rec_maintenance_empty_title", "No jobs yet")
    }

    /// What comes round, and when
    static var recMaintenanceSubtitle: LocalizedStringResource {
        rec("rec_maintenance_subtitle", "What comes round, and when")
    }

    /// Maintenance
    static var recMaintenanceTitle: LocalizedStringResource {
        rec("rec_maintenance_title", "Maintenance")
    }

    /// Not done yet
    static var recNeverDone: LocalizedStringResource {
        rec("rec_never_done", "Not done yet")
    }

    /// Notes
    static var recNotesPlaceholder: LocalizedStringResource {
        rec("rec_notes_placeholder", "Notes")
    }

    /// %lld out of 5 stars
    static func recRatingValue(_ a0: Int) -> LocalizedStringResource {
        rec("rec_rating_value", "\(a0) out of 5 stars")
    }

    /// Call
    static var recReachCall: LocalizedStringResource {
        rec("rec_reach_call", "Call")
    }

    /// Email
    static var recReachEmail: LocalizedStringResource {
        rec("rec_reach_email", "Email")
    }

    /// Message
    static var recReachMessage: LocalizedStringResource {
        rec("rec_reach_message", "Message")
    }

    /// No problems logged for this yet.
    static var recRepairsEmpty: LocalizedStringResource {
        rec("rec_repairs_empty", "No problems logged for this yet.")
    }

    /// Problems that were about this
    static var recRepairsSubtitle: LocalizedStringResource {
        rec("rec_repairs_subtitle", "Problems that were about this")
    }

    /// Repair history
    static var recRepairsTitle: LocalizedStringResource {
        rec("rec_repairs_title", "Repair history")
    }

    /// Cleaner
    static var recRoleCleaner: LocalizedStringResource {
        rec("rec_role_cleaner", "Cleaner")
    }

    /// Electrician
    static var recRoleElectrician: LocalizedStringResource {
        rec("rec_role_electrician", "Electrician")
    }

    /// Handyman
    static var recRoleHandyman: LocalizedStringResource {
        rec("rec_role_handyman", "Handyman")
    }

    /// Landlord
    static var recRoleLandlord: LocalizedStringResource {
        rec("rec_role_landlord", "Landlord")
    }

    /// Other
    static var recRoleOther: LocalizedStringResource {
        rec("rec_role_other", "Other")
    }

    /// Plumber
    static var recRolePlumber: LocalizedStringResource {
        rec("rec_role_plumber", "Plumber")
    }

    /// Things
    static var recSectionHome: LocalizedStringResource {
        rec("rec_section_home", "Things")
    }

    /// Copy link
    static var recShareCopy: LocalizedStringResource {
        rec("rec_share_copy", "Copy link")
    }

    /// Include costs
    static var recShareCosts: LocalizedStringResource {
        rec("rec_share_costs", "Include costs")
    }

    /// Shows what each repair cost.
    static var recShareCostsHint: LocalizedStringResource {
        rec("rec_share_costs_hint", "Shows what each repair cost.")
    }

    /// Create link
    static var recShareCreate: LocalizedStringResource {
        rec("rec_share_create", "Create link")
    }

    /// %lld days
    static func recShareDays(_ a0: Int) -> LocalizedStringResource {
        rec("rec_share_days", "\(a0) days")
    }

    /// A note for them (optional)
    static var recShareNotePlaceholder: LocalizedStringResource {
        rec("rec_share_note_placeholder", "A note for them (optional)")
    }

    /// The link is shown only now. Copy or send it before you close this.
    static var recShareOnceNote: LocalizedStringResource {
        rec("rec_share_once_note", "The link is shown only now. Copy or send it before you close this.")
    }

    /// Problems in the link
    static var recShareProblemsTitle: LocalizedStringResource {
        rec("rec_share_problems_title", "Problems in the link")
    }

    /// They see a read-only page with the photos and the timeline. No chat, no housemates' details, and they cannot change anything.
    static var recShareReadOnlyMessage: LocalizedStringResource {
        rec("rec_share_read_only_message", "They see a read-only page with the photos and the timeline. No chat, no housemates' details, and they cannot change anything.")
    }

    /// Read-only for them
    static var recShareReadOnlyTitle: LocalizedStringResource {
        rec("rec_share_read_only_title", "Read-only for them")
    }

    /// Works until %@. You can end it any time from Problems, under Things.
    static func recShareReadyMessage(_ a0: String) -> LocalizedStringResource {
        rec("rec_share_ready_message", "Works until \(a0). You can end it any time from Problems, under Things.")
    }

    /// Your link is ready
    static var recShareReadyTitle: LocalizedStringResource {
        rec("rec_share_ready_title", "Your link is ready")
    }

    /// Turn off link
    static var recShareRevoke: LocalizedStringResource {
        rec("rec_share_revoke", "Turn off link")
    }

    /// Anyone who has it will see a page that no longer works.
    static var recShareRevokeMessage: LocalizedStringResource {
        rec("rec_share_revoke_message", "Anyone who has it will see a page that no longer works.")
    }

    /// Turn off this link?
    static var recShareRevokeTitle: LocalizedStringResource {
        rec("rec_share_revoke_title", "Turn off this link?")
    }

    /// Share %lld problems
    static func recShareSelected(_ a0: Int) -> LocalizedStringResource {
        rec("rec_share_selected", "Share \(a0) problems")
    }

    /// Send link
    static var recShareSend: LocalizedStringResource {
        rec("rec_share_send", "Send link")
    }

    /// Links for people outside, read-only
    static var recSharesSubtitle: LocalizedStringResource {
        rec("rec_shares_subtitle", "Links for people outside, read-only")
    }

    /// Shared links
    static var recSharesTitle: LocalizedStringResource {
        rec("rec_shares_title", "Shared links")
    }

    /// Share with your landlord
    static var recShareTitle: LocalizedStringResource {
        rec("rec_share_title", "Share with your landlord")
    }

    /// Until
    static var recShareUntil: LocalizedStringResource {
        rec("rec_share_until", "Until")
    }

    /// Works for
    static var recShareValidFor: LocalizedStringResource {
        rec("rec_share_valid_for", "Works for")
    }

    /// with costs
    static var recShareWithCosts: LocalizedStringResource {
        rec("rec_share_with_costs", "with costs")
    }

    /// Share with landlord
    static var recShareWithLandlord: LocalizedStringResource {
        rec("rec_share_with_landlord", "Share with landlord")
    }

    /// %@ spent
    static func recSpentTotal(_ a0: String) -> LocalizedStringResource {
        rec("rec_spent_total", "\(a0) spent")
    }

    /// %lld stars
    static func recStarsLabel(_ a0: Int) -> LocalizedStringResource {
        rec("rec_stars_label", "\(a0) stars")
    }

    /// %lld days
    static func recUnitDay(_ a0: Int) -> LocalizedStringResource {
        rec("rec_unit_day", "\(a0) days")
    }

    /// %lld weeks
    static func recUnitWeek(_ a0: Int) -> LocalizedStringResource {
        rec("rec_unit_week", "\(a0) weeks")
    }

    /// %lld months
    static func recUnitMonth(_ a0: Int) -> LocalizedStringResource {
        rec("rec_unit_month", "\(a0) months")
    }

    /// %lld years
    static func recUnitYear(_ a0: Int) -> LocalizedStringResource {
        rec("rec_unit_year", "\(a0) years")
    }

    /// From your contacts
    static var recVisitContactTitle: LocalizedStringResource {
        rec("rec_visit_contact_title", "From your contacts")
    }

    /// %lld days left
    static func recWarrantyDaysLeft(_ a0: Int) -> LocalizedStringResource {
        rec("rec_warranty_days_left", "\(a0) days left")
    }

    /// %lld months left
    static func recWarrantyMonthsLeft(_ a0: Int) -> LocalizedStringResource {
        rec("rec_warranty_months_left", "\(a0) months left")
    }

    /// %lld years left
    static func recWarrantyYearsLeft(_ a0: Int) -> LocalizedStringResource {
        rec("rec_warranty_years_left", "\(a0) years left")
    }

    /// Warranty ended %@
    static func recWarrantyEndedOn(_ a0: String) -> LocalizedStringResource {
        rec("rec_warranty_ended_on", "Warranty ended \(a0)")
    }

    /// Expired
    static var recWarrantyExpired: LocalizedStringResource {
        rec("rec_warranty_expired", "Expired")
    }

    /// Ends today
    static var recWarrantyToday: LocalizedStringResource {
        rec("rec_warranty_today", "Ends today")
    }

    /// Under warranty until %@
    static func recWarrantyUntil(_ a0: String) -> LocalizedStringResource {
        rec("rec_warranty_until", "Under warranty until \(a0)")
    }
}
