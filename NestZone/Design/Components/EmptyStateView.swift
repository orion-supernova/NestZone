import SwiftUI

/// The empty state for any list.
///
/// Built on `ContentUnavailableView`, so it inherits the system's layout,
/// dynamic-type behaviour and VoiceOver grouping instead of re-deriving them —
/// the app previously had six hand-rolled variants that disagreed on all three.
public struct EmptyStateView: View {
    private let title: LocalizedStringResource
    private let message: LocalizedStringResource?
    private let symbol: String
    private let action: Action?
    private let isCompact: Bool

    public struct Action {
        let title: LocalizedStringResource
        let handler: () -> Void

        public init(title: LocalizedStringResource, handler: @escaping () -> Void) {
            self.title = title
            self.handler = handler
        }
    }

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @LivePlace private var place

    /// - Parameter isCompact: for an empty state sitting *inside* a scrolling
    ///   screen rather than owning it. `ContentUnavailableView` expands to fill
    ///   whatever it is given, so an inline one pushes the rest of the page —
    ///   and its own text — down behind the tab bar.
    public init(
        title: LocalizedStringResource,
        message: LocalizedStringResource? = nil,
        symbol: String,
        action: Action? = nil,
        isCompact: Bool = false
    ) {
        self.title = title
        self.message = message
        self.symbol = symbol
        self.action = action
        self.isCompact = isCompact
    }

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text(title)
            } icon: {
                if let picture {
                    EmptyPictureView(picture: picture, isCompact: isCompact)
                } else {
                    Image(systemName: symbol)
                        .foregroundStyle(.accentText)
                        .bounces()
                }
            }
        } description: {
            if let message { Text(message) }
        } actions: {
            if let action {
                Button(action: action.handler) { Text(action.title).foregroundStyle(.onAccent) }
                    .buttonStyle(.glassProminent)
                    .tint(theme.accentFill)
            }
        }
        .frame(maxHeight: isCompact ? 220 : .infinity)
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    /// The paper picture a place has for "nothing here yet". "Nothing found"
    /// keeps its glyph, which says what happened, and large text keeps the
    /// room for words.
    private var picture: EmptyPicture? {
        guard let place, !typeSize.isAccessibilitySize,
              symbol != "magnifyingglass", !symbol.hasPrefix("line.3.horizontal.decrease")
        else { return nil }
        return switch place {
        case .today: .cup
        case .tasks: .basket
        case .shopping: .bag
        case .calendar: .calendar
        case .meals: .pot
        case .movies: .popcorn
        case .money: .envelope
        case .problems: .toolbox
        case .notes: .note
        case .messages: .plane
        }
    }
}

/// An `EmptyPicture`, moving only while somebody can see it, on the same terms
/// as `PlaceScenery`.
private struct EmptyPictureView: View {
    let picture: EmptyPicture
    let isCompact: Bool

    @LivePhase private var phase
    @Environment(\.rootOnStage) private var rootOnStage
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = true

    var body: some View {
        let isDark = scheme == .dark
        let isPaused = reduceMotion || !isVisible || !$phase.isLive || !rootOnStage || scenePhase != .active
        let interval = EffectsBudget.interval(fps: EffectsBudget.shared.saver ? 15 : 30)
        let scale = isCompact ? 0.8 : 1.1
        TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas(rendersAsynchronously: true) { context, size in
                context.scaleBy(x: size.width / EmptyPicture.size.width, y: size.width / EmptyPicture.size.width)
                picture.draw(context, time: time, isDark: isDark)
            }
        }
        .frame(width: EmptyPicture.size.width * scale, height: EmptyPicture.size.height * scale)
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .accessibilityHidden(true)
    }
}
