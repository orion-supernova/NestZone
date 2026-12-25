import ComposableArchitecture
import SwiftUI

/// Nestie's room: the live scene large, the things to do with a hand, and
/// everything about growing that used to sit on Today.
///
/// A full-screen cover with its own close button, never pulled away by a drag:
/// rubbing and pouring are drags. Today's window is held still behind it, so
/// there is only ever one live scene.
struct NestieRoom: View {
    let store: StoreOf<CompanionFeature>

    @State private var hands = CareHands()
    @State private var haptics = CareHaptics()
    @State private var tool: CareOverlayKind?
    @State private var outcome: Outcome?
    @State private var felt = 0
    @State private var justRight = 0
    @State private var rubbed = 0
    /// False again however the sunbeam's drag stops, cancelled included.
    @GestureState private var isSunning = false
    @Shared(.placesInColour) private var inColour: Bool
    @Shared(.nestieVisited) private var visited: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.theme) private var theme

    /// The words after a hold. Told apart by number, so the same words twice
    /// are two showings.
    private struct Outcome {
        var words: LocalizedStringResource
        var id: Int
    }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = proxy.size.height + insets.top + insets.bottom
            let width = proxy.size.width
            let height = (screen * (typeSize.isAccessibilitySize ? 0.34 : 0.58)).rounded()
            // The wave laps over the foot of the picture, so the floor goes on
            // under it.
            let footroom = WaveEdge.depth + 2
            // The scene keeps about 330 units across; whatever is taller than
            // that is sky above.
            let headroom = max(height - footroom - width * SceneSpace.height / 330, insets.top)
            VStack(spacing: 0) {
                window(width: width, height: height, headroom: headroom, footroom: footroom, top: insets.top)
                VStack(spacing: 0) {
                    if !typeSize.isAccessibilitySize, store.hasCompanion {
                        VStack(spacing: 8) {
                            RoomHeading(store: store)
                            tools
                        }
                    }
                    ScrollView {
                        VStack(spacing: 14) {
                            if typeSize.isAccessibilitySize, store.hasCompanion {
                                RoomHeading(store: store)
                                tools
                            }
                            RoomPanel(store: store)
                        }
                        .padding(.vertical, 8)
                        .padding(.bottom, insets.bottom)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .padding(.top, WaveEdge.depth + 4)
                .background(alignment: .top) {
                    if inColour {
                        WaveEdge().fill(HousePlace.today.ground)
                    } else {
                        WaveEdge().fill(Color(.systemBackground)).frame(height: WaveEdge.depth + 4)
                    }
                }
                .padding(.top, -WaveEdge.depth)
            }
            .ignoresSafeArea()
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
        .environment(\.rootOnStage, true)
        .modifier(CompanionPresentations(store: store, isTop: true))
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: felt)
        .sensoryFeedback(.success, trigger: justRight)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: rubbed)
        .onAppear { $visited.withLock { $0 = true } }
        .onDisappear { haptics.stop() }
        .onChange(of: isSunning) { _, sunning in
            if !sunning { releaseSun() }
        }
        .onChange(of: tool) { releaseSun() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { finishPour() }
        }
    }

    private var tools: some View {
        CareTools(store: store, hands: hands, tool: $tool, startedPour: startPour, finishedPour: finishPour)
    }

    // MARK: - The window

    private func window(width: CGFloat, height: CGFloat, headroom: CGFloat, footroom: CGFloat, top: CGFloat) -> some View {
        let scale = max(height - headroom - footroom, 1) / SceneSpace.height
        // Words over the picture are lit like its sky, not like the phone.
        let sky = ColorScheme.ofSky(at: store.clock)
        let ground = CGPoint(x: width / 2, y: headroom + (store.isPet ? SceneSpace.floor - 6 : SceneSpace.soil) * scale)
        return ZStack {
            if store.hasCompanion {
                CardScene(
                    store: store, covered: store.isSceneCovered, headroom: headroom, footroom: footroom,
                    clearTop: top + 56, hand: hands.lean
                )
                    .simultaneousGesture(rub)
            } else {
                NestieSky(now: store.clock, headroom: headroom)
            }
            if let tool {
                CareOverlay(
                    hands: hands, kind: tool, ground: ground,
                    // The beam stands still until a finger moves it.
                    isStill: store.isSceneCovered || (tool == .sunbeam && !isSunning)
                )
                if tool == .sunbeam {
                    Color.clear
                        .contentShape(.rect)
                        .gesture(sunDrag(width: width))
                }
            }
            if store.hasCompanion, !store.isUndecided, store.careFamily != .plant, tool == nil {
                CareToy(symbol: store.careFamily == .egg ? "music.note" : "volleyball.fill", ground: ground) {
                    store.send(.care(.delight))
                }
                .environment(\.colorScheme, sky)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .overlay(alignment: .top) { header.padding(.top, top + 6).environment(\.colorScheme, sky) }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                HouseNews(store: store)
                if let outcome {
                    Text(outcome.words)
                        .font(.subheadline.weight(.semibold))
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
        HStack(alignment: .top) {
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
            Spacer()
            CardJar(store: store, covered: store.isSceneCovered)
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    // MARK: - By hand

    private func startPour() {
        hands.pourStart = Date()
        tool = .pour(store.careFamily)
        haptics.pour()
    }

    private func finishPour() {
        guard let start = hands.pourStart else { return }
        hands.pourStart = nil
        haptics.stop()
        tool = nil
        // Nothing poured, nothing sent, nothing said.
        guard let result = PourOutcome(held: Date().timeIntervalSince(start)) else { return }
        store.send(.care(.nourish))
        if result == .justRight { justRight += 1 } else { felt += 1 }
        say(result.words(store.careFamily))
    }

    private func say(_ words: LocalizedStringResource) {
        withAnimation(reduceMotion ? Motion.fade : Motion.pop) {
            outcome = Outcome(words: words, id: (outcome?.id ?? 0) + 1)
        }
        AccessibilityNotification.Announcement(String(localized: words)).post()
    }

    /// A rub in any direction, on the picture: far enough is a stroke.
    private var rub: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !store.isUndecided, tool == nil else { return }
                if let last = hands.rubLast {
                    hands.rubbed += hypot(value.location.x - last.x, value.location.y - last.y)
                }
                hands.rubLast = value.location
                if hands.rubbed > 140, !hands.rubDone {
                    hands.rubDone = true
                    rubbed += 1
                    if store.species == .kitten { haptics.purr() }
                    store.send(.care(.cuddle))
                }
            }
            .onEnded { _ in
                hands.rubbed = 0
                hands.rubLast = nil
                hands.rubDone = false
            }
    }

    /// Lets the plant swing back. Once only: releasing a released lean would
    /// pull it out again.
    private func releaseSun() {
        guard hands.sun != nil else { return }
        hands.lean.release()
        hands.sun = nil
    }

    /// The plant leans after the sun. The scene's own light never moves: it is
    /// the overlay and the wind's transform.
    private func sunDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($isSunning) { _, sunning, _ in sunning = true }
            .onChanged { value in
                hands.sun = value.location
                hands.lean.pull(Double((value.location.x - width / 2) / width) * 0.22)
            }
            .onEnded { value in
                releaseSun()
                guard hypot(value.translation.width, value.translation.height) > 40 else { return }
                tool = nil
                felt += 1
                store.send(.care(.delight))
                say(L10n.nestieSoContent)
            }
    }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    /// Whether this phone has been into the room, after which Today stops
    /// saying where Decorate and the jar went.
    static var nestieVisited: Self { Self[.appStorage("appNestieVisited"), default: false] }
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
            .padding(.horizontal, Metrics.screenPadding)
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

/// A card in the room: paper on the coloured ground, as on Today, and glass on
/// the plain one.
private struct RoomCard: ViewModifier {
    let cornerRadius: CGFloat
    @Shared(.placesInColour) private var inColour: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if inColour {
            content.background(PlacePalette.paper, in: .rect(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content.glassCard()
        }
    }
}

/// Growth, what the house did, and the ways in.
private struct RoomPanel: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.hasCompanion {
                CardFooter(store: store)
                HolidayChip(store: store)
                RoomRecent(store: store)
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))) {
                    way(L10n.companionDecorate, "paintbrush.pointed.fill") { store.send(.decorateTapped) }
                    way(L10n.companionAlbum, "book.closed.fill") { store.send(.albumTapped) }
                    way(L10n.companionHolidays, "calendar") { store.send(.holidaysTapped) }
                }
                #if DEBUG
                Button { store.send(.labTapped) } label: {
                    Label { Text(verbatim: "Lab") } icon: { Image(systemName: "flask.fill") }
                        .frame(minHeight: Metrics.minTapTarget)
                }
                .buttonStyle(.plain)
                #endif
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

    private func way(_ title: LocalizedStringResource, _ symbol: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.accentText)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .oneLineUnlessAccessibility()
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .modifier(RoomCard(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }
}

/// "Raised by the house": the last few things, and whose they were.
private struct RoomRecent: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        if !store.recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.memberCount > 1 ? L10n.nestieRaisedByHouse : L10n.nestieRaisedByYou)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(store.recent, id: \.self) { event in
                    row(event)
                }
            }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(RoomCard(cornerRadius: Metrics.cardRadius))
        }
    }

    private func row(_ event: HouseEvent) -> some View {
        // Who did it, wherever the row knows: a plan has a planner too.
        let person = store.people.first { $0.id == event.by }
        return HStack(spacing: 10) {
            if let person {
                Avatar(user: person, size: 28, viewable: false)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "house.fill")
                    .foregroundStyle(.accentText)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(NestieWords.moment(event.kind, name: person?.name))
                    .font(.subheadline)
                Text(event.at, format: .relative(presentation: .named).locale(L10n.locale))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
