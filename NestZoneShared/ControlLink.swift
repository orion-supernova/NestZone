import Foundation

/// Where a control (Control Center, the Lock Screen, the Action button) sends
/// the app: `nestzone://control/<kind>`. The root routes it like a push tap,
/// so a cold launch waits for the session the same way.
public enum ControlLink {
    public enum Kind: String, CaseIterable, Sendable {
        case add, shoppingAdd, shoppingTrip, dinner
    }

    public static func url(_ kind: Kind) -> URL? {
        var parts = URLComponents()
        parts.scheme = "nestzone"
        parts.host = "control"
        parts.path = "/" + kind.rawValue
        return parts.url
    }

    public static func kind(from url: URL) -> Kind? {
        guard url.scheme == "nestzone", url.host == "control" else { return nil }
        return Kind(rawValue: url.lastPathComponent)
    }
}
