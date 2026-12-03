import ComposableArchitecture
import SwiftUI

/// Saved prep sessions, and the way to plan a new one.
struct PrepSessionsView: View {
    @Bindable var store: StoreOf<PrepSessionsFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        List {
            if store.isLoading {
                SkeletonList(rows: 3, height: 72).glassListRow()
            } else if store.rows.isEmpty {
                EmptyStateView(
                    title: L10n.prepSessionsEmptyTitle,
                    message: L10n.prepSessionsEmptyMessage,
                    symbol: "timer",
                    isCompact: true
                )
                .glassListRow()
            } else {
                ForEach(store.rows) { row in
                    Button { store.send(.openTapped(row.id)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: row.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(verbatim: row.detail).font(.caption).foregroundStyle(.accentText)
                            if !row.recipes.isEmpty {
                                Text(verbatim: row.recipes).font(.caption).foregroundStyle(.secondaryText).lineLimit(2)
                            }
                            if row.hasGone {
                                Label { Text(L10n.prepSessionGoneNote) } icon: { Image(systemName: "exclamationmark.circle") }
                                    .font(.caption).foregroundStyle(.secondaryText)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                        .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassListRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.send(.deleteTapped(row.id), animation: reduceMotion ? nil : Motion.spring)
                        } label: {
                            Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, Metrics.scrollBottomInset, for: .scrollContent)
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(L10n.prepSessionsTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { store.send(.newTapped) } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text(L10n.prepSessionNew))
            }
        }
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .navigationDestination(
            item: $store.scope(state: \.destination?.session, action: \.destination.session)
        ) { PrepSessionView(store: $0) }
    }
}
