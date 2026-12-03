import ComposableArchitecture
import ConvexMobile
import Foundation

/// "How to pay me" (`convex/paymentProfiles.ts`): what a housemate needs to
/// send this person money in their own banking app.
///
/// Personal data, so the reads are scoped by the server: your own whole, and a
/// housemate's only while you share a house with them.
@DependencyClient
public struct PaymentProfileClient: Sendable {
    /// The caller's own details, live. `nil` when none are set.
    public var mine: @Sendable () -> AsyncThrowingStream<PaymentProfile?, any Error> = { .never }
    /// Everyone in the house who has set any, the caller's own included.
    public var forHome: @Sendable (HomeID) -> AsyncThrowingStream<[PaymentProfile], any Error> = { _ in .never }
    /// Saves the caller's details. A field that is `nil` is left as it is;
    /// an empty string clears it.
    public var save: @Sendable (PaymentProfileEdit) async throws -> Void
}

/// What the "How to pay me" page sends. Every field is mentioned, so what the
/// page shows is exactly what is stored afterwards.
public struct PaymentProfileEdit: Equatable, Sendable {
    public var iban: String
    public var accountHolder: String
    public var revolut: String
    public var swish: String
    public var paypal: String

    public init(iban: String = "", accountHolder: String = "", revolut: String = "", swish: String = "", paypal: String = "") {
        self.iban = iban
        self.accountHolder = accountHolder
        self.revolut = revolut
        self.swish = swish
        self.paypal = paypal
    }
}

extension PaymentProfileClient: DependencyKey {
    public static let liveValue = PaymentProfileClient(
        mine: {
            ConvexConnection.shared.subscribe(
                to: "paymentProfiles:mine", as: PaymentProfile?.self
            )
        },
        forHome: { homeID in
            ConvexConnection.shared.subscribe(
                to: "paymentProfiles:forHome",
                args: ["homeId": homeID],
                as: [PaymentProfile].self
            )
        },
        save: { edit in
            try await ConvexConnection.shared.mutate(
                "paymentProfiles:set",
                args: [
                    "iban": edit.iban,
                    "accountHolder": edit.accountHolder,
                    "revolut": edit.revolut,
                    "swish": edit.swish,
                    "paypal": edit.paypal,
                ]
            )
        }
    )

    public static let testValue = PaymentProfileClient()
}

extension DependencyValues {
    public var paymentProfiles: PaymentProfileClient {
        get { self[PaymentProfileClient.self] }
        set { self[PaymentProfileClient.self] = newValue }
    }
}
