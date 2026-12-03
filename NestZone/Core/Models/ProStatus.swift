import ComposableArchitecture
import Foundation

/// Whether the open house has NestZone Plus, as the server last said.
///
/// Held in memory and shared, because every gate in the app reads it and none
/// of them may reach into another feature for it. Written by one reducer
/// (`ProStatusFeature`) and read by the rest; the server stays the only judge,
/// this is what the screens draw from.
public struct ProStatus: Equatable, Sendable {
    /// The server has answered at least once for this house.
    public var isLoaded = false
    /// Whether Plus is on *now*: the server's answer, and not past its end.
    /// True until the server has answered, so a gate never flashes shut on a
    /// house that has Plus while the first answer is on its way.
    public var isPro = true
    /// Whether the server refuses Plus writes yet (`PRO_ENFORCE`).
    public var enforced = false
    public var carrier: Carrier?
    /// Everyone whose Plus covers the house, the person looking first when
    /// they are one (so `mine` says whether the first is them). An older
    /// server names only `carrier`, which then stands alone here.
    public var carriers: [Carrier] = []
    public var expiresAt: Date?
    public var willRenew: Bool?
    /// The person looking is the one paying.
    public var mine = false
    /// Which homes this person's own Plus covers and how many it may. Only
    /// the person who pays hears it, and an older server says nothing.
    public var coverage: Coverage?

    public static let unknown = ProStatus()

    /// Whether this person may make a second home without asking for Plus:
    /// only the person who pays for Plus themselves (a house that is covered
    /// by somebody else's does not carry over to a home of their own). True
    /// until the server has answered, so nothing locks mid-load.
    public var allowsAnotherHome: Bool { !isLoaded || (isPro && mine) }

    /// Whoever's subscription covers the house.
    public struct Carrier: Equatable, Sendable {
        public var id: UserID
        public var name: String?
    }

    public struct Coverage: Equatable, Sendable {
        public var limit: Int
        public var homeIDs: [HomeID]
    }

    public init() {}

    /// Reads the server's answer. `now` is compared against the end date as
    /// well, because the live query can lag the clock by hours.
    public init(_ payload: ProStatusPayload, now: Date) {
        isLoaded = true
        enforced = payload.enforced
        carrier = payload.carriedBy.map { Carrier(id: $0.id, name: $0.name) }
        carriers = payload.carriers?.map { Carrier(id: $0.id, name: $0.name) }
            ?? carrier.map { [$0] }
            ?? []
        expiresAt = payload.expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) }
        willRenew = payload.willRenew
        mine = payload.mine
        coverage = payload.coverage.map { Coverage(limit: $0.limit, homeIDs: $0.homeIds) }
        isPro = payload.pro && (expiresAt.map { $0 > now } ?? true)
    }
}

/// `pro:status`, as it arrives. Nulls rather than missing keys.
public struct ProStatusPayload: Codable, Equatable, Sendable {
    public var pro: Bool
    public var enforced: Bool
    public var carriedBy: Carrier?
    public var expiresAt: Double?
    public var willRenew: Bool?
    public var mine: Bool
    /// Absent from older servers and from callers who do not carry Plus
    /// themselves; read leniently, so a shape this build does not know is
    /// "no coverage" and never a failed status.
    public var coverage: Coverage?
    /// Everyone whose Plus covers the house. Absent from older servers.
    public var carriers: [Carrier]?

    public struct Coverage: Codable, Equatable, Sendable {
        public var limit: Int
        public var homeIds: [HomeID]

        public init(limit: Int, homeIds: [HomeID]) {
            self.limit = limit
            self.homeIds = homeIds
        }
    }

    public struct Carrier: Codable, Equatable, Sendable {
        public var id: UserID
        public var name: String?

        public init(id: UserID, name: String? = nil) {
            self.id = id
            self.name = name
        }
    }

    public init(
        pro: Bool,
        enforced: Bool = false,
        carriedBy: Carrier? = nil,
        expiresAt: Double? = nil,
        willRenew: Bool? = nil,
        mine: Bool = false,
        coverage: Coverage? = nil,
        carriers: [Carrier]? = nil
    ) {
        self.pro = pro
        self.enforced = enforced
        self.carriedBy = carriedBy
        self.expiresAt = expiresAt
        self.willRenew = willRenew
        self.mine = mine
        self.coverage = coverage
        self.carriers = carriers
    }

    private enum CodingKeys: String, CodingKey {
        case pro, enforced, carriedBy, expiresAt, willRenew, mine, coverage, carriers
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pro = try c.decode(Bool.self, forKey: .pro)
        enforced = try c.decode(Bool.self, forKey: .enforced)
        carriedBy = try c.decodeIfPresent(Carrier.self, forKey: .carriedBy)
        expiresAt = try c.decodeIfPresent(Double.self, forKey: .expiresAt)
        willRenew = try c.decodeIfPresent(Bool.self, forKey: .willRenew)
        mine = try c.decode(Bool.self, forKey: .mine)
        coverage = (try? c.decodeIfPresent(Coverage.self, forKey: .coverage)) ?? nil
        carriers = (try? c.decodeIfPresent([Carrier].self, forKey: .carriers)) ?? nil
    }
}

extension ProStatus {
    /// Whether this person's own Plus is what covers the house, and nobody
    /// else's: "Yours" rather than a list.
    var isOnlyMine: Bool { mine && carriers.count <= 1 }

    /// The people whose Plus covers the house, as one localized list: "you and
    /// Ayşe". The person looking is "you" and comes first, as the server
    /// orders them. Nil when nobody is named.
    var carrierList: String? {
        guard !carriers.isEmpty else { return nil }
        let names = carriers.enumerated().map { index, carrier in
            if mine, index == 0 { return String(localized: L10n.plusCarrierYou) }
            if let name = carrier.name, !name.isEmpty { return name }
            return User.displayName(name: nil, email: nil)
        }
        return names.formatted(.list(type: .and).locale(L10n.locale))
    }

    /// The others whose Plus covers the house too, when the person looking is
    /// one of the carriers and not the only one: "Ayşe", "Murat and Ayşe".
    /// Its own string, because "you" does not sit in a list the same way in
    /// every language ("Sen de Ayşe de sağ olun", not "sen ve Ayşe sağ olsun").
    var otherCarrierList: String? {
        guard mine, carriers.count > 1 else { return nil }
        let names = carriers.dropFirst().map { carrier in
            if let name = carrier.name, !name.isEmpty { return name }
            return User.displayName(name: nil, email: nil)
        }
        return names.formatted(.list(type: .and).locale(L10n.locale))
    }

    /// "Plus from Murat and Ayşe", "Plus from you and Ayşe", or "Your Plus
    /// covers this house." when it is only the person's own. Nil when the
    /// house is not Plus or nobody is named.
    var carriedByLine: LocalizedStringResource? {
        guard isPro else { return nil }
        if isOnlyMine { return L10n.paywallCarriedByYou }
        if let others = otherCarrierList { return L10n.paywallPlusFromYouAnd(others) }
        guard let list = carrierList else { return nil }
        return L10n.paywallPlusFrom(list)
    }

    /// "Your Plus covers 2 of 2 homes: Bizim Ev, Yazlık", for the person
    /// who carries Plus themselves, whoever's covers the house they are in.
    /// Homes the app cannot name are left out of the names but still counted.
    func coverageLine(homeNames: [HomeID: String]) -> LocalizedStringResource? {
        guard let coverage else { return nil }
        let names = coverage.homeIDs.compactMap { homeNames[$0] }.filter { !$0.isEmpty }
        let count = coverage.homeIDs.count
        guard !names.isEmpty else { return L10n.plusCoverageCount(count, coverage.limit) }
        return L10n.plusCoverage(count, coverage.limit, names.formatted(.list(type: .and).locale(L10n.locale)))
    }
}

/// `pro:refresh`'s answer.
public struct ProRefreshResult: Codable, Equatable, Sendable {
    /// This person's own entitlement is on.
    public var active: Bool
    public var expiresAt: Double?
    /// Whether the house asked about is Plus now. A person can be `active`
    /// and still not cover it (their Plus is full), so a purchase is settled
    /// by this and not by `active`. Absent from an older server, and when no
    /// house was asked about; read as "same as `active`".
    public var homePro: Bool?

    public init(active: Bool, expiresAt: Double? = nil, homePro: Bool? = nil) {
        self.active = active
        self.expiresAt = expiresAt
        self.homePro = homePro
    }

    /// What this answer means for the house the question was about.
    public var outcome: Outcome {
        guard active else { return .inactive }
        return homePro == false ? .activeButUncovered : .covered
    }

    public enum Outcome: Equatable, Sendable {
        /// Nothing paid for on this Apple ID, as far as the server can see.
        case inactive
        /// The person has Plus, and the house now has it.
        case covered
        /// The person has Plus, and it does not reach this house.
        case activeButUncovered
    }
}

/// `pro:coverage`: what the "Move Plus here" picker needs.
public struct ProCoverage: Codable, Equatable, Sendable {
    public var hasPlus: Bool
    public var limit: Int
    /// The person's Plus already covers the house asked from.
    public var here: Bool
    /// The homes their Plus covers now.
    public var homes: [Home]
    public var movesLeft: Int
    public var moveLimit: Int
    /// Milliseconds; when a move is allowed again, nil when one is allowed now.
    public var nextMoveAt: Double?

    public struct Home: Codable, Equatable, Sendable, Identifiable {
        public var id: HomeID
        public var name: String?
        /// Another member whose Plus keeps this house Plus if this person's
        /// comes off it.
        public var alsoCarriedBy: ProStatusPayload.Carrier?

        public init(id: HomeID, name: String? = nil, alsoCarriedBy: ProStatusPayload.Carrier? = nil) {
            self.id = id
            self.name = name
            self.alsoCarriedBy = alsoCarriedBy
        }
    }

    public init(
        hasPlus: Bool, limit: Int, here: Bool, homes: [Home],
        movesLeft: Int, moveLimit: Int, nextMoveAt: Double? = nil
    ) {
        self.hasPlus = hasPlus
        self.limit = limit
        self.here = here
        self.homes = homes
        self.movesLeft = movesLeft
        self.moveLimit = moveLimit
        self.nextMoveAt = nextMoveAt
    }
}

/// `pro:moveCoverage`'s answer.
public struct ProMoveResult: Codable, Equatable, Sendable {
    public var result: Outcome
    public var homeIds: [HomeID]
    public var nextMoveAt: Double?

    public enum Outcome: String, Codable, Equatable, Sendable {
        case added, moved, already, notPro, chooseOne, limit
        /// A word this build does not know: treated as "try again".
        case unknown

        public init(from decoder: any Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Outcome(rawValue: raw) ?? .unknown
        }
    }

    public init(result: Outcome, homeIds: [HomeID] = [], nextMoveAt: Double? = nil) {
        self.result = result
        self.homeIds = homeIds
        self.nextMoveAt = nextMoveAt
    }
}

extension SharedKey where Self == InMemoryKey<ProStatus>.Default {
    /// The open house's Plus standing. Reset on sign-out.
    public static var pro: Self {
        Self[.inMemory("proStatus"), default: .unknown]
    }
}

/// The refusal the server throws for a Plus write: `ConvexError` data
/// `{ code: "PRO_REQUIRED", feature }`, which convex-swift hands over as a JSON
/// string.
public enum ProRefusal {
    /// `nil` when this is not a Plus refusal; `.some(nil)` when it is one for a
    /// feature this build has no name for.
    public static func feature(inConvexErrorData data: String) -> ProFeature?? {
        guard var object = parse(data) else { return nil }
        // A string that is itself JSON, once more.
        if let inner = object as? String, let again = parse(inner) { object = again }
        guard let dictionary = object as? [String: Any],
              dictionary["code"] as? String == "PRO_REQUIRED" else { return nil }
        return .some(ProFeature(serverName: dictionary["feature"] as? String))
    }

    private static func parse(_ text: String) -> Any? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }
}
