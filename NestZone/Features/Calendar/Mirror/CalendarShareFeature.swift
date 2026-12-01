import ComposableArchitecture
import Foundation
import os

/// Keeps what the person shares of their own calendars current in the house,
/// for as long as the tab bar is up.
///
/// App-wide, like `CalendarMirrorFeature`, and for the same reason: Calendar
/// being closed must not stop a housemate seeing that you are busy. The phone
/// is the only place the calendars are, so it uploads: each shared calendar's
/// next few weeks, replaced whole, when the app opens or comes back, when a
/// setting moves, and when the phone's calendar database changes (a second
/// after the last change, and never more than once in five minutes for a
/// calendar whose settings have not moved). A phone only syncs while NestZone
/// runs, and Settings says so.
///
/// The choices are the phone's, and a session that ends clears them, but the
/// server keeps the share. A phone with no record for the house asks the server
/// once and takes the share up again, so it never sits there going stale.
///
/// Three rules decide what leaves the phone:
/// - only the calendars the person picked, at the level they picked: at Busy
///   only the title and the location are never even handed on;
/// - never an event NestZone itself wrote into a calendar (`copyIdentifiers`),
///   or the house would see each of its own events twice;
/// - nothing at all unless the house has Plus. Stopping is never gated, and
///   neither is it ever skipped: Settings records "forget this" in the choices
///   and this feature carries it out, retrying on every sync, so an Off is
///   true on the server and not only on the screen.
@Reducer
public struct CalendarShareFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var userID: UserID?

        @Shared(.calendarShareChoicesRaw) var choicesRaw: String
        @Shared(.calendarShareWeeks) var weeks: Int
        @Shared(.calendarShareDefaultLevelRaw) var defaultLevelRaw: String
        @Shared(.pro) var pro: ProStatus
        @Shared(.calendarShareLastSynced) var lastSynced: Double
        @Shared(.calendarSharePlanCount) var planCount: Int
        @Shared(.calendarSyncActive) var active: Set<String>

        /// A pass is running; a trigger that arrives meanwhile is folded into
        /// one more pass afterwards.
        var isSyncing = false
        var again = false
        /// A "Sync now" arrived while a pass ran: the pass after it is manual.
        var againManual = false
        /// The list last given to the server in this run, so an unchanged list
        /// is not sent on every pass.
        var declared: [SharedCalendarEntry]?
        /// The copy consent last given to the server in this run.
        var declaredAllowCopy: Bool?
        /// When each calendar was last uploaded, and under which settings.
        var uploads: [String: Upload] = [:]
        /// The server refused uploads for Plus: nothing more is tried until
        /// the house's status or a setting moves.
        var isBlocked = false

        struct Upload: Equatable, Sendable {
            var at: Date
            var stamp: String
            /// What was sent, so a pass that would send the same again can
            /// stand down (a calendar change in another calendar, or our own
            /// copies being written, is not a change to this one).
            var digest: Int
            var count: Int
        }

        public init(homeID: HomeID, userID: UserID?) {
            self.homeID = homeID
            self.userID = userID
        }

        var choices: CalendarShareChoices { .decode(choicesRaw) }
        var defaultLevel: CalendarShareLevel { CalendarShareLevel(rawValue: defaultLevelRaw) ?? .busy }
    }

    public enum Action {
        case task
        /// A setting, Plus or the choice of calendars moved.
        case settingsChanged
        case becameActive
        case storeChanged
        /// "Sync now" in Settings: a pass that ignores the pacing and the
        /// stand-down for unchanged calendars.
        case syncNow
        case sync(Trigger)
        case calendarsLoaded([DeviceCalendar], Trigger)
        case finished(Outcome)
        /// The server's share for this house, and every calendar on this phone.
        case restored(CalendarShareRow, [String])
        case stopped(HomeID, Set<String>, all: Bool)

        public enum Trigger: Equatable, Sendable {
            case launch, foreground, settings, storeChanged, retry, manual
        }

        public struct Outcome: Equatable, Sendable {
            var declared: [SharedCalendarEntry]?
            var declaredAllowCopy: Bool?
            var uploads: [String: State.Upload] = [:]
            var blocked = false
            /// The pass got as far as being sure the house is up to date.
            var completed = false
            /// When something was held back by the five-minute rule, the time
            /// it may go.
            var retryAt: Date?
        }
    }

    private enum CancelID { case store, debounce, retry, restore }

    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "CalendarShare")

    /// Between two uploads of one calendar whose settings did not change.
    static let interval: TimeInterval = 5 * 60
    /// The server keeps at most this many items per calendar.
    static let itemCap = 500
    /// An unchanged calendar is sent again after this long all the same.
    static let keepAlive: TimeInterval = 6 * 3600

    @Dependency(\.calendarShare) var calendarShare
    @Dependency(\.deviceCalendar) var deviceCalendar
    @Dependency(\.calendarMirror) var calendarMirror
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    .send(.sync(.launch)),
                    restore(state),
                    .run { send in
                        for await _ in deviceCalendar.changes() { await send(.storeChanged) }
                    }
                    .cancellable(id: CancelID.store, cancelInFlight: true)
                )

            case .settingsChanged:
                state.isBlocked = false
                return .send(.sync(.settings))

            case .becameActive:
                return .send(.sync(.foreground))

            case .syncNow:
                state.isBlocked = false
                return .send(.sync(.manual))

            case .storeChanged:
                // A burst of changes, ours included, is one pass, a moment later.
                return .run { send in
                    try await clock.sleep(for: .seconds(2))
                    await send(.sync(.storeChanged))
                }
                .cancellable(id: CancelID.debounce, cancelInFlight: true)

            case let .sync(trigger):
                if trigger == .manual { state.$active.withLock { _ = $0.insert("share") } }
                guard !state.isSyncing else {
                    state.again = true
                    if trigger == .manual { state.againManual = true }
                    return .none
                }
                let house = state.choices.house(state.homeID)
                let homeID = state.homeID
                let needsStop = house.stopAll || !house.stopKeys.isEmpty
                // Nothing to forget and nothing shared: nothing to do, and no
                // call is made for a person who never shared.
                guard house.isOn || needsStop else { return .none }
                state.isSyncing = true
                return .run { send in
                    // Forgetting comes first and is never gated.
                    if needsStop {
                        await stop(homeID, all: house.stopAll, keys: house.stopKeys, send)
                    }
                    guard house.isOn else {
                        await send(.finished(.init()))
                        return
                    }
                    guard deviceCalendar.access() == .granted else {
                        await send(.finished(.init()))
                        return
                    }
                    await send(.calendarsLoaded(await deviceCalendar.shareableCalendars(), trigger))
                }

            case let .restored(row, known):
                let homeID = state.homeID
                var restored = false
                state.$choicesRaw.withLock { raw in
                    var choices = CalendarShareChoices.decode(raw)
                    // The person decided something while we were asking.
                    guard choices.houses[homeID.rawValue] == nil else { return }
                    choices.update(homeID) { house in
                        house.isOn = true
                        house.levels = Dictionary(
                            row.calendars.map { ($0.key, $0.level) }, uniquingKeysWith: { first, _ in first }
                        )
                        house.known = Set(known)
                        house.allowCopy = row.allowCopy
                    }
                    raw = choices.raw
                    restored = true
                }
                guard restored else { return .none }
                Self.log.notice("took up the house's share of \(row.calendars.count, privacy: .public) calendar(s) again")
                return .send(.sync(.settings))

            case let .stopped(homeID, keys, all):
                guard homeID == state.homeID else { return .none }
                state.$choicesRaw.withLock { raw in
                    var choices = CalendarShareChoices.decode(raw)
                    choices.update(homeID) { house in
                        // Only what was carried out: a switch turned back on
                        // meanwhile has nothing left to forget.
                        if all { house.stopAll = false }
                        house.stopKeys.subtract(keys)
                    }
                    raw = choices.raw
                }
                if all { state.declared = nil; state.declaredAllowCopy = nil; state.uploads = [:] }
                return .none

            case let .calendarsLoaded(calendars, trigger):
                guard state.pro.isLoaded, state.pro.isPro, !state.isBlocked else {
                    let plus = state.pro
                    let blocked = state.isBlocked
                    Self.log.info("nothing sent: Plus loaded \(plus.isLoaded, privacy: .public), Plus \(plus.isPro, privacy: .public), refused \(blocked, privacy: .public)")
                    state.isSyncing = false
                    return finishedAgain(&state)
                }
                let homeID = state.homeID
                let defaultLevel = state.defaultLevel
                let keys = calendars.map(\.key)
                state.$choicesRaw.withLock { raw in
                    var choices = CalendarShareChoices.decode(raw)
                    let before = choices
                    choices.adoptNew(homeID, keys: keys, defaultLevel: defaultLevel)
                    if choices != before { raw = choices.raw }
                }

                let house = state.choices.house(homeID)
                // Only what is still on the phone and still shared.
                let wanted: [(DeviceCalendar, CalendarShareLevel)] = calendars.compactMap {
                    let level = house.level(of: $0.key)
                    return level.isShared ? ($0, level) : nil
                }
                let weeks = min(12, max(4, state.weeks))
                let from = Calendar.current.startOfDay(for: now)
                let to = from.addingTimeInterval(TimeInterval(weeks * 7) * 86_400)
                let entries = wanted.map {
                    SharedCalendarEntry(key: $0.key, name: $0.title, colorHex: $0.colorHex, level: $1)
                }
                let previous = state.declared
                let allowCopy = house.allowCopy
                let previousAllow = state.declaredAllowCopy
                let uploads = state.uploads
                let current = now

                return .run { send in
                    var result = Action.Outcome(
                        declared: previous, declaredAllowCopy: previousAllow, uploads: uploads
                    )
                    do {
                        // The list first: the server refuses an upload for a
                        // calendar it has not been told about.
                        if entries != previous || allowCopy != previousAllow {
                            if entries.isEmpty {
                                try await calendarShare.stop(homeID, nil)
                            } else {
                                _ = try await calendarShare.setCalendars(homeID, entries, weeks * 7, allowCopy)
                            }
                            result.declared = entries
                            result.declaredAllowCopy = allowCopy
                            // A different list is a different share: everything
                            // is sent again.
                            result.uploads = [:]
                        }

                        let skip = await calendarMirror.copyIdentifiers()
                        let due = wanted.filter { calendar, level in
                            let stamp = Self.stamp(calendar, level, weeks: weeks, from: from)
                            guard let last = result.uploads[calendar.key], last.stamp == stamp else { return true }
                            // A change in the phone's calendars, or the person
                            // asking: read it now. What it adds up to decides
                            // below whether anything is sent.
                            if trigger == .manual || trigger == .storeChanged { return true }
                            let next = last.at.addingTimeInterval(Self.interval)
                            if next > current {
                                // Held back by the five-minute rule; the retry
                                // catches it once the time is up.
                                if trigger == .retry {
                                    result.retryAt = min(result.retryAt ?? next, next)
                                }
                                return false
                            }
                            return true
                        }
                        guard !due.isEmpty else {
                            result.completed = true
                            await send(.finished(result))
                            return
                        }

                        let events = await deviceCalendar.events(due.map { $0.0.id }, from, to)
                        // The marker on the event itself is what survives a restore or
                        // a second phone, when the map's identifiers do not.
                        let own = events.filter { !skip.contains($0.eventIdentifier) && !$0.isNestZoneCopy }
                        let byCalendar = Dictionary(grouping: own, by: \.calendarID)

                        for (calendar, level) in due {
                            let items = Self.items(byCalendar[calendar.id] ?? [], level: level)
                            let stamp = Self.stamp(calendar, level, weeks: weeks, from: from)
                            let digest = Self.digest(items)
                            // Nothing new to say. Sent anyway once in a while,
                            // so the server never thinks the share went quiet
                            // (it forgets one that is not synced for 30 days).
                            if trigger != .manual, let last = result.uploads[calendar.key],
                               last.stamp == stamp, last.digest == digest,
                               current.timeIntervalSince(last.at) < Self.keepAlive {
                                continue
                            }
                            do {
                                _ = try await replace(homeID, calendar.key, from, to, items, entries, weeks, allowCopy)
                                Self.log.info("sent \(items.count, privacy: .public) item(s)")
                                result.uploads[calendar.key] = .init(at: current, stamp: stamp, digest: digest, count: items.count)
                            } catch let error as AppError {
                                Self.log.error("upload failed: \(error.diagnostic, privacy: .public)")
                                if case .proRequired = error {
                                    // Not Plus after all: stop quietly.
                                    result.blocked = true
                                    break
                                }
                                // Offline or refused: the next trigger tries
                                // again; nothing here is shown.
                            }
                        }
                        result.completed = !result.blocked && result.uploads.count >= wanted.count
                    } catch let error as AppError {
                        Self.log.error("pass failed: \(error.diagnostic, privacy: .public)")
                        if case .proRequired = error { result.blocked = true }
                    } catch {}
                    await send(.finished(result))
                }

            case let .finished(result):
                state.isSyncing = false
                state.declared = result.declared
                state.declaredAllowCopy = result.declaredAllowCopy
                state.uploads = result.uploads
                if result.blocked { state.isBlocked = true }
                if result.completed {
                    let total = result.uploads.values.reduce(0) { $0 + $1.count }
                    state.$planCount.withLock { $0 = total }
                    state.$lastSynced.withLock { $0 = now.timeIntervalSince1970 }
                }
                let again = finishedAgain(&state)
                guard let retryAt = result.retryAt, !result.blocked else { return again }
                let wait = max(1, retryAt.timeIntervalSince(now) + 1)
                return .merge(
                    again,
                    .run { send in
                        try await clock.sleep(for: .seconds(wait))
                        await send(.sync(.retry))
                    }
                    .cancellable(id: CancelID.retry, cancelInFlight: true)
                )
            }
        }
    }

    private func finishedAgain(_ state: inout State) -> Effect<Action> {
        guard state.again else {
            state.$active.withLock { _ = $0.remove("share") }
            return .none
        }
        state.again = false
        let trigger: Action.Trigger = state.againManual ? .manual : .settings
        state.againManual = false
        return .send(.sync(trigger))
    }

    // MARK: Taking a share up again

    /// Only for a house this phone has no record of, and only when every
    /// calendar the server lists is on this phone: another phone's share has
    /// keys this one doesn't, and sending a partial list would take them away.
    private func restore(_ state: State) -> Effect<Action> {
        let homeID = state.homeID
        guard state.choices.houses[homeID.rawValue] == nil else { return .none }
        return .run { send in
            guard deviceCalendar.access() == .granted else { return }
            for try await row in calendarShare.mine(homeID) {
                guard let row, !row.calendars.isEmpty else { return }
                let here = await deviceCalendar.shareableCalendars().map(\.key)
                guard Set(row.calendars.map(\.key)).isSubset(of: here) else { return }
                await send(.restored(row, here))
                return
            }
        } catch: { _, _ in }
        .cancellable(id: CancelID.restore, cancelInFlight: true)
    }

    // MARK: Server calls

    private func stop(_ homeID: HomeID, all: Bool, keys: Set<String>, _ send: Send<Action>) async {
        do {
            if all {
                try await calendarShare.stop(homeID, nil)
            } else {
                for key in keys.sorted() { try await calendarShare.stop(homeID, key) }
            }
            await send(.stopped(homeID, keys, all: all))
        } catch {
            // Kept in the choices; the next sync tries again.
        }
    }

    /// One calendar's upload. A calendar the server has forgotten (its
    /// 30-day sweep emptied the list) is `NOT_FOUND`: the list is sent again
    /// from the phone's own choice and the upload tried once more.
    private func replace(
        _ homeID: HomeID,
        _ key: String,
        _ from: Date,
        _ to: Date,
        _ items: [SharedItemUpload],
        _ entries: [SharedCalendarEntry],
        _ weeks: Int,
        _ allowCopy: Bool?
    ) async throws -> Int {
        do {
            return try await calendarShare.replace(homeID, key, from, to, items)
        } catch AppError.refused(.notFound) {
            _ = try await calendarShare.setCalendars(homeID, entries, weeks * 7, allowCopy)
            return try await calendarShare.replace(homeID, key, from, to, items)
        }
    }

    // MARK: What is sent

    /// What a calendar's settings add up to: when it changes, an upload is
    /// owed whatever the clock says. The start of the window is in it so a new
    /// day slides the window.
    static func stamp(_ calendar: DeviceCalendar, _ level: CalendarShareLevel, weeks: Int, from: Date) -> String {
        "\(calendar.key)|\(level.rawValue)|\(weeks)|\(Int(from.timeIntervalSince1970))|\(calendar.title)"
    }

    /// What a list of items adds up to, to tell a calendar that changed from
    /// one that did not. Only compared within a run, so the per-process seed
    /// of `Hasher` does no harm.
    static func digest(_ items: [SharedItemUpload]) -> Int {
        var hasher = Hasher()
        for item in items {
            hasher.combine(item.startsAt)
            hasher.combine(item.endsAt)
            hasher.combine(item.isAllDay)
            hasher.combine(item.title)
            hasher.combine(item.location)
        }
        return hasher.finalize()
    }

    /// The upload for one calendar at one level. Busy only drops the title and
    /// the location here, before anything is built to send.
    static func items(_ events: [DeviceEvent], level: CalendarShareLevel) -> [SharedItemUpload] {
        let calendar = Calendar.current
        let sorted = events.sorted { $0.start < $1.start }
        var out: [SharedItemUpload] = []
        out.reserveCapacity(min(sorted.count, itemCap))
        for event in sorted.prefix(itemCap) {
            var start = event.start
            var end = event.end
            if event.isAllDay {
                // The house writes an all-day item as midnight to the midnight
                // after its last day; EventKit ends it at 23:59:59.
                start = calendar.startOfDay(for: start)
                end = calendar.startOfDay(for: end.addingTimeInterval(1))
                if end <= start { end = calendar.date(byAdding: .day, value: 1, to: start) ?? start }
            } else if end < start {
                end = start
            }
            let details = level == .details
            let title = details ? event.title.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let location = details ? event.location?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
            out.append(SharedItemUpload(
                startsAt: start,
                endsAt: end,
                isAllDay: event.isAllDay,
                title: title.isEmpty ? nil : title,
                location: (location?.isEmpty ?? true) ? nil : location
            ))
        }
        return out
    }
}
