import ComposableArchitecture
import Foundation

/// Today: what needs somebody, said in one sentence, with the rest underneath
/// only when it has something in it.
///
/// It used to be six equal sections, each with a header and an empty state,
/// and an empty household spent nearly three quarters of the screen saying
/// that dinner was undecided and there were no chores. A tester called it too
/// complex, and said empty sections took too much room even when there was
/// nothing to do. So the rule now is that a section with nothing in it is not
/// drawn at all — unless this person set it to Always in Customize — and a
/// quiet day reads "All clear" in one line.
@Reducer
public struct HomeFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var user: User?
        /// How many people live here.
        public var memberCount = 1
        public var stats: HomeStats = .empty
        public var tasks: IdentifiedArrayOf<HouseTask> = []
        /// The next few things in the calendar, soonest first.
        ///
        /// A short capped agenda, not a window: this tab only ever asks "is
        /// anything coming", and `events:upcoming` answers that with at most a
        /// handful of rows however many years of events the household has.
        public var upcoming: [EventOccurrence] = []
        /// Whether the house has Plus. Without it the calendar and the bills
        /// are not read at all, so Up next, the bill alarms and the event
        /// clauses have nothing to draw and the events counter is a teaser.
        @Shared(.pro) public var pro: ProStatus
        /// Who lives here: the getting-started checklist asks whether anybody
        /// else has joined yet, and a problem's row says who is on it.
        public var members: IdentifiedArrayOf<User> = []
        /// Every bill and every problem, as the server sent them. "Needs you"
        /// is worked out from these against `now` rather than filtered once
        /// on arrival: a bill crosses into the three-day window at midnight
        /// and a problem passes its date in the afternoon, and neither sends a
        /// push when it does.
        public var bills: [Bill] = []
        public var issues: [HouseIssue] = []
        /// The house's pinned notes, newest first, at most one more than Today
        /// draws so the card can say "N more". Read through `notes:pinned`,
        /// which is bounded on the server: Today never reads the board.
        public var pinnedNotes: [Note] = []
        /// Which of the tab's subscriptions have answered.
        ///
        /// Each part of the screen waits on its own answer, so a screen made
        /// of six queries appears in six pieces rather than waiting for the
        /// slowest — and an answer that has not arrived is never mistaken for
        /// one that arrived empty.
        public var loaded: Loaded = []

        public struct Loaded: OptionSet, Equatable, Sendable {
            public let rawValue: Int
            public init(rawValue: Int) { self.rawValue = rawValue }
            public static let stats = Loaded(rawValue: 1 << 0)
            public static let tasks = Loaded(rawValue: 1 << 1)
            public static let upcoming = Loaded(rawValue: 1 << 2)
            public static let members = Loaded(rawValue: 1 << 3)
            public static let bills = Loaded(rawValue: 1 << 4)
            public static let issues = Loaded(rawValue: 1 << 5)
            public static let notes = Loaded(rawValue: 1 << 6)
        }

        /// Tonight's dinner and the calendar's offer of one, handed down by
        /// the tab container, which owns the one dinner sheet the whole tab
        /// bar shares.
        public var tonight: MealPlan?
        public var dinnerSuggestion: EventOccurrence?
        /// Whether the household has a movie round open, also handed down.
        public var movieRoundIsOpen = false
        /// What the dock over the tab bar is showing right now, handed down so
        /// Today never says the same thing twice: the dock is on screen here
        /// too, so a movie round, tonight's dinner or an event about to start
        /// that it already shows is left out of Today's sections. Nothing is
        /// lost — the dock is the way in.
        public var dock: DockItem = .add
        /// The container's clock, which moves on every half minute. Today reads
        /// the time of day off it — "Tuesday evening" — and so does the
        /// decision about which chores are due.
        public var now: Date

        /// Chores ticked here a moment ago, kept on screen long enough for the
        /// tick to be seen — and to be taken back — before the row leaves.
        public var justTicked: Set<TaskID> = []
        /// Whether the chore list has been opened past its first few rows.
        public var showsAllChores = false

        /// Problems taken on here a moment ago: their card raises a hand and,
        /// if it no longer needs anybody, stays long enough for that to be seen.
        public var justClaimed: Set<IssueID> = []
        /// Bills that were on the cards and have since been paid, as they
        /// were: the card is stamped before it goes. Cleared once the stamp
        /// has been seen.
        public var paidBills: [Bill] = []

        /// The open movie round, and what its tile shows: films this person
        /// has not swiped, and a few posters. `nil` until the round answers.
        public var roundID: PollID?
        public var filmsLeft: Int?
        public var roundPosters: [URL] = []
        public var watchlistPosters: [URL] = []
        /// Whether the open round's films are being read. A restarted `.task`
        /// starts over without forgetting what the tile already shows.
        public var isRoundWatched = false
        /// "N more" was tapped: every card is drawn.
        public var showsAllNeeds = false

        @Presents public var alert: AlertState<Action.Alert>?

        /// Whether the household has already been asked about notifications.
        /// Persisted, so the soft ask happens once per install rather than on
        /// every visit to this tab.
        @Shared(.hasAskedForNotifications) public var hasAskedForNotifications: Bool
        /// A first run is on its way through Plus and the first shopping item,
        /// which present over Today; the question waits its turn so neither is
        /// dropped. Set and released by `MainFeature`.
        public var holdsNotificationAsk = false

        /// Which sections show, when, and in what order. Live: saving
        /// Customize rearranges this screen without anything being sent to it.
        @Shared(.todayLayoutRaw) public var layoutRaw: String
        @Shared(.todaySetupDone) public var setupDone: Bool
        @Shared(.placesInColour) public var inColour: Bool

        public init(homeID: HomeID, user: User? = nil, now: Date = Date()) {
            self.homeID = homeID
            self.user = user
            self.now = now
        }

        public var layout: TodayLayout { TodayLayout(raw: layoutRaw) }

        /// Every finished chore on the Done list, when and by whom — what the
        /// companion grows from. A chore ticked a moment ago has no time yet;
        /// it counts when the server's copy arrives with one.
        public var completions: [Completion] {
            tasks.compactMap { task in
                guard task.isCompleted, let at = task.completedAt?.date else { return nil }
                return Completion(at: at, by: task.completedBy)
            }
        }

        /// Bills already late or due within `needsYouBillDays`, soonest first.
        public var billsDue: [Bill] {
            bills
                .filter { !$0.isArchived && $0.daysUntilDue(now: now) <= HomeFeature.needsYouBillDays }
                .sorted { $0.dueDate.date < $1.dueDate.date }
        }

        /// Open problems that are urgent or past their date, worst first.
        public var urgentIssues: [HouseIssue] {
            issues
                .filter { $0.isOpen && ($0.severity == .urgent || $0.isOverdue(now: now)) }
                .sorted {
                    ($0.isOverdue(now: now) ? 0 : 1, -$0.severity.rank)
                        < ($1.isOverdue(now: now) ? 0 : 1, -$1.severity.rank)
                }
        }

        // MARK: Chores

        /// The chores that belong on Today: anything late or due today,
        /// whoever has it, then this person's own and anybody's that nobody
        /// has taken. Everybody else's undated chores live on the Tasks list.
        ///
        /// It used to be the five newest chores *created*, finished ones
        /// included — so a chore struck through yesterday could push today's
        /// out of sight.
        public var chores: [HouseTask] {
            let me = user?.id
            let today = Calendar.current.startOfDay(for: now)
            func tier(_ task: HouseTask) -> Int? {
                if let due = task.dueDate?.date {
                    if due < today { return 0 }
                    if Calendar.current.isDate(due, inSameDayAs: now) { return 1 }
                }
                if task.assignedTo == me, me != nil { return 2 }
                if task.assignedTo == nil { return 3 }
                return nil
            }
            return tasks
                .filter { !$0.isCompleted || justTicked.contains($0.id) }
                .compactMap { task in tier(task).map { (task, $0) } }
                .sorted { lhs, rhs in
                    if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                    switch (lhs.0.dueDate?.date, rhs.0.dueDate?.date) {
                    case let (l?, r?) where l != r: return l < r
                    case (_?, nil): return true
                    case (nil, _?): return false
                    default: return Timestamp.newestFirst(lhs.0.created, rhs.0.created)
                    }
                }
                .map(\.0)
        }

        static func threePosters(_ paths: [String?]) -> [URL] {
            var urls: [URL] = []
            for path in paths {
                guard let url = TMDbImageWidth.url(for: path, width: .w185), !urls.contains(url) else { continue }
                urls.append(url)
                if urls.count == 3 { break }
            }
            return urls
        }

        /// How many rows the chore list shows before "N more".
        static let choreLimit = 4

        public var visibleChores: ArraySlice<HouseTask> {
            showsAllChores ? chores[...] : chores.prefix(Self.choreLimit)
        }

        public var hiddenChoreCount: Int { showsAllChores ? 0 : max(chores.count - Self.choreLimit, 0) }

        // MARK: Needs you

        /// Something wrong in the house, with a date that has passed or a
        /// severity that will not wait.
        public enum Alarm: Equatable, Identifiable, Sendable {
            case issue(HouseIssue)
            case bill(Bill)

            public var id: String {
                switch self {
                case let .issue(issue): "issue-\(issue.id.rawValue)"
                case let .bill(bill): "bill-\(bill.id.rawValue)"
                }
            }
        }

        /// Everything "Needs you" holds, worst first: urgent or overdue
        /// problems, then bills by due date.
        public var needs: [Alarm] {
            urgentIssues.map(Alarm.issue) + billsDue.map(Alarm.bill)
        }

        /// The one thing that gets the big card: an urgent problem or a bill
        /// already late. A normal day has none — a card drawn every day for
        /// whatever happens to be first stops meaning anything.
        public var hero: Alarm? {
            guard layout.visibility(of: .needsYou) != .off else { return nil }
            if let issue = urgentIssues.first { return .issue(issue) }
            if let bill = billsDue.first(where: { $0.urgency(now: now) == .overdue }) { return .bill(bill) }
            return nil
        }

        /// What "Needs you" lists under the card.
        public var needsRows: [Alarm] {
            needs.filter { $0 != hero }
        }

        // MARK: The cards

        /// One card on Today: something that waits on somebody.
        public enum Need: Equatable, Identifiable, Sendable {
            case issue(HouseIssue)
            case bill(Bill)
            case chore(HouseTask)

            public var id: String {
                switch self {
                case let .issue(issue): "issue-\(issue.id.rawValue)"
                case let .bill(bill): "bill-\(bill.id.rawValue)"
                case let .chore(task): "chore-\(task.id.rawValue)"
                }
            }
        }

        /// How many cards are drawn before "N more".
        public static let needsLimit = 4

        /// Whether the movie tile can be drawn at all, and so whether its
        /// rounds and watchlists are worth reading.
        public var wantsMovies: Bool { inColour && layout.visibility(of: .movieNight) != .off }

        /// What the cards hold, most urgent first: problems and bills whose
        /// date has passed or will not wait, this person's late and today's
        /// chores (and the ones nobody took), then problems nobody has.
        ///
        /// Wider than `needs`, which is what the sentence and the plain look
        /// read: a card carries its own action, so it can hold what a row
        /// could only point at. A chore or a problem just dealt with stays for
        /// a beat, so the card can answer before it leaves.
        public var todayNeeds: [Need] {
            guard layout.visibility(of: .needsYou) != .off else { return [] }
            let today = Calendar.current.startOfDay(for: now)
            var ranked: [(rank: Int, need: Need)] = []

            let urgent = urgentIssues
            for issue in urgent {
                ranked.append((issue.isOverdue(now: now) ? 0 : 1, .issue(issue)))
            }

            let paidIDs = Set(paidBills.map(\.id))
            for bill in paidBills { ranked.append((rank(bill), .bill(bill))) }
            for bill in billsDue where !paidIDs.contains(bill.id) {
                ranked.append((rank(bill), .bill(bill)))
            }

            let me = user?.id
            // Tasks set to Off keeps chores off Today, cards included.
            for task in layout.visibility(of: .tasks) == .off ? [] : chores {
                guard let due = task.dueDate?.date,
                      Calendar.current.startOfDay(for: due) <= today,
                      task.assignedTo == nil || task.assignedTo == me
                else { continue }
                ranked.append((due < today ? 3 : 5, .chore(task)))
            }

            let urgentIDs = Set(urgent.map(\.id))
            for issue in issues where issue.isOpen && !urgentIDs.contains(issue.id)
                && (issue.assignedTo == nil || justClaimed.contains(issue.id)) {
                ranked.append((7, .issue(issue)))
            }

            // Stable within a rank: each source is already in its own order.
            return ranked.enumerated()
                .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
                .map(\.element.need)
        }

        private func rank(_ bill: Bill) -> Int {
            switch bill.urgency(now: now) {
            case .overdue: 2
            case .dueToday: 4
            case .dueSoon, .upcoming: 6
            }
        }

        /// The chores the sheet lists under the cards: not the ones a card
        /// already holds.
        public var sheetChores: [HouseTask] {
            let carded = Set(todayNeeds.compactMap { need in
                if case let .chore(task) = need { task.id } else { nil }
            })
            return chores.filter { !carded.contains($0.id) }
        }

        // MARK: The tiles

        /// The dinner tile is the big picture of tonight, so unlike the plain
        /// card it stays while the dock says the same in a line.
        public var showsTonightTile: Bool {
            switch layout.visibility(of: .tonight) {
            case .off: false
            case .always: true
            case .automatic: tonight != nil || dinnerSuggestion != nil
            }
        }

        /// Automatic: a round is open, it is a weekend evening, or there are
        /// films waiting on the watchlists.
        public var showsMovieTile: Bool {
            switch layout.visibility(of: .movieNight) {
            case .off: false
            case .always: true
            case .automatic: movieNightIsTimely || !watchlistPosters.isEmpty
            }
        }

        public var posters: [URL] { roundPosters.isEmpty ? watchlistPosters : roundPosters }

        // MARK: Coming up

        /// What is coming, not what is under way — the dock above the tab bar
        /// already says what is happening now.
        public var comingUp: [EventOccurrence] {
            // A meeting that can be joined stays while it is under way: this
            // is where Join is when the dock is not showing it.
            Array(upcoming.filter {
                $0 != dockEvent && ($0.canJoin(at: now) || (!$0.isInProgress && $0.start > now))
            }.prefix(4))
        }

        /// The event the dock is showing, if it is showing one.
        var dockEvent: EventOccurrence? {
            switch dock {
            case let .happening(occurrence), let .startingSoon(occurrence), let .dinnerSuggestion(occurrence),
                 let .nextEvent(occurrence): occurrence
            default: nil
            }
        }

        /// Whether the dock is already showing tonight's dinner.
        var dockShowsDinner: Bool {
            switch dock {
            case .dinner, .dinnerSuggestion, .dinnerUndecided: true
            default: false
            }
        }

        /// Whether Today draws the movie-night row: not while the dock is
        /// showing the open round — that was the same row twice, one above the
        /// other.
        public var showsMovieNight: Bool {
            if case .movieRound = dock { return false }
            return layout.visibility(of: .movieNight) == .always || movieNightIsTimely
        }

        /// Events in the next seven days, the way the counters count them.
        public var eventsThisWeek: Int {
            let horizon = now.addingTimeInterval(7 * 24 * 3600)
            return upcoming.count { $0.start <= horizon }
        }

        // MARK: Counters

        /// The counters that are asking for something. "0 to buy" is good
        /// news, and a row of zeros under "Nothing to do" was the clearest
        /// sign the old Today was talking for the sake of it.
        public var counters: [Counter] {
            var counters: [Counter] = []
            if stats.shoppingItems > 0 { counters.append(.shopping(stats.shoppingItems)) }
            if stats.unreadMessages > 0 { counters.append(.unread(stats.unreadMessages)) }
            if stats.openIssues > 0 { counters.append(.problems(stats.openIssues)) }
            if eventsThisWeek > 0 { counters.append(.events(eventsThisWeek)) }
            return counters
        }

        public enum Counter: Equatable, Hashable, Sendable {
            case shopping(Int), unread(Int), problems(Int), events(Int)
        }

        // MARK: Pinned note

        /// How many pinned notes Today draws; the rest are "N more".
        public static let pinnedShown = 2

        public var shownPinnedNotes: [Note] { Array(pinnedNotes.prefix(Self.pinnedShown)) }
        /// Pinned notes beyond the two drawn. `pinnedNotes` is bounded on the
        /// server, so past a handful this reads "N+" rather than a count.
        public var morePinnedNotes: Int { max(pinnedNotes.count - Self.pinnedShown, 0) }

        // MARK: Movie night

        /// Whether Automatic shows the movie-night row: while a round is open,
        /// and on Friday and Saturday evenings, which is when people ask.
        public var movieNightIsTimely: Bool {
            if movieRoundIsOpen { return true }
            let calendar = Calendar.current
            let weekday = calendar.component(.weekday, from: now)
            let hour = calendar.component(.hour, from: now)
            return (weekday == 6 || weekday == 7) && hour >= DockItem.eveningStarts
        }

        // MARK: Getting started

        public enum SetupStep: String, CaseIterable, Identifiable, Sendable {
            case invite, firstChore, dinner
            public var id: String { rawValue }
        }

        /// The steps already done, read off the household rather than ticked
        /// by hand, so the list can never claim something that is not true.
        public var finishedSetup: Set<SetupStep> {
            var done: Set<SetupStep> = []
            if members.count > 1 { done.insert(.invite) }
            if !tasks.isEmpty { done.insert(.firstChore) }
            if tonight != nil { done.insert(.dinner) }
            return done
        }

        /// The checklist a new household gets in place of the welcome sheet.
        ///
        /// Only for a household that is actually new: nothing at all written
        /// down yet — no chores, nothing to buy, no notes, nothing in the
        /// calendar — whether or not anybody else has joined. A household that
        /// simply does not use chores is not new, and neither is somebody who
        /// has kept a year of shopping lists on their own; a "Getting started"
        /// card over either would be talking to somebody who is not there.
        ///
        /// Not drawn while the answers are still arriving, or it would flash
        /// for everybody — and not on a members list that never arrived: a
        /// real answer always includes the person asking, so an empty one is
        /// a read that failed, not a household of nobody.
        public var showsSetup: Bool {
            guard !setupDone, !members.isEmpty,
                  loaded.contains([.members, .tasks, .stats, .upcoming])
            else { return false }
            let isEmpty = tasks.isEmpty && stats.shoppingItems == 0 && stats.notes == 0 && upcoming.isEmpty
            guard isEmpty else { return false }
            return finishedSetup.count < SetupStep.allCases.count
        }

        // MARK: The sentence

        /// The day in one sentence, from the parts in `GlanceClause`.
        ///
        /// At most three: what is wrong, then tonight, then chores, then what
        /// is next — and "All clear" when the first three have nothing to say,
        /// because a quiet day led by "Ece's birthday on Friday" reads like a
        /// reminder somebody forgot to finish.
        public var glance: [GlanceClause] {
            var clauses: [GlanceClause] = []
            if let hero {
                clauses.append(.alarm(hero))
            } else if let first = needs.first {
                clauses.append(.alarm(first))
            }
            if let event = upcoming.first(where: { $0.isInProgress && !$0.isAllDay }) {
                clauses.append(.happening(event))
            } else if let event = upcoming.first(where: {
                !$0.isAllDay && !$0.isMultiDay && $0.start > now
                    && Calendar.current.isDate($0.start, inSameDayAs: now)
            }) {
                clauses.append(.eventToday(event))
            } else if let tonight {
                clauses.append(.tonight(tonight))
            }
            // Late or due today — the backlog of undated chores is on the
            // list below, but it is not what makes today a busy day, and
            // counting it meant a household with any backlog never read
            // "All clear".
            let endOfToday = Calendar.current.date(
                byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)
            ) ?? now
            let due = chores.count { task in
                guard !task.isCompleted, let date = task.dueDate?.date else { return false }
                return date < endOfToday
            }
            if due > 0 { clauses.append(.chores(due)) }
            guard !clauses.isEmpty else { return [] }
            if clauses.count < 3, let next = comingUp.first(where: {
                !Calendar.current.isDate($0.start, inSameDayAs: now)
            }) {
                clauses.append(.next(next))
            }
            return Array(clauses.prefix(3))
        }

        /// "Tuesday evening" — the eyebrow over the sentence.
        public var dayPart: DayPart { DayPart(now) }

        /// The name to greet: the first word of what the household calls this
        /// person, rather than a whole handle like "muratcankoc".
        public var greetingName: String? {
            guard let name = user?.displayName.split(separator: " ").first else { return nil }
            return String(name)
        }

        /// Whether "Tonight" is drawn: Automatic shows a dinner somebody has
        /// decided or the calendar is offering, because those are facts.
        /// Undecided, it stays off Today — the dock asks in the evening, and
        /// asking every morning is the nag the old card was.
        public var showsTonight: Bool {
            // In the evening the dock carries tonight's dinner, and opens the
            // same sheet this card does.
            if dockShowsDinner { return false }
            return switch layout.visibility(of: .tonight) {
            case .off: false
            case .always: true
            case .automatic: tonight != nil || dinnerSuggestion != nil
            }
        }
    }

    public enum Action: Equatable {
        case task
        case statsUpdated(HomeStats)
        /// Plus turned on or off: start or stop the reads it gates.
        case proChanged(Bool)
        case billsUpdated([Bill])
        case issuesUpdated([HouseIssue])
        case pinnedNotesUpdated([Note])
        case tasksUpdated([HouseTask])
        case upcomingEventsUpdated([EventOccurrence])
        case membersUpdated([User])
        case loadFailed(AppError)
        /// One of the quiet reads failed: its part stops waiting, with nothing
        /// in it, and nobody is shown an alert over a section that would only
        /// ever have said "nothing here".
        case partFailed(State.Loaded)
        case taskToggled(TaskID)
        /// A claimed problem's moment on its card is over.
        case claimSettled(IssueID)
        /// The PAID stamp has been seen.
        case paidSettled(BillID)
        case showAllNeeds
        /// Customize or the plain look changed whether the movie tile can show.
        case movieTileChanged
        case roundsUpdated([Poll])
        case roundUpdated(PollDetail)
        case watchlistUpdated([StoredMovie])
        /// Join, on a meeting's chip in Coming up.
        case joinTapped(EventOccurrence)
        case toggleFailed(TaskID, wasCompleted: Bool, AppError)
        /// A ticked chore's moment on screen is over.
        case tickSettled(TaskID)
        case showMoreChoresTapped
        /// "I'll handle it" on an urgent problem.
        case issueClaimed(IssueID)
        case claimFailed(IssueID, previous: UserID?, AppError)
        case setupStepTapped(State.SetupStep)
        case setupClosed
        /// Asks about notifications if nobody has yet. Sent by `.task`.
        case askForNotificationsIfNeeded
        /// The tab has settled and nobody has been asked about notifications
        /// yet. Raised by an effect rather than from `.task` directly so the
        /// prompt lands on a drawn screen, not a blank one.
        case notificationPromptReady
        /// The first run is over: the notification question may go up now.
        case releaseNotificationAsk
        case notificationAuthorizationAnswered(Bool)
        /// Bubbled to the tab container, which owns navigation.
        case delegate(Delegate)
        case alert(PresentationAction<Alert>)

        public enum Delegate: Equatable {
            case openShoppingList
            case openNotes
            case openMessages
            case openMovieNight
            case openTasks
            /// The chore split. The tab holds no contribution state of its own
            /// — the screen behind this subscribes when it opens.
            case openContributions
            case openRecipe(Recipe)
            case openCalendar
            case openIssues
            case openFinance
            /// One problem, opened at itself.
            case openIssue(IssueID)
            case openStats
            case openCustomize
            /// Today's reminder for an account with no name.
            case openEditName
            case openEvent(EventOccurrence)
            /// Opening an event the tab only knows the *id* of — the occasion
            /// a meal plan points at.
            case openEventID(EventID, CalendarDay)
            /// Deciding, accepting or dressing up tonight's dinner: the sheet
            /// for all three belongs to the container.
            case decideDinner
            case acceptDinnerSuggestion
            case makeOccasion
            /// Inviting somebody, which lives in Settings with the invite code.
            case openInvite
            /// Adding a chore where the person is, in Add anything — not a
            /// trip to the chore list to find its add button.
            case addChore
            /// Permission was just granted here. `AppFeature` answers by asking
            /// iOS for a token and registering it with the backend.
            case notificationsEnabled
        }

        public enum Alert: Equatable {
            case enableNotifications
        }
    }

    private enum CancelID { case stats, tasks, events, members, bills, issues, pinned, rounds, round, watchlist }

    /// How close a bill has to be before Today mentions it. Closer than the
    /// Finance screen's "due soon" week: Today is for what needs doing now.
    static let needsYouBillDays = 3

    /// How long a ticked chore stays on Today: long enough to see the tick
    /// land, and to tap it again if it was the wrong one.
    static let tickLinger: Duration = .milliseconds(1200)

    @Dependency(\.stats) var statsClient
    @Dependency(\.notes) var notesClient
    @Dependency(\.finance) var financeClient
    @Dependency(\.issues) var issuesClient
    @Dependency(\.tasks) var tasksClient
    @Dependency(\.events) var eventsClient
    @Dependency(\.homes) var homesClient
    @Dependency(\.push) var push
    @Dependency(\.openURL) var openURL
    @Dependency(\.continuousClock) var clock
    @Dependency(\.polls) var pollsClient
    @Dependency(\.movies) var moviesClient

    public init() {}

    /// The same capped agenda At a glance reads, so the week's count is the
    /// same number in both places.
    private func eventsEffect(_ homeID: HomeID) -> Effect<Action> {
        .run { send in
            for try await events in eventsClient.upcoming(homeID, 20) {
                await send(.upcomingEventsUpdated(events))
            }
        } catch: { _, send in
            // An empty calendar is the normal case, and a list that cannot
            // load is not worth an alert over the whole tab.
            await send(.partFailed(.upcoming))
        }
        .cancellable(id: CancelID.events, cancelInFlight: true)
    }

    private func issuesEffect(_ homeID: HomeID) -> Effect<Action> {
        .run { send in
            for try await board in issuesClient.board(homeID) {
                await send(.issuesUpdated(board.issues))
            }
        } catch: { _, send in
            await send(.partFailed(.issues))
        }
        .cancellable(id: CancelID.issues, cancelInFlight: true)
    }

    private func pinnedNotesEffect(_ homeID: HomeID) -> Effect<Action> {
        .run { send in
            for try await notes in notesClient.pinned(homeID) {
                await send(.pinnedNotesUpdated(notes))
            }
        } catch: { _, send in
            await send(.partFailed(.notes))
        }
        .cancellable(id: CancelID.pinned, cancelInFlight: true)
    }

    private func billsEffect(_ homeID: HomeID) -> Effect<Action> {
        .run { send in
            for try await bills in financeClient.bills(homeID) {
                await send(.billsUpdated(bills))
            }
        } catch: { _, send in
            await send(.partFailed(.bills))
        }
        .cancellable(id: CancelID.bills, cancelInFlight: true)
    }

    /// The movie tile's round and posters, read only while the tile can show.
    /// Quiet on failure: it draws popcorn instead.
    private func moviesEffect(_ state: inout State) -> Effect<Action> {
        state.isRoundWatched = false
        guard state.wantsMovies else {
            state.roundID = nil
            state.filmsLeft = nil
            state.roundPosters = []
            state.watchlistPosters = []
            return .merge(
                .cancel(id: CancelID.rounds),
                .cancel(id: CancelID.round),
                .cancel(id: CancelID.watchlist)
            )
        }
        let homeID = state.homeID
        return .merge(
            .run { send in
                for try await polls in pollsClient.byHome(homeID) {
                    await send(.roundsUpdated(polls))
                }
            } catch: { _, _ in }
            .cancellable(id: CancelID.rounds, cancelInFlight: true),

            .run { send in
                for try await movies in moviesClient.allMovies(homeID) {
                    await send(.watchlistUpdated(movies))
                }
            } catch: { _, _ in }
            .cancellable(id: CancelID.watchlist, cancelInFlight: true)
        )
    }

    /// A paid bill's card goes once its stamp has been seen. One that is not
    /// drawn (behind "N more", Off, or the plain look) has nothing to see it,
    /// so it goes now.
    private func settleUndrawnBills(_ state: inout State) {
        guard !state.paidBills.isEmpty else { return }
        let limit = state.showsAllNeeds ? Int.max : State.needsLimit
        let drawn = state.inColour ? Set(state.todayNeeds.prefix(limit).map(\.id)) : []
        state.paidBills.removeAll { !drawn.contains(State.Need.bill($0).id) }
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                let homeID = state.homeID
                return .merge(
                    .run { send in
                        for try await stats in statsClient.forHome(homeID) {
                            await send(.statsUpdated(stats))
                        }
                    } catch: { error, send in
                        await send(.loadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.stats, cancelInFlight: true),

                    .run { send in
                        // Only the rows; the Done window that travels with them
                        // is the Tasks screen's business.
                        for try await list in tasksClient.byHome(homeID) {
                            await send(.tasksUpdated(list.tasks))
                        }
                    } catch: { error, send in
                        await send(.loadFailed(AppError(error)))
                    }
                    .cancellable(id: CancelID.tasks, cancelInFlight: true),

                    eventsEffect(homeID),

                    .run { send in
                        for try await members in homesClient.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, send in
                        await send(.partFailed(.members))
                    }
                    .cancellable(id: CancelID.members, cancelInFlight: true),

                    // "Needs you": the two things in the house with a date that
                    // can pass. Quiet on failure — the section simply stays
                    // away, which is also what it does when all is well.
                    state.pro.isPro ? billsEffect(homeID) : .send(.partFailed(.bills)),

                    // Problems are Plus as well: no read for a house without it.
                    state.pro.isPro ? issuesEffect(homeID) : .send(.partFailed(.issues)),

                    // Notes are free, so this read is too. Bounded on the
                    // server (a handful of rows), so it is kept even while the
                    // section is Off and turning it on in Customize is instant.
                    pinnedNotesEffect(homeID),

                    moviesEffect(&state),

                    .send(.askForNotificationsIfNeeded)
                )

            case let .proChanged(isPro):
                let homeID = state.homeID
                if isPro {
                    return .merge(billsEffect(homeID), issuesEffect(homeID))
                }
                // Let go of the reads and what they brought: the bills and the
                // problems are read-only history now, and Today does not draw
                // them. The calendar is free and stays.
                state.bills = []
                state.paidBills = []
                state.issues = []
                state.loaded.formUnion([.bills, .issues])
                return .merge(
                    .cancel(id: CancelID.bills),
                    .cancel(id: CancelID.issues)
                )

            // The one place a newcomer is asked about notifications. Everyone
            // lands here — creating a home and joining one both end on this
            // tab — and it is the first screen where the ask means something,
            // because there is finally a household to be notified about.
            case .askForNotificationsIfNeeded:
                guard !state.hasAskedForNotifications, !StoreDemo.suppressesPrompts
                else { return .none }
                return .run { send in
                    // A permission sheet over a tab that has not finished
                    // drawing reads as an ambush.
                    try? await clock.sleep(for: .seconds(1.5))
                    guard await push.authorizationStatus() == .notDetermined
                    else { return }
                    await send(.notificationPromptReady)
                }

            case let .billsUpdated(bills):
                state.loaded.insert(.bills)
                guard bills != state.bills else { return .none }
                // A bill that was on a card and has been paid since keeps its
                // card for the stamp, wherever it was paid from.
                let shown = state.billsDue
                state.bills = bills
                let due = Set(state.billsDue.map(\.id))
                for old in shown where !due.contains(old.id) {
                    guard let new = bills.first(where: { $0.id == old.id }),
                          new.lastPaidAt != nil, new.lastPaidAt != old.lastPaidAt,
                          !state.paidBills.contains(where: { $0.id == old.id })
                    else { continue }
                    state.paidBills.append(old)
                }
                settleUndrawnBills(&state)
                return .none

            case let .paidSettled(id):
                state.paidBills.removeAll { $0.id == id }
                return .none

            case .showAllNeeds:
                state.showsAllNeeds = true
                return .none

            case .movieTileChanged:
                return moviesEffect(&state)

            case let .roundsUpdated(polls):
                let open = polls
                    .filter { $0.kind == .movie && $0.isOpen }
                    .max { Timestamp.newestFirst($1.created, $0.created) }?.id
                let changed = open != state.roundID
                guard changed || !state.isRoundWatched else { return .none }
                state.isRoundWatched = true
                if changed || open == nil {
                    state.roundID = open
                    state.filmsLeft = nil
                    state.roundPosters = []
                }
                guard let open else { return .cancel(id: CancelID.round) }
                return .run { send in
                    for try await detail in pollsClient.detail(open) {
                        await send(.roundUpdated(detail))
                    }
                } catch: { _, _ in }
                .cancellable(id: CancelID.round, cancelInFlight: true)

            case let .roundUpdated(detail):
                guard detail.poll.id == state.roundID else { return .none }
                let voted = Set(detail.myVotes.map(\.targetExternalID))
                let items = detail.items.sorted { ($0.order ?? 0) < ($1.order ?? 0) }
                let left = items.filter { !voted.contains($0.externalID) }
                if state.filmsLeft != left.count { state.filmsLeft = left.count }
                let posters = State.threePosters((left.isEmpty ? items : left).map(\.thumbnailURL))
                if state.roundPosters != posters { state.roundPosters = posters }
                return .none

            case let .watchlistUpdated(movies):
                let posters = State.threePosters(
                    movies.sorted { Timestamp.newestFirst($0.created, $1.created) }.map(\.poster)
                )
                if state.watchlistPosters != posters { state.watchlistPosters = posters }
                return .none

            case let .pinnedNotesUpdated(notes):
                state.loaded.insert(.notes)
                guard notes != state.pinnedNotes else { return .none }
                state.pinnedNotes = notes
                return .none

            case let .issuesUpdated(issues):
                state.loaded.insert(.issues)
                guard issues != state.issues else { return .none }
                state.issues = issues
                settleUndrawnBills(&state)
                return .none

            // A read that failed quietly still stops its part of the screen
            // waiting. Without this a dead `finance:bills` left the sentence
            // greyed out for as long as the tab was open.
            case let .partFailed(part):
                state.loaded.insert(part)
                return .none

            case let .statsUpdated(stats):
                state.loaded.insert(.stats)
                guard stats != state.stats else { return .none }
                state.stats = stats
                return .none

            case let .membersUpdated(members):
                state.loaded.insert(.members)
                let incoming = IdentifiedArray(uniqueElements: members)
                guard incoming != state.members else { return .none }
                state.members = incoming
                return .none

            case let .upcomingEventsUpdated(events):
                // Marked answered before the comparison below, not after: a
                // household with nothing coming delivers an empty array that
                // matches the initial state, and an early return would leave it
                // waiting forever.
                state.loaded.insert(.upcoming)
                guard events != state.upcoming else { return .none }
                state.upcoming = events
                return .none

            case let .tasksUpdated(tasks):
                state.loaded.insert(.tasks)
                var incoming = IdentifiedArray(uniqueElements: tasks)
                // A chore ticked a moment ago keeps the tick the person just
                // gave it until its moment is over, even if the push carrying
                // the write has not landed yet.
                for id in state.justTicked {
                    incoming[id: id]?.isCompleted = state.tasks[id: id]?.isCompleted ?? true
                }
                guard incoming != state.tasks else { return .none }
                state.tasks = incoming
                settleUndrawnBills(&state)
                return .none

            case let .loadFailed(error):
                // Everything stops waiting, not just the query that failed:
                // `loadFailed` does not say which one it was.
                state.loaded = [.stats, .tasks, .upcoming, .members, .bills, .issues, .notes]
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .joinTapped(occurrence):
                guard let url = occurrence.meetingLink?.url else { return .none }
                return .run { _ in await openURL(url) }

            case let .taskToggled(id):
                guard let task = state.tasks[id: id] else { return .none }
                let newValue = !task.isCompleted
                // Optimistic: the checkbox answers the tap immediately, and the
                // live subscription confirms it a moment later. Confirms only —
                // the failure carries the value to put back, because nothing
                // else will.
                state.tasks[id: id]?.isCompleted = newValue
                state.justTicked.insert(id)
                return .merge(
                    .run { _ in
                        try await tasksClient.setCompleted(id, newValue)
                    } catch: { error, send in
                        await send(.toggleFailed(id, wasCompleted: task.isCompleted, AppError(error)))
                    },
                    .run { send in
                        try await clock.sleep(for: Self.tickLinger)
                        await send(.tickSettled(id))
                    }
                    .cancellable(id: id, cancelInFlight: true)
                )

            case let .tickSettled(id):
                state.justTicked.remove(id)
                return .none

            case let .toggleFailed(id, wasCompleted, error):
                // The write never happened, so the server has nothing to push
                // and no correction is on its way. The checkbox goes back here
                // or it stays wrong until something unrelated reloads the list.
                state.tasks[id: id]?.isCompleted = wasCompleted
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .showMoreChoresTapped:
                state.showsAllChores = true
                return .none

            case let .issueClaimed(id):
                guard let me = state.user?.id,
                      let index = state.issues.firstIndex(where: { $0.id == id })
                else { return .none }
                let previous = state.issues[index].assignedTo
                guard previous != me else { return .none }
                state.issues[index].assignedTo = me
                state.justClaimed.insert(id)
                return .merge(
                    .run { _ in
                        try await issuesClient.assign(id, me)
                    } catch: { error, send in
                        await send(.claimFailed(id, previous: previous, AppError(error)))
                    },
                    .run { send in
                        try await clock.sleep(for: Self.tickLinger)
                        await send(.claimSettled(id))
                    }
                )

            case let .claimSettled(id):
                state.justClaimed.remove(id)
                return .none

            case let .claimFailed(id, previous, error):
                if let index = state.issues.firstIndex(where: { $0.id == id }) {
                    state.issues[index].assignedTo = previous
                }
                state.justClaimed.remove(id)
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case let .setupStepTapped(step):
                switch step {
                case .invite: return .send(.delegate(.openInvite))
                case .firstChore: return .send(.delegate(.addChore))
                case .dinner: return .send(.delegate(.decideDinner))
                }

            // Put away. It does not come back; everything on it is reachable
            // from where it always lives.
            case .setupClosed:
                state.$setupDone.withLock { $0 = true }
                return .none

            case .releaseNotificationAsk:
                state.holdsNotificationAsk = false
                return .send(.askForNotificationsIfNeeded)

            case .notificationPromptReady:
                // Held while a first run presents its own screens: not marked
                // as asked, so it is raised again when they are done.
                guard !state.holdsNotificationAsk else { return .none }
                // Marked as asked the moment the alert goes up, not when it is
                // answered: dismissing it is an answer too, and iOS only ever
                // shows its own prompt once.
                state.$hasAskedForNotifications.withLock { $0 = true }
                state.alert = .enableNotifications
                return .none

            case .alert(.presented(.enableNotifications)):
                return .run { send in
                    await send(.notificationAuthorizationAnswered(
                        push.requestAuthorization()
                    ))
                }

            case let .notificationAuthorizationAnswered(granted):
                guard granted else { return .none }
                return .send(.delegate(.notificationsEnabled))

            case .delegate, .alert:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}

/// One part of Today's sentence.
public enum GlanceClause: Equatable, Sendable {
    case alarm(HomeFeature.State.Alarm)
    case happening(EventOccurrence)
    case eventToday(EventOccurrence)
    case tonight(MealPlan)
    case chores(Int)
    case next(EventOccurrence)
}

/// Morning, afternoon, evening or night — said with the weekday in front.
public enum DayPart: Equatable, Sendable {
    case morning, afternoon, evening, night

    public init(_ date: Date, calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 5..<12: self = .morning
        case 12..<DockItem.eveningStarts: self = .afternoon
        case DockItem.eveningStarts..<22: self = .evening
        default: self = .night
        }
    }
}

extension AlertState where Action == HomeFeature.Action.Alert {
    /// The soft ask that stands in front of the system prompt.
    ///
    /// iOS shows its own prompt exactly once per install and a "Don't Allow"
    /// is only reversible in Settings.app, so the reason comes first and the
    /// real prompt only follows a yes.
    static var enableNotifications: Self {
        AlertState {
            TextState(String(localized: L10n.notificationsPromptTitle))
        } actions: {
            ButtonState(action: .enableNotifications) {
                TextState(String(localized: L10n.notificationsPromptAllow))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.notificationsPromptNotNow))
            }
        } message: {
            TextState(String(localized: L10n.notificationsPromptMessage))
        }
    }
}
