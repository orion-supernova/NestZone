import ComposableArchitecture
import SwiftUI

/// Cooking, full screen and big enough to read from across the counter.
///
/// One step at a time, in large type, on a pager that follows the finger. A
/// time in the text ("simmer for 10 minutes") is a tap that starts its timer,
/// and the timer follows the cook from step to step as a pill. The screen
/// stays on while this is open.
struct RecipeCookingView: View {
    @Bindable var store: StoreOf<RecipeDetailFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// "The screen stays on", said once and then gone.
    @State private var showsAwake = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            VStack(spacing: Metrics.stackSpacing) {
                top
                SegmentBar(count: store.recipe.steps.count, step: store.step)
                    .padding(.horizontal, 4)

                if store.timer.isActive {
                    TimerPill(timer: store.timer, currentStep: store.step) { store.send(.timerStopped) }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                StepPager(
                    steps: store.recipe.steps,
                    step: store.step,
                    tint: theme.ink,
                    reduceMotion: reduceMotion,
                    onStep: { store.send(.stepChanged($0)) },
                    onTimer: { store.send(.timerRequested(seconds: $0)) }
                )

                if store.step == 0, !store.toBuyIndices.isEmpty {
                    Button { store.send(.addToShoppingTapped) } label: {
                        Label {
                            Text(L10n.recipesDetailAddMissing(store.toBuyIndices.count))
                                .font(.subheadline.weight(.semibold))
                        } icon: { Image(systemName: "cart.badge.plus") }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.regular)
                    .disabled(store.isAddingToList)
                    .transition(.opacity)
                }

                controls
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, 8)
            .animation(Motion.spring, value: store.timer.isActive)
            .animation(Motion.spring, value: store.toBuyIndices.count)
            .accessibilityHidden(store.isDone)

            if store.isDone {
                FinishSeal(title: store.recipe.title) { store.send(.finishDismissed) }
                    .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: store.isDone)
        // Cooking is hands-free by nature; a screen that sleeps mid-step is the
        // most annoying thing this view could do.
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.send(.sceneBecameActive) }
        }
        .sensoryFeedback(.selection, trigger: store.step)
        .sensoryFeedback(.warning, trigger: store.timer.isFinished) { _, finished in finished }
        .sensoryFeedback(.success, trigger: store.isDone) { _, done in done }
        .task {
            try? await Task.sleep(for: .seconds(3))
            showsAwake = false
        }
        .alert($store.scope(state: \.alert, action: \.alert))
    }

    private var top: some View {
        HStack {
            IconButton(symbol: "xmark", label: L10n.commonClose) { store.send(.quitCookingTapped) }

            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Text(store.recipe.title).font(.headline).lineLimit(1)
                Text(L10n.recipesCookingStepsProgress(store.step + 1, max(store.recipe.steps.count, 1)))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 0)

            // Balances the close button so the title stays centred; says once
            // that the screen is staying on.
            ZStack {
                if showsAwake {
                    Image(systemName: "sun.max.fill")
                        .font(.body)
                        .foregroundStyle(.accentText)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .glassEffect(.regular, in: .circle)
                        .transition(.opacity)
                        .accessibilityLabel(Text(L10n.recipesCookingScreenOn))
                }
            }
            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
            .animation(Motion.fade, value: showsAwake)
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            SecondaryButton(L10n.recipesCookingBackButton, symbol: "chevron.left") {
                store.send(.previousStepTapped)
            }
            .disabled(store.step == 0)
            .opacity(store.step == 0 ? 0.4 : 1)

            PrimaryButton(
                store.isLastStep ? L10n.recipesCookingFinishButton : L10n.recipesCookingNextStepButton,
                symbol: store.isLastStep ? "checkmark" : "chevron.right"
            ) { store.send(.nextStepTapped) }
        }
    }
}

/// One segment per step, filling on the data curve: a transform, not a layout.
private struct SegmentBar: View {
    let count: Int
    let step: Int

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(count, 1), id: \.self) { index in
                Capsule()
                    .fill(.quaternary)
                    .frame(height: 4)
                    .overlay {
                        Capsule()
                            .fill(theme.accent)
                            .scaleEffect(x: index <= step ? 1 : 0, anchor: .leading)
                    }
                    .clipShape(.capsule)
            }
        }
        .animation(Motion.dataDraw, value: step)
        .accessibilityHidden(true)
    }
}

/// A timer as a pill: a ring that drains, the time left, and a way to stop it.
/// It is the only thing moving on the screen, and it moves once a second.
private struct TimerPill: View {
    let timer: RecipeDetailFeature.StepTimer
    let currentStep: Int
    let stop: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            ring
            VStack(alignment: .leading, spacing: 0) {
                if timer.isFinished {
                    Text(L10n.recipesTimerDoneTitle).font(.headline)
                } else {
                    Text(timer.formatted)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }
                if timer.step != currentStep {
                    Text(L10n.recipesTimerFromStep(timer.step + 1))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
            Spacer(minLength: 0)
            Button(action: stop) {
                Text(timer.isFinished ? L10n.commonOkButton : L10n.recipesTimerStop)
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 4)
            Circle()
                .trim(from: 0, to: timer.remaining)
                .stroke(theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // Linear: it drains at the pace the time does.
                .animation(reduceMotion ? nil : .linear(duration: 1), value: timer.remainingSeconds)
            if timer.isFinished {
                Image(systemName: "bell.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.accentText)
                    .symbolEffect(.bounce, options: .nonRepeating, value: timer.isFinished)
            }
        }
        .frame(width: 34, height: 34)
    }
}

/// The steps, one to a page, on a pager that follows the finger one to one,
/// gives way at the ends and turns on a short push or a quick flick.
private struct StepPager: View {
    let steps: [String]
    let step: Int
    let tint: Color
    let reduceMotion: Bool
    let onStep: (Int) -> Void
    let onTimer: (Int) -> Void

    /// How far the finger has dragged the pages.
    @State private var drag: CGFloat = 0

    @ScaledMetric(relativeTo: .title) private var textSize: CGFloat = 30

    private let turnDistance: CGFloat = 80
    private let turnVelocity: CGFloat = 500
    /// How much of the drag shows past the first or last step.
    private let rubberBand: CGFloat = 0.35

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            HStack(spacing: 0) {
                ForEach(steps.indices, id: \.self) { index in
                    // Only the neighbours are drawn: the rest are empty slots.
                    Group {
                        if abs(index - step) <= 1 {
                            page(index)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: width)
                    .accessibilityHidden(index != step)
                }
            }
            .offset(x: -CGFloat(step) * width + drag)
            .animation(reduceMotion ? Motion.fade : Motion.spring, value: step)
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        let dx = value.translation.width
                        let pastStart = step == 0 && dx > 0
                        let pastEnd = step == steps.count - 1 && dx < 0
                        drag = pastStart || pastEnd ? dx * rubberBand : dx
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let velocity = value.velocity.width
                        var target = step
                        if (dx < -turnDistance || velocity < -turnVelocity), step < steps.count - 1 {
                            target = step + 1
                        } else if (dx > turnDistance || velocity > turnVelocity), step > 0 {
                            target = step - 1
                        }
                        withAnimation(reduceMotion ? Motion.fade : Motion.spring) { drag = 0 }
                        if target != step { onStep(target) }
                    }
            )
            .accessibilityElement(children: .contain)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: if step < steps.count - 1 { onStep(step + 1) }
                case .decrement: if step > 0 { onStep(step - 1) }
                @unknown default: break
                }
            }
        }
        .clipped()
    }

    private func page(_ index: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.recipesCookingStepCardTitle(index + 1, steps.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.accentText)
                StepText(text: steps[index], tint: tint, size: textSize, onTimer: onTimer)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// A step's words, with each time in them a link that starts its timer.
/// Built once for the step, not on every frame of the pager.
private struct StepText: View {
    let onTimer: (Int) -> Void
    let size: CGFloat
    let text: String
    let tint: Color
    @State private var attributed: AttributedString

    init(text: String, tint: Color, size: CGFloat, onTimer: @escaping (Int) -> Void) {
        self.onTimer = onTimer
        self.size = size
        self.text = text
        self.tint = tint
        _attributed = State(initialValue: StepTimes.attributed(text, tint: tint))
    }

    var body: some View {
        Text(attributed)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .lineSpacing(4)
            .multilineTextAlignment(.leading)
            // Rebuilt only when the words (or the tint) change, never per frame.
            .onChange(of: text) { attributed = StepTimes.attributed(text, tint: tint) }
            .environment(\.openURL, OpenURLAction { url in
                guard let seconds = StepTimes.seconds(from: url) else { return .systemAction }
                onTimer(seconds)
                return .handled
            })
    }
}

/// The last step is done. A seal stamps in, once, and nothing else: nobody
/// else achieved anything yet.
private struct FinishSeal: View {
    let title: String
    let done: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamped = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 120))
                .foregroundStyle(theme.accent)
                .scaleEffect(stamped || reduceMotion ? 1 : 1.7)
                .rotationEffect(.degrees(stamped || reduceMotion ? 0 : -14))
                .opacity(stamped || reduceMotion ? 1 : 0)
                .accessibilityHidden(true)
            Text(L10n.recipesCookingEnjoy)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            PrimaryButton(L10n.recipesCookingDone, symbol: "checkmark", action: done)
                .padding(.horizontal, Metrics.screenPadding)
        }
        .padding(Metrics.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop(tint: theme.accent))
        .onAppear {
            // 0.6 s with an overshoot: a stamp, not a fade.
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) { stamped = true }
        }
    }
}
