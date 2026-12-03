import ActivityKit
import Foundation
import Synchronization

/// The line from a Live Activity button to the cook screen.
///
/// A `LiveActivityIntent` runs in the app's own process, so a plain in-memory
/// channel is enough: the intent posts, the feature listening to `commands()`
/// receives. If nothing listens (the app was relaunched by the button after
/// being killed, so the cook's place is gone) the activity is ended rather than
/// left with buttons that do nothing.
final class CookingActivityChannel: Sendable {
    static let shared = CookingActivityChannel()

    private struct State {
        var listeners: [UUID: AsyncStream<CookingCommand>.Continuation] = [:]
        /// Counts every change the activity has actually taken, so a button's
        /// intent can wait for its own effect before the app is suspended again.
        var applied = 0
    }

    private let state = Mutex(State())

    /// Every command posted from now on. Ends when the stream is cancelled.
    func commands() -> AsyncStream<CookingCommand> {
        AsyncStream { continuation in
            let id = UUID()
            state.withLock { $0.listeners[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.state.withLock { $0.listeners[id] = nil }
            }
        }
    }

    /// The activity took an update or ended; wakes whoever waits in `deliver`.
    func noteApplied() {
        state.withLock { $0.applied += 1 }
    }

    /// Posts `command`. Returns whether anything was listening.
    private func post(_ command: CookingCommand) -> Bool {
        let targets = state.withLock { Array($0.listeners.values) }
        targets.forEach { $0.yield(command) }
        return !targets.isEmpty
    }

    /// What every intent does: hand the command over, then wait (briefly) for
    /// the activity to show its effect. Without the wait the system may suspend
    /// the app the moment `perform` returns, and the update lands late.
    func deliver(_ command: CookingCommand) async {
        let before = state.withLock { $0.applied }
        guard post(command) else {
            for activity in Activity<CookingActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        for _ in 0..<40 {
            if state.withLock({ $0.applied }) != before { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
