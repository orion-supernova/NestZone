import SwiftUI
import WidgetKit

/// NestZone's widgets: four controls, and the Live Activities (cooking, and the three the server
/// keeps up to date: shopping trip, movie night, Tonight). The home-screen
/// widgets join this bundle later and share the App Group.
@main
struct NestZoneWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CookingLiveActivity()
        ShoppingTripLiveActivity()
        MovieNightLiveActivity()
        TonightLiveActivity()
        AddAnythingControl()
        AddToShoppingControl()
        GoingShoppingControl()
        TonightsDinnerControl()
    }
}
