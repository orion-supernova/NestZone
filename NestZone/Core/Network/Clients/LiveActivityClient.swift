import ComposableArchitecture
import Foundation

/// The Live Activities the server keeps up to date (shopping trip, movie
/// night, Tonight), all free. Every call is safe when Live Activities are off
/// (it does nothing), and tests get a client that never touches ActivityKit.
/// The tokens and the pushes are `LiveActivityController`'s.
@DependencyClient
struct LiveActivityClient: Sendable {
    /// Registers this phone's tokens with the server for the life of the
    /// session. Run it in a cancellable effect; it ends when cancelled.
    var observe: @Sendable () async -> Void
    /// Puts the trip's card on the lock screen.
    var startShopping: @Sendable (_ homeID: HomeID, _ tripID: String, _ state: ShoppingTripAttributes.ContentState) async -> Void
    /// Back home: the card says so and goes.
    var endShopping: @Sendable (_ tripID: String) async -> Void
    /// The round is open on this phone: its card goes up once.
    /// The session is over (signed out, refused, deleted): every card goes and
    /// the server forgets this phone's tokens. Best effort.
    var signedOut: @Sendable () async -> Void
    var openMovieRound: @Sendable (_ homeID: HomeID, _ pollID: PollID, _ title: String) async -> Void
    /// These rounds are closed: their cards on this phone go now.
    var endMovieRounds: @Sendable (_ pollIDs: [PollID]) async -> Void
}

extension LiveActivityClient: DependencyKey {
    static let liveValue = LiveActivityClient(
        observe: { await LiveActivityController.shared.observe() },
        startShopping: { homeID, tripID, state in
            await LiveActivityController.shared.startShopping(homeID: homeID.rawValue, tripID: tripID, state: state)
        },
        endShopping: { await LiveActivityController.shared.endShopping(tripID: $0) },
        signedOut: { await LiveActivityController.shared.signedOut() },
        openMovieRound: { homeID, pollID, title in
            await LiveActivityController.shared.openMovieRound(homeID: homeID.rawValue, pollID: pollID.rawValue, title: title)
        },
        endMovieRounds: { pollIDs in
            await LiveActivityController.shared.endMovieRounds(pollIDs: Set(pollIDs.map(\.rawValue)))
        }
    )

    static let testValue = LiveActivityClient(
        observe: {},
        startShopping: { _, _, _ in },
        endShopping: { _ in },
        signedOut: {},
        openMovieRound: { _, _, _ in },
        endMovieRounds: { _ in }
    )

    static let previewValue = testValue
}

extension DependencyValues {
    var liveActivity: LiveActivityClient {
        get { self[LiveActivityClient.self] }
        set { self[LiveActivityClient.self] = newValue }
    }
}
