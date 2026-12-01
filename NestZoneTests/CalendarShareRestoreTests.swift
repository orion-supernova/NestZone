import ComposableArchitecture
import Foundation
import Testing
@testable import NestZone

/// A sign-out clears the phone's sharing choices while the server keeps the
/// share; the next launch must take it up again, or it goes stale unseen.
@MainActor
@Suite("Calendar share restore", .serialized)
struct CalendarShareRestoreTests {
    private static let home = HomeID("restore-home")
    private nonisolated static let mine = DeviceCalendar(
        id: "cal-1", title: "Work", colorHex: "#FF0000", accountTitle: "Google", account: .calDAV
    )

    private static func row(keys: [String]) -> CalendarShareRow {
        CalendarShareRow(
            calendars: keys.map { SharedCalendarEntry(key: $0, name: "Work", level: .details) },
            windowDays: 56,
            allowCopy: true
        )
    }

    private func store(serverKeys: [String]) -> TestStoreOf<CalendarShareFeature> {
        @Shared(.calendarShareChoicesRaw) var choices
        $choices.withLock { $0 = "" }
        let row = Self.row(keys: serverKeys)
        let store = TestStore(
            initialState: CalendarShareFeature.State(homeID: Self.home, userID: nil)
        ) {
            CalendarShareFeature()
        } withDependencies: {
            $0.deviceCalendar.access = { .granted }
            $0.deviceCalendar.shareableCalendars = { [Self.mine] }
            $0.deviceCalendar.changes = { .finished }
            $0.calendarShare.mine = { _ in
                AsyncThrowingStream { $0.yield(row); $0.finish() }
            }
            $0.date.now = Date(timeIntervalSince1970: 1_000_000)
            $0.continuousClock = ImmediateClock()
        }
        store.exhaustivity = .off
        return store
    }

    @Test("A phone with no record takes up its own share again")
    func restores() async {
        let store = store(serverKeys: [Self.mine.key])
        await store.send(.task)
        await store.receive(\.restored)
        let house = store.state.choices.house(Self.home)
        #expect(house.isOn)
        #expect(house.level(of: Self.mine.key) == .details)
        #expect(house.allowCopy == true)
        await store.finish()
        await store.skipReceivedActions()
    }

    @Test("An Off that never reached the server outlives the sign-out")
    func pendingOffSurvives() {
        var choices = CalendarShareChoices()
        choices.update(Self.home) {
            $0.isOn = false
            $0.stopAll = true
        }
        choices.update(HomeID("sharing")) {
            $0.isOn = true
            $0.levels = [Self.mine.key: .busy]
        }
        let kept = CalendarShareChoices.decode(choices.keptAtSignOut)
        // The owed stop stays, so the next sign-in does not restore the share.
        #expect(kept.houses[Self.home.rawValue]?.stopAll == true)
        #expect(kept.house(Self.home).isOn == false)
        // A house with nothing owed is forgotten, and may be taken up again.
        #expect(kept.houses["sharing"] == nil)
        #expect(CalendarShareChoices().keptAtSignOut == "")
    }

    @Test("A share from calendars this phone doesn't have is left alone")
    func anotherPhones() async {
        let store = store(serverKeys: [Self.mine.key, "somewhere-else"])
        await store.send(.task)
        await store.finish()
        await store.skipReceivedActions()
        #expect(!store.state.choices.house(Self.home).isOn)
    }
}
