//
//  NestZoneApp.swift
//  NestZone
//

import ComposableArchitecture
import SwiftUI

/// The app target is a shell. Everything real lives in `Packages/NestZoneKit`,
/// which builds and previews without the app around it.
@main
struct NestZoneApp: App {
    /// One store for the process. `Store` is reference-typed, so this is a
    /// stable root rather than something SwiftUI may recreate.
    @MainActor
    private static let store = Store(initialState: AppFeature.State()) {
        #if DEBUG
        AppFeature()._printChanges(.actionLabels)
        #else
        AppFeature()
        #endif
    }

    /// The APNs device token arrives through a `UIApplicationDelegate` callback
    /// and nowhere else, so the app keeps a delegate purely to forward it.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        LaunchWarmup.start()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // The Settings door to the glass bench is behind sign-in and a
            // home, which is no use on a fresh simulator. This one is not:
            //   xcrun simctl launch booted com.walhallaa.NestZone -glassLab
            if ProcessInfo.processInfo.arguments.contains("-glassLab") {
                GlassListLab()
            } else if ProcessInfo.processInfo.arguments.contains("-readabilityLab") {
                // Today-shaped components in every theme, no sign-in
                // (Design/ReadabilityLab.swift).
                if ProcessInfo.processInfo.arguments.contains("-readabilityLegacy") {
                    LegacyReadabilityLab()
                } else {
                    ReadabilityLab()
                }
            } else if let page = UserDefaults.standard.string(forKey: "artSheet") {
                // A contact sheet of the companion's art (Features/Companion/ArtSheet.swift).
                ArtSheet(page: page)
            } else if let step = UserDefaults.standard.string(forKey: "onboardingGallery") {
                // A first-run step with no session (App/OnboardingGallery.swift).
                OnboardingGallery(step: step)
            } else if ProcessInfo.processInfo.arguments.contains("-nestieBench") {
                // Nestie against a stand-in server, signed out
                // (Features/Companion/NestieBench.swift).
                NestieBench()
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    private var root: some View {
        AppView(store: Self.store)
            // An invite: the universal link (the system hands it over as web
            // browsing, or as a URL when it opens us cold) or `nestzone://join`.
            .onOpenURL { Self.store.send(.inviteLinkOpened($0)) }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL { Self.store.send(.inviteLinkOpened(url)) }
            }
            // The window exists by the time its content appears, which is the
            // earliest the recogniser has anything to attach to.
            .onAppear {
                KeyboardDismisser.shared.install()
                #if DEBUG || MEASURE
                FrameMeter.shared.startIfAsked()
                #endif
            }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Needed for a notification to show while the app is foregrounded —
        // without a delegate iOS suppresses it, which is wrong for a timer.
        UNUserNotificationCenter.current().delegate = self
        // Before launch ends, or iOS refuses the handler.
        CalendarBackgroundSync.register()
        // A cook cannot be under way at launch: an activity from a run that
        // was killed mid-cook would only show buttons that do nothing.
        Task { await CookingActivityController.shared.end() }
        return true
    }

    /// Asks iOS for a calendar refresh while the app is away.
    func applicationDidEnterBackground(_ application: UIApplication) {
        CalendarBackgroundSync.schedule()
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushTokenBroker.shared.received(deviceToken: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: any Error
    ) {
        // Expected on a simulator without a paired push environment; the app is
        // fully usable without remote notifications.
        PushTokenBroker.shared.failed(error)
    }

    /// Show household activity even while the app is open — the point is that
    /// someone else changed something you are looking at.
    ///
    /// `nonisolated` with the completion-handler form: neither `UNNotification`
    /// nor `UNUserNotificationCenter` is `Sendable`, so the async variant cannot
    /// hop them onto the main actor.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    /// A tap on a notification opens what it is about. The payload is read here
    /// and handed over as a plain value; `AppFeature` decides where it goes,
    /// once there is a screen to go to (a tap can be what launched the app).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let tap = PushTap(userInfo: response.notification.request.content.userInfo) {
            PushTapBroker.shared.received(tap)
        }
        completionHandler()
    }
}
