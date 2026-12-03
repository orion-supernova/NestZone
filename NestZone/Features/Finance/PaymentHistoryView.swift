import ComposableArchitecture
import SwiftUI

/// Money → Payments: who paid whom and when, with the receiver's "got it".
struct PaymentHistoryView: View {
    @Bindable var store: StoreOf<PaymentHistoryFeature>

    @Environment(\.theme) private var theme
    @State private var revealedID: SettlementID?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: Metrics.sectionSpacing) {
                if store.hasSeveralCurrencies {
                    currencyPicker
                }

                if !store.hasLoaded {
                    SkeletonList(rows: 5, height: 64)
                        .padding(.horizontal, Metrics.screenPadding)
                        .redacted(reason: .placeholder)
                } else if store.rows.isEmpty {
                    EmptyStateView(
                        title: L10n.moneyHistoryEmptyTitle,
                        message: L10n.moneyHistoryEmptyMessage,
                        symbol: "arrow.left.arrow.right.circle",
                        isCompact: true
                    )
                    .padding(.top, 24)
                } else {
                    ForEach(store.months, id: \.month) { group in
                        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                            Text(group.month.date, format: .startOfLine(.dateTime.month(.wide).year()))
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, Metrics.screenPadding)
                                .accessibilityAddTraits(.isHeader)

                            GlassList {
                                ForEach(group.rows) { settlement in
                                    row(settlement)
                                }
                            }
                            .padding(.horizontal, Metrics.screenPadding)
                        }
                    }

                    if store.canLoadMore {
                        Button { store.send(.loadMoreTapped) } label: {
                            Group {
                                if store.isLoadingMore {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text(L10n.moneyHistoryLoadMore)
                                        .font(.subheadline.weight(.semibold))
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.glass)
                        .padding(.horizontal, Metrics.screenPadding)
                        .disabled(store.isLoadingMore)
                    }
                }
            }
            .padding(.bottom, Metrics.scrollBottomInset)
            .animation(Motion.spring, value: store.rows)
        }
        .background(Backdrop(tint: theme.accent))
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(L10n.moneyPaymentHistory))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let pending = store.pendingDeletion {
                UndoToast(L10n.moneyPaymentRemoved) { store.send(.undoTapped) }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(pending.id)
            }
        }
        .animation(Motion.spring, value: store.pendingDeletion)
        .sensoryFeedback(.success, trigger: store.confirmTaps)
        .task { await store.send(.task).finish() }
        .onDisappear { store.send(.disappeared) }
        .alert($store.scope(state: \.alert, action: \.alert))
    }

    private var currencyPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(store.currencies, id: \.self) { code in
                    Chip(code, isSelected: store.currency == code) {
                        store.send(.currencySelected(code))
                    }
                    .accessibilityLabel(Text(Money.name(for: code)))
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func row(_ settlement: Settlement) -> some View {
        if store.state.canRemove(settlement) {
            SwipeToDelete(
                isRevealed: Binding(
                    get: { revealedID == settlement.id },
                    set: { revealedID = $0 ? settlement.id : nil }
                ),
                onDelete: { store.send(.removeTapped(settlement.id)) }
            ) { card(settlement) }
        } else {
            card(settlement)
        }
    }

    private func card(_ settlement: Settlement) -> some View {
        let payer = store.state.name(for: settlement.fromUser)
        let payee = store.state.name(for: settlement.toUser)
        return HStack(spacing: 12) {
            Image(systemName: settlement.isConfirmed ? "checkmark.seal.fill" : "seal")
                .font(.title3)
                .foregroundStyle(settlement.isConfirmed ? Palette.success : Palette.accessory)
                .frame(width: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.financeTransferLine(payer, payee))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(settlement.settledAt.date, format: .dateTime.day().month(.abbreviated))
                    Text(verbatim: "·")
                    Text(settlement.isConfirmed
                        ? L10n.moneyConfirmed(payee)
                        : L10n.moneyNotConfirmedYet)
                }
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .lineLimit(1)
                if let note = settlement.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.tertiaryText).lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                Text(Money.text(settlement.amount, currency: settlement.currency))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                if store.state.canConfirm(settlement) {
                    Button { store.send(.confirmTapped(settlement.id)) } label: {
                        Text(L10n.moneyGotIt)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(Palette.success.opacity(0.18), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.pressable)
                    .disabled(store.confirming.contains(settlement.id))
                }
            }
        }
        .glassRow(interactive: false)
        .contentShape(.rect)
        // Contained, not combined: "Got it" has to stay reachable.
        .accessibilityElement(children: .contain)
    }
}
