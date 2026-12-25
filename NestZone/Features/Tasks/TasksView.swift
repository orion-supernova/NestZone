import ComposableArchitecture
import SwiftUI

public struct TasksView: View {
    @Bindable var store: StoreOf<TasksFeature>

    @Environment(\.theme) private var theme
    @Environment(\.glassListStyle) private var listStyle
    @LivePlace private var place
    @Shared(.pro) private var pro

    /// Chores this person ticked on this screen, for the haptic. Counted at the
    /// tap rather than read off the chore, because the chore also changes when
    /// somebody else ticks it on their phone, and that is not this phone's to
    /// buzz for. Kept on the list rather than the row: in To do a ticked row
    /// leaves the list in the same frame as the tap, and a row that is already
    /// on its way out cannot be relied on to play anything.
    @State private var ticks = 0
    /// Chores just ticked here, as they were before the tick. The write has
    /// already gone; only the picture lags while the row leaves its sheet.
    @State private var leaving: [TaskID: Leaving] = [:]

    private struct Leaving {
        let before: HouseTask
        let tap: Int
    }

    public init(store: StoreOf<TasksFeature>) {
        self.store = store
    }

    /// A real `List`, so the swipe is the system's rather than a rebuild of it.
    ///
    /// This screen has now had all three: `.swipeActions` in a `LazyVStack`,
    /// where it compiled and did nothing; `SwipeToDelete`, which worked until
    /// the row's glass started leaning toward the finger and then won the touch
    /// about half the time; and this. `UISwipeActionsConfiguration` does not
    /// race anything, so the row keeps its lean and the swipe still lands.
    /// Recipes went the same way for the same reason.
    public var body: some View {
        List {
            TasksSceneryRow(store: store)

            InnerSwitch(
                options: Array(TasksFeature.State.Filter.allCases),
                selected: store.filter,
                title: { $0.title },
                inset: 0
            ) { store.filter = $0 }
            .glassListRow(insets: .init(
                top: 0,
                leading: Metrics.screenPadding,
                bottom: Metrics.stackSpacing,
                trailing: Metrics.screenPadding
            ))

            doneWindowNote

            list
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, Metrics.scrollBottomInset, for: .scrollContent)
        // Rows are exactly as tall as their card; without this the filter bar
        // is padded out to the system's 44pt minimum.
        .environment(\.defaultMinListRowHeight, 0)
        .background(Backdrop(tint: theme.accent))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(L10n.tasksScreenTitle))
        .navigationBarTitleDisplayMode(.inline)
        // The screen's tool first, the add nearest the bell (the bar's rule:
        // `sessionToolbar`).
        .segmentToolbar {
            // A header control, not a card over the rows: tried as a strip at
            // the top of a list, the split read as a very large first task.
            ToolbarItem(placement: .topBarLeading) {
                Button { store.send(.contributionsTapped) } label: {
                    Image(systemName: "chart.pie")
                }
                .tint(.primary)
                .accessibilityLabel(Text(L10n.contributionsSectionTitle))
                .accessibilityIdentifier("TasksContributionsButton")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { store.send(.composeTapped) } label: {
                    Image(systemName: "plus").barAddInk()
                }
                .accessibilityLabel(Text(L10n.tasksComposeTitle))
            }
        }
        // After the toolbar so the search is first in the bar, the add last.
        .segmentSearchable(text: $store.searchText, prompt: Text(L10n.tasksSearchPlaceholder))
        .task { await store.send(.task).finish() }
        .hostedSheet(item: $store.scope(
            state: \.destination?.compose, action: \.destination.compose
        )) { ComposeTaskSheet(store: $0) }
        .alert($store.scope(state: \.alert, action: \.alert))
        // Above the floating tab bar, not under it: the offer is worth nothing
        // if the bar is sitting on the button.
        .overlay(alignment: .bottom) {
            if let pending = store.pendingRemoval {
                UndoToast(
                    pending.kind == .archive
                        ? L10n.tasksTaskArchived(pending.task.title)
                        : L10n.tasksTaskDeleted(pending.task.title),
                    symbol: pending.kind == .archive ? "archivebox" : "trash"
                ) {
                    store.send(.undoRemovalTapped)
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.bottom, Metrics.scrollBottomInset)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.spring, value: store.visible)
        .animation(Motion.spring, value: store.pendingRemoval)
        .sensoryFeedback(.success, trigger: ticks)
    }

    /// What happens to a chore after it is ticked, said above the list it
    /// happens to rather than under it.
    ///
    /// The Done list is bounded — it has to be, or it is every chore the
    /// household has ever finished sitting on top of the ones it has not — and
    /// a bounded list that does not say so reads as one that lost things. So it
    /// says so, before the rows rather than after them: this is the scope of
    /// what you are about to read, and scope belongs at the top. Underneath a
    /// screenful of chores it was something you found only by scrolling past
    /// everything it was meant to explain.
    ///
    /// The destination is a glass capsule, the same control the Home, Finance
    /// and Issues screens use to reach the full version of a summary. It was a
    /// leading chevron, which in a list is the disclosure idiom — it promises
    /// to unfold something in place, and this pushes a screen.
    ///
    /// The sentence itself comes from the filter — see `scopeNote`. To do gets
    /// none, and so gets no block at all.
    @ViewBuilder
    private var doneWindowNote: some View {
        if let note = store.state.scopeNote, !store.isLoading {
            HStack(alignment: .top, spacing: 12) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // Text alone, like every other capsule of this kind in the app.
                // A symbol beside it costs about a quarter of the width the
                // sentence needs, and on a small phone that is two more lines
                // of wrap to save a glyph nobody was reading.
                Button { store.send(.openArchiveTapped) } label: {
                    Text(L10n.tasksArchiveButton)
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .fixedSize()
            }
            .glassListRow(insets: .init(
                top: 0,
                leading: Metrics.screenPadding,
                bottom: Metrics.stackSpacing,
                trailing: Metrics.screenPadding
            ))
        }
    }

    private var held: [TaskID: HouseTask] { leaving.mapValues(\.before) }

    /// What is on screen: the list, plus any row still on its way out.
    private var shown: [HouseTask] { store.state.visible(holding: held) }

    private func isLeaving(_ id: TaskID) -> Bool {
        leaving[id] != nil && store.tasks[id: id]?.isCompleted == true
    }

    /// Sent at the tap, always. Where a tick takes the row out of the list, a
    /// copy keeps its slot long enough to be seen going.
    private func toggle(_ task: HouseTask) {
        if isLeaving(task.id) {
            // A quick second tap: an ordinary untick.
            leaving[task.id] = nil
        } else if place != nil, store.filter == .open, store.tasks[id: task.id]?.isCompleted == false {
            let tap = ticks
            leaving[task.id] = Leaving(before: task, tap: tap)
            Task {
                try? await Task.sleep(for: .seconds(0.7))
                guard leaving[task.id]?.tap == tap else { return }
                withAnimation(Motion.spring) { leaving[task.id] = nil }
            }
        }
        store.send(.toggled(task.id))
    }

    @ViewBuilder
    private var list: some View {
        if store.isLoading {
            SkeletonList(rows: 5, height: 64)
                .glassListRow()
        } else if shown.isEmpty, !store.searchText.isEmpty {
            EmptyStateView(
                title: L10n.commonSearchEmptyTitle,
                message: L10n.commonSearchEmptyMessage,
                symbol: "magnifyingglass"
            )
            .padding(.top, 48)
            .glassListRow()
        } else if shown.isEmpty {
            // An empty Done tab is not an empty task list, and offering "Add a
            // task" under "Nothing to do" would be answering a question nobody
            // asked. The note below this already says where the older ones
            // went; this says why the list in front of them is short.
            if store.filter == .done {
                EmptyStateView(
                    title: L10n.tasksDoneEmptyTitle,
                    message: L10n.tasksDoneEmptyMessage,
                    symbol: "checkmark.seal"
                )
                .padding(.top, 48)
                .glassListRow()
            } else {
                EmptyStateView(
                    title: L10n.homeTasksEmptyTitle,
                    message: L10n.homeTasksEmptyMessage,
                    symbol: "checkmark.seal",
                    action: .init(title: L10n.tasksAddFirst) { store.send(.composeTapped) }
                )
                .padding(.top, 48)
                .glassListRow()
            }
        } else if place != nil {
            sheetList
        } else {
            ForEach(Array(store.visible.enumerated()), id: \.element.id) { index, task in
                row(task, index: index, position: nil, tone: .plain)
            }
        }
    }

    /// The list as paper: a heading, then its chores on one sheet, sheets in
    /// turn through the tones. "Who's doing what" sits beside the first.
    private var sheetList: some View {
        let sheets = store.state.sheets(holding: held)
        return ForEach(Array(sheets.enumerated()), id: \.element.id) { number, sheet in
            sheetHeading(sheet.kind, isFirst: number == 0)
            ForEach(Array(sheet.tasks.enumerated()), id: \.element.id) { index, task in
                row(
                    task,
                    index: number * 3 + index,
                    position: PaperRowPosition(index: index, count: sheet.tasks.count),
                    tone: sheet.kind.tone
                )
            }
        }
    }

    @ViewBuilder
    private func sheetHeading(_ kind: TasksFeature.State.Sheet.Kind, isFirst: Bool) -> some View {
        let title = kind.title
        if title != nil || isFirst {
            HStack(alignment: .firstTextBaseline) {
                if let title {
                    Text(title)
                        .displayFont(.title3)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                if isFirst {
                    Button { store.send(.contributionsTapped) } label: {
                        Text(L10n.contributionsSectionTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.accentText)
                            .frame(minHeight: 32)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                }
            }
            .glassListRow(insets: .init(
                top: isFirst ? 0 : 14, leading: Metrics.screenPadding + 4,
                bottom: 6, trailing: Metrics.screenPadding + 4
            ))
        }
    }

    private func row(_ task: HouseTask, index: Int, position: PaperRowPosition?, tone: PaperTone) -> some View {
        TaskListRow(
            task: task,
            assignee: store.state.assigneeName(for: task),
            isHeld: isLeaving(task.id),
            position: position,
            tone: tone,
            onTick: { ticks += 1 },
            onToggle: { toggle(task) }
        )
        // Only the first screenful is choreographed: List realises rows
        // as they scroll in, so staggering all of them would fade every
        // arriving row in behind a delay.
        .appearInPlace(index < 8 ? index : 0)
        // Rows that share a sheet lie against each other.
        .glassListRow(insets: .init(
            top: 0, leading: Metrics.screenPadding,
            bottom: position == nil ? listStyle.rowGap : 0, trailing: Metrics.screenPadding
        ))
        // A finished chore gets both verbs, because they are genuinely
        // different things to want and neither is a good guess at the
        // other: Archive files it and the record stays; Delete destroys
        // the record and stops to say so by name. An open chore gets
        // only Delete — nobody ever did it, so there is nothing to file
        // and nothing to warn about.
        //
        // Full swipe only where it is cheap. Carrying on past the edge
        // is a gesture for something you can shrug off, which archiving
        // is; on a finished row it would land on whichever of the two
        // buttons happened to be outermost.
        .swipeActions(edge: .trailing, allowsFullSwipe: !task.isCompleted) {
            // A row on its way out is only a picture: nothing to swipe.
            if !isLeaving(task.id) {
                Button(role: .destructive) {
                    store.send(.deleteTapped(task.id))
                } label: {
                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                }
            }

            if task.isCompleted {
                Button {
                    store.send(.archiveTapped(task.id))
                } label: {
                    // The lock is the glyph itself: a swipe button is
                    // not a view a badge can sit on.
                    Label { Text(L10n.tasksArchiveAction) } icon: {
                        Image(systemName: pro.isPro ? "archivebox" : PlusStyle.lockedSymbol)
                    }
                }
                .tint(Palette.warning)
            }
        }
    }
}

extension TasksFeature.State.Sheet.Kind {
    var title: LocalizedStringResource? {
        switch self {
        case .late: L10n.listsGroupLate
        case .today: L10n.listsGroupToday
        case .later: L10n.listsGroupLater
        case .finished: L10n.listsGroupFinished
        case .everything: L10n.listsGroupEverything
        case .found: nil
        }
    }

    var tone: PaperTone {
        switch self {
        case .today: .sun
        case .later: .rose
        case .late, .finished, .everything, .found: .plain
        }
    }
}

private struct TaskListRow: View {
    let task: HouseTask
    let assignee: String?
    /// Ticked and already sent; drawn here only while it leaves.
    let isHeld: Bool
    let position: PaperRowPosition?
    let tone: PaperTone
    /// The tap itself, for the haptic.
    let onTick: () -> Void
    let onToggle: () -> Void

    /// On its way up to the washing line.
    @State private var isLeaving = false

    /// Ticks from this row's own checkbox, for the pop. Local for the same
    /// reason the haptic is: a chore somebody else finished arrives as a plain
    /// change of glyph, not as a celebration of a tap nobody here made.
    @State private var pops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Just the card. The swipe is the List's, and it reaches VoiceOver as an
    /// action without being asked to.
    var body: some View {
        card
            // The sheet of paper flicks as the tick lands, then the row is
            // lifted off toward the line.
            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : pops) { content, angle in
                content.rotationEffect(.degrees(angle))
            } keyframes: { _ in
                CubicKeyframe(-1.6, duration: 0.09)
                CubicKeyframe(1.1, duration: 0.11)
                SpringKeyframe(0, duration: 0.22)
            }
            .scaleEffect(isLeaving ? 0.55 : 1, anchor: .top)
            .offset(y: isLeaving ? -48 : 0)
            .opacity(isLeaving ? 0 : 1)
            .accessibilityHidden(isHeld)
            // The tick and the strike get a beat, then the row goes.
            .task(id: isHeld) {
                guard isHeld else { return isLeaving = false }
                try? await Task.sleep(for: .seconds(0.45))
                guard !Task.isCancelled, !reduceMotion else { return }
                withAnimation(.easeIn(duration: 0.2)) { isLeaving = true }
            }
    }

    private var isDone: Bool { task.isCompleted || isHeld }

    private var card: some View {
        HStack(spacing: 12) {
            Button(action: toggle) {
                checkmark
                    // Squash, overshoot, settle: the box answers the thumb.
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? 0 : pops) { content, scale in
                        content.scaleEffect(scale)
                    } keyframes: { _ in
                        CubicKeyframe(0.8, duration: 0.08)
                        SpringKeyframe(1.18, duration: 0.12)
                        SpringKeyframe(1, duration: 0.15, spring: .init(duration: 0.15, bounce: 0.5))
                    }
                    .frame(width: 34, height: 34)
                    .contentShape(.circle)
                    .overlay { if position != nil { PaperPop(trigger: pops) } }
            }
            .buttonStyle(.pressable)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(isDone ? Palette.textSecondary : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    // The strikethrough is drawn by a second copy of the title
                    // whose letters are clear, so the line alone can be swept
                    // across — left to right as the chore is ticked, back the
                    // other way when it is reopened. It exists only while the
                    // chore is done, so an open row carries nothing extra.
                    .overlay(alignment: .leading) {
                        if isDone {
                            Text(task.title)
                                .font(.subheadline.weight(.medium))
                                .strikethrough(color: Palette.textSecondary)
                                .foregroundStyle(.clear)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .transition(strikeTransition)
                                .accessibilityHidden(true)
                        }
                    }

                // One line when it fits; otherwise the date goes under the kind
                // and the name. Never a wrap inside a piece: in Swedish the kind,
                // the name and "för 3 dagar sedan" don't fit one line, and a
                // line-wrapped "Städ-ning" read as two words. (A FlowLayout here
                // answered the row's zero-width probe with one piece per line and
                // made every row ~160 pt tall.)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        kindLabel
                        assigneeText
                        dueText
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            kindLabel
                            assigneeText
                        }
                        dueText
                    }
                }
            }

            Spacer(minLength: 0)

            if !isDone, task.priority != .medium {
                Badge(String(localized: task.priority.title), tint: task.priority.tint)
            }
        }
        .sheetRow(position, tone: tone)
        .animation(Motion.spring, value: isDone)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(task.isCompleted ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(L10n.tasksToggleAction), toggle)
    }

    private var kindLabel: some View {
        Label {
            Text(task.kind.title)
        } icon: {
            Image(systemName: task.kind.symbol)
        }
        .font(.caption)
        .foregroundStyle(.secondaryText)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder private var checkmark: some View {
        if position != nil {
            PaperCheck(isOn: isDone)
        } else {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isDone ? Palette.success : Palette.textSecondary)
                // The tick grows out of the ring rather than swapping in.
                .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp)))
        }
    }

    @ViewBuilder private var assigneeText: some View {
        if let assignee {
            HStack(spacing: 4) {
                // Whose it is, by the face the rest of the app knows them by.
                if position != nil, let id = task.assignedTo {
                    Avatar(initials: User.initials(from: assignee), seed: id.rawValue, size: 18, viewable: false)
                        .accessibilityHidden(true)
                }
                Text(assignee).font(.caption).foregroundStyle(.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder private var dueText: some View {
        if let due = task.dueDate {
            Text(due.date, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(task.isOverdue ? Palette.dangerText : Palette.textSecondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// Only ticking pops; reopening a chore is a correction, not an event.
    /// Under Reduce Motion the glyph still changes and the phone still taps —
    /// it is the squash and the overshoot that go.
    private func toggle() {
        if !task.isCompleted, !isHeld {
            pops += 1
            onTick()
        }
        onToggle()
    }

    private var strikeTransition: AnyTransition {
        reduceMotion ? .opacity : AnyTransition(Strike()).animation(.easeOut(duration: 0.25))
    }

    /// The strikethrough drawing itself across the title. A horizontal scale
    /// rather than a mask, because the letters on this layer are clear — all
    /// there is to stretch is the line, and a stretched line is a growing one.
    private struct Strike: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content.scaleEffect(x: phase.isIdentity ? 1 : 0.01, anchor: .leading)
        }
    }
}

struct ComposeTaskSheet: View {
    @Bindable var store: StoreOf<ComposeTaskFeature>

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $store.title) { Text(L10n.tasksTitleLabel) }
                        .textInputAutocapitalization(.sentences)
                    TextField(text: $store.details, axis: .vertical) {
                        Text(L10n.tasksDetailsLabel)
                    }
                    .lineLimit(2...5)
                }

                Section {
                    Picker(selection: $store.kind) {
                        ForEach(HouseTask.Kind.allCases, id: \.self) { kind in
                            Label { Text(kind.title) } icon: {
                                Image(systemName: kind.symbol)
                            }
                            .tag(kind)
                        }
                    } label: {
                        Text(L10n.tasksKindLabel)
                    }

                    Picker(selection: $store.priority) {
                        ForEach(HouseTask.Priority.allCases, id: \.self) { priority in
                            Text(priority.title).tag(priority)
                        }
                    } label: {
                        Text(L10n.tasksPriorityLabel)
                    }
                    .pickerStyle(.segmented)

                    Picker(selection: $store.assignee) {
                        Text(L10n.tasksAssigneeNone).tag(UserID?.none)
                        ForEach(store.members) { member in
                            Text(member.displayName).tag(UserID?.some(member.id))
                        }
                    } label: {
                        Text(L10n.tasksAssigneeLabel)
                    }
                }

                Section {
                    Toggle(isOn: $store.hasDueDate) { Text(L10n.tasksDueDateLabel) }
                    if store.hasDueDate {
                        DatePicker(
                            selection: $store.dueDate,
                            displayedComponents: [.date]
                        ) {
                            Text(L10n.tasksDueDateLabel)
                        }
                        .datePickerStyle(.graphical)
                    }
                }

                if let error = store.inlineError {
                    Section {
                        Label { Text(error) } icon: {
                            Image(systemName: "exclamationmark.circle.fill")
                        }
                        .foregroundStyle(Palette.dangerText)
                    }
                }
            }
            .animation(Motion.spring, value: store.hasDueDate)
            .navigationTitle(Text(L10n.tasksComposeTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { store.send(.submitTapped) } label: {
                        if store.isSubmitting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(L10n.commonSave).bold()
                        }
                    }
                    .disabled(!store.canSubmit)
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// The washing line, from the chores this screen already holds. Its own view,
/// so only a change to them redraws the picture.
private struct TasksSceneryRow: View {
    let store: StoreOf<TasksFeature>
    @LivePlace private var place

    var body: some View {
        // Nothing at all in the plain look, not an empty row.
        if place != nil {
            PlaceScenery(LaundryScenery.self, model: model)
                .padding(.bottom, Metrics.stackSpacing)
                .sceneryRow()
        }
    }

    /// One garment for every open chore that is late or due today, the
    /// longest waiting first.
    private var model: LaundryScenery.Model {
        let due = store.tasks
            .compactMap { task -> (id: TaskID, date: Date, isLate: Bool)? in
                guard !task.isCompleted, !store.hidden.contains(task.id),
                      let date = task.dueDate?.date,
                      task.isOverdue || Calendar.current.isDateInToday(date)
                else { return nil }
                return (task.id, date, task.isOverdue)
            }
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.id.rawValue < $1.id.rawValue }
        return LaundryScenery.Model(
            garments: due.prefix(LaundryScenery.Model.capacity).map {
                .init(seed: HomePaper.seed($0.id.rawValue), isLate: $0.isLate)
            },
            isLoaded: !store.isLoading
        )
    }
}
