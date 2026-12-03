import Foundation
import Observation

/// One live read held by a view that has no reducer of its own: a chart, a
/// report card, a ledger on an event page. The view starts it from `.task`,
/// so it is cancelled with the view, and the subscription is the same
/// `ConvexConnection.subscribe` every feature uses; nothing is fetched twice.
///
/// Read-only on purpose. A panel that writes has a reducer and owns its
/// rollback there.
@MainActor
@Observable
final class LiveRead<Value: Sendable> {
    private(set) var value: Value?
    /// The read ended in an error before it ever delivered.
    private(set) var failed = false

    /// Forget what was read, so a new question does not show the old answer.
    func reset() { value = nil; failed = false }

    func run(_ stream: @Sendable () -> AsyncThrowingStream<Value, any Error>) async {
        failed = false
        do {
            for try await next in stream() { value = next }
        } catch is CancellationError {
            // The view went away; nothing to say.
        } catch {
            if value == nil { failed = true }
        }
    }
}
