import ComposableArchitecture
import SwiftUI

/// The root view. One `switch` over `state.screen` — the whole navigation story
/// of the app is visible in ten lines.
public struct AppView: View {
    @Bindable var store: StoreOf<AppFeature>

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.screen {
            case .launching:
                LaunchView()

            case .signedOut:
                AuthView(store: store.scope(state: \.auth, action: \.auth))
                    .transition(.opacity)

            case .offline:
                // A stored session that could not be exchanged. Showing the
                // sign-in screen here would be a lie — and signing in again is
                // not the fix.
                OfflineView { store.send(.retryRestoreTapped) }
                    .transition(.opacity)

            case .askingName:
                NameAskView(store: store.scope(state: \.nameAsk, action: \.nameAsk))
                    .transition(.opacity)

            case .onboarding:
                if let onboarding = store.scope(state: \.onboarding, action: \.onboarding) {
                    OnboardingView(store: onboarding).transition(.opacity)
                }

            case .choosingHome:
                HomeManagementView(store: store.scope(state: \.homeGate, action: \.homeGate))
                    .transition(.opacity)

            case .main:
                if let main = store.scope(state: \.main, action: \.main) {
                    MainView(store: main)
                        .id(main.homeID)
                        .transition(.opacity)
                }
            }
        }
        .animation(Motion.fade, value: store.screen)
        // Over whatever screen the link found the person on.
        .sheet(item: $store.scope(state: \.invite, action: \.invite)) {
            InviteJoinSheet(store: $0)
                .onAppear { store.send(.inviteShown) }
        }
        .sheet(item: Binding(
            get: { store.updatePrompt },
            set: { if $0 == nil { store.send(.updatePromptDismissed) } }
        )) { prompt in
            UpdateAvailableSheet(
                prompt: prompt,
                onUpdate: { store.send(.updatePromptOpenTapped(prompt.destinationURL)) },
                onDismiss: { store.send(.updatePromptDismissed) }
            )
        }
        .appTheme(store.theme)
        // Drives dates, numbers and system controls. `L10n` is pointed at the
        // same locale in the reducer.
        .environment(\.locale, store.language.locale)
        // Re-identify on a language change so text already on screen is rebuilt
        // rather than left in the old language.
        .id(store.language)
        .task { await store.send(.task).finish() }
    }
}

/// Shown when a saved session exists but the server could not be reached.
struct OfflineView: View {
    let retry: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Backdrop(tint: theme.accent)
            VStack(spacing: Metrics.sectionSpacing) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.accentText)
                    .frame(width: 96, height: 96)
                    .glassEffect(.regular.tint(theme.accent.opacity(0.18)), in: .circle)

                VStack(spacing: 8) {
                    Text(L10n.commonOfflineTitle)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text(L10n.commonOfflineMessage)
                        .font(.callout)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }

                PrimaryButton(L10n.commonRetry, symbol: "arrow.clockwise", action: retry)
                    .padding(.horizontal, Metrics.screenPadding)
            }
            .padding(Metrics.screenPadding)
        }
    }
}

/// Shown only while the cached session is being restored. Deliberately quiet —
/// it is on screen for a few hundred milliseconds.
struct LaunchView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Backdrop(tint: theme.accent)
            Image(systemName: "house.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.accentText)
                .frame(width: 96, height: 96)
                .glassEffect(.regular.tint(theme.accent.opacity(0.18)), in: .circle)
                .pulse()
        }
        .accessibilityLabel(Text(L10n.commonLoading))
    }
}

/// The tab bar.
///
/// `Tab(value:)` and `tabBarMinimizeBehavior` are iOS 26: the bar collapses out
/// of the way as you scroll and expands again on the way back, which is why the
/// content below no longer needs a hand-tuned bottom inset. The dock rides on
/// it as the bar's accessory, so it shrinks and returns with it.
struct MainView: View {
    @Bindable var store: StoreOf<MainFeature>
    /// Which sheets are up, so the paywall opens over the top one
    /// (`PaywallHost`).
    @State private var paywallHosts = PaywallHosts()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TabView(selection: Binding(
            get: { store.selectedTab },
            set: { store.send(.tabSelected($0)) }
        )) {
            Tab(value: MainFeature.Tab.today) {
                RouteStackView(store: store.scope(state: \.today, action: \.today)) {
                    HomeView(store: store.scope(state: \.homeTab, action: \.home), showsCompanion: CompanionFlag.isEnabled) { safeTop, headroom in
                        NestieStage(store: store.scope(state: \.companion, action: \.companion), safeTop: safeTop, headroom: headroom)
                    } face: {
                        NestieFace(store: store.scope(state: \.companion, action: \.companion), side: 34)
                    }
                    .sessionToolbar(store)
                    .modifier(RootStage(store: store, tab: .today))
                }
            } label: {
                Label { Text(L10n.tabBarHome) } icon: { Image(systemName: "sun.max.fill") }
            }
            // What the bell says, from every tab: the bell lives on Today only.
            .badge(store.inbox.badge.hasUnread ? Text(store.inbox.badge.pipText) : nil)
            .accessibilityIdentifier("HomeTab")

            groupTab(.lists, store.scope(state: \.lists, action: \.lists))
            groupTab(.plans, store.scope(state: \.plans, action: \.plans))
            groupTab(.house, store.scope(state: \.house, action: \.house))

            Tab(value: MainFeature.Tab.messages) {
                MessagesStack(store: store.scope(state: \.messages, action: \.messages)) {
                    MessagesView(store: store.scope(state: \.messages, action: \.messages))
                        .modifier(PlaceField(place: .messages, title: L10n.messagesScreenTitle))
                        .modifier(RootStage(store: store, tab: .messages))
                }
            } label: {
                Label {
                    Text(L10n.tabBarMessages)
                } icon: {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                }
            }
            .badge(store.now.unreadMessages)
            .accessibilityIdentifier("MessagesTab")
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        #if DEBUG || MEASURE
        .onAppear { FrameMeter.shared.todayAppeared() }
        #endif
        .dock(isEnabled: store.dockVisible || store.pageAction != nil) {
            // A pushed screen's own action takes the accessory's place
            // (26.1, where the accessory can come and go; on 26.0 the screen
            // keeps its own floating button and the dock stays the dock).
            if #available(iOS 26.1, *), let page = store.pageAction {
                PageActionBar(page: page) { store.send(page.action) }
            } else {
                NowDock(store: store.scope(state: \.now, action: \.now))
            }
        }
        // One panel and one Settings sheet for the whole tab bar, whichever
        // tab's button asked for them.
        .inboxPanel(store.scope(state: \.inbox, action: \.inbox))
        .hostedSheet(isPresented: Binding(
            get: { store.isSettingsPresented },
            set: { if !$0 { store.send(.settingsDismissed) } }
        )) {
            NavigationStack {
                SettingsView(
                    store: store.scope(state: \.settings, action: \.settings),
                    canPreviewFirstRun: store.inbox.badge.isAdmin
                )
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button { store.send(.settingsDismissed) } label: {
                                Text(L10n.commonDone)
                            }
                        }
                    }
            }
            // Over Settings when it was opened from there, so closing it
            // lands back where the person was.
            .customizeSheet(store, when: true)
            // "Take the tour": the whole screen, over this sheet.
            .fullScreenCover(item: tourBinding(preview: false)) {
                OnboardingView(store: $0)
            }
        }
        // Over the tabs otherwise: Today's own link.
        .customizeSheet(store, when: false)
        // Nestie's sheets and ceremonies live here, on a host that is always
        // there, until her room is up; then the room hosts them.
        .modifier(CompanionPresentations(
            store: store.scope(state: \.companion, action: \.companion),
            isTop: !store.companion.isRoomOpen, runsTasks: true
        ))
        // The room is its own screen, closed by its own button and never by a drag.
        .fullScreenCover(isPresented: Binding(
            get: { store.companion.isRoomOpen },
            set: { if !$0 { store.send(.companion(.roomClosed)) } }
        )) {
            NestieRoom(store: store.scope(state: \.companion, action: \.companion))
        }
        .modifier(NestieInView(store: store))
        .nowSheets(store.scope(state: \.now, action: \.now))
        .hostedSheet(item: $store.scope(state: \.editName, action: \.editName)) {
            EditNameSheet(store: $0)
        }
        .hostedSheet(item: $store.scope(state: \.capture, action: \.capture)) {
            CaptureView(store: $0)
        }
        // The owner's preview of the first run covers the tab bar itself,
        // Settings having closed.
        .fullScreenCover(item: tourBinding(preview: true), onDismiss: {
            store.send(.previewTourDismissed)
        }) {
            OnboardingView(store: $0)
        }
        // A first run in a house that already has Plus: a short thank you.
        .fullScreenCover(isPresented: Binding(
            get: { store.firstRun == .plusWelcome },
            set: { if !$0 { store.send(.plusWelcomeContinued) } }
        )) {
            PlusWelcomeView(houseName: store.home?.name ?? "") {
                store.send(.plusWelcomeContinued)
            }
        }
        // The last step of a first run.
        .hostedSheet(item: $store.scope(state: \.firstWin, action: \.firstWin)) {
            FirstWinView(store: $0)
        }
        // Over the tabs when no sheet is up; over the top sheet when one is
        // (every `hostedSheet` hosts it too).
        .paywallHost(depth: 0)
        .environment(paywallHosts)
        .environment(\.paywallStore, store)
        // Above the dock and the tab bar, clear of both.
        .overlay(alignment: .bottom) {
            if let outcome = store.captured {
                CapturedToast(outcome: outcome) { store.send(.capturedOpenTapped) }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.bottom, 132)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.spring, value: store.captured)
        // The dock's menu switched it off: how to bring it back, since the
        // bar and its menu are gone.
        .overlay(alignment: .bottom) {
            if store.dockOffNotice {
                DockOffToast { store.send(.dockNoticeEditTapped) }
                    .padding(.horizontal, Metrics.screenPadding)
                    .padding(.bottom, 96)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.spring, value: store.dockOffNotice)
        // The badge, for as long as this home is open. One subscription, and
        // the only one the inbox holds while the panel is shut — the feeds
        // themselves are opened by the panel's own `.task` and torn down with
        // it.
        .task { await store.send(.inbox(.task)).finish() }
        // The dock is on every tab, so what it reads is subscribed to here,
        // for the life of the tab bar rather than of any one tab.
        .task { await store.send(.now(.task)).finish() }
        // Whether this house has Plus, for the life of the tab bar.
        .task { await store.send(.proStatus(.task)).finish() }
        // What this person has reported and blocked, for the same life.
        .task { await store.send(.moderation(.task)).finish() }
        // House events copied into the person's own calendars, for the same
        // life: it must not stop because Calendar is closed.
        .task { await store.send(.mirror(.task)).finish() }
        // And the person's own calendars, shared with the house.
        .task { await store.send(.share(.task)).finish() }
        .task { await store.send(.sharedCopy(.task)).finish() }
        // A gated control, or a refusal from the server, asking for the paywall.
        .task {
            for await feature in PaywallBroker.shared.requests() {
                store.send(.paywallRequested(feature))
            }
        }
        #if DEBUG || MEASURE
        // `-openPaywall <feature>` and `-openSparkleStore 1`, for screenshots.
        .task {
            if let feature = StoreDemo.paywallFeature {
                try? await Task.sleep(for: .seconds(3))
                store.send(.paywallRequested(feature))
            }
            if StoreDemo.opensSparkleStore {
                try? await Task.sleep(for: .seconds(3))
                store.send(.companion(.shopTapped))
                try? await Task.sleep(for: .seconds(1.5))
                store.send(.companion(.storeTapped))
            }
        }
        // `-openConversation`, `-openMovieNight`, `-openRecipe`, `-openIssue`,
        // `-calendarMode`: see StoreDemoLaunch.
        .task { await StoreDemoLaunch.run(store) }
        #endif
        // `-nestieRoom 1` opens the room once the house has arrived.
        #if DEBUG || MEASURE
        .task {
            guard UserDefaults.standard.bool(forKey: "nestieRoom") else { return }
            try? await Task.sleep(for: .seconds(2.5))
            store.send(.companion(.roomOpened))
        }
        #endif
        // The house's companion is shared, so it is read for the life of the
        // tab bar too; Release builds draw none of it and never ask.
        .task { if CompanionFlag.isEnabled { await store.send(.companion(.task)).finish() } }
        // Purchases that finish outside a tap (Ask to Buy, an interrupted one):
        // for as long as this screen is, which is as long as somebody is signed
        // in with a home.
        // Keyed on the house and the person, so a change of either restarts it.
        .task(id: PurchaseWatch(home: store.companion.homeID, user: store.companion.userID)) {
            if CompanionFlag.isEnabled { await store.send(.companion(.watchPurchases)).finish() }
        }
    }

    /// The tour's store for the presenter that is meant to show it: Settings'
    /// "Take the tour" over the Settings sheet, a preview over the tab bar.
    private func tourBinding(preview: Bool) -> Binding<StoreOf<OnboardingFeature>?> {
        Binding(
            get: {
                guard (store.tour?.mode == .preview) == preview else { return nil }
                return store.scope(state: \.tour, action: \.tour.presented)
            },
            set: { if $0 == nil { store.send(.tour(.dismiss)) } }
        )
    }

    /// Lists, Plans or House: a segment switch over whichever of the group's
    /// modules is chosen.
    private func groupTab(
        _ group: TabGroup,
        _ stack: StoreOf<RouteStack>
    ) -> some TabContent<MainFeature.Tab> {
        Tab(value: MainFeature.Tab(group)) {
            RouteStackView(store: stack) {
                SegmentedRoot(group: group, store: stack)
                    .modifier(RootStage(store: store, tab: MainFeature.Tab(group)))
            }
        } label: {
            Label { Text(group.title) } icon: { Image(systemName: group.symbol) }
        }
        .accessibilityIdentifier("\(group.rawValue.capitalized)Tab")
    }
}

/// The root of a grouped tab: the chosen module's screen, under a switch that
/// names all of them.
///
/// The switch sits in a bar of its own under the navigation bar rather than in
/// the bar's title slot: every module brings its own buttons, and three names,
/// two of those buttons, the avatar and the bell do not fit across a phone.
/// The module's own title is taken out, because the switch already says which
/// module this is.
private struct SegmentedRoot: View {
    let group: TabGroup
    @Bindable var store: StoreOf<RouteStack>

    @Environment(\.theme) private var theme
    /// Read for `isLoaded` alone, to hold a Plus module back (see `body`).
    @Shared(.pro) private var pro
    @Shared(.placesInColour) private var inColour
    @Environment(\.colorScheme) private var scheme
    /// The modules whose screens have been shown, and so are built and kept.
    /// A module nobody opens is never built.
    @State private var visited: Set<HubModule> = []
    /// The visited modules that have faded out since they were left.
    @State private var rested: Set<HubModule> = []
    /// The module whose bar items, search and entrances are live. It follows
    /// `store.selected` a few frames late, on purpose: a switch used to do
    /// everything in one frame (the fade, the underline, the bar being
    /// rebuilt, the search field coming and going, and every row of two
    /// screens re-reading the phase), and that one frame was 100 ms and more.
    /// Split in two, neither half is.
    @State private var onStage: HubModule?

    /// How long a screen takes to fade out, and a little over.
    private static let fadeOut: Duration = .milliseconds(260)
    /// How long the bar and the entrances wait behind the fade and the underline.
    private static let stageLag: Duration = .milliseconds(50)

    var body: some View {
        ZStack {
            // A Plus module is not built until `pro:status` has answered:
            // `isPro` is true until then so a Plus house never sees a lock,
            // and a free house opening on Calendar or Finance would otherwise
            // build the screen and start its reads just to be moved off it.
            ForEach(group.modules.filter {
                (visited.contains($0) || $0 == store.selected) && !($0.requiresPlus && !pro.isLoaded)
            }) { module in
                if let segment = store.scope(state: \.segments[id: module], action: \.segments[id: module]) {
                    SegmentPage(
                        store: segment.scope(state: \.screen, action: \.screen),
                        phase: phase(of: module),
                        isSelected: module == store.selected
                    )
                    .environment(\.place, inColour ? module.place : nil)
                }
            }
        }
        // At a glance is a bar item on each House screen; this is how one asks.
        .environment(\.openHouseStats) { store.send(.statsTapped) }
        .onChange(of: store.selected, initial: true) { _, selected in
            guard let selected else { return }
            // A Plus module held back above is not "visited" yet: a free house
            // is about to be moved off it, and it must not be built then.
            if !(selected.requiresPlus && !pro.isLoaded) { visited.insert(selected) }
            rested.remove(selected)
        }
        .onChange(of: pro.isLoaded) { _, loaded in
            guard loaded, let selected = store.selected else { return }
            visited.insert(selected)
        }
        // A screen that has been left is told so twice: at once, to take its
        // bar items and search away, and when it has finished fading, to put
        // its entrances back to their start where nobody can see it. Switching
        // again before then leaves it as it was, and the next switch sweeps up.
        .task(id: store.selected) {
            if onStage != nil {
                guard (try? await Task.sleep(for: Self.stageLag)) != nil else { return }
            }
            onStage = store.selected
            guard (try? await Task.sleep(for: Self.fadeOut)) != nil else { return }
            rested = visited.filter { $0 != store.selected }
        }
        #if DEBUG || MEASURE
        .task {
            // `-segmentCycle 1` walks the tab's segments on its own, to watch
            // a switch frame by frame.
            let asked = UserDefaults.standard.double(forKey: "segmentCycle")
            guard asked > 0 else { return }
            // `-segmentCycle 4` waits four seconds between switches instead,
            // after the launch has settled, so a switch's late frames are not
            // lost in the launch's.
            if asked > 1 { try? await Task.sleep(for: .seconds(5)) }
            // The others (their first builds), the one it opened on (a return
            // to a screen already built), the others again (warm), and home. It
            // ends where it began because the last segment is remembered per
            // device: a walk that ended on another module opened the next
            // launch there, and its "return" to the first module was that
            // module's first build.
            let opened = store.selected ?? group.defaultModule
            let others = group.modules.filter { $0 != opened }
            for module in others + [opened] + others + [opened] {
                try? await Task.sleep(for: .seconds(asked > 1 ? asked : 1.5))
                FrameMeter.shared.note("\(module)")
                store.send(.segmentPicked(module))
            }
        }
        #endif
        .toolbar(removing: .title)
        // Inline for every module, including the one that asks for a large
        // title: a large title is drawn in the content, not the toolbar, so
        // removing the toolbar's title leaves it standing over the switch.
        .navigationBarTitleDisplayMode(.inline)
        // A module's search is a button in the bar, not a field above the
        // switch: the names of the modules are what the top of a tab is for.
        .searchToolbarBehavior(.minimize)
        .safeAreaBar(edge: .top) {
            SegmentSwitch(
                modules: group.modules,
                selected: store.selected ?? group.defaultModule,
                place: place
            ) { store.send(.segmentPicked($0)) }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, 4)
            // The place's field runs up behind the bar and the status bar.
            .background {
                if let place {
                    place.field
                        .ignoresSafeArea(edges: .top)
                        .animation(Motion.fade, value: place)
                }
            }
        }
        .toolbarColorScheme(place?.barScheme(scheme), for: .navigationBar)
    }

    private var place: HousePlace? {
        inColour ? (store.selected ?? group.defaultModule).place : nil
    }

    /// The phase follows the stage, not the tap, and that is safe because
    /// the stage only ever holds the module chosen at the moment it moves
    /// (`task` above reads `store.selected` when it assigns). A page becomes
    /// `onScreen` only by being the one chosen, so no entrance, shimmer or
    /// bounce can start on a page that was left or has not arrived yet — a
    /// page built for the first time at the tap included, whose entrances
    /// wait for the stage instead of joining the tap's frame. In the lag the
    /// page being left is still `onScreen` and the page arriving is
    /// `leaving`; the things that must not run on the first of them in that
    /// window (`segmentTask`) also ask whether the segment is still chosen,
    /// which is not staged (`SegmentPage`).
    private func phase(of module: HubModule) -> SegmentPhase {
        if module == (onStage ?? store.selected) { .onScreen }
        else if rested.contains(module) { .away }
        else { .leaving }
    }
}

/// A module's screen in a grouped tab: shown, or kept alive out of sight.
///
/// Hidden rather than removed so that switching back costs nothing — no
/// rebuilt screen, no new subscription, scroll position where it was left.
/// Hidden means invisible, untouchable and unspoken, and told so
/// (`SegmentPhase`) so that nothing runs for nobody.
private struct SegmentPage: View {
    let store: StoreOf<Route>
    let phase: SegmentPhase
    /// Whether this is the segment chosen, which is ahead of `phase` by a few
    /// frames: what a person sees and can touch follows the tap at once.
    let isSelected: Bool
    /// False for the frame a page is first built in, so it fades in.
    @State private var appeared = false

    var body: some View {
        RouteView(store: store)
            .environment(\.segmentPhase, phase)
            .environment(\.segmentChosen, isSelected)
            // The fade is scoped to the opacity. `animation(_:value:)` on the
            // container animated everything the switch touched underneath it,
            // every row's entrance rewinding and the bar, as well.
            .animation(Motion.fade) { $0.opacity(isSelected && appeared ? 1 : 0) }
            .allowsHitTesting(isSelected)
            .accessibilityHidden(!isSelected)
            .onAppear { appeared = true }
    }
}

/// The modules of a tab, as names along the top of it.
///
/// Type rather than a segmented control, on purpose. Several modules already
/// open on a segmented control of their own — Tasks' To do, Done and All, the
/// calendar's Month, Week and Agenda — and two of them stacked read as one
/// control that had grown a second row. Names set like a title say "where you
/// are"; the control under them says "what you are looking at".
private struct SegmentSwitch: View {
    let modules: [HubModule]
    let selected: HubModule
    /// What the names are written on, or `nil` for the plain look.
    let place: HousePlace?
    let pick: (HubModule) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Calendar and Money wear a small lock for a house without Plus.
    @Shared(.pro) private var pro
    @Namespace private var underline
    /// How far the underline is drawn out while it travels — 1 at rest, about
    /// 30pt over its 18 at full stretch.
    @State private var stretch: CGFloat = 1
    /// One per tap on a name, for the tick.
    @State private var taps = 0
    /// What Plus adds on the chosen screen, opened by tapping its name again.
    @State private var extras: HubModule?
    /// A name was held, so letting go of it does not also choose it.
    @State private var isHeld = false

    private static let underlineWidth: CGFloat = 18
    private static let stretchedWidth: CGFloat = 30

    var body: some View {
        // Never an ellipsis, in any language or Dynamic Type size: the names
        // at title size if they fit, all three one step smaller (a step is
        // 0.85, so the hierarchy holds and the siblings stay the same size)
        // if not, and a row that scrolls, kept on the chosen name, past that.
        // The Plus mark is inside each name, so it counts in the width.
        ViewThatFits(in: .horizontal) {
            names(.title3)
            names(.headline)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    names(.headline)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .onAppear { proxy.scrollTo(selected, anchor: .center) }
                .onChange(of: selected) { _, now in
                    withAnimation(reduceMotion ? nil : Motion.spring) {
                        proxy.scrollTo(now, anchor: .center)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The Plus marks beside the names take the faces drawn for a field as
        // dark as this one.
        .environment(\.colorScheme, place?.barScheme(scheme) ?? scheme)
        .environment(\.fieldInk, place?.onField)
        .environment(\.fieldTone, place?.field)
        .animation(Motion.spring, value: selected)
        .onChange(of: selected) { _, _ in
            // Under Reduce Motion the underline only moves; it does not also
            // stretch.
            guard !reduceMotion else { return }
            // Drawn out as it leaves, gathered back in as it lands — the way
            // a drop of ink travels.
            withAnimation(.easeOut(duration: 0.14)) {
                stretch = Self.stretchedWidth / Self.underlineWidth
            } completion: {
                withAnimation(Motion.release) { stretch = 1 }
            }
        }
        // The tick is the person's own tap; a segment restored at launch or
        // opened by a link changes `selected` and stays silent.
        .sensoryFeedback(.selection, trigger: taps)
        .onChange(of: extras) { _, now in if now == nil { isHeld = false } }
        .hostedSheet(item: $extras) { module in
            PlusExtrasSheet(features: module.plusFeatures, screen: module.title, isWhole: module.needsPlus)
        }
    }

    private func explain(_ module: HubModule) {
        guard !module.plusFeatures.isEmpty, pro.isLoaded else { return }
        extras = module
    }

    private func names(_ style: Font.TextStyle) -> some View {
        HStack(spacing: 18) {
            ForEach(modules) { module in
                let isSelected = module == selected
                Button {
                    // Lifting a finger that was holding the name is not a tap.
                    guard !isHeld else { isHeld = false; return }
                    guard !isSelected else {
                        // The chosen name again: what its PLUS stands for.
                        explain(module)
                        return
                    }
                    taps += 1
                    pick(module)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text(module.title)
                                .modifier(SegmentName(style: style, place: place, isSelected: isSelected))
                                .lineLimit(1)
                            if module.needsPlus {
                                PlusMark(isLocked: !pro.isPro, style: style)
                            } else if module.plusArea != nil, pro.isLoaded {
                                PlusExtrasMark(style: style)
                                    .transition(.opacity)
                            }
                        }
                            // The name just chosen lands a touch small and
                            // springs up to size. Every name hears the change;
                            // only the chosen one moves.
                            .keyframeAnimator(
                                initialValue: CGFloat(1),
                                trigger: reduceMotion ? nil : selected
                            ) { name, scale in
                                name.scaleEffect(isSelected ? scale : 1, anchor: .bottomLeading)
                            } keyframes: { _ in
                                MoveKeyframe(0.96)
                                SpringKeyframe(1, duration: 0.32, spring: Spring(duration: 0.32, bounce: 0.4))
                            }
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(place?.onField ?? theme.accent)
                                    // Inside the matched frame, so it stretches
                                    // about its own centre as it slides rather
                                    // than being thrown wider off course.
                                    .scaleEffect(x: stretch, y: 1)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                        .frame(width: Self.underlineWidth, height: 3)
                    }
                    .frame(minHeight: Metrics.minTapTarget)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                // Held, any name says what its PLUS stands for.
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                    guard !module.plusFeatures.isEmpty, pro.isLoaded else { return }
                    isHeld = true
                    explain(module)
                })
                .id(module)
                .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("Segment.\(module.rawValue)")
                .accessibilityValue(
                    !pro.isLoaded || module.plusFeatures.isEmpty ? Text(verbatim: "")
                        : module.needsPlus ? Text(L10n.plusKeyAll) : Text(L10n.plusFootnote)
                )
                .accessibilityActions {
                    if !module.plusFeatures.isEmpty, pro.isLoaded {
                        Button { extras = module } label: { Text(L10n.plusFootnoteHint) }
                    }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .animation(Motion.fade, value: pro.isLoaded)
    }
}

/// A module's name: the display voice on its place's field, or the plain look.
private struct SegmentName: ViewModifier {
    let style: Font.TextStyle
    let place: HousePlace?
    let isSelected: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if let place {
            content.displayFont(style == .title3 ? .title2 : style)
                .foregroundStyle(isSelected ? place.onField : place.onFieldDim)
        } else {
            content.font(.system(style, design: .rounded, weight: .bold))
                .foregroundStyle(isSelected ? .primary : Palette.textSecondary)
        }
    }
}

/// The field for a tab with no segments (Messages): the same colour behind the
/// bar, and the place for the screen under it.
private struct PlaceField: ViewModifier {
    let place: HousePlace
    /// Set in the display voice where the other tabs have their segment names.
    let title: LocalizedStringResource
    @Shared(.placesInColour) private var inColour
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .environment(\.place, inColour ? place : nil)
            .safeAreaBar(edge: .top, spacing: 0) {
                if inColour {
                    PlusHeading(title: title, features: [.messages], ink: place.onField)
                        .environment(\.fieldInk, place.onField)
                        .environment(\.fieldTone, place.field)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Metrics.screenPadding)
                        .padding(.bottom, 10)
                        .background { place.field.ignoresSafeArea(edges: .top) }
                }
            }
            .navigationBarTitleDisplayMode(inColour ? .inline : .large)
            .toolbar(removing: inColour ? .title : nil)
            .toolbarColorScheme(inColour ? place.barScheme(scheme) : nil, for: .navigationBar)
    }
}

/// Messages' name with its Plus mark, and what the mark means on a tap.
private struct PlusHeading: View {
    let title: LocalizedStringResource
    let features: Set<ProFeature>
    let ink: Color
    @Shared(.pro) private var pro
    @State private var isExplaining = false

    var body: some View {
        Button { isExplaining = pro.isLoaded } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(title)
                    .displayFont(.title2)
                    .foregroundStyle(ink)
                PlusMark(isLocked: !pro.isPro, style: .title3)
                    .opacity(pro.isLoaded ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(Text(L10n.plusFootnoteHint))
        .hostedSheet(isPresented: $isExplaining) {
            PlusExtrasSheet(features: features, screen: title, isWhole: true)
        }
    }
}

/// Tells Nestie whether Today is in front of a person, so a ceremony or a
/// housemate's moment waits for them. A modifier of its own, so only this
/// reads what that takes.
private struct NestieInView: ViewModifier {
    let store: StoreOf<MainFeature>

    func body(content: Content) -> some View {
        content.onChange(of: store.state.isInFront(.today), initial: true) { _, isInFront in
            store.send(.companion(.inViewChanged(isInFront)))
        }
    }
}

/// Tells a tab's root whether it is in front of a person: its tab chosen,
/// nothing pushed on it and no sheet over the tab bar. Read here, in a few
/// lines of its own, so a push does not redraw the tab bar's body.
private struct RootStage: ViewModifier {
    let store: StoreOf<MainFeature>
    let tab: MainFeature.Tab

    func body(content: Content) -> some View {
        content.environment(\.rootOnStage, store.state.isOnStage(tab))
    }
}

/// A tab's navigation stack.
///
/// `root` draws the bottom of it: Today's summary, the conversation list, or a
/// grouped tab's segments.
struct RouteStackView<Root: View>: View {
    @Bindable var store: StoreOf<RouteStack>
    let root: () -> Root

    init(store: StoreOf<RouteStack>, @ViewBuilder root: @escaping () -> Root) {
        self.store = store
        self.root = root
    }

    var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            root()
        } destination: { store in
            RouteView(store: store)
        }
    }
}

extension View {
    /// Presents Customize from whichever layer is on top.
    ///
    /// Two attachment points for one piece of state — the tab bar, and the
    /// Settings sheet — because a sheet can only be presented by the view on
    /// top, and Settings may or may not be up when Customize is asked for.
    /// Each binding is live only while its layer is the top one.
    func customizeSheet(_ store: StoreOf<MainFeature>, when overSettings: Bool) -> some View {
        hostedSheet(item: Binding(
            get: {
                store.isSettingsPresented == overSettings
                    ? store.scope(state: \.customize, action: \.customize.presented)
                    : nil
            },
            set: { if $0 == nil { store.send(.customize(.dismiss)) } }
        )) { customize in
            NavigationStack {
                CustomizeView(store: customize)
            }
        }
    }

    /// The dock, as the tab bar's accessory.
    ///
    /// `isEnabled` is iOS 26.1: it removes the accessory without tearing down
    /// the content's state, so the dock's store stays subscribed. On 26.0 an
    /// accessory, once given, is always drawn, so the dock simply stays — the
    /// app's floor is still 26.0 and a phone on it loses nothing but the step
    /// aside.
    @ViewBuilder
    func dock(isEnabled: Bool, @ViewBuilder content: () -> some View) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isEnabled, content: content)
        } else {
            tabViewBottomAccessory(content: content)
        }
    }

    /// The sheets the dock and the dinner card open, over the whole tab bar.
    func nowSheets(_ store: StoreOf<NowFeature>) -> some View {
        modifier(NowSheets(store: store))
    }

    /// The avatar and the bell, on Today alone: one item each side. Every other
    /// tab root keeps its bar for its own screen (at most one tool on the left,
    /// search and the add on the right), and the bell's count rides on the
    /// Today tab's badge so new activity is seen from anywhere.
    func sessionToolbar(_ store: StoreOf<MainFeature>) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { store.send(.settingsButtonTapped) } label: {
                    if let user = store.user {
                        Avatar(user: user, size: 30, viewable: false)
                    } else {
                        Image(systemName: "person.crop.circle")
                    }
                }
                .accessibilityLabel(Text(L10n.settingsScreenTitle))
                .accessibilityIdentifier("SettingsButton")
            }
            // With the dock off, this is how Add anything is reached.
            if !store.now.showsDock {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { store.send(.now(.addTapped)) } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text(L10n.dockAddPlaceholder))
                    .accessibilityIdentifier("ToolbarAdd")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                InboxBell(store: store.scope(state: \.inbox, action: \.inbox))
            }
        }
    }
}

/// The dinner decision and the occasion composer, presented over the tab bar
/// so the dock, Today and Meals all open the same sheet.
private struct NowSheets: ViewModifier {
    @Bindable var store: StoreOf<NowFeature>

    func body(content: Content) -> some View {
        content
            .hostedSheet(item: $store.scope(state: \.dinner, action: \.dinner)) {
                DinnerSheet(store: $0)
            }
            .hostedSheet(item: $store.scope(state: \.occasion, action: \.occasion)) {
                EventComposerSheet(store: $0)
            }
            .alert($store.scope(state: \.alert, action: \.alert))
    }
}

/// "Added 3 to Shopping · Open" — what Add anything just did, and the way to
/// go and see it. Not an undo: everything it writes has a delete one tap away
/// in the module it went to, and that is where the person can check it.
private struct CapturedToast: View {
    let outcome: CaptureOutcome
    let open: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// One per line filed while the toast is up — the first as it arrives, and
    /// again if another lands before it has gone.
    @State private var filed = 0

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: outcome.kind.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(outcome.kind.tint)
                // The module's glyph hops as the line lands in it. Still under
                // Reduce Motion, where the haptic says it alone.
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : filed)
            Text(outcome.message)
                .font(.subheadline)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button(action: open) {
                Text(L10n.commonOpen)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .contentShape(.capsule)
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("CapturedOpen")
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
        // Only ever shown for this person's own Add, so the haptic is theirs.
        .sensoryFeedback(.success, trigger: filed)
        .onAppear { filed += 1 }
        .onChange(of: outcome) { _, _ in filed += 1 }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text(L10n.commonOpen), open)
    }
}

/// "Dock is off. Turn it back on in Edit Today." with the way there.
private struct DockOffToast: View {
    let editToday: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(L10n.dockOffNotice)
                .font(.subheadline)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button(action: editToday) {
                Text(L10n.homeShelfEditToday)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .contentShape(.capsule)
            }
            .buttonStyle(.pressable)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text(L10n.homeShelfEditToday), editToday)
    }
}

/// Who the purchase listener is for.
private struct PurchaseWatch: Hashable {
    var home: HomeID
    var user: UserID?
}

extension HubModule {
    /// Whether the module is Plus as a whole.
    var needsPlus: Bool { requiresPlus }

    /// For a module that is mostly free with a few Plus extras, which ones:
    /// its name wears `PlusExtrasMark`.
    var plusArea: PlusArea? {
        switch self {
        case .tasks: .tasks
        case .calendar: .calendar
        case .recipes: .meals
        case .movies: .movies
        case .shopping: .shopping
        case .notes, .finance, .maintenance: nil
        }
    }

    /// What its Plus mark stands for; empty for a module without one.
    var plusFeatures: Set<ProFeature> {
        switch self {
        case .finance: [.finance, .expenseFromElsewhere]
        case .maintenance: [.issues]
        default: plusArea?.features ?? []
        }
    }
}
