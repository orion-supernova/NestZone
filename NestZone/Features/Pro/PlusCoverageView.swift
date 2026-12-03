import ComposableArchitecture
import SwiftUI

/// Putting a person's Plus on a house: one face when a slot is free, another
/// when a home has to give way.
///
/// Drawn inside the paywall (in place of the plans, which a person who already
/// pays is never sold) and in Settings' sheet. No store, no price: nothing
/// here spends money, so the one button is a plain `PrimaryButton`, and the
/// success is a stamp and a haptic like the paywall's, with no bounce.
struct PlusCoverageView: View {
    @Bindable var store: StoreOf<PlusCoverageFeature>
    /// The paywall stamps for itself; Settings' sheet has no other stamp.
    var showsStamp = false

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Counts the person's own taps on a row, for the tick.
    @State private var taps = 0

    var body: some View {
        VStack(spacing: 14) {
            switch store.isFull {
            case .none: waiting
            case .some(false): addFace
            case .some(true): moveFace
            }
        }
        .frame(maxWidth: .infinity)
        .task { await store.send(.task).finish() }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.success, trigger: showsStamp ? store.stamps : 0)
        .overlay { if showsStamp && store.didSucceed { stamp } }
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.didSucceed)
    }

    // MARK: A slot is free

    private var addFace: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(L10n.plusCoverAddTitle(store.houseName))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let slots = store.slots {
                    Text(L10n.plusCoverAddMessage(slots.used, slots.limit))
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(Metrics.cardPadding)
            .glassCard()

            PrimaryButton(L10n.plusCoverAddButton, symbol: "plus", isLoading: store.isMoving) {
                store.send(.confirmTapped)
            }
            .disabled(!store.canConfirm)
            .accessibilityIdentifier("PlusCoverageAdd")

            messageLine
            housemateLine
        }
    }

    // MARK: Every slot is taken

    private var moveFace: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(L10n.plusCoverMoveTitle)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.plusCoverMoveMessage(store.houseName))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            if store.homes.isEmpty {
                waiting
            } else {
                // Separate cards, not a glass group: two homes stand a dozen
                // points apart and a group would melt them into one shape.
                VStack(spacing: 12) {
                    ForEach(store.homes) { home in
                        row(home)
                    }
                }
            }

            PrimaryButton(L10n.plusCoverMoveButton, symbol: "arrow.right.circle.fill", isLoading: store.isMoving) {
                store.send(.confirmTapped)
            }
            .disabled(!store.canConfirm)
            .accessibilityIdentifier("PlusCoverageMove")

            messageLine

            // The moves are limited, so say how many are left, quietly.
            if let server = store.server {
                Text(L10n.plusCoverMovesLeft(server.movesLeft, server.moveLimit))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }
            housemateLine
            // TODO: the extra-home add-on is offered here and only here, under
            // the rows, once it exists (Docs/Launch). Nothing is drawn for it.
        }
    }

    private func row(_ home: ProCoverage.Home) -> some View {
        let isSelected = home.id == store.selectedID
        return Button {
            taps += 1
            store.send(.homeTapped(home.id), animation: reduceMotion ? nil : Motion.spring)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? theme.ink : Palette.textSecondary)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 3) {
                    Text(name(of: home)).font(.headline)
                    if let other = home.alsoCarriedBy {
                        Text(L10n.plusCoverStays(other.name ?? User.displayName(name: nil, email: nil)))
                            .font(.footnote)
                            .foregroundStyle(Palette.successText)
                    } else {
                        Text(L10n.plusCoverLoses)
                            .font(.footnote)
                            .foregroundStyle(.secondaryText)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .glassCard(tinted: isSelected ? theme.accent.opacity(0.14) : nil, interactive: true)
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(theme.accent, lineWidth: isSelected ? 2 : 0)
        }
        .disabled(store.isMoving || store.didSucceed)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// What a row is called: the server's name, then the app's own.
    private func name(of home: ProCoverage.Home) -> String {
        if let name = home.name, !name.isEmpty { return name }
        return store.homeNames[home.id] ?? String(localized: L10n.plusCoverUnnamedHome)
    }

    /// The skeleton while the picker waits; after a while, a way to ask again.
    @ViewBuilder
    private var waiting: some View {
        if store.isStalled {
            SecondaryButton(L10n.commonRetry) { store.send(.retryTapped) }
        } else {
            SkeletonList(rows: 2, height: 64)
        }
    }

    // MARK: Lines

    @ViewBuilder
    private var messageLine: some View {
        if let message = store.shownMessage {
            copy(for: message)
                .font(.footnote)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
        }
    }

    private func copy(for message: PlusCoverageFeature.State.Message) -> Text {
        switch message {
        case let .limit(date):
            let day = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(L10n.locale))
            return Text(L10n.plusCoverLimit(day))
        case .retry: return Text(L10n.plusCoverRetry)
        case let .failed(error): return Text(verbatim: error.errorDescription ?? "")
        }
    }

    private var housemateLine: some View {
        Text(L10n.plusCoverHousemate)
            .font(.footnote)
            .foregroundStyle(.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    // MARK: Success

    /// A stamp, not a burst: it lands where the choice was and sits there.
    private var stamp: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(Palette.success)
            Text(L10n.plusCoverDoneTitle).font(.title3.weight(.bold))
            Text(L10n.plusCoverDoneMessage(store.houseName))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .glassEffect(.regular, in: .rect(cornerRadius: Metrics.cardRadius))
        .transition(reduceMotion ? .opacity : .scale(scale: 1.4).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }
}

/// Settings' sheet around the same face: a person who carries Plus picks a
/// home it does not cover, and this is the flow that puts it there.
struct PlusCoverageSheet: View {
    let store: StoreOf<PlusCoverageFeature>

    var body: some View {
        NavigationStack {
            ScrollView {
                PlusCoverageView(store: store, showsStamp: true)
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.vertical, Metrics.stackSpacing)
            }
            .background { OnboardingWash(page: .start) }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle(Text(L10n.proFullName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text(L10n.paywallClose))
                    .disabled(store.isMoving)
                }
            }
        }
        .interactiveDismissDisabled(store.isMoving)
    }

    @Environment(\.dismiss) private var dismiss
}
