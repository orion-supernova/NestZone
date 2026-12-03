import ComposableArchitecture
import ConvexMobile
import Foundation

/// What Calendar Plus and Dinner Plus add, in one client: finding a time,
/// date polls, who is in for dinner, who is away, clashes, the week's
/// ingredients and a recipe from a link. Reads never refuse for a free house;
/// the writes that are Plus say `PRO_REQUIRED` (the paywall is the caller's
/// to open, so a background write never opens one over something else).
@DependencyClient
public struct CalendarPlusClient: Sendable {
    // MARK: Find a time, clashes
    public var freeSlots: @Sendable (_ homeID: HomeID, _ from: Date, _ to: Date, _ minutes: Int, _ members: [UserID]?, _ tzMinutes: Int) async throws -> FreeSlots
    public var clashes: @Sendable (_ homeID: HomeID, _ start: Date, _ end: Date, _ attendees: [UserID], _ excluding: EventID?, _ tzMinutes: Int) async throws -> [Clash]

    // MARK: Date polls
    public var polls: @Sendable (HomeID) -> AsyncThrowingStream<TimePolls, any Error> = { _ in .never }
    public var poll: @Sendable (TimePollID) -> AsyncThrowingStream<TimePoll?, any Error> = { _ in .never }
    public var createPoll: @Sendable (NewTimePoll) async throws -> Void
    public var vote: @Sendable (TimePollID, _ optionID: String, PollAnswer?) async throws -> Void
    public var closePoll: @Sendable (TimePollID, _ optionID: String) async throws -> EventID?
    public var removePoll: @Sendable (TimePollID) async throws -> Void

    // MARK: Home for dinner?
    public var presence: @Sendable (HomeID, _ from: String, _ to: String) -> AsyncThrowingStream<PresenceRange, any Error> = { _, _, _ in .never }
    public var setPresence: @Sendable (HomeID, _ day: String, PresenceStatus?, _ guests: Int) async throws -> Void

    // MARK: I'm away
    public var away: @Sendable (HomeID, _ from: String, _ to: String) -> AsyncThrowingStream<[AwayRun], any Error> = { _, _, _ in .never }
    public var choresToCover: @Sendable (HomeID, _ from: String, _ to: String, _ tzMinutes: Int) -> AsyncThrowingStream<[AwayCover], any Error> = { _, _, _, _ in .never }
    public var setAway: @Sendable (HomeID, _ from: String, _ to: String, _ note: String) async throws -> Void
    public var clearAway: @Sendable (AwayID) async throws -> Void

    // MARK: Dinner Plus
    public var mealsRange: @Sendable (HomeID, _ from: String, _ to: String) -> AsyncThrowingStream<[MealPlan], any Error> = { _, _, _ in .never }
    public var shopRange: @Sendable (HomeID, _ from: String, _ to: String) async throws -> WeekShopResult
    public var importRecipe: @Sendable (HomeID, _ url: String) async throws -> ImportedRecipe
}

/// A poll on its way to the server.
public struct NewTimePoll: Equatable, Sendable {
    public var homeID: HomeID
    public var title: String
    public var note: String
    public var location: String
    public var kind: EventKind
    public var isAllDay: Bool
    public var options: [DateInterval]

    public init(homeID: HomeID, title: String, note: String = "", location: String = "", kind: EventKind = .general, isAllDay: Bool = false, options: [DateInterval]) {
        self.homeID = homeID
        self.title = title
        self.note = note
        self.location = location
        self.kind = kind
        self.isAllDay = isAllDay
        self.options = options
    }
}

extension CalendarPlusClient: DependencyKey {
    public static let liveValue = CalendarPlusClient(
        freeSlots: { homeID, from, to, minutes, members, tz in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "from": from.convexMillis,
                "to": to.convexMillis,
                "durationMinutes": minutes.convexNumber,
                "timeZoneOffsetMinutes": tz.convexNumber,
            ]
            if let members { args["memberIds"] = members.map(\.rawValue) }
            return try await ConvexConnection.shared.first("calendarShare:freeSlots", args: args, as: FreeSlots.self)
        },
        clashes: { homeID, start, end, attendees, excluding, tz in
            var args: [String: ConvexEncodable?] = [
                "homeId": homeID,
                "start": start.convexMillis,
                "end": end.convexMillis,
                "timeZoneOffsetMinutes": tz.convexNumber,
            ]
            if !attendees.isEmpty { args["attendeeIds"] = attendees.map(\.rawValue) }
            if let excluding { args["excludeEventId"] = excluding }
            return try await ConvexConnection.shared.first("calendarShare:clashes", args: args, as: [Clash].self)
        },
        polls: { homeID in
            ConvexConnection.shared.subscribe(to: "timePolls:byHome", args: ["homeId": homeID], as: TimePolls.self)
        },
        poll: { id in
            ConvexConnection.shared.subscribe(to: "timePolls:detail", args: ["id": id], as: TimePoll?.self)
        },
        createPoll: { poll in
            let options: [ConvexEncodable?] = poll.options.map { interval in
                let option: [String: ConvexEncodable?] = [
                    "start": interval.start.convexMillis,
                    "end": interval.end.convexMillis,
                ]
                return option
            }
            var args: [String: ConvexEncodable?] = [
                "homeId": poll.homeID,
                "title": poll.title,
                "kind": poll.kind.rawValue,
                "options": options,
                "tzOffset": (TimeZone.current.secondsFromGMT() / 60).convexNumber,
            ]
            let note = poll.note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty { args["note"] = note }
            let location = poll.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if !location.isEmpty { args["location"] = location }
            if poll.isAllDay { args["isAllDay"] = true }
            try await ConvexConnection.shared.mutate("timePolls:create", args: args, as: String.self)
        },
        vote: { id, optionID, answer in
            var args: [String: ConvexEncodable?] = ["id": id, "optionId": optionID]
            // An explicit null takes the answer back.
            args["answer"] = answer.map(\.rawValue) ?? nil
            try await ConvexConnection.shared.mutate("timePolls:vote", args: args)
        },
        closePoll: { id, optionID in
            let answer = try await ConvexConnection.shared.mutate(
                "timePolls:close",
                args: ["id": id, "optionId": optionID],
                as: CloseAnswer.self
            )
            return answer.eventID
        },
        removePoll: { id in
            try await ConvexConnection.shared.mutate("timePolls:remove", args: ["id": id])
        },
        presence: { homeID, from, to in
            ConvexConnection.shared.subscribe(
                to: "presence:forRange",
                args: ["homeId": homeID, "from": from, "to": to],
                as: PresenceRange.self
            )
        },
        setPresence: { homeID, day, status, guests in
            var args: [String: ConvexEncodable?] = ["homeId": homeID, "day": day]
            args["status"] = status.map(\.rawValue) ?? nil
            if status != nil { args["guests"] = guests.convexNumber }
            try await ConvexConnection.shared.mutate("presence:set", args: args, presentsPaywall: false)
        },
        away: { homeID, from, to in
            ConvexConnection.shared.subscribe(
                to: "away:forRange",
                args: ["homeId": homeID, "from": from, "to": to],
                as: [AwayRun].self
            )
        },
        choresToCover: { homeID, from, to, tz in
            ConvexConnection.shared.subscribe(
                to: "away:choresToCover",
                args: ["homeId": homeID, "from": from, "to": to, "timeZoneOffsetMinutes": tz.convexNumber],
                as: [AwayCover].self
            )
        },
        setAway: { homeID, from, to, note in
            var args: [String: ConvexEncodable?] = ["homeId": homeID, "from": from, "to": to]
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { args["note"] = trimmed }
            try await ConvexConnection.shared.mutate("away:set", args: args, as: String.self, presentsPaywall: false)
        },
        clearAway: { id in
            try await ConvexConnection.shared.mutate("away:clear", args: ["id": id])
        },
        mealsRange: { homeID, from, to in
            ConvexConnection.shared.subscribe(
                to: "meals:range",
                args: ["homeId": homeID, "from": from, "to": to],
                as: [MealPlan].self
            )
        },
        shopRange: { homeID, from, to in
            try await ConvexConnection.shared.mutate(
                "meals:shopRange",
                args: ["homeId": homeID, "from": from, "to": to],
                as: WeekShopResult.self,
                presentsPaywall: false
            )
        },
        importRecipe: { homeID, url in
            try await ConvexConnection.shared.act(
                "recipeImport:fromUrl",
                args: ["homeId": homeID, "url": url],
                as: ImportedRecipe.self
            )
        }
    )

    /// `{ eventId, alreadyClosed }`.
    private struct CloseAnswer: Decodable {
        let eventID: EventID?

        enum CodingKeys: String, CodingKey { case eventID = "eventId" }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            eventID = try? c.decodeIfPresent(EventID.self, forKey: .eventID)
        }
    }

    public static let testValue = CalendarPlusClient()
    public static let previewValue = CalendarPlusClient()
}

extension DependencyValues {
    public var calendarPlus: CalendarPlusClient {
        get { self[CalendarPlusClient.self] }
        set { self[CalendarPlusClient.self] = newValue }
    }
}
