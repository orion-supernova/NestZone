import SwiftUI

/// A dish on the swipe deck: its photograph or colour-and-emoji cover full
/// bleed, and under it the name, how long it takes, how hard it is and how many
/// are home to eat it.
struct DinnerDeckCard: View {
    let candidate: DinnerCandidate
    let recipe: Recipe?
    /// Plates to cook for, when the house has answered "Home for dinner?".
    let eating: Int?
    let size: CGSize

    var body: some View {
        ZStack(alignment: .bottom) {
            DinnerDeckArt(candidate: candidate, recipe: recipe, size: size)
                .frame(width: size.width, height: size.height)
                .clipped()
            caption
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: candidate.displayTitle)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            // Wraps rather than clips at the largest text sizes.
            FlowLayout(spacing: 14, lineSpacing: 4) {
                if let minutes = recipe?.totalMinutes, minutes > 0 {
                    Label { Text(L10n.recipesCardTimeFormat(minutes)) } icon: { Image(systemName: "clock") }
                }
                if let difficulty = recipe?.difficulty {
                    Label { Text(difficulty.title) } icon: { Image(systemName: "flame") }
                }
                if let eating {
                    Label { Text(L10n.dinnerEatingAtHome(eating)) } icon: { Image(systemName: "house") }
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .padding(.top, 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.posterScrim)
    }
}

/// The picture of a dish, with no words on it: a recipe's own cover, or for a
/// cuisine or a typed answer a colour and a large emoji. Also what lands in
/// the middle of the match.
struct DinnerDeckArt: View {
    let candidate: DinnerCandidate
    let recipe: Recipe?
    let size: CGSize

    var body: some View {
        if let recipe {
            RecipeArt(recipe: recipe, size: size)
        } else {
            ZStack {
                Rectangle().fill(DinnerDeckLook.fill(for: candidate.displayTitle))
                Text(verbatim: candidate.glyph)
                    .font(.system(size: 120))
                    .rotationEffect(.degrees(-10))
                    .shadow(color: DinnerDeckLook.glyphShadow, radius: 10, y: 6)
                    .offset(y: -size.height * 0.08)
            }
            .clipped()
            .accessibilityHidden(true)
        }
    }
}

/// The colours a card without a photograph takes, and what the room behind the
/// deck takes from it. Tables built once; the same dish always gets the same
/// colour. The palette and the hash are `RecipeArt.Look`'s, so a recipe with no
/// photo is the same colour on the card and in the room.
enum DinnerDeckLook {
    static let glyphShadow = Color.black.opacity(0.22)

    private static let tints: [Color] = [
        Palette.amber, Palette.hotPink, Palette.violet, Palette.cyan,
        Palette.eventOutdoor, Palette.indigo, Palette.eventParty, Palette.oceanBlue,
    ]
    private static let fills: [LinearGradient] = tints.map {
        LinearGradient(colors: [$0, $0.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static func index(for title: String) -> Int {
        // A stable hash: `hashValue` changes on every launch.
        title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % tints.count
    }

    static func fill(for title: String) -> LinearGradient { fills[index(for: title)] }

    /// What the room takes from a dish: its photograph's colours when it has
    /// one, otherwise the cover colour.
    @MainActor
    static func tint(for candidate: DinnerCandidate, recipe: Recipe?, pixels: CGSize) async -> DeckTint? {
        if let url = recipe?.imageURL, let sampled = await PosterTint.tint(for: url, pixels: pixels) {
            return sampled
        }
        let base = tints[index(for: recipe?.title ?? candidate.displayTitle)]
        return DeckTint(top: base, bottom: base)
    }
}

extension DinnerCandidate {
    /// What the card is called: a cuisine in the person's language rather than
    /// the label it was voted on under, which carries the emoji for the ballot.
    var displayTitle: String {
        switch kind {
        case .cuisine: Cuisine(rawValue: value).map { String(localized: $0.title) } ?? label
        case .recipe, .custom: label
        }
    }

    /// The big picture on a card with no photograph.
    var glyph: String {
        switch kind {
        case .cuisine: Cuisine(rawValue: value)?.emoji ?? "🍽️"
        case .recipe, .custom: "🍽️"
        }
    }
}
