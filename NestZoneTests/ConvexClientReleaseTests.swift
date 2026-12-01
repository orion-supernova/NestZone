import ConvexMobile
import Foundation
import Network
import Testing
@testable import NestZone

/// The crash in 2.0.4 and 2.0.5: a signed-in client let go, its Rust half freed
/// from one of its own threads. These use the real SDK against a websocket on
/// this machine that listens and says nothing, so no server is touched.
@Suite("Convex client release", .serialized)
struct ConvexClientReleaseTests {
    private struct TokenProvider: AuthProvider {
        func login(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> String { "token" }
        func loginFromCache(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> String { "token" }
        func logout() async throws {}
        func extractIdToken(from authResult: String) -> String { authResult }
    }

    /// Accepts the SDK's websocket and reads whatever it sends.
    private final class SilentServer: @unchecked Sendable {
        private let listener: NWListener
        private let queue = DispatchQueue(label: "silent-convex")
        private var connections: [NWConnection] = []

        init() throws {
            let parameters = NWParameters.tcp
            parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            listener = try NWListener(using: parameters)
        }

        func start() async throws -> String {
            listener.newConnectionHandler = { [self] connection in
                connections.append(connection)
                connection.start(queue: queue)
                read(connection)
            }
            return try await withCheckedThrowingContinuation { continuation in
                listener.stateUpdateHandler = { [listener] state in
                    switch state {
                    case .ready:
                        listener.stateUpdateHandler = nil
                        continuation.resume(returning: "http://127.0.0.1:\(listener.port!.rawValue)")
                    case let .failed(error):
                        listener.stateUpdateHandler = nil
                        continuation.resume(throwing: error)
                    default:
                        break
                    }
                }
                listener.start(queue: queue)
            }
        }

        private func read(_ connection: NWConnection) {
            connection.receiveMessage { [self] _, _, _, error in
                if error == nil { read(connection) }
            }
        }

        func stop() {
            listener.cancel()
            queue.sync { connections.forEach { $0.cancel() } }
        }
    }

    /// Signs a client in, retires it the way the supervisor does, and lets go.
    private func replaceOnce(_ keeper: ConvexClientKeeper, at url: String) async throws {
        let client = ConvexClientWithAuth(deploymentUrl: url, authProvider: TokenProvider())
        // `REPRO_UNPROTECTED` leaves the keeper out, to see the crash itself.
        if ProcessInfo.processInfo.environment["REPRO_UNPROTECTED"] == nil {
            keeper.hold(client)
        }
        _ = await client.loginFromCache()
        // Long enough to connect, as a client in use has.
        try await Task.sleep(for: .milliseconds(100))
        await client.logout()
    }

    @Test("A signed-in client can be let go over and over, and is freed")
    func replacedClientsAreFreed() async throws {
        let server = try SilentServer()
        let url = try await server.start()
        defer { server.stop() }

        let keeper = ConvexClientKeeper()
        for _ in 0..<40 {
            try await replaceOnce(keeper, at: url)
            keeper.sweepSoon()
        }
        // Freed, not just kept for ever.
        for _ in 0..<50 where keeper.count > 0 {
            keeper.sweepSoon()
            try await Task.sleep(for: .milliseconds(500))
        }
        #expect(keeper.count == 0)
    }

    @Test("A client still in use is not freed")
    func aLiveClientIsKept() async throws {
        let keeper = ConvexClientKeeper()
        let client = ConvexClient(deploymentUrl: "http://127.0.0.1:9")
        keeper.hold(client)
        keeper.sweepSoon()
        try await Task.sleep(for: .milliseconds(1500))
        #expect(keeper.count == 1)
        withExtendedLifetime(client) {}
    }
}
