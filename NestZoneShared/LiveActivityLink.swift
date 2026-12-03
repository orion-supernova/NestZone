import Foundation

/// Where a tap on a server-driven activity goes: `nestzone://live/<kind>?home=<id>`,
/// routed by the app's root like any other link (`PushTap(liveURL:)`). A
/// `widgetURL` is all the lock screen offers for the card as a whole.
enum LiveActivityLink {
    enum Kind: String {
        case shopping, movie, tonight
    }

    static func url(_ kind: Kind, homeID: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "nestzone"
        parts.host = "live"
        parts.path = "/" + kind.rawValue
        parts.queryItems = [URLQueryItem(name: "home", value: homeID)]
        return parts.url
    }
}
