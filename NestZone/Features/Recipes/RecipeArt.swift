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
    /// Where a cover without a photo serves its dish: top right on a card,
    /// clear of the words; in the middle of a page's hero, clear of the bar.
    var isHero = false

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
        RecipeCover(emoji: RecipeEmoji.of(recipe), tint: Look.index(for: recipe.title), isCentered: isHero, emojiSize: isHero ? 128 : 104)
    }

    /// The cover colours, shared with the dinner deck so a dish with no photo
    /// is the same colour on its card, its page and in the deck's room.
    enum Look {
        static let tints: [Color] = [
            Palette.amber, Palette.hotPink, Palette.violet, Palette.cyan,
            Palette.eventOutdoor, Palette.indigo, Palette.eventParty, Palette.oceanBlue,
        ]

        /// A stable hash of the title: `hashValue` changes on every launch.
        static func index(for title: String) -> Int {
            title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % tints.count
        }
    }
}

/// A dish with no photograph, drawn like one: a deep two-tone ground in the
/// dish's colour, a faint giant copy of its emoji running off the top corner
/// as texture, and the emoji itself served on a glass plate (a soft halo with
/// a hairline rim) where a photo would put the food. The emoji sits top
/// right, clear of the title and the facts the card writes bottom left.
///
/// Everything is a stored table per tint: no gradient is built in a `body`.
struct RecipeCover: View {
    let emoji: String
    /// Index into `RecipeArt.Look.tints`.
    let tint: Int
    var isCentered = false
    var emojiSize: CGFloat = 104

    var body: some View {
        ZStack(alignment: isCentered ? .center : .topTrailing) {
            Rectangle().fill(Self.grounds[tint % Self.grounds.count])

            // Texture: the dish again, huge and faint, off the top leading
            // corner. One extra glyph, so it costs a text draw and no blur.
            Text(verbatim: emoji)
                .font(.system(size: emojiSize * 2.6))
                .rotationEffect(.degrees(16))
                .opacity(0.13)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .offset(x: -emojiSize * 0.75, y: -emojiSize * 0.9)

            // The plate.
            Circle()
                .fill(Self.halo)
                .overlay { Circle().strokeBorder(Self.rim, lineWidth: 1) }
                .frame(width: emojiSize * 1.42, height: emojiSize * 1.42)
                .overlay {
                    Text(verbatim: emoji)
                        .font(.system(size: emojiSize))
                        .rotationEffect(.degrees(-10))
                        .shadow(color: Self.shadow, radius: 12, y: 8)
                }
                .padding(.top, isCentered ? 0 : emojiSize * 0.3)
                .padding(.trailing, isCentered ? 0 : emojiSize * 0.3)
                .offset(y: isCentered ? -emojiSize * 0.15 : 0)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private static let shadow = Color.black.opacity(0.3)
    private static let rim = Color.white.opacity(0.22)
    private static let halo = RadialGradient(
        colors: [Color.white.opacity(0.30), Color.white.opacity(0.10), Color.white.opacity(0.04)],
        center: .center,
        startRadius: 0,
        endRadius: 80
    )
    /// The tint at the top leading corner, deepening to a dark shade of
    /// itself, so white type reads at the foot without a muddy wash.
    private static let grounds: [LinearGradient] = RecipeArt.Look.tints.map {
        LinearGradient(
            colors: [$0, $0.mix(with: .black, by: 0.55)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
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
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .imageScale(.small)
            Text(title)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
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
struct BundledPhotoView<Placeholder: View>: View {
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
