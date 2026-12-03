import SwiftUI

/// What a recipe looks like: its photograph when it has one, a photo bundled
/// with the app for the Explore recipes that came with one, and otherwise a
/// colour card with a large food emoji. The emoji is the one the house picked,
/// else the one the dish's name and ingredients suggest (`RecipeEmoji`).
/// Whatever the picture, the card is what shows while it loads.
///
/// The palette is a table built once; nothing here builds a gradient in a
/// `body`. The same dish always gets the same colour, so a list does not
/// shuffle its look between launches.
struct RecipeArt: View {
    let recipe: Recipe
    /// The pixel size to decode a picture at: the card or the hero.
    var size: CGSize = CGSize(width: 390, height: 260)

    var body: some View {
        if let url = recipe.imageURL {
            RemoteImage(url: url, targetSize: size, persistence: .disk) { card }
        } else if let bundled = BundledPhotos.photo(for: recipe) {
            BundledPhotoView(asset: bundled.asset, size: size) { card }
        } else {
            card
        }
    }

    private var card: some View {
        ZStack {
            Rectangle().fill(Look.fill(for: recipe))
            Text(verbatim: RecipeEmoji.of(recipe))
                .font(.system(size: 112))
                .rotationEffect(.degrees(-10))
                .shadow(color: Look.emojiShadow, radius: 10, y: 6)
                .offset(x: 78, y: -18)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    enum Look {
        static let emojiShadow = Color.black.opacity(0.22)

        private static let tints: [Color] = [
            Palette.amber, Palette.hotPink, Palette.violet, Palette.cyan,
            Palette.eventOutdoor, Palette.indigo, Palette.eventParty, Palette.oceanBlue,
        ]
        private static let fills: [LinearGradient] = tints.map {
            LinearGradient(colors: [$0, $0.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }

        static func fill(for recipe: Recipe) -> LinearGradient {
            // A stable hash: `hashValue` changes on every launch.
            let seed = recipe.title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            return fills[seed % fills.count]
        }
    }
}

/// Fixed colours the photo cards share, kept out of every `body`.
enum RecipeChrome {
    /// Under the title on a photograph, so white text reads on any picture.
    static let scrim = LinearGradient(
        colors: [.clear, Color.black.opacity(0.62)],
        startPoint: .top,
        endPoint: .bottom
    )
    /// Behind a badge that sits on a photograph.
    static let badge = Color.black.opacity(0.38)
    static let onPhoto = Color.white
    static let onPhotoSecondary = Color.white.opacity(0.85)
}

/// Where a recipe came from, as a small label: "By Murat", "From Explore", or
/// the site's name.
struct RecipeOriginLabel: View {
    let recipe: Recipe
    /// On a photograph the label wears the dark badge and white text.
    var onPhoto = false

    var body: some View {
        Label {
            Text(title)
                .lineLimit(1)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(onPhoto ? AnyShapeStyle(RecipeChrome.onPhoto) : AnyShapeStyle(.secondaryText))
        .padding(.horizontal, onPhoto ? 10 : 0)
        .padding(.vertical, onPhoto ? 5 : 0)
        .background {
            if onPhoto { Capsule().fill(RecipeChrome.badge) }
        }
    }

    private var symbol: String {
        switch recipe.origin {
        case .own: "person.fill"
        case .explore: "binoculars.fill"
        case .web: "globe"
        }
    }

    private var title: String {
        switch recipe.origin {
        case .own:
            if let id = recipe.createdBy,
               let name = AvatarDirectory.shared.name(for: id.rawValue),
               let first = name.split(separator: " ").first {
                return String(localized: L10n.recipesOriginBy(String(first)))
            }
            return String(localized: L10n.recipesOriginOwn)
        case .explore:
            return String(localized: L10n.recipesOriginExplore)
        case .web:
            return recipe.sourceLabel ?? String(localized: L10n.recipesOriginWeb)
        }
    }
}

/// A bundled photo at the size it is drawn: the card until the thumbnail is
/// ready (made off the main thread, cached by asset and size), then the photo.
private struct BundledPhotoView<Placeholder: View>: View {
    let asset: String
    let size: CGSize
    @ViewBuilder let placeholder: Placeholder

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    private var pixels: CGSize {
        CGSize(width: size.width * displayScale, height: size.height * displayScale)
    }

    var body: some View {
        ZStack {
            if let image {
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
            } else {
                placeholder
            }
        }
        .accessibilityHidden(true)
        .task(id: asset) {
            image = BundledPhotoImages.cached(asset, pixels: pixels)
            if image == nil { image = await BundledPhotoImages.load(asset, pixels: pixels) }
        }
    }
}
