import ComposableArchitecture
import SwiftUI

/// How many one dinner cooks for: a stepper in a small sheet, with where the
/// number came from and the way back to it.
///
/// Today and tomorrow are free to change; past that it is Dinner Plus, so the
/// buttons wear the lock and a tap asks for the paywall. Taking the number off
/// is never Plus.
struct DayServingsSheet: View {
    let store: StoreOf<RecipesFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var taps = 0

    var body: some View {
        // Read through the store so the number follows each tap.
        if let edit = store.servingsEdit {
            VStack(spacing: Metrics.sectionSpacing) {
                VStack(spacing: 4) {
                    Text(L10n.mealprepServingsTitle)
                        .font(.headline)
                    Text(verbatim: edit.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 28) {
                    step("minus", L10n.recipesDetailFewer, -1, edit)
                    // A head count is data: it counts, it does not bounce.
                    Text(edit.current.count ?? 0, format: .number)
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(edit.current.count ?? 0)))
                        .animation(reduceMotion ? nil : Motion.dataDraw, value: edit.current.count)
                        .frame(minWidth: 84)
                        .accessibilityLabel(Text(L10n.mealprepServingsLabel(edit.current.count ?? 0)))
                    step("plus", L10n.recipesDetailMore, 1, edit)
                }

                VStack(spacing: 10) {
                    Label {
                        Text(PrepFormat.sourceLabel(edit.current.source))
                    } icon: {
                        Image(systemName: icon(edit.current.source))
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : Motion.fade, value: edit.current.source)

                    if edit.current.source == .override {
                        Button { store.send(.servingsAutomaticTapped) } label: {
                            Text(L10n.mealprepServingsAutomatic)
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.glass)
                        .controlSize(.regular)
                        .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : Motion.spring, value: edit.current.source)
            }
            .padding(Metrics.screenPadding)
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
            .background(Backdrop(tint: theme.accent))
            .sensoryFeedback(.selection, trigger: taps)
            .presentationDetents([.height(340)])
            .presentationDragIndicator(.visible)
        }
    }

    private func icon(_ source: ServingsSource) -> String {
        switch source {
        case .override: "pencil"
        case .presence: "house.fill"
        case .recipe: "book.closed"
        }
    }

    private func step(
        _ symbol: String,
        _ label: LocalizedStringResource,
        _ delta: Int,
        _ edit: RecipesFeature.ServingsEdit
    ) -> some View {
        Button {
            taps += 1
            store.send(.servingsStepped(delta))
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .frame(width: 52, height: 52)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .proLocked(if: .mealPlanning, gated: edit.needsPlus, placement: .inset)
        .accessibilityLabel(Text(label))
    }
}
