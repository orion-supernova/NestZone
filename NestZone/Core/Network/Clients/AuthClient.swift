import ComposableArchitecture
import ConvexMobile
import Foundation

/// Sign-in, sign-out, and the signed-in profile.
@DependencyClient
public struct AuthClient: Sendable {
    /// Live auth state. Yields on every transition, including the silent
    /// restore at launch.
    public var authState: @Sendable () -> AsyncStream<AuthStatus> = { .never }
    /// The signed-in user's own profile, kept current by `users:me`.
    public var currentUser: @Sendable () -> AsyncThrowingStream<User?, any Error> = { .never }
    /// Exchanges an Apple credential for a Convex session.
    ///
    /// The credential comes from SwiftUI's own `SignInWithAppleButton`, so the
    /// app no longer keeps an `ASAuthorizationController` delegate alive by hand
    /// behind a transparent tap target. There is no sign-up: Apple reports
    /// whether this is a first authorization and the backend creates the account
    /// keyed on Apple's stable `sub`.
    public var signInWithApple: @Sendable (AppleCredential) async throws -> Void
    /// Signs out. Takes the device's push token so the backend can stop sending
    /// this household's notifications to a device nobody is signed in on.
    public var signOut: @Sendable (_ pushToken: String?) async -> Void
    /// Attempts a silent restore from the Keychain.
    public var restoreSession: @Sendable () async -> RestoreOutcome = { .noSession }
    /// Asks whether the launch may draw the app from what the device already
    /// knows while `restoreSession` runs: true when a session is stored. Says
    /// yes by closing the connection's gate, so every read and write a screen
    /// starts in the meantime waits for the session instead of going out
    /// without one. Synchronous, because the gate has to be shut before the
    /// first screen that could start a read exists. Call `restoreSession` after
    /// a yes, and only once.
    public var beginOptimisticLaunch: @Sendable () -> Bool = { false }
    /// Ends an optimistic launch that will not get an answer, so nothing is
    /// left waiting on a session that is not coming.
    public var endOptimisticLaunch: @Sendable () -> Void = {}
    public var updateDisplayName: @Sendable (String) async throws -> Void
    /// Deletes the signed-in account on the server (`users:deleteAccount`), then
    /// ends the session on this device. The code is the fresh `authorizationCode`
    /// of a Sign in with Apple the person just did, which lets the server revoke
    /// the Apple token; without one the account is still deleted.
    ///
    /// There is no push token to unregister first: the server deletes the
    /// account's devices itself, and after that there is no identity left to
    /// authorise the mutation with.
    public var deleteAccount: @Sendable (_ authorizationCode: String?) async throws -> Void
}

/// What SwiftUI's `SignInWithAppleButton` hands back, reduced to the two things
/// the backend needs.
public struct AppleCredential: Equatable, Sendable {
    public let identityToken: String
    /// Apple supplies this ONLY on a user's very first authorization; every
    /// later sign-in omits it, which is why the app also offers an editable
    /// display name in Settings.
    public let displayName: String?

    public init(identityToken: String, displayName: String?) {
        self.identityToken = identityToken
        self.displayName = displayName
    }
}

/// Why a silent restore did or did not produce a session.
public enum RestoreOutcome: Equatable, Sendable {
    case restored
    /// Nothing in the Keychain — a genuinely signed-out device.
    case noSession
    /// A session exists but could not be exchanged right now.
    case transientFailure
}

public enum AuthStatus: Equatable, Sendable {
    case unknown
    case authenticated
    case unauthenticated
}

extension AuthClient: DependencyKey {
    public static let liveValue: AuthClient = {
        let connection = ConvexConnection.shared

        return AuthClient(
            authState: {
                AsyncStream { continuation in
                    let box = CancellableBoxPublic()
                    box.cancellable = connection.authState.sink { state in
                        let status: AuthStatus = switch state {
                        case .authenticated: .authenticated
                        case .unauthenticated: .unauthenticated
                        // `.loading` is transient — it fires during every
                        // sign-in attempt. Reporting it would tear down and
                        // rebuild the auth screen mid-typing.
                        case .loading: .unknown
                        }
                        continuation.yield(status)
                    }
                    continuation.onTermination = { _ in box.cancel() }
                }
            },
            currentUser: {
                AsyncThrowingStream { continuation in
                    let task = Task {
                        do {
                            for try await user in connection
                                .subscribe(to: "users:me", as: User?.self)
                                .transforming({ StoreDemo.maskedMe($0) })
                                .recordingAvatars({ AvatarDirectory.record($0) }) {
                                if user == nil, !(await connection.shouldEmitNilCurrentUser()) {
                                    continue
                                }
                                continuation.yield(user)
                            }
                            continuation.finish()
                        } catch {
                            continuation.finish(throwing: error)
                        }
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            },
            signInWithApple: { credential in
                connection.authProvider.pending = .init(
                    identityToken: credential.identityToken,
                    name: credential.displayName
                )
                if case let .failure(error) = await connection.client.login() {
                    connection.authProvider.pending = nil
                    throw ConvexAuthError.mapped(error)
                }
                // A session now exists, whatever state the gate was left in.
                connection.gate.open()
                connection.supervisor.noteActivity()
            },
            signOut: { pushToken in
                // Unregister first: after `logout()` there is no identity left
                // to authorise the mutation with.
                await PushTokenMemory.standard.unregisterAtSignOut(current: pushToken) { token in
                    try await connection.mutate(
                        "push:unregisterDevice", args: ["token": token]
                    )
                }
                // Likewise the Live Activities: they hold this house's data.
                await LiveActivityController.shared.signedOut()
                await connection.client.logout()
                // No session is coming: nothing may stay waiting for one.
                connection.gate.reject()
                connection.supervisor.noteSignedOut()
            },
            restoreSession: {
                guard connection.authProvider.storedSession != .absent else {
                    connection.gate.reject()
                    return .noSession
                }
                // A session that is already live (a background refresh in an
                // app still in memory) is only topped up. Logging the live
                // client in again publishes `.unauthenticated` if that fails,
                // which signs out somebody whose token is perfectly good.
                if case .authenticated = connection.supervisor.authState.value {
                    await connection.supervisor.ensureFreshTokenIfNeeded()
                    guard connection.authProvider.storedSession != .absent else { return .noSession }
                    connection.gate.open()
                    return .restored
                }
                if case .success = await connection.client.loginFromCache() {
                    connection.gate.open()
                    connection.supervisor.noteActivity()
                    return .restored
                }
                // The provider drops the stored token only when the server
                // answered and refused it. If the Keychain now says there is
                // nothing, the session is over: say so now rather than after
                // another round of retries. Only a Keychain that *answered*
                // counts; one that could not be read is a bad moment, and a
                // bad moment must never send somebody to sign in or clear their
                // household.
                guard connection.authProvider.storedSession != .absent else {
                    connection.gate.reject()
                    return .noSession
                }
                // A stored session that failed to restore is far more likely to
                // be a bad moment than a real sign-out, so say so and let the
                // caller retry rather than showing the sign-in screen.
                connection.gate.markOffline()
                return .transientFailure
            },
            beginOptimisticLaunch: {
                #if DEBUG || MEASURE
                // `-optimisticLaunch 0` is the launch as it was, for measuring
                // the two against each other.
                if UserDefaults.standard.object(forKey: "optimisticLaunch") != nil,
                   !UserDefaults.standard.bool(forKey: "optimisticLaunch") { return false }
                #endif
                guard ConvexAppleAuthProvider.launchSession != .absent else { return false }
                connection.gate.begin()
                return true
            },
            endOptimisticLaunch: {
                // The restore is over without an answer (cancelled). Whatever
                // waits is told no, and the gate opens.
                connection.gate.reject()
            },
            updateDisplayName: { name in
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    throw AppError.validation(String(
                        localized: "validation.nameEmpty",
                        defaultValue: "Enter a name."
                    ))
                }
                // Returns the patched document, so it cannot use the SDK's
                // no-result overload.
                try await connection.mutate("users:updateProfile", args: ["name": trimmed])
            },
            deleteAccount: { code in
                // Omitted rather than null when there is no code: the server's
                // argument is optional, and a missing field is what says so.
                let args: [String: ConvexEncodable?]? = code.map { ["authorizationCode": $0] }
                do {
                    let _: ConvexConnection.Discarded? = try await connection.act(
                        "users:deleteAccount", args: args
                    )
                } catch let error as AppError {
                    // The code came from a different Apple ID: nothing was
                    // deleted, and the person can do something about it.
                    if case let .server(message) = error, message.contains("APPLE_ACCOUNT_MISMATCH") {
                        throw AppError.validation(String(localized: L10n.settingsDeleteAccountWrongApple))
                    }
                    // The session was already gone (the server deleted the
                    // account and the answer never arrived, or a second tap
                    // came after the first). Nothing is left to refuse: end
                    // it the way a finished deletion does.
                    guard error.meansSessionIsGone else { throw error }
                }
                // The account is gone, so the session is too. Same ending as
                // a sign-out, minus the unregister that can no longer be made.
                await connection.client.logout()
                connection.gate.reject()
                connection.supervisor.noteSignedOut()
            }
        )
    }()

    public static let testValue = AuthClient()
}

extension DependencyValues {
    public var auth: AuthClient {
        get { self[AuthClient.self] }
        set { self[AuthClient.self] = newValue }
    }
}
