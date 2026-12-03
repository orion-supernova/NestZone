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
    /// Today's Always: drawn even with nothing answered.
    var alwaysShown = false
    /// Under a heading of its own on Today; inside Dinner's own card it has none.
    var showsTitle = true

    @Shared(.pro) private var pro: ProStatus
    @State private var store: StoreOf<PresenceFeature>?

    var body: some View {
        Group {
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
    }
}

private struct PresenceBody: View {
    @Bindable var store: StoreOf<PresenceFeature>
    let alwaysShown: Bool
    let showsTitle: Bool
    let isPro: Bool

    @Environment(\.theme) private var theme

    private var shows: Bool {
        guard store.members.count > 1 || !store.awayToday.isEmpty else { return false }
        return alwaysShown || isPro || store.someoneAnswered || !store.awayToday.isEmpty
    }

    var body: some View {
        Group {
            if shows {
                VStack(alignment: .leading, spacing: 8) {
                    if showsTitle {
                        Text(L10n.presenceTitle).groupLabel().padding(.leading, 4)
                    }
                    if store.members.count > 1 {
                        card
                    }
                    ForEach(store.awayToday) { run in
                        awayLine(run)
                    }
                }
                .transition(.opacity)
            }
        }
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .sensoryFeedback(.selection, trigger: store.taps)
        .animation(Motion.spring, value: shows)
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
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .animation(Motion.pop, value: store.rows)
            HStack(spacing: 8) {
                ForEach(PresenceStatus.allCases) { status in
                    Chip(status.title, symbol: status.symbol, isSelected: store.mine == status) {
                        store.send(.answerTapped(status))
                    }
                }
                Spacer(minLength: 0)
            }
            .proLocked(.calendarPlus, placement: .inset)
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
