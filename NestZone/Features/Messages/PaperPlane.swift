import SwiftUI

// Messages' one piece of paper that moves: a message folded into a plane on its
// way up to its bubble, and the same plane waiting in a chat nobody has started.

/// A folded plane, nose to the right.
struct PaperPlane: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            PlaneWing(isUnder: false).fill(theme.accentFill)
            PlaneWing(isUnder: true).fill(theme.accentFill).opacity(0.6)
        }
        .accessibilityHidden(true)
    }
}

private struct PlaneWing: Shape {
    let isUnder: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w, y: h * 0.3))
        if isUnder {
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.62))
            p.addLine(to: CGPoint(x: w * 0.42, y: h))
        } else {
            p.addLine(to: CGPoint(x: 0, y: h * 0.18))
            p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.62))
        }
        p.closeSubpath()
        return p
    }
}

private struct Flight {
    var opacity = 0.0
    var x = 0.0
    var y = 0.0
    var angle = 0.0
    var scale = 1.0
}

/// One flight per send, from where the words were typed up to where their
/// bubble lands. Invisible the rest of the time.
struct PaperPlaneFlight: View {
    let flights: Int

    var body: some View {
        PaperPlane()
            .frame(width: 40, height: 32)
            .keyframeAnimator(initialValue: Flight(), trigger: flights) { content, flight in
                content
                    .scaleEffect(flight.scale)
                    .rotationEffect(.degrees(flight.angle))
                    .offset(x: flight.x, y: flight.y)
                    .opacity(flight.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(1)
                    LinearKeyframe(1, duration: 0.42)
                    LinearKeyframe(0, duration: 0.18)
                }
                KeyframeTrack(\.x) {
                    MoveKeyframe(-180)
                    CubicKeyframe(-124, duration: 0.2)
                    CubicKeyframe(-16, duration: 0.4)
                }
                KeyframeTrack(\.y) {
                    MoveKeyframe(34)
                    CubicKeyframe(6, duration: 0.2)
                    CubicKeyframe(-48, duration: 0.4)
                }
                KeyframeTrack(\.angle) {
                    MoveKeyframe(0)
                    CubicKeyframe(-26, duration: 0.3)
                    CubicKeyframe(6, duration: 0.3)
                }
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.4)
                    SpringKeyframe(1.1, duration: 0.2)
                    CubicKeyframe(0.55, duration: 0.4)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A chat with nothing in it: a plane waiting on its envelope. A tap sends it
/// round a loop.
struct ChatEmptyScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var loops = 0

    var body: some View {
        VStack(spacing: 14) {
            if !typeSize.isAccessibilitySize {
                Button { loops += 1 } label: {
                    ZStack {
                        Image(systemName: "envelope.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(PlacePalette.paper)
                            .offset(y: 34)
                        PaperPlane()
                            .frame(width: 76, height: 58)
                            .keyframeAnimator(initialValue: 0.0, trigger: loops) { plane, turn in
                                // Round a circle below the resting place and
                                // home again, nose first.
                                plane
                                    .offset(y: -34)
                                    .rotationEffect(.degrees(turn))
                                    .offset(y: 34)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    MoveKeyframe(0)
                                    CubicKeyframe(reduceMotion ? 0 : 360, duration: 0.9)
                                }
                            }
                            .offset(y: -22)
                    }
                    .frame(width: 180, height: 150)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityHidden(true)
            }
            Text(L10n.chatEmptyTitle)
                .displayFont(.title3)
            Text(L10n.chatEmptyHint)
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Metrics.screenPadding * 2)
    }
}
