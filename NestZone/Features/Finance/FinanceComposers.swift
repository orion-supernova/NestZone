import ComposableArchitecture
import Foundation

// The four sheets the Finance screen presents.
//
// They share one habit worth stating once: an amount is *edited as text* and
// stored as whole minor units. Not a `Decimal` binding with a currency format
// style — that field opens already holding "€0.00", so entering a number starts
// with deleting one, every time. A plain string starts empty, shows its
// placeholder, and is parsed by `Money.parse`, which is forgiving about which
// separator a person's keyboard gave them.

// MARK: - Expense

/// Adding or editing one expense.
///
/// The split is the substance of this sheet, not the amount. Three modes, each
/// with a live preview of what every person ends up carrying — the preview is
/// the point, because "two shares for us and one for the lodger" is an
/// abstraction until you can see it land as three numbers.
@Reducer
public struct ExpenseComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var members: IdentifiedArrayOf<User>
        public var currentUserID: UserID?
        /// This expense's own currency. A household can hold a 500-lira bill
        /// and a 20-dollar one at once, so it travels on the document rather
        /// than being a property of the home.
        public var currency: String
        /// What the household already writes in, offered first in the picker.
        public var knownCurrencies: [String]
        /// The expense being edited, if this is an edit.
        public var editing: Expense?

        public var title = ""
        public var amountText = ""
        public var category: SpendCategory = .groceries
        public var paidBy: UserID
        public var spentAt: Date
        public var note = ""

        /// How the person is dividing it. Percent and adjustments are ways of
        /// *typing* a split: they are sent as the server's shares and exact
        /// modes, so what is stored is always one of the three it knows, and
        /// the amounts always add up to the total.
        public var style: SplitStyle = .equal
        /// What the server is told. Percent is shares with the percentages as
        /// weights; an adjusted equal split is exact amounts.
        public var mode: SplitMode { style.serverMode }
        /// Typed percentages, as typed.
        public var percents: [UserID: String] = [:]
        /// Typed adjustments (plus or minus) on top of an equal split.
        public var adjusts: [UserID: String] = [:]
        /// Who an equal split covers. Everybody, until somebody says otherwise.
        public var participants: Set<UserID> = []
        /// Weights for a share split, keyed by member.
        public var weights: [UserID: Double] = [:]
        /// Typed amounts for an exact split, as they were typed.
        public var exact: [UserID: String] = [:]

        public var isSubmitting = false
        public var inlineError: String?
        /// Bumped to shake the amount field when the exact split does not add
        /// up. A refusal has to be felt, not just read.
        public var shakes = 0

        /// The calendar event this expense is being logged against, when the
        /// composer was opened from one.
        ///
        /// Carried through untouched and never shown: "which event" was already
        /// answered by which button was pressed, and a picker here would be a
        /// second way to get it wrong. The sheet is otherwise identical, which
        /// is the point — money spent on a party is an ordinary expense that
        /// happens to know what it was for, and a simpler composer for events
        /// would be a second splitting model to keep in step with the server's.
        public var eventID: EventID?

        /// The house problem this receipt belongs to, when the composer was
        /// opened from one — the plumber, the part, the replacement kettle.
        ///
        /// Carried on exactly the same terms as `eventID` above, and for the
        /// same reason: "which repair" was already answered by which button was
        /// pressed, and a picker here would be a second way to get it wrong. A
        /// simpler composer for repairs would be a second splitting model to
        /// keep in step with the server's — and a plumber's bill is split
        /// across a household like anything else.
        public var issueID: IssueID?

        public init(
            homeID: HomeID,
            members: IdentifiedArrayOf<User>,
            currentUserID: UserID?,
            currency: String,
            knownCurrencies: [String] = [],
            defaultDate: Date = Date(),
            editing: Expense? = nil,
            eventID: EventID? = nil,
            issueID: IssueID? = nil,
            suggestedTitle: String? = nil,
            /// Named apart from the stored property on purpose: `category` here
            /// would shadow it, and the `editing` branch below assigns to the
            /// property unqualified.
            defaultCategory: SpendCategory? = nil
        ) {
            self.eventID = eventID
            self.issueID = issueID
            self.homeID = homeID
            self.members = members
            self.currentUserID = currentUserID
            self.currency = currency
            self.knownCurrencies = knownCurrencies
            self.editing = editing

            // A new expense was almost always paid by whoever is typing it in.
            self.paidBy = editing?.paidBy ?? currentUserID ?? members.first?.id ?? UserID("")
            self.spentAt = editing?.spentAt.date ?? defaultDate

            if let editing {
                title = editing.title
                amountText = Money.editableText(editing.amount, currency: editing.currency)
                category = editing.category
                note = editing.note ?? ""
                style = SplitStyle(editing.splitMode)
                // A split that was typed as percentages has weights that add
                // up to a hundred and are not whole shares: reopen it as one.
                if editing.splitMode == .shares, let typed = editing.weights, !typed.isEmpty {
                    let sum = typed.reduce(0) { $0 + $1.weight }
                    let isWhole = typed.allSatisfy { $0.weight == $0.weight.rounded() && $0.weight <= 12 }
                    if abs(sum - 100) < 0.005, !isWhole {
                        style = .percent
                        percents = Dictionary(uniqueKeysWithValues: typed.map {
                            ($0.userID, ExpenseComposerFeature.percentText(Int(($0.weight * 100).rounded())))
                        })
                    }
                }
                participants = Set(editing.splits.filter { $0.amount > 0 }.map(\.userID))
                // Reopening restores the shares that were *typed*, not the
                // amounts they resolved to — otherwise editing the total of a
                // 2:1 split silently turns it into an exact one.
                weights = Dictionary(
                    uniqueKeysWithValues: (editing.weights ?? []).map { ($0.userID, $0.weight) }
                )
                exact = Dictionary(
                    uniqueKeysWithValues: editing.splits.map {
                        ($0.userID, Money.editableText($0.amount, currency: editing.currency))
                    }
                )
            } else {
                participants = Set(members.ids)
                weights = Dictionary(uniqueKeysWithValues: members.ids.map { ($0, 1.0) })
                // Opened from an event, the title is nearly always the event's
                // — "Saturday's party", then the amount. Pre-filled rather than
                // placeheld so it is saved if nobody edits it, and still
                // entirely replaceable.
                if let suggestedTitle {
                    title = suggestedTitle
                }
                // A repair is not groceries. The caller that already knows what
                // kind of spend this is says so, rather than leaving somebody to
                // correct the picker on every receipt.
                if let defaultCategory { category = defaultCategory }
            }
        }

        public var isEditing: Bool { editing != nil }

        /// The total, in whole minor units — the only form the server accepts.
        public var amountMinor: Int { Money.parse(amountText, currency: currency) }

        /// What *this household* writes in, for the picker's own section. The
        /// full ISO list is the picker's business, not the composer's — it was
        /// built here only because the old `Menu` had nowhere else to get it.
        public var currencyOptions: [String] { knownCurrencies }

        /// Members in a stable order, the payer's own row first.
        public var orderedMembers: [User] {
            members.sorted { lhs, rhs in
                if lhs.id == currentUserID { return true }
                if rhs.id == currentUserID { return false }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                    == .orderedAscending
            }
        }

        /// What each person would end up carrying, as the sheet currently
        /// stands. The same arithmetic the server will run, so the preview and
        /// the stored ledger cannot disagree by a cent.
        public var preview: [ExpenseSplit] {
            switch style {
            case .percent:
                return SplitMath.byWeight(amountMinor, weights: percentWeights)
            case .adjust:
                return adjustedSplits ?? []
            case .equal:
                return SplitMath.evenly(
                    amountMinor,
                    among: orderedMembers.map(\.id).filter { participants.contains($0) }
                )
            case .shares:
                return SplitMath.byWeight(
                    amountMinor,
                    weights: orderedMembers.compactMap { member in
                        guard let weight = weights[member.id], weight > 0 else { return nil }
                        return ExpenseWeight(userID: member.id, weight: weight)
                    }
                )
            case .exact:
                return orderedMembers.compactMap { member in
                    guard let typed = exact[member.id] else { return nil }
                    let minor = Money.parse(typed, currency: currency)
                    return minor > 0 ? ExpenseSplit(userID: member.id, amount: minor) : nil
                }
            }
        }

        /// The typed percentages as weights; the server divides by their sum,
        /// so the parts add up to the total whatever was typed.
        var percentWeights: [ExpenseWeight] {
            orderedMembers.compactMap { member in
                guard let value = Self.number(percents[member.id]), value > 0 else { return nil }
                return ExpenseWeight(userID: member.id, weight: value)
            }
        }

        public var percentTotal: Double { percentWeights.reduce(0) { $0 + $1.weight } }

        /// Hundredths of a percent still to hand out; negative when over.
        public var percentRemainderBasis: Int { Int(((100 - percentTotal) * 100).rounded()) }

        /// What each adjusted person carries: the expense less everybody's
        /// adjustments, split evenly, then the adjustments put back on. `nil`
        /// when that leaves somebody below nothing.
        public var adjustedSplits: [ExpenseSplit]? {
            let people = orderedMembers.map(\.id).filter { participants.contains($0) }
            guard !people.isEmpty else { return nil }
            let adjustments = Dictionary(uniqueKeysWithValues: people.map { ($0, adjustment(of: $0)) })
            let pool = amountMinor - adjustments.values.reduce(0, +)
            guard pool >= 0 else { return nil }
            let base = SplitMath.evenly(pool, among: people)
            let result = base.map {
                ExpenseSplit(userID: $0.userID, amount: $0.amount + (adjustments[$0.userID] ?? 0))
            }
            guard result.allSatisfy({ $0.amount >= 0 }) else { return nil }
            return result.filter { $0.amount > 0 }
        }

        /// A signed adjustment in minor units. A leading minus is a minus.
        public func adjustment(of userID: UserID) -> Int {
            guard var text = adjusts[userID]?.trimmingCharacters(in: .whitespaces), !text.isEmpty else {
                return 0
            }
            var sign = 1
            if let first = text.first, first == "-" || first == "\u{2212}" {
                sign = -1
                text.removeFirst()
            }
            return sign * Money.parse(text, currency: currency)
        }

        static func number(_ text: String?) -> Double? {
            guard let text else { return nil }
            return Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        }

        public func share(of userID: UserID) -> Int {
            preview.first { $0.userID == userID }?.amount ?? 0
        }

        /// What the typed amounts add up to, for the exact mode's running
        /// total.
        public var exactTotal: Int { preview.reduce(0) { $0 + $1.amount } }

        /// How far the exact split is from the expense. Zero means it balances;
        /// the sign says which way it is out.
        public var exactRemainder: Int { amountMinor - exactTotal }

        public var isBalanced: Bool {
            switch style {
            case .exact: exactRemainder == 0
            case .percent: percentRemainderBasis == 0 && !percentWeights.isEmpty
            case .adjust: adjustedSplits != nil
            case .equal, .shares: true
            }
        }

        /// Whether the equal split currently covers the whole household, or
        /// only the person filling the sheet in. The two presets are states to
        /// be in, not actions to fire, so they show which one is already true.
        public var isEveryone: Bool { participants == Set(members.ids) }

        public var isOnlyMe: Bool {
            guard let me = currentUserID else { return false }
            return participants == [me]
        }

        public var canSubmit: Bool {
            guard !isSubmitting else { return false }
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            guard amountMinor > 0 else { return false }
            guard !preview.isEmpty else { return false }
            return isBalanced
        }

        /// The payload this sheet would write.
        var payload: NewExpense {
            NewExpense(
                homeID: homeID,
                title: title,
                amount: amountMinor,
                currency: currency,
                category: category,
                paidBy: paidBy,
                spentAt: spentAt,
                mode: mode,
                // Participants travel whatever the mode: the server reads them
                // for an equal split and uses them as its membership check for
                // the other two.
                participants: orderedMembers.map(\.id).filter { participants.contains($0) },
                weights: style == .percent ? percentWeights : orderedMembers.compactMap { member in
                    guard let weight = weights[member.id], weight > 0 else { return nil }
                    return ExpenseWeight(userID: member.id, weight: weight)
                },
                exact: preview,
                note: note,
                eventID: eventID,
                issueID: issueID
            )
        }
    }

    public enum Action: BindableAction {
        case submitTapped
        case participantToggled(UserID)
        case weightChanged(UserID, Double)
        case everyoneTapped
        case onlyMeTapped
        case deleteTapped
        case saved
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        @CasePathable
        public enum Delegate: Equatable {
            case saved
            /// Hands the delete back to the screen, which already has an
            /// undoable path for it.
            case deleteRequested(ExpenseID)
        }
    }

    @Dependency(\.paywall) var paywall
    /// Money is Plus: saving asks for the paywall.
    @Shared(.pro) var pro: ProStatus

    @Dependency(\.finance) var finance

    public init() {}

    /// What needs Plus here, so a free house gets the paywall at the tap and
    /// not the server's refusal after it.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .submitTapped: true
        default: false
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            if Self.writes(action), !MoneyPlan.allows(.expenses, pro: pro) {
                return .run { _ in paywall.request(MoneyPlan.feature(for: .expenses)) }
            }
            switch action {
            case .submitTapped:
                guard state.canSubmit else {
                    // An exact split that does not add up is the one refusal
                    // this sheet makes, so it says which way it is out rather
                    // than just going grey.
                    if !state.isBalanced, state.style == .percent {
                        state.shakes += 1
                        let off = Self.percentText(abs(state.percentRemainderBasis))
                        state.inlineError = String(localized: state.percentRemainderBasis < 0
                            ? L10n.moneyPercentOver(off)
                            : L10n.moneyPercentShort(off))
                    } else if !state.isBalanced, state.style == .adjust {
                        state.shakes += 1
                        state.inlineError = String(localized: L10n.moneyAdjustTooBig)
                    } else if !state.isBalanced {
                        state.shakes += 1
                        // Which side of the total the shares fall on is the
                        // whole of what the person has to do next, and "%@ out"
                        // does not say it.
                        let off = Money.text(
                            abs(state.exactRemainder),
                            currency: state.currency
                        )
                        state.inlineError = String(localized: state.exactRemainder < 0
                            ? L10n.financeExactOffOver(off)
                            : L10n.financeExactOff(off))
                    }
                    return .none
                }
                state.isSubmitting = true
                state.inlineError = nil
                let payload = state.payload
                let editing = state.editing?.id
                return .run { send in
                    if let editing {
                        try await finance.updateExpense(editing, payload)
                    } else {
                        try await finance.createExpense(payload)
                    }
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .participantToggled(id):
                if state.participants.contains(id) {
                    // Never down to nobody: an expense split between no one has
                    // no meaning, and the save button going grey with no
                    // explanation is not an answer.
                    guard state.participants.count > 1 else { return .none }
                    state.participants.remove(id)
                } else {
                    state.participants.insert(id)
                }
                return .none

            case let .weightChanged(id, weight):
                state.weights[id] = max(0, weight)
                return .none

            case .everyoneTapped:
                state.participants = Set(state.members.ids)
                return .none

            case .onlyMeTapped:
                guard let me = state.currentUserID else { return .none }
                state.participants = [me]
                return .none

            case .deleteTapped:
                guard let id = state.editing?.id else { return .none }
                return .send(.delegate(.deleteRequested(id)))

            case .saved:
                state.isSubmitting = false
                return .send(.delegate(.saved))

            case let .failed(error):
                state.isSubmitting = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                state.shakes += 1
                return .none

            // Switching mode carries the equal split's participants into the
            // other two, so a person who has already said "not the lodger" does
            // not have to say it twice.
            case .binding(\.style):
                let everyone = state.orderedMembers.map(\.id).filter { state.participants.contains($0) }
                switch state.style {
                case .equal:
                    break
                case .shares:
                    for member in state.members {
                        if state.weights[member.id] == nil {
                            state.weights[member.id] = state.participants.contains(member.id) ? 1 : 0
                        }
                    }
                case .percent:
                    if state.percents.isEmpty {
                        // Seeded with an even split that already adds up to a
                        // hundred, which is the commonest place to start.
                        let seeded = SplitMath.evenly(10_000, among: everyone)
                        state.percents = Dictionary(
                            uniqueKeysWithValues: seeded.map { ($0.userID, Self.percentText($0.amount)) }
                        )
                    }
                case .adjust:
                    break
                case .exact:
                    // Seeded with the equal split, which is both the commonest
                    // starting point and a set of numbers that already adds up.
                    let seeded = SplitMath.evenly(state.amountMinor, among: everyone)
                    state.exact = Dictionary(
                        uniqueKeysWithValues: seeded.map {
                            ($0.userID, Money.editableText($0.amount, currency: state.currency))
                        }
                    )
                }
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}

extension ExpenseComposerFeature {
    /// Hundredths of a percent as the text a person would type: "40", "33.33".
    static func percentText(_ basis: Int) -> String {
        basis % 100 == 0 ? String(basis / 100) : String(format: "%.2f", Double(basis) / 100)
    }
}

/// The ways of dividing an expense a person can pick. Five faces, three
/// server modes: see `ExpenseComposerFeature.State.style`.
public enum SplitStyle: String, CaseIterable, Hashable, Sendable, Identifiable {
    case equal, shares, percent, adjust, exact

    public var id: String { rawValue }

    public init(_ mode: SplitMode) {
        switch mode {
        case .equal: self = .equal
        case .shares: self = .shares
        case .exact: self = .exact
        }
    }

    public var serverMode: SplitMode {
        switch self {
        case .equal: .equal
        case .shares, .percent: .shares
        case .exact, .adjust: .exact
        }
    }

    public var title: LocalizedStringResource {
        switch self {
        case .equal: L10n.financeSplitEqual
        case .shares: L10n.financeSplitShares
        case .percent: L10n.moneySplitPercent
        case .adjust: L10n.moneySplitAdjust
        case .exact: L10n.financeSplitExact
        }
    }
}

// MARK: - Bill

/// Adding or editing a recurring bill.
@Reducer
public struct BillComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var members: IdentifiedArrayOf<User>
        /// This bill's own currency — the rent in one, the streaming service in
        /// another, and neither converted behind anybody's back.
        public var currency: String
        public var knownCurrencies: [String]
        public var editing: Bill?

        public var title = ""
        public var amountText = ""
        public var category: SpendCategory = .utilities
        public var cycle: BillCycle = .monthly
        public var dueDate: Date
        public var responsible: UserID?
        /// Whether paying it splits across the household.
        public var autoSplit = true
        /// Whether the payment is split by shares instead of evenly.
        public var usesShares = false
        /// Who shares a payment. Everybody until somebody says otherwise.
        public var participants: Set<UserID> = []
        public var weights: [UserID: Double] = [:]
        /// "Last day of the month": the bill keeps to the 31st, so a short
        /// month never pulls it earlier for good.
        public var isLastDay = false
        /// What the editor opened with, so an untouched date and toggle keep
        /// the anchor the bill already has.
        var openedDue: Date?
        var openedLastDay = false
        /// Whole days before the due date to nudge everyone. A set, because the
        /// order they were tapped in is not information.
        public var reminders: Set<Int> = []

        public var isSubmitting = false
        public var inlineError: String?
        public var shakes = 0
        @Presents public var alert: AlertState<Action.Alert>?

        public init(
            homeID: HomeID,
            members: IdentifiedArrayOf<User>,
            currency: String,
            knownCurrencies: [String] = [],
            editing: Bill? = nil
        ) {
            self.homeID = homeID
            self.members = members
            self.currency = currency
            self.knownCurrencies = knownCurrencies
            self.editing = editing
            // A new bill defaults to next month rather than to today: a bill
            // due the moment it is created would open the screen already
            // overdue.
            self.dueDate = editing?.dueDate.date
                ?? Calendar.current.date(byAdding: .month, value: 1, to: Date())
                ?? Date()

            if let editing {
                title = editing.title
                amountText = Money.editableText(editing.amount, currency: editing.currency)
                category = editing.category
                cycle = editing.cycle
                responsible = editing.responsible
                autoSplit = editing.autoSplit
                reminders = Set(editing.reminders)
                usesShares = editing.splitMode == .shares
                participants = editing.splitParticipants.isEmpty
                    ? Set(members.ids) : Set(editing.splitParticipants)
                weights = Dictionary(
                    uniqueKeysWithValues: editing.splitWeights.map { ($0.userID, $0.weight) }
                )
                for id in members.ids where weights[id] == nil { weights[id] = participants.contains(id) ? 1 : 0 }
                isLastDay = editing.anchorDay == 31
                openedDue = editing.dueDate.date
                openedLastDay = isLastDay
            } else {
                participants = Set(members.ids)
                weights = Dictionary(uniqueKeysWithValues: members.ids.map { ($0, 1.0) })
                // A new bill gets one nudge the day before. The default that
                // makes a reminder feature useful is the one nobody has to find.
                reminders = [1]
            }
        }

        public var isEditing: Bool { editing != nil }
        public var amountMinor: Int { Money.parse(amountText, currency: currency) }
        /// What *this household* writes in, for the picker's own section. The
        /// full ISO list is the picker's business, not the composer's — it was
        /// built here only because the old `Menu` had nowhere else to get it.
        public var currencyOptions: [String] { knownCurrencies }

        /// What this bill will cost the household every month, which is the
        /// figure that makes a yearly subscription comparable to the rent.
        public var monthlyCost: Int { cycle.monthlyEquivalent(of: amountMinor) }

        public var canSubmit: Bool {
            !isSubmitting
                && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && amountMinor > 0
        }

        public var isEveryone: Bool { participants == Set(members.ids) }

        /// The day of the month the bill keeps to. Kept as it is while the
        /// date and the toggle are as the editor opened them; otherwise read
        /// off the date in the zone the bill is sent with.
        var anchorDay: Int? {
            guard anchors else { return nil }
            if let kept = editing?.anchorDay, let openedDue,
               isLastDay == openedLastDay, Calendar.current.isDate(dueDate, inSameDayAs: openedDue) {
                return kept
            }
            if isLastDay { return 31 }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone.current
            return calendar.component(.day, from: dueDate)
        }

        /// Whether the due date's day is worth pinning: only a bill that comes
        /// round by the month can drift.
        public var anchors: Bool { [.monthly, .quarterly, .yearly].contains(cycle) }

        /// Whether another nudge may be added.
        public var canAddReminder: Bool { reminders.count < Bill.maxReminders }

        var payload: NewBill {
            NewBill(
                homeID: homeID,
                title: title,
                amount: amountMinor,
                currency: currency,
                category: category,
                cycle: cycle,
                dueDate: dueDate,
                responsible: responsible,
                autoSplit: autoSplit,
                reminders: reminders.sorted(by: >),
                anchorDay: anchorDay,
                splitMode: !autoSplit ? nil : (usesShares ? .shares : (isEveryone ? nil : .equal)),
                participants: autoSplit && (usesShares || !isEveryone)
                    ? members.ids.filter { participants.contains($0) } : [],
                weights: autoSplit && usesShares
                    ? members.ids.compactMap { id in
                        guard let weight = weights[id], weight > 0 else { return nil }
                        return ExpenseWeight(userID: id, weight: weight)
                    } : []
            )
        }
    }

    public enum Action: BindableAction {
        case submitTapped
        case reminderToggled(Int)
        case participantToggled(UserID)
        case weightChanged(UserID, Double)
        case deleteTapped
        case saved
        case failed(AppError)
        case binding(BindingAction<State>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {
            case confirmDelete
        }

        public enum Delegate: Equatable {
            case saved
            case deleted(BillID)
        }
    }

    @Dependency(\.paywall) var paywall
    /// Money is Plus: saving asks for the paywall.
    @Shared(.pro) var pro: ProStatus

    @Dependency(\.finance) var finance

    public init() {}

    /// What needs Plus here, so a free house gets the paywall at the tap and
    /// not the server's refusal after it.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .submitTapped: true
        default: false
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            if Self.writes(action), !MoneyPlan.allows(.bills, pro: pro) {
                return .run { _ in paywall.request(MoneyPlan.feature(for: .bills)) }
            }
            switch action {
            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                let payload = state.payload
                let editing = state.editing?.id
                return .run { send in
                    if let editing {
                        try await finance.updateBill(editing, payload)
                    } else {
                        try await finance.createBill(payload)
                    }
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .participantToggled(id):
                if state.participants.contains(id) {
                    guard state.participants.count > 1 else { return .none }
                    state.participants.remove(id)
                    if (state.weights[id] ?? 0) > 0 { state.weights[id] = 0 }
                } else {
                    state.participants.insert(id)
                    if (state.weights[id] ?? 0) == 0 { state.weights[id] = 1 }
                }
                return .none

            case let .weightChanged(id, weight):
                state.weights[id] = max(0, weight)
                // A person with no share is not in it, and the other way round.
                if weight > 0 { state.participants.insert(id) } else if state.participants.count > 1 {
                    state.participants.remove(id)
                } else { state.weights[id] = 1 }
                return .none

            case let .reminderToggled(days):
                if state.reminders.contains(days) {
                    state.reminders.remove(days)
                } else {
                    // Silently capped rather than refused: the chips that
                    // cannot be added go dim, so there is nothing to explain.
                    guard state.canAddReminder else { return .none }
                    state.reminders.insert(days)
                }
                return .none

            case .deleteTapped:
                guard state.editing != nil else { return .none }
                // Asked here rather than after the sheet closes: a confirmation
                // that appears on the screen behind the thing it is about has
                // lost the only context that made it answerable.
                state.alert = .confirmDeleteBill()
                return .none

            case .alert(.presented(.confirmDelete)):
                guard let id = state.editing?.id else { return .none }
                return .send(.delegate(.deleted(id)))

            case .saved:
                state.isSubmitting = false
                return .send(.delegate(.saved))

            case let .failed(error):
                state.isSubmitting = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                state.shakes += 1
                return .none

            case .binding, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }
}

extension AlertState where Action == BillComposerFeature.Action.Alert {
    /// Deleting a bill. Says what survives it, because "delete" on a bill that
    /// has been paid for a year reasonably looks like it takes the history too.
    static func confirmDeleteBill() -> Self {
        AlertState {
            TextState(String(localized: L10n.financeDeleteBillTitle))
        } actions: {
            ButtonState(role: .destructive, action: .confirmDelete) {
                TextState(String(localized: L10n.commonDelete))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.financeDeleteBillMessage))
        }
    }
}

// MARK: - Paying a bill

/// Recording a payment against a bill.
///
/// Prefilled with the bill's own amount, and editable, because half of a
/// household's bills are variable: the power bill is "about ninety" and the
/// water bill is whatever the meter said.
@Reducer
public struct PayBillFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var bill: Bill
        public var members: IdentifiedArrayOf<User>
        public var currentUserID: UserID?
        /// How many ways it splits, for the "each of you pays" line.
        public var memberCount: Int

        public var amountText: String
        public var paidBy: UserID
        public var isSubmitting = false
        public var inlineError: String?

        public init(
            bill: Bill,
            members: IdentifiedArrayOf<User>,
            currentUserID: UserID?,
            memberCount: Int
        ) {
            self.bill = bill
            self.members = members
            self.currentUserID = currentUserID
            self.memberCount = max(memberCount, 1)
            self.amountText = Money.editableText(bill.amount, currency: bill.currency)
            self.paidBy = currentUserID ?? bill.responsible ?? members.first?.id ?? UserID("")
        }

        public var amountMinor: Int { Money.parse(amountText, currency: bill.currency) }

        /// What one person carries, if the bill splits. The number people
        /// actually want before they agree to pay it.
        public var perPerson: Int {
            guard bill.autoSplit else { return amountMinor }
            return SplitMath.evenShare(amountMinor, ways: memberCount)
        }

        /// How far this payment is from the bill's usual figure. `nil` when it
        /// is exactly the expected amount, which is most of the time.
        public var difference: Int? {
            let delta = amountMinor - bill.amount
            return delta == 0 ? nil : delta
        }

        public var canSubmit: Bool { !isSubmitting && amountMinor > 0 }
    }

    public enum Action: BindableAction {
        case payTapped
        case paid
        case alreadyPaid(UserID?)
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case paid(BillID)
            /// Somebody paid it first (`nil` when the server does not say who).
            case alreadyPaid(BillID, by: UserID?)
            /// The bill moved while the sheet was open.
            case changed(BillID)
        }
    }

    @Dependency(\.paywall) var paywall
    /// Money is Plus: paying asks for the paywall.
    @Shared(.pro) var pro: ProStatus

    @Dependency(\.finance) var finance

    public init() {}

    /// What needs Plus here, so a free house gets the paywall at the tap and
    /// not the server's refusal after it.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .payTapped: true
        default: false
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            if Self.writes(action), !MoneyPlan.allows(.bills, pro: pro) {
                return .run { _ in paywall.request(MoneyPlan.feature(for: .bills)) }
            }
            switch action {
            case .payTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                let id = state.bill.id
                let payer = state.paidBy
                // Only sent when it differs, so an unchanged bill is paid for
                // exactly what it says rather than for a round-tripped copy of
                // its own figure.
                let override = state.amountMinor == state.bill.amount ? nil : state.amountMinor
                let due = state.bill.dueDate
                return .run { send in
                    let answer = try await finance.payBill(id, payer, override, due)
                    await send(answer.alreadyPaid ? .alreadyPaid(answer.paidBy) : .paid)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .paid:
                state.isSubmitting = false
                return .send(.delegate(.paid(state.bill.id)))

            case let .alreadyPaid(by):
                state.isSubmitting = false
                return .send(.delegate(.alreadyPaid(state.bill.id, by: by)))

            case let .failed(error):
                state.isSubmitting = false
                if case .refused(.billChanged) = error {
                    return .send(.delegate(.changed(state.bill.id)))
                }
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}

// MARK: - Budget

/// Setting the monthly ceiling for one category.
@Reducer
public struct BudgetEditorFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var category: SpendCategory
        /// Which categories this sheet may be pointed at. Creating offers every
        /// category without a ceiling yet; editing offers only its own, because
        /// moving a budget to another category is a different budget.
        public var choosableCategories: [SpendCategory]
        /// A budget's own currency. Spend is counted against it in that
        /// currency alone — a grocery budget set in lira must not fill up
        /// because somebody bought coffee in euros.
        public var currency: String
        public var knownCurrencies: [String]
        public var editing: Budget?
        public var limitText: String
        public var isSubmitting = false
        public var inlineError: String?

        public init(
            homeID: HomeID,
            category: SpendCategory,
            choosableCategories: [SpendCategory] = [],
            currency: String,
            knownCurrencies: [String] = [],
            editing: Budget? = nil
        ) {
            self.homeID = homeID
            self.category = category
            self.choosableCategories = choosableCategories.isEmpty ? [category] : choosableCategories
            self.currency = currency
            self.knownCurrencies = knownCurrencies
            self.editing = editing
            self.limitText = editing.map { Money.editableText($0.limit, currency: $0.currency) } ?? ""
        }

        public var isEditing: Bool { editing != nil }
        /// What *this household* writes in, for the picker's own section. The
        /// full ISO list is the picker's business, not the composer's — it was
        /// built here only because the old `Menu` had nowhere else to get it.
        public var currencyOptions: [String] { knownCurrencies }
        /// Whether there is a choice to present at all.
        public var canChooseCategory: Bool { !isEditing && choosableCategories.count > 1 }
        public var limitMinor: Int { Money.parse(limitText, currency: currency) }
        public var canSubmit: Bool { !isSubmitting && limitMinor > 0 }

        /// Rounded suggestions, so setting a first budget is a tap rather than
        /// a decision about the exact number of cents.
        public var suggestions: [Int] {
            let scale = NSDecimalNumber(decimal: Money.scale(for: currency)).intValue
            return [50, 100, 200, 400].map { $0 * scale }
        }
    }

    public enum Action: BindableAction {
        case suggestionTapped(Int)
        case submitTapped
        case deleteTapped
        case saved
        case failed(AppError)
        case binding(BindingAction<State>)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case saved
            case deleted(BudgetID)
        }
    }

    @Dependency(\.paywall) var paywall
    /// Money is Plus: saving asks for the paywall.
    @Shared(.pro) var pro: ProStatus

    @Dependency(\.finance) var finance

    public init() {}

    /// What needs Plus here, so a free house gets the paywall at the tap and
    /// not the server's refusal after it.
    static func writes(_ action: Action) -> Bool {
        switch action {
        case .submitTapped: true
        default: false
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            if Self.writes(action), !MoneyPlan.allows(.budgets, pro: pro) {
                return .run { _ in paywall.request(MoneyPlan.feature(for: .budgets)) }
            }
            switch action {
            case let .suggestionTapped(minor):
                state.limitText = Money.editableText(minor, currency: state.currency)
                return .none

            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                let (homeID, category, limit, currency) =
                    (state.homeID, state.category, state.limitMinor, state.currency)
                return .run { send in
                    try await finance.setBudget(homeID, category, limit, currency)
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .deleteTapped:
                guard let id = state.editing?.id else { return .none }
                // No confirmation: a budget holds no history, and putting it
                // back is one tap on the category it came from.
                return .send(.delegate(.deleted(id)))

            case .saved:
                state.isSubmitting = false
                return .send(.delegate(.saved))

            case let .failed(error):
                state.isSubmitting = false
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}
