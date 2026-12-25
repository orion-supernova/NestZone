import ComposableArchitecture
import SwiftUI

/// "Needs you": one coloured card per thing that waits on somebody, each with
/// its one action on a dark pill. Acting on a card changes the paper it is
/// made of — a tick is drawn, a hand goes up, a stamp lands — and then the
/// card slides off.
struct NeedCards: View {
    let store: StoreOf<HomeFeature>
    let needs: [HomeFeature.State.Need]
    /// The person's own tick, for the screen's "all clear" haptic.
    let ticked: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let tones: [PaperTone] = [.rose, .sun, .sky, .mint]

    var body: some View {
        let shown = store.showsAllNeeds ? needs[...] : needs.prefix(HomeFeature.State.needsLimit)
        VStack(spacing: 8) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, need in
                card(need, tone: Self.tones[index % Self.tones.count])
                    .transition(leaving)
            }
            if needs.count > shown.count {
                Button { store.send(.showAllNeeds, animation: Motion.spring) } label: {
                    Text(L10n.todayMoreCards(needs.count - shown.count))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)
                        .frame(minHeight: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }
        }
        .animation(Motion.spring, value: needs.map(\.id))
    }

    private var leaving: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .scale(scale: 0.94).combined(with: .opacity),
            removal: .move(edge: .trailing).combined(with: .opacity)
        )
    }

    @ViewBuilder
    private func card(_ need: HomeFeature.State.Need, tone: PaperTone) -> some View {
        switch need {
        case let .chore(task):
            NeedCard(
                title: task.title,
                detail: choreDetail(task),
                tone: tone,
                outcome: task.isCompleted ? .done : nil,
                pill: task.isCompleted ? L10n.commonUndo : L10n.commonDone,
                pillIdentifier: "NeedDone",
                open: { store.send(.delegate(.openTasks)) },
                act: {
                    ticked()
                    store.send(.taskToggled(task.id), animation: Motion.spring)
                }
            )
        case let .issue(issue):
            let claimable = store.user != nil && issue.assignedTo != store.user?.id
            NeedCard(
                title: issue.title,
                detail: issueDetail(issue),
                tone: tone,
                outcome: store.justClaimed.contains(issue.id) ? .claimed : nil,
                pill: claimable ? L10n.todayClaim
                    : store.justClaimed.contains(issue.id) ? L10n.todayYoursNow : L10n.commonOpen,
                pillIdentifier: "HeroClaim",
                actsOnTap: claimable,
                open: { store.send(.delegate(.openIssue(issue.id))) },
                act: {
                    if claimable {
                        store.send(.issueClaimed(issue.id), animation: Motion.spring)
                    } else {
                        store.send(.delegate(.openIssue(issue.id)))
                    }
                }
            )
        case let .bill(bill):
            let paid = store.paidBills.contains { $0.id == bill.id }
            NeedCard(
                title: bill.title,
                detail: billDetail(bill),
                tone: tone,
                outcome: paid ? .paid : nil,
                // Paying needs an amount and a payer: the pill says it opens.
                pill: L10n.commonOpen,
                pillIdentifier: "NeedBill",
                actsOnTap: false,
                open: { store.send(.delegate(.openFinance)) },
                act: { store.send(.delegate(.openFinance)) },
                settled: { store.send(.paidSettled(bill.id), animation: Motion.spring) }
            )
        }
    }

    private func choreDetail(_ task: HouseTask) -> String {
        guard let due = task.dueDate?.date else { return String(localized: L10n.homeChoreDueToday) }
        let when = Calendar.current.isDate(due, inSameDayAs: store.now)
            ? String(localized: L10n.homeChoreDueToday)
            : due.formatted(.relative(presentation: .named).locale(L10n.locale))
        return task.assignedTo == nil
            ? String(localized: L10n.todayChoreNobody(when))
            : String(localized: L10n.todayChoreYours(when))
    }

    private func issueDetail(_ issue: HouseIssue) -> String {
        let urgent = issue.isOverdue(now: store.now) || issue.severity == .urgent
        guard urgent else {
            return String(localized: issue.assignedTo == nil ? L10n.todayUnclaimed : L10n.homeHeroYou)
        }
        let state = String(localized: issue.isOverdue(now: store.now) ? L10n.homeHeroOverdue : L10n.homeHeroUrgent)
        let who: String = if issue.assignedTo == nil {
            String(localized: L10n.homeHeroNobody)
        } else if issue.assignedTo == store.user?.id {
            String(localized: L10n.homeHeroYou)
        } else {
            String(localized: L10n.homeHeroSomeone(
                issue.assignedTo.flatMap { store.members[id: $0]?.displayName } ?? ""
            ))
        }
        return "\(state) · \(who)"
    }

    private func billDetail(_ bill: Bill) -> String {
        let amount = Money.text(bill.amount, currency: bill.currency)
        let when: String = switch bill.urgency(now: store.now) {
        case .overdue: String(localized: L10n.homeNeedsYouOverdue)
        case .dueToday: String(localized: L10n.homeNeedsYouDueToday)
        case .dueSoon, .upcoming:
            String(localized: L10n.homeNeedsYouDue(
                bill.dueDate.date.formatted(Date.FormatStyle().weekday(.wide).locale(L10n.locale))
            ))
        }
        return "\(amount) · \(when)"
    }
}

private struct NeedCard: View {
    enum Outcome: Equatable { case done, claimed, paid }

    let title: String
    let detail: String
    let tone: PaperTone
    let outcome: Outcome?
    let pill: LocalizedStringResource
    let pillIdentifier: String
    /// Whether the pill does something here (and so answers here) or only
    /// leads to the thing.
    var actsOnTap = true
    let open: () -> Void
    let act: () -> Void
    var settled: (() -> Void)?

    /// The person's own taps: the haptic and the burst are theirs alone, never
    /// for the same change arriving from somebody else's phone.
    @State private var taps = 0
    @State private var bursts = 0
    @State private var stamped = false
    @Environment(\.rootOnStage) private var rootOnStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.bold))
                        .foregroundStyle(.primary)
                        .strikethrough(outcome == .done)
                        .lineLimit(2)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)

            pillButton
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(tone.fill)
        }
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.accessory, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.paperTone, tone)
        .overlay { stamp }
        .accessibilityElement(children: .contain)
        .onChange(of: outcome, initial: true) { _, outcome in
            guard outcome == .paid, !stamped else { return }
            withAnimation(reduceMotion ? nil : Motion.pop) { stamped = true }
        }
        // The stamp waits to be seen before the card goes: paying happens on
        // another tab.
        .task(id: outcome == .paid && rootOnStage) {
            guard outcome == .paid, rootOnStage, let settled else { return }
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            settled()
        }
    }

    private var pillButton: some View {
        Button {
            // Only the doing is celebrated; "Undo" is quiet.
            if actsOnTap, outcome == nil {
                taps += 1
                if !reduceMotion { bursts += 1 }
            }
            act()
        } label: {
            HStack(spacing: 6) {
                if outcome == .done {
                    DrawnTick().frame(width: 15, height: 15)
                }
                Text(pill)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.onAubergine)
            .padding(.horizontal, 16)
            .frame(minHeight: Metrics.minTapTarget)
            .background(Palette.fillAubergine, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressableButtonStyle(haptic: !actsOnTap))
        .overlay(alignment: .top) {
            if outcome == .claimed { RaisedHand() }
        }
        .overlay { PaperBurst(trigger: bursts) }
        .sensoryFeedback(.success, trigger: taps)
        .accessibilityIdentifier(pillIdentifier)
    }

    @ViewBuilder
    private var stamp: some View {
        if stamped {
            Text(L10n.todayPaidStamp)
                .font(.title2.weight(.heavy))
                .foregroundStyle(Palette.successText)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .overlay {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.successText, lineWidth: 3)
                }
                .rotationEffect(.degrees(-11))
                .background(tone.fill.opacity(0.85))
                .transition(reduceMotion ? .opacity : .scale(scale: 2.4).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }
}

/// A hand going up from the pill: "mine".
private struct RaisedHand: View {
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "hand.raised.fill")
            .font(.title)
            .foregroundStyle(Palette.amber)
            .rotationEffect(.degrees(up || reduceMotion ? 0 : -40), anchor: .bottom)
            .scaleEffect(up || reduceMotion ? 1 : 0.2, anchor: .bottom)
            .offset(y: -24)
            .onAppear {
                withAnimation(.spring(duration: 0.55, bounce: 0.6)) { up = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
