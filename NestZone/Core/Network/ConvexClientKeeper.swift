import ConvexMobile
import Foundation
import os

/// Makes sure a Convex client's Rust half is torn down where that is safe.
///
/// `ConvexClient.ffiClient` owns the runtime the SDK's callbacks run on, and the
/// auth bridge holds it too (through the token handler). Let a signed-in client
/// go and the *last* release can happen on one of that runtime's own threads.
/// Rust answers a runtime dropped from inside itself with a panic, and the
/// generated `try!` takes the app down: 2.0.4 and 2.0.5 crashed that way after
/// the supervisor had replaced a client.
///
/// So every client is held here from the moment it is made, and its Rust object
/// is dropped only once nothing else refers to it, on a queue of our own.
///
/// The Rust object is found by reflection, because the SDK keeps it private.
/// `ConvexClientReleaseTests` fails if an SDK update moves it.
final class ConvexClientKeeper: @unchecked Sendable {
    static let shared = ConvexClientKeeper()

    private final class Held {
        var object: AnyObject?
        init(_ object: AnyObject) { self.object = object }
    }

    /// When to look again after a client has been let go. The bridge is usually
    /// gone within milliseconds.
    private static let looks: [Double] = [1, 3, 7, 15, 30, 60]

    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "Reconnect")

    private let queue = DispatchQueue(label: "com.walhallaa.NestZone.convex-keeper", qos: .utility)
    private let lock = NSLock()
    private var held: [Held] = []
    /// A client whose Rust half cannot be found is never let go: a leak is
    /// better than a crash.
    private var unreadable: [ConvexClient] = []

    var count: Int { lock.withLock { held.count } }

    /// Call as soon as a client is made, before it can be let go.
    func hold(_ client: ConvexClient) {
        guard let object = Self.rustClient(of: client) else {
            Self.log.fault("no ffiClient on ConvexClient; keeping the whole client")
            lock.withLock { unreadable.append(client) }
            return
        }
        lock.withLock { held.append(Held(object)) }
    }

    /// Call after letting a client go.
    func sweepSoon() {
        for delay in Self.looks {
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.sweep() }
        }
    }

    /// Frees every Rust object that only this keeper still refers to. Runs on
    /// `queue`, which is never one of the SDK's threads.
    private func sweep() {
        let free = lock.withLock { () -> [Held] in
            var alone: [Held] = []
            held.removeAll { entry in
                guard isKnownUniquelyReferenced(&entry.object) else { return false }
                alone.append(entry)
                return true
            }
            return alone
        }
        // Outside the lock: tearing a runtime down takes a moment.
        for entry in free { entry.object = nil }
    }

    private static func rustClient(of client: ConvexClient) -> AnyObject? {
        var mirror: Mirror? = Mirror(reflecting: client)
        while let current = mirror {
            if let child = current.children.first(where: { $0.label == "ffiClient" }) {
                return child.value as AnyObject
            }
            mirror = current.superclassMirror
        }
        return nil
    }
}
