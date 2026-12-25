import SwiftUI

/// The small paper thing at the dock's leading edge: a pan that steams, a
/// calendar leaf counting down the minutes, popcorn popping.
///
/// It moves for a few seconds when it arrives or is paged to, then holds its
/// resting pose. The dock is on every screen, so nothing here runs at rest.
struct DockEmblem: View {
    let item: DockItem
    let now: Date
    let isCurrent: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When the current burst of motion began; `nil` at rest.
    @State private var started: Date? = nil

    /// How long one burst lasts.
    private static let burst: Double = 4

    var body: some View {
        let art = art
        let isDark = scheme == .dark
        let started = started
        let length = Self.burst
        let interval = EffectsBudget.interval(fps: EffectsBudget.shared.saver ? 15 : 30)
        TimelineView(.animation(minimumInterval: interval, paused: started == nil || scenePhase != .active)) { timeline in
            let time = started.map { max(timeline.date.timeIntervalSince($0), 0) } ?? 0
            Canvas(rendersAsynchronously: true) { context, size in
                context.scaleBy(x: size.width / 30, y: size.height / 30)
                // Dies away over the last second, so it settles instead of stopping.
                let strength = started == nil ? 0 : min(max(length - time, 0), 1)
                art.draw(&context, time: time, strength: strength, isDark: isDark)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
        .task(id: Moment(page: item.pageID, isCurrent: isCurrent, isLive: isLive)) {
            guard isCurrent, !reduceMotion else {
                self.started = nil
                return
            }
            self.started = Date()
            try? await Task.sleep(for: .seconds(Self.burst))
            guard !Task.isCancelled else { return }
            self.started = nil
        }
    }

    private struct Moment: Equatable {
        let page: String
        let isCurrent: Bool
        let isLive: Bool
    }

    /// Something getting under way is news: it plays again.
    private var isLive: Bool {
        if case .happening = item { true } else { false }
    }

    private var art: DockArt {
        switch item {
        case .dinner, .dinnerUndecided, .dinnerSuggestion:
            .pan
        case .movieRound, .noMovieRound:
            .popcorn
        case .happening:
            .leaf(text: "", isLive: true)
        case let .startingSoon(occurrence):
            .leaf(text: "\(max(Int((occurrence.start.timeIntervalSince(now) / 60).rounded(.up)), 1))", isLive: false)
        case let .nextEvent(occurrence):
            .leaf(text: occurrence.start.formatted(Date.FormatStyle().day().locale(L10n.locale)), isLive: false)
        case .noEvent, .add:
            .leaf(text: "–", isLive: false)
        }
    }
}

/// What an emblem draws, in a 30 by 30 space. A value, so the canvas can draw
/// it from any thread.
private enum DockArt: Sendable, Equatable {
    case pan
    case popcorn
    case leaf(text: String, isLive: Bool)

    private static let paper = HomeTone(0xFFF8EC, dim: 0.86)
    private static let ink = HomeTone(0x2A1730)
    private static let red = HomeTone(0xC93F29)
    private static let pot = HomeTone(0x2B4A9E)
    private static let kernel = HomeTone(0xF7D774)
    private static let back = HomeTone(0xF4B9A7, dim: 0.55)
    private static let tub = Path { p in
        p.move(to: CGPoint(x: 7, y: 15))
        p.addLine(to: CGPoint(x: 23, y: 15))
        p.addLine(to: CGPoint(x: 20.5, y: 27))
        p.addLine(to: CGPoint(x: 9.5, y: 27))
        p.closeSubpath()
    }

    func draw(_ context: inout GraphicsContext, time: Double, strength: Double, isDark: Bool) {
        context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 30, height: 30)), with: Self.back(isDark))
        switch self {
        case .pan:
            // The lid rattles as it simmers.
            let rattle = CGFloat(sin(time * 19) * max(0, sin(time * 2.6))) * 1.4 * CGFloat(strength)
            context.fill(Path(roundedRect: CGRect(x: 6, y: 17, width: 18, height: 9), cornerRadius: 3), with: Self.pot(isDark))
            context.fill(Path(roundedRect: CGRect(x: 2, y: 18, width: 26, height: 2.4), cornerRadius: 1.2), with: Self.pot(isDark))
            context.fill(Path(roundedRect: CGRect(x: 7, y: 13.5 - abs(rattle), width: 16, height: 3), cornerRadius: 1.5), with: Self.ink(isDark))
            context.homeDot(15, 12.5 - abs(rattle), 1.6, Self.ink(isDark))
            for index in 0..<2 {
                let turn = time / 1.4 + Double(index) * 0.5
                let age = turn - turn.rounded(.down)
                var wisp = context
                // At rest one still wisp says "warm".
                wisp.opacity = strength > 0 ? sin(age * .pi) * strength : (index == 0 ? 0.8 : 0)
                let x = 12 + CGFloat(index) * 6
                let y = 10 - CGFloat(strength > 0 ? age : 0.3) * 7
                var path = Path()
                path.move(to: CGPoint(x: x, y: y + 3))
                path.addQuadCurve(to: CGPoint(x: x, y: y - 3), control: CGPoint(x: x + 3.5, y: y))
                wisp.stroke(path, with: Self.paper(isDark), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        case .popcorn:
            for index in 0..<4 {
                context.homeDot(9 + CGFloat(index) * 4, index.isMultiple(of: 2) ? 14 : 12.5, 3.2, Self.kernel(isDark))
            }
            for index in 0..<3 {
                let turn = time / (0.9 + Double(index) * 0.23) + Double(index) * 0.41
                let age = strength > 0 ? turn - turn.rounded(.down) : 0
                context.homeDot(
                    10 + CGFloat(index) * 5,
                    12 - CGFloat(sin(age * .pi) * strength) * 9,
                    2.4,
                    Self.kernel(isDark)
                )
            }
            context.fill(Self.tub, with: Self.red(isDark))
            context.fill(Path(CGRect(x: 13, y: 16, width: 4, height: 10)), with: Self.paper(isDark))
        case let .leaf(text, isLive):
            var leaf = context
            leaf.translateBy(x: 15, y: 6)
            leaf.rotate(by: .radians(sin(time * 7) * 0.16 * strength))
            let sheet = CGRect(x: -10, y: 0, width: 20, height: 20)
            leaf.fill(Path(roundedRect: sheet, cornerRadius: 4), with: Self.paper(false))
            leaf.fill(
                Path(roundedRect: CGRect(x: -10, y: 0, width: 20, height: 7), cornerSize: CGSize(width: 3, height: 3)),
                with: Self.red(isDark)
            )
            if isLive {
                let beat = 3.6 + CGFloat(sin(time * 5) * strength) * 1.2
                leaf.homeDot(0, 13.5, beat, Self.red(isDark))
            } else {
                leaf.draw(
                    Text(verbatim: text)
                        .font(.system(size: text.count > 2 ? 8 : 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(.sRGB, red: 0.165, green: 0.09, blue: 0.188)),
                    at: CGPoint(x: 0, y: 13.5)
                )
            }
        }
    }
}
