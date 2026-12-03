import Foundation

/// What a button on one of the server-driven Live Activities asks the app to
/// do. The intent posts it; the app (`LiveActivityController`) does it, so the
/// activity and the screens never disagree.
enum LiveCommand: Sendable, Equatable {
    /// "Done shopping": ends the trip on the server and the activity here.
    case endShoppingTrip(tripID: String)
}
