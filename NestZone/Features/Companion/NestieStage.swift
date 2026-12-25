import ComposableArchitecture
import SwiftUI

/// Nestie's window at the top of Today: the live scene, edge to edge and up
/// under the bar, with its name, its one button and whatever the house just
/// did lying over it.
///
/// The height is handed in and never moves while the scene plays. What changes
/// often (the line from a housemate, the button) is in small views that read
/// their own part, so it does not redraw the picture.
struct NestieStage: View {
    let store: StoreOf<CompanionFeature>
    /// Where the navigation bar ends: the sky runs up under it.
    let safeTop: CGFloat
    /// Sky above the scene for the still sky, when there is nobody to frame.
    let headroom: CGFloat
    /// At the accessibility sizes the name and the button stack and grow, so the
    /// window asks for their height and a picture's worth on top: without it
    /// they covered Nestie from pot to crown.
    @State private var footHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.stageNeededHeight) private var neededHeight

    private static let pictureAtLargeText: CGFloat = 130

    var body: some View {
        ZStack(alignment: .bottom) {
            StagePicture(store: store, headroom: headroom, barFoot: safeTop, foot: footHeight)
            StageFoot(store: store, barFoot: safeTop)
                // Lit like the sky it lies on.
                .environment(\.colorScheme, ColorScheme.ofSky(at: store.clock))
                .padding(.horizontal, Metrics.screenPadding)
                // Clear of the wave that laps over the foot of the window.
                .padding(.bottom, WaveEdge.depth + 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ask(foot: $0) }
        }
        .clipped()
        .onChange(of: typeSize.isAccessibilitySize) { ask(foot: footHeight) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Companion")
    }
}

extension NestieStage {
    /// The invitation asks for itself: with nobody growing there is no picture
    /// to keep clear.
    private func ask(foot: CGFloat) {
        footHeight = foot
        guard store.hasCompanion else { return }
        neededHeight?.wrappedValue = typeSize.isAccessibilitySize ? safeTop + Self.pictureAtLargeText + foot : 0
    }
}

/// The scene, or the sky alone while there is nobody to draw in it. The camera
/// is set from the window's size and her stage, never per frame.
///
/// Today is where she is played with: every touch on the picture is answered,
/// a sideways rub on her strokes (an up and down drag stays the page's), and
/// the care button pours in place. The room is behind her name and "Visit".
private struct StagePicture: View {
    let store: StoreOf<CompanionFeature>
    let headroom: CGFloat
    let barFoot: CGFloat
    let foot: CGFloat
    @State private var rub = CareHands()
    @State private var haptics = CareHaptics()
    @State private var rubbed = 0
    /// False again however a rub stops: the page taking the drag over ends it
    /// without an `onEnded`.
    @GestureState private var isRubbing = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if store.isLoaded, store.hasCompanion, !store.isUnreadable {
            GeometryReader { proxy in
                // A short window has no room for the holiday's chip; the room
                // has it too.
                let showsChip = proxy.size.height >= 360 && store.hasHolidayChip
                let framing = NestieFraming(
                    size: proxy.size, barFoot: barFoot, isPet: store.isPet,
                    showsChip: showsChip, accessibility: typeSize.isAccessibilitySize, foot: foot,
                    subject: NestieSubject.height(species: store.species, isPet: store.isPet, stage: store.stage)
                )
                let scale = max(proxy.size.height - framing.headroom - framing.footroom, 1) / SceneSpace.height
                let ground = CGPoint(
                    x: proxy.size.width / 2 + framing.shift,
                    y: framing.headroom + (store.isPet ? SceneSpace.floor - 6 : SceneSpace.soil) * scale
                )
                CardScene(
                    store: store, covered: store.isRoomOpen || store.isSceneCovered,
                    headroom: framing.headroom, footroom: framing.footroom, clearTop: barFoot, playful: true
                )
                // A wider picture hung from the left edge: its middle, where
                // Nestie stands, moves right without the painters knowing.
                .frame(width: proxy.size.width + framing.shift * 2, height: proxy.size.height)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                .simultaneousGesture(stroke(near: ground, scale: scale))
                .accessibilityAction(named: Text(L10n.nestieVisit)) { store.send(.roomOpened) }
                .overlay { TapPour(store: store, ground: ground) }
                .overlay(alignment: .topLeading) {
                    VisitPill { store.send(.roomOpened) }
                        .environment(\.colorScheme, ColorScheme.ofSky(at: store.clock))
                        .padding(.horizontal, Metrics.screenPadding)
                        .padding(.top, barFoot + 2)
                }
                // Top right, under the bell.
                .overlay(alignment: .topTrailing) {
                    if showsChip {
                        HolidayChip(store: store)
                            .environment(\.colorScheme, ColorScheme.ofSky(at: store.clock))
                            .padding(.horizontal, Metrics.screenPadding)
                            .padding(.top, barFoot + 2)
                    }
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: rubbed)
            .onChange(of: isRubbing) { _, rubbing in
                if !rubbing { rub.forgetRub() }
            }
            .onDisappear { haptics.stop() }
        } else {
            NestieSky(now: store.clock, headroom: headroom)
        }
    }

    /// A rub that begins on her and goes from side to side. The page's own
    /// scroll is not held back: it runs beside this, and only sideways travel
    /// counts.
    private func stroke(near ground: CGPoint, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .updating($isRubbing) { _, rubbing, _ in rubbing = true }
            .onChanged { value in
                guard !store.isUndecided, abs(value.startLocation.x - ground.x) < 100 * scale,
                      value.startLocation.y > ground.y - 240 * scale else { return }
                let across = value.translation
                guard abs(across.width) > abs(across.height) || rub.rubbed > 30 else { return }
                if let last = rub.rubLast { rub.rubbed += abs(value.location.x - last.x) }
                rub.rubLast = value.location
                if rub.rubbed > 120, !rub.rubDone {
                    rub.rubDone = true
                    rubbed += 1
                    if store.species == .kitten { haptics.purr() }
                    store.send(.care(.cuddle))
                }
            }
    }
}

/// The can, the food or the lamp for Today's one tap, there only while it
/// pours.
private struct TapPour: View {
    let store: StoreOf<CompanionFeature>
    let ground: CGPoint
    @State private var hands = CareHands()
    @State private var since: Date?

    var body: some View {
        ZStack {
            if let since {
                CareOverlay(
                    hands: hands, kind: .shower(FeedKit(family: store.careFamily, species: store.species), since: since),
                    ground: ground, isStill: false
                )
            }
        }
        .allowsHitTesting(false)
        .onChange(of: store.careTick) {
            // The room has its own hold; nothing is drawn under it.
            if !store.isRoomOpen { since = .now }
        }
        .task(id: since) {
            guard since != nil else { return }
            do {
                try await Task.sleep(for: .seconds(1.75))
                since = nil
            } catch {}
        }
    }
}

/// The small way into the room, for anybody who now plays with her by tapping.
private struct VisitPill: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Label {
                Text(L10n.nestieVisit)
                    .oneLineUnlessAccessibility()
            } icon: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassControl()
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("NestieVisitPill")
    }
}

extension EnvironmentValues {
    /// Set by whoever sizes the window, so what stands in it can ask for more.
    @Entry var stageNeededHeight: Binding<CGFloat>?
}

/// An empty sill's sky: one still picture.
struct NestieSky: View {
    let now: Date
    let headroom: CGFloat

    var body: some View {
        let hour = Double(Calendar.current.component(.hour, from: now)) + Double(Calendar.current.component(.minute, from: now)) / 60
        Canvas { context, size in
            let scale = max(size.height - headroom, 1) / SceneSpace.height
            var c = context
            c.translateBy(x: 0, y: headroom)
            c.scaleBy(x: scale, y: scale)
            var layout = SceneLayout()
            layout.sky = DecorItem.windowsill.rawValue
            let frame = SceneFrame(
                time: 0, day: SceneFrame.dayness(hour), hour: hour, mood: 1, progress: 1, reduceMotion: true,
                layout: layout, southern: false, headroom: headroom / scale
            )
            let painter = ScenePainter(frame: frame, width: size.width / scale, seed: "sill")
            painter.sky(c)
            painter.backdrop(c)
        }
        .accessibilityHidden(true)
    }
}

/// Along the bottom: who this is on the left, and the one thing to do on the
/// right. With nobody growing, the invitation.
private struct StageFoot: View {
    let store: StoreOf<CompanionFeature>
    let barFoot: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !store.isLoaded {
            EmptyView()
        } else if store.isUnreadable {
            Label { Text(L10n.companionUnreadable) } icon: { Image(systemName: "exclamationmark.triangle") }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassControl()
                .accessibilityIdentifier("CompanionUnreadable")
        } else if !store.hasCompanion {
            StageInvitation(store: store, barFoot: barFoot)
        } else {
            let stacked = typeSize.isAccessibilitySize
            (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 10))) {
                StageNameplate(store: store)
                if !stacked { Spacer(minLength: 0) }
                StageAction(store: store)
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The name and how it is, on glass. It is also the way into the room for
/// anybody who does not tap pictures.
///
/// The second line is where the house speaks: a housemate's paper bird, what
/// happened while the phone was away, or once, where the old controls went.
/// One capsule, so nothing is ever piled over the picture.
private struct StageNameplate: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Shared(.nestieVisited) private var visited: Bool
    @Shared(.nestieStagesSeen) private var stagesSeen: String

    /// A new stage this phone has not seen: it is celebrated in the room.
    private var grew: Bool {
        guard !store.isUndecided, let id = store.current?.id else { return false }
        return StageSeen.toCelebrate(stagesSeen, id: id, stage: store.stage) != nil
    }

    var body: some View {
        Button {
            // An undecided seed shows no news, so there is none to tap.
            if !grew, !store.isUndecided, store.arrival == nil, store.catchUp != nil {
                store.send(.catchUpTapped)
            } else {
                store.send(.roomOpened)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                CardTitle(
                    store: store, font: .system(.headline, design: .rounded), detail: .caption,
                    showsStage: false, showsDetail: store.isUndecided
                )
                if !store.isUndecided { line }
            }
            // Narrow enough to stop short of the pot when the window is
            // short and the two share a row.
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 156, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassControl()
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityHint(Text(L10n.nestieVisit))
        .accessibilityIdentifier("NestieVisit")
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.arrival)
        .animation(Motion.fade, value: store.catchUp)
        // A companion this phone has never seen is only noted.
        .onChange(of: store.current?.id, initial: true) { _, id in
            guard let id, !store.isUndecided, StageSeen.read(stagesSeen, id: id) == nil else { return }
            $stagesSeen.withLock { $0 = StageSeen.write(store.stage, id: id, into: $0) }
        }
    }

    @ViewBuilder
    private var line: some View {
        if grew {
            Label { Text(L10n.nestieGrewNew(store.name ?? store.species.map { String(localized: $0.title) } ?? "")) } icon: {
                Image(systemName: "sparkles")
            }
            .font(.caption.weight(.bold))
            .fixedSize(horizontal: false, vertical: true)
        } else if let arrival = store.arrival {
            ArrivalWords(arrival: arrival, person: store.people.first { $0.id == arrival.by })
                .id(arrival.id)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        } else if let news = store.catchUp {
            CatchUpWords(news: news, people: news.people.compactMap { id in store.people.first { $0.id == id } })
                .transition(.opacity)
                .task {
                    do {
                        try await Task.sleep(for: .seconds(8))
                        store.send(.catchUpHidden)
                    } catch {}
                }
        } else if !visited {
            Text(L10n.nestieMovedHint)
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            CardMoodLine(store: store, font: .caption)
        }
    }
}

/// Water (or food, or warmth); the ceremony once it is ready; the vote or the
/// pick while the house has not chosen what this is.
private struct StageAction: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.theme) private var theme

    var body: some View {
        if store.isUndecided {
            let voting = store.vote?.isOpen == true
            if store.isOpeningVote {
                Image(systemName: "hourglass")
                    .padding(10)
                    .glassControl()
                    .accessibilityLabel(Text(L10n.voteOpening))
            } else if voting || store.vote?.winner == nil {
                prominent(voting ? L10n.voteVote : L10n.companionChoose, voting ? "hand.raised.fill" : "sparkles") {
                    store.send(voting ? .voteTapped : .chooseTapped)
                }
            } else {
                // Chosen, the push on its way: water is all it asks.
                CareButton(store: store)
            }
        } else if store.isReady {
            prominent(L10n.companionCelebrate, "party.popper.fill") { store.send(.celebrateTapped) }
                .accessibilityIdentifier("CompanionCelebrate")
        } else {
            CareButton(store: store)
        }
    }

    private func prominent(_ title: LocalizedStringResource, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title).oneLineUnlessAccessibility() } icon: { Image(systemName: symbol) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.onAccent)
        }
        .buttonStyle(.glassProminent)
        .tint(theme.accentFill)
    }
}

/// An empty sill, with the offer to fill it, or to put the window away.
private struct StageInvitation: View {
    let store: StoreOf<CompanionFeature>
    let barFoot: CGFloat
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.stageNeededHeight) private var neededHeight
    @Shared(.nestieSizes) private var sizes: NestieSizes

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.nestieWantsToGrow)
                    .font(.system(.headline, design: .rounded))
                Text(store.memberCount > 1 ? L10n.nestieInviteBody : L10n.nestieInviteBodyAlone)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { store.send(.chooseTapped) } label: {
                    Text(L10n.nestiePickOne)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.onAccent)
                }
                .buttonStyle(.glassProminent)
                .tint(theme.accentFill)
                .accessibilityIdentifier("CompanionChoose")
                Button {
                    $sizes.withLock { $0[store.homeID] = .small }
                } label: {
                    Text(L10n.nestieNotNow)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        // At the accessibility sizes the offer is taller than a short window:
        // ask Today for the room, under the bar and over the wave.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            neededHeight?.wrappedValue = typeSize.isAccessibilitySize ? barFoot + height + WaveEdge.depth + 14 : 0
        }
        .onDisappear { neededHeight?.wrappedValue = 0 }
    }
}

/// The room's two lines from the house: the paper bird, and what happened
/// while this phone was away. Today's window says the same inside its
/// nameplate.
struct HouseNews: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            if let arrival = store.arrival {
                ArrivalWords(arrival: arrival, person: store.people.first { $0.id == arrival.by })
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassControl()
                    .id(arrival.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else if let news = store.catchUp {
                Button { store.send(.catchUpTapped) } label: {
                    CatchUpWords(news: news, people: news.people.compactMap { id in store.people.first { $0.id == id } })
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassControl()
                }
                .buttonStyle(.pressable)
                .transition(.opacity)
                .task {
                    do {
                        try await Task.sleep(for: .seconds(8))
                        store.send(.catchUpHidden)
                    } catch {}
                }
            }
        }
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.arrival)
        .animation(Motion.fade, value: store.catchUp)
    }
}

/// A paper bird, who sent it, and what they did.
private struct ArrivalWords: View {
    let arrival: HouseArrival
    let person: User?

    var body: some View {
        HStack(spacing: 6) {
            PaperBird(flight: arrival.id)
            if let person {
                Avatar(user: person, size: 20, viewable: false)
                    .accessibilityHidden(true)
            }
            Text(words)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .onAppear { AccessibilityNotification.Announcement(String(localized: words)).post() }
    }

    private var words: LocalizedStringResource {
        NestieWords.moment(arrival.kind, name: person?.name, count: arrival.count)
    }
}

private struct CatchUpWords: View {
    let news: CatchUp
    let people: [User]

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: -6) {
                ForEach(people) { Avatar(user: $0, size: 20, viewable: false) }
            }
            .accessibilityHidden(true)
            Text(news.count == 1 ? L10n.nestieWhileOutOne : L10n.nestieWhileOut(news.count))
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The words for something a household did. The rows carry no titles, so the
/// lines say what kind of thing it was and no more.
enum NestieWords {
    static func moment(_ kind: CompanionPayload.Recent.Kind, name: String?, count: Int = 1) -> LocalizedStringResource {
        let named = name != nil
        let name = name ?? String(localized: L10n.calendarSomeone)
        if count > 1, kind == .chore || kind == .fix { return L10n.nestieMomentThings(name, count) }
        return switch kind {
        case .chore: L10n.nestieMomentChore(name)
        case .purchase: L10n.nestieMomentShop(name)
        case .fix: L10n.nestieMomentFix(name)
        case .care, .other: L10n.nestieMomentCare(name)
        case .dinner: named ? L10n.nestieMomentDinnerBy(name) : L10n.nestieMomentDinner
        case .event: named ? L10n.nestieMomentEventBy(name) : L10n.nestieMomentEvent
        case .movie: named ? L10n.nestieMomentMovieBy(name) : L10n.nestieMomentMovie
        }
    }
}

/// Nestie's face, still, for the bar and the dock: the portrait drawn large
/// and cut to a circle round the head.
struct NestieFace: View {
    let store: StoreOf<CompanionFeature>
    let side: CGFloat

    var body: some View {
        if let look = store.look {
            let tall = side * 2.1
            ScenePortrait(
                companion: look, progress: store.progress, mood: .content, stage: store.stage,
                now: store.clock, colourway: look.colour ?? 0
            )
            .frame(width: tall, height: tall)
            .offset(y: tall * (0.5 - (look.species.isPet ? 0.77 : 0.58)))
            .frame(width: side, height: side)
            .clipShape(.circle)
        } else {
            // Nobody to show yet: keep the place and draw nothing.
            Color.clear.frame(width: side, height: side)
        }
    }
}
