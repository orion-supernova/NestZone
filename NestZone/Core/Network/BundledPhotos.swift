import Foundation
import ImageIO
import UIKit

/// Which bundled photo goes with which recipe, in every language.
///
/// A recipe saved from Explore is a copy with a new id and the same title, and
/// the copy has no picture of its own, so it finds its photo (and its credit)
/// by title. The table is read from all three sample files once, the first time
/// anyone asks (a `static let` is built exactly once, on whichever thread asks
/// first, and `LaunchWarmup` asks off the main thread), so an answer never
/// depends on which screen was opened before it or in what language the
/// copy was made.
///
/// A sample entry names an asset only when its picture shipped, so a name in
/// the table is a photo in the app. A picture that still fails to load draws
/// the colour card.
enum BundledPhotos {
    private struct Table: Sendable {
        var byTitle: [String: BundledPhoto] = [:]
        /// One entry per asset, with its title in each language.
        var credits: [String: (credit: ImageCredit, titles: [String: String])] = [:]
    }

    private static let table: Table = build()

    /// Reads the table now, off the main thread, so no screen pays for it.
    static func warm() { _ = table }

    /// The photo for a recipe, or nil. A photo or an icon the house chose
    /// wins over the bundled one.
    static func photo(for recipe: Recipe) -> BundledPhoto? {
        guard recipe.imageURL == nil, recipe.icon == nil else { return nil }
        if let asset = recipe.sampleImage {
            return BundledPhoto(asset: asset, credit: recipe.imageCredit)
        }
        guard recipe.origin == .explore else { return nil }
        return table.byTitle[key(recipe.title)]
    }

    /// Every credited photo, once per asset, titled in the app's language.
    static func credits() -> [(asset: String, title: String, credit: ImageCredit)] {
        let code = L10n.locale.language.languageCode?.identifier ?? "en"
        return table.credits
            .map { asset, entry in
                (asset: asset, title: entry.titles[code] ?? entry.titles["en"] ?? asset, credit: entry.credit)
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private static func key(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private struct Entry: Decodable {
        var title: String
        var image: String?
        var imageCredit: ImageCredit?

        enum CodingKeys: String, CodingKey { case title, image, imageCredit }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            image = ((try? c.decodeIfPresent(String.self, forKey: .image)) ?? nil).flatMap { $0.isEmpty ? nil : $0 }
            imageCredit = ((try? c.decodeIfPresent(ImageCredit.self, forKey: .imageCredit)) ?? nil)
                .flatMap { $0.isUsable ? $0 : nil }
        }
    }

    private static func build() -> Table {
        var table = Table()
        for code in ["en", "tr", "sv"] {
            guard let url = Bundle.main.url(forResource: "sample_recipes_\(code)", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let entries = try? JSONDecoder().decode([Entry].self, from: data) else { continue }
            for entry in entries {
                guard let asset = entry.image else { continue }
                table.byTitle[key(entry.title)] = BundledPhoto(asset: asset, credit: entry.imageCredit)
                var known = table.credits[asset] ?? (credit: entry.imageCredit ?? ImageCredit(author: "", source: "", license: "", url: nil), titles: [:])
                if let credit = entry.imageCredit { known.credit = credit }
                known.titles[code] = entry.title
                table.credits[asset] = known
            }
        }
        table.credits = table.credits.filter { $0.value.credit.isUsable }
        return table
    }
}

/// A bundled photo decoded at the size it is drawn, once per asset and size.
///
/// The asset is 1200 by 900; a list row draws it at a third of that, so each
/// row would otherwise decode and hold the whole picture. This hands back a
/// thumbnail made off the main thread and keeps it in a cache the system may
/// empty under memory pressure.
enum BundledPhotoImages {
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    static func cached(_ asset: String, pixels: CGSize) -> UIImage? {
        cache.object(forKey: key(asset, pixels))
    }

    static func load(_ asset: String, pixels: CGSize) async -> UIImage? {
        if let hit = cached(asset, pixels: pixels) { return hit }
        guard let full = UIImage(named: asset) else { return nil }
        // Scale to fill the drawn size, never up.
        let fill = max(pixels.width / full.size.width, pixels.height / full.size.height, 0.01)
        let scale = min(fill, 1)
        let target = CGSize(width: (full.size.width * scale).rounded(), height: (full.size.height * scale).rounded())
        let thumb = await full.byPreparingThumbnail(ofSize: target) ?? full
        cache.setObject(thumb, forKey: key(asset, pixels))
        return thumb
    }

    private static func key(_ asset: String, _ pixels: CGSize) -> NSString {
        "\(asset)@\(Int(pixels.width))x\(Int(pixels.height))" as NSString
    }
}
