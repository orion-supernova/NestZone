import ComposableArchitecture
import SwiftUI

/// The three ways to care, as buttons under the scene. Water (or food, or
/// warmth) is held; light takes a sunbeam to drag; a stroke is also rubbed on
/// the picture itself. Each has a one-tap way that does the same, and it is
/// what VoiceOver, Switch Control and Voice Control activate.
struct CareTools: View {
    let store: StoreOf<CompanionFeature>
    let hands: CareHands
    /// The tool that is out over the scene, if any.
    @Binding var tool: CareOverlayKind?
    let startedPour: () -> Void
    let finishedPour: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let family = store.careFamily
        VStack(spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                PourButton(
                    family: family, done: store.caredToday, hands: hands,
                    started: startedPour, finished: finishedPour,
                    oneTap: { store.send(.care(.nourish)) }
                )
                if !store.isUndecided {
                    CareCircle(title: family.title(.delight), symbol: family.symbol(.delight), isOn: tool == .sunbeam) {
                        if family == .plant {
                            tool = tool == .sunbeam ? nil : .sunbeam
                        } else {
                            store.send(.care(.delight))
                        }
                    } oneTap: {
                        store.send(.care(.delight))
                    }
                    CareCircle(title: family.title(.cuddle), symbol: family.symbol(.cuddle), isOn: false) {
                        store.send(.care(.cuddle))
                    } oneTap: {
                        store.send(.care(.cuddle))
                    }
                }
            }
            // At the accessibility sizes there is no hold, so no hint for one
            // and no second button doing what the first does.
            if tool == .sunbeam || !typeSize.isAccessibilitySize {
                Text(tool == .sunbeam ? L10n.nestieDragSun : family.holdTitle)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !typeSize.isAccessibilitySize {
                Button { store.send(.care(.nourish)) } label: {
                    Text(family.justFeed)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(minHeight: Metrics.minTapTarget)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }
}

/// One round control and its word.
private struct CareCircle: View {
    let title: LocalizedStringResource
    let symbol: String
    let isOn: Bool
    let action: () -> Void
    let oneTap: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .frame(width: 56, height: 56)
                    .glassControl(tinted: isOn ? theme.accent.opacity(0.35) : nil)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .oneLineUnlessAccessibility()
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityAction { oneTap() }
    }
}

/// Held to pour. The meter is drawn over the scene; a tap too short to pour
/// anything sends nothing, a cancelled one included. At the accessibility
/// sizes it sits in the room's scroll view, where a swipe starting on it would
/// pour, so there it is an ordinary button.
private struct PourButton: View {
    let family: CareFamily
    let done: Bool
    let hands: CareHands
    let started: () -> Void
    let finished: () -> Void
    let oneTap: () -> Void

    @GestureState private var isHeld = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            Button(action: oneTap) { face }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text(family.title(.nourish)))
                .accessibilityValue(done ? Text(L10n.companionCareDone) : Text(verbatim: ""))
                .accessibilityIdentifier("NestiePour")
        } else {
            holdable
        }
    }

    private var face: some View {
        VStack(spacing: 6) {
            Image(systemName: family.symbol(.nourish))
                .font(.title2.weight(.semibold))
                .frame(width: 68, height: 68)
                .glassControl(tinted: theme.accent.opacity(0.35))
                .overlay(alignment: .bottomTrailing) {
                    if done {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Palette.success)
                    }
                }
                .scaleEffect(isHeld && !reduceMotion ? 0.92 : 1)
                .animation(Motion.release, value: isHeld)
            Text(family.title(.nourish))
                .font(.caption.weight(.semibold))
                .oneLineUnlessAccessibility()
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private var holdable: some View {
        face
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isHeld) { _, held, _ in held = true }
                    .onEnded { _ in finished() }
            )
            .onChange(of: isHeld) { _, held in
                if held {
                    started()
                } else {
                    // A gesture the system cancels never ends: after the ending has
                    // had its turn, finish whatever is left.
                    Task { @MainActor in if hands.pourStart != nil { finished() } }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(family.title(.nourish)))
            .accessibilityValue(done ? Text(L10n.companionCareDone) : Text(verbatim: ""))
            .accessibilityAction { oneTap() }
            .accessibilityIdentifier("NestiePour")
    }
}

/// A ball for a pet to chase, or a note to sing to an egg: tapped three times
/// it counts as the play.
struct CareToy: View {
    let symbol: String
    let ground: CGPoint
    let done: () -> Void

    @State private var place = 0
    @State private var hits = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let spots: [CGPoint] = [
            CGPoint(x: ground.x + 104, y: ground.y - 24), CGPoint(x: ground.x - 108, y: ground.y - 80),
            CGPoint(x: ground.x + 92, y: ground.y - 140),
        ]
        Button {
            hits += 1
            if hits.isMultiple(of: 3) { done() }
            withAnimation(reduceMotion ? nil : Motion.pop) { place = (place + 1) % spots.count }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 36))
                .foregroundStyle(SceneInk.heart)
                .symbolEffect(.bounce, value: reduceMotion ? 0 : hits)
                .frame(width: 60, height: 60)
                .contentShape(.circle)
        }
        .buttonStyle(.pressableQuiet)
        .position(spots[place])
        .sensoryFeedback(.impact(weight: .light), trigger: hits)
        // The buttons under the scene already play; this is the picture's.
        .accessibilityHidden(true)
    }
}
