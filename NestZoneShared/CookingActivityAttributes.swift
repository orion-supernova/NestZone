import ActivityKit
import Foundation

/// The cooking Live Activity: what is fixed for the whole cook, and what
/// changes as the cook moves through the steps.
///
/// Compiled into the app and into the widget extension, so it knows nothing of
/// TCA or the app's design tokens. The extension reads this and draws; the app
/// builds it from `RecipeDetailFeature.State`.
struct CookingActivityAttributes: ActivityAttributes {
    /// The recipe's name. Fixed for the cook, so an update never resends it.
    var recipeTitle: String
    /// `AppTheme.rawValue`, so the activity wears the household's accent
    /// (`CookingAccent`). Fixed at the start: a theme changed mid-cook waits for
    /// the next cook.
    var themeID: String
    /// The in-app language when the person picked one, `nil` for "follow the
    /// phone". The extension cannot see the app's picker, so it is told.
    var localeID: String?

    var locale: Locale {
        localeID.map { Locale(identifier: $0) } ?? .autoupdatingCurrent
    }

    struct ContentState: Codable, Hashable {
        /// Zero-based, like the feature's `step`.
        var step: Int
        var stepCount: Int
        /// The step's words, already trimmed (`shortened`): an activity is
        /// capped at 4 KB and two lines is all the lock screen draws.
        var stepText: String
        /// At most two, soonest first. A done one stays until it is dismissed.
        var timers: [CookingTimer]
        /// The last step is done: "Enjoy your meal!" instead of the controls.
        var isFinished: Bool

        /// "Step 3 of 7" is one-based.
        var stepNumber: Int { min(max(step, 0) + 1, max(stepCount, 1)) }

        /// 0...1, for the slim bar. The step you are on counts as under way,
        /// not done, so the bar is never full until the finish.
        var progress: Double {
            guard stepCount > 0 else { return 0 }
            return isFinished ? 1 : Double(stepNumber) / Double(stepCount)
        }

        /// The timer that rings first among those still running, else the one
        /// that rang most recently.
        func nearestTimer(at now: Date = .now) -> CookingTimer? {
            timers.filter { $0.endsAt > now }.min { $0.endsAt < $1.endsAt }
                ?? timers.max { $0.endsAt < $1.endsAt }
        }

        /// When the system should call this content stale: the moment the
        /// nearest running timer rings, so the view is drawn again as "Time's
        /// up" even though the app is asleep. `nil` when nothing is counting.
        func staleDate(at now: Date = .now) -> Date? {
            guard !isFinished else { return nil }
            return timers.map(\.endsAt).filter { $0 > now }.min()
        }

        /// A step as the lock screen can carry it: whitespace folded, cut at a
        /// word, never mid-word.
        static func shortened(_ text: String, limit: Int = 140) -> String {
            let folded = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard folded.count > limit else { return folded }
            let cut = folded.prefix(limit)
            let atWord = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut[...]
            return String(atWord).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
        }
    }
}

/// One countdown on the activity. The view counts it off `endsAt`
/// (`Text(timerInterval:)`), so nothing updates once a second.
struct CookingTimer: Codable, Hashable, Identifiable {
    var id: String
    /// Where it was started, already in the person's language ("Step 3").
    var label: String
    var endsAt: Date
    /// Seconds in all, for the ring: it starts at `endsAt - total`.
    var total: TimeInterval

    var startsAt: Date { endsAt.addingTimeInterval(-max(total, 1)) }

    func isDone(at now: Date = .now) -> Bool { endsAt <= now }
}
