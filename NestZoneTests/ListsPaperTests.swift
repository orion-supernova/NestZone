import ComposableArchitecture
import Foundation
import Testing
@testable import NestZone

/// The sheets the chore list is cut into, and "I'll handle it" on a problem.
@MainActor
@Suite("Paper lists")
struct ListsPaperTests {

    @Test("To do is cut into late, today and later, with no date last")
    func sheets() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        // Noon, so a few hours either way stays inside the day.
        let now = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(43_200)
        func at(_ hours: Double) -> Timestamp {
            Timestamp(milliseconds: now.addingTimeInterval(hours * 3_600).timeIntervalSince1970 * 1_000)
        }
        var state = TasksFeature.State(homeID: "h1")
        state.tasks = [
            HouseTask(id: "none", title: "Someday"),
            HouseTask(id: "late", title: "Yesterday", dueDate: at(-24)),
            HouseTask(id: "today", title: "This morning", dueDate: at(-3)),
            HouseTask(id: "tomorrow", title: "Tomorrow", dueDate: at(24)),
        ]

        let sheets = state.sheets(now: now, calendar: calendar)
        #expect(sheets.map(\.kind) == [.late, .today, .later])
        #expect(sheets.map { $0.tasks.map(\.id.rawValue) } == [["late"], ["today"], ["tomorrow", "none"]])

        // A row still leaving keeps its slot, only while the chore is done.
        let before = HouseTask(id: "today", title: "This morning", dueDate: at(-3))
        state.tasks[id: "today"]?.isCompleted = true
        #expect(state.sheets(now: now, calendar: calendar).map(\.kind) == [.late, .later])
        #expect(state.sheets(holding: ["today": before], now: now, calendar: calendar).map(\.kind) == [.late, .today, .later])

        state.searchText = "o"
        #expect(state.sheets(now: now, calendar: calendar).map(\.kind) == [.found])
    }

    @Test("Taking a problem on shows at once, and is given back when refused")
    func claim() async {
        let issue = HouseIssue(id: "i1", title: "Tap drips")
        var initial = IssuesFeature.State(homeID: "h1", currentUserID: "me")
        initial.issues = [issue]

        let store = TestStore(initialState: initial) {
            IssuesFeature()
        } withDependencies: {
            $0.issues.assign = { _, _ in throw AppError.offline }
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.claimTapped("i1")) {
            $0.issues[id: "i1"]?.assignedTo = "me"
        }
        await store.receive(\.claimFailed) {
            $0.issues[id: "i1"]?.assignedTo = nil
        }
    }
}
