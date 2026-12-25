import SwiftUI

// Money's paper: the scan card, the rows that share a sheet, the PAID stamp and
// the budget jars. Money never bounces and never gets confetti; what moves here
// is paper, a stamp and coins.

// MARK: - Sheets of rows

extension EnvironmentValues {
    /// Where a money row lies in its sheet, when it is in one.
    @Entry var moneyRowPosition: PaperRowPosition?
    @Entry var moneyRowTone: PaperTone = .plain
}

private struct MoneyRowSurface: ViewModifier {
    let interactive: Bool?
    @LivePlace private var place
    @Environment(\.moneyRowPosition) private var position
    @Environment(\.moneyRowTone) private var tone

    @ViewBuilder
    func body(content: Content) -> some View {
        if place != nil, let position {
            content
                .padding(.horizontal, Metrics.cardPadding)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .paperRow(position, tone: tone)
        } else {
            content.glassRow(interactive: interactive)
        }
    }
}

extension View {
    /// `glassRow`, or in a place one row of a shared sheet.
    func moneyRow(interactive: Bool? = nil) -> some View {
        modifier(MoneyRowSurface(interactive: interactive))
    }
}

/// A list of rows that in a place is one coloured sheet, and elsewhere the
/// glass list it was.
struct MoneyList<Item: Identifiable, Row: View>: View {
    private let items: [Item]
    private let tone: PaperTone
    private let row: (Item) -> Row
    @LivePlace private var place

    init(_ items: some Sequence<Item>, tone: PaperTone = .plain, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = Array(items)
        self.tone = tone
        self.row = row
    }

    var body: some View {
        GlassList(style: place == nil ? nil : GlassListStyle.default.with(rowGap: 0)) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                    .environment(\.moneyRowPosition, PaperRowPosition(index: index, count: items.count))
                    .environment(\.moneyRowTone, tone)
            }
        }
    }
}

// MARK: - The scan card

/// "Scan a receipt or bill": a paper slip and a coin that shuffle when pressed.
struct MoneyScanCard: View {
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @LivePlace private var place
    @Environment(\.theme) private var theme
    @State private var presses = 0

    var body: some View {
        Button {
            presses += 1
            action()
        } label: {
            EmptyView()
        }
        .buttonStyle(ScanCardStyle(isPlace: place != nil, isLarge: typeSize.isAccessibilitySize, presses: presses))
        .accessibilityLabel(Text(L10n.scanCardTitle))
        .accessibilityHint(Text(L10n.scanCardSub))
    }
}

private struct ScanCardStyle: ButtonStyle {
    let isPlace: Bool
    let isLarge: Bool
    let presses: Int

    func makeBody(configuration: Configuration) -> some View {
        ScanCardFace(isPressed: configuration.isPressed, isPlace: isPlace, isLarge: isLarge, presses: presses)
    }
}

private struct ScanCardFace: View {
    let isPressed: Bool
    let isPlace: Bool
    let isLarge: Bool
    let presses: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Which way the paper is thrown alternates.
        let flip: Double = presses.isMultiple(of: 2) ? 1 : -1
        let moving = isPressed && !reduceMotion

        let words = VStack(alignment: .leading, spacing: 4) {
            Text(L10n.scanCardTitle).displayFont(.title3)
            Text(L10n.scanCardSub).font(.footnote.weight(.medium))
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)

        HStack(spacing: 12) {
            words
            if !isLarge {
                ZStack {
                    PaperSlip()
                        .fill(ScanPaper.sheet)
                        .frame(width: 54, height: 74)
                        .overlay {
                            VStack(alignment: .leading, spacing: 7) {
                                Capsule().frame(width: 32, height: 4)
                                Capsule().frame(width: 24, height: 4)
                                Capsule().frame(width: 34, height: 4)
                                Capsule().frame(width: 18, height: 4)
                            }
                            .foregroundStyle(ScanPaper.ink)
                        }
                        .rotationEffect(.degrees(moving ? 9 * flip : -6))
                        .offset(x: moving ? 4 * flip : 0, y: moving ? -6 : 0)
                    Circle()
                        .fill(ScanPaper.yellow)
                        .frame(width: 30, height: 30)
                        .overlay {
                            Image(systemName: "banknote.fill").font(.caption).foregroundStyle(ScanPaper.ink)
                        }
                        .rotationEffect(.degrees(moving ? -40 * flip : 0))
                        .offset(x: moving ? 14 - 30 * flip : 24, y: moving ? -26 : 18)
                }
                .frame(width: 80, height: 82)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .modifier(ScanCardBack(isPlace: isPlace))
        .contentShape(.rect)
        .scaleEffect(moving ? 0.97 : 1)
        .animation(isPressed ? Motion.pop : Motion.release, value: isPressed)
    }
}

private struct ScanCardBack: ViewModifier {
    let isPlace: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPlace {
            content
                .foregroundStyle(.white)
                .background(MoneyInk.green, in: .rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        } else {
            content.glassCard()
        }
    }
}

/// Money's own colours on paper.
enum MoneyInk {
    static let green = Palette.adaptive("1C5747", "1C4A3D", "0F3D31", "0F3D31")
    static let stamp = Palette.adaptive("A93220", "FF8A75", "7A2013", "FFB3A5")
    /// A month that is not the one on screen.
    static let strip = Palette.adaptive("2A17301F", "FFFFFF2E", "2A173040", "FFFFFF4D")
    static let glass = Palette.adaptive("2A173066", "FFFFFF66", "2A1730B3", "FFFFFFB3")
}

// MARK: - PAID

/// A stamp that thumps down, throws a little ink, and lifts again.
struct BillPaidStamp: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var down = false

    private static let specks: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (-52, -14, 5), (-44, 16, 3), (48, -18, 4), (54, 10, 6), (10, 24, 3), (-14, -24, 3),
    ]

    var body: some View {
        ZStack {
            ForEach(Self.specks.indices, id: \.self) { index in
                let speck = Self.specks[index]
                Circle()
                    .fill(MoneyInk.stamp)
                    .frame(width: speck.size, height: speck.size)
                    .offset(x: down ? speck.x : speck.x * 0.4, y: down ? speck.y : speck.y * 0.4)
                    .opacity(down && !reduceMotion ? 0.8 : 0)
            }
            Text(L10n.moneyPaidStamp)
                .font(.system(.title3, design: .rounded, weight: .black))
                .tracking(2)
                .foregroundStyle(MoneyInk.stamp)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(PlacePalette.paper.opacity(0.88), in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(MoneyInk.stamp, lineWidth: 3) }
                .rotationEffect(.degrees(-11))
                .scaleEffect(down || reduceMotion ? 1 : 2.2)
                .opacity(down ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? Motion.fade : .easeIn(duration: 0.18)) { down = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Jars

private struct JarGlass: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let neck = w * 0.14, shoulder = h * 0.2, round = w * 0.2
        var p = Path()
        p.move(to: CGPoint(x: neck, y: 0))
        p.addLine(to: CGPoint(x: w - neck, y: 0))
        p.addLine(to: CGPoint(x: w - neck, y: shoulder * 0.45))
        p.addQuadCurve(to: CGPoint(x: w, y: shoulder), control: CGPoint(x: w, y: shoulder * 0.45))
        p.addLine(to: CGPoint(x: w, y: h - round))
        p.addQuadCurve(to: CGPoint(x: w - round, y: h), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: round, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - round), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: shoulder))
        p.addQuadCurve(to: CGPoint(x: neck, y: shoulder * 0.45), control: CGPoint(x: 0, y: shoulder * 0.45))
        p.closeSubpath()
        return p
    }
}

/// A budget as a jar: what has been spent fills it. Over the ceiling the fill
/// is red and the lid sits crooked. A tap lifts the lid.
struct MoneyJar: View {
    let progress: BudgetProgress
    let height: CGFloat
    /// Bumped by the card's tap.
    let taps: Int

    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width = height * 0.74
        let filled = min(max(progress.progress, 0), 1)
        let level = height * (grown ? filled : 0)

        ZStack(alignment: .bottom) {
            JarGlass().fill(Color.primary.opacity(0.05))
            Rectangle()
                .fill(progress.isOver ? Palette.danger : progress.category.tint)
                .frame(height: level)
                .overlay(alignment: .top) {
                    // The coins on top of the pile.
                    HStack(spacing: -4) {
                        ForEach(0..<4, id: \.self) { index in
                            Ellipse()
                                .fill(ScanPaper.yellow)
                                .frame(width: width * 0.3, height: 7)
                                .offset(y: index.isMultiple(of: 2) ? -1 : 2)
                        }
                    }
                    .offset(y: -3)
                    .opacity(filled > 0.02 ? 1 : 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .clipShape(JarGlass())
            JarGlass().stroke(MoneyInk.glass, lineWidth: 2.5)
            Text(progress.progress, format: .percent.precision(.fractionLength(0)))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(PlacePalette.paper.opacity(0.9), in: .capsule)
                .padding(.bottom, height * 0.3)
        }
        .frame(width: width, height: height)
        .overlay(alignment: .top) { lid(width: width) }
        .padding(.top, 9)
        .drawIn($grown, animation: Motion.dataDraw.delay(0.1))
        .animation(Motion.dataDraw, value: progress)
    }

    private func lid(width: CGFloat) -> some View {
        Capsule()
            .fill(MoneyInk.green)
            .frame(width: width * 0.82, height: 10)
            .rotationEffect(.degrees(progress.isOver ? -9 : 0))
            .offset(y: -9)
            .phaseAnimator([0, 1, 2], trigger: taps) { lid, phase in
                lid
                    .offset(y: reduceMotion || phase != 1 ? 0 : -9)
                    .rotationEffect(.degrees(reduceMotion || phase != 1 ? 0 : 12))
            } animation: { phase in
                phase == 1 ? Motion.pop : Motion.release
            }
    }
}
