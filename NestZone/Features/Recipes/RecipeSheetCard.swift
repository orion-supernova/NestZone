import SwiftUI

/// A recipe as a small sheet of coloured paper with its plate, two to a row.
struct RecipeSheetCard: View {
    let recipe: Recipe
    let index: Int
    let showsOrigin: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// One for each tap, so the sheet tips and the plate turns as it opens.
    @State private var taps = 0

    var body: some View {
        let tone = PaperTone.turn(index)
        VStack(alignment: .leading, spacing: 8) {
            if !typeSize.isAccessibilitySize {
                RecipePlate(recipe: recipe)
                    .frame(width: 112, height: 112)
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(taps) * 36))
                    .animation(Motion.pop, value: taps)
                    .frame(maxWidth: .infinity)
            }
            Text(recipe.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            facts
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondaryText)
            if showsOrigin {
                RecipeOriginLabel(recipe: recipe)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tone.fill, in: .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        .environment(\.paperTone, tone)
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : taps) { [index] sheet, tip in
            sheet
                .rotationEffect(.degrees(tip * (index.isMultiple(of: 2) ? -3 : 3)))
                .scaleEffect(1 - tip * 0.04)
        } keyframes: { _ in
            SpringKeyframe(1, duration: 0.14)
            SpringKeyframe(0, duration: 0.4, spring: .bouncy)
        }
        .contentShape(.rect)
        // Not a `Button`: inside the swipe a button holds the touch on the way
        // down, and neither the scroll nor the swipe could start on a card.
        .onTapGesture {
            taps += 1
            action()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }

    private var facts: some View {
        HStack(spacing: 10) {
            if let minutes = recipe.totalMinutes {
                CardFact(symbol: "clock") { Text(L10n.recipesCardTimeFormat(minutes)) }
            }
            if let difficulty = recipe.difficulty {
                CardFact(symbol: "chart.bar") { Text(difficulty.title) }
            }
        }
    }
}

/// The dish on a plate: the photograph in a round of rim where there is one,
/// the drawn plate where there is not.
struct RecipePlate: View {
    let recipe: Recipe

    var body: some View {
        if recipe.imageURL != nil || BundledPhotos.photo(for: recipe) != nil {
            RecipeArt(recipe: recipe, size: CGSize(width: 112, height: 112))
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.circle)
                .overlay { Circle().strokeBorder(PlacePalette.paper, lineWidth: 5) }
                .background { Circle().fill(.black.opacity(0.16)).offset(x: 2, y: 4) }
        } else {
            PlateArt(name: recipe.title)
        }
    }
}
