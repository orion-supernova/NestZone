import Foundation

extension PushTap {
    /// `nestzone://live/<shopping|movie|tonight>?home=<id>`: a tap on a Live
    /// Activity. It goes where the same news would go from the bell.
    init?(liveURL url: URL) {
        guard url.scheme == "nestzone", url.host == "live" else { return nil }
        let kind = url.lastPathComponent
        let category: ActivityCategory
        switch kind {
        case "shopping": category = .shopping
        case "movie": category = .polls
        case "tonight": category = .meals
        default: return nil
        }
        let home = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "home" }?.value
            .flatMap { $0.isEmpty ? nil : HomeID(rawValue: $0) }
        self.init(category: category, home: home)
    }
}

extension PushTap {
    /// `nestzone://control/<kind>`: a control pressed outside the app. No
    /// house is named, so it lands in the one that is open.
    init?(controlURL url: URL) {
        guard let kind = ControlLink.kind(from: url) else { return nil }
        self.init(category: .other, link: .control(kind))
    }
}
