import Foundation
import Testing
@testable import NestZone

/// The household's moments, as pure rules: nothing replayed, only others, once,
/// and never in a pile.
@Suite("House event log")
struct HouseEventLogTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let me = UserID("me")
    private let ada = UserID("ada")
    private let bo = UserID("bo")

    private func row(_ kind: CompanionPayload.Recent.Kind, by: UserID?, ago: TimeInterval) -> HouseEvent {
        HouseEvent(kind: kind, at: Self.now.addingTimeInterval(-ago), by: by)
    }

    private func primed(_ rows: [HouseEvent] = []) -> HouseEventLog {
        var log = HouseEventLog()
        log.take(rows, now: Self.now, me: me, blocked: [])
        return log
    }

    @Test("The first delivery is a baseline and plays nothing")
    func baseline() {
        var log = primed([row(.chore, by: ada, ago: 5)])
        #expect(log.pop(now: Self.now) == nil)
        log.take([row(.chore, by: ada, ago: 5)], now: Self.now, me: me, blocked: [])
        #expect(log.pop(now: Self.now) == nil)
    }

    @Test("Own, blocked, old and unknown rows are left out")
    func filtered() {
        var log = primed()
        log.take(
            [row(.chore, by: me, ago: 1), row(.chore, by: bo, ago: 1), row(.chore, by: ada, ago: 181), row(.other, by: ada, ago: 1)],
            now: Self.now, me: me, blocked: [bo]
        )
        #expect(log.pop(now: Self.now) == nil)
    }

    @Test("A burst is one line, and ten purchases one basket")
    func collapsed() {
        var log = primed()
        let chores = (1...3).map { row(.chore, by: ada, ago: Double($0)) }
        let shopping = (10...19).map { row(.purchase, by: ada, ago: Double($0)) }
        log.take(chores + shopping, now: Self.now, me: me, blocked: [])
        let first = log.pop(now: Self.now)
        #expect(first?.kind == .purchase)
        #expect(first?.count == 10)
        #expect(log.pop(now: Self.now.addingTimeInterval(5)) == nil)
        let second = log.pop(now: Self.now.addingTimeInterval(HouseEventLog.gap))
        #expect(second?.kind == .chore)
        #expect(second?.count == 3)
        #expect(second?.id != first?.id)
    }

    @Test("A held moment goes stale after three minutes")
    func stale() {
        var log = primed()
        log.take([row(.fix, by: ada, ago: 1)], now: Self.now, me: me, blocked: [])
        #expect(log.pop(now: Self.now.addingTimeInterval(200)) == nil)
        #expect(!log.hasPending)
    }

    @Test("A dinner is the house's, not a person's")
    func unnamed() {
        var log = primed()
        log.take([row(.dinner, by: ada, ago: 1)], now: Self.now, me: me, blocked: [])
        #expect(log.pop(now: Self.now)?.by == nil)
    }

    @Test("While you were out counts others' doings since the last look")
    func catchUp() {
        let rows = [
            row(.chore, by: ada, ago: 100), row(.purchase, by: bo, ago: 200), row(.chore, by: me, ago: 100),
            row(.care, by: ada, ago: 100), row(.chore, by: ada, ago: 5_000),
        ]
        let news = HouseEventLog.catchUp(rows, since: Self.now.addingTimeInterval(-1_000), me: me, blocked: [])
        #expect(news?.count == 2)
        #expect(news?.people == [ada, bo])
        #expect(HouseEventLog.catchUp(rows, since: Self.now, me: me, blocked: []) == nil)
    }
}
