import Combine
import ConvexMobile
import Network
import UIKit
import os

// MARK: - Abstractions for testability

protocol ManagedConvexClient: AnyObject, Sendable {
    var authStatePublisher: AnyPublisher<AuthState<ConvexAuthTokens>, Never> { get }
    var isSocketConnected: Bool { get }
    /// Where a refreshed JWT for *this* client goes. Does nothing once the
    /// client is retired.
    var tokenSink: @Sendable (String?) -> Void { get }
    func observeSocketState(_ onChange: @escaping @Sendable (Bool) -> Void) -> AnyCancellable
    func loginFromCache() async -> Result<ConvexAuthTokens, any Error>
    /// Whether the server answers anything at all, within `timeout`.
    func probe(timeout: Duration) async -> Bool
    func retire() async
}

/// Production `ManagedConvexClient` backed by `ConvexClientWithAuth` +
/// `ClientAuthAdapter`.
///
/// Tracks `watchWebSocketState()` from the moment the client is created so a
/// `.connected` transition that happens during `loginFromCache()` is never lost
/// (the SDK's `WebSocketStateAdapter` uses a `PassthroughSubject` with no
/// replay).
final class LiveManagedClient: ManagedConvexClient, @unchecked Sendable {
    let rawClient: ConvexClientWithAuth<ConvexAuthTokens>
    private let adapter: ClientAuthAdapter
    private let socketSubject = CurrentValueSubject<Bool, Never>(false)
    private let socketCancellable: AnyCancellable

    init(deploymentURL: String, provider: ConvexAppleAuthProvider) {
        let adapter = provider.makeClientAdapter()
        let client = ConvexClientWithAuth(deploymentUrl: deploymentURL, authProvider: adapter)
        // Held from birth: see `ConvexClientKeeper`.
        ConvexClientKeeper.shared.hold(client)
        self.adapter = adapter
        self.rawClient = client
        let subject = socketSubject
        self.socketCancellable = client.watchWebSocketState().sink { state in
            let connected = if case .connected = state { true } else { false }
            subject.send(connected)
        }
    }

    /// However it is let go (retired, or a replacement that never signed in),
    /// its Rust half is freed by the keeper once nothing else refers to it.
    deinit {
        ConvexClientKeeper.shared.sweepSoon()
    }

    var authStatePublisher: AnyPublisher<AuthState<ConvexAuthTokens>, Never> {
        rawClient.authState
    }

    var isSocketConnected: Bool {
        socketSubject.value
    }

    var tokenSink: @Sendable (String?) -> Void {
        adapter.tokenSink
    }

    func observeSocketState(_ onChange: @escaping @Sendable (Bool) -> Void) -> AnyCancellable {
        socketSubject
            .removeDuplicates()
            .sink(receiveValue: onChange)
    }

    func loginFromCache() async -> Result<ConvexAuthTokens, any Error> {
        await rawClient.loginFromCache()
    }

    /// A round trip to the server, proved by a query nobody has asked before:
    /// the Rust client hands a second subscriber to a query it already holds
    /// the cached value without asking anybody, so `users:me` would answer
    /// from memory on a dead socket.
    ///
    /// Any answer from the server counts, an error included (a backend that
    /// does not have `health:ping` yet still proves the socket is alive).
    func probe(timeout: Duration) async -> Bool {
        let box = ProbeClientBox(rawClient)
        let nonce = UUID().uuidString
        do {
            return try await Deadline.run(timeout) {
                let gate = ProbeGate()
                let subscription = CancellableBoxPublic()
                // Also what keeps the subscription alive while we wait: nothing
                // else holds it.
                defer { subscription.cancel() }
                return try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, any Error>) in
                        gate.arm(continuation)
                        subscription.cancellable = box.client
                            .subscribe(
                                to: "health:ping",
                                with: ["nonce": nonce],
                                yielding: ConvexConnection.Discarded?.self
                            )
                            .sink(
                                receiveCompletion: { completion in
                                    guard case let .failure(error) = completion else {
                                        return gate.finish(.success(false))
                                    }
                                    switch error {
                                    case .ServerError, .ConvexError: gate.finish(.success(true))
                                    case .InternalError: gate.finish(.success(false))
                                    }
                                },
                                receiveValue: { _ in gate.finish(.success(true)) }
                            )
                    }
                } onCancel: {
                    gate.finish(.failure(CancellationError()))
                }
            }
        } catch {
            return false
        }
    }

    func retire() async {
        adapter.retire()
        socketCancellable.cancel()
        await rawClient.logout()
    }
}

private final class ProbeClientBox: @unchecked Sendable {
    let client: ConvexClientWithAuth<ConvexAuthTokens>
    init(_ client: ConvexClientWithAuth<ConvexAuthTokens>) { self.client = client }
}

private final class ProbeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, any Error>?
    private var settled = false
    private var pendingResult: Result<Bool, any Error>?

    func arm(_ continuation: CheckedContinuation<Bool, any Error>) {
        let early = lock.withLock { () -> Result<Bool, any Error>? in
            if let pendingResult { return pendingResult }
            self.continuation = continuation
            return nil
        }
        if let early { continuation.resume(with: early) }
    }

    func finish(_ result: Result<Bool, any Error>) {
        let cont = lock.withLock { () -> CheckedContinuation<Bool, any Error>? in
            guard !settled else { return nil }
            settled = true
            pendingResult = result
            defer { continuation = nil }
            return continuation
        }
        cont?.resume(with: result)
    }
}

private final class OnceBox: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func finish(_ body: () -> Void) {
        let shouldRun = lock.withLock { () -> Bool in
            guard !done else { return false }
            done = true
            return true
        }
        if shouldRun { body() }
    }
}

// MARK: - ConnectionSupervisor

/// Keeps the app's connection and auth session alive across everything a phone
/// does to it: screen locks, backgrounding, idle foreground stretches, Wi-Fi to
/// cellular handovers, and JWT expirations.
///
/// Key guarantees:
/// - **No missed socket state**: websocket state is observed from client
///   creation (before `loginFromCache`), so a fast connect is never missed.
/// - **Clean client retirement**: replaced clients have `logout()` called via
///   a retired `ClientAuthAdapter`, breaking `ConvexClientWithAuth`'s internal
///   retain cycle without touching Keychain or server session.
/// - **Waking up**: more than 10 s in the background, or a network change
///   while away, replaces the socket at once; a shorter absence or a stretch
///   inactive (Control Center, a system sheet) is probed first and replaced only
///   if nothing answers. While the app is in front, the Rust client's own
///   30 s silence check covers a socket that dies, and the JWT is refreshed
///   3 minutes before `exp`.
/// - **Urgent preemption**: foreground return, network restoration, or auth
///   rejection immediately cancels any sleeping backoff timer (or queues right
///   behind an in-flight rebuild) and wakes all sleeping subscriptions.
final class ConnectionSupervisor: @unchecked Sendable {
    typealias Client = ConvexClientWithAuth<ConvexAuthTokens>

    /// How long the app may be in the background before its socket is replaced
    /// outright rather than probed.
    static let awayLimit: TimeInterval = 10
    /// Minimum away/inactive duration before running a wake health probe.
    static let probeAwayThreshold: TimeInterval = 2
    /// How long a health probe waits for the server. Generous enough that a
    /// slow cellular link is not taken for a dead one.
    static let probeTimeout: Duration = .seconds(5)
    /// How long the websocket may report "connecting" while the network is up.
    static let connectingLimit: Duration = .seconds(15)
    /// A second auth rejection this soon after a recovery does not exchange the
    /// refresh token again: every exchange rotates it.
    static let authRecoverySpacing: Duration = .seconds(15)
    static let firstBackoff = 2
    static let maxBackoff = 60

    struct Environment: Sendable {
        var makeClient: @Sendable () -> any ManagedConvexClient
        var hasStoredSession: @Sendable () -> Bool
        var isTokenExpiringSoon: @Sendable (TimeInterval) -> Bool
        var timeUntilProactiveRefresh: @Sendable (TimeInterval) -> Duration?
        var refreshActiveSession: @Sendable (
            _ force: Bool,
            _ sink: @escaping @Sendable (String?) -> Void
        ) async -> ConvexAppleAuthProvider.RefreshOutcome
        var resetActionTransport: @Sendable () -> Void
        var reuseNextLogin: @Sendable () -> Void
        var forceRefreshNextLogin: @Sendable () -> Void
        var now: @Sendable () -> Date
        var sleep: @Sendable (Duration) async throws -> Void
        var observeLifecycle: Bool

        static func live(provider: ConvexAppleAuthProvider, deploymentURL: String) -> Environment {
            Environment(
                makeClient: { LiveManagedClient(deploymentURL: deploymentURL, provider: provider) },
                hasStoredSession: { provider.storedSession != .absent },
                isTokenExpiringSoon: { provider.isTokenExpiringSoon(within: $0) },
                timeUntilProactiveRefresh: { provider.timeUntilProactiveRefresh(leadTime: $0) },
                refreshActiveSession: { force, sink in
                    await provider.refreshActiveSession(force: force, onIdToken: sink)
                },
                resetActionTransport: { provider.resetTransport() },
                reuseNextLogin: { provider.reuseNextLogin() },
                forceRefreshNextLogin: { provider.forceRefreshNextLogin() },
                now: { Date() },
                sleep: { try await Task.sleep(for: $0) },
                observeLifecycle: true
            )
        }
    }

    private static func appIsActive() -> Bool {
        guard Thread.isMainThread else { return true }
        return MainActor.assumeIsolated { UIApplication.shared.applicationState != .background }
    }

    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "Reconnect")

    /// The session's state, as the current client last reported it. Forwarded
    /// rather than read off the client, because the client is replaced and a
    /// subscriber must not have to notice.
    let authState = CurrentValueSubject<AuthState<ConvexAuthTokens>, Never>(.unauthenticated)

    private let env: Environment
    private let onConnectionChange: @Sendable (Bool) -> Void

    private let lock = NSLock()
    private var currentManaged: any ManagedConvexClient
    private var epoch = 0
    private var observers: [UUID: @Sendable () -> Void] = [:]
    private var wakeWaiters: [UUID: @Sendable () -> Void] = [:]
    private var wiring: [AnyCancellable] = []

    private var canRebuild: @Sendable () -> Bool = { true }
    private var pending: Task<Void, Never>?
    private var isRebuilding = false
    private var urgentScheduled = false
    private var pendingUrgent = false
    private var pendingForceRefresh = false
    private var needsReconnectOnActive = false
    private var settleWaiters: [CheckedContinuation<Void, Never>] = []
    private var backoffStep = 0
    private var lastRebuildEnded: ContinuousClock.Instant?
    private var lastAuthRecovery: ContinuousClock.Instant?
    /// Set when a read delivers or a write succeeds, cleared by a rebuild.
    private var delivered = false

    private var isActive: Bool
    private var leftAt: Date?
    private var resignedAt: Date?
    private var isConnected = false
    private var connectingTimer: Task<Void, Never>?
    private var wakeProbeTask: Task<Void, Never>?
    private var tokenRefreshTask: Task<Void, Never>?
    private var authRecoveryTask: Task<Bool, Never>?

    /// Bumped whenever the session is anything but authenticated, so a
    /// replacement that started before a sign-out can tell it happened.
    private let signOutLock = NSLock()
    private var signOuts = 0

    private let monitor: NWPathMonitor?
    private var pathSatisfied = true
    private var pathSignature: String?
    private var lifecycleObservers: [NSObjectProtocol] = []

    convenience init(
        provider: ConvexAppleAuthProvider,
        deploymentURL: String,
        onConnectionChange: @escaping @Sendable (Bool) -> Void
    ) {
        self.init(
            environment: .live(provider: provider, deploymentURL: deploymentURL),
            initialActive: Self.appIsActive(),
            onConnectionChange: onConnectionChange
        )
    }

    init(
        environment: Environment,
        initialActive: Bool = true,
        onConnectionChange: @escaping @Sendable (Bool) -> Void
    ) {
        self.env = environment
        self.isActive = initialActive
        self.onConnectionChange = onConnectionChange
        self.currentManaged = environment.makeClient()
        self.monitor = environment.observeLifecycle ? NWPathMonitor() : nil
    }

    deinit {
        for observer in lifecycleObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        monitor?.cancel()
    }

    /// Starts watching. Separate from `init` so the closure can refer to the
    /// connection that owns this.
    func start(canRebuild: @escaping @Sendable () -> Bool) {
        let initialClient = lock.withLock { () -> any ManagedConvexClient in
            self.canRebuild = canRebuild
            return currentManaged
        }
        let newWiring = wire(initialClient, dropReplay: false)
        let (initialConnected, shouldArmTimer) = lock.withLock { () -> (Bool, Bool) in
            if currentManaged === initialClient {
                wiring = newWiring
            } else {
                for c in newWiring { c.cancel() }
            }
            return (initialClient.isSocketConnected, !isConnected)
        }
        if initialConnected {
            socketStateChanged(connected: true)
        } else if shouldArmTimer {
            armConnectingTimer()
        }

        guard env.observeLifecycle else { return }

        let center = NotificationCenter.default
        let bg = center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.didEnterBackground()
        }
        let fg = center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.didBecomeActiveOrForeground(fromForegroundNotification: true)
        }
        let resign = center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.willResignActive()
        }
        let active = center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.didBecomeActiveOrForeground(fromForegroundNotification: false)
        }
        lifecycleObservers = [bg, fg, resign, active]

        if let monitor {
            monitor.pathUpdateHandler = { [weak self] path in self?.pathChanged(path) }
            monitor.start(queue: DispatchQueue(label: "com.walhallaa.NestZone.path", qos: .utility))
        }
    }

    // MARK: - The client

    var managedClient: any ManagedConvexClient { lock.withLock { currentManaged } }

    /// Live `ConvexClientWithAuth` when running against production `LiveManagedClient`.
    var client: Client {
        guard let live = managedClient as? LiveManagedClient else {
            fatalError("ConnectionSupervisor.client accessed on non-live ManagedConvexClient")
        }
        return live.rawClient
    }

    var currentEpoch: Int { lock.withLock { epoch } }

    /// The current client, and a callback for the moment it is replaced, taken
    /// together so a replacement cannot slip between the two. The callback runs
    /// off the lock, once.
    func observe(onReplaced: @escaping @Sendable () -> Void) -> (client: Client, token: UUID) {
        lock.withLock {
            let token = UUID()
            observers[token] = onReplaced
            guard let live = currentManaged as? LiveManagedClient else {
                fatalError("ConnectionSupervisor.observe accessed on non-live ManagedConvexClient")
            }
            return (live.rawClient, token)
        }
    }

    func stopObserving(_ token: UUID) {
        lock.withLock { _ = observers.removeValue(forKey: token) }
    }

    /// Sleeps for up to `duration`, returning early if the connection is
    /// replaced, auth is refreshed, or network path comes back.
    func sleepUntilRetryOrWake(_ duration: Duration) async {
        let id = UUID()
        let once = OnceBox()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let waiter: @Sendable () -> Void = { [weak self] in
                    self?.removeWakeWaiter(id)
                    once.finish { continuation.resume() }
                }
                let sleeper = Task { [sleep = env.sleep] in
                    try? await sleep(duration)
                    waiter()
                }
                let alreadyCancelled = lock.withLock { () -> Bool in
                    if Task.isCancelled { return true }
                    wakeWaiters[id] = {
                        sleeper.cancel()
                        waiter()
                    }
                    return false
                }
                if alreadyCancelled {
                    sleeper.cancel()
                    waiter()
                }
            }
        } onCancel: {
            let cancel = lock.withLock { wakeWaiters.removeValue(forKey: id) }
            cancel?()
        }
    }

    private func removeWakeWaiter(_ id: UUID) {
        lock.withLock { _ = wakeWaiters.removeValue(forKey: id) }
    }

    private func notifyWakeWaiters() {
        let waiters = lock.withLock { () -> [@Sendable () -> Void] in
            let list = Array(wakeWaiters.values)
            wakeWaiters.removeAll()
            return list
        }
        for wake in waiters { wake() }
    }

    /// Something was read or written: the connection works.
    func noteDelivery() {
        noteActivity()
    }

    func noteActivity() {
        // Not "connected": a read can be answered from the client's own cache
        // on a dead socket. Only the socket's own events say that.
        lock.withLock {
            delivered = true
            backoffStep = 0
        }
    }

    /// A read has had no answer for too long. One of many that may say so at
    /// once; they coalesce into a single replacement.
    func noteStall(_ name: String) {
        let ready = lock.withLock { isActive && pathSatisfied }
        guard ready else { return }
        Self.log.notice("\(name, privacy: .public) has no answer; reconnecting")
        reconnect("stalled read", urgent: false)
    }

    /// A mutation or action got no answer. The socket may be half-open, or the
    /// call may only be slow (an action waiting on somebody else's API), so ask
    /// the server before tearing anything down.
    func noteWriteTimeout(_ name: String) {
        Self.log.notice("write timed out (\(name, privacy: .public)); checking the connection")
        scheduleWakeProbe(reason: "write timeout")
    }

    /// Called by reads/writes when the server rejects the JWT (`Not authenticated`)
    /// while a refresh token still exists in Keychain. Coalesces across
    /// concurrent failures so only one refresh/rebuild happens.
    func noteAuthRejectionAndWait() async -> Bool {
        guard env.hasStoredSession() else { return false }

        let task = lock.withLock { () -> Task<Bool, Never>? in
            if let existing = authRecoveryTask { return existing }
            // Just recovered: the caller was sent with the old token. Try again
            // with what there is rather than rotating the refresh token again.
            if let last = lastAuthRecovery, last.duration(to: .now) < Self.authRecoverySpacing {
                return nil
            }
            let created = Task { [weak self] () -> Bool in
                guard let self else { return false }
                let recovered = await self.performAuthRecovery()
                self.lock.withLock {
                    self.authRecoveryTask = nil
                    if recovered { self.lastAuthRecovery = .now }
                }
                return recovered
            }
            authRecoveryTask = created
            return created
        }

        guard let task else { return true }
        return await task.value
    }

    private func performAuthRecovery() async -> Bool {
        let active = lock.withLock { isActive && pathSatisfied }
        guard active, env.hasStoredSession() else { return false }

        // Fast path: if the socket itself is connected, refresh the JWT and
        // push it over the live socket without tearing down subscriptions.
        if lock.withLock({ isConnected }) {
            switch await refresh(force: true) {
            case .refreshed:
                Self.log.notice("auth recovered via live JWT refresh")
                armBackgroundMaintenance()
                return true
            case .noSession:
                Self.log.notice("auth recovery found session ended")
                return false
            case .reused, .transientFailure:
                break
            }
        }

        // Slow path: socket may be stale/unresponsive or not connected yet.
        // Force a full client rebuild with a forced token exchange.
        Self.log.notice("auth rejected; rebuilding connection with fresh token")
        let beforeEpoch = currentEpoch
        reconnect("auth rejected", urgent: true, forceRefresh: true)
        await settled()
        return currentEpoch > beforeEpoch && env.hasStoredSession()
    }

    /// Exchanges the refresh token for the current client. A session the server
    /// no longer honours is announced here: nothing else would, because the
    /// socket keeps its last values and the app would sit signed in for ever.
    private func refresh(force: Bool) async -> ConvexAppleAuthProvider.RefreshOutcome {
        let outcome = await env.refreshActiveSession(force, managedClient.tokenSink)
        if outcome == .noSession { sessionEnded() }
        return outcome
    }

    private func sessionEnded() {
        guard case .authenticated = authState.value else { return }
        Self.log.notice("the server ended the session")
        authState.send(.unauthenticated)
        noteSignedOut()
    }

    /// Ensures the JWT has enough lifetime remaining before a write goes out.
    func ensureFreshTokenIfNeeded() async {
        guard env.isTokenExpiringSoon(60) else { return }
        _ = await refresh(force: false)
        armBackgroundMaintenance()
    }

    /// Returns once any replacement in progress (or urgently queued) has ended,
    /// so a write is not sent down a client that is about to be dropped.
    func settled() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let wait = lock.withLock { () -> Bool in
                guard isRebuilding || urgentScheduled || pendingUrgent else { return false }
                settleWaiters.append(continuation)
                return true
            }
            if !wait { continuation.resume() }
        }
    }

    func noteSignedOut() {
        signOutLock.withLock { signOuts += 1 }
        let waiters = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            connectingTimer?.cancel()
            connectingTimer = nil
            wakeProbeTask?.cancel()
            wakeProbeTask = nil
            tokenRefreshTask?.cancel()
            tokenRefreshTask = nil
            pending?.cancel()
            pending = nil
            urgentScheduled = false
            pendingUrgent = false
            pendingForceRefresh = false
            needsReconnectOnActive = false
            lastAuthRecovery = nil
            defer { settleWaiters = [] }
            return settleWaiters
        }
        for waiter in waiters { waiter.resume() }
        notifyWakeWaiters()
    }

    // MARK: - Lifecycle & network triggers

    func willResignActive() {
        lock.withLock {
            if resignedAt == nil { resignedAt = env.now() }
        }
    }

    func didEnterBackground() {
        let waiters = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            isActive = false
            leftAt = env.now()
            connectingTimer?.cancel()
            connectingTimer = nil
            wakeProbeTask?.cancel()
            wakeProbeTask = nil
            tokenRefreshTask?.cancel()
            tokenRefreshTask = nil
            // A rebuild that has begun is left to finish: it may have sent a
            // refresh-token exchange, and that must land. One still waiting its
            // turn is dropped.
            if !isRebuilding {
                pending?.cancel()
                pending = nil
                urgentScheduled = false
                pendingUrgent = false
                defer { settleWaiters = [] }
                return settleWaiters
            }
            return []
        }
        for waiter in waiters { waiter.resume() }
        env.resetActionTransport()
    }

    func didBecomeActiveOrForeground(fromForegroundNotification: Bool) {
        let now = env.now()
        let (shouldHandle, away, needsNetworkRebuild) = lock.withLock {
            () -> (Bool, (background: TimeInterval, total: TimeInterval), Bool) in
            let wasActive = isActive
            let awayFromBg = leftAt.map { now.timeIntervalSince($0) } ?? 0
            let awayFromResign = resignedAt.map { now.timeIntervalSince($0) } ?? 0
            let away = (background: awayFromBg, total: max(awayFromBg, awayFromResign))
            // Ignore duplicate didBecomeActive when willEnterForeground just ran
            // and handled the wake, unless we actually came back from resign.
            if wasActive && !fromForegroundNotification && resignedAt == nil && !needsReconnectOnActive {
                return (false, (0, 0), false)
            }
            isActive = true
            leftAt = nil
            resignedAt = nil
            let netFlag = needsReconnectOnActive
            needsReconnectOnActive = false
            return (true, away, netFlag)
        }
        guard shouldHandle else { return }

        armBackgroundMaintenance()

        let authenticated = lock.withLock {
            if case .authenticated = authState.value { return canRebuild() }
            return false
        }
        guard authenticated else { return }

        let tokenExpiring = env.isTokenExpiringSoon(ConvexAppleAuthProvider.jwtRefreshLeadTime)
        let currentlyConnected = lock.withLock { isConnected }

        if needsNetworkRebuild {
            Self.log.notice("network changed while away; reconnecting")
            reconnect("network-while-away", urgent: true, forceRefresh: tokenExpiring)
        } else if away.background > Self.awayLimit || !currentlyConnected {
            Self.log.notice("back after \(Int(away.total), privacy: .public)s (connected=\(currentlyConnected, privacy: .public)); reconnecting")
            reconnect("foreground", urgent: true, forceRefresh: tokenExpiring)
        } else if tokenExpiring {
            Self.log.notice("token expiring on wake; refreshing")
            Task { [weak self] in
                await self?.handleProactiveTokenRefresh()
            }
        } else if away.total >= Self.probeAwayThreshold {
            scheduleWakeProbe(reason: "wake probe (\(Int(away.total))s)")
        } else {
            armConnectingTimer()
        }
    }

    func pathChanged(_ path: NWPath) {
        let satisfied = path.status == .satisfied
        let signature = [
            NWInterface.InterfaceType.wifi, .cellular, .wiredEthernet,
        ].filter { path.usesInterfaceType($0) }.map { "\($0)" }.joined(separator: "+")
        handlePathUpdate(satisfied: satisfied, signature: signature)
    }

    func handlePathUpdate(satisfied: Bool, signature: String) {
        let (changed, active) = lock.withLock { () -> (Bool, Bool) in
            let first = pathSignature == nil
            let wasSatisfied = pathSatisfied
            let previous = pathSignature
            pathSatisfied = satisfied
            pathSignature = signature

            if !satisfied {
                connectingTimer?.cancel()
                connectingTimer = nil
            }

            let changed = !first && satisfied && (!wasSatisfied || previous != signature)
            if changed && !isActive {
                needsReconnectOnActive = true
            }
            return (changed, isActive)
        }
        guard changed, active else { return }
        Self.log.notice("network is back or changed (\(signature, privacy: .public)); reconnecting")
        // A moment for the new route to settle: the path is announced before
        // DNS and the radio are ready to carry a TLS handshake.
        reconnect("network", urgent: true, delay: .seconds(1))
    }

    // MARK: - Socket state & background maintenance

    /// Called with every websocket state the current client reports.
    func socketStateChanged(connected: Bool) {
        let changed = lock.withLock { () -> Bool in
            let prev = isConnected
            isConnected = connected
            if connected {
                connectingTimer?.cancel()
                connectingTimer = nil
                backoffStep = 0
            }
            return prev != connected
        }
        if changed {
            onConnectionChange(connected)
        }
        if connected {
            notifyWakeWaiters()
            armBackgroundMaintenance()
        } else {
            armConnectingTimer()
        }
    }

    /// A socket that stays "connecting" on a network that is up is a stuck one.
    private func armConnectingTimer() {
        lock.withLock {
            guard connectingTimer == nil, isActive, pathSatisfied, !isConnected else { return }
            guard case .authenticated = authState.value, canRebuild() else { return }
            connectingTimer = Task { [weak self, sleep = env.sleep] in
                do { try await sleep(Self.connectingLimit) } catch { return }
                self?.connectingExpired()
            }
        }
    }

    private func connectingExpired() {
        let stuck = lock.withLock { () -> Bool in
            connectingTimer = nil
            let stuck = isActive && pathSatisfied && !isConnected
            // A replacement that never connects is a failed one, so that
            // replacing it again and again backs off.
            if stuck, !delivered { backoffStep += 1 }
            return stuck
        }
        guard stuck else { return }
        Self.log.notice("websocket stuck connecting; reconnecting")
        reconnect("stuck connecting", urgent: false)
    }

    private func armBackgroundMaintenance() {
        scheduleProactiveTokenRefresh()
    }

    private func scheduleProactiveTokenRefresh() {
        let delay = env.timeUntilProactiveRefresh(ConvexAppleAuthProvider.jwtRefreshLeadTime)
        lock.withLock {
            tokenRefreshTask?.cancel()
            tokenRefreshTask = nil
            guard isActive, case .authenticated = authState.value, let delay else { return }
            tokenRefreshTask = Task { [weak self, sleep = env.sleep] in
                do { try await sleep(delay) } catch { return }
                await self?.handleProactiveTokenRefresh()
            }
        }
    }

    private func handleProactiveTokenRefresh() async {
        let active = lock.withLock {
            tokenRefreshTask = nil
            return isActive && pathSatisfied
        }
        guard active else { return }
        if case .authenticated = authState.value {} else { return }

        switch await refresh(force: false) {
        case .refreshed, .reused:
            scheduleProactiveTokenRefresh()
        case .transientFailure:
            // Try again shortly (the delay has a floor), and look at the socket.
            scheduleProactiveTokenRefresh()
            if !lock.withLock({ isConnected }) {
                reconnect("token refresh failed", urgent: false)
            } else {
                scheduleWakeProbe(reason: "token refresh check")
            }
        case .noSession:
            break
        }
    }

    private func scheduleWakeProbe(reason: String) {
        lock.withLock {
            wakeProbeTask?.cancel()
            wakeProbeTask = Task { [weak self] in
                await self?.verifyHealth(reason: reason)
            }
        }
    }

    func verifyHealth(reason: String) async {
        let clientToProbe = lock.withLock { () -> (any ManagedConvexClient)? in
            guard isActive, pathSatisfied, !isRebuilding else { return nil }
            if let last = lastRebuildEnded, last.duration(to: .now) < .seconds(3) { return nil }
            guard case .authenticated = authState.value, canRebuild() else { return nil }
            return currentManaged
        }
        guard let clientToProbe else { return }

        let alive = await clientToProbe.probe(timeout: Self.probeTimeout)
        // An answer about a client that has since been replaced, or one cut off
        // by the app leaving, says nothing.
        guard !Task.isCancelled, managedClient === clientToProbe else { return }
        if alive {
            noteActivity()
        } else {
            Self.log.notice("\(reason, privacy: .public) got no answer; reconnecting")
            reconnect(reason, urgent: true)
        }
    }

    // MARK: - The replacement

    /// Schedules a client replacement.
    ///
    /// - Parameter urgent: Urgent triggers (foreground wake, network restore,
    ///   write timeout, auth rejection) cancel any sleeping backoff timer and
    ///   queue behind an active rebuild instead of being dropped.
    func reconnect(
        _ reason: String,
        urgent: Bool,
        forceRefresh: Bool = false,
        delay: Duration = .zero
    ) {
        let waiters = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            if !isActive {
                if urgent {
                    needsReconnectOnActive = true
                    pendingForceRefresh = pendingForceRefresh || forceRefresh
                }
                if !isRebuilding {
                    urgentScheduled = false
                    defer { settleWaiters = [] }
                    return settleWaiters
                }
                return []
            }

            if isRebuilding {
                if urgent {
                    pendingUrgent = true
                    pendingForceRefresh = pendingForceRefresh || forceRefresh
                    backoffStep = 0
                }
                return []
            }

            if pending != nil {
                guard urgent else { return [] }
                pending?.cancel()
                pending = nil
            }

            if urgent {
                urgentScheduled = true
            }
            if urgent || delivered { backoffStep = 0 }
            if forceRefresh { pendingForceRefresh = true }

            var wait = delay
            // Never hammer faster than spacing allows unless recovering auth.
            if let last = lastRebuildEnded {
                let minSpacing = urgent ? Duration.milliseconds(500) : Duration.seconds(Self.backoff(backoffStep))
                let remaining = minSpacing - last.duration(to: .now)
                if remaining > wait { wait = remaining }
            }

            pending = Task { [weak self, sleep = env.sleep] in
                if wait > .zero {
                    do { try await sleep(wait) } catch { return }
                }
                await self?.rebuild(reason)
            }
            return []
        }
        for waiter in waiters { waiter.resume() }
    }

    /// 2, 4, 8 ... 60 seconds.
    static func backoff(_ step: Int) -> Int {
        min(firstBackoff << min(step, 6), maxBackoff)
    }

    private func rebuild(_ reason: String) async {
        let (proceed, forceRefresh, earlyWaiters) = lock.withLock { () -> (Bool, Bool, [CheckedContinuation<Void, Never>]) in
            // Superseded: an urgent request cancelled this one (under this
            // lock) after its wait had ended, or another is already running.
            guard !Task.isCancelled, !isRebuilding else { return (false, false, []) }
            guard isActive else {
                pending = nil
                urgentScheduled = false
                defer { settleWaiters = [] }
                return (false, false, settleWaiters)
            }
            if case .authenticated = authState.value, canRebuild() {
                isRebuilding = true
                urgentScheduled = false
                let force = pendingForceRefresh
                pendingForceRefresh = false
                return (true, force, [])
            }
            // Signed out, signing in, or the launch is still restoring: that
            // machinery owns the connection right now.
            pending = nil
            urgentScheduled = false
            pendingForceRefresh = false
            defer { settleWaiters = [] }
            return (false, false, settleWaiters)
        }
        guard proceed else {
            for waiter in earlyWaiters { waiter.resume() }
            return
        }

        let generation = signOutLock.withLock { signOuts }
        // Clear any stale action socket first so a needed refresh exchange
        // opens a fresh one immediately.
        env.resetActionTransport()
        if forceRefresh {
            env.forceRefreshNextLogin()
        } else {
            // A session whose JWT still has plenty of time is carried over as
            // it is: no exchange, so nothing rotates unnecessarily.
            env.reuseNextLogin()
        }

        let fresh = env.makeClient()
        let outcome = await fresh.loginFromCache()

        var retryIn: Int?
        var retiredOld: (any ManagedConvexClient)?
        var oldWiring: [AnyCancellable] = []
        var didSwap = false
        var notifyReplaced: [@Sendable () -> Void] = []

        switch outcome {
        case .success:
            let swapped = lock.withLock { () -> (old: any ManagedConvexClient, oldWiring: [AnyCancellable], observers: [@Sendable () -> Void], connected: Bool)? in
                // Signed out (or out and in again) while this was under way:
                // the fresh client belongs to a session that is over.
                guard signOutLock.withLock({ signOuts }) == generation,
                      case .authenticated = authState.value else { return nil }
                let old = currentManaged
                let prevWiring = wiring
                currentManaged = fresh
                wiring = []
                epoch += 1
                delivered = false
                return (old, prevWiring, Array(observers.values), fresh.isSocketConnected)
            }
            if let swapped {
                Self.log.notice("reconnected (\(reason, privacy: .public)); re-attaching \(swapped.observers.count, privacy: .public) reads (socketConnected=\(swapped.connected, privacy: .public))")
                retiredOld = swapped.old
                oldWiring = swapped.oldWiring
                notifyReplaced = swapped.observers
                didSwap = true
            } else {
                Self.log.notice("reconnect discarded: signed out meanwhile")
                retiredOld = fresh
            }
        case let .failure(error):
            Self.log.error("reconnect failed (\(reason, privacy: .public)): \(String(describing: error), privacy: .public)")
            let (step, worthRetrying) = lock.withLock { () -> (Int, Bool) in
                delivered = false
                backoffStep += 1
                return (backoffStep, pathSatisfied && isActive)
            }
            // A session that is really gone is not a reason to keep knocking.
            if !env.hasStoredSession() {
                sessionEnded()
            } else if worthRetrying {
                retryIn = Self.backoff(step)
            }
        }

        // Cancel old wiring and wire the replacement outside the lock:
        // `observeSocketState` (backed by CurrentValueSubject) delivers
        // synchronously on subscribe and `socketStateChanged` acquires `lock`.
        for c in oldWiring { c.cancel() }
        if didSwap {
            let newWiring = wire(fresh, dropReplay: true)
            lock.withLock {
                if currentManaged === fresh {
                    wiring = newWiring
                } else {
                    for c in newWiring { c.cancel() }
                }
            }
        }

        let (waiters, followUpUrgent, followUpForce) = lock.withLock { () -> ([CheckedContinuation<Void, Never>], Bool, Bool) in
            isRebuilding = false
            pending = nil
            lastRebuildEnded = .now
            let urgent = pendingUrgent
            let force = pendingForceRefresh
            pendingUrgent = false
            if urgent && isActive {
                pendingForceRefresh = false
                urgentScheduled = true
                return ([], true, force)
            }
            if urgent {
                // Left while this was running: owed on the way back.
                needsReconnectOnActive = true
                pendingForceRefresh = force
            } else {
                pendingForceRefresh = false
            }
            defer { settleWaiters = [] }
            return (settleWaiters, false, false)
        }

        if let retiredOld {
            Task.detached(priority: .utility) {
                await retiredOld.retire()
            }
        }

        if didSwap {
            for notify in notifyReplaced { notify() }
            notifyWakeWaiters()
        }

        for waiter in waiters { waiter.resume() }

        if followUpUrgent {
            reconnect("queued urgent", urgent: true, forceRefresh: followUpForce)
        } else if let retryIn {
            let jitter = Int.random(in: 0...max(1, retryIn / 4))
            reconnect("retry", urgent: false, delay: .seconds(retryIn + jitter))
        }
    }

    /// Replaces what listens to the previous client. Must be called outside `lock`.
    private func wire(_ client: any ManagedConvexClient, dropReplay: Bool) -> [AnyCancellable] {
        let sockets = client.observeSocketState { [weak self] connected in
            self?.socketStateChanged(connected: connected)
        }
        let auth = client.authStatePublisher
        let forwarded = (dropReplay ? auth.dropFirst().eraseToAnyPublisher() : auth)
            .sink { [authState, weak self] state in
                authState.send(state)
                switch state {
                case .authenticated:
                    self?.armBackgroundMaintenance()
                case .unauthenticated:
                    self?.noteSignedOut()
                case .loading:
                    break
                }
            }
        return [sockets, forwarded]
    }
}
