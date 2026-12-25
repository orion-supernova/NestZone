import ComposableArchitecture
import SwiftUI

/// The poll's content: the question, each time with how the house leans and
/// the three answers, and the way to pick one.
struct TimePollContent: View {
    @Bindable var store: StoreOf<TimePollFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                if let poll = store.poll {
                    header(poll).appear(0)
                    ForEach(Array(poll.options.enumerated()), id: \.element.id) { index, option in
                        optionCard(poll, option).appear(index + 1)
                    }
                    if store.canDelete {
                        Button(role: .destructive) { store.send(.deleteTapped) } label: {
                            Label { Text(L10n.pollDeleteTitle) } icon: { Image(systemName: "trash") }
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: Metrics.minTapTarget)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.dangerText)
                    }
                } else if !store.isLoaded {
                    SkeletonList(rows: 3, height: 110)
                } else if let error = store.loadFailed {
                    Text(error.errorDescription ?? "")
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    Text(L10n.pollGone)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .padding(Metrics.screenPadding)
            .padding(.bottom, 20)
        }
        .background(Backdrop(tint: theme.accent))
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .sensoryFeedback(.success, trigger: store.stamps)
    }

    // MARK: Header

    private func header(_ poll: TimePoll) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(poll.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                if let note = poll.note, !note.isEmpty {
                    Text(note).font(.subheadline).foregroundStyle(.secondaryText)
                }
                if poll.isClosed {
                    Label { Text(L10n.pollSet) } icon: { Image(systemName: "checkmark.seal.fill") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.successText)
                        // A stamp, not confetti: a date is admin.
                        .transition(reduceMotion ? .opacity : .scale(scale: 1.4).combined(with: .opacity))
                } else {
                    Text(L10n.pollAnswered(poll.answeredBy.count, max(store.members.count, poll.answeredBy.count)))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
        .animation(reduceMotion ? Motion.fade : Motion.pop, value: poll.isClosed)
    }

    // MARK: One time

    private func optionCard(_ poll: TimePoll, _ option: TimePollOption) -> some View {
        let chosen = poll.chosenOptionID == option.id
        let mine = store.currentUserID.flatMap { poll.answer(of: $0, for: option.id) }
        let isBest = poll.bestOptionID == option.id && !poll.isClosed
        return GlassCard(tint: chosen ? Palette.success.opacity(0.14) : nil) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.day(option, allDay: poll.isAllDay))
                            .font(.subheadline.weight(.semibold))
                        if !poll.isAllDay {
                            Text(Self.hours(option))
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 8)
                    if isBest {
                        Label { Text(L10n.pollBest) } icon: { Image(systemName: "sparkles") }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.ink)
                    }
                    if chosen {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success)
                    }
                }

                TallyBar(option: option, total: max(store.members.count, 1))

                if !poll.isClosed {
                    HStack(spacing: 8) {
                        ForEach(PollAnswer.allCases) { answer in
                            Chip(
                                answer.title,
                                isSelected: mine == answer
                            ) {
                                store.send(.answerTapped(optionID: option.id, answer))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    if isBest {
                        pickButton(option).foregroundStyle(.onAccent)
                            .buttonStyle(.glassProminent)
                            .tint(theme.accentFill)
                    } else {
                        pickButton(option).buttonStyle(.glass)
                    }
                }
            }
        }
    }

    private func pickButton(_ option: TimePollOption) -> some View {
        Button { store.send(.pickTapped(optionID: option.id)) } label: {
            Label { Text(L10n.pollPick) } icon: { Image(systemName: "calendar.badge.checkmark") }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(minHeight: Metrics.minTapTarget)
        }
        .disabled(store.isClosing || option.end.date <= Date())
    }

    private static func day(_ option: TimePollOption, allDay: Bool) -> String {
        option.start.date.formatted(Date.FormatStyle().weekday(.wide).day().month(.abbreviated).locale(L10n.locale))
    }

    private static func hours(_ option: TimePollOption) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)
        return "\(option.start.date.formatted(style)) – \(option.end.date.formatted(style))"
    }
}

extension PollAnswer {
    var title: String {
        switch self {
        case .yes: String(localized: L10n.pollYes)
        case .maybe: String(localized: L10n.pollMaybe)
        case .no: String(localized: L10n.pollNo)
        }
    }
}

/// How the house leans on one time: yes, maybe and no as a bar that grows on
/// `Motion.dataDraw` (money and data do not bounce), with the counts under it.
private struct TallyBar: View {
    let option: TimePollOption
    let total: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let denominator = Double(max(total, option.yes + option.maybe + option.no, 1))
                HStack(spacing: 2) {
                    segment(Palette.success, option.yes, width, denominator)
                    segment(Palette.warning, option.maybe, width, denominator)
                    segment(Palette.danger, option.no, width, denominator)
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 8)
            .background(.quaternary, in: .capsule)
            .clipShape(.capsule)
            .animation(reduceMotion ? Motion.fade : Motion.dataDraw, value: option)

            Text(L10n.pollTally(option.yes, option.maybe, option.no))
                .font(.caption2)
                .foregroundStyle(.secondaryText)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func segment(_ color: Color, _ count: Int, _ width: CGFloat, _ denominator: Double) -> some View {
        if count > 0 {
            Capsule()
                .fill(color)
                .frame(width: max(width * Double(count) / denominator - 2, 4))
        }
    }
}

/// The poll as a sheet over the calendar.
struct TimePollSheet: View {
    let store: StoreOf<TimePollFeature>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimePollContent(store: store)
                .navigationTitle(Text(L10n.calendarPlusPoll))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Text(L10n.commonClose) }
                    }
                }
        }
    }
}

/// The poll as a page, for one opened from a notification.
struct TimePollPageView: View {
    let store: StoreOf<TimePollFeature>

    var body: some View {
        TimePollContent(store: store)
            .navigationTitle(Text(L10n.calendarPlusPoll))
            .navigationBarTitleDisplayMode(.inline)
    }
}
