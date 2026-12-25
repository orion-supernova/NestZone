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

    @Test("Big is over half the screen, urgent or not, and large text gets words first")
    func sizes() {
        #expect(NestieSize.big.height(container: 844, urgent: false, accessibility: false) == 464)
        #expect(NestieSize.big.height(container: 667, urgent: false, accessibility: false) == 367)
        #expect(NestieSize.big.height(container: 844, urgent: true, accessibility: false) == 464)
        #expect(NestieSize.small.height(container: 844, urgent: false, accessibility: false) == 287)
        #expect(NestieSize.big.height(container: 844, urgent: false, accessibility: true) == 253)
        #expect(NestieSize.off.height(container: 844, urgent: false, accessibility: false) == nil)
        var sizes = NestieSizes()
        sizes[HomeID("a")] = .small
        #expect(NestieSizes(rawValue: sizes.rawValue)?[HomeID("a")] == .small)
        #expect(sizes[HomeID("b")] == .big)
    }

    @Test("The camera closes in on a seedling and fills most of the window with a grown one")
    func framing() {
        func shown(stage: Int) -> (scale: Double, share: Double) {
            let subject = NestieSubject.height(species: .magnolia, isPet: false, stage: stage)
            let framing = NestieFraming(
                size: CGSize(width: 402, height: 464), barFoot: 103, isPet: false,
                showsChip: false, accessibility: false, subject: subject
            )
            let scale = Double(464 - framing.headroom - framing.footroom) / SceneSpace.height
            return (scale, subject * scale / 464)
        }
        #expect(shown(stage: 0).scale > shown(stage: 5).scale)
        #expect(shown(stage: 0).scale <= 402.0 / 250 + 0.001)
        #expect(shown(stage: 5).share > 0.55)
    }

    @Test("A tile is full right after its care and runs down over a day, never to nothing")
    func careLevel() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(CareLevel.level(last: now, now: now) == 1)
        #expect(CareLevel.level(last: now.addingTimeInterval(-12 * 3600), now: now) < 0.7)
        #expect(CareLevel.level(last: now.addingTimeInterval(-9 * 86_400), now: now) == CareLevel.low)
        #expect(CareLevel.level(last: nil, now: now) == CareLevel.low)
    }

    @Test("A stage is celebrated once, and a companion never seen is only noted")
    func stageSeen() {
        #expect(StageSeen.toCelebrate("", id: "a", stage: 3) == nil)
        let noted = StageSeen.write(2, id: "a", into: "")
        #expect(StageSeen.toCelebrate(noted, id: "a", stage: 3) == 3)
        #expect(StageSeen.toCelebrate(StageSeen.write(3, id: "a", into: noted), id: "a", stage: 3) == nil)
        #expect(StageSeen.strip(count: 6) == [0, 1, 3, 4, 5])
        #expect(StageSeen.strip(count: 7) == [0, 2, 3, 5, 6])
    }

    @Test("The shop's nearest four: what the jar pays for first, cheapest first")
    func cosy() {
        var house = CompanionHouse()
        house.leaves = 100
        let offers = [
            CosyPick(item: .balcony, price: .leaves(300)), CosyPick(item: .scarf, price: .leaves(100)),
            CosyPick(item: .goldPot, price: .sparkles(240)), CosyPick(item: .bow, price: .leaves(60)),
            CosyPick(item: .terracotta, price: .leaves(80)),
        ]
        #expect(CosyPicks.nearest(offers, house: house).map(\.item) == [.bow, .terracotta, .scarf, .balcony])
    }

    @Test("Food comes out of the right thing")
    func feedKit() {
        #expect(FeedKit(family: .plant, species: .magnolia) == .can)
        #expect(FeedKit(family: .pet, species: .kitten) == .bag)
        #expect(FeedKit(family: .egg, species: .kitten) == .bottle)
        #expect(FeedKit(family: .egg, species: .duckling) == .lamp)
        #expect(FeedKit(family: .pet, species: .penguin) == .bucket)
    }

    @Test("A finger finds what is under it, front to back")
    func playHit() {
        var layout = SceneLayout()
        layout.right = DecorItem.wateringCan.rawValue
        let frame = SceneFrame(time: 0, day: 1, hour: 12, mood: 1, progress: 1, reduceMotion: false, layout: layout, southern: false)
        let can = CGPoint(x: 180 + SceneSpace.floorOffset, y: SceneSpace.floor - 10)
        #expect(ScenePlay.hit(can, frame: frame, width: 360, subject: 200) == .thing(.floor(.wateringCan), x: 180 + SceneSpace.floorOffset, y: SceneSpace.floor))
        #expect(ScenePlay.hit(CGPoint(x: 180, y: 260), frame: frame, width: 360, subject: 200) == .nestie)
        let (x, y) = ScenePainter.sunSpot(width: 360, frame: frame)
        #expect(ScenePlay.hit(CGPoint(x: x, y: y), frame: frame, width: 360, subject: 100) == .thing(.sun, x: x, y: y))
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
