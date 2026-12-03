import AppIntents

/// "Done shopping" on the trip's activity. Runs in the app's process and only
/// passes the request on (`LiveActivityChannel`); not offered in Shortcuts.
struct ShoppingTripDoneIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("live_shop_intent", defaultValue: "Finish the shopping trip", table: "LiveActivities")
    static let isDiscoverable = false

    @Parameter(title: "Trip")
    var tripID: String

    init() {}

    init(tripID: String) {
        self.tripID = tripID
    }

    func perform() async throws -> some IntentResult {
        try await LiveActivityChannel.shared.deliver(.endShoppingTrip(tripID: tripID))
        return .result()
    }
}
