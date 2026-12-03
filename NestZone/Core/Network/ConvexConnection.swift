import Foundation
import Combine
import ConvexMobile
import os

/// The app's single connection to Convex.
///
/// Everything here is a live stream. A screen subscribes once, and updates
/// arrive on their own.
/// `@unchecked Sendable`: `ConvexClientWithAuth` predates Swift concurrency and
/// carries no `Sendable` annotation, but it is a thin wrapper over the Rust
/// client, which is built for concurrent use and does its own synchronisation.
public final class ConvexConnection: @unchecked Sendable {
    public static let shared = ConvexConnection()

    /// Deployment origin of the self-hosted backend.
    public static let deploymentURL = "https://nestzone-convex-api.walhallaa.com"

    /// Shared logger, also used by the resource loaders in this module.
    static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "Convex")

    public let authProvider: ConvexAppleAuthProvider
    /// Reads and writes wait here while an optimistic launch restores the
    /// session in the background. Open on every other launch. See `AuthGate`.
    let gate = AuthGate()
    /// Owns the client and replaces it when the connection has gone bad. See
    /// `ConnectionSupervisor`.
    let supervisor: ConnectionSupervisor

    /// The client in use right now. Not stored by callers: it is replaced after
    /// a background nap, a network change, or an auth recovery.
    var client: ConnectionSupervisor.Client { supervisor.client }

    /// The session's state, across replacements of the client.
    var authState: AnyPublisher<AuthState<ConvexAuthTokens>, Never> {
        supervisor.authState.eraseToAnyPublisher()
    }

    /// Whether the websocket is up, as the SDK last reported it.
    private static let link = ConnectionState()

    /// Whether the app currently has a live connection to the backend.
    public static var isConnected: Bool { link.isConnected }

    private init() {
        let provider = ConvexAppleAuthProvider(deploymentUrl: Self.deploymentURL)
        authProvider = provider
        let link = Self.link
        supervisor = ConnectionSupervisor(
            provider: provider,
            deploymentURL: Self.deploymentURL,
            onConnectionChange: { connected in
                link.isConnected = connected
                #if DEBUG
                Self.log.debug("websocket: \(connected ? "connected" : "connecting", privacy: .public)")
                #endif
            }
        )
        supervisor.start { [gate] in gate.current == .open }
    }

    // MARK: - Reads

    /// How many times an initial (never-delivered) query retries a server error
    /// before reporting it to the screen. Once a stream has delivered at least
    /// once, transient server errors keep retrying with backoff instead of
    /// killing the screen's live stream.
    private static let maxInitialServerRetries = 4

    /// Backoff bounds for a subscription waiting for the network or server.
    private static let firstOfflineWait: Duration = .milliseconds(500)
    private static let firstServerWait: Duration = .milliseconds(500)
    private static let maxRetryWait: Duration = .seconds(30)

    /// How long a read may go without its first answer before the connection
    /// is suspected rather than the query.
    static let stallLimit: Duration = .seconds(12)

    /// How long a one-shot read may take, end to end, before it fails so its
    /// screen can say so and offer to try again.
    static let firstLimit: Duration = .seconds(15)
    /// A write that has been sent and not answered. Past this it fails
    /// `.offline`, has the supervisor check the socket, and its owner puts the
    /// old value back.
    static let writeAnswerLimit: Duration = .seconds(30)
    /// Actions reach third-party APIs and are allowed longer.
    static let actionAnswerLimit: Duration = .seconds(60)

    /// A live query. The stream yields the current value immediately and again
    /// on every server-side *change*, and tears the subscription down when the
    /// consuming task is cancelled.
    public func subscribe<T: Decodable & Equatable & Sendable>(
        to name: String,
        args: [String: ConvexEncodable?]? = nil,
        as type: T.Type = T.self
    ) -> AsyncThrowingStream<T, any Error> {
        let boxed = ArgumentBox(args)
        return AsyncThrowingStream { continuation in
            let task = Task {
                var attempt = 0
                // Recoveries since the last value: the first retries at once,
                // any after it wait.
                var authRetries = 0
                var hasDelivered = false
                var offlineWait = Self.firstOfflineWait
                var serverWait = Self.firstServerWait
                // Carried across re-opens so a reconnect replay is not mistaken
                // for a fresh server push.
                var last: T?

                while !Task.isCancelled {
                    do {
                        do {
                            try await self.gate.wait()
                        } catch {
                            return continuation.finish()
                        }
                        var watchdog: Task<Void, Never>? = Task { [supervisor = self.supervisor] in
                            do { try await Task.sleep(for: Self.stallLimit) } catch { return }
                            supervisor.noteStall(name)
                        }
                        defer { watchdog?.cancel() }
                        for try await value in self.attemptSubscription(to: name, args: boxed.args, as: T.self) {
                            watchdog?.cancel()
                            watchdog = nil
                            self.supervisor.noteDelivery()
                            hasDelivered = true
                            attempt = 0
                            authRetries = 0
                            offlineWait = Self.firstOfflineWait
                            serverWait = Self.firstServerWait
                            guard value != last else { continue }
                            last = value
                            continuation.yield(value)
                        }
                        return continuation.finish()
                    } catch is TransportReplaced {
                        Self.log.debug("\(name, privacy: .public) re-attached to a new connection")
                        continue
                    } catch {
                        guard !Task.isCancelled else { return continuation.finish() }
                        let mapped = AppError(error)

                        // Auth rejection while a refresh token is still stored:
                        // coalesce a JWT refresh / client rebuild and retry.
                        if mapped.isAuthRejection, self.authProvider.storedSession != .absent {
                            Self.log.notice("\(name, privacy: .public) hit auth rejection; recovering session")
                            let recovered = await self.supervisor.noteAuthRejectionAndWait()
                            if recovered, authRetries == 0 {
                                authRetries += 1
                                continue
                            }
                            if self.authProvider.storedSession == .absent {
                                return continuation.finish(throwing: AppError.notAuthenticated)
                            }
                            offlineWait = min(offlineWait * 2, Self.maxRetryWait)
                            await self.supervisor.sleepUntilRetryOrWake(Self.jittered(offlineWait))
                            continue
                        }

                        guard Self.isWorthRetrying(mapped, hasDelivered: hasDelivered) else {
                            return continuation.finish(throwing: mapped)
                        }

                        let delay: Duration
                        if mapped == .offline {
                            offlineWait = min(offlineWait * 2, Self.maxRetryWait)
                            delay = Self.jittered(offlineWait)
                        } else if hasDelivered {
                            // A proven live stream never gives up on transient
                            // server or transport blips.
                            serverWait = min(serverWait * 2, Self.maxRetryWait)
                            delay = Self.jittered(serverWait)
                        } else {
                            guard attempt < Self.maxInitialServerRetries else {
                                return continuation.finish(throwing: mapped)
                            }
                            attempt += 1
                            delay = Self.jittered(.milliseconds(250 << (attempt - 1)))
                        }

                        Self.log.debug(
                            "\(name, privacy: .public) dropped (\(mapped.diagnostic, privacy: .public)); re-opening in \(delay, privacy: .public)"
                        )
                        await self.supervisor.sleepUntilRetryOrWake(delay)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Guards `users:me` against emitting a transient `nil` when the JWT
    /// expired on an active session. Returns `true` if `nil` is genuine.
    func shouldEmitNilCurrentUser() async -> Bool {
        guard authProvider.storedSession != .absent else { return true }
        if case .authenticated = supervisor.authState.value {
            let recovered = await supervisor.noteAuthRejectionAndWait()
            if recovered { return false }
            return authProvider.storedSession == .absent
        }
        return true
    }

    /// Spreads a retry out over the second half of its backoff window.
    private static func jittered(_ delay: Duration) -> Duration {
        let ms = Double(delay.components.seconds) * 1000
            + Double(delay.components.attoseconds) / 1e15
        return .milliseconds(Int(ms / 2 + Double.random(in: 0...(ms / 2))))
    }

    /// Whether a failed subscription is worth re-opening.
    private static func isWorthRetrying(_ error: AppError, hasDelivered: Bool) -> Bool {
        switch error {
        case .offline, .unknown:
            return true
        case .server:
            if error.isDeterministicServerRefusal { return false }
            return true
        case .notAuthenticated, .decoding, .validation, .noHomeSelected, .cancelled, .proRequired, .refused:
            return false
        }
    }

    /// One attempt at a live query. Ends on the first failure or transport swap.
    private func attemptSubscription<T: Decodable & Equatable & Sendable>(
        to name: String,
        args: [String: ConvexEncodable?]? = nil,
        as type: T.Type = T.self
    ) -> AsyncThrowingStream<T, any Error> {
        AsyncThrowingStream { continuation in
            let box = CancellableBox()
            let (client, token) = supervisor.observe { continuation.finish(throwing: TransportReplaced()) }
            box.cancellable = client
                .subscribe(to: name, with: args, yielding: T.self)
                .removeDuplicates()
                .sink(
                    receiveCompletion: { completion in
                        switch completion {
                        case .finished:
                            continuation.finish()
                        case let .failure(error):
                            continuation.finish(throwing: Self.mapped(error, at: name))
                        }
                    },
                    receiveValue: { continuation.yield($0) }
                )
            continuation.onTermination = { [supervisor] _ in
                supervisor.stopObserving(token)
                box.cancel()
            }
        }
    }

    /// One value from a live query, then unsubscribe.
    public func first<T: Decodable & Equatable & Sendable>(
        _ name: String,
        args: [String: ConvexEncodable?]? = nil,
        as type: T.Type = T.self
    ) async throws -> T {
        let boxed = ArgumentBox(args)
        do {
            return try await Deadline.run(Self.firstLimit) { [self] in
                for try await value in subscribe(to: name, args: boxed.args, as: T.self) {
                    return value
                }
                throw AppError.server("\(name) produced no value")
            }
        } catch is DeadlineExpired {
            Self.log.error("\(name, privacy: .public) gave no answer in \(Self.firstLimit, privacy: .public)")
            supervisor.noteStall(name)
            throw Self.link.isConnected ? AppError.server("\(name) timed out") : AppError.offline
        }
    }

    // MARK: - Writes

    /// Runs a mutation whose result we don't need.
    public func mutate(
        _ name: String,
        args: [String: ConvexEncodable?]? = nil,
        presentsPaywall: Bool = true
    ) async throws {
        let boxed = ArgumentBox(args)
        let _: Discarded? = try await performWrite(
            name: name,
            limit: Self.writeAnswerLimit,
            presentsPaywall: presentsPaywall
        ) { client in
            try await client.mutation(name, with: boxed.args)
        }
    }

    /// Runs a mutation and decodes its result.
    public func mutate<T: Decodable & Sendable>(
        _ name: String,
        args: [String: ConvexEncodable?]? = nil,
        as type: T.Type = T.self,
        presentsPaywall: Bool = true
    ) async throws -> T {
        let boxed = ArgumentBox(args)
        return try await performWrite(
            name: name,
            limit: Self.writeAnswerLimit,
            presentsPaywall: presentsPaywall
        ) { client in
            try await client.mutation(name, with: boxed.args)
        }
    }

    /// Runs a Convex action — the only calls allowed to reach third-party APIs.
    public func act<T: Decodable & Sendable>(
        _ name: String,
        args: [String: ConvexEncodable?]? = nil,
        as type: T.Type = T.self
    ) async throws -> T {
        let boxed = ArgumentBox(args)
        return try await performWrite(
            name: name,
            limit: Self.actionAnswerLimit,
            presentsPaywall: true
        ) { client in
            try await client.action(name, with: boxed.args)
        }
    }

    private func performWrite<T: Sendable>(
        name: String,
        limit: Duration,
        presentsPaywall: Bool,
        operation: @escaping @Sendable (ConvexClientWithAuth<ConvexAuthTokens>) async throws -> T
    ) async throws -> T {
        try await awaitSession(for: name)
        do {
            let value = try await Deadline.run(limit) { [self] in
                try await operation(self.client)
            }
            supervisor.noteActivity()
            return value
        } catch {
            if error is DeadlineExpired {
                supervisor.noteWriteTimeout(name)
            }
            let mapped = Self.mapped(error, at: name, presentsPaywall: presentsPaywall)
            if mapped.isAuthRejection, authProvider.storedSession != .absent {
                let recovered = await supervisor.noteAuthRejectionAndWait()
                if recovered {
                    // The SDK applies a pushed token in a task of its own; give
                    // it a moment, or the retry goes out with the old one.
                    try? await Task.sleep(for: .milliseconds(500))
                    do {
                        let retryValue = try await Deadline.run(limit) { [self] in
                            try await operation(self.client)
                        }
                        supervisor.noteActivity()
                        return retryValue
                    } catch {
                        if error is DeadlineExpired {
                            supervisor.noteWriteTimeout(name)
                        }
                        throw Self.mapped(error, at: name, presentsPaywall: presentsPaywall)
                    }
                }
            }
            throw mapped
        }
    }

    /// Holds a write back until the launch's session restore, any active
    /// connection replacement, or a looming JWT expiry has settled.
    private func awaitSession(for name: String) async throws {
        do {
            try await gate.admit()
            do {
                try await Deadline.run(AuthGate.writeLimit) { [supervisor] in
                    await supervisor.settled()
                    // `settled` ignores cancellation: a write that has given up
                    // waiting does not start an exchange behind its own back.
                    try Task.checkCancellation()
                    await supervisor.ensureFreshTokenIfNeeded()
                }
            } catch is DeadlineExpired {}
        } catch {
            let mapped = AppError(error)
            Self.log.error("\(name, privacy: .public) not sent: \(mapped.diagnostic, privacy: .public)")
            throw mapped
        }
    }

    // MARK: - Files

    /// Posts bytes to a one-shot upload URL and hands back the storage id.
    public func upload(
        _ data: Data,
        contentType: String = "image/jpeg",
        signedBy mutation: String,
        args: [String: ConvexEncodable?] = [:]
    ) async throws -> String {
        let destination = try await mutate(mutation, args: args, as: String.self)
        guard let url = URL(string: destination) else {
            throw AppError.server("The upload address made no sense")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let (body, response) = try await URLSession.shared.upload(for: request, from: data)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw AppError.server("The upload failed (\(code))")
        }
        return try JSONDecoder().decode(UploadedFile.self, from: body).storageId
    }

    /// What a Convex upload URL answers with.
    private struct UploadedFile: Decodable {
        let storageId: String
    }

    /// Decodes successfully from any JSON value, retaining nothing.
    struct Discarded: Decodable, Sendable {
        init(from decoder: any Decoder) throws {}
    }

    /// Turns a convex-swift `ClientError` into an `AppError` that still carries
    /// the server's message.
    static func mapped(_ error: any Error, at name: String, presentsPaywall: Bool = true) -> AppError {
        let mapped: AppError
        if error is DeadlineExpired {
            mapped = .offline
        } else if let clientError = error as? ClientError {
            mapped = switch clientError {
            case let .ServerError(msg):
                .server(msg)
            case let .ConvexError(data):
                if let refusal = ProRefusal.feature(inConvexErrorData: data) {
                    .proRequired(refusal)
                } else if let refusal = ServerRefusal.parse(convexErrorData: data) {
                    .refused(refusal)
                } else {
                    .server(data)
                }
            case let .InternalError(msg):
                AppError.fromInternalError(msg, isConnected: link.isConnected)
            }
        } else {
            mapped = AppError(error)
        }
        log.error("\(name, privacy: .public) failed: \(mapped.diagnostic, privacy: .public)")
        // A full free house is said on the card or sheet that tried to join it:
        // the paywall would be for the joiner's own house, not the one refused.
        if presentsPaywall, case let .proRequired(feature) = mapped, feature != .houseSize {
            PaywallBroker.shared.request(feature)
        }
        return mapped
    }
}

/// Carries a query's arguments across a task boundary.
private final class ArgumentBox: @unchecked Sendable {
    let args: [String: ConvexEncodable?]?
    init(_ args: [String: ConvexEncodable?]?) { self.args = args }
}

/// Carries a Combine `AnyCancellable` across a `@Sendable` boundary.
private final class CancellableBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancellable: AnyCancellable?

    var cancellable: AnyCancellable? {
        get { lock.withLock { _cancellable } }
        set { lock.withLock { _cancellable = newValue } }
    }

    func cancel() {
        lock.withLock {
            _cancellable?.cancel()
            _cancellable = nil
        }
    }
}

/// The websocket's last reported state.
private final class ConnectionState: @unchecked Sendable {
    private let lock = NSLock()
    private var _isConnected = false

    var isConnected: Bool {
        get { lock.withLock { _isConnected } }
        set { lock.withLock { _isConnected = newValue } }
    }
}

/// Ends one attempt at a live query because the connection under it was
/// replaced. `subscribe` answers by opening the same query on the new one.
private struct TransportReplaced: Error {}

// MARK: - Typed ids on the wire

extension ConvexID: ConvexEncodable {
    public func convexEncode() throws -> String { try rawValue.convexEncode() }
}

/// Same job as `CancellableBox`, visible to the dependency clients in this module.
final class CancellableBoxPublic: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancellable: AnyCancellable?

    var cancellable: AnyCancellable? {
        get { lock.withLock { _cancellable } }
        set { lock.withLock { _cancellable = newValue } }
    }

    func cancel() {
        lock.withLock {
            _cancellable?.cancel()
            _cancellable = nil
        }
    }
}
