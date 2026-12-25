import ComposableArchitecture
import Foundation

/// What the household is doing right now, and what it is eating tonight —
/// for the whole tab bar at once.
///
/// It feeds the dock, the bar that floats above the tabs the way the Music app
/// shows what is playing: an event under way, one about to start, tonight's
/// dinner, an open movie round, or else a way to add something. Tonight used to
/// be a card at the top of Today and nowhere else, so hiding that card in
/// Customize left no way to decide dinner at all; now the decision is one sheet
/// owned here, and Today, Meals and the dock all ask for the same one.
///
/// Alive for as long as the home is open, not for as long as a tab is on
/// screen: the dock is on every tab, so its subscriptions cannot belong to any
/// one of them.
@Reducer
public struct NowFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var currentUserID: UserID?
        /// How many people have to agree for a dinner round to match.
        public var memberCount = 1
        /// Who lives here. Needed to invite the household to an occasion made
        /// out of tonight's dinner — an event written with no attendees is a
        /// party nobody was invited to.
        public var members: IdentifiedArrayOf<User> = []
        /// Planned meals from today onwards, soonest first.
        public var meals: [MealPlan] = []
        /// The next few things in the calendar, soonest first.
        public var upcoming: [EventOccurrence] = []
        /// Movie rounds the household has open.
        public var movieRounds: [Poll] = []
        /// Unread messages, for the badge on the Messages tab.
        public var unreadMessages = 0
        /// The clock the dock reads, moved on by a timer so "in 12 min" and
        /// the switch to the evening happen without anybody touching anything.
        public var now: Date
        /// Whether the house has Plus; without it the dock reads no events.
        @Shared(.pro) public var pro: ProStatus
        /// What this person lets the dock show, in every house on this phone.
        @Shared(.dockSettings) public var dockSettings: DockSettings

        @Presents public var dinner: DinnerFeature.State?
        /// The event composer, opened to turn a dinner that has already been
        /// decided into an occasion.
        @Presents public var occasion: EventComposerFeature.State?
        @Presents public var alert: AlertState<Never>?

        public init(homeID: HomeID, currentUserID: UserID? = nil, now: Date = Date()) {
            self.homeID = homeID
            self.currentUserID = currentUserID
            self.now = now
        }

        /// What the household is eating tonight, if anyone has said.
        public var tonight: MealPlan? {
            let today = MealDate.key(now)
            return meals.first { $0.date == today }
        }

        /// An event on today with a menu, when nobody has said what is for
        /// dinner yet.
        ///
        /// The household has already answered "what are we eating" — it just
        /// answered it in the calendar. Offered, never written behind anyone's
        /// back: a menu is strong evidence about dinner, not a decision.
        public var dinnerSuggestion: EventOccurrence? {
            guard tonight == nil else { return nil }
            let today = CalendarDay(now)
            return upcoming.first { occurrence in
                !occurrence.recipeIDs.isEmpty
                    && !occurrence.isMultiDay
                    && CalendarDay(occurrence.start) == today
            }
        }

        /// This house's dock setting as it is drawn.
        public var dockSetting: DockSetting { dockSettings[homeID] }

        /// Whether the bar above the tabs is drawn at all.
        public var showsDock: Bool { dockSetting.mode != .off }

        /// Everything live right now, most urgent first: the dock's pages.
        /// Never empty.
        public var dockItems: [DockItem] {
            DockItem.live(
                now: now,
                upcoming: upcoming,
                tonight: tonight,
                suggestion: dinnerSuggestion,
                movieRound: movieRoundDock,
                setting: dockSetting
            )
        }

        /// The first of them: what the dock opens on, and what Today is told
        /// so it does not say the same thing twice.
        public var dockItem: DockItem { dockItems.first ?? .add }

        /// The open movie round, and where it stands for this person. The
        /// newest open one: a house should only ever have one, and if an
        /// older one is left open it is the newest that people are swiping.
        var movieRoundDock: MovieRoundDock? {
            guard let round = movieRounds
                .filter(\.isOpen)
                .max(by: { Timestamp.newestFirst($1.created, $0.created) })
            else { return nil }
            let phase = round.phase(for: currentUserID, members: members.map(\.id))
            var names: [String] = []
            if case let .waiting(ids) = phase {
                names = ids.compactMap { members[id: $0]?.displayName }
            }
            return MovieRoundDock(poll: round, phase: phase, waitingNames: names)
        }
    }

    public enum Action: Equatable {
        case task
        case tick(Date)
        case mealsUpdated([MealPlan])
        case upcomingUpdated([EventOccurrence])
        case membersUpdated([User])
        case pollsUpdated([Poll])
        case statsUpdated(HomeStats)
        /// The live part of one of the dock's pages.
        case dockTapped(DockItem)
        /// That page's one button: Join, Cook, Vote or Yes.
        case dockActionTapped(DockItem)
        /// The dock's "+".
        case addTapped
        /// A kind picked by holding the "+".
        case captureKindPicked(CaptureKind)
        /// The dock's long-press menu: the same per-house setting Customize
        /// writes, applied at once.
        case dockModePicked(DockMode)
        case dockThingPicked(DockThing)
        case editTodayTapped
        case decideDinnerTapped
        /// Another day's dinner (`YYYY-MM-DD`), from Meals' week.
        case decideDinnerOnTapped(String)
        case dinnerSuggestionAccepted
        case makeOccasionTapped
        /// Plus turned on or off: the dock starts or stops reading events.
        case proChanged(Bool)
        case occasionLinked
        case writeFailed(AppError)
        case dinner(PresentationAction<DinnerFeature.Action>)
        case occasion(PresentationAction<EventComposerFeature.Action>)
        case alert(PresentationAction<Never>)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            /// "Add anything" — presented over the tab bar by the container.
            case capture
            /// Add anything, already set to one kind.
            case captureKind(CaptureKind)
            /// Tonight's recipe, for the dock's Cook.
            case openRecipe(Recipe)
            case openEvent(EventOccurrence)
            case openMovieNight
            /// A kept dock with nothing in it: the module that would fill it.
            case openModule(HubModule)
            /// "Edit Today…" in the dock's menu: Customize, over the tabs.
            case editToday
            /// The menu switched the dock off, so the bar (and the menu with
            /// it) is gone: the container says how to get it back.
            case dockTurnedOff
        }
    }

    private enum CancelID { case meals, events, members, polls, stats, clock }

    /// How often the dock re-reads the clock. Countdowns are drawn by the
    /// system in real time; this only has to catch the moment one item gives
    /// way to the next, and half a minute late is not late.
    static let tickInterval: Duration = .seconds(30)

    @Dependency(\.meals) var mealsClient
    @Dependency(\.events) var eventsClient
    @Dependency(\.homes) var homesClient
    @Dependency(\.polls) var pollsClient
    @Dependency(\.liveActivity) var liveActivity
    @Dependency(\.stats) var statsClient
    @Dependency(\.paywall) var paywall
    @Dependency(\.openURL) var openURL
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var currentDate

    public init() {}

    private func eventsEffect(_ homeID: HomeID) -> Effect<Action> {
        .run { send in
            for try await events in eventsClient.upcoming(homeID, 10) {
                await send(.upcomingUpdated(events))
            }
        } catch: { _, _ in }
            .cancellable(id: CancelID.events, cancelInFlight: true)
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                let homeID = state.homeID
                state.now = currentDate
                return .merge(
                    .run { send in
                        for try await meals in mealsClient.fromDate(homeID, MealDate.today) {
                            await send(.mealsUpdated(meals))
                        }
                    } catch: { _, _ in
                        // No dinner plan is the normal case; the dock simply
                        // falls through to what comes after it.
                    }
                    .cancellable(id: CancelID.meals, cancelInFlight: true),

                    eventsEffect(homeID),

                    .run { send in
                        for try await members in homesClient.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.members, cancelInFlight: true),

                    .run { send in
                        for try await polls in pollsClient.byHome(homeID) {
                            await send(.pollsUpdated(polls))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.polls, cancelInFlight: true),

                    // Only for the unread count on the Messages tab. The same
                    // read Today's counters use, so the badge and the counter
                    // can never disagree.
                    .run { send in
                        for try await stats in statsClient.forHome(homeID) {
                            await send(.statsUpdated(stats))
                        }
                    } catch: { _, _ in }
                        .cancellable(id: CancelID.stats, cancelInFlight: true),

                    .run { send in
                        for await _ in clock.timer(interval: Self.tickInterval) {
                            await send(.tick(currentDate))
                        }
                    }
                    .cancellable(id: CancelID.clock, cancelInFlight: true)
                )

            case let .tick(date):
                state.now = date
                return .none

            // Every push is compared before it is assigned: Convex re-publishes
            // the whole query set on any change, so these land far more often
            // than anything moves, and the dock is on screen everywhere.
            case let .mealsUpdated(meals):
                guard meals != state.meals else { return .none }
                state.meals = meals
                return .none

            case let .upcomingUpdated(events):
                guard events != state.upcoming else { return .none }
                state.upcoming = events
                return .none

            case let .membersUpdated(members):
                let incoming = IdentifiedArray(uniqueElements: members)
                state.memberCount = max(members.count, 1)
                guard incoming != state.members else { return .none }
                state.members = incoming
                return .none

            case let .pollsUpdated(polls):
                // Only movie rounds: dinner votes are the same machinery with a
                // different kind, and the dinner sheet already shows its own.
                let rounds = polls.filter { $0.kind == .movie }
                guard rounds != state.movieRounds else { return .none }
                state.movieRounds = rounds
                // A round seen closing ends its card on this phone too. The
                // server ends it by push as well, but only when this phone's
                // token reached it, and a card left up says "Movie night is
                // on" for hours after it is over. Only rounds this stream has
                // said are closed (a round closed while the app was away
                // included): one it simply does not list yet is left be.
                let closed = rounds.filter { !$0.isOpen }.map(\.id)
                guard !closed.isEmpty else { return .none }
                return .run { _ in await liveActivity.endMovieRounds(closed) }

            case let .statsUpdated(stats):
                guard stats.unreadMessages != state.unreadMessages else { return .none }
                state.unreadMessages = stats.unreadMessages
                return .none

            case let .dockTapped(item):
                switch item {
                case let .happening(occurrence), let .startingSoon(occurrence):
                    return .send(.delegate(.openEvent(occurrence)))
                case .dinner, .dinnerUndecided:
                    return .send(.decideDinnerTapped)
                case .dinnerSuggestion:
                    return .send(.dinnerSuggestionAccepted)
                case .movieRound:
                    return .send(.delegate(.openMovieNight))
                case let .nextEvent(occurrence):
                    return .send(.delegate(.openEvent(occurrence)))
                case .noEvent:
                    return .send(.delegate(.openModule(.calendar)))
                case .noMovieRound:
                    return .send(.delegate(.openModule(.movies)))
                case .add:
                    return .send(.delegate(.capture))
                }

            case .addTapped:
                return .send(.delegate(.capture))

            case let .dockActionTapped(item):
                if let url = item.joinableMeeting(at: state.now)?.meetingLink?.url {
                    return .run { _ in await openURL(url) }
                }
                switch item {
                case let .dinner(plan):
                    guard let recipe = plan.recipe else { return .none }
                    return .send(.delegate(.openRecipe(recipe)))
                case .dinnerSuggestion:
                    return .send(.dinnerSuggestionAccepted)
                case .movieRound:
                    return .send(.delegate(.openMovieNight))
                default:
                    return .none
                }

            case let .captureKindPicked(kind):
                // A locked kind opens the offer, as its chip in the sheet does.
                if let feature = kind.proFeature, !state.pro.isPro {
                    return .run { _ in paywall.request(feature) }
                }
                return .send(.delegate(.captureKind(kind)))

            case let .dockModePicked(mode):
                let current = state.dockSettings[state.homeID]
                guard current.mode != mode else { return .none }
                state.$dockSettings.withLock { [home = state.homeID] in $0[home].mode = mode }
                return mode == .off ? .send(.delegate(.dockTurnedOff)) : .none

            case let .dockThingPicked(thing):
                state.$dockSettings.withLock { [home = state.homeID] in
                    $0[home].mode = .always
                    $0[home].thing = thing
                }
                return .none

            case .editTodayTapped:
                return .send(.delegate(.editToday))

            // Re-deciding opens on what was already chosen rather than blank.
            case .decideDinnerTapped:
                state.dinner = DinnerFeature.State(
                    homeID: state.homeID,
                    memberCount: state.memberCount,
                    existing: state.tonight
                )
                return .none

            case let .decideDinnerOnTapped(day):
                state.dinner = DinnerFeature.State(
                    homeID: state.homeID,
                    date: day,
                    memberCount: state.memberCount,
                    existing: state.meals.first { $0.date == day }
                )
                return .none

            case .dinner(.presented(.delegate(.finished))):
                state.dinner = nil
                return .none

            case .dinnerSuggestionAccepted:
                // The same write the event sheet's "make it dinner" performs,
                // from the other end. One field — `meal_plans.event_id` —
                // because a dinner party is a meal *and* an event, and two
                // copies of the menu is two things that can disagree.
                guard let occurrence = state.dinnerSuggestion else { return .none }
                return .run { [homeID = state.homeID] _ in
                    try await mealsClient.set(DinnerDecision(
                        homeID: homeID,
                        date: MealDate.key(occurrence.start),
                        kind: .cook,
                        recipeID: occurrence.recipeIDs.first,
                        // A menu whose recipes have all been deleted still
                        // names a dinner: the event's own title stands in.
                        title: occurrence.recipeIDs.isEmpty ? occurrence.title : nil,
                        eventID: occurrence.eventID
                    ))
                } catch: { error, send in
                    // Nothing was written, so there is nothing to put back:
                    // the offer is still on screen, and still offering.
                    await send(.writeFailed(AppError(error)))
                }

            // The composer rather than a silent write: an occasion needs a
            // time, and once it is open it may as well carry the budget, the
            // shopping and the guest list too.
            // The events are free; Plus changing moves nothing here.
            case .proChanged:
                return .none

            case .makeOccasionTapped:
                guard let plan = state.tonight, plan.event == nil else { return .none }
                // An occasion is a dinner party with a menu, and that is the
                // Calendar's Plus: the dinner is free, the party plan is not.
                guard state.pro.isPro else {
                    return .run { _ in paywall.request(.calendarPlus) }
                }
                let title = plan.headline ?? String(localized: L10n.dinnerOccasionFallbackTitle)
                state.occasion = EventComposerFeature.State(
                    homeID: state.homeID,
                    members: state.members,
                    currentUserID: state.currentUserID,
                    day: CalendarDay(MealDate.date(plan.date) ?? state.now),
                    seed: EventComposerFeature.State.Seed(
                        kind: .dinnerParty,
                        title: title,
                        startsAt: MealDate.eveningOf(plan.date),
                        recipeIDs: plan.recipe.map { [$0.id] } ?? []
                    )
                )
                return .none

            case let .occasion(.presented(.delegate(.saved(eventID)))):
                state.occasion = nil
                // The link, written second. The event exists now, so the meal
                // plan has something to point at — and the plan keeps every
                // other field it already had, because `meals:set` upserts on
                // the home and the day.
                guard let eventID, let plan = state.tonight else { return .none }
                return .run { [homeID = state.homeID] send in
                    try await mealsClient.set(DinnerDecision(
                        homeID: homeID,
                        date: plan.date,
                        kind: plan.kind,
                        recipeID: plan.recipe?.id,
                        title: plan.recipe == nil ? plan.title : nil,
                        cuisine: plan.cuisine,
                        place: plan.place,
                        eventID: eventID
                    ))
                    await send(.occasionLinked)
                } catch: { error, send in
                    await send(.writeFailed(AppError(error)))
                }

            case .occasionLinked:
                // The meals subscription brings the linked plan back.
                return .none

            case let .writeFailed(error):
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .dinner, .occasion, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$dinner, action: \.dinner) { DinnerFeature() }
        .ifLet(\.$occasion, action: \.occasion) { EventComposerFeature() }
        .ifLet(\.$alert, action: \.alert)
    }
}

/// The one thing the dock shows.
///
/// In order: something happening now, something starting within three hours,
/// tonight's dinner in the evening, an open movie round — and otherwise the way
/// to add something. Never empty, because the bar is on screen everywhere and
/// an empty bar is a bar that says nothing.
public enum DockItem: Equatable, Sendable {
    case happening(EventOccurrence)
    case startingSoon(EventOccurrence)
    case dinner(MealPlan)
    case dinnerSuggestion(EventOccurrence)
    case dinnerUndecided
    case movieRound(MovieRoundDock)
    /// Kept by choice (`DockMode.always`), further off than three hours.
    case nextEvent(EventOccurrence)
    /// The kept thing has nothing right now: the dock says so, and is still
    /// the way in. Dinner has its own, `dinnerUndecided`.
    case noEvent
    case noMovieRound
    case add

    /// The meeting the dock is showing, if it can be joined now: from ten
    /// minutes before it starts until it ends.
    func joinableMeeting(at now: Date) -> EventOccurrence? {
        switch self {
        case let .happening(occurrence), let .startingSoon(occurrence), let .nextEvent(occurrence):
            occurrence.canJoin(at: now) ? occurrence : nil
        default: nil
        }
    }

    /// How far ahead an event starts claiming the dock.
    static let soonWindow: TimeInterval = 3 * 3600
    /// When dinner becomes the evening's question, and when it stops being one.
    static let eveningStarts = 16
    static let eveningEnds = 22

    public init(
        now: Date,
        upcoming: [EventOccurrence],
        tonight: MealPlan?,
        suggestion: EventOccurrence?,
        movieRound: MovieRoundDock?,
        setting: DockSetting = DockSetting(),
        calendar: Calendar = .current
    ) {
        self = Self.live(
            now: now, upcoming: upcoming, tonight: tonight, suggestion: suggestion,
            movieRound: movieRound, setting: setting, calendar: calendar
        ).first ?? .add
    }

    /// Everything that applies, in the order of urgency above. Never empty.
    static func live(
        now: Date,
        upcoming: [EventOccurrence],
        tonight: MealPlan?,
        suggestion: EventOccurrence?,
        movieRound: MovieRoundDock?,
        setting: DockSetting = DockSetting(),
        calendar: Calendar = .current
    ) -> [DockItem] {
        switch setting.mode {
        case .automatic:
            break
        case .addOnly, .off:
            return [.add]
        case .always:
            return [kept(
                setting.thing, now: now, upcoming: upcoming, tonight: tonight,
                suggestion: suggestion, movieRound: movieRound
            )]
        }
        var items: [DockItem] = []
        // All-day and multi-day events stay out: a birthday is "today" from
        // midnight to midnight, and would hold the dock all day against the
        // dinner it is probably about.
        let timed = upcoming.filter { !$0.isAllDay && !$0.isMultiDay }
        let current = timed.first(where: { $0.start <= now && now < $0.end })
        if let current { items.append(.happening(current)) }
        let next = timed.first(where: { $0.start > now && $0.start.timeIntervalSince(now) <= soonWindow })
        if let next { items.append(.startingSoon(next)) }
        if (eveningStarts..<eveningEnds).contains(calendar.component(.hour, from: now)) {
            if let tonight {
                items.append(.dinner(tonight))
            } else if let suggestion {
                // Not a second page for the event already on the first.
                if suggestion.id != current?.id, suggestion.id != next?.id {
                    items.append(.dinnerSuggestion(suggestion))
                }
            } else {
                items.append(.dinnerUndecided)
            }
        }
        if let movieRound { items.append(.movieRound(movieRound)) }
        return items.isEmpty ? [.add] : items
    }

    /// Which page this is, whatever state it is in: an event that gets under
    /// way stays on its page.
    var pageID: String {
        switch self {
        case let .happening(occurrence), let .startingSoon(occurrence), let .nextEvent(occurrence):
            "event-\(occurrence.id)"
        case let .dinnerSuggestion(occurrence): "menu-\(occurrence.id)"
        case .dinner, .dinnerUndecided: "dinner"
        case .movieRound, .noMovieRound: "movie"
        case .noEvent: "noEvent"
        case .add: "add"
        }
    }

    /// The chosen thing, in whatever state it is in. Never `add`: the point of
    /// keeping a thing is that the dock says something about it even when
    /// there is nothing to say.
    private static func kept(
        _ thing: DockThing,
        now: Date,
        upcoming: [EventOccurrence],
        tonight: MealPlan?,
        suggestion: EventOccurrence?,
        movieRound: MovieRoundDock?
    ) -> DockItem {
        switch thing {
        case .dinner:
            if let tonight { return .dinner(tonight) }
            if let suggestion { return .dinnerSuggestion(suggestion) }
            return .dinnerUndecided
        case .event:
            guard let next = upcoming.first(where: { $0.end > now }) else { return .noEvent }
            if !next.isAllDay, !next.isMultiDay {
                if next.start <= now { return .happening(next) }
                if next.start.timeIntervalSince(now) <= soonWindow { return .startingSoon(next) }
            }
            return .nextEvent(next)
        case .movieRound:
            return movieRound.map(DockItem.movieRound) ?? .noMovieRound
        }
    }
}

/// The open movie round as the dock draws it: still swiping, waiting on
/// somebody, or decided (everyone is through; its top film until the round
/// closes).
public struct MovieRoundDock: Equatable, Sendable {
    public var poll: Poll
    public var phase: Poll.RoundPhase
    /// Who the round waits for, by name, when this person is through.
    public var waitingNames: [String]

    public init(poll: Poll, phase: Poll.RoundPhase, waitingNames: [String] = []) {
        self.poll = poll
        self.phase = phase
        self.waitingNames = waitingNames
    }
}
