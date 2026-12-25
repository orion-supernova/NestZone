import ComposableArchitecture
import Foundation

// The small rules of the immersive Nestie, kept apart from any screen so they
// can be tested: how tall she stands, how full each care looks, what is nearest
// in the shop, when a new stage is celebrated and what she is fed from.

/// How tall the companion stands now, in scene units from the floor to its
/// top, pot and all. Read by the camera (`NestieFraming`) and the finger. A
/// table by stage, not the crown's own measure: the camera moves once a stage,
/// never per frame.
enum NestieSubject {
    private static let plantShare: [Double] = [0.06, 0.2, 0.42, 0.66, 0.86, 1]
    private static let petShare: [Double] = [0.45, 0.5, 0.58, 0.68, 0.8, 0.9, 1]
    /// The floor to the soil.
    private static let pot = SceneSpace.floor - SceneSpace.soil

    static func height(species: Species?, isPet: Bool, stage: Int) -> Double {
        if isPet {
            let share = petShare[min(max(stage, 0), petShare.count - 1)]
            return 226 * share
        }
        let full = species.flatMap { PlantPlan.of($0)?.height } ?? 230
        let share = plantShare[min(max(stage, 0), plantShare.count - 1)]
        // A seed is all pot, so the pot itself is what fills the window.
        return pot + 24 + (full - 24) * share
    }
}

/// How full a care tile stands: how long ago that act was last done, by
/// anybody in the house. It reads what the server already keeps (`acts`), asks
/// for nothing and counts for nothing.
enum CareLevel {
    /// A tile is never empty: an empty one reads as broken.
    static let low = 0.18

    static func level(last: Date?, now: Date) -> Double {
        guard let last else { return low }
        let hours = max(now.timeIntervalSince(last), 0) / 3600
        return max(1 - hours / 24 * 0.82, low)
    }

    static func level(_ act: CareAct, companion: Companion?, now: Date) -> Double {
        level(last: companion?.acts?.filter { $0.act == act }.map(\.at).max(), now: now)
    }
}

/// The decorations nearest to being had: what the jar can pay for first, the
/// cheapest of them first, then the ones closest to affordable.
struct CosyPick: Identifiable, Equatable {
    var item: DecorItem
    var price: Price
    var id: DecorItem { item }
}

enum CosyPicks {
    static func nearest(_ offers: [CosyPick], house: CompanionHouse, limit: Int = 4) -> [CosyPick] {
        func rank(_ price: Price) -> (Int, Int) {
            switch house.checkout(price) {
            case let .pay(coins): (0, coins.leaves + coins.sparkles)
            case let .makeUp(coins, _): (1, coins.sparkles)
            case let .short(sparkles): (2, sparkles)
            }
        }
        return Array(offers.sorted { rank($0.price) < rank($1.price) }.prefix(limit))
    }
}

/// Which stage of each companion this phone has celebrated, so a new one is
/// cheered once, whenever it is first seen.
enum StageSeen {
    static func read(_ raw: String, id: String) -> Int? { table(raw)[id] }

    /// The stage to celebrate now, if there is one: a companion never seen
    /// before is only noted.
    static func toCelebrate(_ raw: String, id: String, stage: Int) -> Int? {
        guard let seen = read(raw, id: id), stage > seen else { return nil }
        return stage
    }

    static func write(_ stage: Int, id: String, into raw: String) -> String {
        var table = table(raw)
        table[id] = stage
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(table)).flatMap { String(data: $0, encoding: .utf8) } ?? raw
    }

    private static func table(_ raw: String) -> [String: Int] {
        raw.data(using: .utf8).flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
    }

    /// The five stages the growth strip shows, of the six or seven there are.
    static func strip(count: Int) -> [Int] {
        (0..<5).map { Int((Double($0) * Double(count - 1) / 4).rounded()) }
    }
}

/// What the food comes out of.
enum FeedKit: Equatable {
    case can, bag, bucket, seeds, bottle, lamp

    init(family: CareFamily, species: Species?) {
        switch family {
        case .plant: self = .can
        case .egg:
            // Birds, fish and turtles come from an egg and are kept warm; the
            // rest arrive as babies and take a bottle.
            switch species {
            case .duckling, .penguin, .owl, .turtle, .goldfish: self = .lamp
            default: self = .bottle
            }
        case .pet:
            switch species {
            case .duckling, .owl: self = .seeds
            case .penguin, .turtle, .goldfish: self = .bucket
            default: self = .bag
            }
        }
    }
}

extension SharedKey where Self == AppStorageKey<String>.Default {
    static var nestieStagesSeen: Self { Self[.appStorage("appNestieStagesSeen"), default: ""] }
}
