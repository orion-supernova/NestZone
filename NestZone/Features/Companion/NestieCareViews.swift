import ComposableArchitecture
import SwiftUI

/// The three ways to care, as tiles with a liquid in each that stands at how
/// long it has been, and the card a chosen one turns into. Water (or food, or
/// warmth) is held; light is a sun carried through a day; play is catching a
/// toy; a stroke is rubbed on the picture. Each has a one-tap twin, which is
/// what VoiceOver, Switch Control and Voice Control reach.

/// The fixed inks of the tiles: paper colours, light in both modes, so the
/// writing on them is always the same dark.
enum CareInk {
    static let text = Ink.color(0x2A1730)

    static func pale(_ act: CareAct) -> Color {
        switch act {
        case .nourish: paleBlue
        case .delight: paleSun
        case .cuddle: paleRose
        }
    }

    static func liquid(_ act: CareAct) -> Color {
        switch act {
        case .nourish: blue
        case .delight: sun
        case .cuddle: rose
        }
    }

    private static let paleBlue = Ink.color(0xD8E9F8), blue = Ink.color(0x8FBDEB)
    private static let paleSun = Ink.color(0xFFEBB8), sun = Ink.color(0xF2C24A)
    private static let paleRose = Ink.color(0xFBD3C6), rose = Ink.color(0xF09A80)
}

/// Liquid up to `level`, with a surface that sloshes when `phase` is animated.
private struct Liquid: Shape {
    var level: Double
    var phase: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, phase) }
        set { level = newValue.first; phase = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let top = rect.maxY - rect.height * min(max(level, 0), 1)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...16 {
            let k = Double(step) / 16
            path.addLine(to: CGPoint(x: rect.minX + rect.width * k, y: top + sin(k * .pi * 3 + phase) * 4))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct CareTiles: View {
    let store: StoreOf<CompanionFeature>
    let choose: (CareAct) -> Void
    let quick: (CareAct) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let family = store.careFamily
        let acts = store.isUndecided ? [CareAct.nourish] : CareAct.allCases
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))) {
            ForEach(acts, id: \.self) { act in
                CareTile(
                    title: family.title(act), symbol: family.symbol(act), act: act,
                    level: CareLevel.level(act, companion: store.current, now: store.clock),
                    hint: oneTap(act, family: family)
                ) {
                    choose(act)
                } quick: {
                    quick(act)
                }
            }
        }
    }

    private func oneTap(_ act: CareAct, family: CareFamily) -> LocalizedStringResource {
        switch (act, family) {
        case (.nourish, _): family.justFeed
        case (.delight, .plant): L10n.nestieJustLight
        case (.delight, .pet): L10n.nestieJustPlay
        case (.delight, .egg): L10n.nestieJustSing
        case (.cuddle, _): L10n.nestieTapToStroke
        }
    }
}

private struct CareTile: View {
    let title: LocalizedStringResource
    let symbol: String
    let act: CareAct
    let level: Double
    let hint: LocalizedStringResource
    let choose: () -> Void
    let quick: () -> Void

    @State private var shown = 0.0
    @State private var phase = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            slosh()
            choose()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.title2.weight(.semibold))
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .oneLineUnlessAccessibility()
            }
            .foregroundStyle(CareInk.text)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background {
                ZStack {
                    CareInk.pale(act)
                    Liquid(level: shown, phase: phase).fill(CareInk.liquid(act))
                }
            }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(.pressable)
        .onAppear { slosh() }
        .onChange(of: level) { slosh() }
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(level.formatted(.percent.precision(.fractionLength(0)).locale(L10n.locale))))
        .accessibilityAction(named: Text(hint), quick)
        .accessibilityIdentifier("CareTile.\(act.rawValue)")
    }

    private func slosh() {
        guard !reduceMotion else {
            shown = level
            return
        }
        withAnimation(.spring(duration: 1.1, bounce: 0.35)) {
            shown = level
            phase += .pi * 2
        }
    }
}

/// The chosen care's tool, with its one-tap twin and a way back.
struct CareToolCard: View {
    let store: StoreOf<CompanionFeature>
    let act: CareAct
    let hands: CareHands
    @Binding var sun: Double
    /// How far the stroke bar has filled, 0 to 1.
    let stroked: Double
    /// Catches of the toy, or notes sung, out of three.
    let caught: Int
    let startedPour: () -> Void
    let finishedPour: () -> Void
    let movedSun: () -> Void
    let setSun: () -> Void
    let stroke: () -> Void
    let quick: () -> Void
    let done: () -> Void

    var body: some View {
        let family = store.careFamily
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title(family))
                    .displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { done() } label: {
                    Text(L10n.commonDone)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.accentText)
                        .frame(minHeight: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityIdentifier("CareDone")
            }
            switch act {
            case .nourish:
                PourTool(family: family, hands: hands, started: startedPour, finished: finishedPour, oneTap: quick)
                twin(family.justFeed)
            case .delight:
                if family == .plant {
                    sunTool
                    twin(L10n.nestieJustLight)
                } else {
                    pips
                    twin(family == .egg ? L10n.nestieJustSing : L10n.nestieJustPlay)
                }
            case .cuddle:
                Capsule()
                    .fill(Palette.inset)
                    .frame(height: 16)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(CareInk.liquid(.cuddle))
                            .scaleEffect(x: min(stroked, 1), anchor: .leading)
                    }
                    .clipShape(.capsule)
                    .accessibilityHidden(true)
                Button { stroke() } label: {
                    Text(L10n.nestieTapToStroke)
                        .font(.body.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.inset, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.pressableQuiet)
                .accessibilityIdentifier("CareStroke")
            }
        }
    }

    private func title(_ family: CareFamily) -> LocalizedStringResource {
        switch (act, family) {
        case (.nourish, .plant): L10n.nestieStopGreen
        case (.nourish, .pet): L10n.nestieDinnerTime
        case (.nourish, .egg):
            FeedKit(family: family, species: store.species) == .bottle ? L10n.nestieWarmMilk : L10n.nestieKeepWarm
        case (.delight, .plant): L10n.nestieMoveSun
        case (.delight, .pet): L10n.nestieCatchThree
        case (.delight, .egg): L10n.nestieSingThree
        case (.cuddle, _): L10n.nestieStrokeTitle
        }
    }

    private func twin(_ words: LocalizedStringResource) -> some View {
        Button { quick() } label: {
            Text(words)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.accentText)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var sunTool: some View {
        ZStack {
            Capsule()
                .fill(CareSky.track)
                .frame(height: 16)
            // Where the light is just right.
            GeometryReader { proxy in
                let width = proxy.size.width
                Capsule()
                    .strokeBorder(Color.yellow, lineWidth: 3)
                    .frame(width: width * (CareSky.sweet.upperBound - CareSky.sweet.lowerBound), height: 24)
                    .position(x: width * (CareSky.sweet.lowerBound + CareSky.sweet.upperBound) / 2, y: proxy.size.height / 2)
            }
            .frame(height: 28)
            .accessibilityHidden(true)
            Slider(value: $sun, in: 0...1) { Text(L10n.nestieMoveSun) }
                .tint(.clear)
                .onChange(of: sun) { movedSun() }
                .accessibilityIdentifier("CareSun")
        }
        PrimaryButton(L10n.nestieFeelsRight, symbol: "sun.max.fill", action: setSun)
    }

    private var pips: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index < caught ? CareInk.liquid(.cuddle) : Palette.inset)
                    .frame(height: 16)
            }
        }
        .animation(Motion.pop, value: caught)
        .accessibilityElement()
        .accessibilityValue(Text(verbatim: "\(caught)/3"))
    }
}

/// The meter with its green zone, and the button held to fill it.
private struct PourTool: View {
    let family: CareFamily
    let hands: CareHands
    let started: () -> Void
    let finished: () -> Void
    let oneTap: () -> Void

    @GestureState private var isHeld = false
    /// The same as `isHeld`, kept so the meter knows to run.
    @State private var isRunning = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes there is no hold: a swipe starting on the
        // button would pour.
        if !typeSize.isAccessibilitySize {
            TimelineView(.animation(minimumInterval: EffectsBudget.interval(fps: 30), paused: !isRunning)) { timeline in
                let held = hands.pourStart.map { timeline.date.timeIntervalSince($0) } ?? 0
                let fill = min(held / PourOutcome.full, 1)
                Canvas { context, size in
                    let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
                    context.fill(track, with: .color(Palette.inset))
                    var inside = context
                    inside.clip(to: track)
                    let low = PourOutcome.sweet.lowerBound / PourOutcome.full
                    let high = PourOutcome.sweet.upperBound / PourOutcome.full
                    inside.fill(Path(CGRect(x: size.width * low, y: 0, width: size.width * (high - low), height: size.height)),
                                with: .color(Palette.success.opacity(0.35)))
                    if fill > 0 {
                        inside.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: max(size.width * fill, size.height), height: size.height),
                                         cornerRadius: size.height / 2), with: .color(CareInk.liquid(.nourish)))
                    }
                }
            }
            .frame(height: 28)
            .accessibilityHidden(true)
        }
        if typeSize.isAccessibilitySize {
            PrimaryButton(family.title(.nourish), symbol: family.symbol(.nourish), action: oneTap)
                .accessibilityIdentifier("NestiePour")
        } else {
            holdable
        }
    }

    private var holdable: some View {
        Label {
            Text(isRunning ? L10n.nestieLetGo : family.holdTitle)
        } icon: {
            Image(systemName: family.symbol(.nourish))
        }
        .font(.body.weight(.bold))
        .foregroundStyle(.onAccent)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(theme.accentFill, in: .capsule)
        .scaleEffect(isHeld && !reduceMotion ? 0.97 : 1)
        .animation(Motion.release, value: isHeld)
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isHeld) { _, held, _ in held = true }
                .onEnded { _ in finished() }
        )
        .onChange(of: isHeld) { _, held in
            isRunning = held
            if held {
                started()
            } else {
                // A gesture the system cancels never ends: after the ending has
                // had its turn, finish whatever is left.
                Task { @MainActor in if hands.pourStart != nil { finished() } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(family.title(.nourish)))
        .accessibilityAction { oneTap() }
        .accessibilityIdentifier("NestiePour")
    }
}

/// A ball for a pet to chase, or a note to sing to an egg: three catches make
/// the play.
struct CareToy: View {
    let symbol: String
    let ground: CGPoint
    let caught: () -> Void

    @State private var place = 0
    @State private var hits = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let spots: [CGPoint] = [
            CGPoint(x: ground.x + 104, y: ground.y - 24), CGPoint(x: ground.x - 108, y: ground.y - 80),
            CGPoint(x: ground.x + 92, y: ground.y - 140),
        ]
        Button {
            hits += 1
            caught()
            withAnimation(reduceMotion ? nil : Motion.pop) { place = (place + 1) % spots.count }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 36))
                .foregroundStyle(SceneInk.heart)
                .symbolEffect(.bounce, value: reduceMotion ? 0 : hits)
                .frame(width: 60, height: 60)
                .contentShape(.circle)
        }
        .buttonStyle(.pressableQuiet)
        .position(spots[place])
        .sensoryFeedback(.impact(weight: .light), trigger: hits)
        // The card's button plays too; this is the picture's.
        .accessibilityHidden(true)
    }
}

/// Hearts, drops or suns going up after a care. One flight per care, each on
/// its own: a second never restarts the first.
struct FlyUp: View {
    struct Flight: Identifiable, Equatable {
        var id: Int
        var symbol: String
        var act: CareAct
    }

    let flight: Flight
    let ground: CGPoint
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spread: [(x: CGFloat, y: CGFloat, delay: Double)] = [
        (-96, 60, 0), (-54, 130, 0.12), (6, 170, 0.05), (62, 128, 0.2), (100, 66, 0.1), (-10, 100, 0.28),
    ]

    var body: some View {
        if !reduceMotion {
            ForEach(Self.spread.indices, id: \.self) { index in
                let place = Self.spread[index]
                Image(systemName: flight.symbol)
                    .font(.title2)
                    .foregroundStyle(CareInk.liquid(flight.act))
                    .shadow(color: .white.opacity(0.8), radius: 1)
                    .scaleEffect(up ? 1 : 0.5)
                    .opacity(up ? 0 : 1)
                    .position(x: ground.x + place.x, y: ground.y - (up ? place.y + 90 : place.y * 0.2 + 30))
                    .animation(.easeOut(duration: 1.4).delay(place.delay), value: up)
            }
            .onAppear { up = true }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
