import ComposableArchitecture
import SwiftUI

public struct MoviesView: View {
    @Bindable var store: StoreOf<MoviesFeature>

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @LivePlace private var place

    /// Which custom list has its delete button out — one at a time, as the
    /// other stack-based lists in the app do.
    @State private var revealedListID: MovieListID?

    public init(store: StoreOf<MoviesFeature>) {
        self.store = store
    }

    /// "What should we watch?" — the swipe game, at the top of the films it
    /// picks from. It used to live only at the bottom of the Home tab, a long
    /// way from any film.
    private var movieNightCard: some View {
        Button { store.send(.movieNightTapped) } label: {
            HStack(spacing: 16) {
                Image(systemName: "popcorn.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(theme.gradient, in: .rect(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.homeMinigamesWatchTitle).font(.headline)
                    Text(L10n.homeMinigamesWatchDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.accessory)
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .glassCard(interactive: true)
        .accessibilityIdentifier("MovieNightCard")
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                if place != nil {
                    MovieNightRow(round: store.round, finished: store.finishedCount)
                        .padding(.bottom, 12 - Metrics.sectionSpacing)
                }
                if store.isLoading {
                    SkeletonList(rows: 3, height: 76)
                        .padding(.horizontal, Metrics.screenPadding)
                } else {
                    if !store.isSearching {
                        Group {
                            if place == nil {
                                movieNightCard
                            } else {
                                MovieNightHero(
                                    isOpen: store.round?.isOpen == true,
                                    filmsLeft: store.filmsLeft,
                                    finished: store.finishedCount,
                                    posters: store.roundPosters.isEmpty ? store.latestPosters : store.roundPosters
                                ) { store.send(.movieNightTapped) }
                            }
                        }
                        .padding(.horizontal, Metrics.screenPadding)
                    }
                    presetSection
                    // While searching, "no watchlists of your own yet" would
                    // be a wrong answer to a question about a name.
                    if !store.isSearching || !store.customLists.isEmpty {
                        customSection
                    }
                    if store.isSearching, store.presets.isEmpty, store.customLists.isEmpty {
                        EmptyStateView(
                            title: L10n.commonSearchEmptyTitle,
                            message: L10n.commonSearchEmptyMessage,
                            symbol: "magnifyingglass"
                        )
                        .padding(.top, 24)
                    }
                }
            }
            .padding(.top, place == nil ? Metrics.stackSpacing : 0)
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .background(Backdrop(tint: theme.accent))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(L10n.movieListsTitle))
        .navigationBarTitleDisplayMode(.inline)
        .segmentToolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { store.send(.createListTapped) } label: {
                    Image(systemName: "plus").barAddInk()
                }
                .accessibilityLabel(Text(L10n.moviesNewListTitle))
                .proLocked(.customMovieLists, placement: .inset)
            }
        }
        // After the toolbar so the search is first in the bar, the add last.
        .segmentSearchable(text: $store.searchText, prompt: Text(L10n.movieListsSearchPlaceholder))
        .task { await store.send(.task).finish() }
        // Live only while this segment is on show, again for a new round.
        .segmentTask(id: store.round.map { "\($0.id.rawValue) \($0.isOpen)" }) { await store.send(.watchRound).finish() }
        .navigationDestination(item: $store.scope(
            state: \.destination?.list, action: \.destination.list
        )) { MovieListView(store: $0) }
        .hostedSheet(item: $store.scope(
            state: \.destination?.createList, action: \.destination.createList
        )) { CreateMovieListSheet(store: $0) }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(Motion.spring, value: store.lists)
    }

    @ViewBuilder
    private var presetSection: some View {
        if !store.presets.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                SectionHeader(L10n.movieListsQuickCollections, symbol: "sparkles")
                    .padding(.horizontal, Metrics.screenPadding)
                if place != nil {
                    shelf(store.presets, canDelete: false, tones: 0)
                } else {
                GlassList {
                    ForEach(Array(store.presets.enumerated()), id: \.element.id) { index, list in
                        ListRow(
                            list: list,
                            canDelete: false,
                            revealedID: $revealedListID
                        ) {
                            store.send(.listTapped(list))
                        } onDelete: {}
                            .appearInPlace(index)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                }
            }
        }
    }

    /// Watchlists as sheets two to a row, each with two of its films.
    private func shelf(_ lists: [MovieList], canDelete: Bool, tones: Int) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                count: typeSize.isAccessibilitySize ? 1 : 2
            ),
            spacing: 12
        ) {
            ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                let card = WatchlistCard(
                    list: list,
                    posters: store.covers[list.id] ?? [],
                    count: store.counts[list.id] ?? 0,
                    tone: .turn(index + index / 2 + tones + 1)
                ) { store.send(.listTapped(list)) }
                Group {
                    if canDelete {
                        SwipeToDelete(
                            cornerRadius: Metrics.cardRadius,
                            isRevealed: Binding(
                                get: { revealedListID == list.id },
                                set: { revealedListID = $0 ? list.id : nil }
                            ),
                            onDelete: { store.send(.deleteListTapped(list.id)) }
                        ) { card }
                    } else {
                        card
                    }
                }
                .appearInPlace(index)
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    private var customSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.movieListsCustomLists, symbol: "list.star")
                .padding(.horizontal, Metrics.screenPadding)

            if store.customLists.isEmpty {
                EmptyStateView(
                    title: L10n.movieListsNoCustomLists,
                    message: L10n.movieListsNoCustomListsSubtitle,
                    symbol: "list.star",
                    action: .init(title: L10n.movieListsCreateFirstList) {
                        store.send(.createListTapped)
                    }
                )
                .padding(.vertical, 24)
            } else if place != nil {
                shelf(store.customLists, canDelete: true, tones: 2)
            } else {
                GlassList {
                    ForEach(Array(store.customLists.enumerated()), id: \.element.id) { index, list in
                        ListRow(
                            list: list,
                            canDelete: true,
                            revealedID: $revealedListID
                        ) {
                            store.send(.listTapped(list))
                        } onDelete: {
                            store.send(.deleteListTapped(list.id))
                        }
                        .appearInPlace(index)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
            }
        }
    }
}

private struct ListRow: View {
    let list: MovieList
    let canDelete: Bool
    @Binding var revealedID: MovieListID?
    let action: () -> Void
    let onDelete: () -> Void

    /// A deletable row carries `SwipeToDelete`; `.swipeActions` used to sit
    /// here and did nothing at all, because it is a `List` modifier and these
    /// rows are in a `LazyVStack`. A preset list cannot be deleted, so it stays
    /// a plain button and keeps its press feedback.
    @ViewBuilder
    var body: some View {
        if canDelete {
            SwipeToDelete(
                cornerRadius: Metrics.cardRadius,
                isRevealed: Binding(
                    get: { revealedID == list.id },
                    set: { revealedID = $0 ? list.id : nil }
                ),
                onDelete: onDelete
            ) {
                // Not a `Button`: inside the swipe a button holds the touch on
                // the way down while it decides what the press is, so neither
                // the scroll nor the swipe could start on a row. A tap gesture
                // fails the instant the finger moves.
                card(interactive: false)
                    .onTapGesture(perform: action)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, action)
            }
        } else {
            Button(action: action) { card(interactive: true) }
                .buttonStyle(.pressable)
        }
    }

    /// Interactive glass leans toward the finger, which means tracking it — one
    /// more claim on a touch the scroll pan and the swipe are already sharing.
    /// A preset row has no swipe, so it keeps the lean; a deletable one does
    /// not. Finance and Issues carry the same note on their rows.
    private func card(interactive: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: list.kind.symbol)
                .font(.title3)
                .foregroundStyle(list.kind.tint)
                .frame(width: 44, height: 44)
                .background(list.kind.tint.opacity(0.14), in: .rect(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(list.displayName).font(.headline).foregroundStyle(.primary)
                if let summary = list.displaySummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.accessory)
            }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .glassCard(interactive: interactive)
    }
}

struct MovieListView: View {
    @Bindable var store: StoreOf<MovieListFeature>

    @Environment(\.theme) private var theme

    private let poster = CGSize(width: 104, height: 156)

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                header
                savedMovies
            }
            .padding(.top, Metrics.stackSpacing)
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .background(Backdrop(tint: theme.accent))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(store.list.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { store.send(.addMoviesTapped) } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text(L10n.movieListDetailAddMovies))
                .proLocked(if: store.list.kind == .custom ? .customMovieLists : nil, placement: .inset)
            }
        }
        .task { await store.send(.task).finish() }
        .hostedSheet(isPresented: Binding(
            get: { store.isSearchPresented },
            set: { if !$0 { store.send(.searchDismissed) } }
        )) {
            AddMoviesSheet(store: store, poster: poster)
        }
        .hostedSheet(item: $store.scope(state: \.detail, action: \.detail)) {
            MovieInfoSheet(store: $0)
        }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(Motion.spring, value: store.movies)
    }

    /// What the list is and how big it is — the old detail screen led with this.
    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: store.list.kind.symbol)
                .font(.title2)
                .foregroundStyle(store.list.kind.tint)
                .frame(width: 52, height: 52)
                .background(
                    store.list.kind.tint.opacity(0.14),
                    in: .rect(cornerRadius: 14, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(store.list.displayName).font(.headline)
                if let summary = store.list.displaySummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 1) {
                AnimatedNumber(store.movies.count)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                Text(L10n.movieListsMoviesCount)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .padding(Metrics.cardPadding)
        .glassCard()
        .padding(.horizontal, Metrics.screenPadding)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var savedMovies: some View {
        if store.isLoading {
            SkeletonList(rows: 3, height: 84)
                .padding(.horizontal, Metrics.screenPadding)
        } else if store.movies.isEmpty {
            EmptyStateView(
                title: L10n.movieListDetailNoMovies,
                message: L10n.moviesEmptyListMessage,
                symbol: "film",
                action: .init(title: L10n.movieListDetailAddMovies) {
                    store.send(.addMoviesTapped)
                }
            )
            .padding(.top, 40)
        } else {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: poster.width), spacing: Metrics.stackSpacing)],
                spacing: Metrics.sectionSpacing
            ) {
                ForEach(Array(store.movies.enumerated()), id: \.element.id) { index, stored in
                    PosterCard(
                        title: stored.title,
                        year: stored.year,
                        url: stored.posterURL(width: .w342),
                        size: poster,
                        isSaved: true
                    ) {}
                    .onTapGesture { store.send(.movieTapped(stored)) }
                    .contextMenu {
                        Button(role: .destructive) {
                            store.send(.removeTapped(stored.id))
                        } label: {
                            Label { Text(L10n.commonRemove) } icon: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                    // Only the first screenful staggers: a lazy poster appears
                    // when it is scrolled to, and the fortieth waiting out its
                    // capped delay read as the grid lagging behind the finger.
                    .appear(index < 8 ? index : 0)
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
        }
    }
}

/// Search, in its own sheet, so the list screen stays a collection.
struct AddMoviesSheet: View {
    @Bindable var store: StoreOf<MovieListFeature>
    let poster: CGSize

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                if store.isSearching && store.results.isEmpty {
                    SkeletonList(rows: 3, height: poster.height)
                        .padding(.horizontal, Metrics.screenPadding)
                } else if store.results.isEmpty {
                    EmptyStateView(
                        title: L10n.moviesSearchPrompt,
                        symbol: "magnifyingglass"
                    )
                    .padding(.top, 60)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: poster.width), spacing: Metrics.stackSpacing)],
                        spacing: Metrics.sectionSpacing
                    ) {
                        ForEach(store.results) { movie in
                            PosterCard(
                                title: movie.title,
                                year: movie.year,
                                url: movie.posterURL(width: .w342),
                                size: poster,
                                isSaved: store.savedIDs.contains(movie.id)
                            ) { store.send(.addTapped(movie)) }
                        }
                    }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.bottom, Metrics.sectionSpacing)
                }
            }
            .background(Backdrop(tint: theme.accent))
            .searchable(
                text: Binding(
                    get: { store.searchText },
                    set: { store.send(.searchChanged($0)) }
                ),
                prompt: Text(L10n.movieListsSearchPlaceholder)
            )
            .navigationTitle(Text(L10n.movieListDetailAddMovies))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(L10n.commonDone) }
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// Poster, plot, cast — fetched when the sheet opens.
/// One list, as a toggle. Deliberately not `Chip`: this one carries the list's
/// own symbol and tint, and has a third state — a write in flight — that a
/// filter pill has no use for.
private struct ListChip: View {
    let list: MovieList
    let isSaved: Bool
    let isBusy: Bool
    let action: () -> Void

    /// Your own taps. The tick keys on these rather than on `isSaved`, which
    /// also flips when somebody else files the film from their phone.
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: isSaved ? "checkmark" : list.kind.symbol)
                        .font(.caption.weight(.semibold))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(list.displayName).font(.subheadline.weight(.medium)).lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSaved ? Color.primary : Color.primary)
            .background {
                if isSaved { Capsule().fill(list.kind.tint.opacity(0.3)) }
            }
            .glassEffect(isSaved ? .identity : .regular.interactive(), in: .capsule)
            // An unselected chip draws no background, so without a content
            // shape only the label glyphs are tappable.
            .contentShape(.capsule)
        }
        .buttonStyle(.pressableQuiet)
        .disabled(isBusy)
        .animation(Motion.spring, value: isSaved)
        .sensoryFeedback(.selection, trigger: taps)
        .accessibilityAddTraits(isSaved ? [.isSelected, .isButton] : .isButton)
    }
}

struct MovieInfoSheet: View {
    @Bindable var store: StoreOf<MovieInfoFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                    RemoteImage(
                        url: store.movie.posterURL(width: .w500),
                        targetSize: CGSize(width: 200, height: 300)
                    )
                    .frame(width: 200, height: 300)
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .appear(0)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.movie.title)
                            .font(.title2.weight(.bold))
                        if let year = store.movie.year {
                            Text(year, format: .number.grouping(.never))
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                    .appear(1)

                    saveRow.appear(2)

                    if let extras = store.extras {
                        facts(extras).appear(3)
                        if let plot = extras.plot, !plot.isEmpty {
                            Text(plot).font(.callout).appear(4)
                        }
                        if !extras.cast.isEmpty {
                            castRow(extras).appear(5)
                        }
                    } else if store.isLoading {
                        SkeletonList(rows: 2, height: 56)
                    }
                }
                .padding(Metrics.screenPadding)
                .padding(.bottom, Metrics.sectionSpacing)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.moviesDetailTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(L10n.commonDone) }
                }
            }
            .task { await store.send(.task).finish() }
            .alert($store.scope(state: \.alert, action: \.alert))
        }
        .presentationDetents([.large])
    }

    /// Where the household keeps this film.
    ///
    /// The whole point of the sheet being reachable from a poll: agreeing on a
    /// film and then having to go and search for it again to save it was the
    /// gap. Each chip toggles — tap to file it, tap again to take it off — and
    /// the state comes from the live `movies:byHome` subscription, so a list
    /// filled on someone else's phone is already ticked here.
    @ViewBuilder
    private var saveRow: some View {
        if !store.orderedLists.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                SectionHeader(L10n.moviesSaveToList, symbol: "bookmark")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(store.orderedLists) { list in
                            ListChip(
                                list: list,
                                isSaved: store.state.isSaved(in: list),
                                isBusy: store.state.isBusy(list)
                            ) {
                                store.send(.listToggled(list))
                            }
                            // Taking a film off a custom list stays free, so
                            // only adding is locked; Plus sees the mark either way.
                            .proLocked(
                                if: list.kind == .custom ? .customMovieLists : nil,
                                gated: !store.state.isSaved(in: list)
                            )
                        }
                    }
                    // Room for the Plus badge that hangs off a chip's corner,
                    // which a scroll view would otherwise cut.
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                }
                .scrollClipDisabled()
                .scrollIndicators(.hidden)
            }
        }
    }

    private func facts(_ extras: MovieExtras) -> some View {
        GlassGroup {
            HStack(spacing: Metrics.stackSpacing) {
                if let rating = extras.rating {
                    fact("star.fill", String(format: "%.1f", rating), L10n.moviesDetailRating)
                }
                if let runtime = extras.runtimeMinutes {
                    fact("clock", "\(runtime)m", L10n.moviesDetailRuntime)
                }
                if let director = extras.directors.first {
                    fact("megaphone", director, L10n.moviesDetailDirector)
                }
            }
        }
    }

    private func fact(_ symbol: String, _ value: String, _ label: LocalizedStringResource) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.callout).foregroundStyle(.accentText)
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondaryText).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }

    private func castRow(_ extras: MovieExtras) -> some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.moviesDetailCast, symbol: "person.2")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(extras.cast) { member in
                        VStack(spacing: 6) {
                            RemoteImage(
                                url: member.profileURL,
                                targetSize: CGSize(width: 62, height: 62)
                            )
                            .frame(width: 62, height: 62)
                            .clipShape(.circle)
                            Text(member.name)
                                .font(.caption)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                        }
                        .frame(width: 72)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// A poster with its title underneath. Requests the poster at the size it is
/// actually drawn, rather than TMDb's `w500` for every thumbnail.
struct PosterCard: View {
    let title: String
    let year: Int?
    let url: URL?
    let size: CGSize
    let isSaved: Bool
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RemoteImage(url: url, targetSize: size)
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if isSaved {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.white, Palette.success)
                            .padding(6)
                    } else {
                        Button(action: onAdd) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.5))
                        }
                        .buttonStyle(.pressable)
                        .padding(6)
                        .accessibilityLabel(Text(L10n.moviesAddToList))
                    }
                }

            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let year {
                Text(year, format: .number.grouping(.never))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .frame(width: size.width, alignment: .leading)
    }
}

struct CreateMovieListSheet: View {
    @Bindable var store: StoreOf<CreateMovieListFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop(tint: theme.accent)
                VStack(spacing: Metrics.stackSpacing) {
                    GlassTextField(
                        L10n.moviesListNameLabel,
                        text: $store.name,
                        symbol: "list.star",
                        error: store.inlineError.map { LocalizedStringResource(stringLiteral: $0) }
                    )
                    GlassTextField(
                        L10n.recipesComposeSummaryLabel,
                        text: $store.summary,
                        symbol: "text.alignleft"
                    )
                    PrimaryButton(L10n.commonSave, isLoading: store.isSubmitting) {
                        store.send(.submitTapped)
                    }
                    .disabled(!store.canSubmit)
                    Spacer(minLength: 0)
                }
                .padding(Metrics.screenPadding)
            }
            .navigationTitle(Text(L10n.moviesNewListTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
            }
        }
        .presentationDetents([.height(320)])
        .presentationBackground(.regularMaterial)
    }
}

/// The living room at the top: the lamp is on while a round is open, a mug per
/// person who has finished swiping, and popcorn when the house agrees.
private struct MovieNightRow: View {
    let round: Poll?
    let finished: Int

    var body: some View {
        PlaceScenery(MovieNightScenery.self, model: MovieNightScenery.Model(
            isLampLit: round != nil,
            finished: max(finished, round?.finishedIDs?.count ?? 0),
            isMatched: round?.isDecided == true && round?.result != nil
        ))
    }
}
