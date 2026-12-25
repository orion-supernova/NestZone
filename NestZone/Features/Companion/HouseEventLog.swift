import Foundation

/// One thing the house did, as `companion:forHome` says it: what, when and who.
/// The server stores no titles or amounts on these rows, and nothing here asks.
public struct HouseEvent: Equatable, Hashable, Sendable {
    public var kind: CompanionPayload.Recent.Kind
    public var at: Date
    public var by: UserID?
    /// Care rows only: what that person did.
    public var acts: [CareAct]

    public init(kind: CompanionPayload.Recent.Kind, at: Date, by: UserID?, acts: [CareAct] = []) {
        self.kind = kind
        self.at = at
        self.by = by
        self.acts = acts
    }

    /// A row's acts grow through the day while it stays the same row, so they
    /// are not part of what tells one row from another.
    fileprivate var key: Key { Key(kind: kind, at: at, by: by) }

    fileprivate struct Key: Hashable, Sendable {
        var kind: CompanionPayload.Recent.Kind
        var at: Date
        var by: UserID?
    }
}

/// A housemate's doing, ready to be shown once: the paper bird and its line.
public struct HouseArrival: Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: CompanionPayload.Recent.Kind
    /// Who, or `nil` for what is the house's (a dinner or a film is filed under
    /// whoever planned it, not whoever did it).
    public var by: UserID?
    public var count: Int
}

/// What happened while nobody on this phone was looking.
public struct CatchUp: Equatable, Sendable {
    public var count: Int
    public var people: [UserID]
}

/// Turns what the live read delivers into moments, once each.
///
/// The server's rows are the whole protocol: there is no event to send and
/// nothing to mark read. The first delivery only sets the baseline, so a launch
/// replays nothing; after that a row is news only if it is somebody else's and
/// under three minutes old. A burst becomes one line, one moment shows at a
/// time, and no more than one every ten seconds.
public struct HouseEventLog: Equatable, Sendable {
    public static let freshness: TimeInterval = 180
    public static let gap: TimeInterval = 10

    private var seen: Set<HouseEvent.Key> = []
    private var hasBaseline = false
    private var pending: [Pending] = []
    private var lastShown: Date?
    private var serial = 0

    private struct Pending: Equatable, Sendable {
        var kind: CompanionPayload.Recent.Kind
        var by: UserID?
        var count: Int
        var newest: Date
    }

    public init() {}

    public var hasPending: Bool { !pending.isEmpty }

    /// `me` is who is looking: without knowing, an echo of their own tap would
    /// read as somebody else's, so nothing is queued.
    public mutating func take(_ rows: [HouseEvent], now: Date, me: UserID, blocked: Set<UserID>) {
        guard hasBaseline else {
            seen = Set(rows.map(\.key))
            hasBaseline = true
            return
        }
        for row in rows.sorted(by: { $0.at < $1.at }) where !seen.contains(row.key) {
            seen.insert(row.key)
            guard row.kind != .other, now.timeIntervalSince(row.at) < Self.freshness else { continue }
            if let who = row.by, who == me || blocked.contains(who) { continue }
            let named = Self.isNamed(row.kind) ? row.by : nil
            if let index = pending.firstIndex(where: { $0.kind == row.kind && $0.by == named }) {
                pending[index].count += 1
                pending[index].newest = max(pending[index].newest, row.at)
            } else {
                pending.append(Pending(kind: row.kind, by: named, count: 1, newest: row.at))
            }
        }
        // Anything older than the window is refused above, so the memory of it
        // is not needed for ever.
        seen = seen.filter { now.timeIntervalSince($0.at) < 3_600 }
    }

    /// The next moment, if one is due. Stale ones are let go on the way.
    public mutating func pop(now: Date) -> HouseArrival? {
        pending.removeAll { now.timeIntervalSince($0.newest) >= Self.freshness }
        guard !pending.isEmpty, lastShown.map({ now.timeIntervalSince($0) >= Self.gap }) ?? true else { return nil }
        let next = pending.removeFirst()
        lastShown = now
        serial += 1
        return HouseArrival(id: serial, kind: next.kind, by: next.by, count: next.count)
    }

    /// The room's list: one row for the same person doing the same kind of
    /// thing on the same day, the newest of them. `rows` come newest first.
    public static func daily(_ rows: [HouseEvent], calendar: Calendar, limit: Int) -> [HouseEvent] {
        struct Group: Hashable {
            var kind: CompanionPayload.Recent.Kind
            var by: UserID?
            var day: Date
        }
        var seen: Set<Group> = []
        var kept: [HouseEvent] = []
        for row in rows where kept.count < limit {
            if seen.insert(Group(kind: row.kind, by: row.by, day: calendar.startOfDay(for: row.at))).inserted {
                kept.append(row)
            }
        }
        return kept
    }

    /// Whose name goes with a row: the person who did it, where the row records
    /// them.
    public static func isNamed(_ kind: CompanionPayload.Recent.Kind) -> Bool {
        switch kind {
        case .chore, .purchase, .fix, .care: true
        case .dinner, .event, .movie, .other: false
        }
    }

    /// Others' doings since this phone last looked. Care is company, not a
    /// thing done, so it is not counted.
    public static func catchUp(_ rows: [HouseEvent], since: Date, me: UserID, blocked: Set<UserID>) -> CatchUp? {
        let news = rows.filter { row in
            row.at > since && row.kind != .care && row.kind != .other && row.by != me && !(row.by.map(blocked.contains) ?? false)
        }
        guard !news.isEmpty else { return nil }
        var people: [UserID] = []
        for row in news.sorted(by: { $0.at > $1.at }) where isNamed(row.kind) {
            if let who = row.by, !people.contains(who), people.count < 3 { people.append(who) }
        }
        return CatchUp(count: news.count, people: people)
    }
}
