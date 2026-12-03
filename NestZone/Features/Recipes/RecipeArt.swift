import SwiftUI

/// What a recipe looks like before it has a photograph: a colour from the
/// title and a glyph from the tags. With a picture address it draws that
/// instead, and the art is what shows while it loads.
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
            RemoteImage(url: url, targetSize: size, persistence: .disk) { art }
        } else {
            art
        }
    }

    private var art: some View {
        let look = Look.of(recipe)
        return ZStack {
            Rectangle().fill(look.fill)
            Image(systemName: look.symbol)
                .font(.system(size: 120, weight: .semibold))
                .foregroundStyle(Look.glyph)
                .rotationEffect(.degrees(-12))
                .offset(x: 70, y: -20)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    struct Look {
        let fill: LinearGradient
        let symbol: String

        static let glyph = Color.white.opacity(0.28)

        private static let tints: [Color] = [
            Palette.amber, Palette.hotPink, Palette.violet, Palette.cyan,
            Palette.eventOutdoor, Palette.indigo, Palette.eventParty, Palette.oceanBlue,
        ]
        private static let fills: [LinearGradient] = tints.map {
            LinearGradient(colors: [$0, $0.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }

        static func of(_ recipe: Recipe) -> Look {
            // A stable hash: `hashValue` changes on every launch.
            let seed = recipe.title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            return Look(fill: fills[seed % fills.count], symbol: symbol(for: recipe.tags))
        }

        private static func symbol(for tags: [String]) -> String {
            let set = Set(tags.map { $0.lowercased() })
            if set.contains("dessert") { return "birthday.cake.fill" }
            if set.contains("breakfast") { return "cup.and.saucer.fill" }
            if set.contains("vegan") || set.contains("vegetarian") || set.contains("healthy") { return "leaf.fill" }
            if set.contains("snack") { return "carrot.fill" }
            return "fork.knife"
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
