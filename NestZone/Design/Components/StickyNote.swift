import SwiftUI

/// The colours a note can be written on.
///
/// Stored and read as a **name**, because that is what every note already in the
/// database holds (`"yellow"`, `"purple"`, …). `parse` also accepts a hex string
/// so nothing breaks if a value written by another client turns up.
///
/// The swatches are paper tones rather than system colours: the text on a
/// sticky note is near-black, and `.red`/`.purple` at full saturation make that
/// unreadable. They are not *pastels* though — see `Palette.paperYellow` and
/// the rest, which were washed out and are now a step up in saturation.
public enum StickyColor: String, CaseIterable, Sendable, Identifiable {
    case yellow, orange, pink, red, green, blue, purple

    public var id: String { rawValue }

    /// The same seven as cut paper, for a place's ground: paler, so a board of
    /// them reads as paper and not as warning labels.
    public var softPaper: Color {
        switch self {
        case .yellow: Palette.softYellow
        case .orange: Palette.softOrange
        case .pink: Palette.softPink
        case .red: Palette.softRed
        case .green: Palette.softGreen
        case .blue: Palette.softBlue
        case .purple: Palette.softPurple
        }
    }

    public var paper: Color {
        switch self {
        case .yellow: Palette.paperYellow
        case .orange: Palette.paperOrange
        case .pink: Palette.paperPink
        case .red: Palette.paperRed
        case .green: Palette.paperGreen
        case .blue: Palette.paperBlue
        case .purple: Palette.paperPurple
        }
    }

    /// The value written to the server.
    public var storedValue: String { rawValue }

    /// Friendly name, the way the old composer labelled them — "Sunny Yellow"
    /// reads better in a picker than "yellow".
    public var displayName: LocalizedStringResource {
        switch self {
        case .yellow: L10n.notesColorYellow
        case .orange: L10n.notesColorOrange
        case .pink: L10n.notesColorPink
        case .red: L10n.notesColorRed
        case .green: L10n.notesColorGreen
        case .blue: L10n.notesColorBlue
        case .purple: L10n.notesColorPurple
        }
    }

    /// Accepts a legacy colour name, one of ours, or a hex string.
    public static func parse(_ raw: String?) -> StickyColor {
        guard let raw, !raw.isEmpty else { return .yellow }
        let trimmed = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let named = StickyColor(rawValue: trimmed) { return named }
        // Hex from an intermediate build; map to the nearest swatch by name so
        // the note keeps a sensible colour instead of falling back to yellow.
        switch trimmed.replacingOccurrences(of: "#", with: "") {
        case "f59e0b": return .orange
        case "f43f5e": return .red
        case "8b5cf6": return .purple
        case "14b8a6": return .green
        case "3b82f6": return .blue
        case "64748b": return .blue
        default: return .yellow
        }
    }
}

extension Palette {
    // Paper tones.
    //
    // A board of notes is the most colourful thing in the app and these were
    // the palest — barely-tinted white, which read as faded rather than as
    // paper. They are a step up in saturation now, and the ceiling on that
    // step is the near-black text `StickyNote` writes on them
    // (`.black.opacity(0.85)`), which has to stay comfortably readable.
    //
    // Measured contrast of that text against each sheet, against WCAG's 4.5:1
    // for body text and 7:1 for the stricter grade:
    //
    // | sheet  |  was  |  now  |
    // |--------|------:|------:|
    // | yellow | 12.64 |  9.98 |
    // | orange |  9.91 |  7.72 |
    // | pink   | 11.66 |  6.75 |
    // | red    |  8.96 |  6.51 |
    // | green  | 12.99 |  9.71 |
    // | blue   | 11.39 |  6.97 |
    // | purple | 11.64 |  6.56 |
    //
    // So there is room to go further on yellow, orange and green and very
    // little on red and purple — the next step down on those lands under 4.5
    // and the text stops being legible on a note somebody wrote in a hurry.
    public static let paperYellow = Color(hex: "FBBF24")
    public static let paperOrange = Color(hex: "FB923C")
    public static let paperPink = Color(hex: "F472B6")
    public static let paperRed = Color(hex: "F87171")
    public static let paperGreen = Color(hex: "4ADE80")
    public static let paperBlue = Color(hex: "60A5FA")
    public static let paperPurple = Color(hex: "A78BFA")

    public static let softYellow = Color(hex: "FFE08A")
    public static let softOrange = Color(hex: "FFCB9A")
    public static let softPink = Color(hex: "F6CFDB")
    public static let softRed = Color(hex: "F9BFAE")
    public static let softGreen = Color(hex: "C9EBD3")
    public static let softBlue = Color(hex: "BFDDFB")
    public static let softPurple = Color(hex: "DDD0F5")

    // Ink on the paper. The footer's second line used to be black at 45%,
    // which is 2.7:1 on every swatch, and the author at 65% was 4.4:1 on red
    // and purple. Black at 75% is 5.4:1 or better on all seven and 85% is 6.5:1
    // or better; the paper is the same in light and dark, so these do not adapt.
    public static let paperInk = Color.black.opacity(0.9)
    public static let paperInkSecondary = Color.black.opacity(0.85)
    public static let paperInkTertiary = Color.black.opacity(0.75)
}

/// A note, drawn as a square of paper pinned to the board.
///
/// This is the one surface in the app that is deliberately **not** glass and
/// **does** carry a drop shadow: it is pretending to be a physical object, and
/// paper lying on a board casts a shadow. Everything else stays on the glass
/// rules in `Glass.swift`.
///
/// Tapping re-pins it — the tilt flips to the other side and picks a new angle,
/// with a press-down and a light haptic. It does nothing useful, and that is
/// the point.
///
/// A note that is new to the board lands: it arrives a size too big and dead
/// level, as if just lifted off the pad, and slaps down into its tilt. Only
/// the first time it is drawn — the caller says which notes are new, because
/// only the board knows what was already on it, and a note scrolling back into
/// view is not arriving.
public struct StickyNote<Footer: View>: View {
    private let text: String
    private let color: StickyColor
    /// Seeds the resting angle so a note keeps the same tilt across redraws and
    /// scrolls. `String.hashValue` is seeded per process, so it would reshuffle
    /// the whole board on every launch.
    private let seed: String
    private let footer: Footer

    @State private var tilt: Double
    @State private var isPressed = false
    @State private var flipCount = 0
    /// 1 while a new note is still in the air, 0 once it is down. Fixed at
    /// creation like the tilt, so the first frame is already the lifted one.
    @State private var landing: Double

    /// 1 until the note has settled into its angle after first appearing.
    @State private var unsettled = 1.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @LivePlace private var place

    /// - Parameter isNew: lands with a slap on its first appearance. The haptic
    ///   that goes with it is the caller's to fire, because only the caller
    ///   knows whether this person is the one who put the note there.
    public init(
        text: String,
        color: StickyColor,
        seed: String,
        isNew: Bool = false,
        @ViewBuilder footer: () -> Footer
    ) {
        self.text = text
        self.color = color
        self.seed = seed
        self.footer = footer()
        // Set here rather than in `onAppear`, so the note is already tilted on
        // its first frame instead of snapping into place after it lands.
        _tilt = State(initialValue: Self.restingAngle(for: seed))
        _landing = State(initialValue: isNew ? 1 : 0)
    }

    /// How far off the board the note is drawn. Always 0 under Reduce Motion:
    /// a note there simply appears, already pinned, with no lift and no swing.
    private var airborne: Double { reduceMotion ? 0 : landing }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(Palette.paperInk)
                .multilineTextAlignment(.leading)
                .lineLimit(5)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)

            footer
        }
        .padding(14)
        .frame(height: 158)
        .frame(maxWidth: .infinity)
        .background(paper)
        // 2pt, not 20: paper corners are cut, not rounded. In a place the
        // sheets are cut softer, like everything else there.
        .clipShape(.rect(cornerRadius: place == nil ? 2 : 14))
        // In the air it hangs level and a size up; coming down it swings into
        // its angle and the spring carries both a little past rest — the slap.
        .rotationEffect(.degrees(tilt * (1 - airborne) * (place == nil || reduceMotion ? 1 : 1 + 1.6 * unsettled)))
        // A press lifts the sheet off the board in a place, and presses it in
        // on the plain one.
        .scaleEffect(CGFloat((isPressed ? (place == nil ? 0.95 : 1.06) : 1) * (1 + 0.15 * airborne)))
        .shadow(color: .black.opacity(0.18), radius: isPressed && place != nil ? 10 : 4, x: 1, y: isPressed && place != nil ? 9 : 3)
        .contentShape(.rect)
        .onTapGesture { repin() }
        .onAppear(perform: land)
        .sensoryFeedback(.impact(weight: .light), trigger: flipCount)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// One-shot: `landing` only ever goes from 1 to 0, so a note that is
    /// already down is untouched by every later appearance.
    private func land() {
        if unsettled > 0 {
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.45)) { unsettled = 0 }
        }
        guard landing > 0 else { return }
        if reduceMotion {
            landing = 0
        } else {
            withAnimation(Motion.pop) { landing = 0 }
        }
    }

    /// Colour, plus a soft sheen so it reads as a sheet rather than a swatch.
    private var paper: some View {
        ZStack {
            if place == nil {
                Rectangle().fill(color.paper)
                Rectangle().fill(Self.sheen)
            } else {
                Rectangle().fill(color.softPaper)
            }
        }
    }

    private static var sheen: LinearGradient { PaperSheen.gradient }

    private func repin() {
        guard !reduceMotion else {
            flipCount += 1
            return
        }
        // Flip to the other side of vertical and pick a fresh angle, so a
        // repeated tap keeps giving a visibly different result.
        let direction: Double = tilt >= 0 ? -1 : 1
        let angle = direction * Double.random(in: 1...5)

        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            isPressed = true
            tilt = angle
        }
        flipCount += 1

        withAnimation(.spring(response: 0.3, dampingFraction: 0.8).delay(0.12)) {
            isPressed = false
        }
    }

    /// Stable per-note angle in roughly -3…3 degrees.
    private static func restingAngle(for seed: String) -> Double {
        var hash: UInt64 = 5381
        for byte in seed.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return Double(hash % 61) / 10 - 3      // 0.0…6.0 → -3.0…3.0
    }
}

private enum PaperSheen {
    static let gradient = LinearGradient(
        colors: [.white.opacity(0.35), .clear, .black.opacity(0.06)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension StickyNote where Footer == EmptyView {
    public init(text: String, color: StickyColor, seed: String) {
        self.init(text: text, color: color, seed: seed) { EmptyView() }
    }
}

// MARK: - Small paper reactions

/// A pin with a round head, pushed home: it drops in, sinks and settles each
/// time `punches` goes up.
public struct PaperPin: View {
    private let punches: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(punches: Int) { self.punches = punches }

    private struct Drop {
        var rise: CGFloat = 0
        var scale: CGFloat = 1
    }

    public var body: some View {
        Circle()
            .fill(Palette.pinRed)
            .overlay(alignment: .topLeading) {
                Circle().fill(.white.opacity(0.55)).frame(width: 4.5, height: 4.5).padding(3)
            }
            .frame(width: 15, height: 15)
            .shadow(color: .black.opacity(0.25), radius: 1.5, x: 1, y: 2)
            .keyframeAnimator(initialValue: Drop(), trigger: reduceMotion ? 0 : punches) { pin, drop in
                pin.scaleEffect(drop.scale).offset(y: drop.rise)
            } keyframes: { _ in
                KeyframeTrack(\.rise) {
                    MoveKeyframe(-26)
                    CubicKeyframe(2, duration: 0.18)
                    SpringKeyframe(0, duration: 0.25)
                }
                KeyframeTrack(\.scale) {
                    MoveKeyframe(1.9)
                    CubicKeyframe(0.8, duration: 0.18)
                    SpringKeyframe(1, duration: 0.25)
                }
            }
    }
}

/// A checkbox whose tick draws itself.
public struct PaperCheck: View {
    private let isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isOn: Bool) { self.isOn = isOn }

    private struct Tick: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.52))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.73, y: rect.minY + rect.height * 0.36))
            return path
        }
    }

    public var body: some View {
        ZStack {
            Circle().strokeBorder(isOn ? Palette.success : Palette.textSecondary, lineWidth: 2)
            Circle()
                .fill(Palette.success)
                .scaleEffect(isOn ? 1 : 0.2)
                .opacity(isOn ? 1 : 0)
                .animation(reduceMotion ? nil : Motion.pop, value: isOn)
            Tick()
                .trim(from: 0, to: isOn ? 1 : 0)
                .stroke(Palette.tickInk, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28).delay(isOn ? 0.1 : 0), value: isOn)
        }
        .frame(width: 25, height: 25)
    }
}

/// Scraps of paper that fly out once each time `trigger` goes up. Nothing is
/// drawn, and nothing runs, the rest of the time.
public struct PaperPop: View {
    private let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(trigger: Int) { self.trigger = trigger }

    private static let tones = [Palette.scrapCoral, Palette.softYellow, Palette.scrapSky, Palette.scrapSage]

    public var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : trigger) { content, t in
                content.overlay {
                    if t < 1 {
                        ZStack {
                            ForEach(0..<9, id: \.self) { index in
                                let angle = Double(index) * 0.7 + 0.3
                                let reach = (index.isMultiple(of: 2) ? 34.0 : 22.0) * (1 - (1 - t) * (1 - t))
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(Self.tones[index % Self.tones.count])
                                    .frame(width: index.isMultiple(of: 3) ? 7 : 5, height: 5)
                                    .rotationEffect(.degrees(angle * 80 + t * 260))
                                    .offset(x: cos(angle) * reach, y: sin(angle) * reach + 18 * t * t)
                                    .opacity(1 - t * t)
                            }
                        }
                        .fixedSize()
                    }
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(1, duration: 0.6)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension Palette {
    public static let pinRed = Color(hex: "C93F29")
    /// The tick on a filled box, against `success` in both appearances.
    public static let tickInk = Color(hex: "FFFFFF")
    public static let scrapCoral = Color(hex: "E9836B")
    public static let scrapSky = Color(hex: "7FA8E8")
    public static let scrapSage = Color(hex: "5FB48A")
}

extension View {
    /// The row surface for a list that is sheets in a place: the rows of one
    /// group share one sheet of `tone`. With no `position`, the usual glass row.
    public func sheetRow(_ position: PaperRowPosition?, tone: PaperTone = .plain) -> some View {
        modifier(SheetRow(position: position, tone: tone))
    }
}

private struct SheetRow: ViewModifier {
    let position: PaperRowPosition?
    let tone: PaperTone
    @Environment(\.glassListStyle) private var style

    @ViewBuilder
    func body(content: Content) -> some View {
        if let position {
            content
                .padding(.horizontal, style.rowPaddingH)
                .padding(.vertical, style.rowPaddingV + 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .paperRow(position, tone: tone, cornerRadius: Metrics.cardRadius)
        } else {
            content.glassRow()
        }
    }
}
