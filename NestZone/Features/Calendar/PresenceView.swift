import ComposableArchitecture
import SwiftUI

/// "Home for dinner?" for Today and Dinner: the count, the faces, one tap.
///
/// Draws nothing while it has nothing to say, so a house that never uses it
/// sees no section. `always` draws it regardless (Today's Customize).
struct PresenceStrip: View {
    let homeID: HomeID
    let currentUserID: UserID?
    let members: IdentifiedArrayOf<User>
    /// Today's Always: drawn even with nothing answered, as one quiet line.
    var alwaysShown = false
    /// Under a heading of its own on Today; inside Dinner's own card it has none.
    var showsTitle = true

    @Shared(.pro) private var pro: ProStatus
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: StoreOf<PresenceFeature>?

    var body: some View {
        // A container, so the subscription starts even while nothing is drawn.
        VStack(alignment: .leading, spacing: 0) {
            if let store {
                PresenceBody(store: store, alwaysShown: alwaysShown, showsTitle: showsTitle, isPro: pro.isPro || !pro.isLoaded)
            }
        }
        .onAppear {
            if store == nil {
                store = Store(initialState: PresenceFeature.State(
                    homeID: homeID, currentUserID: currentUserID, members: members
                )) { PresenceFeature() }
            }
        }
        .onChange(of: members) { _, new in store?.send(.membersChanged(new)) }
        .onChange(of: currentUserID) { _, new in store?.send(.userChanged(new)) }
        // A night in the background: tonight is a new day, and an answer must
        // never be written to yesterday.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store?.send(.dayChanged(MealDate.today)) }
        }
    }
}

private struct PresenceBody: View {
    @Bindable var store: StoreOf<PresenceFeature>
    let alwaysShown: Bool
    let showsTitle: Bool
    let isPro: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Plus houses are asked in the afternoon, when dinner is being decided.
    private var isAskingTime: Bool {
        (14..<21).contains(Calendar.current.component(.hour, from: .now))
    }

    private var hasAnswers: Bool { store.someoneAnswered }

    private var showsCard: Bool {
        guard store.members.count > 1 else { return false }
        return hasAnswers || alwaysShown || (isPro && isAskingTime)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsCard {
                if showsTitle, hasAnswers {
                    Text(L10n.presenceTitle).groupLabel().padding(.leading, 4)
                }
                if hasAnswers { card } else { prompt }
            }
            ForEach(store.awayToday) { run in
                awayLine(run)
            }
        }
        .task(id: store.day) { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .sensoryFeedback(.selection, trigger: store.taps)
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: showsCard)
    }

    /// Always one row, never a label broken over two lines: with their
    /// glyphs, then without them (Turkish is longer than "Home · Late · Out"),
    /// and at the largest type sizes a row that scrolls.
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            chipRow(symbols: true)
            chipRow(symbols: false)
            ScrollView(.horizontal) { chipRow(symbols: false) }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
        }
        .proLocked(.calendarPlus, placement: .inset)
    }

    private func chipRow(symbols: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(PresenceStatus.allCases) { status in
                Chip(status.title, symbol: symbols ? status.symbol : nil, isSelected: store.mine == status) {
                    store.send(.answerTapped(status))
                }
                .fixedSize()
            }
        }
    }

    /// Nobody has answered: one line, the question and the three answers.
    private var prompt: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Text(L10n.presenceTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                chips
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.presenceTitle).font(.subheadline.weight(.semibold))
                chips
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.presenceCount(store.eating))
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.numericText(value: Double(store.eating)))
                    .monospacedDigit()
                Spacer(minLength: 8)
                if !store.waiting.isEmpty {
                    Text(L10n.presenceWaiting(store.waiting.count))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
            HStack(spacing: -6) {
                ForEach(store.members.filter { store.state.status(of: $0.id) != nil }) { member in
                    Avatar(initials: member.initials, seed: member.id.rawValue, size: 28)
                        .opacity(store.state.status(of: member.id) == .out ? 0.4 : 1)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? Motion.fade : Motion.pop, value: store.rows)
            chips
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func awayLine(_ run: AwayRun) -> some View {
        let name = store.members[id: run.userID].map(\.displayName) ?? String(localized: L10n.clashSomeone)
        return Label {
            Text(L10n.awayLine(name, AwayText.until(run.to)))
        } icon: {
            Image(systemName: "airplane")
        }
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
        .padding(.leading, 4)
    }
}

extension PresenceStatus {
    var title: String {
        switch self {
        case .home: String(localized: L10n.presenceHome)
        case .late: String(localized: L10n.presenceLate)
        case .out: String(localized: L10n.presenceOut)
        }
    }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .late: "clock.fill"
        case .out: "figure.walk"
        }
    }
}
