import ComposableArchitecture
import ConvexMobile
import Foundation

/// The recipe sites the in-app browser starts from.
@DependencyClient
public struct RecipeSitesClient: Sendable {
    /// Live. `language` is the app's own (`en`, `tr`, `sv`), which picks the
    /// suggested sites.
    public var list: @Sendable (HomeID, _ language: String) -> AsyncThrowingStream<RecipeSites, any Error> = { _, _ in .never }
    /// Checks the address on the server (it has to be a real recipe site) and
    /// stores it for the house.
    public var add: @Sendable (HomeID, _ url: String) async throws -> RecipeSite
    public var remove: @Sendable (RecipeSiteID) async throws -> Void
}

extension RecipeSitesClient: DependencyKey {
    public static let liveValue = RecipeSitesClient(
        list: { homeID, language in
            ConvexConnection.shared.subscribe(
                to: "recipeSites:list",
                args: ["homeId": homeID, "language": language],
                as: RecipeSites.self
            )
        },
        add: { homeID, url in
            try await ConvexConnection.shared.act(
                "recipeSites:add",
                args: ["homeId": homeID, "url": url],
                as: RecipeSite.self
            )
        },
        remove: { id in
            try await ConvexConnection.shared.mutate("recipeSites:remove", args: ["id": id])
        }
    )

    public static let testValue = RecipeSitesClient()
}

extension DependencyValues {
    public var recipeSites: RecipeSitesClient {
        get { self[RecipeSitesClient.self] }
        set { self[RecipeSitesClient.self] = newValue }
    }
}
