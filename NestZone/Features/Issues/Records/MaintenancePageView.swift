import ComposableArchitecture
import SwiftUI

/// One recurring job, pushed on the stack that asked for it.
struct MaintenancePageView: View {
    @Bindable var store: StoreOf<MaintenancePageFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let job = store.job {
                content(job)
            } else if store.isGone {
                EmptyStateView(
                    title: L10n.recJobGoneTitle,
                    message: L10n.recJobGoneMessage,
                    symbol: "calendar.badge.clock"
                )
                .frame(maxHeight: .infinity)
            } else {
                LoadingView()
            }
        }
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(store.job?.title ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.job != nil {
                ToolbarItem(placement: .primaryAction) { overflowMenu }
            }
        }
        .task { await store.send(.task).finish() }
        .sensoryFeedback(.success, trigger: store.ticks)
        .alert($store.scope(state: \.alert, action: \.alert))
        .confirmationDialog($store.scope(state: \.confirm, action: \.confirm))
        .hostedSheet(item: $store.scope(state: \.edit, action: \.edit)) { store in
            MaintenanceComposerSheet(store: store)
        }
    }

    private func content(_ job: MaintenanceJob) -> some View {
        let isTicked = store.tickedFrom != nil
        let days = job.daysUntilDue()
        let names = store.names
        return ScrollView {
            VStack(spacing: Metrics.sectionSpacing) {
                GlassCard(tint: days < 0 && !isTicked ? Palette.danger.opacity(0.1) : nil) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label { Text(job.every.summary) } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondaryText)
                        Text(job.title).font(.title2.weight(.semibold))
                        if isTicked {
                            Label { Text(L10n.recJobDoneNow) } icon: { Image(systemName: "checkmark.circle.fill") }
                                .font(.headline)
                                .foregroundStyle(Palette.successText)
                                .transition(.opacity.combined(with: .offset(y: 6)).reduced(reduceMotion))
                        } else {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.recJobNextDue).font(.caption).foregroundStyle(.secondaryText)
                                Text(job.nextDue.date, format: .dateTime.weekday(.wide).day().month(.wide))
                                    .font(.headline)
                                if days < 0 {
                                    Text(L10n.recDaysLate(-days)).font(.footnote).foregroundStyle(Palette.dangerText)
                                } else if days == 0 {
                                    Text(L10n.recDueToday).font(.footnote).foregroundStyle(Palette.warningText)
                                }
                            }
                            .transition(.opacity.reduced(reduceMotion))
                        }
                        lastDone(job, names: names)
                        PrimaryButton(L10n.recJobDone, symbol: "checkmark") { store.send(.markDoneTapped) }
                            .disabled(isTicked)
                            .proLocked(.issues, placement: .inset)
                    }
                }
                .appear(0)

                GlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        if let name = job.assetName {
                            Button { store.send(.openAssetTapped) } label: {
                                HStack {
                                    Label { Text(name) } icon: { Image(systemName: "washer") }
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Palette.accessory)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            Divider().opacity(0.4)
                        }
                        assigneeRow(job, names: names)
                        if job.autoChore {
                            Divider().opacity(0.4)
                            Label { Text(L10n.recJobAutoChoreOn) } icon: { Image(systemName: "checklist") }
                                .font(.footnote)
                                .foregroundStyle(.secondaryText)
                        }
                        if let notes = job.notes, !notes.isEmpty {
                            Divider().opacity(0.4)
                            Text(notes).font(.subheadline)
                        }
                    }
                }
                .appear(1)

                choreButton(job).appear(2)
            }
            .padding(Metrics.screenPadding)
            .padding(.bottom, Metrics.scrollBottomInset)
            .animation(reduceMotion ? Motion.fade : Motion.spring, value: isTicked)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    /// "Last done 12 Mar by Ayşe": the one thing the server keeps of the past.
    @ViewBuilder
    private func lastDone(_ job: MaintenanceJob, names: [UserID: String]) -> some View {
        if let done = job.lastDoneAt {
            let date = done.date.formatted(.dateTime.day().month(.abbreviated).year())
            Text(job.lastDoneBy.flatMap { names[$0] }.map { L10n.recLastDoneBy(date, $0) }
                ?? L10n.recLastDone(date))
                .font(.footnote)
                .foregroundStyle(.secondaryText)
        } else {
            Text(L10n.recNeverDone).font(.footnote).foregroundStyle(.secondaryText)
        }
    }

    @ViewBuilder
    private func assigneeRow(_ job: MaintenanceJob, names: [UserID: String]) -> some View {
        HStack(spacing: 10) {
            if let id = job.assignee, let user = store.members[id: id] {
                Avatar(user: user, size: 30)
                Text(names[id] ?? user.displayName).font(.subheadline.weight(.medium))
            } else {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.title3)
                    .foregroundStyle(.secondaryText)
                Text(L10n.recJobNobody).font(.subheadline).foregroundStyle(.secondaryText)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private func choreButton(_ job: MaintenanceJob) -> some View {
        let onList = job.taskID != nil
        return Button { store.send(.makeChoreTapped) } label: {
            HStack(spacing: 8) {
                if store.isMakingChore && !onList {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: onList ? "checkmark.circle" : "checklist")
                }
                Text(onList ? L10n.recJobOnChoreList : L10n.recJobMakeChore)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glass)
        .disabled(onList || store.isMakingChore)
        .proLocked(.issues, placement: .inset)
    }

    private var overflowMenu: some View {
        Menu {
            Button { store.send(.editTapped) } label: {
                Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
            }
            Divider()
            Button(role: .destructive) { store.send(.deleteTapped) } label: {
                Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .tint(.primary)
        .accessibilityLabel(Text(L10n.commonMore))
    }
}
