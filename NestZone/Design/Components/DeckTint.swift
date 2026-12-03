import SwiftUI

/// The two colours a card casts on the room behind the deck: its top edge and
/// its bottom edge.
struct DeckTint: Equatable, Sendable {
    var top: Color
    var bottom: Color
}

/// The room behind the deck takes the top card's light.
///
/// Drawn as one two-stop gradient rather than a blurred copy of the poster: a
/// blur is the same picture with its detail thrown away, and a gradient is
/// that picture without the cost. It is its own `Equatable` view so a swipe,
/// which re-evaluates the deck, redraws it only when the colours change.
struct DeckTintLayer: View, Equatable {
    let tint: DeckTint?

    @Environment(\.colorScheme) private var scheme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.tint == rhs.tint }

    var body: some View {
        if let tint {
            // Washed back so the card stays the brightest thing on screen, and
            // a little more in the light, where a saturated room is loud.
            let strength = scheme == .dark ? 0.55 : 0.4
            LinearGradient(
                colors: [tint.top.opacity(strength), tint.bottom.opacity(strength)],
                startPoint: .top,
                endPoint: .bottom
            )
            .transition(.opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Samples a poster's top and bottom colour once, from the picture the card
/// already decoded.
///
/// The decoded image is asked for at the card's own pixel size, so it is the
/// loader's cached copy and nothing is downloaded twice. One colour per half is
/// read by drawing the picture into a one-by-two bitmap, which averages it.
enum PosterTint {
    @MainActor private static var cache: [String: DeckTint] = [:]

    @MainActor
    static func tint(for url: URL, pixels: CGSize) async -> DeckTint? {
        let key = "\(url.absoluteString)@\(Int(pixels.width))"
        if let hit = cache[key] { return hit }
        guard let image = await ImageLoader.shared.image(for: url, pixels: pixels) else { return nil }
        let samples = await Task.detached(priority: .utility) { sample(image) }.value
        guard let samples else { return nil }
        let tint = DeckTint(
            top: Color(.sRGB, red: samples[0], green: samples[1], blue: samples[2]),
            bottom: Color(.sRGB, red: samples[3], green: samples[4], blue: samples[5])
        )
        if cache.count > 200 { cache.removeAll() }
        cache[key] = tint
        return tint
    }

    /// Six components, top then bottom, 0...1. Off the main thread.
    private nonisolated static func sample(_ image: UIImage) -> [Double]? {
        guard let cgImage = image.cgImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: 8)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 2,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 2))
            return true
        }
        guard drawn else { return nil }
        // Premultiplied, and a poster is opaque, so the bytes are the colour.
        // A bitmap context's first row is the top of the picture.
        return pixels.indices.filter { $0 % 4 != 3 }.map { Double(pixels[$0]) / 255 }
    }
}
