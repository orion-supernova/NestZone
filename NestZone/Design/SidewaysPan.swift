import SwiftUI
import UIKit

/// A sideways drag on something that lives in a scrolling page.
///
/// Not a `DragGesture`: attached inside a `ScrollView`, even simultaneously,
/// it takes the finger as soon as it has moved its minimum distance, whichever
/// way it went, and the page never scrolls. A swipe that started on a recipe
/// card, a scene or Nestie's window moved the page by nothing. This one is
/// UIKit's pan with one question before it begins: is the finger going
/// sideways? If not it fails there and then, and the touch is the page's.
struct SidewaysPan: UIGestureRecognizerRepresentable {
    struct Value: Equatable {
        var start: CGPoint
        var location: CGPoint
        var translation: CGSize
        /// Where a flick would carry it.
        var predictedEndTranslation: CGSize
    }

    /// Whether a drag heading this way (negative is towards the left) from
    /// here is wanted.
    /// One that is not is left to whoever else can use it, the way back among
    /// them.
    let accepts: (_ heading: CGFloat, _ start: CGPoint) -> Bool
    let onChanged: (Value) -> Void
    /// Always called once a drag has begun, with `nil` when it was taken away.
    let onEnded: (Value?) -> Void

    init(
        accepts: @escaping (_ heading: CGFloat, _ start: CGPoint) -> Bool = { _, _ in true },
        onChanged: @escaping (Value) -> Void = { _ in },
        onEnded: @escaping (Value?) -> Void
    ) {
        self.accepts = accepts
        self.onChanged = onChanged
        self.onEnded = onEnded
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(converter: converter, accepts: accepts)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.accepts = accepts
        context.coordinator.converter = context.converter
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChanged(value(context))
        case .ended: onEnded(value(context))
        case .cancelled, .failed: onEnded(nil)
        default: break
        }
    }

    private func value(_ context: Context) -> Value {
        let location = context.converter.localLocation
        let moved = context.converter.localTranslation ?? .zero
        let speed = context.converter.localVelocity ?? .zero
        return Value(
            start: CGPoint(x: location.x - moved.x, y: location.y - moved.y),
            location: location,
            translation: CGSize(width: moved.x, height: moved.y),
            predictedEndTranslation: CGSize(width: moved.x + speed.x * 0.2, height: moved.y + speed.y * 0.2)
        )
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var converter: CoordinateSpaceConverter
        var accepts: (CGFloat, CGPoint) -> Bool
        private var landed: CGPoint?

        init(converter: CoordinateSpaceConverter, accepts: @escaping (CGFloat, CGPoint) -> Bool) {
            self.converter = converter
            self.accepts = accepts
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            landed = touch.location(in: nil)
            return true
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            // Measured from where the finger landed, in the window: the pan's
            // own translation can still be zero when it is asked, which read
            // as "not sideways" and refused every swipe. Not its speed either:
            // a slow drag has none to read a direction from.
            let now = pan.location(in: nil)
            let from = landed ?? now
            let moved = CGPoint(x: now.x - from.x, y: now.y - from.y)
            guard abs(moved.x) > abs(moved.y) * 1.2 else { return false }
            return accepts(moved.x, converter.localLocation)
        }

        /// The way back from anywhere on the page waits to hear whether this
        /// drag is wanted here, or it takes every swipe to the right and a
        /// message can't be pulled to reply. It waits for nothing when the
        /// drag is refused above. The screen's edge always goes back, and the
        /// page's own scrolling waits for nobody.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer
                && !(other is UIScreenEdgePanGestureRecognizer)
                && !(other.view is UIScrollView)
                && !(other.delegate is Coordinator)
        }
    }
}

/// A finger held down, from the moment it lands: in a scrolling page a
/// `DragGesture` hears of it a beat late, while the page makes up its mind.
/// `ended` always follows `began`, whoever took the touch away.
struct TouchHold: UIGestureRecognizerRepresentable {
    let began: () -> Void
    let ended: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0
        return hold
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: began()
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
