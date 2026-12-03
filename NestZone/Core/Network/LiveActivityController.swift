import ActivityKit
import ConvexMobile
import Foundation
import OSLog

/// The server-driven Live Activities (shopping trip, movie night, Tonight):
/// tells the server which tokens can reach this phone, and starts the two the
/// phone starts itself. The server keeps them up to date; nothing here draws.
///
/// What the server needs, and when it gets it:
/// - a **push-to-start token** per type (Tonight, which the server starts at
///   16:00; movie night too), re-sent on every change and launch;
/// - each running activity's **update token** with what it shows (`kind`,
///   `homeId`, `ref`), including those the server started (their attributes
///   carry the house and day);
/// - an **end** when an activity ends or is dismissed, so nothing is pushed to
///   a card that is gone, and an **unregister** at sign-out.
actor LiveActivityController {
    static let shared = LiveActivityController()

    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "LiveActivity")

    private enum Kind: String {
        case shoppingTrip, movieNight, tonight
    }

    /// Activity id -> the update token last registered for it.
    private var tokens: [String: String] = [:]
    private var watchers: [String: [Task<Void, Never>]] = [:]
    private var startTokens: Set<String> = []

    // MARK: Observing

    /// Runs for the life of the session: ends when its task is cancelled.
    func observe() async {
        await LiveActivityChannel.shared.install { [self] command in try await handle(command) }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.followStartTokens(TonightAttributes.self, kind: .tonight) }
            group.addTask { await self.followStartTokens(MovieNightAttributes.self, kind: .movieNight) }
            group.addTask {
                await self.followActivities(ShoppingTripAttributes.self, kind: .shoppingTrip) { ($0.homeId, $0.tripId) }
            }
            group.addTask {
                await self.followActivities(MovieNightAttributes.self, kind: .movieNight) { ($0.homeId, $0.pollId) }
            }
            group.addTask {
                await self.followActivities(TonightAttributes.self, kind: .tonight) { ($0.homeId, "\($0.homeId):\($0.day)") }
            }
        }
        // No cleanup here: a newer `observe` may already own the watchers, and
        // `signedOut` clears them when the session really ends.
    }

    private nonisolated func followStartTokens<A: ActivityAttributes>(_: A.Type, kind: Kind) async {
        for await data in Activity<A>.pushToStartTokenUpdates {
            let token = Self.hex(data)
            await rememberStartToken(token)
            await Self.retrying {
                var args: [String: ConvexEncodable?] = [
                    "kind": kind.rawValue,
                    "token": token,
                    "environment": APNSEnvironment.current,
                    "appVersion": AppVersion.current.raw,
                    // The server starts Tonight at 16:00 house time; this is
                    // the phone's own zone.
                    "timeZone": TimeZone.current.identifier,
                ]
                if let device = PushTokenMemory.standard.remembered { args["deviceToken"] = device }
                try await ConvexConnection.shared.mutate("liveActivity:registerStartToken", args: args)
            }
        }
    }

    /// Every running activity of this type (those from before this launch,
    /// those the server started, those started here) gets its token watched.
    private nonisolated func followActivities<A: ActivityAttributes & Sendable>(
        _: A.Type,
        kind: Kind,
        describe: @escaping @Sendable (A) -> (homeId: String, ref: String)
    ) async {
        for activity in Activity<A>.activities {
            let d = describe(activity.attributes)
            await watch(A.self, id: activity.id, kind: kind, homeId: d.homeId, ref: d.ref)
        }
        for await activity in Activity<A>.activityUpdates {
            let d = describe(activity.attributes)
            await watch(A.self, id: activity.id, kind: kind, homeId: d.homeId, ref: d.ref)
        }
    }

    private func rememberStartToken(_ token: String) { startTokens.insert(token) }

    private func watch<A: ActivityAttributes & Sendable>(
        _: A.Type, id: String, kind: Kind, homeId: String, ref: String
    ) {
        guard watchers[id] == nil else { return }
        watchers[id] = [
            Task { await self.pumpTokens(A.self, id: id, kind: kind, homeId: homeId, ref: ref) },
            Task { await self.pumpState(A.self, id: id) },
        ]
    }

    private nonisolated func pumpTokens<A: ActivityAttributes>(
        _: A.Type, id: String, kind: Kind, homeId: String, ref: String
    ) async {
        guard let activity = Activity<A>.activities.first(where: { $0.id == id }) else { return }
        for await data in activity.pushTokenUpdates {
            let token = Self.hex(data)
            let old = await remember(token, for: id)
            let registered = await Self.retrying {
                var args: [String: ConvexEncodable?] = [
                    "kind": kind.rawValue,
                    "homeId": homeId,
                    "ref": ref,
                    "token": token,
                    "environment": APNSEnvironment.current,
                    "timeZone": TimeZone.current.identifier,
                ]
                if let device = PushTokenMemory.standard.remembered { args["deviceToken"] = device }
                try await ConvexConnection.shared.mutate("liveActivity:registerActivity", args: args)
            }
            // iOS rotated the token: the old one reaches nothing now.
            if registered, let old, old != token {
                try? await ConvexConnection.shared.mutate("liveActivity:endActivity", args: ["token": old])
            }
        }
    }

    private nonisolated func pumpState<A: ActivityAttributes>(_: A.Type, id: String) async {
        guard let activity = Activity<A>.activities.first(where: { $0.id == id }) else { return }
        for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
            await finished(id: id)
            return
        }
    }

    private func remember(_ token: String, for id: String) -> String? {
        let old = tokens[id]
        tokens[id] = token
        return old
    }

    /// Over or swiped away: the server stops pushing to it.
    private func finished(id: String) async {
        let token = tokens.removeValue(forKey: id)
        watchers.removeValue(forKey: id)?.forEach { $0.cancel() }
        guard let token else { return }
        try? await ConvexConnection.shared.mutate("liveActivity:endActivity", args: ["token": token])
    }

    private func stopWatching() {
        watchers.values.joined().forEach { $0.cancel() }
        watchers = [:]
    }

    // MARK: Starting

    private static func canStart() -> Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    private static var themeID: String? { UserDefaults.standard.string(forKey: "appTheme") }

    private static var localeID: String? {
        UserDefaults.standard.string(forKey: "appLanguage")
            .flatMap(AppLanguage.init(rawValue:))?.explicitLocale?.identifier
    }

    /// "I'm going shopping": the activity with its update token on, which the
    /// watcher registers with the server. One trip at a time; asking again for
    /// the same trip only refreshes it.
    func startShopping(homeID: String, tripID: String, state: ShoppingTripAttributes.ContentState) async {
        guard Self.canStart() else { return }
        if let same = Activity<ShoppingTripAttributes>.activities.first(where: { $0.attributes.tripId == tripID }) {
            await same.update(ActivityContent(state: state, staleDate: nil))
            return
        }
        for other in Activity<ShoppingTripAttributes>.activities {
            await other.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = ShoppingTripAttributes(
            homeId: homeID, homeName: "", tripId: tripID, themeID: Self.themeID, localeID: Self.localeID
        )
        do {
            let activity = try Activity<ShoppingTripAttributes>.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: .token
            )
            watch(ShoppingTripAttributes.self, id: activity.id, kind: .shoppingTrip, homeId: homeID, ref: tripID)
        } catch {
            Self.log.error("shopping start refused: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Back home: the card says so for a few seconds, then goes. The server's
    /// own end push does the same for the other phones.
    func endShopping(tripID: String) async {
        for activity in Activity<ShoppingTripAttributes>.activities where activity.attributes.tripId == tripID {
            var state = activity.content.state
            state.ended = true
            await activity.end(
                ActivityContent(state: state, staleDate: nil),
                dismissalPolicy: .after(.now.addingTimeInterval(8))
            )
        }
    }

    /// The round is open on this phone: its card goes up once. The server
    /// fills in the votes as soon as the token is registered.
    func openMovieRound(homeID: String, pollID: String, title: String) async {
        guard Self.canStart() else { return }
        guard !Activity<MovieNightAttributes>.activities.contains(where: { $0.attributes.pollId == pollID }) else { return }
        for other in Activity<MovieNightAttributes>.activities {
            await other.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = MovieNightAttributes(
            pollId: pollID, title: title, homeId: homeID, themeID: Self.themeID, localeID: Self.localeID
        )
        let state = MovieNightAttributes.ContentState(
            title: title, members: 0, voted: 0, finished: 0, leader: nil, winner: nil,
            updatedAt: Date().timeIntervalSince1970
        )
        do {
            let activity = try Activity<MovieNightAttributes>.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: .token
            )
            watch(MovieNightAttributes.self, id: activity.id, kind: .movieNight, homeId: homeID, ref: pollID)
        } catch {
            Self.log.error("movie start refused: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Rounds that are closed: a card still up for one goes at once. The
    /// server's end push does the same, when it has this phone's token; this
    /// is for when it did not.
    func endMovieRounds(pollIDs: Set<String>) async {
        for activity in Activity<MovieNightAttributes>.activities where pollIDs.contains(activity.attributes.pollId) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    // MARK: Buttons and sign-out

    /// The server first: the card goes only once the trip is really over, and
    /// a failure reaches the intent, so the card stays for another try.
    private func handle(_ command: LiveCommand) async throws {
        switch command {
        case .endShoppingTrip(let tripID):
            try await ConvexConnection.shared.mutate("shopping:endTrip", args: ["tripId": tripID])
            await endShopping(tripID: tripID)
        }
    }

    /// Before the session goes: nothing of this house stays on the lock
    /// screen, and the server forgets every token of this phone.
    func signedOut() async {
        let known = Array(tokens.values) + Array(startTokens)
        await stopWatching()
        tokens = [:]
        startTokens = []
        for activity in Activity<ShoppingTripAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        for activity in Activity<MovieNightAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        for activity in Activity<TonightAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        var args: [String: ConvexEncodable?] = ["tokens": known.map { $0 as ConvexEncodable? }]
        if let device = PushTokenMemory.standard.remembered { args["deviceToken"] = device }
        try? await ConvexConnection.shared.mutate("liveActivity:unregisterLive", args: args)
    }

    // MARK: Helpers

    private nonisolated static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    /// A registration the network dropped is tried again a few times: nothing
    /// else would, because ActivityKit hands each token over once.
    @discardableResult
    private nonisolated static func retrying(_ work: @Sendable () async throws -> Void) async -> Bool {
        for attempt in 1...5 {
            do {
                try await work()
                return true
            } catch is CancellationError {
                return false
            } catch {
                // Not found, invalid, signed out: asking again changes nothing.
                switch AppError(error) {
                case .refused, .validation, .notAuthenticated, .cancelled: return false
                default: break
                }
                log.error("registration failed (\(attempt)): \(error.localizedDescription, privacy: .public)")
                try? await Task.sleep(for: .seconds(attempt * 3))
            }
        }
        return false
    }
}
