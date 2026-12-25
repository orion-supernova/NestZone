import ComposableArchitecture
import Foundation
import SwiftUI

/// The household's movie lists.
@Reducer
public struct MoviesFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var lists: IdentifiedArrayOf<MovieList> = []
        public var isLoading = true
        /// The movie night under way, if any: the lamp, the mugs and the popcorn
        /// at the top. `NowFeature` holds the subscription; this is handed down.
        public var round: Poll?
        /// The open round's films and answers, for the card that leads to it.
        public var roundDetail: PollDetail?
        /// Films this person has still to answer in the open round.
        public var filmsLeft = 0
        /// People who have been through the whole deck.
        public var finishedCount = 0
        /// The posters of the round's films still to answer, for the fan.
        public var roundPosters: [URL] = []
        /// Two posters for each watchlist and how many films it holds, built
        /// when the films change so no list is filtered in a `body`.
        public var covers: [MovieListID: [URL]] = [:]
        public var counts: [MovieListID: Int] = [:]
        /// The newest posters on any list, for the fan when no round is open.
        public var latestPosters: [URL] = []
        /// The system search in the bar: matches a watchlist's name.
        public var searchText = ""
        @Presents public var destination: Destination.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID) { self.homeID = homeID }

        private func matches(_ list: MovieList) -> Bool {
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || list.displayName.localizedCaseInsensitiveContains(query)
        }

        public var isSearching: Bool {
            !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        /// Wishlist and Watched come first and always exist conceptually; custom
        /// lists follow in creation order.
        public var presets: [MovieList] {
            lists.filter { $0.kind != .custom && matches($0) }
                .sorted { $0.kind == .wishlist && $1.kind != .wishlist }
        }

        public var customLists: [MovieList] {
            lists.filter { $0.kind == .custom && matches($0) }
                .sorted { Timestamp.newestFirst($1.created, $0.created) }
        }
    }

    @Reducer
    public enum Destination {
        case list(MovieListFeature)
        case createList(CreateMovieListFeature)
    }

    public enum Action: BindableAction {
        case task
        case binding(BindingAction<State>)
        case listsUpdated([MovieList])
        case storedUpdated([StoredMovie])
        /// Follows the open round while this screen is on show.
        case watchRound
        case roundDetailUpdated(PollDetail)
        case loadFailed(AppError)
        case listTapped(MovieList)
        case createListTapped
        /// The game that picks tonight's film, which lives with the films.
        case movieNightTapped
        case deleteListTapped(MovieListID)
        case writeFailed(AppError)
        case destination(PresentationAction<Destination.Action>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {
            case confirmDeleteList(MovieListID)
        }

        public enum Delegate: Equatable {
            /// The game is its own screen; the tab container opens it.
            case openMovieNight
        }
    }

    private enum CancelID { case lists, stored, round }

    @Dependency(\.movies) var movies
    @Dependency(\.polls) var polls
    @Dependency(\.paywall) var paywall
    /// Your own lists are Plus; the presets and what is already in a custom
    /// list stay free.
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    .run { [homeID = state.homeID] send in
                        for try await lists in movies.lists(homeID) {
                            await send(.listsUpdated(lists))
                        }
                    } catch: { error, send in
                        await send(.loadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.lists, cancelInFlight: true),

                    // The posters on the watchlists' covers. Without them the
                    // covers are drawn ones, so a failure says nothing.
                    .run { [homeID = state.homeID] send in
                        for try await stored in movies.allMovies(homeID) {
                            await send(.storedUpdated(stored))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.stored, cancelInFlight: true)
                )

            case let .storedUpdated(stored):
                var covers: [MovieListID: [URL]] = [:]
                var counts: [MovieListID: Int] = [:]
                var latest: [URL] = []
                for film in stored.sorted(by: { Timestamp.newestFirst($0.created, $1.created) }) {
                    let url = film.posterURL(width: .w342)
                    if let url, latest.count < 3 { latest.append(url) }
                    guard let list = film.listID else { continue }
                    counts[list, default: 0] += 1
                    if let url, covers[list, default: []].count < 2 { covers[list, default: []].append(url) }
                }
                state.covers = covers
                state.counts = counts
                state.latestPosters = latest
                return .none

            case .watchRound:
                guard let round = state.round, round.isOpen else {
                    state.roundDetail = nil
                    state.filmsLeft = 0
                    state.finishedCount = 0
                    state.roundPosters = []
                    return .cancel(id: CancelID.round)
                }
                return .run { send in
                    for try await detail in polls.detail(round.id) {
                        await send(.roundDetailUpdated(detail))
                    }
                } catch: { _, _ in
                    // The card simply says less.
                }
                .cancellable(id: CancelID.round, cancelInFlight: true)

            case let .roundDetailUpdated(detail):
                let answered = Set(detail.myVotes.map(\.targetExternalID))
                let left = detail.items
                    .filter { !answered.contains($0.externalID) }
                    .sorted { ($0.order ?? 0) < ($1.order ?? 0) }
                state.roundDetail = detail
                state.filmsLeft = left.count
                state.finishedCount = detail.finishedVoterCount
                state.roundPosters = left.prefix(3).compactMap {
                    TMDbImageWidth.url(for: $0.thumbnailURL, width: .w342)
                }
                return .none

            case let .listsUpdated(lists):
                let wasLoading = state.isLoading
                state.isLoading = false
                state.lists = IdentifiedArray(uniqueElements: lists)
                // A home with no built-in lists has nowhere to save a film —
                // not from here, and not from a poll's matches either. Homes
                // made in the window between the client dropping the seeding
                // and the server taking it over are in exactly that state, so
                // the first look at this screen repairs them. Only on the first
                // push: the subscription then reports the new lists, and
                // asking again on every push would be a write per update.
                guard wasLoading, state.presets.isEmpty else { return .none }
                return .run { [homeID = state.homeID] _ in
                    try await movies.ensurePresetLists(homeID)
                } catch: { _, _ in
                    // Nothing to say: the screen works without them, it just
                    // has no quick collections to offer.
                }

            case let .loadFailed(error):
                state.isLoading = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .listTapped(list):
                state.destination = .list(
                    MovieListFeature.State(homeID: state.homeID, list: list)
                )
                return .none

            case .createListTapped:
                guard pro.isPro else { return .run { _ in paywall.request(.customMovieLists) } }
                state.destination = .createList(
                    CreateMovieListFeature.State(homeID: state.homeID)
                )
                return .none

            case let .deleteListTapped(id):
                state.alert = .confirmDeleteList(id)
                return .none

            case let .alert(.presented(.confirmDeleteList(id))):
                return .run { send in
                    try await movies.removeList(id)
                } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case let .writeFailed(error):
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .destination(.presented(.createList(.finished))):
                state.destination = nil
                return .none

            case .movieNightTapped:
                return .send(.delegate(.openMovieNight))

            case .binding, .destination, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .ifLet(\.$alert, action: \.alert)
    }
}

extension AlertState where Action == MoviesFeature.Action.Alert {
    static func confirmDeleteList(_ id: MovieListID) -> Self {
        AlertState {
            TextState(String(localized: L10n.commonDelete))
        } actions: {
            ButtonState(role: .destructive, action: .confirmDeleteList(id)) {
                TextState(String(localized: L10n.commonDelete))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.moviesDeleteListMessage))
        }
    }
}

/// One list, plus the search that fills it.
@Reducer
public struct MovieListFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var list: MovieList
        public var movies: IdentifiedArrayOf<StoredMovie> = []
        public var isLoading = true

        public var searchText = ""
        public var results: [Movie] = []
        public var isSearching = false
        /// TMDb ids already saved anywhere in the home, so search results can be
        /// marked without a query per row.
        public var savedIDs: Set<String> = []
        @Shared(.includeAdultTitles) public var includeAdultTitles: Bool

        /// Search lives behind an explicit "Add movies" button rather than an
        /// always-on search bar, so the list reads as a collection first.
        public var isSearchPresented = false
        @Presents public var detail: MovieInfoFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, list: MovieList) {
            self.homeID = homeID
            self.list = list
        }
    }

    public enum Action: BindableAction {
        case task
        case moviesUpdated([StoredMovie])
        case allMoviesUpdated([StoredMovie])
        case searchChanged(String)
        case searchResponse([Movie])
        case addTapped(Movie)
        case removeTapped(StoredMovieID)
        case addMoviesTapped
        case searchDismissed
        case movieTapped(StoredMovie)
        case failed(AppError)
        case binding(BindingAction<State>)
        case detail(PresentationAction<MovieInfoFeature.Action>)
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    private enum CancelID { case movies, all, search }

    @Dependency(\.movies) var moviesClient
    @Dependency(\.catalog) var catalog
    @Dependency(\.continuousClock) var clock
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    .run { [listID = state.list.id] send in
                        for try await movies in moviesClient.moviesInList(listID) {
                            await send(.moviesUpdated(movies))
                        }
                    } catch: { error, send in
                        await send(.failed(AppError(error)))
                    }
                    .cancellable(id: CancelID.movies, cancelInFlight: true),

                    .run { [homeID = state.homeID] send in
                        for try await movies in moviesClient.allMovies(homeID) {
                            await send(.allMoviesUpdated(movies))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.all, cancelInFlight: true)
                )

            case let .moviesUpdated(movies):
                state.isLoading = false
                state.movies = IdentifiedArray(uniqueElements: movies)
                return .none

            case let .allMoviesUpdated(movies):
                state.savedIDs = Set(movies.map(\.imdbID))
                return .none

            case let .searchChanged(text):
                state.searchText = text
                let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard query.count >= 2 else {
                    state.results = []
                    state.isSearching = false
                    return .cancel(id: CancelID.search)
                }
                state.isSearching = true
                let homeID = state.homeID
                return .run { [includeAdult = state.includeAdultTitles && pro.isPro] send in
                    // Debounce: the old search fired a request per keystroke.
                    try await clock.sleep(for: .milliseconds(300))
                    var request = CatalogQuery.search(query, includeAdult: includeAdult)
                    request.homeID = homeID
                    let movies = try await catalog.discover(request)
                    await send(.searchResponse(movies))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }
                .cancellable(id: CancelID.search, cancelInFlight: true)

            case let .searchResponse(movies):
                state.isSearching = false
                state.results = movies
                return .none

            case let .addTapped(movie):
                guard pro.isPro || state.list.kind != .custom else {
                    return .run { _ in paywall.request(.customMovieLists) }
                }
                return .run { [homeID = state.homeID, listID = state.list.id] send in
                    try await moviesClient.addMovie(homeID, listID, movie)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .removeTapped(id):
                return .run { send in
                    try await moviesClient.removeMovie(id)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .addMoviesTapped:
                guard pro.isPro || state.list.kind != .custom else {
                    return .run { _ in paywall.request(.customMovieLists) }
                }
                state.isSearchPresented = true
                return .none

            case .searchDismissed:
                state.isSearchPresented = false
                state.searchText = ""
                state.results = []
                return .cancel(id: CancelID.search)

            case let .movieTapped(stored):
                state.detail = MovieInfoFeature.State(
                    homeID: state.homeID, movie: stored.asMovie
                )
                return .none

            case let .failed(error):
                state.isSearching = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .binding, .detail, .alert:
                return .none
            }
        }
        .ifLet(\.$detail, action: \.detail) { MovieInfoFeature() }
        .ifLet(\.$alert, action: \.alert)
    }
}

/// Everything TMDb knows about one film — and where the household keeps it.
///
/// This is the one screen a movie can be reached from anywhere, so it is also
/// where a film gets filed. A poll's matches, the round history and the lists
/// themselves all present it, which is what connects "we agreed on this" to
/// "it's on our watchlist" without a separate search for a film the app was
/// already showing you.
@Reducer
public struct MovieInfoFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var movie: Movie
        public var extras: MovieExtras?
        public var isLoading = true
        /// The home's lists, live — so a list made on another device is
        /// offered here without reopening the sheet.
        public var lists: IdentifiedArrayOf<MovieList> = []
        /// Which lists already hold this film, and the row to delete to undo
        /// that. One `movies:byHome` subscription answers it for every list at
        /// once.
        public var savedIn: [MovieListID: StoredMovieID] = [:]
        /// Lists with a write in flight, so a chip cannot be double-tapped into
        /// two rows.
        public var busy: Set<MovieListID> = []
        @Presents public var alert: AlertState<Action.Alert>?

        public init(homeID: HomeID, movie: Movie) {
            self.homeID = homeID
            self.movie = movie
        }

        /// Presets first — Wishlist, then Watched — and custom lists after, in
        /// the order the Movies screen shows them.
        public var orderedLists: [MovieList] {
            lists.filter { $0.kind == .wishlist }
                + lists.filter { $0.kind == .watched }
                + lists.filter { $0.kind == .custom }
                    .sorted { Timestamp.newestFirst($1.created, $0.created) }
        }

        public func isSaved(in list: MovieList) -> Bool { savedIn[list.id] != nil }
        public func isBusy(_ list: MovieList) -> Bool { busy.contains(list.id) }
    }

    public enum Action: Equatable {
        case task
        case loaded(MovieDetails)
        case failed(AppError)
        case listsUpdated([MovieList])
        case savedUpdated([StoredMovie])
        case listToggled(MovieList)
        case writeFinished(MovieListID)
        case writeFailed(MovieListID, AppError)
        case alert(PresentationAction<Alert>)

        public enum Alert: Equatable {}
    }

    private enum CancelID { case lists, saved }

    @Dependency(\.catalog) var catalog
    @Dependency(\.movies) var movies
    @Dependency(\.paywall) var paywall
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    // One request: the server appends credits and keywords
                    // rather than making the client ask three times.
                    .run { [id = state.movie.id] send in
                        await send(.loaded(try await catalog.details(id)))
                    } catch: { error, send in
                        await send(.failed(AppError(error)))
                    },

                    .run { [homeID = state.homeID] send in
                        for try await lists in movies.lists(homeID) {
                            await send(.listsUpdated(lists))
                        }
                    } catch: { _, _ in
                        // No lists means no save chips, which is the same thing
                        // the screen shows before they arrive.
                    }
                    .cancellable(id: CancelID.lists, cancelInFlight: true),

                    .run { [homeID = state.homeID] send in
                        for try await saved in movies.allMovies(homeID) {
                            await send(.savedUpdated(saved))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.saved, cancelInFlight: true)
                )

            case let .loaded(details):
                state.isLoading = false
                state.movie = details.movie
                state.extras = details.extras
                return .none

            case .failed:
                // The poster and title are already on screen; detail is a bonus.
                state.isLoading = false
                return .none

            case let .listsUpdated(lists):
                state.lists = IdentifiedArray(uniqueElements: lists)
                return .none

            case let .savedUpdated(saved):
                // Only this film, keyed by the list it sits in.
                state.savedIn = Dictionary(
                    saved
                        .filter { $0.imdbID == state.movie.id }
                        .compactMap { row in row.listID.map { ($0, row.id) } },
                    // A list that somehow holds the film twice keeps the first
                    // row; removing that one lets the live push surface the
                    // other rather than silently doing nothing.
                    uniquingKeysWith: { first, _ in first }
                )
                return .none

            case let .listToggled(list):
                guard !state.isBusy(list) else { return .none }
                // Filing into a custom list is Plus; taking a film out of one
                // is not.
                if list.kind == .custom, !pro.isPro, state.savedIn[list.id] == nil {
                    return .run { _ in paywall.request(.customMovieLists) }
                }
                state.busy.insert(list.id)
                let stored = state.savedIn[list.id]
                return .run { [homeID = state.homeID, movie = state.movie] send in
                    if let stored {
                        try await movies.removeMovie(stored)
                    } else {
                        try await movies.addMovie(homeID, list.id, movie)
                    }
                    await send(.writeFinished(list.id))
                } catch: { error, send in
                    await send(.writeFailed(list.id, AppError(error)))
                }

            case let .writeFinished(id):
                // The `movies:byHome` subscription is what flips the chip; this
                // only releases the tap.
                state.busy.remove(id)
                return .none

            case let .writeFailed(id, error):
                state.busy.remove(id)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}

@Reducer
public struct CreateMovieListFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var name = ""
        public var summary = ""
        public var isSubmitting = false
        public var inlineError: String?

        public init(homeID: HomeID) { self.homeID = homeID }

        public var canSubmit: Bool {
            !isSubmitting && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public enum Action: Equatable, BindableAction {
        case submitTapped
        case failed(AppError)
        case finished
        case binding(BindingAction<State>)
    }

    @Dependency(\.movies) var movies

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                return .run { [
                    homeID = state.homeID, name = state.name, summary = state.summary
                ] send in
                    try await movies.createList(
                        homeID, name, summary.isEmpty ? nil : summary, .custom
                    )
                    await send(.finished)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .failed(error):
                state.isSubmitting = false
                state.inlineError = error.errorDescription
                return .none

            case .finished, .binding:
                return .none
            }
        }
    }
}

extension MovieList.Kind {
    public var title: LocalizedStringResource {
        switch self {
        case .wishlist: L10n.movieListsWishlistTitle
        case .watched: L10n.movieListsWatchedTitle
        case .custom: L10n.movieListsCustomLists
        }
    }

    /// The line under the name on a built-in list. `.custom` has none — a list
    /// a person made carries whatever description they wrote.
    public var subtitle: LocalizedStringResource {
        switch self {
        case .wishlist: L10n.movieListsWishlistSubtitle
        case .watched: L10n.movieListsWatchedSubtitle
        case .custom: L10n.movieListsCustomLists
        }
    }

    public var symbol: String {
        switch self {
        case .wishlist: "bookmark.fill"
        case .watched: "checkmark.seal.fill"
        case .custom: "list.star"
        }
    }

    public var tint: Color {
        switch self {
        case .wishlist: Palette.violet
        case .watched: Palette.success
        case .custom: Palette.cyan
        }
    }
}

// Navigation state is `Equatable` so parent states compare cleanly;
// declared here rather than via the deprecated `@Reducer(state:)` argument.
extension MoviesFeature.Destination.State: Equatable {}
