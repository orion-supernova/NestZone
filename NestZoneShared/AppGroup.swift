import Foundation

/// The container the app and its widgets share. Phase 1 (the cooking Live
/// Activity) needs none of it: an activity is handed its data directly. It is
/// declared on both targets now so the home-screen widgets can read the
/// house's state without another change to signing.
enum AppGroup {
    static let identifier = "group.com.walhallaa.NestZone"
}
