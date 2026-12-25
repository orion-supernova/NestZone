import ComposableArchitecture
import SwiftUI

// The sheets of paper under the care tiles: growing up, what the house did,
// what would make it cosy, the garden, and the ways in.

/// A card in the room: paper on the coloured ground, as on Today, and glass on
/// the plain one.
struct RoomCard: ViewModifier {
    var tone: PaperTone = .plain
    var cornerRadius: CGFloat = Metrics.cardRadius
    @Shared(.placesInColour) private var inColour: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if inColour {
            content
                .environment(\.paperTone, tone)
                .background(tone.fill, in: .rect(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content.glassCard()
        }
    }
}

/// Five pictures of this one at five of its stages, with the way it has come;
/// or the vote while the house has not chosen.
struct GrowingSection: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !store.isUndecided, let look = store.look {
                Text(L10n.nestieGrowingUp)
                    .displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                StageStrip(look: look, stage: store.stage, progress: store.progress, isPet: store.isPet, colourway: look.colour ?? 0)
            }
            CardFooter(store: store)
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(RoomCard())
    }
}

private struct StageStrip: View, Equatable {
    let look: Companion
    let stage: Int
    let progress: Double
    let isPet: Bool
    let colourway: Int
    @Environment(\.theme) private var theme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.look == rhs.look && lhs.stage == rhs.stage && lhs.progress == rhs.progress && lhs.colourway == rhs.colourway
    }

    var body: some View {
        let stages = isPet ? CompanionMath.petStages : CompanionMath.plantStages
        let shown = StageSeen.strip(count: stages.count)
        let current = shown.lastIndex { $0 <= stage } ?? 0
        let noon = Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date()
        HStack(alignment: .top, spacing: 6) {
            ForEach(shown.indices, id: \.self) { slot in
                let index = shown[slot]
                VStack(spacing: 6) {
                    ScenePortrait(
                        companion: look, progress: index == stages.count - 1 ? 0.97 : stages[index] + 0.04,
                        mood: .content, stage: index, now: noon, colourway: colourway
                    )
                    .frame(height: 118)
                    .frame(height: 86, alignment: .bottom)
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay {
                        if slot == current {
                            RoundedRectangle(cornerRadius: 14).strokeBorder(theme.accent, lineWidth: 3)
                        }
                    }
                    .opacity(slot <= current ? 1 : 0.4)
                }
                .frame(maxWidth: .infinity)
            }
        }
        // The bar under it says the same in words.
        .accessibilityHidden(true)
    }
}

/// "Raised by the house": the last few things, and whose they were.
struct RaisedSection: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        if !store.recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.memberCount > 1 ? L10n.nestieRaisedByHouse : L10n.nestieRaisedByYou)
                    .displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                ForEach(store.recent, id: \.self) { event in
                    row(event)
                }
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(RoomCard(tone: .sun))
        }
    }

    private func row(_ event: HouseEvent) -> some View {
        // Who did it, wherever the row knows: a plan has a planner too.
        let person = store.people.first { $0.id == event.by }
        return HStack(spacing: 10) {
            if let person {
                Avatar(user: person, size: 28, viewable: false)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "house.fill")
                    .foregroundStyle(.accentText)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(NestieWords.moment(event.kind, name: person?.name))
                    .font(.subheadline)
                Text(event.at, format: .relative(presentation: .named).locale(L10n.locale))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The four decorations nearest to being had, each leading to the purchase
/// card, which asks as it always does.
struct CosySection: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let picks = picks
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.nestieMakeCosy)
                .displayFont(.title3)
                .accessibilityAddTraits(.isHeader)
            if !picks.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 8) {
                    ForEach(picks) { pick in
                        tile(pick.item, pick.price)
                    }
                }
            }
            Button { store.send(.shopTapped) } label: {
                Text(L10n.nestieWholeShop)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.accentText)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(RoomCard())
        .task(id: picks.map(\.item)) {
            let big = typeSize.isAccessibilitySize
            await StillCache.warm(picks.map { pick in
                let portrait = DecorPortrait(decor: .item(pick.item))
                return (portrait.still(big: big), AnyView(portrait))
            })
        }
    }

    private var picks: [CosyPick] {
        let shop = store.shop
        let isPet = store.isPet
        let offers: [CosyPick] = DecorItem.onShelf.compactMap { item in
            // A pet has no pot and no branches to hang things on.
            guard !(isPet && (item.kind == .pot || item.kind == .tree)), let price = shop.standing(of: .decor(item)).price else { return nil }
            return CosyPick(item: item, price: price)
        }
        return CosyPicks.nearest(offers, house: store.house)
    }

    private func tile(_ item: DecorItem, _ price: Price) -> some View {
        Button {
            store.send(.shopTapped)
            store.send(.itemTapped(.decor(item)), animation: ShopMotion.cardIn)
        } label: {
            HStack(spacing: 10) {
                DecorPortrait(decor: .item(item)).tile(big: typeSize.isAccessibilitySize)
                    .frame(width: 56, height: 56)
                    .background(Palette.inset)
                    .clipShape(.rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.footnote.weight(.bold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Amount(price.currency, price.amount)
                        .font(.footnote)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(Palette.inset, in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("Cosy.\(item.rawValue)")
    }
}

/// The ones the house has raised, standing in a row under their names.
struct GardenSection: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        let house = store.house
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.nestieYourGarden)
                    .displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if house.albumCount > 0 {
                    Text(L10n.nestieRaisedCount(house.albumCount))
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            }
            if house.albumCount == 0 {
                Text(L10n.nestieGardenEmpty)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .bottom, spacing: 10) {
                        ForEach(house.album.reversed()) { graduate in
                            Button { store.send(.albumTapped) } label: {
                                VStack(spacing: 4) {
                                    SpeciesPortrait(species: graduate.species, seed: graduate.seed, mood: .content, colourway: graduate.colour ?? 0)
                                        .frame(width: 96, height: 104)
                                        .clipShape(.rect(cornerRadius: 14))
                                        .accessibilityHidden(true)
                                    (graduate.name.map { Text(verbatim: $0) } ?? Text(graduate.species.title))
                                        .font(.footnote.weight(.bold))
                                        .lineLimit(1)
                                }
                                .frame(width: 96)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .frame(height: 132)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(RoomCard(tone: .sky))
    }
}

/// Decorate, the album and the holidays.
struct RoomWays: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))) {
            way(L10n.companionDecorate, "paintbrush.pointed.fill") { store.send(.decorateTapped) }
            way(L10n.companionAlbum, "book.closed.fill") { store.send(.albumTapped) }
            way(L10n.companionHolidays, "calendar") { store.send(.holidaysTapped) }
        }
        #if DEBUG
        Button { store.send(.labTapped) } label: {
            Label { Text(verbatim: "Lab") } icon: { Image(systemName: "flask.fill") }
                .frame(minHeight: Metrics.minTapTarget)
        }
        .buttonStyle(.plain)
        #endif
    }

    private func way(_ title: LocalizedStringResource, _ symbol: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.accentText)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .oneLineUnlessAccessibility()
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .modifier(RoomCard(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }
}
