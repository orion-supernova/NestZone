import ComposableArchitecture
import SwiftUI

/// Settings that outlive a launch and that more than one feature reads.
///
/// These were four separate mechanisms before: `@AppStorage("selectedTheme")`
/// re-declared in every view that needed it, a `LocalizationManager` singleton,
/// a `UserDefaults` key poked directly by `HomeSelectionManager`, and a
/// `NotificationCenter` broadcast to tell everyone the home had changed. A
/// `@Shared` value is one source of truth that every feature observes and that
/// tests can override.
///
/// Key names are camelCase with no dots: a `.` in an app-storage key defeats
/// key-value observation, and Sharing then falls back to NotificationCenter,
/// which is both slower and less accurate across processes.
extension SharedKey where Self == AppStorageKey<AppTheme>.Default {
    public static var theme: Self {
        Self[.appStorage("appTheme"), default: .paper]
    }
}

extension SharedKey where Self == AppStorageKey<AppLanguage>.Default {
    public static var language: Self {
        Self[.appStorage("appLanguage"), default: .system]
    }
}

extension SharedKey where Self == AppStorageKey<String?>.Default {
    /// Raw id of the home the user last had open. Stored as `String?` because
    /// `@AppStorage` cannot hold a custom type; read it through
    /// `Shared<String?>.homeID` below.
    public static var selectedHomeIDRaw: Self {
        Self[.appStorage("appSelectedHomeID"), default: nil]
    }

    /// What this household writes its money in, as `finance:summary` last
    /// reported it. `nil` until anything has been logged.
    ///
    /// Only ever a *default* for a composer that has no better answer — no
    /// stored amount is reinterpreted through it and nothing is converted. It
    /// exists because the calendar's budget field used to open on
    /// `Money.deviceDefault`, which is this phone's locale and not the
    /// household's ledger: two members in two countries budgeted the same party
    /// in two currencies, and a budget written in a currency the ledger has
    /// never seen lands in a set of figures nobody is looking at.
    ///
    /// Written by Finance, which is the only feature that knows the answer, and
    /// read through `CurrencyDefaults.preferred`. Passing it through app
    /// storage rather than a dependency keeps the calendar from reaching into
    /// Finance for it, and means the answer survives a launch — the composer is
    /// reachable long before the Finance tab has ever been opened.
    public static var householdCurrency: Self {
        Self[.appStorage("appHouseholdCurrency"), default: nil]
    }
}

extension SharedKey where Self == AppStorageKey<String>.Default {
    /// The currencies this person has actually picked, most recent first, as
    /// one comma-joined string.
    ///
    /// A string rather than an array because app storage holds property-list
    /// scalars only, and a file for four ISO codes is more machinery than the
    /// value deserves. Read it through `CurrencyDefaults`, never directly.
    public static var recentCurrenciesRaw: Self {
        Self[.appStorage("appRecentCurrencies"), default: ""]
    }
}

extension SharedKey where Self == AppStorageKey<String>.Default {
    /// The segment each grouped tab was last left on, as comma-joined
    /// `HubModule` raw values. Read it through `TabSegments`, which places
    /// each name in its own group and fills in any group with nothing stored.
    public static var tabSegmentsRaw: Self {
        Self[.appStorage("appTabSegments"), default: ""]
    }

    /// Today's sections in the order this person arranged them, as
    /// comma-joined `TodaySection` raw values: plain for Automatic, `+` for
    /// Always, `-` for Off. Read it through `TodayLayout`, which fills in
    /// anything missing.
    public static var todayLayoutRaw: Self {
        Self[.appStorage("appTodayLayout"), default: TodayLayout.default.raw]
    }
}

extension SharedKey where Self == AppStorageKey<DockSettings>.Default {
    /// What the dock above the tab bar shows, per house, on this phone. Read
    /// it through `DockSettings`' subscript by `HomeID`.
    public static var dockSettings: Self {
        Self[.appStorage("appDockSettings"), default: DockSettings()]
    }
}

extension SharedKey where Self == FileStorageKey<[Home]>.Default {
    /// The household list as it stood at the end of the last session.
    ///
    /// The launch screen used to stay up until `homes:listMine` answered, and on
    /// a cold start that answer is a websocket connect, a refresh-token exchange
    /// and a query round trip away — every launch paid the network to be told
    /// what the device already knew, and a launch with no network never got past
    /// the splash at all. Seeded from here the gate opens immediately and the
    /// live subscription corrects it a moment later, which is the same bargain
    /// the rest of the app makes with optimistic writes.
    ///
    /// A file rather than app storage: `@AppStorage` holds property-list types
    /// only, and this is a list of structs. Documents, because it must survive a
    /// low-storage purge — a cleared cache would put the splash back — and the
    /// container is private (the app ships no `UIFileSharingEnabled`).
    ///
    /// Cleared on sign-out. It is one household's data, and the next person to
    /// sign in on this device must not inherit it.
    public static var cachedHomes: Self {
        Self[
            .fileStorage(.documentsDirectory.appending(component: "cached-homes.json")),
            default: []
        ]
    }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether the movie catalogue may return adult titles.
    public static var includeAdultTitles: Self {
        Self[.appStorage("appIncludeAdultTitles"), default: false]
    }

    /// Shopping list grouped by category versus one flat list (the default).
    /// Remembered, because people reliably prefer one or the other. Only a
    /// house with Plus ever sees it as it is stored: read it through
    /// `ShoppingFeature.State.effectiveGrouped`.
    public static var shoppingGrouped: Self {
        Self[.appStorage("appShoppingGrouped"), default: false]
    }

    /// Each place in its own colour, with scenery at its top. Off is the plain
    /// look: the theme's wash and glass cards.
    public static var placesInColour: Self {
        Self[.appStorage("appPlacesInColour"), default: true]
    }

    /// Set once Today's getting-started checklist has been finished or put
    /// away. It is offered only while a household is new, and only until then.
    public static var todaySetupDone: Self {
        Self[.appStorage("appTodaySetupDone"), default: false]
    }

    /// Set once the intro has been seen, so it never shows twice.
    public static var hasCompletedOnboarding: Self {
        Self[.appStorage("appHasCompletedOnboarding"), default: false]
    }

    /// Set once the household has been asked about notifications.
    ///
    /// The system prompt is one-shot — a "Don't Allow" can only be undone in
    /// Settings.app — so the app asks softly first, and asks exactly once. A
    /// pre-prompt that reappears every launch is worse than never asking.
    public static var hasAskedForNotifications: Self {
        Self[.appStorage("appHasAskedForNotifications"), default: false]
    }
}

extension Shared<String?> {
    /// Typed view over the persisted home id.
    ///
    /// The setter goes through `withLock`: swift-sharing raises a runtime issue
    /// for a bare `wrappedValue =` assignment, since the write has to be
    /// serialised against other readers.
    public var homeID: HomeID? {
        get { wrappedValue.map { HomeID(rawValue: $0) } }
        nonmutating set {
            withLock { $0 = newValue?.rawValue }
        }
    }
}

/// What an amount field opens on, and what the currency picker puts at the top.
///
/// One place, because five composers ask the same question — an expense, a
/// bill, a budget, an event's budget and a repair's estimate — and they used to
/// answer it five times with `Money.deviceDefault`. That is this *phone's*
/// locale, which is not the household's ledger and not what the person picked
/// last time either.
public enum CurrencyDefaults {
    /// How many picks are worth remembering.
    ///
    /// Small on purpose: the list is a shortcut past the search field, not a
    /// history. A household that genuinely writes in six currencies is better
    /// served by typing three letters than by scrolling its own past.
    static let recentLimit = 4

    /// The codes this person has picked before, most recent first.
    public static var recent: [String] {
        @Shared(.recentCurrenciesRaw) var raw: String
        return raw.split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    /// What an amount field should open on.
    ///
    /// In order: what this person picked last, then what the household writes
    /// its money in, then this device's locale. The last pick wins over the
    /// household because it is the more specific statement — somebody who
    /// switched to lira for the last three expenses is telling you something
    /// the ledger's majority has not caught up with yet. The household beats
    /// the device for the reason on `SharedKey.householdCurrency`.
    public static var preferred: String {
        @Shared(.householdCurrency) var household: String?
        return recent.first ?? household ?? Money.deviceDefault
    }

    /// Record a pick. Called by the picker itself, so every field that presents
    /// one gets the memory without asking for it.
    ///
    /// Moves an existing code to the front rather than duplicating it, so the
    /// list is a set in most-recent order and picking the same currency twice
    /// does not push the others out.
    public static func remember(_ code: String) {
        @Shared(.recentCurrenciesRaw) var raw: String
        var codes = recent.filter { $0 != code }
        codes.insert(code, at: 0)
        $raw.withLock { $0 = codes.prefix(recentLimit).joined(separator: ",") }
    }
}

// MARK: - Calendar

extension SharedKey where Self == AppStorageKey<String>.Default {
    /// An invite link opened while signed out, `<token>@<opened at, ms>`
    /// (`PendingInvite`), kept across the sign-in round trip and dropped after
    /// a day. Empty when there is none.
    public static var pendingInviteRaw: Self {
        Self[.appStorage("appPendingInvite"), default: ""]
    }

    /// Who the person lives with, from the tour's one question: a
    /// `HouseholdKind` raw value, or empty until it is answered. Per device,
    /// never sent anywhere; it only tunes how a line of copy talks.
    public static var householdKind: Self {
        Self[.appStorage("appHouseholdKind"), default: ""]
    }

    /// The people the calendar is narrowed to, per house (`home:id,id;home:id`,
    /// see `CalendarLists.users(_:home:)`); empty is "Everyone". Remembered on
    /// this phone, like the tab segments. Keyed by house because a person
    /// chosen in one is nobody in another, and a choice carried across would
    /// filter the second house's calendar down to nothing.
    public static var calendarPeopleRaw: Self {
        Self[.appStorage("appCalendarPeople"), default: ""]
    }

    /// The housemates whose shared calendars this person has switched off in
    /// NestZone, per house (`home:id,id;home:id`, read through
    /// `CalendarLists.users(_:home:)`). Hiding is the exception, so nothing is
    /// written for a person who never chose: everybody who shares is shown.
    /// Per device, like the rest of the calendar's settings, and the sharer is
    /// never told.
    public static var calendarHiddenSharersRaw: Self {
        Self[.appStorage("appCalendarHiddenSharers"), default: ""]
    }

    /// The calendars house events are copied into, as newline-joined EventKit
    /// calendar ids, across every account. Read it through `CalendarTargets`.
    public static var calendarCopyTargetsRaw: Self {
        Self[.appStorage("appCalendarCopyTargets"), default: ""]
    }

    /// What the composer's "Also add to" row was last left on, in the same
    /// form. Kept apart from the setting above: a one-off pick for one event
    /// must not quietly change where everything else is copied.
    public static var calendarComposerTargetsRaw: Self {
        Self[.appStorage("appCalendarComposerTargets"), default: ""]
    }
}

extension SharedKey where Self == AppStorageKey<CalendarCopyMode>.Default {
    /// The mode copying was on in before it was switched off, so the switch is
    /// a switch and turning it back on is not a new decision.
    public static var calendarCopyLastMode: Self {
        Self[.appStorage("appCalendarCopyLastMode"), default: .onlyMine]
    }

    /// Which house events are copied into this person's own calendars. Off
    /// until they turn it on.
    public static var calendarCopyMode: Self {
        Self[.appStorage("appCalendarCopyMode"), default: .off]
    }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether a copy carries the event's reminders as alerts. Off: the house
    /// already reminds everyone, and the calendar would alert a second time.
    public static var calendarCopyReminders: Self {
        Self[.appStorage("appCalendarCopyReminders"), default: false]
    }
}

extension SharedKey where Self == AppStorageKey<Double>.Default {
    /// When the copies last caught up with the house, as seconds since 1970;
    /// 0 is never.
    public static var calendarLastSynced: Self {
        Self[.appStorage("appCalendarLastSynced"), default: 0]
    }

    /// When the phone last brought what it shares up to date in the house, as
    /// seconds since 1970; 0 is never. The other direction's `calendarLastSynced`.
    public static var calendarShareLastSynced: Self {
        Self[.appStorage("appCalendarShareLastSynced"), default: 0]
    }
}

extension SharedKey where Self == AppStorageKey<Int>.Default {
    /// How many plans the last sharing pass left in the house, for the status
    /// line under "Show my calendars in NestZone".
    public static var calendarSharePlanCount: Self {
        Self[.appStorage("appCalendarSharePlanCount"), default: 0]
    }
}

extension SharedKey where Self == InMemoryKey<Set<String>>.Default {
    /// Which calendar passes a "Sync now" is still waiting on ("share",
    /// "mirror", "copies"). Memory only: each pass adds itself when it takes
    /// the request and leaves when it is done, and Settings watches it empty.
    public static var calendarSyncActive: Self {
        Self[.inMemory("calendarSyncActive"), default: []]
    }
}

extension SharedKey where Self == AppStorageKey<String>.Default {
    /// Which of this phone's calendars are shared with which house, and how
    /// much of each: `CalendarShareChoices` as JSON. Per device, because the
    /// calendars are on this phone.
    public static var calendarShareChoicesRaw: Self {
        Self[.appStorage("appCalendarShareChoices"), default: ""]
    }

    /// Which housemates' calendars are copied into this phone's calendar, per
    /// house: `CalendarCopyChoices` as JSON. Per device, off by default.
    public static var calendarCopyChoicesRaw: Self {
        Self[.appStorage("appCalendarCopyChoices"), default: ""]
    }

    /// What a calendar that turns up after sharing was set up gets: `off`,
    /// `busy` or `details`. Busy only, which shows when and never what.
    public static var calendarShareDefaultLevelRaw: Self {
        Self[.appStorage("appCalendarShareDefaultLevel"), default: CalendarShareLevel.busy.rawValue]
    }
}

extension SharedKey where Self == AppStorageKey<Int>.Default {
    /// How many weeks ahead the phone shares: 4, 8 or 12.
    public static var calendarShareWeeks: Self {
        Self[.appStorage("appCalendarShareWeeks"), default: 8]
    }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether housemates' own calendars are drawn in the Calendar, beside the
    /// house's events. On: a person who shares a calendar means it to be seen.
    public static var calendarShowShared: Self {
        Self[.appStorage("appCalendarShowShared"), default: true]
    }
}

/// Reads and writes the lists above, which are strings because app storage
/// holds scalars. Ids never contain a comma (users) or a newline (calendars).
public enum CalendarLists {
    public static func users(_ raw: String) -> [UserID] {
        raw.split(separator: ",").map { UserID(String($0)) }
    }

    public static func raw(users: some Sequence<UserID>) -> String {
        users.map(\.rawValue).joined(separator: ",")
    }

    /// The people chosen in one house, out of a string that holds every
    /// house's: `home:id,id;home:id,id`. A string written before the choice was
    /// kept per house has no `:` in it and is read as nobody.
    public static func users(_ raw: String, home: HomeID) -> [UserID] {
        for part in raw.split(separator: ";") {
            let pair = part.split(separator: ":", maxSplits: 1)
            if pair.count == 2, pair[0] == home.rawValue { return users(String(pair[1])) }
        }
        return []
    }

    /// `raw` with this house's choice replaced (and dropped when empty), every
    /// other house's left as it was.
    public static func raw(users chosen: some Sequence<UserID>, home: HomeID, in raw: String) -> String {
        var parts = raw.split(separator: ";").map(String.init).filter {
            $0.contains(":") && !$0.hasPrefix(home.rawValue + ":")
        }
        let list = Self.raw(users: chosen)
        if !list.isEmpty { parts.append(home.rawValue + ":" + list) }
        return parts.joined(separator: ";")
    }

    public static func calendars(_ raw: String) -> [String] {
        raw.split(separator: "\n").map(String.init)
    }

    public static func raw(calendars: some Sequence<String>) -> String {
        calendars.joined(separator: "\n")
    }
}
