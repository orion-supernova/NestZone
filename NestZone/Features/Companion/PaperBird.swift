import SwiftUI

/// The bird that brings word from a housemate, cut and folded from paper like
/// the places' scenery: a tail, a body, a head and one wing on a crease.
///
/// The wing beats twice when a new message lands (`flight` changes) and then
/// rests, so nothing on the window keeps moving on its own. Under Reduce Motion
/// it stays folded.
struct PaperBird: View {
    let flight: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set once the line is up, so the first message beats too.
    @State private var landed = 0

    /// How far the wing is folded down at each step of the two beats.
    private static let beats: [Double] = [1, 0.15, 1, 0.15, 1]

    var body: some View {
        Group {
            if reduceMotion {
                bird(wing: 1)
            } else {
                PhaseAnimator(Self.beats.indices, trigger: landed) { step in
                    bird(wing: Self.beats[step])
                } animation: { _ in
                    .easeInOut(duration: 0.14)
                }
            }
        }
        .onChange(of: flight, initial: true) { landed = flight }
        .frame(width: 24, height: 20)
        .foregroundStyle(.accentText)
        .accessibilityHidden(true)
    }

    private func bird(wing: Double) -> some View {
        ZStack {
            Tail().opacity(0.55)
            Folds().opacity(0.85)
            Wing()
                // Hinged on the crease along the back.
                .scaleEffect(y: wing, anchor: UnitPoint(x: 0.5, y: 0.55))
                .opacity(0.65)
        }
    }

    /// Body and head, facing right, with the beak a point of paper.
    private struct Folds: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addLines([
                rect.at(0.18, 0.55), rect.at(0.62, 0.48), rect.at(0.78, 0.26),
                rect.at(1.0, 0.36), rect.at(0.82, 0.46), rect.at(0.66, 0.82),
            ])
            path.closeSubpath()
            return path
        }
    }

    private struct Tail: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addLines([rect.at(0, 0.34), rect.at(0.34, 0.56), rect.at(0.2, 0.72)])
            path.closeSubpath()
            return path
        }
    }

    private struct Wing: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addLines([rect.at(0.28, 0.55), rect.at(0.36, 0.02), rect.at(0.66, 0.55)])
            path.closeSubpath()
            return path
        }
    }

}

private extension CGRect {
    /// A point by its share of the rectangle.
    func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: minX + width * x, y: minY + height * y)
    }
}
