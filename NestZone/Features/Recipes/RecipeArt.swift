import SwiftUI

/// What a recipe looks like: its photograph when it has one, a photo bundled
/// with the app for the Explore recipes that came with one, and otherwise its
/// dish drawn on a plate (`PlateArt`) on a coloured tablecloth: the one the
/// house picked, else the one its name and ingredients suggest. Whatever the
/// picture, the plate is what shows while it loads.
///
/// The same dish always gets the same cloth, so a list does not shuffle its
/// look between launches.
struct RecipeArt: View {
    let recipe: Recipe
    /// The pixel size to decode a picture at: the card or the hero.
    var size: CGSize = CGSize(width: 390, height: 260)
    /// Where a cover without a photo serves its dish: top right on a card,
    /// clear of the words; in the middle of a page's hero, clear of the bar.
    var isHero = false

    var body: some View {
        if Self.isPlain {
            card
        } else if let url = recipe.imageURL {
            RemoteImage(url: url, targetSize: size, persistence: .disk) { card }
        } else if let bundled = BundledPhotos.photo(for: recipe) {
            BundledPhotoView(asset: bundled.asset, size: size) { card }
        } else {
            card
        }
    }

    /// `-plainCovers 1` (Debug, MEASURE): every recipe as if it had no photo.
    private static let isPlain: Bool = {
        #if DEBUG || MEASURE
        UserDefaults.standard.bool(forKey: "plainCovers")
        #else
        false
        #endif
    }()

    private var card: some View {
        RecipeCover(plate: PlateArt(recipe: recipe), tint: Look.index(for: recipe.title), isCentered: isHero, plateSize: isHero ? 216 : 176)
    }

    /// The cover colours, shared with the dinner deck so a dish with no photo
    /// is the same colour on its card, its page and in the deck's room.
    enum Look {
        /// No blue: the plates have a blue rim.
        static let tints: [Color] = [
            PlacePalette.redField, PlacePalette.greenField, PlacePalette.plumField, PlacePalette.honeyField,
        ]

        /// A stable hash of the title: `hashValue` changes on every launch.
        static func index(for title: String) -> Int {
            title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % tints.count
        }
    }
}

/// A dish with no photograph: its plate seen from above, laid with a fork and
/// a knife on a checked cloth in the dish's colour. On a card the plate runs
/// off the top corner, clear of the words; on a page it is in the middle.
struct RecipeCover: View {
    let plate: PlateArt
    /// Index into `RecipeArt.Look.tints`.
    let tint: Int
    var isCentered = false
    var plateSize: CGFloat = 176

    var body: some View {
        ZStack(alignment: isCentered ? .center : .topTrailing) {
            Rectangle().fill(RecipeArt.Look.tints[tint % RecipeArt.Look.tints.count])
            Canvas { context, size in Self.cloth(context, size) }
            HStack(spacing: plateSize * 0.07) {
                if isCentered { Cutlery(isKnife: false).frame(width: plateSize * 0.12, height: plateSize * 0.8) }
                plate.frame(width: plateSize, height: plateSize)
                if isCentered { Cutlery(isKnife: true).frame(width: plateSize * 0.12, height: plateSize * 0.8) }
            }
            .offset(x: isCentered ? 0 : plateSize * 0.2, y: isCentered ? 2 : -plateSize * 0.06)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// Two sets of pale stripes, which cross into checks.
    private static func cloth(_ context: GraphicsContext, _ size: CGSize) {
        let step: CGFloat = 26
        let thread = GraphicsContext.Shading.color(.white.opacity(0.055))
        for x in stride(from: 0, to: size.width, by: step * 2) {
            context.fill(Path(CGRect(x: x, y: 0, width: step, height: size.height)), with: thread)
        }
        for y in stride(from: 0, to: size.height, by: step * 2) {
            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: step)), with: thread)
        }
    }

    /// A fork or a knife in cut paper.
    private struct Cutlery: View {
        let isKnife: Bool

        var body: some View {
            Canvas { context, size in
                let shape = isKnife ? Self.knife(size) : Self.fork(size)
                context.fill(shape.offsetBy(dx: 2, dy: 3), with: .color(.black.opacity(0.18)))
                context.fill(shape, with: .color(PlacePalette.cutlery))
            }
        }

        private static func fork(_ size: CGSize) -> Path {
            let w = size.width - 3, h = size.height - 4
            var p = Path()
            for index in 0..<3 {
                p.addRoundedRect(in: CGRect(x: w * (0.08 + 0.33 * CGFloat(index)), y: 0, width: w * 0.18, height: h * 0.26), cornerSize: CGSize(width: w * 0.09, height: w * 0.09))
            }
            p.addRoundedRect(in: CGRect(x: w * 0.08, y: h * 0.19, width: w * 0.84, height: h * 0.15), cornerSize: CGSize(width: w * 0.3, height: w * 0.3))
            p.addRoundedRect(in: CGRect(x: w * 0.36, y: h * 0.28, width: w * 0.28, height: h * 0.72), cornerSize: CGSize(width: w * 0.14, height: w * 0.14))
            return p
        }

        private static func knife(_ size: CGSize) -> Path {
            let w = size.width - 3, h = size.height - 4
            var p = Path()
            p.move(to: CGPoint(x: w * 0.3, y: h * 0.56))
            p.addLine(to: CGPoint(x: w * 0.3, y: 0))
            p.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.56), control: CGPoint(x: w * 0.95, y: h * 0.12))
            p.closeSubpath()
            p.addRoundedRect(in: CGRect(x: w * 0.3, y: h * 0.52, width: w * 0.3, height: h * 0.48), cornerSize: CGSize(width: w * 0.14, height: w * 0.14))
            return p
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
