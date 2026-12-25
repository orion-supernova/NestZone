import ComposableArchitecture
import SwiftUI

/// Nestie's room: one page that scrolls. The live scene is its first screenful
/// and scrolls away with a little parallax, leaving her name, the close button
/// and the jar pinned; under it, the care tiles and everything about growing.
///
/// A full-screen cover with its own close button, never pulled away by a drag:
/// rubbing and pouring are drags. A sideways rub on her strokes and an up and
/// down drag scrolls; while a tool is out, the picture takes every drag.
/// Today's window is held still behind it, so there is only ever one live
/// scene.
struct NestieRoom: View {
    let store: StoreOf<CompanionFeature>

    @State private var hands = CareHands()
    @State private var haptics = CareHaptics()
    /// The care whose card is open.
    @State private var tool: CareAct?
    @State private var isPouring = false
    /// When a one-tap pour began, while it lasts.
    @State private var pouredAt: Date?
    @State private var sun = 0.2
    @State private var stroked = 0.0
    @State private var caught = 0
    @State private var flights: [FlyUp.Flight] = []
    @State private var flightCount = 0
    @State private var outcome: Outcome?
    @State private var felt = 0
    @State private var justRight = 0
    @State private var rubbed = 0
    @State private var strokeLast: CGPoint?
    /// False again however a rub stops: the page taking the drag over ends it
    /// without an `onEnded`.
    @GestureState private var isRubbing = false
    @State private var position = ScrollPosition(edge: .top)
    /// Scrolled far enough that the bar needs its own ground and her name.
    @State private var isCollapsed = false
    @State private var isScrolling = false
    /// The stage being celebrated over the room.
    @State private var grew: Int?
    @Shared(.placesInColour) private var inColour: Bool
    @Shared(.nestieVisited) private var visited: Bool
    @Shared(.nestieStagesSeen) private var stagesSeen: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    /// The words after a care. Told apart by number, so the same words twice
    /// are two showings.
    private struct Outcome {
        var words: LocalizedStringResource
        var id: Int
    }

    private struct Stage: Equatable {
        var id: String?
        var stage: Int
    }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = proxy.size.height + insets.top + insets.bottom
            let width = proxy.size.width
            let height = (screen * (typeSize.isAccessibilitySize ? 0.34 : 0.6)).rounded()
            // The header is beside the scroll, not over it, so it keeps to the
            // safe area while the picture runs under the status bar.
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        window(width: width, height: height, top: insets.top)
                            // Half the page's speed: the picture sinks behind the
                            // paper coming up over it.
                            .visualEffect { [reduceMotion] content, geometry in
                                content.offset(y: reduceMotion ? 0 : max(0, -geometry.frame(in: .scrollView).minY) * 0.4)
                            }
                        panel
                            .padding(.top, WaveEdge.depth + 4)
                            .padding(.bottom, insets.bottom + 24)
                            .frame(maxWidth: .infinity)
                            .background(alignment: .top) {
                                if inColour {
                                    VStack(spacing: 0) {
                                        WaveEdge().fill(HousePlace.today.ground).frame(height: WaveEdge.depth + 1)
                                        HousePlace.today.ground
                                    }
                                } else {
                                    Color(.systemBackground).padding(.top, WaveEdge.depth)
                                }
                            }
                            .padding(.top, -WaveEdge.depth)
                    }
                }
                .scrollPosition($position)
                .scrollBounceBehavior(.basedOnSize)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentOffset.y + $0.contentInsets.top > height - insets.top - 120
                } action: { _, collapsed in
                    isCollapsed = collapsed
                }
                .onScrollPhaseChange { _, phase in isScrolling = phase.isScrolling }
                .ignoresSafeArea()
                header
            }
        }
        // A cover is presented, so the places' environment does not reach it:
        // the ground is laid here by hand.
        .background {
            if inColour {
                HousePlace.today.ground.ignoresSafeArea()
            } else {
                Backdrop(tint: theme.accent)
            }
        }
        .overlay {
            if grew != nil {
                NestieStageUp(store: store) {
                    withAnimation(Motion.fade) { grew = nil }
                }
                .transition(.opacity)
            }
        }
        .environment(\.rootOnStage, true)
        .environment(\.isScrolling, isScrolling)
        .modifier(CompanionPresentations(store: store, isTop: true))
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: felt)
        .sensoryFeedback(.success, trigger: justRight)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: rubbed)
        .onAppear { $visited.withLock { $0 = true } }
        .onDisappear { haptics.stop() }
        .onChange(of: isRubbing) { _, rubbing in
            guard !rubbing else { return }
            hands.forgetRub()
            strokeLast = nil
        }
        .onChange(of: Stage(id: store.isUndecided ? nil : store.current?.id, stage: store.stage), initial: true) { _, now in
            note(now)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { finishPour() }
        }
    }

    /// A stage not seen on this phone before is celebrated once; a companion
    /// never seen is only noted.
    private func note(_ now: Stage) {
        guard let id = now.id else { return }
        let new = StageSeen.toCelebrate(stagesSeen, id: id, stage: now.stage)
        if StageSeen.read(stagesSeen, id: id) != now.stage {
            $stagesSeen.withLock { $0 = StageSeen.write(now.stage, id: id, into: $0) }
        }
        if let new {
            // Whatever a hand was holding is let go with it.
            closeTool()
            withAnimation(Motion.fade) { grew = new }
        }
    }

    // MARK: - The window

    private func window(width: CGFloat, height: CGFloat, top: CGFloat) -> some View {
        let framing = NestieFraming(
            size: CGSize(width: width, height: height), barFoot: top + 52, isPet: store.isPet, showsChip: false,
            accessibility: typeSize.isAccessibilitySize,
            subject: NestieSubject.height(species: store.species, isPet: store.isPet, stage: store.stage),
            // The wave laps over the foot, and the words lie above it.
            ground: WaveEdge.depth + 34
        )
        let scale = max(height - framing.headroom - framing.footroom, 1) / SceneSpace.height
        // Words over the picture are lit like its sky, not like the phone.
        let sky = ColorScheme.ofSky(at: store.clock)
        let ground = CGPoint(x: width / 2, y: framing.headroom + (store.isPet ? SceneSpace.floor - 6 : SceneSpace.soil) * scale)
        let kit = FeedKit(family: store.careFamily, species: store.species)
        return ZStack {
            if store.hasCompanion {
                CardScene(
                    store: store, covered: store.isSceneCovered || grew != nil, headroom: framing.headroom,
                    footroom: framing.footroom, clearTop: top + 52, hand: hands.lean,
                    isCanLifted: kit == .can && (tool == .nourish || pouredAt != nil), playful: tool == nil,
                    onVisitor: { say(L10n.nestieHelloVisitor) }
                )
                .gesture(sideRub)
            } else {
                NestieSky(now: store.clock, headroom: framing.headroom)
            }
            switch tool {
            case .nourish:
                CareOverlay(
                    hands: hands, kind: .pour(kit), ground: ground, isStill: !isPouring || store.isSceneCovered, scale: scale,
                    home: store.visibleLayout.canHome(ground: ground, scale: scale)
                )
                // The picture pours too, wherever it is held.
                if !typeSize.isAccessibilitySize {
                    Color.clear
                        .contentShape(.rect)
                        .gesture(TouchHold(began: startPour, ended: finishPour))
                        .accessibilityHidden(true)
                }
            case .delight where store.careFamily == .plant:
                CareOverlay(hands: hands, kind: .sunbeam, ground: ground, isStill: store.isSceneCovered)
                Color.clear
                    .contentShape(.rect)
                    .highPriorityGesture(sunDrag(width: width))
                    // The slider needs the window before any finger is on it.
                    .onAppear {
                        hands.window = (width, ground.y)
                        movedSun()
                    }
            case .delight:
                CareToy(symbol: store.careFamily == .egg ? "music.note" : "volleyball.fill", ground: ground) { catchToy() }
                    .environment(\.colorScheme, sky)
            case .cuddle:
                Color.clear
                    .contentShape(.rect)
                    .highPriorityGesture(strokeDrag)
                    .accessibilityHidden(true)
            case nil:
                if let pouredAt {
                    CareOverlay(
                        hands: hands, kind: .shower(kit, since: pouredAt), ground: ground, isStill: store.isSceneCovered, scale: scale,
                        home: store.visibleLayout.canHome(ground: ground, scale: scale)
                    )
                    .task(id: pouredAt) {
                        do {
                            try await Task.sleep(for: .seconds(1.7))
                            self.pouredAt = nil
                        } catch {}
                    }
                }
            }
            ForEach(flights) { flight in
                FlyUp(flight: flight, ground: ground)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                HouseNews(store: store)
                if let outcome {
                    Text(outcome.words)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .glassControl()
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                        .id(outcome.id)
                        .task {
                            do {
                                try await Task.sleep(for: .seconds(2.5))
                                withAnimation(Motion.fade) { self.outcome = nil }
                            } catch {}
                        }
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, WaveEdge.depth + 6)
            .environment(\.colorScheme, sky)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Button { store.send(.roomClosed) } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .glassControl()
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.nestieClose))
            .accessibilityIdentifier("NestieClose")
            CardName(store: store)
                .displayFont(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .opacity(isCollapsed ? 1 : 0)
                .accessibilityHidden(!isCollapsed)
            CardJar(store: store, covered: store.isSceneCovered)
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.vertical, 4)
        // Over the sky it is lit like the sky; over paper like the phone.
        .modifier(SkyLit(isOn: !isCollapsed, date: store.clock))
        .background {
            Group {
                if inColour {
                    HousePlace.today.ground
                } else {
                    Color(.systemBackground)
                }
            }
            .opacity(isCollapsed ? 1 : 0)
            .ignoresSafeArea(edges: .top)
        }
        .animation(Motion.fade, value: isCollapsed)
    }

    // MARK: - Under the window

    private var panel: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if store.hasCompanion {
                RoomHeading(store: store)
                Group {
                    if let tool {
                        CareToolCard(
                            store: store, act: tool, hands: hands, isPouring: isPouring, sun: $sun, stroked: stroked, caught: caught,
                            startedPour: startPour, finishedPour: finishPour, movedSun: movedSun, setSun: setSun,
                            stroke: { stroke(0.34) }, quick: { quick(tool) }, done: closeTool
                        )
                        .padding(Metrics.cardPadding)
                        .modifier(RoomCard(cornerRadius: 28))
                    } else {
                        CareTiles(store: store, choose: choose, quick: quick)
                    }
                }
                HouseRest(store: store)
            } else if store.isLoaded, !store.isUnreadable {
                Button { store.send(.chooseTapped) } label: {
                    Text(L10n.companionChoose)
                        .foregroundStyle(.onAccent)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(theme.accentFill)
            } else if store.isUnreadable {
                Label { Text(L10n.companionUnreadable) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    // MARK: - Care

    private func choose(_ act: CareAct) {
        felt += 1
        pouredAt = nil
        stroked = 0
        caught = 0
        sun = 0.2
        withAnimation(reduceMotion ? Motion.fade : Motion.spring) {
            tool = act
            // The picture is where it happens.
            position.scrollTo(edge: .top)
        }
    }

    private func closeTool() {
        hands.pourStart = nil
        isPouring = false
        haptics.stop()
        releaseSun()
        strokeLast = nil
        withAnimation(reduceMotion ? Motion.fade : Motion.spring) { tool = nil }
    }

    /// The one write of an act, what is said about it and what flies up.
    private func give(_ act: CareAct, _ words: LocalizedStringResource) {
        store.send(.care(act))
        say(words)
        // What was poured is answered by the scene itself.
        guard act != .nourish else { return }
        flightCount += 1
        let symbol = switch act {
        case .delight: store.careFamily == .plant ? "sun.max.fill" : store.careFamily == .egg ? "music.note" : "heart.fill"
        case .cuddle, .nourish: "heart.fill"
        }
        let flight = FlyUp.Flight(id: flightCount, symbol: symbol, act: act)
        flights.append(flight)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            flights.removeAll { $0.id == flight.id }
        }
    }

    /// The one-tap twin of each tool.
    private func quick(_ act: CareAct) {
        felt += 1
        let family = store.careFamily
        closeTool()
        if act == .nourish { pouredAt = .now }
        give(act, act == .nourish ? PourOutcome.justRight.words(family) : L10n.nestieSoContent)
    }

    private func startPour() {
        guard hands.pourStart == nil else { return }
        hands.pourStart = Date()
        isPouring = true
        haptics.pour()
    }

    private func finishPour() {
        guard let start = hands.pourStart else { return }
        hands.pourStart = nil
        isPouring = false
        haptics.stop()
        // Nothing poured, nothing sent, nothing said.
        guard let result = PourOutcome(held: Date().timeIntervalSince(start)) else { return }
        if result == .justRight { justRight += 1 } else { felt += 1 }
        let family = store.careFamily
        closeTool()
        give(.nourish, result.words(family))
    }

    private func say(_ words: LocalizedStringResource) {
        withAnimation(reduceMotion ? Motion.fade : Motion.pop) {
            outcome = Outcome(words: words, id: (outcome?.id ?? 0) + 1)
        }
        AccessibilityNotification.Announcement(String(localized: words)).post()
    }

    private func movedSun() {
        // The beam stands where the slider says, and she leans after it.
        guard let size = hands.window else { return }
        hands.sun = CGPoint(x: size.width * (0.1 + 0.8 * sun), y: size.ground - 60 - sin(sun * .pi) * 130)
        hands.lean.pull((0.1 + 0.8 * sun - 0.5) * 0.22)
    }

    private func setSun() {
        let perfect = CareSky.sweet.contains(sun)
        if perfect { justRight += 1 } else { felt += 1 }
        closeTool()
        give(.delight, perfect ? L10n.nestiePerfectLight : L10n.nestieCosyEnough)
    }

    private func catchToy() {
        caught += 1
        guard caught >= 3 else { return }
        let egg = store.careFamily == .egg
        closeTool()
        justRight += 1
        give(.delight, egg ? L10n.nestieLovedSong : L10n.nestieWhatAGame)
    }

    private func stroke(_ amount: Double) {
        guard tool == .cuddle else { return }
        stroked += amount
        if stroked < 1 {
            rubbed += 1
            return
        }
        if store.species == .kitten { haptics.purr() }
        closeTool()
        justRight += 1
        give(.cuddle, L10n.nestieSoContent)
    }

    // MARK: - By hand

    /// With no tool out, a sideways rub is a stroke; an up and down drag is the
    /// page scrolling and counts for nothing.
    private var sideRub: SidewaysPan {
        SidewaysPan(accepts: { _, _ in !store.isUndecided && tool == nil }, onChanged: { value in
            if let last = hands.rubLast { hands.rubbed += abs(value.location.x - last.x) }
            hands.rubLast = value.location
            if hands.rubbed > 160, !hands.rubDone {
                hands.rubDone = true
                rubbed += 1
                if store.species == .kitten { haptics.purr() }
                give(.cuddle, L10n.nestieSoContent)
            }
        }, onEnded: { _ in
            hands.forgetRub()
        })
    }

    /// The stroke card is out: every way of rubbing fills the bar.
    private var strokeDrag: some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($isRubbing) { _, rubbing, _ in rubbing = true }
            .onChanged { value in
                if let last = strokeLast {
                    let gone = hypot(value.location.x - last.x, value.location.y - last.y)
                    // In steps, so the bar is not redrawn for every point.
                    guard gone > 24 else { return }
                    stroke(gone / 420)
                }
                strokeLast = value.location
            }
    }

    private func releaseSun() {
        guard hands.sun != nil else { return }
        hands.lean.release()
        hands.sun = nil
    }

    /// The sun carried across the sky by a finger, with the slider following.
    private func sunDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                sun = min(max((value.location.x / width - 0.1) / 0.8, 0), 1)
            }
    }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether this phone has been into the room, after which Today stops
    /// saying where Decorate and the jar went.
    static var nestieVisited: Self { Self[.appStorage("appNestieVisited"), default: false] }
}

/// Words over the picture are lit like its sky.
private struct SkyLit: ViewModifier {
    let isOn: Bool
    let date: Date
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, isOn ? ColorScheme.ofSky(at: date) : scheme)
    }
}

/// Everything under the care: it reads its own parts.
private struct HouseRest: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        GrowingSection(store: store)
        HolidayChip(store: store)
        RaisedSection(store: store)
        CosySection(store: store)
        GardenSection(store: store)
        RoomWays(store: store)
    }
}

// MARK: - Below the window

/// The panel's heading: who it is, how it is, and a pencil to name it.
private struct RoomHeading: View {
    let store: StoreOf<CompanionFeature>
    @State private var isNaming = false
    @State private var typed = ""
    /// Who the open field is naming.
    @State private var naming: String?

    var body: some View {
        if store.hasCompanion {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    CardName(store: store)
                        .displayFont(.title)
                        .accessibilityAddTraits(.isHeader)
                    CardMoodLine(store: store, font: .footnote)
                    Text(line)
                        .font(.footnote.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !store.isUndecided, let id = store.current?.id {
                    Button {
                        typed = store.name ?? ""
                        naming = id
                        isNaming = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.accentText)
                            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(Text(store.name == nil ? L10n.nestieGiveName : L10n.nestieRename))
                }
            }
            .alert(Text(L10n.nestieGiveName), isPresented: $isNaming) {
                TextField(String(localized: L10n.nestieNamePlaceholder), text: $typed)
                Button { store.send(.renameSubmitted(typed, companionID: naming)) } label: { Text(L10n.nestieNameSave) }
                Button(role: .cancel) {} label: {
                    if let species = store.species, store.name == nil {
                        Text(L10n.nestieLeaveAs(String(localized: species.title)))
                    } else {
                        Text(L10n.nestieNameCancel)
                    }
                }
            }
        }
    }

    private var line: LocalizedStringResource {
        switch store.mood {
        case .dozing: L10n.nestieNapping
        case .thirsty: store.careFamily == .plant ? L10n.nestieSoilDry : L10n.nestieHungry
        case .bright: L10n.nestieSoContent
        case .content: store.caredToday ? L10n.nestieSoContent : store.mood.title(isPet: store.isPet)
        }
    }
}
