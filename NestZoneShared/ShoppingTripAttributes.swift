import ActivityKit
import Foundation

/// The shopping trip, as the server pushes it (`backend/convex/lib/liveActivity.ts`,
/// section 1: keep the two in step). Started on the phone of whoever heads out
/// (`shopping:startTrip`, then `Activity.request`); the server keeps it up to
/// date as the list is ticked off and ends it when the trip is over.
///
/// Compiled into the app and into the widget extension, so it knows nothing of
/// TCA or the design system.
struct ShoppingTripAttributes: ActivityAttributes {
    var homeId: String
    var homeName: String
    /// The server's trip id: what "Done shopping" ends. The server never
    /// starts this activity, so it is the phone's alone to set.
    var tripId: String
    /// `AppTheme.rawValue` (`CookingAccent`); `nil` reads as the basic theme.
    var themeID: String?
    /// The in-app language when one was picked, else the phone's own.
    var localeID: String?

    var locale: Locale {
        localeID.map { Locale(identifier: $0) } ?? .autoupdatingCurrent
    }

    struct ContentState: Codable, Hashable {
        /// Items still on the list.
        var left: Int
        /// Ticked since the trip started.
        var bought: Int
        /// Up to three outstanding names, oldest first.
        var next: [String]
        /// Unix seconds, not a `Date`: ActivityKit would read a `Date` as
        /// seconds since 2001.
        var updatedAt: Double
        /// True only on the final push.
        var ended: Bool

        /// 0...1 for the bar: bought out of everything the trip has seen.
        var progress: Double {
            let total = left + bought
            return total > 0 ? Double(bought) / Double(total) : 0
        }
    }
}
