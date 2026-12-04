import Foundation
import UIKit

/// Downloads the photo a recipe page carries and squeezes it into an upload.
/// Everything about it is allowed to fail: the recipe is saved either way, and
/// a picture that cannot be had just leaves the recipe without one.
enum RecipePhotoFetcher {
    /// A page's hero image is rarely over a megabyte or two; anything past this
    /// is not a photo of a dish and is not worth a phone's data.
    static let maxBytes = 8 * 1024 * 1024
    static let timeout: TimeInterval = 12

    private static let allowedTypes: Set<String> = [
        "image/jpeg", "image/png", "image/webp", "image/heic", "image/heif", "image/gif",
    ]

    /// Only plain web addresses: a `file:` or app-scheme URL read off a page is
    /// never fetched. A release build also stays off the phone's own network
    /// (an IP literal, `.local`, `localhost`), which a recipe page has no
    /// business pointing at; a debug build allows them for a local demo page.
    static func isFetchable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return false
        }
        #if DEBUG
        return true
        #else
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return false }
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") { return false }
        // IPv6 literals carry a colon; IPv4 ones are digits and dots only.
        if host.contains(":") { return false }
        if host.allSatisfy({ $0.isNumber || $0 == "." }) { return false }
        return true
        #endif
    }

    static func upload(from url: URL) async -> PhotoUpload? {
        guard isFetchable(url), let data = await download(url) else { return nil }
        // Decoding and squeezing is not the main thread's work.
        return await Task.detached(priority: .userInitiated) { () -> PhotoUpload? in
            guard let image = AvatarPhoto.upright(data, maxEdge: 1600) else { return nil }
            return PhotoCompressor.compress(image, plan: RecipePhoto.plan)?.upload
        }.value
    }

    private static func download(_ url: URL) async -> Data? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        // The request timeout is per stall; this one cuts off a trickle.
        configuration.timeoutIntervalForResource = timeout * 2
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        let guardian = Guardian()
        do {
            let (data, response) = try await session.data(for: request, delegate: guardian)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  data.count <= maxBytes, !guardian.refused
            else { return nil }
            return data
        } catch {
            return nil
        }
    }

    /// Looks at the answer before the body comes down, and at every redirect.
    private final class Guardian: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        // Touched only on the session's serial delegate queue, and read after
        // the task has finished.
        private(set) var refused = false
        private var received = 0

        func urlSession(
            _ session: URLSession, task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
        ) async -> URLRequest? {
            guard let next = request.url, isFetchable(next) else { refused = true; return nil }
            // Never from https down to http.
            if response.url?.scheme?.lowercased() == "https", next.scheme?.lowercased() != "https" {
                refused = true
                return nil
            }
            return request
        }

        func urlSession(
            _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse
        ) async -> URLSession.ResponseDisposition {
            let type = response.mimeType?.lowercased() ?? ""
            guard allowedTypes.contains(type), response.expectedContentLength <= Int64(maxBytes) else {
                refused = true
                return .cancel
            }
            return .allow
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            received += data.count
            if received > maxBytes {
                refused = true
                dataTask.cancel()
            }
        }
    }
}
