import ComposableArchitecture
import SwiftUI

/// The bar above the tab bar: what is live right now, a page each, and a way
/// to add anything.
///
/// Drawn by the system's tab-bar accessory, which supplies the glass and moves
/// it in beside the tab bar when the bar shrinks on scroll — so this view draws
/// only its contents, and draws less of them when it is inline.
///
/// With more than one live thing it pages sideways, most urgent first, with a
/// tiny mark under the emblem. Each has a small paper emblem that moves for a
/// few seconds when it arrives or is paged to, and then holds still: the dock
/// is on every screen, so nothing in it runs at rest.
public struct NowDock: View {
    let store: StoreOf<NowFeature>

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The page on show, by `DockItem.pageID`.
    @State private var page: String?
    /// Taps on the `+`. Each turns it a quarter, which leaves a plus looking
    /// like a plus — so it never has to turn back.
    @State private var adds = 0
    /// Choices made in a long-press menu: the person's own, so they tick.
    @State private var picks = 0
    /// Long presses that were held long enough to open a menu; drives its one thud.
    @State private var menuOpens = 0
    /// Taps on a page's button: the person's own, so they tick.
    @State private var acts = 0

    init(store: StoreOf<NowFeature>) {
        self.store = store
    }

    private var isInline: Bool { placement == .inline }

    public var body: some View {
        let items = store.dockItems
        let ids = items.map(\.pageID)
        let current = page.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
        HStack(spacing: 8) {
            pages(items, current: current)

            addButton
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        // The dock is a fixed-height accessory, so it cannot grow with the
        // type the way a row can; capped, its line fits in every language.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        // The whole capsule is ours to touch: a press in the padding or the
        // gap never falls through to the tab bar or the screen behind.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.capsule)
        // A tap on the gap or the padding is the dock's too, and does nothing:
        // a shape with no gesture is skipped by hit testing, and the touch
        // would reach what scrolls underneath the glass.
        .onTapGesture {}
        // Something more urgent arriving takes the dock, whatever was paged to.
        .onChange(of: ids.first) { _, first in
            withAnimation(reduceMotion ? nil : Motion.spring) { page = first }
        }
        .sensoryFeedback(.selection, trigger: picks)
        .sensoryFeedback(.impact(weight: .light), trigger: acts)
        // The menus give no feedback of their own when a hold opens them.
        .sensoryFeedback(.impact(weight: .medium), trigger: menuOpens)
    }

    // MARK: - Pages

    private func pages(_ items: [DockItem], current: String?) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(items, id: \.pageID) { item in
                    pageView(item, isCurrent: item.pageID == current)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .scrollDisabled(items.count < 2)
        .overlay(alignment: .bottomLeading) {
            if items.count > 1 {
                PageMark(count: items.count, index: items.firstIndex { $0.pageID == current } ?? 0)
            }
        }
    }

    private func pageView(_ item: DockItem, isCurrent: Bool) -> some View {
        HStack(spacing: 8) {
            // A tap does the page's own thing; a long press opens the menu in
            // place (no lifted preview, which let the tab item behind react
            // to the same touch).
            Menu {
                dockMenu
            } label: {
                HStack(spacing: 10) {
                    if item != .add {
                        DockEmblem(item: item, now: store.now, isCurrent: isCurrent)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        title(item)
                            .font(.subheadline.weight(item == .add ? .regular : .semibold))
                            .foregroundStyle(item == .add ? AnyShapeStyle(.secondaryText) : AnyShapeStyle(.primary))
                            .lineLimit(1)
                            .contentTransition(.interpolate)
                        if !isInline, let subtitle = subtitle(item) {
                            subtitle
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            } primaryAction: {
                store.send(.dockTapped(item))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in menuOpens += 1 })
            .accessibilityIdentifier("Dock")
            .accessibilityHint(Text(L10n.dockMenuTitle))

            action(item)
        }
    }

    /// The page's one button, at the trailing side: the icon alone when the
    /// dock is inline.
    @ViewBuilder
    private func action(_ item: DockItem) -> some View {
        if item.joinableMeeting(at: store.now) != nil {
            actionButton(item, L10n.meetingJoin, symbol: "video.fill", identifier: "DockJoin")
        } else {
            switch item {
            case let .dinner(plan) where plan.recipe != nil:
                actionButton(item, L10n.dockCook, symbol: "flame.fill", identifier: "DockCook")
            case .dinnerSuggestion:
                actionButton(item, L10n.dockUse, symbol: "checkmark", identifier: "DockUse")
            case let .movieRound(round) where round.phase == .voting:
                actionButton(item, L10n.dockVote, symbol: "hand.thumbsup.fill", identifier: "DockVote")
            default:
                EmptyView()
            }
        }
    }

    private func actionButton(
        _ item: DockItem,
        _ label: LocalizedStringResource,
        symbol: String,
        identifier: String
    ) -> some View {
        Button {
            acts += 1
            store.send(.dockActionTapped(item))
        } label: {
            Label { Text(label) } icon: { Image(systemName: symbol) }
                .labelStyle(DockActionLabelStyle(isCompact: isInline))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.onAccent)
                .padding(.horizontal, isInline ? 8 : 12)
                .frame(height: 30)
                .background(theme.accentFill, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressableQuiet)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Add

    /// A tap is Add anything; a hold goes straight to one kind.
    private var addButton: some View {
        Menu {
            ForEach(CaptureKind.allCases) { kind in
                Button {
                    picks += 1
                    store.send(.captureKindPicked(kind))
                } label: {
                    Label {
                        Text(kind.title)
                    } icon: {
                        Image(systemName: kind.proFeature != nil && !store.pro.isPro ? "lock.fill" : kind.symbol)
                    }
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(theme.onAccent)
                // A quarter turn as Add anything opens.
                .rotationEffect(.degrees(reduceMotion ? 0 : Double(adds) * 90))
                .animation(Motion.release, value: adds)
                .frame(width: 30, height: 30)
                .background(theme.accentFill, in: .circle)
                .contentShape(.circle)
        } primaryAction: {
            adds += 1
            store.send(.addTapped)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: adds)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in menuOpens += 1 })
        .accessibilityLabel(Text(L10n.dockAddPlaceholder))
        .accessibilityIdentifier("DockAdd")
    }

    // MARK: - Long-press menu

    /// What the dock shows, as in Customize and writing the same setting, then
    /// the way into the rest of Today.
    @ViewBuilder
    private var dockMenu: some View {
        let setting = store.dockSetting
        Section {
            modeButton(.automatic, selected: setting.mode == .automatic)
            Menu {
                ForEach(DockThing.allCases) { thing in
                    Button {
                        picks += 1
                        store.send(.dockThingPicked(thing), animation: Motion.spring)
                    } label: {
                        Label {
                            Text(thing.title)
                        } icon: {
                            Image(systemName: setting.mode == .always && setting.thing == thing
                                ? "checkmark" : thing.symbol)
                        }
                    }
                }
            } label: {
                Label {
                    Text(L10n.dockModeAlways)
                } icon: {
                    Image(systemName: setting.mode == .always ? "checkmark" : DockMode.always.symbol)
                }
            }
            modeButton(.addOnly, selected: setting.mode == .addOnly)
            modeButton(.off, selected: setting.mode == .off)
        } header: {
            Text(L10n.dockMenuTitle)
        }
        Divider()
        Button {
            store.send(.editTodayTapped)
        } label: {
            Label { Text(L10n.dockMenuEditToday) } icon: { Image(systemName: "slider.horizontal.3") }
        }
    }

    private func modeButton(_ mode: DockMode, selected: Bool) -> some View {
        Button {
            picks += 1
            store.send(.dockModePicked(mode), animation: Motion.spring)
        } label: {
            Label { Text(mode.title) } icon: { Image(systemName: selected ? "checkmark" : mode.symbol) }
        }
    }

    // MARK: - Contents

    private func title(_ item: DockItem) -> Text {
        switch item {
        case let .happening(occurrence), let .startingSoon(occurrence):
            Text(occurrence.title)
        case let .dinner(plan):
            Text(L10n.dockTonight(plan.dockHeadline))
        case let .dinnerSuggestion(occurrence):
            Text(L10n.dockTonight(occurrence.title))
        case .dinnerUndecided:
            Text(L10n.dinnerEmptyTitle)
        case let .movieRound(round):
            switch round.phase {
            case .voting:
                Text(L10n.dockMovieRoundTitle)
            case .waiting:
                if round.waitingNames.isEmpty {
                    Text(L10n.dockMovieRoundTitle)
                } else {
                    Text(L10n.dockMovieRoundWaiting(
                        round.waitingNames.formatted(.list(type: .and).locale(L10n.locale))
                    ))
                }
            case let .decided(result):
                if let result, let title = result.label, !title.isEmpty {
                    // "Tonight" only for a real match; otherwise the film
                    // with the most yeses, said as such.
                    result.agreed ? Text(L10n.dockTonight(title)) : Text(L10n.dockMovieRoundClosest(title))
                } else {
                    Text(L10n.dockMovieRoundNoMatch)
                }
            }
        case let .nextEvent(occurrence):
            Text(occurrence.title)
        case .noEvent:
            Text(L10n.dockNoEventTitle)
        case .noMovieRound:
            Text(L10n.dockNoMovieTitle)
        case .add:
            Text(L10n.dockAddPlaceholder)
        }
    }

    private func subtitle(_ item: DockItem) -> Text? {
        switch item {
        case let .happening(occurrence):
            Text(L10n.dockHappeningUntil(occurrence.end.formatted(
                Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)
            )))
        case let .startingSoon(occurrence):
            Text(CountdownText.phrase(for: occurrence.start, now: store.now))
        case .dinner:
            Text(L10n.dockTonightSubtitle)
        case .dinnerSuggestion:
            Text(L10n.dockSuggestionSubtitle)
        case .dinnerUndecided:
            Text(L10n.dinnerEmptySubtitle)
        case let .movieRound(round):
            switch round.phase {
            case .voting: Text(L10n.dockMovieRoundSubtitle)
            case .waiting:
                // With nobody to name the title says the round is on, so
                // the subtitle says what to do, as while voting.
                round.waitingNames.isEmpty
                    ? Text(L10n.dockMovieRoundSubtitle)
                    : Text(L10n.dockMovieRoundWaitingSubtitle)
            case .decided: Text(L10n.dockMovieRoundDecidedSubtitle)
            }
        case let .nextEvent(occurrence):
            Text(occurrence.start.formatted(
                .startOfLine(Date.FormatStyle().weekday(.abbreviated).hour().minute().locale(L10n.locale))
            ))
        case .noEvent:
            Text(L10n.dockNoEventSubtitle)
        case .noMovieRound:
            Text(L10n.dockNoMovieSubtitle)
        case .add:
            nil
        }
    }
}

extension MealPlan {
    /// What tonight is called in a single line: the dish, the place, or how
    /// the household is eating when nobody named either.
    var dockHeadline: String {
        if let headline { return headline }
        return switch kind {
        case .cook: String(localized: L10n.dinnerKindCook)
        case .order, .out: String(localized: cuisine?.title ?? L10n.cuisineOther)
        }
    }
}

/// Which page of the dock is showing, small enough to read as part of it.
private struct PageMark: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { dot in
                Capsule()
                    .fill(Color.primary.opacity(dot == index ? 0.7 : 0.22))
                    .frame(width: dot == index ? 8 : 3, height: 3)
            }
        }
        .padding(.bottom, 3)
        .animation(Motion.fade, value: index)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.dockPage(index + 1, count)))
    }
}

/// A dock button's label: icon and word, or the icon alone when the dock is inline.
private struct DockActionLabelStyle: LabelStyle {
    let isCompact: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            if !isCompact { configuration.title }
        }
    }
}

/// A pushed screen's one action in the tab bar's accessory, where the dock
/// sits at a tab's root and drawn the same way: what it does on the left, the
/// accent button at the trailing edge, beside the minimised tab when the bar
/// is tucked away. The whole capsule is the button. It replaces the floating
/// button the screen drew over its own content.
struct PageActionBar: View {
    let page: PageAction
    let action: () -> Void

    @Environment(\.theme) private var theme

    private var isSaving: Bool { page.kind == .save(isSaving: true) }

    private var title: LocalizedStringResource {
        switch page.kind {
        case .cook: L10n.recipesDetailStartCooking
        case .save: L10n.recipesSaveToCookbook
        }
    }

    private var symbol: String {
        switch page.kind {
        case .cook: "flame.fill"
        case .save: "square.and.arrow.down"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
                Spacer(minLength: 0)
                ZStack {
                    if isSaving {
                        ProgressView().controlSize(.small).tint(theme.onAccent)
                    } else {
                        Image(systemName: symbol)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.onAccent)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 30, height: 30)
                .background(theme.accentFill, in: .circle)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .disabled(isSaving)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(Motion.spring, value: page.kind)
        .accessibilityIdentifier("PageAction")
    }
}
