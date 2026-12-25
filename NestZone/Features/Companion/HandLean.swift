import Foundation

/// How far a hand has the companion leaning, in the wind's own units.
///
/// A plain reference on purpose: a drag writes it on every move and the scene
/// reads it once a frame inside its `TimelineView`, so following a finger
/// invalidates no view.
final class HandLean {
    private var pull = 0.0
    private var releasedAt: Date?

    func pull(_ lean: Double) {
        pull = lean
        releasedAt = nil
    }

    func release() {
        releasedAt = Date()
    }

    /// The lean at a frame's date: what the hand holds, then easing home.
    func lean(at date: Date) -> Double {
        guard let releasedAt else { return pull }
        return pull * max(0, 1 - date.timeIntervalSince(releasedAt) / 0.8)
    }
}
