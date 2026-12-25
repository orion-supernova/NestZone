import ComposableArchitecture
import SwiftUI

/// Tonight and movie night as two tall pictures side by side: red paper with
/// the dish turning in and steaming, plum paper with a fan of real posters.
struct TodayTiles: View {
    let store: StoreOf<HomeFeature>
    let showsTonight: Bool
    let showsMovie: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At large type the pictures give way to the words, one above another.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if showsTonight {
                TonightTile(store: store)
            }
            if showsMovie {
                MovieTile(
                    posters: store.posters,
                    filmsLeft: store.filmsLeft,
                    isOpen: store.roundID != nil || store.movieRoundIsOpen,
                    isAlone: !showsTonight
                ) { store.send(.delegate(.openMovieNight)) }
            }
        }
    }
}

/// The height both tiles share, and their corners.
private enum Tile {
    static let height: CGFloat = 206
    static let radius: CGFloat = 28
}

extension EnvironmentValues {
    /// A tile is being held: its picture answers.
    @Entry fileprivate var isTilePressed = false
}

private struct TileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.isTilePressed, configuration.isPressed)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// The paper a tile is cut from, with its words at the foot.
private struct TileFace<Art: View>: View {
    let field: Color
    let kicker: LocalizedStringResource?
    let title: Text
    var pill: LocalizedStringResource?
    @ViewBuilder let art: Art
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            if let kicker {
                Text(kicker).font(.footnote.weight(.semibold))
            }
            title
                .displayFont(.title3)
                .lineLimit(large ? 4 : 3)
                .minimumScaleFactor(0.85)
            if let pill {
                // Room for the button laid over the tile, as tall as it is at
                // whatever size the type is.
                UsePill(label: pill)
                    .padding(.top, 6)
                    .hidden()
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: large ? nil : Tile.height)
        .frame(minHeight: large ? 96 : nil)
        .background(alignment: .topTrailing) {
            if !large { art.accessibilityHidden(true) }
        }
        .background(field)
        .clipShape(.rect(cornerRadius: Tile.radius, style: .continuous))
        .contentShape(.rect(cornerRadius: Tile.radius, style: .continuous))
    }
}

private struct UsePill: View {
    let label: LocalizedStringResource

    var body: some View {
        Text(label)
            .font(.footnote.weight(.bold))
            .foregroundStyle(PlacePalette.redField)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(.white, in: .capsule)
            .contentShape(.capsule)
    }
}

// MARK: - Tonight

private struct TonightTile: View {
    let store: StoreOf<HomeFeature>

    var body: some View {
        if let plan = store.tonight {
            planned(plan)
        } else if let occurrence = store.dinnerSuggestion {
            suggested(occurrence)
        } else {
            Button { store.send(.delegate(.decideDinner)) } label: {
                TileFace(field: PlacePalette.redField, kicker: L10n.todayTonight, title: Text(L10n.dinnerEmptyTitle)) {
                    DishArt(name: String(localized: L10n.dinnerEmptyTitle), recipe: nil)
                }
            }
            .buttonStyle(TileStyle())
        }
    }

    private func planned(_ plan: MealPlan) -> some View {
        let name = plan.dockHeadline
        return Button {
            if let recipe = plan.recipe {
                store.send(.delegate(.openRecipe(recipe)))
            } else {
                store.send(.delegate(.decideDinner))
            }
        } label: {
            TileFace(field: PlacePalette.redField, kicker: L10n.todayTonight, title: Text(verbatim: name)) {
                DishArt(name: name, recipe: plan.recipe)
            }
        }
        .buttonStyle(TileStyle())
        // The occasion this dinner belongs to, or the offer to make one.
        .overlay(alignment: .topLeading) {
            if let event = plan.event {
                corner(event.kind.symbol, label: L10n.homeTonightPartOf(event.title)) {
                    store.send(.delegate(.openEventID(event.id, CalendarDay(MealDate.date(plan.date) ?? store.now))))
                }
            } else if plan.kind == .cook {
                corner("party.popper", label: L10n.dinnerMakeAnEveningOfIt) {
                    store.send(.delegate(.makeOccasion))
                }
            }
        }
        // A recipe opens its page; changing the plan is one tap further in.
        .contextMenu {
            Button { store.send(.delegate(.decideDinner)) } label: {
                Label { Text(L10n.homeDinnerFromEventOther) } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
            }
        }
    }

    /// The calendar has a menu for today: an offer, never taken by a stray tap.
    private func suggested(_ occurrence: EventOccurrence) -> some View {
        Button { store.send(.delegate(.decideDinner)) } label: {
            TileFace(
                field: PlacePalette.redField,
                kicker: L10n.todayTonight,
                title: Text(verbatim: occurrence.title),
                pill: L10n.todayUseMenu
            ) {
                DishArt(name: occurrence.title, recipe: nil)
            }
        }
        .buttonStyle(TileStyle())
        .overlay(alignment: .bottomLeading) {
            Button { store.send(.delegate(.acceptDinnerSuggestion)) } label: {
                UsePill(label: L10n.todayUseMenu)
            }
            .buttonStyle(.pressable)
            // The tile's own inset, so it sits exactly over its reserve.
            .padding(16)
        }
    }

    private func corner(
        _ symbol: String,
        label: LocalizedStringResource,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(PlacePalette.redField)
                .frame(width: 34, height: 34)
                .background(.white, in: .circle)
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(.circle)
        }
        .buttonStyle(.pressable)
        .padding(6)
        .accessibilityLabel(Text(label))
    }
}

/// Tonight's dish: its photograph when it has one, else its plate, turning
/// slowly as it comes in, with steam over it.
private struct DishArt: View {
    let name: String
    let recipe: Recipe?
    @State private var turned = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTilePressed) private var isPressed

    var body: some View {
        ZStack {
            if let recipe, recipe.imageURL != nil || BundledPhotos.photo(for: recipe) != nil {
                RecipeArt(recipe: recipe, size: CGSize(width: 138, height: 138))
                    .frame(width: 138, height: 138)
                    .clipShape(.circle)
                    .overlay { Circle().strokeBorder(.white, lineWidth: 5) }
            } else {
                (recipe.map(PlateArt.init(recipe:)) ?? PlateArt(name: name))
                    .frame(width: 138, height: 138)
            }
        }
        .rotationEffect(.degrees(reduceMotion ? 0 : (turned ? 0 : -150) + (isPressed ? 28 : 0)))
        .animation(.spring(duration: 0.5, bounce: 0.5), value: isPressed)
        .overlay(alignment: .top) {
            AmbientCanvas(space: CGSize(width: 70, height: 56)) { context, time in
                context.homeSteam(35, 48, time: time, rise: 34, spread: 14, isDark: false)
            }
            .frame(width: 70)
            .offset(y: 6)
            .allowsHitTesting(false)
        }
        .offset(x: 20, y: -18)
        .onAppear {
            withAnimation(.spring(duration: 1.6, bounce: 0.2)) { turned = true }
        }
    }
}

// MARK: - Movie night

private struct MovieTile: View {
    let posters: [URL]
    let filmsLeft: Int?
    let isOpen: Bool
    /// The whole width to itself: the posters are held bigger.
    let isAlone: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            TileFace(field: PlacePalette.plumField, kicker: kicker, title: Text(L10n.homeMinigamesWatchTitle)) {
                if posters.isEmpty {
                    PopcornArt()
                        .scaleEffect(isAlone ? 1.3 : 1, anchor: .topTrailing)
                } else {
                    TileFan(posters: posters)
                        .scaleEffect(isAlone ? 1.45 : 1, anchor: .topTrailing)
                        .padding(.trailing, isAlone ? 26 : 0)
                }
            }
        }
        .buttonStyle(TileStyle())
        .accessibilityIdentifier("MovieNightTile")
    }

    private var kicker: LocalizedStringResource {
        if let filmsLeft {
            return filmsLeft > 0 ? L10n.todayFilmsLeft(filmsLeft) : L10n.todaySeeMatches
        }
        return isOpen ? L10n.homeMovieRoundOpen : L10n.todayPickTogether
    }
}

/// Up to three posters held like cards. They fan out as the tile arrives, and
/// further while it is held.
private struct TileFan: View {
    let posters: [URL]
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTilePressed) private var isPressed

    private static let size = CGSize(width: 72, height: 106)

    var body: some View {
        let spread: Double = reduceMotion ? 1 : (open ? (isPressed ? 1.8 : 1) : 0)
        let middle = Double(posters.count - 1) / 2
        ZStack {
            ForEach(Array(posters.enumerated()), id: \.element) { index, url in
                let place = Double(index) - middle
                RemoteImage(url: url, targetSize: Self.size, persistence: .session) {
                    Rectangle().fill(.white.opacity(0.18))
                }
                .frame(width: Self.size.width, height: Self.size.height)
                .clipShape(.rect(cornerRadius: 9, style: .continuous))
                .rotationEffect(.degrees(place * 12 * spread), anchor: .bottom)
                .offset(x: place * 24 * spread, y: abs(place) * 5 * spread)
            }
        }
        .frame(width: 140, height: Self.size.height)
        .padding(.top, 16)
        .padding(.trailing, 8)
        .animation(.spring(duration: 0.5, bounce: 0.45), value: isPressed)
        .onAppear {
            withAnimation(.spring(duration: 0.9, bounce: 0.35).delay(0.2)) { open = true }
        }
    }
}

private enum Popcorn {
    static let kernel = HomeTone(0xFFF1C4)
    static let bucket = HomeTone(0xC93F29)
    static let stripe = HomeTone(0xFFF8EC)
    static let tub = Path { p in
        p.move(to: CGPoint(x: 38, y: 66))
        p.addLine(to: CGPoint(x: 102, y: 66))
        p.addLine(to: CGPoint(x: 92, y: 118))
        p.addLine(to: CGPoint(x: 48, y: 118))
        p.closeSubpath()
    }
}

/// No films yet: a bucket of popcorn that keeps popping.
private struct PopcornArt: View {
    @Environment(\.isTilePressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AmbientCanvas(space: CGSize(width: 140, height: 124)) { context, time in
            for index in 0..<9 {
                let x = 44 + CGFloat(index % 5) * 13 + (index > 4 ? 6 : 0)
                let y: CGFloat = index > 4 ? 52 : 64
                context.homeDot(x, y, 9, Popcorn.kernel(false))
            }
            // Three kernels in the air, each on its own clock.
            for index in 0..<3 {
                let turn = time / (1.7 + Double(index) * 0.45) + Double(index) * 0.37
                let age = turn - turn.rounded(.down)
                context.homeDot(
                    58 + CGFloat(index) * 17 + CGFloat(sin(Double(index) * 2.1 + age * 3)) * 8,
                    50 - CGFloat(sin(age * .pi)) * 34,
                    5.5,
                    Popcorn.kernel(false)
                )
            }
            context.fill(Popcorn.tub, with: Popcorn.bucket(false))
            for x in [52, 70, 88] as [CGFloat] {
                context.fill(Path(CGRect(x: x - 3, y: 68, width: 6, height: 48)), with: Popcorn.stripe(false))
            }
        }
        .frame(width: 140)
        .scaleEffect(isPressed && !reduceMotion ? 1.12 : 1, anchor: .bottom)
        .animation(.spring(duration: 0.4, bounce: 0.6), value: isPressed)
    }
}
