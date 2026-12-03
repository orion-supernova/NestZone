import Foundation

/// Every failure the UI can be asked to show.
///
/// Screens used to surface `error.localizedDescription` straight from Convex,
/// which produced strings like "The data couldn't be read because it isn't in
/// the correct format" in front of users. Mapping to a closed set lets the UI
/// say something true and actionable, and lets tests assert on a case.
public enum AppError: Error, Equatable, Sendable {
    /// No home is selected, so a home-scoped call cannot be made.
    case noHomeSelected
    /// The session expired or was never established.
    case notAuthenticated
    /// The device is offline or the socket is down.
    case offline
    /// The server rejected the request.
    case server(String)
    /// The payload did not match what the client expected.
    case decoding(String)
    /// Local validation failed before anything was sent.
    case validation(String)
    case cancelled
    /// The server refused because the house has no NestZone Plus. Opens the
    /// paywall instead of an alert; `nil` is a feature this build has no name
    /// for.
    case proRequired(ProFeature?)
    /// The server said no on purpose, with a reason a person can act on (a
    /// blocked chat, a paused chat, a reaction it does not have).
    case refused(ServerRefusal)
    case unknown(String)

    public init(_ error: any Error) {
        switch error {
        case let appError as AppError:
            self = appError
        case is CancellationError:
            self = .cancelled
        case let urlError as URLError:
            self = switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: .offline
            case .cancelled: .cancelled
            default: .server(urlError.localizedDescription)
            }
        case let decodingError as DecodingError:
            self = .decoding(String(describing: decodingError))
        default:
            self = .unknown(error.localizedDescription)
        }
    }
}

extension AppError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noHomeSelected:
            String(localized: "error.noHomeSelected", defaultValue: "Pick a home first.")
        case .notAuthenticated:
            String(localized: "error.notAuthenticated", defaultValue: "You've been signed out. Sign in to continue.")
        case .offline:
            String(localized: "error.offline", defaultValue: "You're offline. We'll retry when you're back.")
        case let .server(message):
            // The server's own words are for the log. The few it says on
            // purpose, because the person can do something about them, have
            // copy of their own (`CompanionVoteRefusal`).
            CompanionVoteRefusal(serverMessage: message).map { String(localized: $0.copy) }
                ?? String(localized: "error.server", defaultValue: "Something went wrong on our end. Try again.")
        case .decoding:
            String(localized: "error.decoding", defaultValue: "We couldn't read that response. Try again.")
        case let .validation(message):
            message
        case .cancelled:
            nil
        case .proRequired(.houseSize):
            String(localized: L10n.joinHouseFull)
        case .proRequired:
            String(localized: L10n.proRequiredMessage)
        case let .refused(refusal):
            String(localized: refusal.copy)
        case .unknown:
            String(localized: "error.unknown", defaultValue: "Something went wrong. Try again.")
        }
    }

    /// The server no longer knows who is asking: the session, or the account
    /// itself, is gone.
    public var meansSessionIsGone: Bool {
        switch self {
        case .notAuthenticated: true
        case let .server(message):
            message.contains("Not authenticated") || message.contains("Authenticated user not found")
        default: false
        }
    }

    /// The server refused the call because the presented JWT was missing,
    /// expired, or invalid. When a refresh token is still in the Keychain, this
    /// is recoverable by refreshing the JWT or re-authenticating the socket.
    public var isAuthRejection: Bool {
        switch self {
        case .notAuthenticated:
            return true
        case let .server(message):
            let lower = message.lowercased()
            // Narrow on purpose: a yes retries a write, so a message that
            // merely mentions a token or a signature must not match.
            return lower.contains("not authenticated")
                || lower.contains("unauthenticated")
                || lower.contains("invalidauthheader")
        default:
            return false
        }
    }

    /// A server refusal that will fail identically on every retry of the same
    /// query/arguments, rather than a transient load or deployment blip.
    public var isDeterministicServerRefusal: Bool {
        guard case let .server(message) = self else { return false }
        return message.contains("ArgumentValidationError")
            || message.contains("Could not find public function")
            // "Home not found", "Poll not found" and the rest of them.
            || message.contains(" not found")
            || message.contains("Not a member of this home")
            || message.contains("Not a participant")
            || message.contains("is not attached to a home")
            || message.contains("belongs to another home")
    }

    /// Turns a `ClientError.InternalError` message into either a `.decoding`
    /// error (when `SubscriptionAdapter` failed to decode JSON) or a transport
    /// error (`.offline` when the socket is down, `.server` otherwise).
    public static func fromInternalError(_ message: String, isConnected: Bool) -> AppError {
        let lower = message.lowercased()
        // The message is a `DecodingError`'s localized description, so it is
        // compared in the app's own language first.
        let path = DecodingError.Context(codingPath: [], debugDescription: "")
        let localized = [
            DecodingError.dataCorrupted(path),
            DecodingError.valueNotFound(String.self, path),
        ].map { ($0 as any Error).localizedDescription }
        if localized.contains(message)
            || lower.contains("couldn’t be read")
            || lower.contains("couldn't be read")
            || lower.contains("correct format")
            || lower.contains("data corrupted")
            || lower.contains("keynotfound")
            || lower.contains("typemismatch")
            || lower.contains("valuenotfound") {
            return .decoding(message)
        }
        return isConnected ? .server(message) : .offline
    }

    /// Detail for the log, never for the user.
    public var diagnostic: String {
        switch self {
        case .noHomeSelected: "noHomeSelected"
        case .notAuthenticated: "notAuthenticated"
        case .offline: "offline"
        case let .server(m): "server: \(m)"
        case let .decoding(m): "decoding: \(m)"
        case let .validation(m): "validation: \(m)"
        case .cancelled: "cancelled"
        case let .proRequired(feature): "proRequired: \(feature?.rawValue ?? "?")"
        case let .refused(refusal): "refused: \(refusal.rawValue)"
        case let .unknown(m): "unknown: \(m)"
        }
    }

    /// Cancellation is bookkeeping, not something to show anyone. A Plus
    /// refusal is answered by the paywall, which `ConvexConnection` has already
    /// asked for, so no alert goes on top of it.
    public var isSilent: Bool {
        switch self {
        case .cancelled, .proRequired: true
        default: false
        }
    }
}

extension AppError {
    /// Whether this is the request failing to get an answer, rather than an
    /// answer. A write that failed this way may or may not have been applied
    /// and may be sent again as it was; one that failed any other way will
    /// fail the same again.
    ///
    /// The edge: `ConvexConnection.mapped` turns an `InternalError` into
    /// `.offline` only while the socket is down at that moment. A link that
    /// drops *during* a call can still arrive as `.server`, and is taken here
    /// as an answer. The cost is bounded: the import is not marked (it asks
    /// again next launch only if the file is still unmarked), and a buy or
    /// start that was in fact applied is corrected by the push and replayed by
    /// its request id.
    public var isTransport: Bool {
        switch self {
        case .offline, .cancelled, .notAuthenticated: true
        case .noHomeSelected, .server, .decoding, .validation, .proRequired, .refused, .unknown: false
        }
    }
}
