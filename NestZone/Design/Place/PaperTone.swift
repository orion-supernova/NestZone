import SwiftUI

/// The colour of a sheet of paper lying on a place's ground.
///
/// A page of white cards reads as a form. Groups take turns through the tones,
/// so late, today and later are told apart before a word is read. Colour never
/// says anything alone: every group has its heading.
///
/// `.paperTone(_:)` goes on the content, *outside* `glassCard`, and does
/// nothing in the plain look, where cards stay glass.
public enum PaperTone: Int, CaseIterable, Sendable {
    case plain, sun, rose, sky, mint

    public var fill: Color {
        switch self {
        case .plain: PlacePalette.paper
        case .sun: Self.sunFill
        case .rose: Self.roseFill
        case .sky: Self.skyFill
        case .mint: Self.mintFill
        }
    }

    /// The tone for the nth group on a screen: white first, then in turn.
    public static func turn(_ index: Int) -> PaperTone {
        [.plain, .sun, .rose, .sky][((index % 4) + 4) % 4]
    }

    private static let sunFill = Palette.adaptive("FFDC8A", "3D3014", "FFE7AD", "2A2009")
    private static let roseFill = Palette.adaptive("F9C3B2", "40241C", "FFD9CD", "2C1610")
    private static let skyFill = Palette.adaptive("BFD4F7", "1F2B47", "D9E6FF", "121B30")
    private static let mintFill = Palette.adaptive("CFE8DA", "1B342A", "E0F4E9", "10211A")
    /// A second line on a coloured sheet: the usual grey is too thin there.
    static let secondaryInk = Palette.adaptive("503F57", "D8CCD6", "33253A", "F2EAF0")
}

extension EnvironmentValues {
    @Entry public var paperTone: PaperTone = .plain
}

private struct PaperToned: ViewModifier {
    let tone: PaperTone
    @LivePlace private var place

    func body(content: Content) -> some View {
        content.environment(\.paperTone, place == nil ? .plain : tone)
    }
}

/// Where a row lies in its group, for a `List`, whose rows cannot share a card.
public enum PaperRowPosition: Sendable {
    case only, first, middle, last

    public init(index: Int, count: Int) {
        self = count <= 1 ? .only : index == 0 ? .first : index == count - 1 ? .last : .middle
    }
}

/// One row of a sheet that several rows share: rounded only at the sheet's own
/// ends, a hairline between, no gap. In the plain look each row stays the glass
/// card it was.
private struct PaperRow: ViewModifier {
    let position: PaperRowPosition
    let tone: PaperTone
    let cornerRadius: CGFloat
    @LivePlace private var place
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        if place == nil {
            content.glassCard(cornerRadius: cornerRadius)
        } else {
            content
                .environment(\.paperTone, tone)
                .background { shape.fill(tone.fill) }
                .overlay(alignment: .top) {
                    if position == .middle || position == .last {
                        Rectangle().fill(Color.primary.opacity(contrast == .increased ? 0.35 : 0.12)).frame(height: 1)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(shape)
        }
    }

    private var shape: UnevenRoundedRectangle {
        let top = position == .only || position == .first ? cornerRadius : 0
        let bottom = position == .only || position == .last ? cornerRadius : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top,
            style: .continuous
        )
    }
}

extension View {
    /// Colours the paper cards inside it.
    public func paperTone(_ tone: PaperTone) -> some View { modifier(PaperToned(tone: tone)) }

    /// Instead of `glassCard`, for rows that make up one sheet. The rows'
    /// own vertical spacing must be zero inside a sheet.
    public func paperRow(
        _ position: PaperRowPosition, tone: PaperTone = .plain, cornerRadius: CGFloat = Metrics.cardRadius
    ) -> some View {
        modifier(PaperRow(position: position, tone: tone, cornerRadius: cornerRadius))
    }
}
