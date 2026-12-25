import ComposableArchitecture
import SwiftUI

// The gates a view can wear. Each asks the shared `.pro` standing and, when a
// house has no Plus, asks the paywall through `PaywallBroker`: a screen asks,
// it does not navigate.

extension View {
    /// A control that needs Plus. For a house with it, nothing is drawn. For a
    /// house without, a small lock sits on the control and a tap opens the
    /// paywall for `feature` instead of doing the thing. Quiet: never a grey,
    /// dead control.
    func proLocked(_ feature: ProFeature, placement: PlusBadgePlacement = .corner) -> some View {
        modifier(ProLockedModifier(feature: feature, placement: placement))
    }

    /// `proLocked` for a control that is only sometimes Plus.
    @ViewBuilder
    func proLocked(if feature: ProFeature?, placement: PlusBadgePlacement = .corner) -> some View {
        if let feature { proLocked(feature, placement: placement) } else { self }
    }

    /// A Plus control that is open to everyone in some states (taking a film
    /// off a custom list is free). A free house sees the lock only while
    /// `gated`; a Plus house sees nothing on the control itself.
    @ViewBuilder
    func proLocked(if feature: ProFeature?, gated: Bool, placement: PlusBadgePlacement = .corner) -> some View {
        if let feature { modifier(ProLockedModifier(feature: feature, gated: gated, placement: placement)) } else { self }
    }

    /// The Plus lock in a control's top corner, while the house has no Plus.
    /// With Plus there is nothing to draw: an icon-only control stays clean,
    /// and the lock fades away when the house upgrades. For a control that
    /// gates itself (its reducer asks for the paywall); `proLocked` wears this
    /// for the rest. `shown: false` draws nothing, for a list of controls only
    /// some of which are Plus.
    func plusBadge(isLocked: Bool, shown: Bool = true, placement: PlusBadgePlacement = .corner) -> some View {
        modifier(PlusBadgeModifier(isLocked: isLocked, shown: shown, placement: placement))
    }

    /// A module that is Plus as a whole. A free house with nothing in it sees
    /// the locked screen; one with data sees it read-only under a banner.
    /// Loaded-ness is the screen's to say, so nothing flashes shut mid-load.
    func proModule(_ feature: ProFeature, hasData: Bool, isLoaded: Bool) -> some View {
        modifier(ProModuleModifier(feature: feature, hasData: hasData, isLoaded: isLoaded))
    }
}

/// Where the Plus mark sits on its control.
enum PlusBadgePlacement {
    /// Hanging off the top corner: for a control that draws freely around it.
    case corner
    /// Inside the control's own bounds, smaller: for a toolbar button, whose
    /// glass capsule clips anything drawn past its edge.
    case inset
    /// Nothing: the row draws its own mark beside its title (`PlusTitle`),
    /// lock while locked and tag once unlocked, in one place.
    case inline
}

/// What Plus looks like, in one place. Every lock, tag, brand tile, the
/// Settings card, the paywall and the locked screens read these, so changing
/// the tag's wash or the tile's glyph is an edit here and nowhere else.
///
/// Plus is a word, not a symbol: "PLUS" in a small tag where a label is, the
/// house mark where the brand is, and nothing at all on an icon-only control
/// of a house that has it. The lock is the only glyph, and only while locked.
/// (Sparkles were Plus's symbol once; they read as magic and clashed with the
/// Sparkles currency, which keeps `sparkle`.)
enum PlusStyle {
    /// A Plus thing a house without Plus cannot use yet.
    static let lockedSymbol = "lock.fill"
    /// The way in: "see the plans", "get Plus".
    static let unlockSymbol = "lock.open.fill"
    /// The app's mark in the brand tile.
    static let brandSymbol = "house.fill"

    /// The colour of Plus: today the theme's accent, so it suits every theme.
    static func tint(_ theme: AppTheme) -> Color { theme.accent }
    /// What is drawn on a fill of `tint`.
    static func onTint(_ theme: AppTheme) -> Color { theme.onAccent }
    /// A fill that carries a glyph in `onTint`: the accent as a fill.
    static func fill(_ theme: AppTheme) -> Color { theme.accentFill }

    // MARK: The superscript

    /// Where the label's cap top is below its first-baseline-up, per text
    /// style: about 0.71 of the point size at the default Dynamic Type size.
    static func capHeight(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 24
        case .title: 20
        case .title2: 15.5
        case .title3: 14
        case .headline, .body: 12
        case .callout: 11.5
        case .subheadline: 10.5
        case .footnote: 9.5
        case .caption: 8.5
        default: 8
        }
    }
    /// The superscript's sizes at the default type size: smaller than any
    /// caption, since it rides on a label rather than being one.
    static let superscriptLock: CGFloat = 9
    static let superscriptTag: CGFloat = 8.5
    static let superscriptPadding = EdgeInsets(top: 1, leading: 4.5, bottom: 1, trailing: 4.5)
    static let superscriptGap: CGFloat = 4

    // MARK: The tag

    /// The tag's word. Plain "PLUS" in both languages, from the catalog.
    static let tagFont = Font.caption2.weight(.heavy)
    static let tagTracking: CGFloat = 0.6
    /// Horizontal and vertical padding that make a `caption2` tag about 16 pt.
    static let tagPadding = EdgeInsets(top: 1.5, leading: 6, bottom: 1.5, trailing: 6)

    // MARK: The half tag ("has Plus inside")

    /// The wash up to the middle and nothing after: a hard stop, so it reads
    /// as half full rather than as a fade.
    static func halfWash(_ theme: AppTheme) -> LinearGradient {
        switch theme {
        case .paper: halfPaper
        case .basic: halfViolet
        case .cyberpunk: halfMagenta
        case .retroWave: halfPink
        case .neonNight: halfEmerald
        case .deepOcean: halfBlue
        }
    }

    /// The full tag's fill: the half tag's wash, end to end.
    static func fullWash(_ theme: AppTheme) -> Color {
        switch theme {
        case .paper: fullPaper
        case .basic: fullViolet
        case .cyberpunk: fullMagenta
        case .retroWave: fullPink
        case .neonNight: fullEmerald
        case .deepOcean: fullBlue
        }
    }

    /// The tags' hairline: the accent, soft enough to sit under the ink.
    static func outline(_ theme: AppTheme) -> Color {
        switch theme {
        case .paper: outlinePaper
        case .basic: outlineViolet
        case .cyberpunk: outlineMagenta
        case .retroWave: outlinePink
        case .neonNight: outlineEmerald
        case .deepOcean: outlineBlue
        }
    }

    private static func half(_ wash: Color) -> LinearGradient {
        LinearGradient(
            stops: [.init(color: wash, location: 0), .init(color: wash, location: 0.5),
                    .init(color: .clear, location: 0.5), .init(color: .clear, location: 1)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private static let halfOpacity = 0.6
    private static let halfPaper = half(Palette.amber.opacity(halfOpacity))
    private static let halfViolet = half(Palette.violet.opacity(halfOpacity))
    private static let halfMagenta = half(Palette.magenta.opacity(halfOpacity))
    private static let halfPink = half(Palette.hotPink.opacity(halfOpacity))
    private static let halfEmerald = half(Palette.emeraldFill.opacity(halfOpacity))
    private static let halfBlue = half(Palette.oceanBlue.opacity(halfOpacity))
    private static let fullPaper = Palette.amber.opacity(halfOpacity)
    private static let fullViolet = Palette.violet.opacity(halfOpacity)
    private static let fullMagenta = Palette.magenta.opacity(halfOpacity)
    private static let fullPink = Palette.hotPink.opacity(halfOpacity)
    private static let fullEmerald = Palette.emeraldFill.opacity(halfOpacity)
    private static let fullBlue = Palette.oceanBlue.opacity(halfOpacity)
    private static let outlineOpacity = 0.7
    private static let outlinePaper = Palette.amber.opacity(outlineOpacity)
    private static let outlineViolet = Palette.violet.opacity(outlineOpacity)
    private static let outlineMagenta = Palette.magenta.opacity(outlineOpacity)
    private static let outlinePink = Palette.hotPink.opacity(outlineOpacity)
    private static let outlineEmerald = Palette.emeraldFill.opacity(outlineOpacity)
    private static let outlineBlue = Palette.oceanBlue.opacity(outlineOpacity)
}

/// The "PLUS" wordmark: a capsule with the word in the theme's ink on a soft
/// wash of its accent. For beside a label (a segment title, a row, a header)
/// of a house that has Plus. It carries no glyph, so it needs no explaining,
/// and it is as tall as a line of `caption2` so it never hangs off bounds.
struct PlusTag: View {
    var font: Font = PlusStyle.tagFont
    /// Tighter padding for the superscript, where the tag is a few points
    /// shorter than a line of `caption2`.
    var padding: EdgeInsets = PlusStyle.tagPadding
    @Environment(\.fieldInk) private var ink
    @Environment(\.fieldTone) private var tone
    @Environment(\.theme) private var theme

    var body: some View {
        Text(L10n.plusTag)
            .font(font)
            .tracking(PlusStyle.tagTracking)
            // On a place's field the tag is solid and the word is cut out of
            // it: a tint there could not be told from the half tag.
            .foregroundStyle(ink == nil ? AnyShapeStyle(.accentText) : AnyShapeStyle(tone ?? .black))
            .lineLimit(1)
            .fixedSize()
            .padding(padding)
            // The same outlined tag as `PlusExtrasMark`, filled end to end:
            // all of it is Plus.
            .background(ink ?? PlusStyle.fullWash(theme), in: .capsule)
            .overlay { Capsule().strokeBorder(ink ?? PlusStyle.outline(theme), lineWidth: 1) }
            .accessibilityLabel(Text(L10n.proName))
    }
}

/// The app's mark as a tile: `house.fill` in white on the accent fill, in a
/// continuous rounded square like an app icon. The AppIcon asset cannot be
/// drawn from code (the system keeps it out of the asset catalog's reach), and
/// a screenshot of it would not follow the theme; the tile does.
struct PlusBrandTile: View {
    var size: CGFloat = 28
    @Environment(\.theme) private var theme

    var body: some View {
        Image(systemName: PlusStyle.brandSymbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(PlusStyle.onTint(theme))
            .frame(width: size, height: size)
            .background(PlusStyle.fill(theme), in: .rect(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// "NestZone [PLUS]": the brand tile (optionally), the app's name and the
/// tag, for the places Plus is introduced rather than merely marked.
struct PlusLockup: View {
    /// The tile's side; nil draws the name and the tag alone.
    var tileSize: CGFloat? = 28
    var font: Font = .system(.headline, design: .rounded, weight: .bold)
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if let tileSize { PlusBrandTile(size: tileSize) }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L10n.appName).font(font)
                PlusTag()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.proFullName))
    }
}

/// The lock every Plus feature wears while the house has no Plus: a grey lock
/// on frosted glass. With Plus there is no badge at all (see `plusBadge`).
struct PlusBadge: View {
    var isInset = false

    var body: some View {
        Image(systemName: PlusStyle.lockedSymbol)
            .font(.system(size: isInset ? 7 : 8.5, weight: .bold))
            .foregroundStyle(.secondaryText)
            .frame(width: isInset ? 12 : 16, height: isInset ? 12 : 16)
            .background(.thinMaterial, in: .circle)
    }
}

private struct PlusBadgeModifier: ViewModifier {
    let isLocked: Bool
    let shown: Bool
    let placement: PlusBadgePlacement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            ZStack {
                if shown, isLocked, placement != .inline {
                    PlusBadge(isInset: placement != .corner)
                        .offset(x: placement == .corner ? 4 : 0, y: placement == .corner ? -4 : 0)
                        .transition(.opacity)
                }
            }
            // The lock fades away when the house upgrades. Reduce Motion: it
            // is simply gone.
            .animation(reduceMotion ? nil : Motion.fade, value: isLocked)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The badge's inline form, for a title or a row's trailing edge where a
/// corner badge has nothing to sit on: the grey lock while locked, and the
/// PLUS tag once the house has it. One turns into the other in place.
///
/// It is a superscript: its top sits on the cap height of the label it
/// follows, a little smaller than the label's own caption, with a small gap
/// from the word. Put it after the text in an
/// `HStack(alignment: .firstTextBaseline)` and it takes its own place, because
/// the mark moves its own first-baseline guide down to the label's cap height
/// (so the label sets the row's height and the mark never grows it, and the
/// width it takes is reserved in the row, not hung off the end). `style` is
/// the label's text style: the cap height and the mark both scale with it.
/// At an accessibility size a superscript is too small to read, so the mark
/// stays at its size and sits on the baseline like a word.
struct PlusMark: View {
    let isLocked: Bool
    @Environment(\.fieldInk) private var ink
    /// The text style of the label this follows.
    var style: Font.TextStyle = .body
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var capHeight: CGFloat
    @ScaledMetric private var lockSize: CGFloat
    @ScaledMetric private var tagSize: CGFloat

    init(isLocked: Bool, style: Font.TextStyle = .body) {
        self.isLocked = isLocked
        self.style = style
        _capHeight = ScaledMetric(wrappedValue: PlusStyle.capHeight(style), relativeTo: style)
        _lockSize = ScaledMetric(wrappedValue: PlusStyle.superscriptLock, relativeTo: style)
        _tagSize = ScaledMetric(wrappedValue: PlusStyle.superscriptTag, relativeTo: style)
    }

    var body: some View {
        // Lock and tag share one top-leading corner, so the cross-fade between
        // them happens in place.
        ZStack(alignment: .topLeading) {
            if isLocked {
                Image(systemName: PlusStyle.lockedSymbol)
                    .font(.system(size: lockSize, weight: .bold))
                    .foregroundStyle(ink.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondaryText))
                    .transition(.opacity)
            } else {
                PlusTag(font: .system(size: tagSize, weight: .heavy), padding: PlusStyle.superscriptPadding)
                    .transition(.opacity)
            }
        }
        .padding(.leading, PlusStyle.superscriptGap)
        .alignmentGuide(.firstTextBaseline) { d in
            typeSize.isAccessibilitySize ? d[.bottom] : capHeight
        }
        .animation(reduceMotion ? nil : Motion.fade, value: isLocked)
        .accessibilityHidden(true)
    }
}

/// A row's title with the Plus mark after it: the lock while the house has no
/// Plus, the PLUS tag once it has. For a Plus row wearing
/// `proLocked(placement: .inline)`, which draws no corner lock of its own.
struct PlusTitle: View {
    let title: LocalizedStringResource
    @Shared(.pro) private var pro

    init(_ title: LocalizedStringResource) { self.title = title }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(title)
            PlusMark(isLocked: !pro.isPro)
        }
    }
}

private struct ProLockedModifier: ViewModifier {
    let feature: ProFeature
    var gated = true
    var placement: PlusBadgePlacement = .corner
    @Shared(.pro) private var pro

    func body(content: Content) -> some View {
        // The badge sits above the branches, so one lock fades away when Plus
        // arrives rather than being swapped out with the control.
        Group {
            if pro.isPro || !gated {
                content
            } else {
                content
                    // The control underneath is never reached by touch, and
                    // VoiceOver's activate is taken over: the control keeps its
                    // own label and says what happens instead.
                    .allowsHitTesting(false)
                    .accessibilityHint(Text(L10n.proLockedHint))
                    .accessibilityAction(.default) { PaywallBroker.shared.request(feature) }
                    .overlay { ProLockTap(feature: feature) }
            }
        }
        .plusBadge(isLocked: !pro.isPro && gated, placement: placement)
    }
}

/// The touch that replaces a locked control's own. Not an element of its
/// own: VoiceOver meets the control, with its label.
private struct ProLockTap: View {
    let feature: ProFeature

    var body: some View {
        Color.clear
            .contentShape(.rect)
            .onTapGesture { PaywallBroker.shared.request(feature) }
            .accessibilityHidden(true)
    }
}

private struct ProModuleModifier: ViewModifier {
    let feature: ProFeature
    let hasData: Bool
    let isLoaded: Bool
    @Shared(.pro) private var pro

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if !pro.isPro, hasData { ProReadOnlyBanner(feature: feature) }
            }
            .overlay {
                if !pro.isPro, isLoaded, !hasData {
                    ProLockedScreen(feature: feature)
                        .transition(.opacity)
                }
            }
    }
}

/// "Read-only. Adding more needs Plus." with the way to the paywall.
struct ProReadOnlyBanner: View {
    let feature: ProFeature

    var body: some View {
        HStack(spacing: 10) {
            PlusMark(isLocked: true, style: .footnote)
            Text(L10n.proReadOnlyBanner)
                .font(.footnote)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button { PaywallBroker.shared.request(feature) } label: {
                Text(L10n.proReadOnlyUpgrade)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: Metrics.minTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.pressable)
        }
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.vertical, 4)
    }
}

/// A whole module a house without Plus has nothing in: a still of what it
/// looks like and the way to the plans. Fills the screen the module would.
struct ProLockedScreen: View {
    let feature: ProFeature
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: Metrics.sectionSpacing) {
                PlusLockup(tileSize: 32)
                ProPreview(feature: feature)
                VStack(spacing: 8) {
                    Text(feature.paywallTitle)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text(L10n.proLockedSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }
                PrimaryButton(L10n.proLockedUpgrade, symbol: PlusStyle.unlockSymbol) {
                    PaywallBroker.shared.request(feature)
                }
                .frame(maxWidth: 320)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, 40)
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .background(Backdrop(tint: theme.accent))
    }
}

/// The screens that are mostly free and carry a few Plus extras, and which
/// extras: what `PlusExtrasMark` stands for and the sheet it opens lists.
enum PlusArea: Identifiable {
    case calendar, meals, movies, tasks, shopping

    var id: Self { self }

    var features: Set<ProFeature> {
        switch self {
        case .calendar: [.calendarPlus]
        case .meals: [.mealPlanning, .recipeImport]
        case .movies: [.customMovieLists, .matureContent]
        case .tasks: [.archiveNow]
        case .shopping: [.shoppingCategories]
        }
    }
}

/// "Has Plus inside": the PLUS tag's sibling, for a module that is mostly
/// free and carries a few Plus extras (Tasks, Calendar, Meals, Movies). The
/// same word, size and ink as `PlusTag`, so it reads as Plus at a glance, but
/// half filled: a hairline outline in the accent, with the wash only up to
/// the middle. A full tag is all Plus; a half-full one has some Plus in it.
/// It is the same for a house with and without Plus: it locks nothing, it
/// says there is more here. It rides on the segment's name like `PlusMark`
/// (same cap-height alignment and gap), and the segment switch opens
/// `PlusExtrasSheet` when the chosen name is tapped again.
struct PlusExtrasMark: View {
    var style: Font.TextStyle = .body
    /// Riding on a name, or standing by itself (the key in `PlusDetailsView`).
    var isSuperscript = true
    @Environment(\.fieldInk) private var ink
    @Environment(\.fieldTone) private var tone
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var capHeight: CGFloat
    @ScaledMetric private var tagSize: CGFloat

    init(style: Font.TextStyle = .body, isSuperscript: Bool = true) {
        self.style = style
        self.isSuperscript = isSuperscript
        _capHeight = ScaledMetric(wrappedValue: PlusStyle.capHeight(style), relativeTo: style)
        _tagSize = ScaledMetric(wrappedValue: PlusStyle.superscriptTag, relativeTo: style)
    }

    var body: some View {
        Text(L10n.plusTag)
            .font(.system(size: tagSize, weight: .heavy))
            .tracking(PlusStyle.tagTracking)
            .foregroundStyle(ink.map(AnyShapeStyle.init) ?? AnyShapeStyle(.accentText))
            .lineLimit(1)
            .fixedSize()
            .padding(PlusStyle.superscriptPadding)
            .background {
                if ink == nil { Capsule().fill(PlusStyle.halfWash(theme)) }
            }
            // On a field: solid up to the middle, with that half of the word
            // cut out of it.
            .overlay {
                if let ink {
                    ZStack {
                        Rectangle().fill(ink)
                        Text(L10n.plusTag)
                            .font(.system(size: tagSize, weight: .heavy))
                            .tracking(PlusStyle.tagTracking)
                            .foregroundStyle(tone ?? .black)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .mask(alignment: .leading) { HalfWidth() }
                    .clipShape(.capsule)
                }
            }
            .overlay { Capsule().strokeBorder(ink ?? PlusStyle.outline(theme), lineWidth: 1) }
            .padding(.leading, isSuperscript ? PlusStyle.superscriptGap : 0)
            .alignmentGuide(.firstTextBaseline) { d in
                typeSize.isAccessibilitySize ? d[.bottom] : capHeight
            }
            .accessibilityHidden(true)
    }
}

/// The leading half of whatever it is given.
private struct HalfWidth: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width / 2, height: rect.height))
    }
}

/// What Plus adds on one screen, in a sheet over it, so the person is never
/// taken off what they were doing. A house without Plus gets the way to the
/// plans at the foot; the paywall opens over this sheet, not instead of it.
struct PlusExtrasSheet: View {
    let features: Set<ProFeature>
    /// The screen they are on, named in the heading.
    var screen: LocalizedStringResource?
    /// The whole screen is Plus, not only the extras listed.
    var isWhole = false
    @Shared(.pro) private var pro
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlusDetailsView(status: pro, homeNames: [:], features: features, screen: screen, isWhole: isWhole)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if !pro.isPro, let feature = ProFeature.allCases.first(where: features.contains) {
                        PrimaryButton(L10n.proLockedUpgrade, symbol: PlusStyle.unlockSymbol) {
                            PaywallBroker.shared.request(feature)
                        }
                        .padding(.horizontal, Metrics.screenPadding)
                        .padding(.vertical, Metrics.stackSpacing)
                    }
                }
        }
    }
}
