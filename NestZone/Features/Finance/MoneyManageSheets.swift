import ComposableArchitecture
import SwiftUI

/// Repeating expenses: every rule the house has, with pause, resume and stop.
///
/// Each write shows its result at once and owns its rollback: a refused one
/// changed nothing on the server, so no push is coming to put the row back.
struct RecurringSheet: View {
    let homeID: HomeID

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Shared(.pro) private var pro: ProStatus

    @State private var read = LiveRead<[RecurringExpense]>()
    @State private var gone: Set<RecurrenceID> = []
    @State private var active: [RecurrenceID: Bool] = [:]
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.stackSpacing) {
                    if let rules = read.value {
                        let shown = rules.filter { !gone.contains($0.id) }
                        if shown.isEmpty {
                            EmptyStateView(
                                title: L10n.mpRecurringEmptyTitle, message: L10n.mpRecurringEmptyMessage,
                                symbol: "arrow.triangle.2.circlepath", isCompact: true
                            )
                        }
                        ForEach(shown) { rule in row(rule) }
                    } else if read.failed {
                        EmptyStateView(title: L10n.mpChartsFailedTitle, message: L10n.mpChartsFailedMessage, symbol: "arrow.triangle.2.circlepath", isCompact: true)
                    } else {
                        SkeletonList(rows: 3, height: 72).redacted(reason: .placeholder)
                    }
                    if let failure {
                        Text(failure).font(.footnote).foregroundStyle(Palette.dangerText)
                    }
                }
                .padding(Metrics.screenPadding)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.mpRecurringTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: L10n.commonClose)) { dismiss() }
                }
            }
        }
        .task { await read.run { moneyPlus.recurring(homeID) } }
        .onChange(of: read.value) { _, _ in active = [:] }
    }

    private func row(_ rule: RecurringExpense) -> some View {
        let isActive = active[rule.id] ?? rule.active
        return GlassCard {
            HStack(spacing: 12) {
                Image(systemName: rule.category.symbol)
                    .foregroundStyle(rule.category.tint)
                    .frame(width: 34, height: 34)
                    .background(rule.category.tint.opacity(0.16), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(isActive
                        ? L10n.mpCycleNext(String(localized: rule.cycle.title), rule.nextAt.date.formatted(.dateTime.day().month(.abbreviated)))
                        : L10n.mpPaused)
                        .font(.caption).foregroundStyle(.secondaryText)
                }
                Spacer(minLength: 8)
                Text(Money.text(rule.amount, currency: rule.currency))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                Menu {
                    if isActive {
                        Button(String(localized: L10n.mpPause), systemImage: "pause") { set(rule, active: false) }
                    } else {
                        Button(String(localized: L10n.mpResume), systemImage: "play") { set(rule, active: true) }
                    }
                    Button(String(localized: L10n.mpStopRepeating), systemImage: "xmark", role: .destructive) { stop(rule) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .accessibilityLabel(Text(L10n.mpMore))
            }
        }
        .opacity(isActive ? 1 : 0.7)
    }

    private func set(_ rule: RecurringExpense, active makeActive: Bool) {
        if makeActive, !pro.isPro { paywall.request(.finance); return }
        failure = nil
        let before = active[rule.id]
        active[rule.id] = makeActive
        Task {
            do {
                if makeActive { try await moneyPlus.resumeRecurrence(rule.id) } else { try await moneyPlus.pauseRecurrence(rule.id) }
            } catch {
                active[rule.id] = before
                failure = AppError(error).errorDescription
            }
        }
    }

    private func stop(_ rule: RecurringExpense) {
        failure = nil
        gone.insert(rule.id)
        Task {
            do { try await moneyPlus.removeRecurrence(rule.id) } catch {
                gone.remove(rule.id)
                failure = AppError(error).errorDescription
            }
        }
    }
}

/// Saved splits (Plus to make, free to remove): "Everyone", "Just us two",
/// "The flat, rent weights". Applied from the expense composer.
struct PresetsSheet: View {
    let homeID: HomeID
    let members: IdentifiedArrayOf<User>

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Shared(.pro) private var pro: ProStatus

    @State private var read = LiveRead<[SplitPreset]>()
    @State private var gone: Set<SplitPresetID> = []
    @State private var adding = false
    @State private var name = ""
    @State private var mode: PresetMode = .equal
    @State private var chosen: Set<UserID> = []
    @State private var weights: [UserID: Double] = [:]
    @State private var isSaving = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.stackSpacing) {
                    if let presets = read.value {
                        let shown = presets.filter { !gone.contains($0.id) }
                        if shown.isEmpty && !adding {
                            EmptyStateView(
                                title: L10n.mpPresetsEmptyTitle, message: L10n.mpPresetsEmptyMessage,
                                symbol: "person.2.crop.square.stack", isCompact: true
                            )
                        }
                        ForEach(shown) { preset in row(preset) }
                    } else if !read.failed {
                        SkeletonList(rows: 2, height: 64).redacted(reason: .placeholder)
                    }
                    if adding { form }
                    if let failure { Text(failure).font(.footnote).foregroundStyle(Palette.dangerText) }
                }
                .padding(Metrics.screenPadding)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.mpPresetsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: L10n.commonClose)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { startAdding() } label: {
                        Label { Text(L10n.mpPresetsNew) } icon: { Image(systemName: "plus") }
                    }
                    .overlay(alignment: .topTrailing) { PlusBadge(isInset: true).opacity(pro.isPro ? 0 : 1) }
                }
            }
        }
        .task { await read.run { moneyPlus.presets(homeID) } }
    }

    private func row(_ preset: SplitPreset) -> some View {
        GlassCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(preset.name).font(.subheadline.weight(.semibold))
                    Text(preset.people.map { members[id: $0]?.displayName ?? String(localized: L10n.issuesSomeone) }.formatted())
                        .font(.caption).foregroundStyle(.secondaryText).lineLimit(2)
                }
                Spacer(minLength: 8)
                Button(role: .destructive) { remove(preset) } label: {
                    Image(systemName: "trash").frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .accessibilityLabel(Text(L10n.commonDelete))
            }
        }
    }

    private var form: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                TextField(String(localized: L10n.mpPresetsName), text: $name)
                    .textFieldStyle(.roundedBorder)
                InnerSwitch(
                    options: [PresetMode.equal, .shares], selected: mode,
                    title: { $0 == .equal ? L10n.financeSplitEqual : L10n.financeSplitShares }, inset: 0
                ) { mode = $0 }
                ForEach(members) { member in
                    HStack {
                        Button {
                            if chosen.contains(member.id) { chosen.remove(member.id) } else { chosen.insert(member.id) }
                        } label: {
                            HStack {
                                Avatar(user: member, size: 28, viewable: false)
                                Text(member.displayName).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: chosen.contains(member.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(chosen.contains(member.id) ? Color.accentColor : .secondary)
                            }
                            .frame(minHeight: Metrics.minTapTarget)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if mode == .shares, chosen.contains(member.id) {
                            Stepper(value: Binding(get: { weights[member.id] ?? 1 }, set: { weights[member.id] = $0 }), in: 0.5...10, step: 0.5) {
                                Text(weights[member.id] ?? 1, format: .number).monospacedDigit()
                            }
                            .fixedSize()
                        }
                    }
                }
                PrimaryButton(L10n.commonSave, isLoading: isSaving) { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || chosen.isEmpty)
            }
        }
    }

    private func startAdding() {
        guard pro.isPro else { paywall.request(.finance); return }
        adding = true
        chosen = Set(members.ids)
        name = ""
    }

    private func save() {
        isSaving = true
        failure = nil
        let ordered = members.map(\.id).filter { chosen.contains($0) }
        let rows = ordered.map { ExpenseWeight(userID: $0, weight: weights[$0] ?? 1) }
        Task {
            do {
                try await moneyPlus.createPreset(homeID, name, mode, ordered, rows, nil)
                adding = false
            } catch {
                failure = AppError(error).errorDescription
            }
            isSaving = false
        }
    }

    private func remove(_ preset: SplitPreset) {
        gone.insert(preset.id)
        Task {
            do { try await moneyPlus.removePreset(preset.id) } catch {
                gone.remove(preset.id)
                failure = AppError(error).errorDescription
            }
        }
    }
}
