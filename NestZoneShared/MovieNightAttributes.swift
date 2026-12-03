import ActivityKit
import Foundation

/// A movie round, as the server pushes it (`backend/convex/lib/liveActivity.ts`,
/// section 2). Started on each person's phone when they open the round; the
/// server pushes the votes as they come and ends it on the match.
struct MovieNightAttributes: ActivityAttributes {
    var pollId: String
    var title: String
    /// Which house, for the update-token registration. The server never starts
    /// this activity, so the phone sets it.
    var homeId: String
    var themeID: String?
    var localeID: String?

    var locale: Locale {
        localeID.map { Locale(identifier: $0) } ?? .autoupdatingCurrent
    }

    struct ContentState: Codable, Hashable {
        /// The round's title.
        var title: String
        /// People in the house.
        var members: Int
        /// People who have swiped at least once.
        var voted: Int
        /// People through the whole deck.
        var finished: Int
        /// The title with the most yeses so far, if any.
        var leader: Leader?
        /// Set on the match, when the push is the last.
        var winner: Winner?
        var updatedAt: Double

        struct Leader: Codable, Hashable {
            var title: String
            var yes: Int
        }

        struct Winner: Codable, Hashable {
            var title: String
            /// A poster URL. A Live Activity cannot fetch images, so only the
            /// title is drawn; the field is carried to stay in step with the
            /// server.
            var poster: String?
        }
    }
}
