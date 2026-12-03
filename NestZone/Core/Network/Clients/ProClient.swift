import ComposableArchitecture
import ConvexMobile
import Foundation

/// Whether the open house has NestZone Plus, and the nudge that makes the
/// server look again.
///
/// The phone never says "I'm Plus": after a purchase, a restore, and once per
/// launch it asks the server to check with RevenueCat (`pro:refresh`), and
/// everything on screen follows the live `pro:status`.
@DependencyClient
public struct ProClient: Sendable {
    /// Live. A purchase on one phone reaches every phone in the house.
    public var status: @Sendable (HomeID) -> AsyncThrowingStream<ProStatusPayload, any Error> = { _ in .never }
    public var refresh: @Sendable () async throws -> ProRefreshResult
    /// The same look, asked from a house: the answer then says whether that
    /// house is Plus now (`homePro`), which is what a purchase is for.
    /// `placeHere` is sent only after a purchase made from that house, and
    /// asks the server to put the buyer's Plus on it if they never chose
    /// which homes their Plus covers.
    public var refreshHome: @Sendable (_ homeID: HomeID, _ placeHere: Bool) async throws -> ProRefreshResult
    /// Live, and read only while the "Move Plus here" picker is open.
    public var coverage: @Sendable (HomeID) -> AsyncThrowingStream<ProCoverage, any Error> = { _ in .never }
    /// Puts the caller's Plus on `homeID`. With every slot taken, `replace`
    /// names the covered home it comes off. The live `pro:status` moves on
    /// its own afterwards; nothing here fakes it.
    public var moveCoverage: @Sendable (_ homeID: HomeID, _ replace: HomeID?) async throws -> ProMoveResult
}

extension ProClient: DependencyKey {
    public static let liveValue = ProClient(
        status: { homeID in
            ConvexConnection.shared.subscribe(
                to: "pro:status", args: ["homeId": homeID], as: ProStatusPayload.self
            )
        },
        refresh: {
            try await ConvexConnection.shared.act("pro:refresh", args: [:], as: ProRefreshResult.self)
        },
        refreshHome: { homeID, placeHere in
            var args: [String: ConvexEncodable?] = ["homeId": homeID]
            // Sent only when asked for: a backend that predates the argument
            // would reject the whole call.
            if placeHere { args["placeHere"] = true }
            return try await ConvexConnection.shared.act("pro:refresh", args: args, as: ProRefreshResult.self)
        },
        coverage: { homeID in
            ConvexConnection.shared.subscribe(
                to: "pro:coverage", args: ["homeId": homeID], as: ProCoverage.self
            )
        },
        moveCoverage: { homeID, replace in
            var args: [String: ConvexEncodable?] = ["homeId": homeID]
            if let replace { args["replace"] = replace }
            return try await ConvexConnection.shared.mutate(
                "pro:moveCoverage", args: args, as: ProMoveResult.self, presentsPaywall: false
            )
        }
    )

    public static let testValue = ProClient()

    /// A person in three homes whose Plus covers two: the picker has
    /// something to show, and a move answers.
    public static let previewValue = ProClient(
        status: { _ in .never },
        refresh: { ProRefreshResult(active: true) },
        refreshHome: { _, _ in ProRefreshResult(active: true, homePro: true) },
        coverage: { _ in
            AsyncThrowingStream { continuation in
                continuation.yield(ProCoverage(
                    hasPlus: true, limit: 2, here: false,
                    homes: [
                        ProCoverage.Home(id: HomeID(rawValue: "preview-a"), name: "Bizim Ev"),
                        ProCoverage.Home(
                            id: HomeID(rawValue: "preview-b"), name: "Yazlık",
                            alsoCarriedBy: ProStatusPayload.Carrier(id: UserID(rawValue: "preview-u"), name: "Ayşe")
                        ),
                    ],
                    movesLeft: 3, moveLimit: 3
                ))
            }
        },
        moveCoverage: { _, _ in ProMoveResult(result: .moved) }
    )
}

extension DependencyValues {
    public var pro: ProClient {
        get { self[ProClient.self] }
        set { self[ProClient.self] = newValue }
    }
}
