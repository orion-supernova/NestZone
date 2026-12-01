import Foundation
import ConvexMobile

/// Bridges convex-swift's `AuthProvider` to the backend's Apple-only credentials
/// provider. NestZone stores and verifies no secret of its own.
///
/// Contract (from the deployed `convex/auth.ts` + `@convex-dev/auth`):
///
///     action auth:signIn
///       args { provider?: String, params?: Any, refreshToken?: String }
///       • Apple:   { provider: "apple",
///                    params: { identityToken: "<JWT from ASAuthorization>",
///                              name: "<only on first authorization>" } }
///       • refresh: { refreshToken: "<token>" }
///       ret  { tokens: { token, refreshToken } | null }
///     action auth:signOut  args {}
///
/// `token` is the short-lived JWT handed to Convex as the id token;
/// `refreshToken` goes to the Keychain and buys a fresh JWT on relaunch and
/// whenever the current JWT approaches expiry.
public final class ConvexAppleAuthProvider: AuthProvider, @unchecked Sendable {
    public typealias T = ConvexAuthTokens

    public struct PendingCredential: Sendable {
        public let identityToken: String
        public let name: String?

        public init(identityToken: String, name: String?) {
            self.identityToken = identityToken
            self.name = name
        }
    }

    public enum RefreshOutcome: Equatable, Sendable {
        /// Existing JWT still has plenty of lifetime left.
        case reused
        /// Exchanged refresh token for a fresh JWT and pushed it to the client.
        case refreshed
        /// Network / transport / Keychain transient error; stored token preserved.
        case transientFailure
        /// No valid session remains (Keychain absent or server rejected refresh).
        case noSession
    }

    /// Refresh proactively this many seconds before the JWT's `exp`.
    static let jwtRefreshLeadTime: TimeInterval = 180

    /// Set immediately before `client.login()` for an interactive sign-in, and
    /// consumed on use. When nil, `login()` falls back to the cached session.
    ///
    /// Guarded by a lock: the SDK may call `login` off the main actor.
    public var pending: PendingCredential? {
        get { lock.withLock { _pending } }
        set { lock.withLock { _pending = newValue } }
    }

    private var _pending: PendingCredential?
    /// The JWT of the last successful exchange and when it runs out, by this
    /// phone's clock. Guarded by `lock`.
    private var lastJWT: String?
    private var lastJWTExpiry: Date?
    /// Bumped by every sign-out, so an exchange that was in flight across one
    /// writes nothing.
    private var signOuts = 0
    private var reuseNext = false
    private var forceNextRefresh = false
    private let lock = NSLock()

    /// Plain unauthenticated client, used only to invoke the public `auth:*`
    /// actions. Created lazily and cleared on background/timeout so an idle
    /// second websocket is never kept open or left half-open across naps.
    private var _actionClient: ConvexClient?
    private let deploymentUrl: String

    /// How long a refresh-token exchange may take before the socket it went
    /// down is given up on. Under the library's 10 s window for presenting a
    /// just-used refresh token again, so that an exchange which reached the
    /// server but whose answer was lost can be repeated.
    private static let exchangeLimit: Duration = .seconds(8)
    /// Interactive Apple sign-in verifies against Apple's JWKS on the server.
    private static let interactiveExchangeLimit: Duration = .seconds(12)
    private static let logoutLimit: Duration = .seconds(4)
    private let tokenStore: KeychainTokenStore

    /// Serialises refresh-token exchanges.
    ///
    /// Convex Auth **rotates** the refresh token: every successful exchange
    /// consumes the stored one and returns a replacement. Two concurrent
    /// restores would therefore both present the same token, the second would be
    /// rejected as already-used, and the session would be destroyed.
    private let refreshGate = AsyncSemaphore()

    public init(deploymentUrl: String) {
        self.deploymentUrl = deploymentUrl
        tokenStore = KeychainTokenStore()
    }

    private func currentActionClient() -> ConvexClient {
        lock.withLock {
            if let existing = _actionClient { return existing }
            let fresh = ConvexClient(deploymentUrl: deploymentUrl)
            ConvexClientKeeper.shared.hold(fresh)
            _actionClient = fresh
            return fresh
        }
    }

    /// Creates a per-client adapter that can be retired when the client is
    /// replaced, allowing `oldClient.logout()` to break `ConvexClientWithAuth`'s
    /// internal retain cycle without touching the Keychain or server session.
    func makeClientAdapter() -> ClientAuthAdapter {
        ClientAuthAdapter(provider: self)
    }

    // MARK: - AuthProvider

    public func login(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> ConvexAuthTokens {
        guard let credential = takePendingCredential() else {
            // No interactive request in flight → try a silent restore instead.
            return try await loginFromCache(onIdToken: onIdToken)
        }

        let result: SignInActionResult
        do {
            result = try await performAppleSignIn(credential: credential)
        } catch is DeadlineExpired {
            resetTransport()
            do {
                result = try await performAppleSignIn(credential: credential)
            } catch is DeadlineExpired {
                throw ConvexAuthError.unreachable
            }
        }
        return try persist(result, onIdToken: onIdToken)
    }

    private func takePendingCredential() -> PendingCredential? {
        lock.withLock {
            let value = _pending
            _pending = nil
            return value
        }
    }

    private func performAppleSignIn(credential: PendingCredential) async throws -> SignInActionResult {
        let box = ClientBox(currentActionClient())
        return try await Deadline.run(Self.interactiveExchangeLimit) {
            var params: [String: ConvexEncodable?] = ["identityToken": credential.identityToken]
            if let name = credential.name { params["name"] = name }
            return try await box.client.action(
                "auth:signIn",
                with: ["provider": "apple", "params": params]
            )
        }
    }

    /// Silent restore: exchange the cached refresh token for a fresh JWT.
    ///
    /// The stored token is cleared **only** when the server explicitly rejects
    /// it. A network failure leaves it in place: the difference between "this
    /// session is over" and "we could not reach the server just now" is the
    /// difference between signing someone out and asking again in a moment.
    public func loginFromCache(
        onIdToken: @Sendable @escaping (String?) -> Void
    ) async throws -> ConvexAuthTokens {
        let wantsReuse = consumeReuse()
        let forced = consumeForceRefresh()
        if wantsReuse, !forced, let reusable = reusableTokens(minRemaining: Self.jwtRefreshLeadTime) {
            return reusable
        }

        return try await holdingGate { [self] in
            // A concurrent exchange may have refreshed the JWT while we waited
            // on the gate. Reuse it unless a force-refresh was asked for.
            if !forced, let reusable = reusableTokens(minRemaining: Self.jwtRefreshLeadTime) {
                return reusable
            }
            return try await performRefreshExchange(onIdToken: onIdToken)
        }
    }

    /// Runs `body` as the only exchange in flight, and keeps it that way until
    /// the exchange itself has answered or timed out.
    ///
    /// In a task of its own, because a caller that gives up (a write's deadline,
    /// a background task expiring) must not release the gate while the refresh
    /// token is still on the wire: the next caller would present it again, and
    /// the server takes a late reuse for theft and revokes the session.
    private func holdingGate<Value: Sendable>(
        _ body: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try await Task { [refreshGate] in
            await refreshGate.wait()
            do {
                let value = try await body()
                await refreshGate.signal()
                return value
            } catch {
                await refreshGate.signal()
                throw error
            }
        }.value
    }

    /// Proactively refreshes the session if the JWT is missing, near expiry, or
    /// `force == true`, pushing the new token to the client behind `onIdToken`.
    func refreshActiveSession(
        force: Bool = false,
        onIdToken: @escaping @Sendable (String?) -> Void
    ) async -> RefreshOutcome {
        if !force, reusableTokens(minRemaining: Self.jwtRefreshLeadTime) != nil {
            return .reused
        }

        do {
            return try await holdingGate { [self] () -> RefreshOutcome in
                if !force, reusableTokens(minRemaining: Self.jwtRefreshLeadTime) != nil {
                    return .reused
                }
                _ = try await performRefreshExchange(onIdToken: onIdToken)
                return .refreshed
            }
        } catch ConvexAuthError.noCachedSession, ConvexAuthError.noTokens {
            return .noSession
        } catch {
            return .transientFailure
        }
    }

    /// Caller must hold `refreshGate`.
    private func performRefreshExchange(
        onIdToken: @Sendable @escaping (String?) -> Void
    ) async throws -> ConvexAuthTokens {
        let refresh: String
        switch tokenStore.lookup() {
        case let .present(token):
            refresh = token
        case .absent:
            throw ConvexAuthError.noCachedSession
        case .unreadable:
            // A Keychain that cannot be read says nothing about the session.
            // Not "no session": that would send the person to sign in again.
            throw ConvexAuthError.unreachable
        }

        let generation = lock.withLock { signOuts }
        // What a late answer of this flight's own first attempt wrote.
        let written = Box<String?>(nil)
        let result: SignInActionResult
        do {
            do {
                result = try await exchange(refresh, generation: generation, written: written)
            } catch is DeadlineExpired {
                // On a socket that is not coming back. Straight away on a new
                // one, still inside the library's 10 s window for presenting a
                // just-used token again; the first attempt, if it did reach
                // the server, has written its rotated token by now or will.
                resetTransport()
                result = try await exchange(refresh, generation: generation, written: written)
            }
        } catch {
            resetTransport()
            // Could not complete the exchange. The token may or may not have
            // been consumed server-side, but discarding it here guarantees a
            // sign-out, whereas keeping it only risks one wasted retry.
            throw ConvexAuthError.unreachable
        }

        // Checked and written in one piece, against what the Keychain holds
        // now: somebody may have signed out, or in, while this was away.
        return try persist(result, onIdToken: onIdToken) { [self] stored in
            guard signOuts == generation,
                  stored == refresh || (written.value != nil && stored == written.value)
            else { return false }
            return true
        }
    }

    /// One refresh-token exchange, bounded in time.
    ///
    /// If it answers after the deadline, the new refresh token is stored all
    /// the same, when the one it replaced is still the stored one: the server
    /// rotated it when it answered, and a token nobody wrote down is a session
    /// lost for nothing. The JWT in that late answer is dropped; the next
    /// exchange makes another.
    private func exchange(
        _ refresh: String,
        generation: Int,
        written: Box<String?>
    ) async throws -> SignInActionResult {
        let box = ClientBox(currentActionClient())
        return try await Deadline.run(Self.exchangeLimit, cancelsWork: false) { [self] in
            let result: SignInActionResult = try await box.client.action(
                "auth:signIn",
                with: ["refreshToken": refresh]
            )
            if let tokens = result.tokens {
                lock.withLock {
                    guard signOuts == generation,
                          case let .present(stored) = tokenStore.lookup(), stored == refresh
                    else { return }
                    tokenStore.refreshToken = tokens.refreshToken
                    written.value = tokens.refreshToken
                }
            }
            return result
        }
    }

    /// Asks the next `loginFromCache` to reuse the JWT in hand if it is good
    /// past the refresh threshold, instead of exchanging the refresh token.
    func reuseNextLogin() {
        lock.withLock { reuseNext = true }
    }

    /// Forces the next `loginFromCache` to exchange the refresh token even if
    /// `lastJWT` hasn't reached its local `exp` yet (e.g. server rejected it).
    func forceRefreshNextLogin() {
        lock.withLock {
            reuseNext = false
            forceNextRefresh = true
        }
    }

    private func consumeReuse() -> Bool {
        lock.withLock { defer { reuseNext = false }; return reuseNext }
    }

    private func consumeForceRefresh() -> Bool {
        lock.withLock { defer { forceNextRefresh = false }; return forceNextRefresh }
    }

    /// Whether the cached JWT is missing or will expire within `seconds`.
    func isTokenExpiringSoon(within seconds: TimeInterval = ConvexAppleAuthProvider.jwtRefreshLeadTime) -> Bool {
        let expiry = lock.withLock { lastJWT != nil ? lastJWTExpiry : nil }
        guard let expiry else { return false }
        return expiry.timeIntervalSinceNow <= seconds
    }

    /// How long until the current JWT should be proactively refreshed, or `nil`
    /// if no JWT expiry is known.
    func timeUntilProactiveRefresh(leadTime: TimeInterval = ConvexAppleAuthProvider.jwtRefreshLeadTime) -> Duration? {
        let expiry = lock.withLock { lastJWT != nil ? lastJWTExpiry : nil }
        guard let expiry else { return nil }
        let remaining = expiry.timeIntervalSinceNow - leadTime
        return .seconds(max(15, remaining))
    }

    /// The session as it stands, when its JWT has more than `minRemaining` left.
    func reusableTokens(minRemaining: TimeInterval = 60) -> ConvexAuthTokens? {
        let (jwt, expiry) = lock.withLock { (lastJWT, lastJWTExpiry) }
        guard let jwt, let expiry,
              expiry.timeIntervalSinceNow > minRemaining,
              case let .present(refresh) = tokenStore.lookup()
        else { return nil }
        return ConvexAuthTokens(token: jwt, refreshToken: refresh)
    }

    private func clearInMemoryTokens() {
        lock.withLock {
            lastJWT = nil
            lastJWTExpiry = nil
            reuseNext = false
            forceNextRefresh = false
        }
    }

    /// When a JWT runs out by this phone's clock, read without verifying: it
    /// only says when to ask again. Counted from when it arrived (`exp - iat`),
    /// so a phone whose clock is wrong still refreshes on time.
    static func expiry(of jwt: String, receivedAt now: Date = Date()) -> Date? {
        let parts = jwt.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = object["exp"] as? Double
        else { return nil }
        if let issued = object["iat"] as? Double, exp > issued {
            return now.addingTimeInterval(exp - issued)
        }
        return Date(timeIntervalSince1970: exp)
    }

    /// Drops the action client so the next auth call opens a fresh websocket.
    public func resetTransport() {
        lock.withLock { _actionClient = nil }
        ConvexClientKeeper.shared.sweepSoon()
    }

    /// Whether a silent restore is even worth attempting.
    public var hasStoredSession: Bool { storedSession != .absent }

    /// Whether a session is stored, where "could not read the Keychain" is
    /// kept apart from "nothing stored". Only `.absent` is the end of a
    /// session.
    public var storedSession: StoredSession {
        switch tokenStore.lookup() {
        case .present: .present
        case .absent: .absent
        case .unreadable: .unreadable
        }
    }

    /// `storedSession` for the launch decision, answered from a read the app
    /// started off the main thread (`LaunchWarmup`).
    public static var launchSession: StoredSession {
        switch KeychainTokenStore.launchLookup() {
        case .present: .present
        case .absent: .absent
        case .unreadable: .unreadable
        }
    }

    public enum StoredSession: Sendable { case present, absent, unreadable }

    public func extractIdToken(from authResult: ConvexAuthTokens) -> String {
        authResult.token
    }

    public func logout() async throws {
        lock.withLock {
            signOuts += 1
            tokenStore.refreshToken = nil
        }
        clearInMemoryTokens()
        // Best-effort server-side session invalidation, bounded so sign-out
        // never hangs on a dead socket.
        let box = ClientBox(currentActionClient())
        _ = try? await Deadline.run(Self.logoutLimit) {
            try await box.client.action("auth:signOut")
        }
        resetTransport()
    }

    /// Stores a sign-in or refresh answer. `stillOurs` is asked, under the
    /// lock, whether the stored token is still the one this answer replaces; an
    /// interactive sign-in starts a session and asks nothing.
    private func persist(
        _ result: SignInActionResult,
        onIdToken: @Sendable @escaping (String?) -> Void,
        stillOurs: ((_ stored: String) -> Bool)? = nil
    ) throws -> ConvexAuthTokens {
        let tokens = result.tokens
        let expiry = tokens.flatMap { Self.expiry(of: $0.token) }
        try lock.withLock {
            if let stillOurs {
                // Anything else says nothing about the session there is now, a
                // refusal included: it was about a token already replaced.
                guard case let .present(stored) = tokenStore.lookup(), stillOurs(stored) else {
                    throw ConvexAuthError.unreachable
                }
            }
            guard let tokens else {
                // The server answered and said no. Drop it so we don't loop.
                if stillOurs != nil {
                    tokenStore.refreshToken = nil
                    lastJWT = nil
                    lastJWTExpiry = nil
                }
                throw ConvexAuthError.noTokens
            }
            tokenStore.refreshToken = tokens.refreshToken
            lastJWT = tokens.token
            lastJWTExpiry = expiry
        }
        guard let tokens else { throw ConvexAuthError.noTokens }
        onIdToken(tokens.token)
        return tokens
    }
}

/// A value shared with a late answer; read and written under the provider's lock.
private final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

/// Per-client `AuthProvider` wrapper so an old `ConvexClientWithAuth` can have
/// its `logout()` invoked upon retirement to clear `ffiClient.setAuthCallback(nil)`
/// (breaking `ConvexClientWithAuth`'s internal retain cycle) without wiping the
/// real Keychain session or calling `auth:signOut`.
final class ClientAuthAdapter: AuthProvider, @unchecked Sendable {
    typealias T = ConvexAuthTokens

    private let provider: ConvexAppleAuthProvider
    private let lock = NSLock()
    private var retired = false
    /// The client's own `onIdToken`, kept so a proactive refresh reaches the
    /// client it was meant for.
    private var sink: (@Sendable (String?) -> Void)?

    init(provider: ConvexAppleAuthProvider) {
        self.provider = provider
    }

    func retire() {
        lock.withLock {
            retired = true
            sink = nil
        }
    }

    private var isRetired: Bool { lock.withLock { retired } }

    var tokenSink: @Sendable (String?) -> Void {
        lock.withLock { sink } ?? { _ in }
    }

    private func guarded(
        _ onIdToken: @Sendable @escaping (String?) -> Void
    ) -> @Sendable (String?) -> Void {
        let wrapped: @Sendable (String?) -> Void = { [weak self] token in
            guard let self, !self.isRetired else { return }
            onIdToken(token)
        }
        lock.withLock { sink = wrapped }
        return wrapped
    }

    func login(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> ConvexAuthTokens {
        guard !isRetired else { throw ConvexAuthError.unreachable }
        return try await provider.login(onIdToken: guarded(onIdToken))
    }

    func loginFromCache(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> ConvexAuthTokens {
        guard !isRetired else { throw ConvexAuthError.unreachable }
        return try await provider.loginFromCache(onIdToken: guarded(onIdToken))
    }

    func extractIdToken(from authResult: ConvexAuthTokens) -> String {
        provider.extractIdToken(from: authResult)
    }

    func logout() async throws {
        // Retired clients only clear their local FFI auth bridge; the real
        // session continues on the replacement client.
        guard !isRetired else { return }
        try await provider.logout()
    }
}

/// Tokens returned by `auth:signIn`.
public struct ConvexAuthTokens: Decodable, Sendable {
    public let token: String
    public let refreshToken: String

    init(token: String, refreshToken: String) {
        self.token = token
        self.refreshToken = refreshToken
    }
}

/// `ConvexClient` carries no `Sendable` conformance; it is a thin wrapper over
/// a client built for concurrent use.
private final class ClientBox: @unchecked Sendable {
    let client: ConvexClient
    init(_ client: ConvexClient) { self.client = client }
}

private struct SignInActionResult: Decodable, Sendable {
    let tokens: ConvexAuthTokens?
}

public enum ConvexAuthError: LocalizedError, Sendable {
    case noCachedSession
    /// The exchange could not be completed — offline, or the backend was
    /// restarting. Distinct from rejection, because it must not sign anyone out.
    case unreachable
    case noTokens
    case rejectedByServer(String)

    public var errorDescription: String? {
        switch self {
        case .noCachedSession:
            String(localized: "auth.noCachedSession", defaultValue: "No saved session to restore.")
        case .unreachable:
            String(localized: "error.offline", defaultValue: "You're offline. We'll retry when you're back.")
        case .noTokens:
            String(localized: "auth.noTokens", defaultValue: "Sign in failed. Please try again.")
        case let .rejectedByServer(message):
            message
        }
    }

    /// Turns a raw convex-swift / `@convex-dev/auth` error into something a
    /// person can act on. These arrive as opaque strings, so matching on the
    /// text is the only handle we have.
    public static func mapped(_ error: any Error) -> AppError {
        if let authError = error as? ConvexAuthError {
            switch authError {
            case .unreachable: return .offline
            case .noCachedSession: return .notAuthenticated
            case .noTokens, .rejectedByServer: return .server(authError.errorDescription ?? "")
            }
        }
        let text = String(describing: error)
        if text.contains("Missing Apple identity token") || text.contains("Apple token has no subject") {
            return .server(String(
                localized: "auth.appleTokenInvalid",
                defaultValue: "Apple didn't return a valid sign-in token. Please try again."
            ))
        }
        // `jose` throws these when signature, audience or expiry don't check out.
        if text.contains("JWSSignatureVerificationFailed")
            || text.contains("JWTClaimValidationFailed")
            || text.contains("JWTExpired") {
            return .server(String(
                localized: "auth.appleTokenUnverified",
                defaultValue: "That Apple sign-in couldn't be verified. Please try again."
            ))
        }
        return AppError(error)
    }
}

/// Minimal async semaphore, so one refresh happens at a time.
///
/// `DispatchSemaphore` would block a cooperative thread, which is exactly what
/// Swift concurrency forbids.
actor AsyncSemaphore {
    private var isTaken = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard isTaken else {
            isTaken = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func signal() {
        guard let next = waiters.first else {
            isTaken = false
            return
        }
        waiters.removeFirst()
        next.resume()
    }
}
