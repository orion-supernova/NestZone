import ActivityKit
import ComposableArchitecture
import Foundation
import OSLog

/// The cooking Live Activity: on the lock screen and in the Dynamic Island
/// while the cook screen is open (`NestZoneWidgets/CookingLiveActivity.swift`
/// draws it).
///
/// The cook screen owns the truth; this only mirrors it. Every call is safe
/// when Live Activities are off or unavailable (it does nothing), and the
/// previews and tests get a client that never touches ActivityKit.
@DependencyClient
struct CookingActivityClient: Sendable {
    /// Ends whatever cooking activity is up (one at a time) and starts this one.
    var start: @Sendable (_ attributes: CookingActivityAttributes, _ state: CookingActivityAttributes.ContentState) async -> Void
    /// A step or a timer changed. Coalesced and de-duplicated: a burst of taps
    /// is one update, and an update that changes nothing is none.
    var update: @Sendable (_ state: CookingActivityAttributes.ContentState) async -> Void
    /// The last step is done: shows "Enjoy your meal!" and dismisses a few
    /// minutes later.
    var finish: @Sendable (_ state: CookingActivityAttributes.ContentState) async -> Void
    /// The cook left without finishing: gone at once.
    var end: @Sendable () async -> Void
    /// What the activity's buttons ask for, once each.
    var commands: @Sendable () -> AsyncStream<CookingCommand> = { .never }
}

extension CookingActivityClient: DependencyKey {
    static let liveValue = CookingActivityClient(
        start: { await CookingActivityController.shared.start($0, $1) },
        update: { await CookingActivityController.shared.update($0) },
        finish: { await CookingActivityController.shared.finish($0) },
        end: { await CookingActivityController.shared.end() },
        commands: { CookingActivityChannel.shared.commands() }
    )

    /// Nothing happens, and nothing is reported: a feature test that cooks does
    /// not have to know an activity exists.
    static let testValue = CookingActivityClient(
        start: { _, _ in },
        update: { _ in },
        finish: { _ in },
        end: {},
        commands: { .never }
    )

    static let previewValue = testValue
}

extension DependencyValues {
    var cookingActivity: CookingActivityClient {
        get { self[CookingActivityClient.self] }
        set { self[CookingActivityClient.self] = newValue }
    }
}

/// The one cooking activity, kept by an actor so updates are applied in order.
actor CookingActivityController {
    static let shared = CookingActivityController()

    private typealias CookingActivity = Activity<CookingActivityAttributes>
    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "CookingActivity")

    /// The activity's id, not the activity: `Activity` is not `Sendable`, so
    /// it is looked up where it is used rather than carried across.
    private var activityID: String?
    /// What was last handed to the activity, so an update that changes nothing
    /// costs nothing.
    private var shown: CookingActivityAttributes.ContentState?
    private var pending: CookingActivityAttributes.ContentState?
    private var flush: Task<Void, Never>?

    /// Taps that come closer together than this are one update. Never per
    /// second: updates follow what the cook does, and the clocks are the
    /// system's.
    private let coalesce: Duration = .milliseconds(180)
    /// How long the finished state stays on the lock screen.
    private let finishedStays: TimeInterval = 5 * 60

    func start(_ attributes: CookingActivityAttributes, _ state: CookingActivityAttributes.ContentState) async {
        await end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activityID = try CookingActivity.request(
                attributes: attributes,
                content: content(state),
                pushType: nil
            ).id
            shown = state
        } catch {
            // Too many activities, or the person turned them off between the
            // check and now. Cooking goes on without it.
            Self.log.error("start refused: \(error.localizedDescription, privacy: .public)")
        }
    }

    func update(_ state: CookingActivityAttributes.ContentState) {
        guard activityID != nil else { return }
        // The latest state always replaces what waits, so a quick Next then
        // Back lands on what is shown and sends nothing.
        if state == shown {
            pending = nil
            return
        }
        pending = state
        if flush == nil { scheduleFlush() }
    }

    private func scheduleFlush() {
        flush = Task { [coalesce] in
            try? await Task.sleep(for: coalesce)
            if !Task.isCancelled { await self.applyPending() }
            await self.flushEnded()
        }
    }

    /// Whatever came in while an apply was under way gets its own turn.
    private func flushEnded() {
        flush = nil
        if pending != nil { scheduleFlush() }
    }

    /// Drops what waits and lets an apply already under way finish, so the
    /// final state of `finish` and `end` cannot be overwritten by it.
    private func settle() async {
        pending = nil
        let inFlight = flush
        inFlight?.cancel()
        await inFlight?.value
    }

    func finish(_ state: CookingActivityAttributes.ContentState) async {
        await settle()
        guard let id = activityID else { return }
        activityID = nil
        shown = nil
        await Self.end(
            id: id,
            with: ActivityContent(state: state, staleDate: nil),
            policy: .after(.now.addingTimeInterval(finishedStays))
        )
        CookingActivityChannel.shared.noteApplied()
    }

    func end() async {
        await settle()
        activityID = nil
        shown = nil
        for stale in CookingActivity.activities {
            await Self.end(id: stale.id, with: nil, policy: .immediate)
        }
        CookingActivityChannel.shared.noteApplied()
    }

    private func applyPending() async {
        guard let id = activityID, let state = pending else { return }
        pending = nil
        guard state != shown else { return }
        shown = state
        await Self.update(id: id, with: content(state))
        CookingActivityChannel.shared.noteApplied()
    }

    private nonisolated static func update(
        id: String,
        with content: ActivityContent<CookingActivityAttributes.ContentState>
    ) async {
        await CookingActivity.activities.first { $0.id == id }?.update(content)
    }

    private nonisolated static func end(
        id: String,
        with content: ActivityContent<CookingActivityAttributes.ContentState>?,
        policy: ActivityUIDismissalPolicy
    ) async {
        await CookingActivity.activities.first { $0.id == id }?.end(content, dismissalPolicy: policy)
    }

    /// The content with its stale date: the moment the nearest timer rings, so
    /// the activity is drawn again as "Time's up" while the app sleeps.
    private func content(_ state: CookingActivityAttributes.ContentState) -> ActivityContent<CookingActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.staleDate())
    }
}
