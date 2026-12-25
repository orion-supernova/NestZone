import SwiftUI

/// Movie night, large: the fan of films, how many are left and who is done,
/// and the way in. In a place only; the plain look keeps its row.
struct MovieNightHero: View {
    let isOpen: Bool
    let filmsLeft: Int
    let finished: Int
    let posters: [URL]
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.homeMinigamesWatchTitle)
                        .displayFont(.title)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(PlacePalette.onFieldDim)
                        .contentTransition(.numericText())
                    Text(isOpen ? L10n.movienightKeepChoosing : L10n.movienightStart)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Self.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: Metrics.minTapTarget)
                        .background(PlacePalette.onField, in: .capsule)
                        .padding(.top, 6)
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(PlacePalette.onField)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("MovieNightCard")

            if !stacked {
                PosterFan(posters: posters)
                    .frame(width: 150)
            }
        }
        .padding(18)
        .background(PlacePalette.plumField)
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
    }

    private var line: String {
        guard isOpen else { return String(localized: L10n.homeMinigamesWatchDescription) }
        var parts = [String(localized: filmsLeft > 0 ? L10n.movienightLeftForYou(filmsLeft) : L10n.movienightWaiting)]
        if finished > 0 { parts.append(String(localized: L10n.movienightPeopleDone(finished))) }
        return parts.joined(separator: ". ")
    }

    private static let ink = Palette.adaptive("2A1730", "2A1730", "1A0D1F", "1A0D1F")
}

/// A watchlist as a sheet with two of its films tilted on it.
struct WatchlistCard: View {
    let list: MovieList
    let posters: [URL]
    let count: Int
    let tone: PaperTone
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var taps = 0

    private static let posterSize = CGSize(width: 62, height: 90)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !typeSize.isAccessibilitySize {
                ZStack {
                    poster(1).rotationEffect(.degrees(8 + tip)).offset(x: 22, y: 4)
                    poster(0).rotationEffect(.degrees(-6 - tip)).offset(x: -20)
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.posterSize.height + 14)
                .animation(reduceMotion ? nil : Motion.pop, value: taps)
                .accessibilityHidden(true)
            }
            Text(list.displayName)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2, reservesSpace: true)
            Text("\(count) \(Text(L10n.movieListsMoviesCount))")
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .contentTransition(.numericText(value: Double(count)))
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.fill, in: .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        .environment(\.paperTone, tone)
        .contentShape(.rect)
        // A tap gesture, not a `Button`: see `SwipeToDelete`'s rows.
        .onTapGesture {
            taps += 1
            action()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }

    /// The posters open a little further for each visit, and close again.
    private var tip: Double { taps.isMultiple(of: 2) ? 0 : 5 }

    private func poster(_ index: Int) -> some View {
        let fallback = Int(HomePaper.seed(list.id.rawValue) % UInt32(PaperPoster.count)) + index
        return Group {
            if index < posters.count {
                RemoteImage(url: posters[index], targetSize: Self.posterSize) { PaperPoster(index: fallback) }
            } else {
                PaperPoster(index: fallback)
            }
        }
        .frame(width: Self.posterSize.width, height: Self.posterSize.height)
        .clipShape(.rect(cornerRadius: 8, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.black.opacity(0.18)).offset(x: 2, y: 4)
        }
    }
}
