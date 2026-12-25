import ComposableArchitecture
import SwiftUI

/// Nestie in the dock: a still face that opens the room, a small dot while
/// today's care is still to give, and one hop when the house does something.
struct DockNestie: View {
    let store: StoreOf<CompanionFeature>

    @Shared(.nestieSizes) private var sizes: NestieSizes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme
    /// Rises with each arrival and never falls, so the line going away is not
    /// a second hop.
    @State private var hops = 0

    var body: some View {
        if sizes[store.homeID] != .off, store.hasCompanion {
            let waiting = !store.caredToday
            Button { store.send(.roomOpened) } label: {
                NestieFace(store: store, side: 30)
                    .overlay(alignment: .topTrailing) {
                        if waiting {
                            Circle()
                                .fill(theme.accentFill)
                                .stroke(.background, lineWidth: 1.5)
                                .frame(width: 9, height: 9)
                        }
                    }
                    // Down, up, down: one hop for each thing the house does.
                    .phaseAnimator([0, 1, 2], trigger: hops) { content, phase in
                        content.offset(y: phase == 1 && !reduceMotion ? -6 : 0)
                    } animation: { _ in Motion.pop }
                    .frame(width: 36, height: 36)
                    .contentShape(.circle)
            }
            .buttonStyle(.pressable)
            .onChange(of: store.arrival?.id) { _, arrival in
                if arrival != nil { hops += 1 }
            }
            .accessibilityLabel(Text(L10n.nestieVisit))
            .accessibilityValue(waiting ? Text(L10n.nestieWaitingCare) : Text(verbatim: ""))
            .accessibilityIdentifier("DockNestie")
        }
    }
}
