import ActivityKit
import Foundation
import Synchronization

/// The line from a Live Activity button to the app.
///
/// A `LiveActivityIntent` runs in the app's own process, so the app installs
/// one handler and the intent calls it. If the button woke a killed app, the
/// handler is not installed yet: the command is kept as pending and the app
/// runs it the moment it installs the handler (after its session is back).
/// `deliver` waits for that for a while, and without an answer ends the card
/// rather than leave a button that does nothing.
final class LiveActivityChannel: Sendable {
    static let shared = LiveActivityChannel()

    typealias Handler = @Sendable (LiveCommand) async throws -> Void

    private struct State {
        var handler: Handler?
        var pending: [LiveCommand] = []
    }

    private let state = Mutex(State())

    /// Installs the handler and runs whatever came in while there was none.
    func install(_ handler: @escaping Handler) async {
        let waiting = state.withLock { state -> [LiveCommand] in
            state.handler = handler
            defer { state.pending = [] }
            return state.pending
        }
        for command in waiting { try? await handler(command) }
    }

    /// Throws what the handler throws, so the intent (and the card) can say
    /// the trip was not ended.
    func deliver(_ command: LiveCommand) async throws {
        if let current = state.withLock({ $0.handler }) {
            try await current(command)
            return
        }
        state.withLock { $0.pending.append(command) }
        for _ in 0..<200 {
            try? await Task.sleep(for: .milliseconds(50))
            let drained = state.withLock { !$0.pending.contains(command) }
            if drained { return }
        }
        state.withLock { state in
            if let index = state.pending.firstIndex(of: command) { state.pending.remove(at: index) }
        }
        switch command {
        case .endShoppingTrip(let tripID):
            for activity in Activity<ShoppingTripAttributes>.activities where activity.attributes.tripId == tripID {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
