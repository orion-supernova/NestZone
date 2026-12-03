import Foundation
import SwiftUI

/// A time written into a recipe step ("simmer for 10 minutes", "20-25 dk"),
/// found so it can be a tap that starts its timer.
struct StepTime: Equatable, Sendable {
    let seconds: Int
    let range: Range<String.Index>
}

enum StepTimes {
    /// Every time in `text`, in order. Units in the app's three languages; a
    /// bare "m" or "h" is not one (metres, and a letter). A range ("10-15
    /// minutes") is the shorter end: the first look at the pot.
    static func find(in text: String) -> [StepTime] {
        // Built per call: `Regex` is not `Sendable`, and one short step is
        // cheap. `(?!\\p{L})` keeps "min" from matching "minced".
        let pattern = #"(\d{1,3})(?:\s*[-–]\s*\d{1,3})?\s*(hours?|hrs?|minutes?|mins?|seconds?|secs?|saat\p{L}*|dakika\p{L}*|dk|saniye\p{L}*|sn|timm(?:e|ar)|minut(?:er)?|sekund(?:er)?)(?!\p{L})"#
        guard let regex = try? Regex(pattern).ignoresCase() else { return [] }
        return text.matches(of: regex).compactMap { match in
            guard let amount = match.output[1].substring.flatMap({ Int($0) }),
                  let unit = match.output[2].substring?.lowercased() else { return nil }
            let factor = if unit.hasPrefix("h") || unit.hasPrefix("saat") || unit.hasPrefix("timm") { 3600 }
                else if unit.hasPrefix("s") && !unit.hasPrefix("saat") { 1 }
                else { 60 }
            let seconds = amount * factor
            guard (1...(6 * 3600)).contains(seconds) else { return nil }
            return StepTime(seconds: seconds, range: match.range)
        }
    }

    /// The scheme a time's link carries. The step text handles it itself
    /// (`OpenURLAction`), nothing leaves the app.
    static let scheme = "nestzone-timer"

    /// The step with each time made a link, in `tint`.
    static func attributed(_ text: String, tint: Color) -> AttributedString {
        var out = AttributedString(text)
        for time in find(in: text) {
            guard let range = Range(time.range, in: out),
                  let url = URL(string: "\(scheme)://\(time.seconds)") else { continue }
            out[range].link = url
            out[range].foregroundColor = tint
            out[range].underlineStyle = .single
        }
        return out
    }

    static func seconds(from url: URL) -> Int? {
        guard url.scheme == scheme, let host = url.host(), let seconds = Int(host) else { return nil }
        return seconds
    }
}
