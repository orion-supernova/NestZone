import Foundation

/// Runs the writes for one thing in the order they were made.
///
/// A swipe and its undo are two requests, and they are sent in parallel like
/// any others, so a retraction could reach the server before the vote it
/// retracts and leave the vote standing. Each key's writes chain: a write waits
/// for the one before it to answer (whatever the answer was) and then goes.
actor VoteSerializer {
    static let shared = VoteSerializer()

    private var tails: [String: Task<Void, Error>] = [:]

    func run(_ key: String, _ operation: @escaping @Sendable () async throws -> Void) async throws {
        let previous = tails[key]
        let task = Task<Void, Error> {
            _ = await previous?.result
            try await operation()
        }
        tails[key] = task
        defer { if tails[key] == task { tails[key] = nil } }
        try await task.value
    }
}
