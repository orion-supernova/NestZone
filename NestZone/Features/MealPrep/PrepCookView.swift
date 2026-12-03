import ComposableArchitecture
import SwiftUI

/// Prep cooking mode: one step at a time, in the merged order, with a timer
/// for the steps that say a time. Like the recipe's own cooking mode, the
/// screen stays awake, and a timer that runs past the screen is a
/// notification.
struct PrepCookView: View {
    let plan: PrepPlan
    let titles: [RecipeID: String]
    let onClose: () -> Void

    @Dependency(\.push) private var push
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Frozen when cooking starts: the plan may change under a live read, and
    /// the step being cooked must not move or go out of range.
    @State private var steps: [PrepStep]
    @State private var index = 0
    @State private var endsAt: Date?
    /// One tick a second until the timer is out, then nothing.
    @State private var ticks: [Date] = []
    @State private var done = false
    @State private var taps = 0

    init(plan: PrepPlan, titles: [RecipeID: String], onClose: @escaping () -> Void) {
        self.plan = plan
        self.titles = titles
        self.onClose = onClose
        _steps = State(initialValue: plan.steps.sorted { $0.startAtMinute < $1.startAtMinute })
    }

    var body: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            HStack {
                Button(role: .close) {
                    stopTimer()
                    onClose()
                } label: { Text(L10n.commonDone) }
                    .buttonStyle(.glass)
                Spacer()
                Text(L10n.prepCookProgress(min(index + 1, steps.count), steps.count))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
            }
            ProgressView(value: Double(min(index, steps.count)), total: Double(max(steps.count, 1)))
                .tint(theme.accentFill)

            if done || steps.isEmpty {
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(Palette.success)
                    .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? false : done)
                Text(L10n.prepCookDone).font(.title2.weight(.bold))
                Spacer()
            } else {
                let step = steps[min(index, steps.count - 1)]
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: titles[step.recipeID] ?? "")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.accentText)
                    Text(verbatim: step.text)
                        .font(.title2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if step.passive {
                        Label { Text(L10n.prepCookPassive) } icon: { Image(systemName: "hourglass") }
                            .font(.footnote).foregroundStyle(.secondaryText)
                    }
                    Spacer(minLength: 0)
                    timer(for: step)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .id(step.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

                HStack(spacing: 12) {
                    Button { go(-1) } label: {
                        Image(systemName: "chevron.left").frame(width: 52, height: 52)
                    }
                    .buttonStyle(.glass).buttonBorderShape(.circle)
                    .disabled(index == 0)
                    .accessibilityLabel(Text(L10n.recipesCookingBackButton))

                    Button { go(1) } label: {
                        Text(index == steps.count - 1 ? L10n.prepCookFinish : L10n.recipesCookingNextStepButton)
                            .font(.headline)
                            .foregroundStyle(.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(theme.accentFill)
                }
            }
        }
        .padding(Metrics.screenPadding)
        .background(Backdrop(tint: theme.accent))
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            stopTimer()
        }
    }

    @ViewBuilder
    private func timer(for step: PrepStep) -> some View {
        let seconds = (step.minutes ?? (step.passive ? step.durationMinutes : 0)) * 60
        if seconds > 0 {
            if let endsAt {
                TimelineView(.explicit(ticks)) { context in
                    let left = max(0, Int(endsAt.timeIntervalSince(context.date).rounded(.up)))
                    Label {
                        Text(verbatim: String(format: "%d:%02d", left / 60, left % 60)).monospacedDigit()
                    } icon: { Image(systemName: "timer") }
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .glassCard(cornerRadius: Metrics.tightRadius)
                }
            } else {
                Button {
                    taps += 1
                    let start = Date()
                    endsAt = start.addingTimeInterval(TimeInterval(seconds))
                    ticks = (0...seconds).map { start.addingTimeInterval(TimeInterval($0)) }
                    let title = titles[step.recipeID] ?? step.text
                    Task { await push.scheduleTimer(seconds, title) }
                } label: {
                    Label { Text(L10n.prepCookStartTimer(PrepFormat.duration(seconds / 60))) } icon: {
                        Image(systemName: "timer")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                }
                .buttonStyle(.glass)
            }
        }
    }

    /// The timer and the notification it scheduled go together.
    private func stopTimer() {
        guard endsAt != nil else { return }
        endsAt = nil
        ticks = []
        Task { await push.cancelTimer() }
    }

    private func go(_ delta: Int) {
        taps += 1
        let next = index + delta
        stopTimer()
        withAnimation(reduceMotion ? Motion.fade : Motion.spring) {
            if next >= steps.count { done = true } else { index = max(0, next) }
        }
    }
}
