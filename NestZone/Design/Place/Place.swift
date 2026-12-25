import SwiftUI

/// Where in the house a screen is, as far as its colour and scenery go.
///
/// The theme colours what a person touches (buttons, pills, links); the place
/// colours where they are: the field behind the bar and the segment names, the
/// ground under the list. The two never share a surface, because no theme's
/// accent reads on every field.
///
/// A tab's root sets it (`SegmentedRoot`); `Backdrop`, `glassCard` and the
/// switches read it, so a screen gets its place without being edited. `nil` is
/// the plain look: the theme's wash and glass cards.
public enum HousePlace: String, CaseIterable, Sendable, Hashable {
    case today, tasks, shopping, calendar, meals, movies, money, problems, notes, messages

    /// Behind the status bar, the bar and the segment names.
    public var field: Color {
        switch world {
        case .sky, .evening: PlacePalette.greenField
        case .garden: PlacePalette.blueField
        case .kitchen: PlacePalette.redField
        case .honey: PlacePalette.honeyField
        case .plum: PlacePalette.plumField
        }
    }

    /// Words and glyphs on the field.
    public var onField: Color {
        world == .honey ? PlacePalette.onHoney : PlacePalette.onField
    }

    /// A segment that is not the one chosen. Large bold type only.
    public var onFieldDim: Color {
        world == .honey ? PlacePalette.onHoneyDim : PlacePalette.onFieldDim
    }

    /// The page under the list.
    public var ground: Color {
        switch world {
        case .sky, .evening: PlacePalette.blushGround
        case .garden: PlacePalette.blueGround
        case .kitchen: PlacePalette.creamGround
        case .honey: PlacePalette.honeyGround
        case .plum: PlacePalette.plumGround
        }
    }

    /// What the bar's own items are drawn for: light on every field but honey,
    /// which is a light field in light and a dark one in dark.
    public func barScheme(_ scheme: ColorScheme) -> ColorScheme {
        world == .honey ? scheme : .dark
    }

    private enum World { case sky, garden, kitchen, evening, honey, plum }

    private var world: World {
        switch self {
        case .today: .sky
        case .tasks, .problems, .notes: .garden
        case .shopping, .meals: .kitchen
        case .calendar: .evening
        case .money: .honey
        case .movies, .messages: .plum
        }
    }
}

extension HubModule {
    var place: HousePlace {
        switch self {
        case .tasks: .tasks
        case .shopping: .shopping
        case .notes: .notes
        case .calendar: .calendar
        case .recipes: .meals
        case .movies: .movies
        case .finance: .money
        case .maintenance: .problems
        }
    }
}

/// The places' colours. Contrast on each field and ground is in
/// Docs/Immersive/experience.md, section 4.
public enum PlacePalette {
    static let greenField = Palette.adaptive("1C5747", "123A30", "154437", "0C2A22")
    static let blueField = Palette.adaptive("2B4A9E", "1D3270", "213A7E", "152657")
    static let redField = Palette.adaptive("C2391F", "7A2A1E", "9C2C17", "5E1F15")
    static let honeyField = Palette.adaptive("F2B632", "6E4A0C", "F7C75A", "533707")
    static let plumField = Palette.adaptive("6B2852", "451A36", "541E40", "341228")

    static let onField = Color.white
    static let onFieldDim = Color.white.opacity(0.82)
    static let onHoney = Palette.adaptive("2A1730", "FFFFFF", "1A0D1F", "FFFFFF")
    static let onHoneyDim = Palette.adaptive("2A1730CC", "FFFFFFD1", "1A0D1FE6", "FFFFFFE6")

    static let blushGround = Palette.adaptive("FBE9E3", "171113", "FFF3EF", "0D090A")
    static let blueGround = Palette.adaptive("E4EBFA", "10131D", "F1F5FF", "080A10")
    static let creamGround = Palette.adaptive("FFEFD2", "1A130E", "FFF7E8", "0E0A07")
    static let honeyGround = Palette.adaptive("FFF0CC", "19140B", "FFF8E6", "0E0B06")
    static let plumGround = Palette.adaptive("F8E3EC", "181017", "FFF1F6", "0D080C")

    /// A card on a place's ground: paper, not glass. Glass over a flat ground
    /// has nothing to bend and only turns grey.
    static let paper = Palette.adaptive("FFFFFF", "262024", "FFFFFF", "1C171A")
    /// Forks and knives on a cloth of any colour.
    static let cutlery = Palette.adaptive("FFF3D6", "D9C7A6", "FFFFFF", "F0E2C4")
    /// The track of a switch on a ground.
    static let track = Palette.adaptive("2A17301A", "FFFFFF1F", "2A173026", "FFFFFF33")
}

extension EnvironmentValues {
    /// The place a screen is in, or `nil` for the plain look. Read it through
    /// `LivePlace`: a sheet opened from a place is neutral.
    @Entry public var place: HousePlace?
    /// Whether the tab, the stack and what covers them leave this tab's root in
    /// front of a person. Scenery and Nestie stop when it is false.
    @Entry public var rootOnStage: Bool = true
}

/// The place, for a screen at a tab's root. `nil` in anything presented.
@propertyWrapper
public struct LivePlace: DynamicProperty {
    @Environment(\.place) private var inherited
    @Environment(\.isPresented) private var isPresented

    public init() {}

    public var wrappedValue: HousePlace? { isPresented ? nil : inherited }
}

/// The app's display voice: segment names, section headings, Nestie's name and
/// ceremonies. Never numbers or money (it has no lira sign). One weight only,
/// so with Bold Text on it gives way to the system serif in bold.
public struct DisplayFont: ViewModifier {
    let style: Font.TextStyle
    @Environment(\.legibilityWeight) private var weight

    public func body(content: Content) -> some View {
        content.font(weight == .bold
            ? .system(style, design: .serif, weight: .bold)
            : .custom("YoungSerif-Regular", size: Self.size(style), relativeTo: style))
    }

    private static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .subheadline: 15
        case .footnote: 13
        default: 17
        }
    }
}

extension View {
    public func displayFont(_ style: Font.TextStyle) -> some View {
        modifier(DisplayFont(style: style))
    }
}

extension EnvironmentValues {
    /// What is written on a place's field, for the marks beside the segment
    /// names; `nil` anywhere else.
    @Entry public var fieldInk: Color?
    /// The field itself, for words cut out of a mark in `fieldInk`.
    @Entry public var fieldTone: Color?
}

/// The bar's add: the accent over a wash, and the field's own ink in a place,
/// where no accent reads on every colour.
private struct BarAddInk: ViewModifier {
    @LivePlace private var place

    @ViewBuilder
    func body(content: Content) -> some View {
        if let place {
            content.foregroundStyle(place.onField)
        } else {
            content
        }
    }
}

extension View {
    func barAddInk() -> some View { modifier(BarAddInk()) }
}

/// One grey block of a loading screen: paper on a place's ground, where the
/// system's grey turns to mud.
public struct SkeletonBlock: View {
    private let cornerRadius: CGFloat
    @LivePlace private var place

    public init(cornerRadius: CGFloat) { self.cornerRadius = cornerRadius }

    public var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(place == nil ? AnyShapeStyle(.quaternary) : AnyShapeStyle(PlacePalette.paper.opacity(0.75)))
    }
}
