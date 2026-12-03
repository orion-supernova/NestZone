import ComposableArchitecture
import SwiftUI

/// "Propose times": the sheet that starts a poll.
struct PollComposerSheet: View {
    @Bindable var store: StoreOf<PollComposerFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(text: $store.title) { Text(L10n.pollTitlePlaceholder) }
                                .font(.title3.weight(.semibold))
                                .textInputAutocapitalization(.sentences)
                                .focused($titleFocused)
                            Divider().opacity(0.4)
                            TextField(text: $store.note, axis: .vertical) { Text(L10n.calendarNotesPlaceholder) }
                                .font(.subheadline)
                                .lineLimit(1...3)
                        }
                    }
                    .shake(on: store.shakes)
                    .appear(0)

                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L10n.findTimeLength).groupLabel()
                            FlowLayout(spacing: 8) {
                                ForEach(PollComposerFeature.State.lengths, id: \.self) { minutes in
                                    Chip(FindTimeSheet.lengthText(minutes), isSelected: store.minutes == minutes) {
                                        store.send(.lengthPicked(minutes))
                                    }
                                }
                            }
                        }
                    }
                    .appear(1)

                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach($store.options) { $option in
                                HStack {
                                    DatePicker(selection: $option.start, in: Date()...) {
                                        EmptyView()
                                    }
                                    .labelsHidden()
                                    Spacer(minLength: 8)
                                    if store.options.count > PollComposerFeature.State.minOptions {
                                        Button { store.send(.removeOption(option.id)) } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .foregroundStyle(Palette.accessory)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(Text(L10n.calendarRemoveFromPlan))
                                    }
                                }
                            }
                            if store.options.count < PollComposerFeature.State.maxOptions {
                                Button { store.send(.addOptionTapped, animation: Motion.spring) } label: {
                                    Label { Text(L10n.pollAddTime) } icon: { Image(systemName: "plus.circle") }
                                        .font(.subheadline.weight(.medium))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                    .appear(2)

                    if let error = store.inlineError {
                        Text(error).font(.footnote).foregroundStyle(Palette.dangerText)
                    }

                    PrimaryButton(L10n.pollSend, symbol: "paperplane.fill", isLoading: store.isSubmitting) {
                        store.send(.submitTapped)
                    }
                    .disabled(!store.canSubmit)
                    .appear(3)
                }
                .padding(Metrics.screenPadding)
                .padding(.bottom, 20)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(L10n.pollComposerTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(L10n.commonCancel) }
                }
            }
            .animation(Motion.spring, value: store.options.count)
            .onAppear { titleFocused = true }
        }
    }
}

/// The poll card on the calendar: the open polls, one tap each, and for a
/// house without Plus one quiet row with the lock instead.
struct PollsCard: View {
    let polls: [TimePoll]
    let me: UserID?
    let memberCount: Int
    let isPro: Bool
    let open: (TimePollID) -> Void
    let upgrade: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !polls.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.calendarPlusPoll).groupLabel().padding(.leading, 4)
                VStack(spacing: 8) {
                    ForEach(polls) { poll in
                        row(poll)
                    }
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -6)))
        } else if !isPro {
            Button(action: upgrade) {
                HStack(spacing: 6) {
                    Text(L10n.pollQuietRow)
                    PlusMark(isLocked: true, style: .subheadline)
                    Spacer(minLength: 0)
                }
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .padding(.horizontal, Metrics.screenPadding)
                .frame(minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(L10n.proLockedHint))
        }
    }

    private func row(_ poll: TimePoll) -> some View {
        let answered = me.map { poll.answeredBy.contains($0) } ?? true
        return Button { open(poll.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: "checklist.checked")
                    .foregroundStyle(.accentText)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(poll.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(L10n.pollAnswered(poll.answeredBy.count, max(memberCount, poll.answeredBy.count)))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer(minLength: 8)
                if !answered {
                    Circle().fill(Palette.danger).frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                }
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiaryText)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }
}
