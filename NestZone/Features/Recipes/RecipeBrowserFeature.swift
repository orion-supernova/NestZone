import ComposableArchitecture
import Foundation

/// Finding a recipe on the web without leaving the app: a list of recipe
/// sites (the house's own on top), a browser that stays on them, and "Add to
/// our recipes", which reads the page in front of you and opens the composer
/// with what it found, for the person to check.
///
/// Browsing is free. Reading a page into a recipe is Plus (`recipeImport`).
@Reducer
public struct RecipeBrowserFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var sites: RecipeSites?
        public var isLoading = true
        /// The site on screen, or nil for the list of sites.
        public var open: RecipeSite?
        public var addText = ""
        public var isAdding = false
        /// A page is being read.
        public var isReading = false
        /// Said in a line over the page, not in an alert: "No recipe on this
        /// page" is an answer, not an error.
        public var notice: Notice?
        @Shared(.pro) public var pro: ProStatus
        @Presents public var compose: ComposeRecipeFeature.State?
        @Presents public var alert: AlertState<Never>?

        public enum Notice: Equatable, Sendable { case noRecipe }

        public init(homeID: HomeID) { self.homeID = homeID }

        /// Every domain the page may navigate to: the server's list and the
        /// site being browsed (a site just added is not in a stale list yet).
        public var allowedDomains: [String] {
            var domains = sites?.allowedDomains ?? []
            if let open { domains.append(open.domain) }
            return domains
        }

        public var canAddSite: Bool {
            !isAdding && !addText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public enum Action: Equatable, BindableAction {
        case task
        case sitesUpdated(RecipeSites)
        case sitesFailed(AppError)
        case siteTapped(RecipeSite)
        case backToSitesTapped
        case addSiteTapped
        case siteAdded(RecipeSite)
        case removeSiteTapped(RecipeSite)
        case removeFailed(RecipeSite, AppError)
        /// "Add to our recipes" was tapped and the page is being read.
        case readStarted
        case pageRead(RecipePageSnapshot?)
        /// The screen went away while a page was being read.
        case readCancelled
        case recipeRead(RecipeDraft)
        case readFailed(AppError)
        case noticeDismissed
        case closeTapped
        case failed(AppError)
        case binding(BindingAction<State>)
        case compose(PresentationAction<ComposeRecipeFeature.Action>)
        case alert(PresentationAction<Never>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case close
            /// The recipe was saved.
            case saved
        }
    }

    private enum CancelID { case sites, read }

    @Dependency(\.recipeSites) var recipeSites
    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                let language = L10n.locale.language.languageCode?.identifier ?? "en"
                return .run { [homeID = state.homeID] send in
                    for try await sites in recipeSites.list(homeID, language) {
                        await send(.sitesUpdated(sites))
                    }
                } catch: { error, send in
                    await send(.sitesFailed(AppError(error)))
                }
                .cancellable(id: CancelID.sites, cancelInFlight: true)

            case let .sitesUpdated(sites):
                state.isLoading = false
                state.sites = sites
                return .none

            case let .sitesFailed(error):
                state.isLoading = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .siteTapped(site):
                state.open = site
                state.notice = nil
                return .none

            case .backToSitesTapped:
                state.open = nil
                state.notice = nil
                state.isReading = false
                return .cancel(id: CancelID.read)

            case .addSiteTapped:
                guard state.canAddSite else { return .none }
                state.isAdding = true
                return .run { [homeID = state.homeID, text = state.addText] send in
                    let site = try await recipeSites.add(homeID, text)
                    await send(.siteAdded(site))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            // The new site is opened at once: that is what somebody who adds
            // a site wants to do next.
            case let .siteAdded(site):
                state.isAdding = false
                state.addText = ""
                if state.sites?.house.contains(where: { $0.domain == site.domain }) == false {
                    state.sites?.house.insert(site, at: 0)
                }
                state.open = site
                return .none

            // Optimistic, and it owns its rollback: a failed remove puts the
            // site back where it was.
            case let .removeSiteTapped(site):
                guard let index = state.sites?.house.firstIndex(where: { $0.domain == site.domain }),
                      let id = site.documentID else { return .none }
                state.sites?.house.remove(at: index)
                return .run { send in
                    try await recipeSites.remove(id)
                } catch: { error, send in
                    await send(.removeFailed(site, AppError(error)))
                }

            case let .removeFailed(site, error):
                if state.sites?.house.contains(where: { $0.domain == site.domain }) == false {
                    state.sites?.house.insert(site, at: 0)
                }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .readStarted:
                guard !state.isReading else { return .none }
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.recipeImport) }
                }
                state.isReading = true
                state.notice = nil
                return .none

            case let .pageRead(page):
                // A snapshot that arrives after the person left the page, or
                // closed the browser, is not read.
                guard state.isReading else { return .none }
                guard var page else {
                    state.isReading = false
                    state.notice = .noRecipe
                    return .none
                }
                // The page must still be on a recipe site: its address is the
                // web view's, checked here before it is a source or is sent
                // to the server.
                guard let pageURL = URL(string: page.url),
                      RecipeSiteRules.allows(pageURL, domains: state.allowedDomains) else {
                    state.isReading = false
                    state.notice = .noRecipe
                    return .none
                }
                page.url = pageURL.absoluteString
                let siteName = state.open?.name
                return .run { [page, homeID = state.homeID] send in
                    // The page's own data, exact and instant.
                    if let draft = RecipePageReader.structured(page, siteName: siteName) {
                        await send(.recipeRead(draft))
                        return
                    }
                    // Then Apple's model, on the page's text, when this phone
                    // has one.
                    if let draft = try await RecipePageReader.generated(page, siteName: siteName) {
                        await send(.recipeRead(draft))
                        return
                    }
                    // Last, the server, which fetches the page itself.
                    try Task.checkCancellation()
                    let imported = try await calendarPlus.importRecipe(homeID, page.url)
                    var draft = RecipeDraft(imported, sourceName: siteName)
                    if draft.sourceURL.isEmpty { draft.sourceURL = page.url }
                    guard draft.isUsable else {
                        await send(.readFailed(.refused(.importNoRecipe)))
                        return
                    }
                    await send(.recipeRead(draft))
                } catch: { error, send in
                    if error is CancellationError { return }
                    await send(.readFailed(AppError(error)))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .recipeRead(draft):
                state.isReading = false
                state.compose = ComposeRecipeFeature.State(homeID: state.homeID, draft: draft)
                return .none

            case let .readFailed(error):
                state.isReading = false
                if case .refused(.importNoRecipe) = error {
                    state.notice = .noRecipe
                    return .none
                }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .noticeDismissed:
                state.notice = nil
                return .none

            case .closeTapped:
                state.isReading = false
                return .merge(.cancel(id: CancelID.read), .send(.delegate(.close)))

            case .readCancelled:
                state.isReading = false
                return .cancel(id: CancelID.read)

            case let .failed(error):
                state.isAdding = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .compose(.presented(.finished)):
                state.compose = nil
                return .send(.delegate(.saved))

            case .binding, .compose, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$compose, action: \.compose) { ComposeRecipeFeature() }
        .ifLet(\.$alert, action: \.alert)
    }
}
