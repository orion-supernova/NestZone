import ActivityKit
import Foundation

/// Tonight, as the server pushes it (`backend/convex/lib/liveActivity.ts`,
/// section 3). The server starts it at 16:00 house time (push-to-start), so
/// the attributes arrive as the server wrote them: `themeID` and `localeID`
/// are absent and read as the basic theme and the phone's language, because
/// the server cannot know either and there is no App Group to read them from.
struct TonightAttributes: ActivityAttributes {
    var homeId: String
    var homeName: String
    /// `YYYY-MM-DD`, the house's day.
    var day: String
    var themeID: String?
    var localeID: String?

    var locale: Locale {
        localeID.map { Locale(identifier: $0) } ?? .autoupdatingCurrent
    }

    struct ContentState: Codable, Hashable {
        /// Tonight's meal plan, if there is one.
        var dinner: Dinner?
        /// The next thing on tonight.
        var event: Event?
        var home: Int
        var late: Int
        var out: Int
        /// Extra people the answers bring.
        var guests: Int
        /// home + late + guests.
        var eating: Int
        /// Members who have not answered.
        var waiting: Int
        /// First names of who is in, at most four.
        var names: [String]
        var updatedAt: Double

        struct Dinner: Codable, Hashable {
            /// "cook", "order" or "out"; read through `mode`, so a new kind
            /// from a newer server degrades instead of failing the decode.
            var kind: String
            var title: String?

            enum Mode { case cook, order, out }

            var mode: Mode {
                switch kind {
                case "order": .order
                case "out": .out
                default: .cook
                }
            }
        }

        struct Event: Codable, Hashable {
            var title: String
            /// Unix seconds.
            var start: Double
            var end: Double

            var startDate: Date { Date(timeIntervalSince1970: start) }
            var endDate: Date { Date(timeIntervalSince1970: end) }
        }
    }
}
