import SwiftUI

/// Numbers the deck, its skeleton and its card share.
enum DeckMetrics {
    /// Two cards are built: the one in hand and the one coming forward. The
    /// old deck built three, and a poster each is a decode and a layer.
    static let visibleCards = 2
    /// Height kept clear at the bottom for the floating controls.
    static let controlsRoom: CGFloat = 92
    static let cornerRadius: CGFloat = 28
    /// How far a drag must travel before letting go answers.
    static let threshold: CGFloat = 110
    /// Release speed that answers even before the line, in points a second.
    static let flickSpeed: CGFloat = 800

    /// Fits a card of the given height-to-width ratio into the space available,
    /// so a small phone gets a shorter card rather than a cropped one.
    static func card(fitting available: CGSize, aspect: CGFloat) -> CGSize {
        let width = max(available.width, 0)
        let height = max(available.height, 0)
        return width * aspect <= height
            ? CGSize(width: width, height: width * aspect)
            : CGSize(width: min(height / aspect, width), height: height)
    }
}

/// What a deck says: the words and glyphs of its two answers.
struct DeckStyle {
    var yesStamp: LocalizedStringResource
    var noStamp: LocalizedStringResource
    var yesLabel: LocalizedStringResource
    var noLabel: LocalizedStringResource
    var yesSymbol = "checkmark"
    var positionLabel: (Int, Int) -> LocalizedStringResource
}

/// How far the card in hand has been pulled, 0 to 1, for the card behind it to
/// come forward by. A class of its own so only the cards that read it redraw
/// per frame of a drag, not the deck and not the card being dragged.
@MainActor
@Observable
final class DeckDrag {
    var progress: CGFloat = 0
    /// The same, signed by the side: -1 is all the way to no, 1 to yes. What
    /// the edge glow reads, so the card behind does not redraw for it.
    var signed: CGFloat = 0
}

/// A wash of green or red along the screen's edge as the card is pulled that
/// way. Opacity over two gradients built once: nothing is blurred per frame.
/// It is only an opacity, so Reduce Motion keeps it.
private struct DeckGlow: View {
    let drag: DeckDrag

    private static let yes = LinearGradient(
        colors: [Palette.success.opacity(0.45), .clear], startPoint: .trailing, endPoint: .leading
    )
    private static let no = LinearGradient(
        colors: [Palette.danger.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing
    )

    var body: some View {
        let signed = drag.signed
        ZStack {
            Rectangle().fill(Self.yes).opacity(max(signed, 0))
            Rectangle().fill(Self.no).opacity(max(-signed, 0))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One instruction from a hovering button to the card in hand. The card owns
/// its own offset, so a tap is passed down rather than the position being
/// reached into, and a button leaves the deck exactly the way a drag does.
struct DeckCommand: Equatable {
    let id: AnyHashable
    let isYes: Bool
}

/// The card stack and the controls that hover over it, shared by Movie night
/// and the dinner round.
///
/// The deck draws; it decides nothing. A card departing reports through
/// `onSwipe` once it has left, and `onUndo` asks for the last answer back, so
/// whatever owns the votes keeps the writes and their rollbacks.
struct SwipeDeck<Item: Identifiable, Card: View>: View {
    let items: [Item]
    /// Which card is on top, counting from one.
    let position: Int
    /// Every candidate in the round.
    let total: Int
    let canUndo: Bool
    let style: DeckStyle
    /// Height over width of a card.
    var aspect: CGFloat = 1.5
    /// Whether the deck runs under the bars, to the screen's edges.
    var fullBleed = false
    /// What a screen reader says for a card.
    let summary: (Item) -> String
    /// The colours a card casts on the room, from its picture at the pixel size
    /// it is drawn at. Nil leaves the room as it was.
    let tint: @MainActor (Item, CGSize) async -> DeckTint?
    let card: (Item, CGSize) -> Card
    let onSwipe: (Item, Bool) -> Void
    /// Opening a card rather than answering it, when it has anything more to show.
    var onOpen: ((Item) -> Void)?
    let onUndo: () -> Void

    @State private var command: DeckCommand?
    @State private var drag = DeckDrag()
    @State private var roomTint: DeckTint?
    /// The last card to leave and which way, so an undo can bring it back from
    /// the side it went.
    @State private var departed: (id: Item.ID, isYes: Bool)?
    @State private var returning: (id: Item.ID, isYes: Bool)?
    @State private var undoTaps = 0
    /// A card is on its way out: nothing else may be asked of the deck until it
    /// has gone, or an undo would bring back a card still in flight.
    @State private var isThrowing = false

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let insets = fullBleed ? geometry.safeAreaInsets : EdgeInsets()
            // Only the safe area itself, plus a hair. The counter hovers over
            // the card rather than being given a band of its own: reserving one
            // costs about ninety points of card on a phone, most of the
            // difference between a full-bleed deck and a stamp.
            let topRoom = insets.top + 8
            let bottomRoom = max(insets.bottom, 12) + DeckMetrics.controlsRoom
            let size = DeckMetrics.card(
                fitting: CGSize(
                    width: geometry.size.width - 32,
                    height: geometry.size.height - topRoom - bottomRoom
                ),
                aspect: aspect
            )

            ZStack {
                ForEach(
                    Array(items.prefix(DeckMetrics.visibleCards).enumerated().reversed()),
                    id: \.element.id
                ) { index, item in
                    DeckSlot(index: index, drag: drag) {
                        SwipeCard(
                            content: card(item, size),
                            size: size,
                            isTop: index == 0,
                            itemID: AnyHashable(item.id),
                            command: $command,
                            style: style,
                            label: summary(item),
                            canUndo: canUndo && !isThrowing,
                            isThrowing: $isThrowing,
                            enterFrom: returning.flatMap { $0.id == item.id ? $0.isYes : nil },
                            drag: drag,
                            onDepart: { isYes in
                                isThrowing = false
                                departed = (item.id, isYes)
                                returning = nil
                                onSwipe(item, isYes)
                            },
                            onOpen: onOpen.map { open in { open(item) } },
                            onUndo: undo
                        )
                    }
                    .zIndex(Double(DeckMetrics.visibleCards - index))
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, topRoom)
            .padding(.bottom, bottomRoom)
            .animation(reduceMotion ? Motion.fade : Motion.arrive, value: items.prefix(DeckMetrics.visibleCards).map(\.id))
            .overlay(alignment: .top) {
                counter.padding(.top, insets.top + 6)
            }
            .overlay(alignment: .bottom) {
                controls.padding(.bottom, max(insets.bottom, 12) + 12)
            }
            .onChange(of: items.first?.id) {
                // A new card in hand: nothing is in flight and nothing is owed.
                isThrowing = false
                command = nil
            }
            .task(id: items.first?.id) {
                guard let top = items.first else { return }
                let pixels = CGSize(width: size.width * displayScale, height: size.height * displayScale)
                let sampled = await tint(top, pixels)
                // A slow sample for a card already gone must not repaint the
                // room over the one that replaced it.
                guard !Task.isCancelled, let next = sampled, next != roomTint else { return }
                withAnimation(reduceMotion ? Motion.fade : .easeInOut(duration: 0.6)) { roomTint = next }
            }
        }
        .background {
            ZStack {
                DeckTintLayer(tint: roomTint).equatable()
                DeckGlow(drag: drag)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea(.container, edges: fullBleed ? .all : [])
        .sensoryFeedback(.selection, trigger: undoTaps)
    }

    private func undo() {
        guard canUndo, !isThrowing else { return }
        returning = departed
        undoTaps += 1
        onUndo()
    }

    /// Where you are in the round. A deck with no end in sight is the thing
    /// that makes people stop swiping.
    ///
    /// Position over total, not what is left over what is left: the deck holds
    /// only unanswered cards and shrinks as votes confirm, so counting down
    /// with it moved both numbers at once. This one climbs to a total that
    /// stays put.
    private var counter: some View {
        Text(L10n.deckPosition(position, total))
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassEffect(.regular, in: .capsule)
            // Progress is data: it moves, it does not bounce.
            .animation(Motion.dataDraw, value: position)
            .accessibilityLabel(Text(style.positionLabel(position, total)))
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// Tap targets for the same answers the swipe gives. Not everyone discovers
    /// a drag, and nobody should have to make one to say no thirty times.
    private var controls: some View {
        GlassGroup(spacing: 10) {
            HStack(spacing: 22) {
                // Smaller, and first: taking a card back is the rarer thing to
                // want, and it must not compete with the two answers for the
                // thumb that is about to give one.
                DeckButton(
                    symbol: "arrow.uturn.backward",
                    tint: Palette.warning,
                    label: L10n.movienightUndo,
                    diameter: 52,
                    isEnabled: canUndo && !isThrowing,
                    action: undo
                )
                DeckButton(
                    symbol: "xmark",
                    tint: Palette.danger,
                    label: style.noLabel,
                    isEnabled: !items.isEmpty && !isThrowing
                ) { fling(isYes: false) }
                DeckButton(
                    symbol: style.yesSymbol,
                    tint: Palette.success,
                    label: style.yesLabel,
                    isEnabled: !items.isEmpty && !isThrowing
                ) { fling(isYes: true) }
            }
        }
    }

    private func fling(isYes: Bool) {
        guard let top = items.first, command == nil, !isThrowing else { return }
        isThrowing = true
        command = DeckCommand(id: AnyHashable(top.id), isYes: isYes)
    }
}

/// A card's place in the stack. The card behind the one in hand reads how far
/// that one has been pulled and comes forward with it, which is why this is a
/// view of its own: the read is here and nowhere else.
private struct DeckSlot<Content: View>: View {
    let index: Int
    let drag: DeckDrag
    @ViewBuilder let content: Content

    var body: some View {
        // The card in hand must not read the progress: it is the one writing it.
        let lift = index > 0 ? drag.progress : 0
        let depth = max(CGFloat(index) - lift, 0)
        content
            .scaleEffect(1 - depth * 0.05)
            .offset(y: depth * 12)
            .allowsHitTesting(index == 0)
            .accessibilityHidden(index > 0)
    }
}

/// One of the answers, as a floating glass button.
private struct DeckButton: View {
    let symbol: String
    let tint: Color
    let label: LocalizedStringResource
    var diameter: CGFloat = 68
    /// Whether the button has anything to do. It owns how that looks rather
    /// than leaving the caller to dim it, so every control in the row goes
    /// inert the same way.
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.38, weight: .semibold))
                // Grey, not a pale version of the tint. A washed-out orange
                // still reads as orange, as the same button rendered badly,
                // where grey reads as a button with nothing behind it.
                .foregroundStyle(isEnabled ? AnyShapeStyle(tint) : AnyShapeStyle(.tertiaryText))
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        // The card gives the felt tap when it commits, so the press stays quiet.
        .buttonStyle(.pressableQuiet)
        // The glass stops responding to touch as well as to taps: an
        // interactive surface that lights up under a finger and then does
        // nothing is worse than one that never offered.
        .glassEffect(isEnabled ? .regular.interactive() : .regular, in: .circle)
        .opacity(isEnabled ? 1 : 0.55)
        .disabled(!isEnabled)
        .animation(Motion.fade, value: isEnabled)
        .accessibilityLabel(Text(label))
    }
}
