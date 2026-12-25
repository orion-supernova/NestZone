import ComposableArchitecture
import SwiftUI

/// Today's chores on one sheet of paper, with real boxes to tick.
struct ChoreSheet: View {
    let store: StoreOf<HomeFeature>
    let chores: [HouseTask]
    /// A tick made here, for the sentence's own tap.
    let ticked: () -> Void

    var body: some View {
        let shown = store.showsAllChores ? chores[...] : chores.prefix(HomeFeature.State.choreLimit)
        VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, task in
                ChoreRow(
                    task: task,
                    assignee: task.assignedTo.flatMap { store.members[id: $0] },
                    now: store.now,
                    open: { store.send(.delegate(.openTasks)) }
                ) {
                    ticked()
                    store.send(.taskToggled(task.id))
                }
                .paperRow(PaperRowPosition(index: index, count: shown.count), tone: .sun)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            if chores.count > shown.count {
                Button { store.send(.showMoreChoresTapped) } label: {
                    Text(L10n.homeMoreChores(chores.count - shown.count))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 16)
                        .frame(minHeight: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }
        }
        .animation(Motion.spring, value: chores.map(\.id))
    }
}

private struct ChoreRow: View {
    let task: HouseTask
    let assignee: User?
    let now: Date
    let open: () -> Void
    let toggle: () -> Void

    @State private var ticks = 0
    @State private var bursts = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Button(action: tick) {
                box
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.pressableQuiet)
            .overlay { PaperBurst(trigger: bursts) }
            .sensoryFeedback(.success, trigger: ticks)

            Button(action: open) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.body.weight(.semibold))
                            .strikethrough(task.isCompleted)
                            .foregroundStyle(task.isCompleted ? AnyShapeStyle(.secondaryText) : AnyShapeStyle(.primary))
                            .lineLimit(2)
                        if let due = task.dueDate, !task.isCompleted {
                            Text(dueText(due.date))
                                .font(.footnote)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let assignee {
                        Avatar(user: assignee, size: 26, viewable: false)
                    }
                }
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(task.isCompleted ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text(L10n.tasksToggleAction), tick)
    }

    /// The same tick as on Tasks.
    private var box: some View { PaperCheck(isOn: task.isCompleted) }

    /// Only ticking celebrates; reopening is a correction.
    private func tick() {
        if !task.isCompleted {
            ticks += 1
            if !reduceMotion { bursts += 1 }
        }
        toggle()
    }

    private func dueText(_ date: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return String(localized: L10n.homeChoreDueToday)
        }
        return date.formatted(.relative(presentation: .named).locale(L10n.locale))
    }
}

/// What is coming, each with its leaf from the calendar.
struct ComingUpSheet: View {
    let occurrences: [EventOccurrence]
    let now: Date
    let open: (EventOccurrence) -> Void
    let join: (EventOccurrence) -> Void
    /// Taps on Join: the person's own, so they tick.
    @State private var joins = 0

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(occurrences.enumerated()), id: \.element.id) { index, occurrence in
                HStack(spacing: 8) {
                    Button { open(occurrence) } label: {
                        HStack(spacing: 12) {
                            CalendarLeaf(date: occurrence.start)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(occurrence.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Text(whenText(occurrence))
                                    .font(.footnote)
                                    .foregroundStyle(.secondaryText)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 60)
                        .contentShape(.rect)
                    }
                    .buttonStyle(LeafSwingStyle())

                    if occurrence.canJoin(at: now) {
                        Button {
                            joins += 1
                            join(occurrence)
                        } label: {
                            Label { Text(L10n.meetingJoin) } icon: { Image(systemName: "video.fill") }
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(Palette.onAubergine)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(Palette.fillAubergine, in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.pressableQuiet)
                    }
                }
                .padding(.horizontal, 12)
                .paperRow(PaperRowPosition(index: index, count: occurrences.count))
            }
        }
        .animation(Motion.spring, value: occurrences.map(\.id))
        .sensoryFeedback(.impact(weight: .light), trigger: joins)
    }

    private func whenText(_ occurrence: EventOccurrence) -> String {
        let calendar = Calendar.current
        let time = occurrence.isAllDay ? "" : occurrence.timeText
        let day: String = if calendar.isDate(occurrence.start, inSameDayAs: now) {
            String(localized: L10n.calendarToday)
        } else if calendar.isDate(occurrence.start, inSameDayAs: now.addingTimeInterval(24 * 3600)) {
            String(localized: L10n.calendarTomorrowLabel)
        } else {
            occurrence.start.formatted(Date.FormatStyle().weekday(.wide).locale(L10n.locale))
        }
        return time.isEmpty ? day : "\(day), \(time)"
    }
}

extension EnvironmentValues {
    @Entry fileprivate var leafSwing = false
}

/// A held row lifts its calendar leaf, as a finger would before tearing it.
private struct LeafSwingStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.leafSwing, configuration.isPressed)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

private struct CalendarLeaf: View {
    let date: Date
    @Environment(\.leafSwing) private var swing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Text(date.formatted(Date.FormatStyle().month(.abbreviated).locale(L10n.locale)))
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(PlacePalette.redField)
            Text(date.formatted(Date.FormatStyle().day().locale(L10n.locale)))
                .font(.title3.weight(.bold))
                .foregroundStyle(Palette.fillAubergine)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(PaperTone.sun.fill.opacity(0.35))
        }
        .frame(width: 44)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .clipShape(.rect(cornerRadius: 9, style: .continuous))
        .rotationEffect(.degrees(swing && !reduceMotion ? -14 : 0), anchor: .topLeading)
        .animation(.spring(duration: 0.35, bounce: 0.6), value: swing)
    }
}
