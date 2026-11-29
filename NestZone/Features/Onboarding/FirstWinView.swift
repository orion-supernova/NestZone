import ComposableArchitecture
import SwiftUI

/// "Let's add your first shopping item": a field and three things most houses
/// run out of, then "Your house is ready". A sheet that is small on purpose:
/// the app is right behind it.
struct FirstWinView: View {
    @Bindable var store: StoreOf<FirstWinFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let suggestions: [LocalizedStringResource] = [
        L10n.firstWinMilk, L10n.firstWinBread, L10n.firstWinToiletPaper,
        L10n.firstWinEggs, L10n.firstWinCoffee, L10n.firstWinBananas,
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop(tint: theme.accent)
                if let added = store.added {
                    ready(added)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
                } else {
                    asking
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.added)
            .overlay { ConfettiBurst(trigger: store.celebrations) }
            .sensoryFeedback(.success, trigger: store.celebrations)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if store.added == nil {
                        Button { store.send(.laterTapped) } label: { Text(L10n.firstWinLater).foregroundStyle(.primary) }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.height(610), .large])
        .presentationBackground(.regularMaterial)
    }

    // MARK: Asking

    private var asking: some View {
        ScrollView {
            VStack(spacing: Metrics.sectionSpacing) {
                listPreview
                    .appear(0, distance: 14)
                VStack(spacing: 8) {
                    Text(L10n.firstWinTitle)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(L10n.firstWinText)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .appear(1)

                GlassTextField(
                    L10n.firstWinField,
                    text: $store.text,
                    symbol: "cart",
                    error: store.inlineError.map { LocalizedStringResource(stringLiteral: $0) }
                )
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .onSubmit { store.send(.addTapped) }
                .appear(2)

                FlowLayout(spacing: 8) {
                    ForEach(Self.suggestions.indices, id: \.self) { index in
                        let name = String(localized: Self.suggestions[index])
                        Chip(name, symbol: "plus") { store.send(.suggestionTapped(name)) }
                    }
                }
                .frame(maxWidth: .infinity)
                .appear(3)

                PrimaryButton(L10n.firstWinAdd) { store.send(.addTapped) }
                    .disabled(!store.canAdd)
                    .accessibilityIdentifier("FirstWinAdd")
                    .appear(4)
            }
            .padding(Metrics.screenPadding)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// The shopping list as it will look, with a line at the top that follows
    /// what is being typed: the card is the answer to "what does this do".
    private var listPreview: some View {
        ZStack {
            Circle().fill(OnboardingStyle.blue.glow).frame(width: 230, height: 230)
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(L10n.tabBarShopping).font(.system(.footnote, design: .rounded, weight: .bold))
                } icon: {
                    Image(systemName: "cart.fill").foregroundStyle(Palette.cyan)
                }
                .foregroundStyle(.secondaryText)
                liveRow
                sampleRow(L10n.firstWinBread)
            }
            .padding(14)
            .frame(width: 236)
            .heroCard()
        }
        .frame(height: 138)
        .accessibilityHidden(true)
    }

    private var liveRow: some View {
        let typed = store.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 9) {
            Image(systemName: "circle").foregroundStyle(typed.isEmpty ? Palette.textTertiary : theme.ink)
            if typed.isEmpty {
                Capsule().fill(Palette.inset).frame(width: 90, height: 9)
            } else {
                Text(verbatim: typed).font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .animation(reduceMotion ? nil : Motion.fade, value: typed.isEmpty)
    }

    private func sampleRow(_ title: LocalizedStringResource) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "circle").foregroundStyle(Palette.textTertiary)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondaryText)
            Spacer(minLength: 0)
        }
    }

    // MARK: Ready

    private func ready(_ item: String) -> some View {
        VStack(spacing: Metrics.sectionSpacing) {
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(OnboardingStyle.green.glow).frame(width: 260, height: 260)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 104, height: 104)
                    .background(Palette.fillEmerald, in: .rect(cornerRadius: 32, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Palette.sheenTop) }
                    .shadow(color: Palette.heroShadow, radius: 18, y: 10)
                    .bounces()
                HStack(spacing: 8) {
                    Image(systemName: "cart.fill").foregroundStyle(Palette.cyan)
                    Text(verbatim: item).font(.system(.subheadline, design: .rounded, weight: .bold)).lineLimit(1)
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: 220)
                .glassEffect(.regular, in: .capsule)
                .shadow(color: Palette.heroShadow, radius: 12, y: 7)
                .offset(x: 18, y: 88)
            }
            .frame(height: 220)
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(L10n.firstWinReadyTitle)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.firstWinReadyText(item))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                PrimaryButton(L10n.firstWinOpenList, symbol: "cart") { store.send(.openListTapped) }
                SecondaryButton(L10n.commonDone) { store.send(.doneTapped) }
            }
            Spacer(minLength: 0)
        }
        .padding(Metrics.screenPadding)
    }
}
