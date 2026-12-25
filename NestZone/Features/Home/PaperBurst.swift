import SwiftUI

/// A handful of paper bits thrown from where something got done. One burst per
/// change of `trigger`; nothing is drawn, and nothing runs, in between.
struct PaperBurst: View {
    let trigger: Int

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: trigger) { progress in
            Canvas { context, size in
                BurstPaper.draw(&context, size: size, progress: progress)
            }
        } keyframes: { _ in
            MoveKeyframe(0.0)
            LinearKeyframe(1.0, duration: 0.7)
        }
        .frame(width: 130, height: 110)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Outside the view, so the canvas may draw from any thread.
private enum BurstPaper {
    struct Bit {
        let angle: Double
        let reach: CGFloat
        let spin: Double
        let color: Color
    }

    static let bits: [Bit] = (0..<12).map { index in
        let colors = [Palette.tomato, Palette.amber, Palette.mint, Palette.oceanBlue, Palette.lemon, Palette.hotPink]
        return Bit(
            angle: Double(index) / 12 * 2 * .pi + (index.isMultiple(of: 2) ? 0.2 : -0.15),
            reach: index.isMultiple(of: 3) ? 52 : 38,
            spin: Double(index % 5) - 2,
            color: colors[index % colors.count]
        )
    }

    static let piece = Path(roundedRect: CGRect(x: -4, y: -2.5, width: 8, height: 5), cornerRadius: 1.5)

    static func draw(_ context: inout GraphicsContext, size: CGSize, progress: Double) {
        guard progress < 1 else { return }
        let out = 1 - pow(1 - progress, 3)
        for bit in bits {
            var copy = context
            copy.translateBy(
                x: size.width / 2 + CGFloat(cos(bit.angle) * out) * bit.reach,
                // Falls a little once it has flown.
                y: size.height / 2 + CGFloat(sin(bit.angle) * out) * bit.reach + CGFloat(progress * progress) * 22
            )
            copy.rotate(by: .radians(bit.spin * progress * 4))
            copy.opacity = 1 - progress * progress
            copy.fill(piece, with: .color(bit.color))
        }
    }
}

/// A tick as a pen would draw it, for `trim`.
struct TickShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.55))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.4, y: rect.minY + rect.height * 0.8))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.9, y: rect.minY + rect.height * 0.22))
        return path
    }
}

/// A tick that draws itself the first time it is seen.
struct DrawnTick: View {
    var width: CGFloat = 3
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TickShape()
            .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
            .stroke(style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            .onAppear {
                withAnimation(.easeOut(duration: 0.28)) { drawn = true }
            }
            .accessibilityHidden(true)
    }
}
