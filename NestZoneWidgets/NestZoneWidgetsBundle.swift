import SwiftUI
import WidgetKit

/// NestZone's widgets. Phase 1 is the cooking Live Activity alone; the
/// home-screen widgets join this bundle later and share the App Group.
@main
struct NestZoneWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CookingLiveActivity()
    }
}
