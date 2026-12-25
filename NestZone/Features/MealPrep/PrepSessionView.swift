import ComposableArchitecture
import SwiftUI

/// Plan one prep session: the recipes, the merged timeline, save and start.
struct PrepSessionView: View {
    @Bindable var store: StoreOf<PrepSessionFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var taps = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                if !store.isSaved { titleField }
                picker
                if store.hasGone {
                    Label { Text(L10n.prepSessionGoneNote) } icon: { Image(systemName: "exclamationmark.circle") }
                        .font(.footnote).foregroundStyle(.secondaryText)
                }
                if let timeline = store.timeline {
                    GlassCard { PrepTimelineView(timeline: timeline) }
                        .transition(.opacity)
                } else if store.isPlanning {
                    SkeletonList(rows: 2, height: 80)
                }
                if !store.isSaved, !store.picked.isEmpty { dayRow }
                actions
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, Metrics.stackSpacing)
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(store.isSaved ? store.title : String(localized: L10n.prepSessionNew)))
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.timeline)
        .sensoryFeedback(.selection, trigger: taps)
        .fullScreenCover(isPresented: Binding(
            get: { store.isCooking }, set: { if !$0 { store.send(.cookDismissed) } }
        )) {
            if let plan = store.plan {
                PrepCookView(plan: plan, titles: Dictionary(
                    plan.recipes.map { ($0.recipeID, $0.title) }, uniquingKeysWith: { first, _ in first }
                )) { store.send(.cookDismissed) }
            }
        }
    }

    private var titleField: some View {
        TextField(text: $store.title) { Text(L10n.prepSessionTitleField) }
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.minTapTarget)
            .glassCard(cornerRadius: Metrics.tightRadius)
    }

    @ViewBuilder
    private var picker: some View {
        if !store.isSaved {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.prepSessionPick(PrepSessionFeature.limit)).groupLabel().padding(.leading, 4)
                GlassCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(store.candidates.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().padding(.leading, 58) }
                            let on = store.picked.contains(item.id)
                            Button {
                                taps += 1
                                store.send(.toggled(item.id))
                            } label: {
                                HStack(spacing: 12) {
                                    PlateArt(dish: Dish.of(icon: item.emoji) ?? Dish.of(item.title), seed: item.title).frame(width: 34, height: 34)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: item.title).font(.subheadline).foregroundStyle(.primary)
                                        if item.thisWeek {
                                            Text(L10n.prepSessionThisWeek).font(.caption).foregroundStyle(.accentText)
                                        }
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(on ? AnyShapeStyle(.accentText) : AnyShapeStyle(.tertiary))
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: Metrics.minTapTarget)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }

    private var dayRow: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $store.plansDay) { Text(L10n.prepSessionPlanDay) }
                if store.plansDay {
                    DatePicker(selection: $store.day, in: Date()..., displayedComponents: .date) {
                        Text(L10n.prepSessionDay)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if store.plan?.steps.isEmpty == false {
            VStack(spacing: Metrics.stackSpacing) {
                Button { store.send(.startTapped) } label: {
                    Label { Text(L10n.prepStart) } icon: { Image(systemName: "play.fill") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.onAccent)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                }
                .buttonStyle(.glassProminent)
                .tint(theme.accentFill)

                if !store.isSaved {
                    Button { store.send(.saveTapped) } label: {
                        HStack(spacing: 8) {
                            if store.isSaving { ProgressView().controlSize(.small) }
                            Text(L10n.prepSessionSave).font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(.glass)
                    .disabled(store.isSaving)
                    .proLocked(.mealPlanning, placement: .inset)
                }
            }
        }
    }
}
