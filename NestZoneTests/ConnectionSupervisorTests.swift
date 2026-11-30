import Combine
import ComposableArchitecture
import ConvexMobile
import Foundation
import Testing
@testable import NestZone

@Suite("Network resilience")
struct ConnectionSupervisorTests {

    // MARK: - Test doubles

    private final class MockManagedClient: ManagedConvexClient, @unchecked Sendable {
        let authSubject = CurrentValueSubject<AuthState<ConvexAuthTokens>, Never>(.unauthenticated)
        private let socketSubject: CurrentValueSubject<Bool, Never>
        private let loginHandler: @Sendable (MockManagedClient) async -> Result<ConvexAuthTokens, any Error>
        private let probeHandler: @Sendable () async -> Bool

        private let lock = NSLock()
        private(set) var retireCount = 0
        private(set) var probeCount = 0

        init(
            initialConnected: Bool = false,
            loginHandler: @escaping @Sendable (MockManagedClient) async -> Result<ConvexAuthTokens, any Error> = { client in
                client.setSocketConnected(true)
                return .success(ConvexAuthTokens(token: "jwt", refreshToken: "refresh"))
            },
            probeHandler: @escaping @Sendable () async -> Bool = { true }
        ) {
            self.socketSubject = CurrentValueSubject<Bool, Never>(initialConnected)
            self.loginHandler = loginHandler
            self.probeHandler = probeHandler
        }

        var authStatePublisher: AnyPublisher<AuthState<ConvexAuthTokens>, Never> {
            authSubject.eraseToAnyPublisher()
        }

        var isSocketConnected: Bool { socketSubject.value }

        var tokenSink: @Sendable (String?) -> Void { { _ in } }

        func setSocketConnected(_ connected: Bool) {
            socketSubject.send(connected)
        }

        func observeSocketState(_ onChange: @escaping @Sendable (Bool) -> Void) -> AnyCancellable {
            socketSubject.removeDuplicates().sink(receiveValue: onChange)
        }

        func loginFromCache() async -> Result<ConvexAuthTokens, any Error> {
            await loginHandler(self)
        }

        func probe(timeout: Duration) async -> Bool {
            lock.withLock { probeCount += 1 }
            return await probeHandler()
        }

        func retire() async {
            lock.withLock { retireCount += 1 }
        }
    }

    private final class Harness: @unchecked Sendable {
        private let lock = NSLock()
        var currentNow = Date(timeIntervalSince1970: 1_700_000_000)
        var createdClients: [MockManagedClient] = []
        var connectionChanges: [Bool] = []
        var refreshCalls: [Bool] = []
        var resetTransportCount = 0
        var storedSession = true
        var tokenExpiringSoon = false
        var refreshOutcome: ConvexAppleAuthProvider.RefreshOutcome = .refreshed

        var nextClientFactory: @Sendable () -> MockManagedClient = { MockManagedClient() }

        let supervisor: ConnectionSupervisor

        init(initialProbe: @escaping @Sendable () async -> Bool = { true }) {
            let box = UncheckedBox<Harness>()
            let initial = MockManagedClient(initialConnected: true, probeHandler: initialProbe)
            initial.authSubject.send(.authenticated(ConvexAuthTokens(token: "jwt-0", refreshToken: "r-0")))
            // The first client is `initial`; every one after it comes from
            // `nextClientFactory`.
            let made = LockIsolated(false)
            let environment = ConnectionSupervisor.Environment(
                makeClient: {
                    let isFirst = made.withValue { done -> Bool in
                        defer { done = true }
                        return !done
                    }
                    if isFirst { return initial }
                    let harness = box.value!
                    let client = harness.nextClientFactory()
                    harness.lock.withLock { harness.createdClients.append(client) }
                    return client
                },
                hasStoredSession: { box.value!.lock.withLock { box.value!.storedSession } },
                isTokenExpiringSoon: { _ in box.value!.lock.withLock { box.value!.tokenExpiringSoon } },
                timeUntilProactiveRefresh: { _ in nil },
                refreshActiveSession: { force, _ in
                    box.value!.lock.withLock {
                        box.value!.refreshCalls.append(force)
                        return box.value!.refreshOutcome
                    }
                },
                resetActionTransport: { box.value!.lock.withLock { box.value!.resetTransportCount += 1 } },
                reuseNextLogin: {},
                forceRefreshNextLogin: {},
                now: { box.value!.lock.withLock { box.value!.currentNow } },
                sleep: { duration in try await Task.sleep(for: duration) },
                observeLifecycle: false
            )
            self.supervisor = ConnectionSupervisor(environment: environment, initialActive: true) { connected in
                box.value?.lock.withLock { box.value?.connectionChanges.append(connected) }
            }
            box.value = self
            createdClients.append(initial)
            supervisor.start { true }
        }

        func advance(_ seconds: TimeInterval) {
            lock.withLock { currentNow = currentNow.addingTimeInterval(seconds) }
        }

        var initialClient: MockManagedClient { createdClients[0] }
    }

    private final class UncheckedBox<T>: @unchecked Sendable {
        var value: T?
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        _ predicate: @escaping @Sendable () -> Bool
    ) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !predicate(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return predicate()
    }

    // MARK: - Tests

    @Test("Fast connect during loginFromCache is never missed and retires the old client")
    func fastConnectObservedAndOldClientRetired() async {
        let harness = Harness()
        let first = harness.initialClient
        #expect(harness.supervisor.currentEpoch == 0)

        harness.nextClientFactory = {
            MockManagedClient { client in
                client.setSocketConnected(true)
                return .success(ConvexAuthTokens(token: "jwt-1", refreshToken: "r-1"))
            }
        }

        harness.supervisor.didEnterBackground()
        harness.advance(15)
        harness.supervisor.didBecomeActiveOrForeground(fromForegroundNotification: true)

        let rebuilt = await waitUntil { harness.supervisor.currentEpoch == 1 }
        #expect(rebuilt)
        // Fresh client emitted `.connected` inside loginFromCache before swap:
        // supervisor must report connected immediately, never `false`.
        #expect(harness.connectionChanges.last == true)
        #expect(await waitUntil { first.retireCount == 1 })
    }

    @Test("Short wake runs health probe and keeps healthy socket without rebuilding")
    func shortWakeHealthyProbeKeepsSocket() async {
        let harness = Harness()

        harness.supervisor.didEnterBackground()
        harness.advance(5) // > probeAwayThreshold (2s), <= awayLimit (10s)
        harness.supervisor.didBecomeActiveOrForeground(fromForegroundNotification: false)

        #expect(await waitUntil { harness.initialClient.probeCount == 1 })
        #expect(harness.supervisor.currentEpoch == 0)
    }

    @Test("Short wake with dead half-open socket fails probe and immediately rebuilds")
    func shortWakeFailedProbeTriggersRebuild() async {
        let harness = Harness(initialProbe: { false })

        harness.supervisor.didEnterBackground()
        harness.advance(4)
        harness.supervisor.didBecomeActiveOrForeground(fromForegroundNotification: false)

        #expect(await waitUntil { harness.supervisor.currentEpoch == 1 })
    }

    @Test("A write that got no answer rebuilds only if the server stays silent")
    func writeTimeoutProbesBeforeRebuilding() async {
        let alive = Harness()
        alive.supervisor.noteWriteTimeout("tmdb:slow")
        #expect(await waitUntil { alive.initialClient.probeCount == 1 })
        #expect(alive.supervisor.currentEpoch == 0)

        let dead = Harness(initialProbe: { false })
        dead.supervisor.noteWriteTimeout("tasks:create")
        #expect(await waitUntil { dead.supervisor.currentEpoch == 1 })
    }

    @Test("A long stretch inactive without backgrounding probes instead of reconnecting")
    func inactiveWithoutBackgroundOnlyProbes() async {
        let harness = Harness()
        harness.supervisor.willResignActive()
        harness.advance(12)
        harness.supervisor.didBecomeActiveOrForeground(fromForegroundNotification: false)

        #expect(await waitUntil { harness.initialClient.probeCount == 1 })
        #expect(harness.supervisor.currentEpoch == 0)
    }

    @Test("Network change while backgrounded forces immediate reconnect on wake even after 1 second")
    func networkChangeWhileBackgroundedReconnectsOnWake() async {
        let harness = Harness()
        // Seed initial path signature.
        harness.supervisor.handlePathUpdate(satisfied: true, signature: "wifi")
        harness.supervisor.didEnterBackground()
        harness.supervisor.handlePathUpdate(satisfied: true, signature: "cellular")
        harness.advance(1)
        harness.supervisor.didBecomeActiveOrForeground(fromForegroundNotification: true)

        #expect(await waitUntil { harness.supervisor.currentEpoch == 1 })
    }

    @Test("Urgent network recovery preempts a sleeping backoff timer")
    func urgentReconnectPreemptsBackoff() async {
        let harness = Harness()
        let shouldFail = LockIsolated(true)
        harness.nextClientFactory = {
            MockManagedClient { client in
                if shouldFail.value {
                    return .failure(ConvexAuthError.unreachable)
                }
                client.setSocketConnected(true)
                return .success(ConvexAuthTokens(token: "jwt", refreshToken: "r"))
            }
        }

        // First rebuild fails and schedules a 2s+ backoff sleep.
        harness.supervisor.reconnect("initial-fail", urgent: true)
        #expect(await waitUntil { harness.createdClients.count >= 2 })
        try? await Task.sleep(for: .milliseconds(50))

        // Now network comes back urgently with a working response -> preempts backoff!
        shouldFail.setValue(false)
        harness.supervisor.handlePathUpdate(satisfied: true, signature: "wifi")
        harness.supervisor.handlePathUpdate(satisfied: true, signature: "cellular")

        #expect(await waitUntil(timeout: .seconds(2)) { harness.supervisor.currentEpoch == 1 })
    }

    @Test("Concurrent auth rejections coalesce into a single JWT refresh")
    func concurrentAuthRejectionsCoalesce() async {
        let harness = Harness()
        let results = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    await harness.supervisor.noteAuthRejectionAndWait()
                }
            }
            var out: [Bool] = []
            for await result in group { out.append(result) }
            return out
        }

        #expect(results == [true, true, true, true, true])
        #expect(harness.refreshCalls == [true])

        // Straight afterwards: retry with what there is, no second exchange.
        #expect(await harness.supervisor.noteAuthRejectionAndWait())
        #expect(harness.refreshCalls == [true])
    }

    @Test("A refused refresh token ends the session instead of leaving it signed in")
    func refusedRefreshEndsSession() async {
        let harness = Harness()
        harness.refreshOutcome = .noSession

        #expect(await harness.supervisor.noteAuthRejectionAndWait() == false)
        if case .unauthenticated = harness.supervisor.authState.value {} else {
            Issue.record("the session was not ended")
        }
    }

    @Test("A delivery does not call a dead socket connected")
    func deliveryDoesNotOverrideSocket() async {
        let harness = Harness()
        harness.supervisor.socketStateChanged(connected: false)
        harness.supervisor.noteDelivery()

        #expect(harness.connectionChanges.last == false)
    }

    @Test("A JWT's life is counted from when it arrived, not from the phone's clock")
    func expiryIgnoresClockSkew() {
        let claims = Data(#"{"iat":1000,"exp":4600}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        let now = Date(timeIntervalSince1970: 9_000_000)

        let expiry = ConvexAppleAuthProvider.expiry(of: "h.\(claims).s", receivedAt: now)

        #expect(expiry == now.addingTimeInterval(3600))
    }

    @Test("Sleeping retry waiters wake up immediately when the socket connects")
    func retryWaitersWakeOnConnect() async {
        let harness = Harness()
        harness.supervisor.socketStateChanged(connected: false)

        let started = ContinuousClock.now
        let sleeper = Task {
            await harness.supervisor.sleepUntilRetryOrWake(.seconds(30))
        }
        try? await Task.sleep(for: .milliseconds(30))
        harness.supervisor.socketStateChanged(connected: true)
        await sleeper.value

        #expect(started.duration(to: .now) < .seconds(2))
    }

    @Test("AppError classifies auth rejections, deterministic server refusals, and decode InternalErrors")
    func appErrorClassification() {
        #expect(AppError.server("Uncaught Error: Not authenticated").isAuthRejection)
        #expect(AppError.server("Unauthenticated call").isAuthRejection)
        #expect(!AppError.offline.isAuthRejection)

        #expect(AppError.server("ArgumentValidationError: Path: .homeId").isDeterministicServerRefusal)
        #expect(AppError.server("Not a member of this home").isDeterministicServerRefusal)
        #expect(AppError.server("Uncaught Error: Poll not found").isDeterministicServerRefusal)
        #expect(!AppError.server("The signed transaction JWS is invalid").isAuthRejection)
        #expect(!AppError.server("Hit 1s timeout under load").isDeterministicServerRefusal)

        #expect(
            AppError.fromInternalError(
                "The data couldn’t be read because it isn’t in the correct format.",
                isConnected: false
            ) == .decoding("The data couldn’t be read because it isn’t in the correct format.")
        )
        #expect(AppError.fromInternalError("WebSocket closed", isConnected: false) == .offline)
        #expect(AppError.fromInternalError("WebSocket closed", isConnected: true) == .server("WebSocket closed"))
    }
}

@Suite("Release check")
struct ReleaseCheckTests {
    @Test("Each install is only offered what it can update to")
    func offeredVersionFollowsTheInstall() {
        let check = ReleaseCheck(storeVersion: "1.14.7", testFlightVersion: "2.0.5")

        #expect(check.offeredVersion(testFlight: true) == "2.0.5")
        #expect(check.offeredVersion(testFlight: false) == "1.14.7")
        #expect(ReleaseCheck(storeVersion: "1.14.7").offeredVersion(testFlight: true) == nil)
    }

    @Test("A server that does not send a TestFlight version still decodes")
    func oldServerAnswerDecodes() throws {
        let data = Data(#"{"storeVersion":"1.14.7","changelogVersion":"2.0.4","checkedAt":1}"#.utf8)

        let check = try JSONDecoder().decode(ReleaseCheck.self, from: data)

        #expect(check.testFlightVersion == nil)
        #expect(check.storeVersion == "1.14.7")
    }
}

@Suite("Invite links")
struct InviteLinkTests {
    @Test("The short link and the older long one both open an invite")
    func bothAddressesWork() {
        let short = URL(string: "https://nestzone.walhallaa.com/j/Ab3_dE-9fGh2")!
        let long = URL(string: "https://nestzone-convex-api.walhallaa.com/.well-known/join/Jdp-YAiLmVS5wzkf39e3Pg")!

        #expect(InviteLink.token(from: short) == "Ab3_dE-9fGh2")
        #expect(InviteLink.token(from: long) == "Jdp-YAiLmVS5wzkf39e3Pg")
        #expect(InviteLink.token(from: URL(string: "nestzone://join/Ab3_dE-9fGh2")!) == "Ab3_dE-9fGh2")
    }

    @Test("Another site, another path or an old invite code is not an invite link")
    func everythingElseIsRefused() {
        #expect(InviteLink.token(from: URL(string: "https://example.com/j/Ab3_dE-9fGh2")!) == nil)
        #expect(InviteLink.token(from: URL(string: "https://nestzone.walhallaa.com/x/Ab3_dE-9fGh2")!) == nil)
        #expect(InviteLink.token(in: "6F9619FF-8B86-D011-B42D-00C04FC964FF") == nil)
    }
}
