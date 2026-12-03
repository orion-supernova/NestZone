import ComposableArchitecture
import SwiftUI

/// "We have at home": add what is in the cupboard, with an amount if you like,
/// and take it out again when it is gone. A free house reads it; the add is
/// Plus.
struct PantryView: View {
    @Bindable var store: StoreOf<PantryFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var nameFocused: Bool
    @State private var addTaps = 0
    @State private var removeTaps = 0

    var body: some View {
        List {
            addRow
                .glassListRow(insets: .init(
                    top: 0, leading: Metrics.screenPadding, bottom: Metrics.stackSpacing,
                    trailing: Metrics.screenPadding
                ))

            if store.isLoading {
                SkeletonList(rows: 4, height: 52).glassListRow()
            } else if store.items.isEmpty {
                EmptyStateView(
                    title: L10n.pantryEmptyTitle,
                    message: L10n.pantryEmptyMessage,
                    symbol: "refrigerator",
                    isCompact: true
                )
                .glassListRow()
            } else {
                ForEach(store.items) { item in
                    PantryItemRow(item: item)
                        .glassListRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                removeTaps += 1
                                store.send(.removeTapped(item.id), animation: reduceMotion ? nil : Motion.spring)
                            } label: {
                                Label { Text(L10n.commonRemove) } icon: { Image(systemName: "trash") }
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, Metrics.scrollBottomInset, for: .scrollContent)
        .glassListStyle(.default.with(rowRadius: Metrics.tightRadius))
        .environment(\.defaultMinListRowHeight, 0)
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(L10n.pantryTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The one extra the pushed screen carries: start over.
            if !store.items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button(role: .destructive) { store.send(.clearTapped) } label: {
                            Label { Text(L10n.pantryClear) } icon: { Image(systemName: "trash") }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text(L10n.commonMore))
                }
            }
        }
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.items)
        .sensoryFeedback(.impact(weight: .light), trigger: addTaps)
        .sensoryFeedback(.selection, trigger: removeTaps)
    }

    /// Name, then an optional amount and its unit, then the add.
    private var addRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField(text: $store.name) { Text(L10n.pantryNameField) }
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .textInputAutocapitalization(.sentences)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Metrics.minTapTarget)
                    .glassCard(cornerRadius: Metrics.tightRadius)

                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.body.weight(.bold))
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(theme.accentFill)
                .foregroundStyle(.onAccent)
                .disabled(!store.canAdd)
                .proLocked(.mealPlanning, placement: .inset)
                .accessibilityLabel(Text(L10n.commonAdd))
            }

            HStack(spacing: 8) {
                TextField(text: $store.amount) { Text(L10n.pantryAmountField) }
                    .keyboardType(.decimalPad)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .glassCard(cornerRadius: Metrics.tightRadius)
                    .frame(maxWidth: 140)

                Menu {
                    Picker(selection: $store.unit) {
                        ForEach(PrepFormat.units, id: \.self) { unit in
                            Text(PrepFormat.unitResource(unit)).tag(unit)
                        }
                    } label: {
                        Text(L10n.pantryUnitField)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(PrepFormat.unitResource(store.unit))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
                }
                .accessibilityLabel(Text(L10n.pantryUnitField))
                Spacer(minLength: 0)
            }
            Text(L10n.pantryHint)
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .padding(.horizontal, 4)
        }
    }

    private func add() {
        guard store.canAdd else { return }
        addTaps += 1
        store.send(.addTapped)
        nameFocused = true
    }
}

private struct PantryItemRow: View {
    let item: PantryItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "refrigerator.fill")
                .foregroundStyle(Palette.success)
                .frame(width: 26)
            Text(verbatim: item.name)
                .font(.subheadline.weight(.medium))
            Spacer(minLength: 8)
            if let amount = PrepFormat.amount(item.qty, item.unit) {
                Text(verbatim: amount)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
            } else {
                Text(L10n.pantrySome)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
