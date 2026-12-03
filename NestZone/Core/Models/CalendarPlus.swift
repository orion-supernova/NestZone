import Foundation

// What Calendar Plus adds to the house calendar, as the server answers it:
// free stretches, date polls, who is in for dinner, who is away, clashes.
// Every enum here decodes leniently and every list is one array, so a value a
// newer server adds degrades one field and never blanks a screen.

public enum TimePollsTable {}
public enum AwayTable {}
public typealias TimePollID = ConvexID<TimePollsTable>
public typealias AwayID = ConvexID<AwayTable>

// MARK: - Find a time

/// One free stretch for the chosen people. `unknown` names the people the
/// house knows nothing about for it (no shared calendar): said, never dropped.
public struct FreeSlot: Decodable, Hashable, Sendable, Identifiable {
    public var start: Timestamp
    public var end: Timestamp
    public var unknown: [UserID]

    public var id: Double { start.milliseconds }

    enum CodingKeys: String, CodingKey { case start, end, unknown }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Timestamp.self, forKey: .start)
        end = try c.decode(Timestamp.self, forKey: .end)
        unknown = (try? c.decodeIfPresent([UserID].self, forKey: .unknown)) ?? []
    }

    public init(start: Timestamp, end: Timestamp, unknown: [UserID] = []) {
        self.start = start
        self.end = end
        self.unknown = unknown
    }
}

/// `calendarShare:freeSlots`.
public struct FreeSlots: Decodable, Equatable, Sendable {
    public var slots: [FreeSlot]
    public var members: [UserID]
    public var unknown: [UserID]
    public var truncated: Bool

    enum CodingKeys: String, CodingKey { case slots, members, unknown, truncated }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slots = (try? c.decodeIfPresent([FreeSlot].self, forKey: .slots)) ?? []
        members = (try? c.decodeIfPresent([UserID].self, forKey: .members)) ?? []
        unknown = (try? c.decodeIfPresent([UserID].self, forKey: .unknown)) ?? []
        truncated = (try? c.decodeIfPresent(Bool.self, forKey: .truncated)) ?? false
    }

    public init(slots: [FreeSlot] = [], members: [UserID] = [], unknown: [UserID] = [], truncated: Bool = false) {
        self.slots = slots
        self.members = members
        self.unknown = unknown
        self.truncated = truncated
    }
}

// MARK: - Clashes

/// Why one person cannot make a time: busy in their own calendar, at another
/// house event, or away.
public struct Clash: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case busy, event, away, other }

    public var userID: UserID
    public var reasons: [Reason]

    public var id: UserID { userID }

    public struct Reason: Decodable, Equatable, Hashable, Sendable {
        public var kind: Kind
        public var title: String?

        enum CodingKeys: String, CodingKey { case kind, title }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let raw = try? c.decodeIfPresent(String.self, forKey: .kind)
            kind = raw.flatMap(Kind.init(rawValue:)) ?? .other
            title = try? c.decodeIfPresent(String.self, forKey: .title)
        }
    }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case reasons
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        reasons = (try? c.decodeIfPresent([Reason].self, forKey: .reasons)) ?? []
    }

    /// The reason worth saying first: away, then an event, then busy.
    public var headline: Kind {
        if reasons.contains(where: { $0.kind == .away }) { return .away }
        if reasons.contains(where: { $0.kind == .event }) { return .event }
        return .busy
    }
}

// MARK: - Date polls

public enum PollAnswer: String, CaseIterable, Sendable, Identifiable, Decodable {
    case yes, maybe, no
    public var id: String { rawValue }
}

public struct TimePollOption: Decodable, Hashable, Sendable, Identifiable {
    public var id: String
    public var start: Timestamp
    public var end: Timestamp
    public var yes: Int
    public var maybe: Int
    public var no: Int

    enum CodingKeys: String, CodingKey { case id, start, end, yes, maybe, no }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        start = try c.decode(Timestamp.self, forKey: .start)
        end = try c.decode(Timestamp.self, forKey: .end)
        yes = c.decodeNumber(forKey: .yes)
        maybe = c.decodeNumber(forKey: .maybe)
        no = c.decodeNumber(forKey: .no)
    }
}

public struct TimePollVote: Decodable, Hashable, Sendable {
    public var userID: UserID
    public var optionID: String
    public var answer: PollAnswer?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case optionID = "option_id"
        case answer
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        optionID = try c.decode(String.self, forKey: .optionID)
        answer = c.decodeLenientIfPresent(PollAnswer.self, forKey: .answer)
    }
}

/// A "When suits everyone?" poll.
public struct TimePoll: Decodable, Identifiable, Hashable, Sendable {
    public var id: TimePollID
    public var title: String
    public var note: String?
    public var location: String?
    public var kind: EventKind
    public var isAllDay: Bool
    public var tzOffset: Int
    public var createdBy: UserID
    public var created: Timestamp
    public var options: [TimePollOption]
    public var votes: [TimePollVote]
    public var answeredBy: [UserID]
    public var bestOptionID: String?
    public var closedAt: Timestamp?
    public var chosenOptionID: String?
    public var eventID: EventID?
    /// `timePolls:detail` only: the event it became, while that still exists.
    public var event: LinkedEvent?

    public struct LinkedEvent: Decodable, Hashable, Sendable {
        public var title: String
        public var startsAt: Timestamp

        enum CodingKeys: String, CodingKey { case title, startsAt = "starts_at" }
    }

    public var isClosed: Bool { closedAt != nil }

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title, note, location, kind, options, votes, created, event
        case isAllDay = "is_all_day"
        case tzOffset = "tz_offset"
        case createdBy = "created_by"
        case answeredBy = "answered_by"
        case bestOptionID = "best_option_id"
        case closedAt = "closed_at"
        case chosenOptionID = "chosen_option_id"
        case eventID = "event_id"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(TimePollID.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        note = try? c.decodeIfPresent(String.self, forKey: .note)
        location = try? c.decodeIfPresent(String.self, forKey: .location)
        kind = c.decodeLenient(EventKind.self, forKey: .kind, default: .general)
        isAllDay = (try? c.decodeIfPresent(Bool.self, forKey: .isAllDay)) ?? false
        tzOffset = c.decodeNumber(forKey: .tzOffset)
        createdBy = try c.decode(UserID.self, forKey: .createdBy)
        created = (try? c.decodeIfPresent(Timestamp.self, forKey: .created)) ?? Timestamp(milliseconds: 0)
        options = (try? c.decodeIfPresent([TimePollOption].self, forKey: .options)) ?? []
        votes = (try? c.decodeIfPresent([TimePollVote].self, forKey: .votes)) ?? []
        answeredBy = (try? c.decodeIfPresent([UserID].self, forKey: .answeredBy)) ?? []
        bestOptionID = try? c.decodeIfPresent(String.self, forKey: .bestOptionID)
        closedAt = try? c.decodeIfPresent(Timestamp.self, forKey: .closedAt)
        chosenOptionID = try? c.decodeIfPresent(String.self, forKey: .chosenOptionID)
        eventID = try? c.decodeIfPresent(EventID.self, forKey: .eventID)
        event = try? c.decodeIfPresent(LinkedEvent.self, forKey: .event)
    }

    /// What `userID` said about an option, if anything.
    public func answer(of userID: UserID, for optionID: String) -> PollAnswer? {
        votes.first { $0.userID == userID && $0.optionID == optionID }?.answer
    }
}

/// `timePolls:byHome`.
public struct TimePolls: Decodable, Equatable, Sendable {
    public var open: [TimePoll]
    public var closed: [TimePoll]

    enum CodingKeys: String, CodingKey { case open, closed }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        open = (try? c.decodeIfPresent([TimePoll].self, forKey: .open)) ?? []
        closed = (try? c.decodeIfPresent([TimePoll].self, forKey: .closed)) ?? []
    }

    public init(open: [TimePoll] = [], closed: [TimePoll] = []) {
        self.open = open
        self.closed = closed
    }
}

extension TimePoll: Equatable {}
extension TimePollOption: Equatable {}
extension TimePollVote: Equatable {}
extension TimePoll.LinkedEvent: Equatable {}

// MARK: - Home for dinner?

public enum PresenceStatus: String, CaseIterable, Sendable, Identifiable, Decodable {
    case home, late, out
    public var id: String { rawValue }
}

public struct PresenceRow: Decodable, Equatable, Hashable, Sendable {
    public var userID: UserID
    public var day: String
    public var status: PresenceStatus?
    public var guests: Int

    enum CodingKeys: String, CodingKey { case userID = "user_id", day, status, guests }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userID = try c.decode(UserID.self, forKey: .userID)
        day = try c.decode(String.self, forKey: .day)
        status = c.decodeLenientIfPresent(PresenceStatus.self, forKey: .status)
        guests = c.decodeNumber(forKey: .guests)
    }
}

public struct PresenceDay: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public var day: String
    public var home: Int
    public var out: Int
    public var late: Int
    public var guests: Int
    /// The plates to cook for.
    public var eating: Int
    public var unanswered: [UserID]
    public var awayIDs: [UserID]

    public var id: String { day }

    enum CodingKeys: String, CodingKey {
        case day, home, out, late, guests, eating, unanswered
        case awayIDs = "away_ids"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        home = c.decodeNumber(forKey: .home)
        out = c.decodeNumber(forKey: .out)
        late = c.decodeNumber(forKey: .late)
        guests = c.decodeNumber(forKey: .guests)
        eating = c.decodeNumber(forKey: .eating)
        unanswered = (try? c.decodeIfPresent([UserID].self, forKey: .unanswered)) ?? []
        awayIDs = (try? c.decodeIfPresent([UserID].self, forKey: .awayIDs)) ?? []
    }

    public init(day: String, home: Int = 0, out: Int = 0, late: Int = 0, guests: Int = 0, eating: Int = 0, unanswered: [UserID] = [], awayIDs: [UserID] = []) {
        self.day = day
        self.home = home
        self.out = out
        self.late = late
        self.guests = guests
        self.eating = eating
        self.unanswered = unanswered
        self.awayIDs = awayIDs
    }
}

/// `presence:forRange`.
public struct PresenceRange: Decodable, Equatable, Sendable {
    public var rows: [PresenceRow]
    public var days: [PresenceDay]

    enum CodingKeys: String, CodingKey { case rows, days }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rows = (try? c.decodeIfPresent([PresenceRow].self, forKey: .rows)) ?? []
        days = (try? c.decodeIfPresent([PresenceDay].self, forKey: .days)) ?? []
    }

    public init(rows: [PresenceRow] = [], days: [PresenceDay] = []) {
        self.rows = rows
        self.days = days
    }

    public func day(_ key: String) -> PresenceDay? { days.first { $0.day == key } }

    public func answer(of userID: UserID, on key: String) -> PresenceStatus? {
        rows.first { $0.userID == userID && $0.day == key }?.status
    }
}

// MARK: - I'm away

public struct AwayRun: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public var id: AwayID
    public var userID: UserID
    public var from: String
    public var to: String
    public var note: String?

    enum CodingKeys: String, CodingKey { case id = "_id", userID = "user_id", from, to, note }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AwayID.self, forKey: .id)
        userID = try c.decode(UserID.self, forKey: .userID)
        from = try c.decode(String.self, forKey: .from)
        to = try c.decode(String.self, forKey: .to)
        note = try? c.decodeIfPresent(String.self, forKey: .note)
    }
}

/// Chores that fall due while their person is away (`away:choresToCover`).
public struct AwayCover: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public var awayID: AwayID
    public var userID: UserID
    public var chores: [Chore]

    public var id: AwayID { awayID }

    public struct Chore: Decodable, Equatable, Hashable, Sendable, Identifiable {
        public var id: TaskID
        public var title: String

        enum CodingKeys: String, CodingKey { case id = "_id", title }
    }

    enum CodingKeys: String, CodingKey { case awayID = "away_id", userID = "user_id", chores }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        awayID = try c.decode(AwayID.self, forKey: .awayID)
        userID = try c.decode(UserID.self, forKey: .userID)
        chores = (try? c.decodeIfPresent([Chore].self, forKey: .chores)) ?? []
    }
}

// MARK: - Dinner Plus

/// `meals:shopRange`.
public struct WeekShopResult: Decodable, Equatable, Sendable {
    public var added: Int
    public var skipped: Int
    public var recipes: Int

    enum CodingKeys: String, CodingKey { case added, skipped, recipes }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        added = c.decodeNumber(forKey: .added)
        skipped = c.decodeNumber(forKey: .skipped)
        recipes = c.decodeNumber(forKey: .recipes)
    }
}

/// `recipeImport:fromUrl`: a draft, saved by nobody until the person says so.
public struct ImportedRecipe: Decodable, Equatable, Sendable {
    public var title: String
    public var description: String?
    public var ingredients: [String]
    public var steps: [String]
    public var servings: Int?
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var imageURL: URL?
    public var sourceURL: String
    public var complete: Bool

    enum CodingKeys: String, CodingKey {
        case title, description, ingredients, steps, servings, prepMinutes, cookMinutes, imageUrl, sourceUrl, complete
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        description = try? c.decodeIfPresent(String.self, forKey: .description)
        ingredients = (try? c.decodeIfPresent([String].self, forKey: .ingredients)) ?? []
        steps = (try? c.decodeIfPresent([String].self, forKey: .steps)) ?? []
        servings = c.decodeNumberIfPresent(forKey: .servings)
        prepMinutes = c.decodeNumberIfPresent(forKey: .prepMinutes)
        cookMinutes = c.decodeNumberIfPresent(forKey: .cookMinutes)
        imageURL = (try? c.decodeIfPresent(String.self, forKey: .imageUrl)).flatMap { URL(string: $0) }
        sourceURL = (try? c.decodeIfPresent(String.self, forKey: .sourceUrl)) ?? ""
        complete = (try? c.decodeIfPresent(Bool.self, forKey: .complete)) ?? false
    }
}

extension TimePoll {
    /// This person's answer applied at once, before the server has heard it:
    /// the vote, and the option's tally to match.
    mutating func apply(_ answer: PollAnswer?, by userID: UserID, to optionID: String) {
        votes.removeAll { $0.userID == userID && $0.optionID == optionID }
        if let answer { votes.append(TimePollVote(userID: userID, optionID: optionID, answer: answer)) }
        if let index = options.firstIndex(where: { $0.id == optionID }) {
            let mine = votes.filter { $0.optionID == optionID }
            options[index].yes = mine.count { $0.answer == .yes }
            options[index].maybe = mine.count { $0.answer == .maybe }
            options[index].no = mine.count { $0.answer == .no }
        }
        answeredBy = Array(Set(votes.map(\.userID)))
    }
}

extension TimePollVote {
    init(userID: UserID, optionID: String, answer: PollAnswer?) {
        self.userID = userID
        self.optionID = optionID
        self.answer = answer
    }
}

extension PresenceRow {
    init(userID: UserID, day: String, status: PresenceStatus?, guests: Int) {
        self.userID = userID
        self.day = day
        self.status = status
        self.guests = guests
    }
}
