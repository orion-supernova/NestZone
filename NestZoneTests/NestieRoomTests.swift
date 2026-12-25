import ComposableArchitecture
import Foundation
import Testing
@testable import NestZone

/// The immersive Nestie: care by act, names, the room, the window's size and
/// what the new server fields decode to.
@MainActor
@Suite("Nestie's room")
struct NestieRoomTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func store(client: CompanionClient) -> TestStoreOf<CompanionFeature> {
        var companion = Companion(species: .magnolia, seed: "h-0", startedAt: Self.now.addingTimeInterval(-86_400))
        companion.id = "a"
        var house = CompanionHouse()
        house.current = companion
        var state = CompanionFeature.State(homeID: HomeID("h-\(UUID().uuidString)"), now: Self.now, region: "TR")
        state.served = house
        state.isLoaded = true
        state.hasRead = true
        state.placeTold = true
        state.importTried = true
        state.refresh()
        let store = TestStore(initialState: state) {
            CompanionFeature()
        } withDependencies: {
            $0.companion = client
            $0.date = .constant(Self.now)
            $0.continuousClock = TestClock()
            $0.uuid = .incrementing
        }
        store.exhaustivity = .off
        return store
    }

    @Test("Each act is its own write, sent with its name, and rolls back alone")
    func acts() async {
        let sent = LockIsolated<[CareAct]>([])
        var client = CompanionClient()
        client.care = { _, act in
            sent.withValue { $0.append(act) }
            if act == .cuddle { throw AppError.offline }
            return true
        }
        let store = store(client: client)
        await store.send(.care(.cuddle))
        await store.receive(\.careAnswered)
        #expect(!store.state.caredToday)
        await store.send(.care(.delight))
        await store.receive(\.careAnswered)
        #expect(store.state.caredToday)
        #expect(store.state.writes.care.isEmpty)
        #expect(sent.value == [.cuddle, .delight])
    }

    @Test("A name shows at once and is taken back when the write fails")
    func renameRollsBack() async {
        var client = CompanionClient()
        client.rename = { _, _, _ in throw AppError.offline }
        let store = store(client: client)
        await store.send(.renameSubmitted("  Fıstık  ", companionID: "a"))
        #expect(store.state.name == "Fıstık")
        await store.receive(\.renameAnswered)
        #expect(store.state.name == nil)
    }

    @Test("A name for one that is no longer growing goes nowhere")
    func renameWrongOne() async {
        let store = store(client: CompanionClient())
        await store.send(.renameSubmitted("Fıstık", companionID: "gone"))
        #expect(store.state.writes.rename == nil)
    }

    @Test("The room covers the card and closes for navigation")
    func room() async {
        let store = store(client: CompanionClient())
        await store.send(.roomOpened)
        #expect(store.state.isCovering)
        await store.send(.roomClosed)
        #expect(!store.state.isRoomOpen)
    }

    @Test("A hold: too short sends nothing, the sweet spot is just right")
    func pour() {
        #expect(PourOutcome(held: 0.2) == nil)
        #expect(PourOutcome(held: 0.8) == .little)
        #expect(PourOutcome(held: 1.5) == .justRight)
        #expect(PourOutcome(held: 4) == .soggy)
    }

    @Test("The window steps back for something urgent and for large text")
    func sizes() {
        #expect(NestieSize.big.height(container: 844, urgent: false, accessibility: false) == 397)
        #expect(NestieSize.big.height(container: 667, urgent: false, accessibility: false) == 267)
        #expect(NestieSize.big.height(container: 844, urgent: true, accessibility: false) == 321)
        #expect(NestieSize.big.height(container: 844, urgent: false, accessibility: true) == 253)
        #expect(NestieSize.off.height(container: 844, urgent: false, accessibility: false) == nil)
        var sizes = NestieSizes()
        sizes[HomeID("a")] = .small
        #expect(NestieSizes(rawValue: sizes.rawValue)?[HomeID("a")] == .small)
        #expect(sizes[HomeID("b")] == .big)
    }

    @Test("A server from before the acts, names and visits still decodes")
    func oldServer() throws {
        let json = #"{"current":{"id":"a","species":"magnolia","seed":"s","startedAt":1800000000000},"recent":[{"kind":"care","at":1800000000000}]}"#
        let payload = try JSONDecoder().decode(CompanionPayload.self, from: Data(json.utf8))
        #expect(payload.current?.acts.isEmpty == true)
        #expect(payload.current?.name == nil)
        #expect(payload.visits.isEmpty)
    }

    @Test("Acts, the name and visits decode, and an unknown act is dropped")
    func newServer() throws {
        let json = #"{"current":{"id":"a","species":"magnolia","seed":"s","startedAt":1800000000000,"name":"Pip","acts":[{"act":"delight","at":1800000000000,"userId":"u"},{"act":"juggle","at":1}]},"visits":[{"id":"robin","from":1800000000000,"until":1800000100000,"seed":4294967295}]}"#
        let payload = try JSONDecoder().decode(CompanionPayload.self, from: Data(json.utf8))
        #expect(payload.current?.name == "Pip")
        #expect(payload.current?.acts.map(\.act) == [.delight])
        #expect(CompanionServed(payload).visits.first?.seed == UInt32.max)
    }
}
