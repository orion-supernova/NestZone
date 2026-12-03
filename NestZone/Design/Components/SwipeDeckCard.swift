import SwiftUI

/// The card in hand: follows the finger, tilts with it, and leaves on a throw.
///
/// The drag lives here and nowhere above. `content` is built once by the deck
/// and only transformed in this view, so a frame of dragging redraws the
/// stamps and the card's offset and never the poster or its caption.
struct SwipeCard<Content: View>: View {
    let content: Content
    let size: CGSize
    let isTop: Bool
    let itemID: AnyHashable
    @Binding var command: DeckCommand?
    let style: DeckStyle
    let label: String
    let canUndo: Bool
    @Binding var isThrowing: Bool
    let drag: DeckDrag
    /// Called once the card has left the screen, with the answer.
    let onDepart: (Bool) -> Void
    let onOpen: (() -> Void)?
    let onUndo: () -> Void

    @State private var offset: CGSize
    @State private var tilt: Double
    @State private var fade = 1.0
    @State private var isDragging = false
    /// True while a finger is down on the card. A gesture the system cancels
    /// never ends, so this is what notices it and puts the card back.
    @GestureState private var isTouching = false
    /// Grabbed below the middle, so the card tilts the other way, like a real one.
    @State private var grabbedLow = false
    @State private var isGone = false
    /// A stamp held at full strength by a button, which has no finger to fade it.
    @State private var forced: Bool?
    /// Which side of the line the finger is on: -1, 0 or 1. Keyed for the
    /// haptic, which is the finger's alone.
    @State private var armedSide = 0
    @State private var commits = 0
    @State private var yesPops = 0
    @State private var noPops = 0
    private let entry: Bool?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        content: Content,
        size: CGSize,
        isTop: Bool,
        itemID: AnyHashable,
        command: Binding<DeckCommand?>,
        style: DeckStyle,
        label: String,
        canUndo: Bool,
        isThrowing: Binding<Bool>,
        enterFrom: Bool?,
        drag: DeckDrag,
        onDepart: @escaping (Bool) -> Void,
        onOpen: (() -> Void)?,
        onUndo: @escaping () -> Void
    ) {
        self.content = content
        self.size = size
        self.isTop = isTop
        self.itemID = itemID
        _command = command
        self.style = style
        self.label = label
        self.canUndo = canUndo
        _isThrowing = isThrowing
        self.drag = drag
        self.onDepart = onDepart
        self.onOpen = onOpen
        self.onUndo = onUndo
        entry = enterFrom
        // A card taken back starts where it left and comes home.
        _offset = State(initialValue: enterFrom.map { CGSize(width: $0 ? 700 : -700, height: 0) } ?? .zero)
        _tilt = State(initialValue: enterFrom.map { $0 ? 22 : -22 } ?? 0)
    }

    private var yesStrength: Double {
        forced == true ? 1 : min(Double(max(0, offset.width) / DeckMetrics.threshold), 1)
    }
    private var noStrength: Double {
        forced == false ? 1 : min(Double(max(0, -offset.width) / DeckMetrics.threshold), 1)
    }

    var body: some View {
        // The touch target is a fixed frame that never moves, so the drag is
        // measured in a space the card's own tilt cannot bend.
        ZStack { moving }
            .frame(width: size.width, height: size.height)
            .contentShape(.rect)
            .gesture(dragGesture, isEnabled: isTop && !isGone)
            .onTapGesture {
                guard isTop, !isGone, let onOpen else { return }
                onOpen()
            }
            .onAppear(perform: arrive)
            .onChange(of: isTouching) { _, touching in
                guard !touching, isDragging, !isGone else { return }
                isDragging = false
                snapBack(velocity: 0)
            }
            .onChange(of: command) { _, new in
                guard let new, new.id == itemID, isTop else { return }
                command = nil
                guard !isGone else { return }
                // The stamp lands first, so the tap reads as a decision and the
                // card is not simply gone.
                isGone = true
                isThrowing = true
                forced = new.isYes
                Task {
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(110)) }
                    depart(isYes: new.isYes, speed: 0, lift: -40)
                }
            }
            // The moment letting go would answer, once per crossing: the hand
            // learns where the line is without looking for it.
            .sensoryFeedback(.impact(weight: .light), trigger: armedSide) { _, side in side != 0 }
            .sensoryFeedback(.success, trigger: commits)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityActions {
                Button(action: { act(isYes: true) }) { Text(style.yesLabel) }
                Button(action: { act(isYes: false) }) { Text(style.noLabel) }
                if canUndo { Button(action: onUndo) { Text(L10n.movienightUndo) } }
            }
            .modifier(OpenAction(action: onOpen))
    }

    private var moving: some View {
        content
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: DeckMetrics.cornerRadius, style: .continuous))
            .background {
                // The shadow is cast by a plain shape behind the card rather
                // than by the card, which would be a shadow pass over a
                // photograph on every frame of a drag.
                RoundedRectangle(cornerRadius: DeckMetrics.cornerRadius, style: .continuous)
                    .fill(.black)
                    .shadow(color: .black.opacity(0.22), radius: 18, y: 10)
            }
            .overlay(alignment: .topLeading) {
                DeckStamp(text: style.yesStamp, tint: Palette.success, tilt: -14, pops: yesPops)
                    .opacity(yesStrength)
                    .padding(.top, 64)
                    .padding(.leading, 24)
            }
            .overlay(alignment: .topTrailing) {
                DeckStamp(text: style.noStamp, tint: Palette.danger, tilt: 14, pops: noPops)
                    .opacity(noStrength)
                    .padding(.top, 64)
                    .padding(.trailing, 24)
            }
            .offset(offset)
            .rotationEffect(.degrees(tilt))
            .opacity(fade)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    grabbedLow = value.startLocation.y > size.height / 2
                }
                offset = value.translation
                // None under Reduce Motion: the card still follows the finger,
                // which is the person moving it, but it does not tilt by itself.
                tilt = reduceMotion ? 0 : tilt(for: value.translation.width)
                let progress = (min(abs(value.translation.width) / DeckMetrics.threshold, 1) * 50).rounded() / 50
                if progress != drag.progress {
                    drag.progress = progress
                    drag.signed = value.translation.width < 0 ? -progress : progress
                }
                arm(value.translation.width)
            }
            .onEnded { value in
                isDragging = false
                let dx = value.translation.width
                let vx = value.velocity.width
                // A flick counts even before the line: fast, far enough to be
                // meant, and the way the card was already going.
                let flicked = abs(vx) > DeckMetrics.flickSpeed && abs(dx) >= 24 && vx * dx > 0
                if abs(dx) > DeckMetrics.threshold || flicked {
                    depart(isYes: dx > 0, speed: abs(vx), lift: value.translation.height)
                } else {
                    snapBack(velocity: Double(vx / max(abs(dx), 1)))
                }
            }
    }

    /// Back where it started, carrying the speed it was let go at.
    private func snapBack(velocity: Double) {
        armedSide = 0
        let carried = max(min(velocity, 12), -12)
        withAnimation(.interpolatingSpring(mass: 1, stiffness: 341, damping: 30, initialVelocity: carried)) {
            offset = .zero
            tilt = 0
            drag.progress = 0
            drag.signed = 0
        }
    }

    private func tilt(for width: CGFloat) -> Double {
        let degrees = max(min(Double(width) / 18, 20), -20)
        return grabbedLow ? -degrees : degrees
    }

    /// The card is taken back: it comes home from the side it went, or fades in
    /// where it stands.
    private func arrive() {
        guard entry != nil else { return }
        if reduceMotion {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { offset = .zero; tilt = 0; fade = 0 }
            withAnimation(Motion.fade) { fade = 1 }
        } else {
            withAnimation(Motion.arrive) { offset = .zero; tilt = 0 }
        }
    }

    /// An answer from VoiceOver's actions: the same path as a button.
    private func act(isYes: Bool) {
        guard isTop, !isGone, !isThrowing else { return }
        isGone = true
        isThrowing = true
        forced = isYes
        depart(isYes: isYes, speed: 0, lift: -40)
    }

    /// Throws the card off the way it was going, then reports, so it never
    /// snaps back before it leaves.
    private func depart(isYes: Bool, speed: CGFloat, lift: CGFloat) {
        isGone = true
        isThrowing = true
        commits += 1
        if reduceMotion {
            // No flight: the card fades where it was let go, stamp showing.
            forced = isYes
            withAnimation(.easeOut(duration: 0.18)) { fade = 0 } completion: { finish(isYes: isYes) }
        } else {
            let distance = size.width * 1.55
            let travel = distance - abs(offset.width)
            let duration = min(max(Double(travel / max(speed, 1400)), 0.16), 0.30)
            withAnimation(.easeOut(duration: duration)) {
                offset = CGSize(width: isYes ? distance : -distance, height: lift)
                tilt = isYes ? 26 : -26
                drag.progress = 1
            } completion: { finish(isYes: isYes) }
        }
    }

    private func finish(isYes: Bool) {
        // The card behind is the card in hand now, and starts from rest.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { drag.progress = 0 }
        // The glow goes out on its own, a beat after the card.
        withAnimation(Motion.fade) { drag.signed = 0 }
        onDepart(isYes)
    }

    /// Notes when a drag crosses the line in either direction. Arming pops
    /// that side's stamp; drawing back under it disarms quietly.
    private func arm(_ width: CGFloat) {
        let side = abs(width) > DeckMetrics.threshold ? (width > 0 ? 1 : -1) : 0
        guard side != armedSide else { return }
        armedSide = side
        guard side != 0, !reduceMotion else { return }
        if side > 0 { yesPops += 1 } else { noPops += 1 }
    }
}

/// Makes the card openable for VoiceOver, when it can be opened at all.
private struct OpenAction: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, action)
        } else {
            content
        }
    }
}

/// A word stamped on the card: tilted, outlined, in the answer's colour.
struct DeckStamp: View {
    let text: LocalizedStringResource
    let tint: Color
    let tilt: Double
    /// Bumped each time a drag crosses the line, so the stamp lands again.
    let pops: Int

    var body: some View {
        Text(text)
            .font(.system(.title, design: .rounded, weight: .heavy))
            .textCase(.uppercase)
            .tracking(2)
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tint, lineWidth: 4)
            }
            // Stamped on as the line is crossed: too big, then settling.
            .keyframeAnimator(initialValue: CGFloat(1), trigger: pops) { stamp, scale in
                stamp.scaleEffect(scale)
            } keyframes: { _ in
                MoveKeyframe(1.25)
                SpringKeyframe(1, duration: 0.35, spring: .init(duration: 0.35, bounce: 0.5))
            }
            .rotationEffect(.degrees(tilt))
            .accessibilityHidden(true)
    }
}
