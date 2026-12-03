import ComposableArchitecture
import SwiftUI

/// The "I'm away" sheet.
struct AwaySheet: View {
    @Bindable var store: StoreOf<AwayFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Shared(.pro) private var pro: ProStatus

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    GlassCard {
                        VStack(spacing: 12) {
                            DatePicker(selection: $store.from, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: [.date]) {
                                Text(L10n.awayFrom).font(.subheadline)
                            }
                            DatePicker(selection: $store.to, in: store.from..., displayedComponents: [.date]) {
                                Text(L10n.awayTo).font(.subheadline)
                            }
                            Divider().opacity(0.4)
                            TextField(text: $store.note) { Text(L10n.awayNote) }
                                .font(.subheadline)
                        }
                    }
                    .appear(0)

                    if !store.cover.isEmpty {
                        handOn.appear(0)
                    }

                    PrimaryButton(L10n.awaySave, symbol: "airplane", isLoading: store.isSaving) {
                        store.send(.saveTapped)
                    }
                    // A lapsed house can still take its runs back; saving a new
                    // one is Plus.
                    .proLocked(if: (pro.isPro || !pro.isLoaded) ? nil : ProFeature.calendarPlus, placement: .inset)
                    .appear(1)

                    if !store.mine.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.awayYours).groupLabel().padding(.leading, 4)
                            ForEach(store.mine) { run in
                                runRow(run)
                            }
                        }
                        .appear(2)
                    }
                }
                .padding(Metrics.screenPadding)
                .padding(.bottom, 20)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(L10n.calendarPlusAway))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(L10n.commonClose) }
                }
            }
            .task { await store.send(.task).finish() }
            .alert($store.scope(state: \.alert, action: \.alert))
            .animation(Motion.spring, value: store.cover)
            .animation(Motion.spring, value: store.mine)
            .sensoryFeedback(.success, trigger: store.saves)
        }
    }

    /// "Hand these on?": the chores that fall due while away, and a housemate
    /// to give them to. Never done unasked.
    private var handOn: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.awayHandOnTitle).font(.subheadline.weight(.semibold))
                Text(L10n.awayHandOnBody(store.cover.count))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                ForEach(store.cover) { chore in
                    Label { Text(chore.title) } icon: { Image(systemName: "checklist") }
                        .font(.footnote)
                }
                HStack(spacing: 8) {
                    Menu {
                        ForEach(store.others) { member in
                            Button(member.displayName) { store.send(.handOnTapped(to: member.id)) }
                        }
                    } label: {
                        Label { Text(L10n.awayHandOnChoose) } icon: { Image(systemName: "person.crop.circle.badge.checkmark") }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(.glass)
                    .disabled(store.isHandingOn || store.others.isEmpty)

                    Button { store.send(.skipHandOnTapped) } label: {
                        Text(L10n.awayHandOnSkip)
                            .font(.subheadline)
                            .frame(minHeight: Metrics.minTapTarget)
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondaryText)
                }
            }
        }
    }

    private func runRow(_ run: AwayRun) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AwayText.range(from: run.from, to: run.to)).font(.subheadline.weight(.semibold))
                if let note = run.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.secondaryText)
                }
            }
            Spacer(minLength: 8)
            Button { store.send(.clearTapped(run.id)) } label: {
                Text(L10n.awayBack)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.minTapTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.accentText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }
}

enum AwayText {
    /// "Fri 5 Dec – Sun 7 Dec", or one day.
    static func range(from: String, to: String) -> String {
        let style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).locale(L10n.locale)
        guard let start = MealDate.date(from) else { return from }
        let first = start.formatted(style)
        guard from != to, let end = MealDate.date(to) else { return first }
        return "\(first) – \(end.formatted(style))"
    }

    /// "Sunday": a day said as a weekday within the week, a short date beyond.
    static func until(_ key: String, now: Date = Date()) -> String {
        guard let date = MealDate.date(key) else { return key }
        if date.timeIntervalSince(now) < 6 * 86_400 {
            return date.formatted(Date.FormatStyle().weekday(.wide).locale(L10n.locale))
        }
        return date.formatted(Date.FormatStyle().day().month(.abbreviated).locale(L10n.locale))
    }
}
