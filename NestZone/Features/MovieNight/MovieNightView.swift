import ComposableArchitecture
import SwiftUI

public struct MovieNightView: View {
    @Bindable var store: StoreOf<MovieNightFeature>

    @Environment(\.theme) private var theme

    /// The match being shown, if one is: the full moment or a quiet banner.
    @State private var moment: MatchMoment?
    /// The films the round had already agreed on when we last looked, so only
    /// a new one is a moment. Nil until the round's first delivery, which is
    /// what the screen opened on and not news.
    @State private var knownMatches: Set<String>?
    /// Bumped only when the match is yours to feel — see `matchesChanged`.
    @State private var matchFeel = 0
    /// When you last answered a card, so a match landing a moment later can be
    /// told apart from one somebody else's vote made.
    @State private var lastSwipeAt: Date?

    public init(store: StoreOf<MovieNightFeature>) {
        self.store = store
    }

    /// True while the deck is the screen.
    ///
    /// A swipe round is one big card, and it used to be squeezed into the
    /// middle third of the display: the tab bar drew an opaque slab across the
    /// bottom, the navigation bar drew one across the top, and the deck then
    /// sized itself inside whatever was left. Both bars stand down for the
    /// duration — the card runs full-bleed and its controls hover over it —
    /// and come straight back for the idle and results screens, which are
    /// ordinary pages and want their navigation.
    private var isImmersive: Bool {
        store.hasActivePoll && !store.isDeckFinished && !store.isLoading
            && !store.isStarting && !store.isAwaitingDeck
    }

    public var body: some View {
        content
            .background(Backdrop(tint: theme.accent))
            // Over the whole screen, deck or end-of-round grid alike: a match
            // is the house's, wherever you are in your own cards.
            .overlay { matchOverlay }
            // Not `.success`: the card that completed the match has just given one.
            .sensoryFeedback(.impact(weight: .heavy), trigger: matchFeel)
            .onAppear {
                if store.detail != nil { knownMatches = Set(store.matches.map(\.externalID)) }
            }
            .onChange(of: store.poll?.id) {
                knownMatches = nil
                moment = nil
            }
            .onChange(of: MatchWatch(isLoaded: store.detail != nil, ids: store.matches.map(\.externalID))) {
                matchesChanged($1)
            }
            .navigationTitle(Text(L10n.movienightTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isImmersive ? .hidden : .automatic, for: .tabBar)
            .toolbarBackgroundVisibility(isImmersive ? .hidden : .automatic, for: .navigationBar)
            .toolbar {
                if !store.hasActivePoll && !store.history.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button { store.send(.historyTapped) } label: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                        .tint(.primary)
                        .accessibilityLabel(Text(L10n.previousPollsTitle))
                    }
                }
                if store.hasActivePoll {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { store.send(.summaryTapped) } label: {
                                Label { Text(L10n.movienightMatchesTitle) } icon: {
                                    Image(systemName: "chart.bar")
                                }
                            }
                            Button { store.send(.historyTapped) } label: {
                                Label { Text(L10n.previousPollsTitle) } icon: {
                                    Image(systemName: "clock.arrow.circlepath")
                                }
                            }
                            if store.canEndRound {
                                Button(role: .destructive) { store.send(.endRoundTapped) } label: {
                                    Label { Text(L10n.movienightClosePoll) } icon: {
                                        Image(systemName: "stop.circle")
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .tint(.primary)
                    }
                }
            }
            .task { await store.send(.task).finish() }
            .hostedSheet(item: $store.scope(
                state: \.destination?.pickKind, action: \.destination.pickKind
            )) { PollKindSheet(store: $0, onStart: { query, title in
                store.send(.kindChosen(query, title: title))
            }) }
            .hostedSheet(item: $store.scope(
                state: \.destination?.summary, action: \.destination.summary
            )) { PollSummarySheet(store: $0) }
            .hostedSheet(item: $store.scope(
                state: \.destination?.history, action: \.destination.history
            )) { PollHistorySheet(store: $0) }
            .hostedSheet(item: $store.scope(
                state: \.destination?.movieInfo, action: \.destination.movieInfo
            )) { MovieInfoSheet(store: $0) }
            .alert($store.scope(state: \.alert, action: \.alert))
    }

    @ViewBuilder
    private var content: some View {
        if store.isLoading {
            LoadingView(message: L10n.commonLoading)
        } else if store.isStarting || store.isAwaitingDeck {
            // Building a round means a TMDb round trip and then a write, and
            // joining one means waiting for its candidates. Both used to land
            // on the end-of-round screen or a bare spinner; this is the shape
            // of what is coming.
            DeckSkeleton(message: L10n.movienightBuildingDeck)
        } else if !store.hasActivePoll {
            idle
        } else if store.isDeckFinished {
            finished
        } else {
            SwipeDeck(
                items: store.remaining,
                position: store.position,
                total: store.roundSize,
                canUndo: store.canUndo,
                style: Self.deckStyle,
                fullBleed: true,
                summary: { $0.label ?? "" },
                tint: { item, pixels in
                    guard let url = TMDbImageWidth.url(for: item.thumbnailURL, width: .w500) else { return nil }
                    return await PosterTint.tint(for: url, pixels: pixels)
                },
                card: { MovieDeckCard(item: $0, size: $1, facts: store.facts[$0.externalID]) },
                onSwipe: { item, isYes in swiped(item, isYes: isYes) },
                onOpen: { store.send(.movieTapped($0)) },
                onUndo: { store.send(.undoTapped) }
            )
            // The top three cards ask for their details, once each.
            .onChange(of: store.remaining.prefix(3).map(\.externalID), initial: true) { _, ids in
                store.send(.cardsShown(ids))
            }
        }
    }

    private static let deckStyle = DeckStyle(
        yesStamp: L10n.movienightStampYes,
        noStamp: L10n.movienightStampNo,
        yesLabel: L10n.movienightWouldWatch,
        noLabel: L10n.movienightPass,
        positionLabel: { L10n.movienightPositionLabel($0, $1) }
    )

    /// Your answer to a card.
    private func swiped(_ item: PollItem, isYes: Bool) {
        store.send(.swiped(item, isYes: isYes))
        lastSwipeAt = .now
    }

    /// A film the household has just agreed on.
    ///
    /// Only one that lands while the round is on screen: the first delivery
    /// is what the screen opened on, not a moment. Whoever's yes completed it
    /// gets the whole thing and the haptic; a match somebody else's vote made
    /// while you are mid-deck is a quiet banner, which does not take the card
    /// out of your hand; and once your own deck is done there is nothing to
    /// interrupt, so it is the whole moment for everyone, without the haptic,
    /// because a phone should not tap its owner's hand for somebody else's vote.
    private func matchesChanged(_ watch: MatchWatch) {
        guard watch.isLoaded else { return }
        let ids = Set(watch.ids)
        defer { knownMatches = ids }
        guard let known = knownMatches else { return }
        guard let fresh = store.matches.first(where: { !known.contains($0.externalID) }) else { return }
        let isOwn = lastSwipeAt.map { Date.now.timeIntervalSince($0) < 2 } ?? false
        if isOwn { matchFeel += 1 }
        withAnimation(Motion.arrive) {
            moment = MatchMoment(item: fresh, isQuiet: !isOwn && !store.isDeckFinished)
        }
    }

    @ViewBuilder
    private var matchOverlay: some View {
        if let moment {
            if moment.isQuiet {
                MatchBanner(item: moment.item) {
                    withAnimation(Motion.arrive) { self.moment = MatchMoment(item: moment.item, isQuiet: false) }
                } onExpire: {
                    withAnimation(Motion.exit) { self.moment = nil }
                }
                .id(moment.item.externalID)
                .padding(.top, 8)
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                    MatchReveal(
                        art: RemoteImage(
                            url: TMDbImageWidth.url(for: moment.item.thumbnailURL, width: .w500),
                            targetSize: Self.revealSize
                        ),
                        artSize: Self.revealSize,
                        title: moment.item.label ?? "",
                        actions: {
                            VStack(spacing: 10) {
                                PrimaryButton(L10n.deckMatchOpenFilm, symbol: "film") {
                                    store.send(.movieTapped(moment.item))
                                    withAnimation(Motion.exit) { self.moment = nil }
                                }
                                SecondaryButton(L10n.deckMatchKeepSwiping) {
                                    withAnimation(Motion.exit) { self.moment = nil }
                                }
                            }
                        }
                    )
                }
                .transition(.opacity)
            }
        }
    }

    private static let revealSize = CGSize(width: 210, height: 315)

    private var idle: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            Spacer(minLength: 0)

            Image(systemName: "popcorn.fill")
                .font(.system(size: 46))
                .foregroundStyle(.accentText)
                .frame(width: 108, height: 108)
                .glassEffect(.regular.tint(theme.accent.opacity(0.18)), in: .circle)
                .bounces()
                .appear(0)

            VStack(spacing: 8) {
                Text(L10n.homeMinigamesWatchTitle)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text(L10n.movienightSwipeHint)
                    .font(.callout)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .appear(1)

            PrimaryButton(L10n.movienightStart, symbol: "play.fill") {
                store.send(.startTapped)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .appear(2)

            Spacer(minLength: 0)
        }
        // The tab bar hovers over the content, so the button needs room or it
        // ends up underneath the glass.
        .padding(.bottom, Metrics.scrollBottomInset)
    }

    /// The end of a deck: what everyone agreed on, and the way out.
    ///
    /// Was a fixed `VStack` whose grid competed with the buttons under it for a
    /// height neither could have. It scrolls now, and the actions ride in a
    /// hovering bar rather than taking space from the posters.
    private var finished: some View {
        Group {
            if store.matches.isEmpty {
                EmptyStateView(
                    title: L10n.movienightNoMatches,
                    message: L10n.movienightNoMatchesMessage,
                    symbol: "hourglass"
                )
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 104), spacing: Metrics.stackSpacing)],
                        spacing: Metrics.sectionSpacing
                    ) {
                        ForEach(store.matches) { item in
                            // Agreeing on a film and then having to search for
                            // it again to save it was the gap. The poster opens
                            // it: everything TMDb knows, and the household's
                            // lists to file it into.
                            Button { store.send(.movieTapped(item)) } label: {
                                PosterCard(
                                    title: item.label ?? "",
                                    year: nil,
                                    url: TMDbImageWidth.url(for: item.thumbnailURL, width: .w342),
                                    size: CGSize(width: 104, height: 156),
                                    isSaved: true
                                ) {}
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.top, Metrics.stackSpacing)
                    .padding(.bottom, Metrics.scrollBottomInset)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    SectionHeader(L10n.movienightMatchesTitle, symbol: "sparkles")
                        .padding(.horizontal, Metrics.screenPadding)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.bar)
                }
            }
        }
        .safeAreaInset(edge: .bottom) { finishedFooter }
    }

    /// What happens next at the end of your own deck — which is usually
    /// nothing you have to do.
    ///
    /// This was "That's everything" over an End round button, and the button
    /// was the only thing on the screen to tap, so finishing your deck read as
    /// an instruction to close the round. It is not: closing it stops everyone
    /// else mid-swipe and settles the result on whatever they had reached.
    /// Waiting is the normal ending, so the screen says so and says who it is
    /// still waiting for; ending early is the exception, and the button now
    /// says whose round it ends.
    @ViewBuilder
    private var finishedFooter: some View {
        VStack(spacing: 10) {
            VStack(spacing: 3) {
                Text(store.everyoneFinished ? L10n.movienightEveryoneDone : L10n.movienightWaiting)
                    .font(.subheadline.weight(.semibold))
                Text(L10n.movienightFinishedCount(store.finishedCount, store.memberCount))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .multilineTextAlignment(.center)
            .animation(Motion.spring, value: store.finishedCount)

            if store.canEndRound {
                SecondaryButton(L10n.movienightClosePoll, symbol: "stop.circle") {
                    store.send(.endRoundTapped)
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
    }
}

/// What `MovieNightView` watches for the match moment: whether the round has
/// arrived, and the films the household has agreed on.
private struct MatchWatch: Equatable {
    let isLoaded: Bool
    let ids: [String]
}

/// A match on show: the whole moment, or a banner that waits to be opened.
private struct MatchMoment: Equatable {
    let item: PollItem
    let isQuiet: Bool
}

/// A film card: the poster full-bleed and its title. More about the film is one
/// tap away, which is what the glyph says.
private struct MovieDeckCard: View {
    let item: PollItem
    let size: CGSize
    /// Year, runtime, genres and rating, once they have arrived. The card is
    /// complete without them.
    let facts: MovieFacts?

    var body: some View {
        ZStack(alignment: .bottom) {
            RemoteImage(
                url: TMDbImageWidth.url(for: item.thumbnailURL, width: .w500),
                targetSize: size
            )
            .frame(width: size.width, height: size.height)
            .clipped()

            caption
        }
    }

    /// The title, and the sign that the poster itself opens.
    ///
    /// A full-bleed card gives nothing away about being tappable, so the glyph
    /// says it. The bar is drawn whether or not the candidate carries a title:
    /// a card with no name is exactly the one worth opening.
    private var caption: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.label ?? "")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let facts {
                    HStack(spacing: 8) {
                        if !facts.line.isEmpty { Text(verbatim: facts.line) }
                        if let rating = facts.rating {
                            Label { Text(verbatim: rating) } icon: { Image(systemName: "star.fill") }
                        }
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    // Arrives on its own, under a title that was already there.
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(Motion.fade, value: facts)

            Image(systemName: "info.circle")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .padding(.top, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A gradient rather than a flat black bar: the title stays readable
        // over a bright poster without cutting a hard edge across the artwork.
        .background(Palette.posterScrim)
    }
}

/// A match somebody else's vote made while you are still swiping: a glass
/// capsule that says so and leaves your card alone. Tap it for the whole
/// moment; it goes by itself after a few seconds.
private struct MatchBanner: View {
    let item: PollItem
    let onOpen: () -> Void
    let onExpire: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 2) {
                Text(L10n.deckMatchTitle)
                    .font(.subheadline.weight(.bold))
                Text(verbatim: item.label ?? "")
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.top, 52)
        .task {
            try? await Task.sleep(for: .seconds(4))
            onExpire()
        }
    }
}

/// The deck before it has any cards.
///
/// A spinner in the middle of an empty screen says "wait" without saying what
/// for, and the screen this replaces was worse than that: an empty round read
/// as a finished one, so building a deck showed "No match yet" and offered to
/// close the round. This is the shape of what is coming, sized by the same
/// maths the real stack uses, so the cards arrive into the space already held
/// for them.
private struct DeckSkeleton: View {
    let message: LocalizedStringResource

    var body: some View {
        GeometryReader { geometry in
            let size = DeckMetrics.card(
                fitting: CGSize(
                    width: geometry.size.width - 32,
                    height: geometry.size.height - DeckMetrics.controlsRoom
                ),
                aspect: 1.5
            )

            VStack(spacing: Metrics.sectionSpacing) {
                ZStack {
                    ForEach((0..<DeckMetrics.visibleCards).reversed(), id: \.self) { index in
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(.quaternary)
                            .frame(width: size.width, height: size.height)
                            // The same peek as the real deck, so the stack reads
                            // as a stack rather than as one blank panel.
                            .scaleEffect(1 - CGFloat(index) * 0.04)
                            .offset(y: CGFloat(index) * 12)
                            .opacity(1 - Double(index) * 0.28)
                    }
                }
                .redacted(reason: .placeholder)

                HStack(spacing: 10) {
                    ProgressView()
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(message))
    }
}

struct PollKindSheet: View {
    @Bindable var store: StoreOf<PollKindFeature>
    let onStart: (CatalogQuery, String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(PollKindFeature.State.Kind.allCases, id: \.self) { kind in
                        Button { store.kind = kind } label: {
                            HStack {
                                Label { Text(kind.title) } icon: {
                                    Image(systemName: kind.symbol)
                                }
                                .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                if store.kind == kind {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.accentText)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                        }
                    }
                } header: {
                    Text(L10n.pollTypeSelectionTitle)
                } footer: {
                    Text(L10n.pollTypeSelectionSubtitle)
                }

                if store.kind.needsInput {
                    Section {
                        input
                    } header: {
                        Text(store.kind.title)
                    }
                }
            }
            .animation(Motion.spring, value: store.kind)
            .navigationTitle(Text(L10n.movienightStart))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { onStart(store.query, store.title) } label: {
                        Text(L10n.movienightStart).bold()
                    }
                    .disabled(!store.canStart)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }

    @ViewBuilder
    private var input: some View {
        switch store.kind {
        case .genre:
            Picker(selection: $store.genre) {
                ForEach(MovieGenre.allCases) { genre in
                    Label { Text(genre.title) } icon: { Image(systemName: genre.symbol) }
                        .tag(genre)
                }
            } label: {
                Text(L10n.movienightPickGenre)
            }
            .pickerStyle(.navigationLink)

        case .actor, .director:
            TextField(text: $store.personName) { Text(store.kind.title) }
                .textInputAutocapitalization(.words)

        case .year:
            Stepper(value: $store.year, in: 1950...Calendar.current.component(.year, from: Date())) {
                LabeledContent {
                    Text(store.year, format: .number.grouping(.never))
                } label: {
                    Text(store.kind.title)
                }
            }

        case .decade:
            Stepper(value: $store.decade, in: 1950...2020, step: 10) {
                LabeledContent {
                    Text("\(store.decade)s")
                } label: {
                    Text(store.kind.title)
                }
            }

        case .popular, .topRated, .nowPlaying, .upcoming:
            EmptyView()
        }
    }
}

struct PollSummarySheet: View {
    @Bindable var store: StoreOf<PollSummaryFeature>

    var body: some View {
        NavigationStack {
            List {
                if !store.matches.isEmpty {
                    Section {
                        ForEach(store.matches) { item in
                            Button { store.send(.movieTapped(item)) } label: {
                                Label { Text(item.label ?? "") } icon: {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundStyle(Palette.success)
                                }
                                .foregroundStyle(.primary)
                            }
                        }
                    } header: {
                        Text(L10n.movienightMatchesTitle)
                    }
                }

                Section {
                    ForEach(store.scoreboard, id: \.item.id) { entry in
                        Button { store.send(.movieTapped(entry.item)) } label: {
                            LabeledContent {
                                // Votes land live from the other people in the
                                // house; a tally that jumps is the one thing
                                // worth watching on this screen.
                                Text(entry.yes, format: .number)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondaryText)
                                    .contentTransition(.numericText(value: Double(entry.yes)))
                                    .animation(Motion.spring, value: entry.yes)
                            } label: {
                                Text(entry.item.label ?? "").foregroundStyle(.primary)
                            }
                        }
                    }
                } header: {
                    Text(L10n.movienightPreviousRounds)
                }
            }
            .navigationTitle(Text(L10n.movienightMatchesTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { store.send(.doneTapped) } label: { Text(L10n.commonDone) }
                }
            }
            .hostedSheet(item: $store.scope(state: \.movieInfo, action: \.movieInfo)) {
                MovieInfoSheet(store: $0)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }
}


/// Rounds that have already finished, with what won each one.
struct PollHistorySheet: View {
    @Bindable var store: StoreOf<PollHistoryFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            Group {
                if store.polls.isEmpty {
                    EmptyStateView(
                        title: L10n.previousPollsEmpty,
                        message: L10n.previousPollsEmptyDescription,
                        symbol: "clock.arrow.circlepath"
                    )
                } else {
                    ScrollView {
                        GlassList {
                            ForEach(Array(store.polls.enumerated()), id: \.element.id) { index, poll in
                                PollHistoryRow(
                                    poll: poll,
                                    outcome: store.outcomes[poll.id],
                                    isExpanded: store.expanded == poll.id,
                                    canDelete: store.state.canDelete(poll),
                                    onMovieTapped: { store.send(.movieTapped($0)) }
                                ) {
                                    store.send(.pollTapped(poll.id))
                                } onDelete: {
                                    store.send(.deleteTapped(poll.id))
                                }
                                .appearInPlace(index)
                            }
                        }
                        .padding(.horizontal, Metrics.screenPadding)
                        .padding(.bottom, Metrics.sectionSpacing)
                    }
                }
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.previousPollsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(L10n.commonDone) }
                }
            }
            .alert($store.scope(state: \.alert, action: \.alert))
            .hostedSheet(item: $store.scope(state: \.movieInfo, action: \.movieInfo)) {
                MovieInfoSheet(store: $0)
            }
            .animation(Motion.spring, value: store.polls)
            .animation(Motion.spring, value: store.expanded)
        }
        .presentationDetents([.medium, .large])
        .presentationContentInteraction(.scrolls)
    }
}

/// How a finished round ended, said accurately.
///
/// Replaces a single "Winner" line that was wrong in two ways at once: it showed
/// only the first agreement when a household had agreed on several, and when
/// there was no agreement at all it crowned whatever topped the scoreboard —
/// so one person's lone swipe, in a home of three, was reported as the winner.
private struct PollOutcomeView: View {
    let outcome: PollOutcome
    let onMovieTapped: (PollItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(headline) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)

            if !outcome.items.isEmpty {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(outcome.items) { item in
                            Button { onMovieTapped(item) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    RemoteImage(
                                        url: TMDbImageWidth.url(for: item.thumbnailURL, width: .w185),
                                        targetSize: CGSize(width: 64, height: 96)
                                    )
                                    .frame(width: 64, height: 96)
                                    .clipShape(.rect(cornerRadius: 8, style: .continuous))

                                    Text(item.label ?? "")
                                        .font(.caption)
                                        .foregroundStyle(.secondaryText)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(width: 64)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }

            // Why a round can end with nothing agreed, said rather than left
            // for the reader to work out.
            if outcome.isPartialTurnout {
                Text(L10n.previousPollsTurnout(outcome.voters, outcome.memberCount))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headline: LocalizedStringResource {
        switch outcome.result {
        case .agreed: L10n.movienightMatchesTitle
        case let .closest(_, yes): L10n.previousPollsClosest(yes, outcome.memberCount)
        case .nothing: L10n.previousPollsNothing
        }
    }

    private var symbol: String {
        switch outcome.result {
        case .agreed: "checkmark.seal.fill"
        case .closest: "chart.bar.fill"
        case .nothing: "hand.thumbsdown"
        }
    }

    private var tint: Color {
        switch outcome.result {
        case .agreed: Palette.success
        case .closest, .nothing: Palette.textSecondary
        }
    }
}

private struct PollHistoryRow: View {
    let poll: Poll
    /// Nil until the round has been read — which is not the same as a round
    /// that ended in no agreement, though the row used to show both as a
    /// spinner labelled "no winner".
    let outcome: PollOutcome?
    let isExpanded: Bool
    let canDelete: Bool
    let onMovieTapped: (PollItem) -> Void
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "popcorn.fill")
                        .font(.callout)
                        .foregroundStyle(.accentText)
                        .frame(width: 38, height: 38)
                        .background(.tint.opacity(0.14), in: .circle)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(poll.title ?? String(localized: L10n.previousPollsMoviePoll))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let created = poll.created {
                            Text(created.date, format: .dateTime.day().month().year())
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.accessory)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }

                if isExpanded {
                    Divider()
                    if let outcome {
                        PollOutcomeView(outcome: outcome, onMovieTapped: onMovieTapped)
                            .transition(.opacity)
                    } else {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(L10n.commonLoading)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .glassCard(interactive: true)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canDelete {
                Button(role: .destructive, action: onDelete) {
                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                }
            }
        }
        .contextMenu {
            if canDelete {
                Button(role: .destructive, action: onDelete) {
                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                }
            }
        }
    }
}
