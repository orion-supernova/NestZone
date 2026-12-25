import ComposableArchitecture
import SwiftUI

// The pieces Nestie's window on Today and its room are built from: the live
// scene, the name, the growth bar, the jar, the holiday chip and the one care
// button. Each reads only what it draws.

// MARK: - The card's parts

/// The scene: the plant or pet, its sky and what is put out. Reads what it
/// draws and nothing else.
struct CardScene: View {
    let store: StoreOf<CompanionFeature>
    var compact = false
    let covered: Bool
    var headroom: CGFloat = 0
    var footroom: CGFloat = 0
    var clearTop: CGFloat?
    var hand: HandLean?
    /// The watering can is in somebody's hand, so it is not on the sill.
    var isCanLifted = false
    /// Every touch is answered (`ScenePlay`).
    var playful = false
    var onVisitor: (() -> Void)?

    /// False while this tab is not in front of a person: the scene then holds
    /// still and draws nothing.
    @Environment(\.rootOnStage) private var rootOnStage

    var body: some View {
        if let look = store.look {
            CompanionScene(
                companion: look, progress: store.progress, mood: store.mood, stage: store.stage,
                layout: store.visibleLayout.lifting(isCanLifted), southern: store.southern, now: store.clock,
                choreTick: store.choreTick, careTick: store.careTick, compact: compact,
                paused: covered || !rootOnStage,
                colourway: look.colour ?? 0, headroom: headroom, footroom: footroom, clearTop: clearTop,
                reaction: store.reaction, visits: store.visits, hand: hand,
                playful: playful, onVisitor: onVisitor
            )
            .accessibilityElement()
            .accessibilityLabel(store.isUndecided ? Text(L10n.voteSeedTitle) : Text(L10n.companionSceneLabel(
                String(localized: look.species.title),
                String(localized: stageTitle),
                Int((store.progress * 100).rounded()),
                String(localized: store.mood.title(isPet: store.isPet))
            )))
            // No hint: tapping the picture is only play. The care that counts
            // is the Water / Pet button, which VoiceOver finds itself.
        }
    }

    private var stageTitle: LocalizedStringResource {
        CompanionMath.stageTitle(store.stage, isPet: store.isPet, isReady: store.isReady, potted: store.isPotted, species: store.species)
    }
}

/// "Magnolia", and under it how it is: "content · day 29". On the strip the
/// stage stays in the line ("Sapling · content · day 4"), because the strip
/// has no track to say it.
struct CardTitle: View {
    let store: StoreOf<CompanionFeature>
    let font: Font
    let detail: Font
    var showsStage = true
    /// False where the caller writes its own second line under the name.
    var showsDetail = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            CardName(store: store)
                .font(font)
            if showsDetail {
                if showsStage || store.isUndecided {
                    Text(subtitle)
                        .font(detail)
                        .foregroundStyle(.secondaryText)
                        .contentTransition(.numericText())
                        .oneLineUnlessAccessibility()
                } else {
                    CardMoodLine(store: store, font: detail)
                }
            }
        }
    }

    /// A glyph for how the house has been, so the word is not the only way
    /// to read it.
    static func symbol(_ mood: Mood) -> String {
        switch mood {
        case .bright: "sun.max.fill"
        case .content: "face.smiling"
        case .thirsty: "drop.fill"
        case .dozing: "moon.zzz.fill"
        }
    }

    private var subtitle: String {
        if store.isUndecided {
            return [String(localized: L10n.voteSeedSubtitle), String(localized: L10n.companionDay(store.day))]
                .joined(separator: " · ")
        }
        return [String(localized: CompanionMath.stageTitle(store.stage, isPet: store.isPet, isReady: store.isReady, potted: store.isPotted, species: store.species)),
         String(localized: store.mood.title(isPet: store.isPet)),
         String(localized: L10n.companionDay(store.day))].joined(separator: " · ")
    }
}

/// What it is called: the house's name for it, else what it is, else a seed
/// while the house has not chosen. The caller sets the face.
struct CardName: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        if let name = store.name {
            Text(verbatim: name)
                .oneLineUnlessAccessibility()
        } else if let species = store.species {
            (store.colour.map { Text(L10n.companionColoured(String(localized: species.title), String(localized: species.colourName($0)))) } ?? Text(species.title))
                .oneLineUnlessAccessibility()
        } else if store.isUndecided {
            // The house has not chosen: it is a seed, whatever the vote
            // lists first.
            Text(L10n.voteSeedTitle)
                .oneLineUnlessAccessibility()
        }
    }
}

/// "thirsty · day 34", with a glyph for the mood.
struct CardMoodLine: View {
    let store: StoreOf<CompanionFeature>
    let font: Font

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: CardTitle.symbol(store.mood))
                .foregroundStyle(.accentText)
                .accessibilityHidden(true)
            Text(verbatim: "\(String(localized: store.mood.title(isPet: store.isPet))) · \(String(localized: L10n.companionDay(store.day)))")
                .foregroundStyle(.secondaryText)
                .contentTransition(.numericText())
        }
        .font(font)
        .oneLineUnlessAccessibility()
    }
}

/// The growth bar, or — while the house has not chosen what this is — its vote.
struct CardFooter: View {
    let store: StoreOf<CompanionFeature>

    var body: some View {
        if store.isUndecided {
            CardVote(store: store)
        } else {
            CardProgress(store: store)
        }
    }
}

/// The stage track, or the way to the ceremony once it is ready.
struct CardProgress: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if store.isReady {
                Button { store.send(.celebrateTapped) } label: {
                    Label { Text(L10n.companionCelebrate).oneLineUnlessAccessibility() } icon: { Image(systemName: "party.popper.fill") }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.onAccent)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(theme.accentFill)
                .accessibilityIdentifier("CompanionCelebrate")
            } else {
                bar
            }
        }
        .animation(Motion.spring, value: store.isReady)
    }

    /// The stages as a row of segments: the ones behind are filled, the one
    /// it is in fills with the way to the next, and the word under it names
    /// where it is and what comes after.
    private var bar: some View {
        let isPet = store.isPet
        let count = CompanionMath.stageCount(isPet: isPet)
        let share = CompanionMath.nextStageShare(progress: store.progress, isPet: isPet)
        let current = min(store.stage, count - 1)
        let next = min(store.stage + 1, count)
        let name = CompanionMath.stageTitle(
            store.stage, isPet: isPet, isReady: false, potted: store.isPotted, species: store.species
        )
        let upcoming = caption(next: next, isPet: isPet, potted: store.isPotted, species: store.species)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { index in
                    StageSegment(
                        fill: index < current ? 1 : index == current ? share : 0,
                        fillStyle: theme.accent
                    )
                }
            }
            .frame(height: 6)
            .animation(reduceMotion ? nil : Motion.arrive, value: share)
            .animation(reduceMotion ? nil : Motion.arrive, value: current)
            HStack(spacing: 8) {
                Text(name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .oneLineUnlessAccessibility()
                Spacer(minLength: 0)
                Text(upcoming)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .oneLineUnlessAccessibility()
            }
        }
        // One sentence for VoiceOver: where it is, and what is next.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.companionStageOf(String(localized: name), current + 1, count)))
        .accessibilityValue(Text(upcoming))
    }

    /// What comes next — or, when the points are all there and only the days
    /// are not, when it will be ready (the server's `readyAt`).
    private func caption(next: Int, isPet: Bool, potted: Bool, species: Species?) -> LocalizedStringResource {
        if let current = store.current, current.pointsReady, !current.isReady, let readyAt = current.readyAt {
            return L10n.companionReadyOn(readyAt.formatted(Date.FormatStyle().day().month(.abbreviated).locale(L10n.locale)))
        }
        return L10n.companionNext(String(localized: CompanionMath.stageTitle(
            next, isPet: isPet, isReady: next >= CompanionMath.stageCount(isPet: isPet), potted: potted, species: species
        )))
    }
}

/// One stage of the track: an inset capsule with the accent growing across it.
/// The fill is a transform of a solid shape, so easing it costs no layout.
private struct StageSegment: View {
    let fill: Double
    let fillStyle: Color

    var body: some View {
        Capsule()
            .fill(Palette.inset)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(fillStyle)
                    .scaleEffect(x: max(fill, 0), anchor: .leading)
                    .opacity(fill > 0 ? 1 : 0)
            }
            .clipShape(.capsule)
    }
}

/// The house jar — Leaves and Sparkles side by side — with a "+10" that
/// drops into it when it is paid. It opens the shop.
struct CardJar: View {
    let store: StoreOf<CompanionFeature>
    let covered: Bool

    var body: some View {
        let jar = store.jar
        Button { store.send(.shopTapped) } label: {
            // A quiet pill with a chevron: it reads as a way in, and does not
            // compete with the name beside it.
            HStack(spacing: 6) {
                JarAmounts(leaves: jar.leaves, sparkles: jar.sparkles, opensStore: false)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    // Neutral: the pill is already tappable by its shape, and
                    // an accent chevron made it the loudest thing on the card.
                    .foregroundStyle(Palette.accessory)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            // Glass: it lies on the sky, night or noon.
            .glassControl()
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .overlay(alignment: .top) {
            // Under a sheet nobody would see it land; it waits for nothing.
            if let pay = store.lastPay, !covered {
                payment(pay.coins)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Palette.successText)
                    .fixedSize()
                    .phaseAnimator([0, 1, 2], trigger: pay.id) { content, phase in
                        // Earnings drop into the jar: they show above it, then
                        // fall in. Rising away from it read as money leaving.
                        content
                            .offset(y: phase == 2 ? 0 : -24)
                            .opacity(phase == 1 ? 1 : 0)
                    } animation: { phase in
                        switch phase {
                        case 1: .easeOut(duration: 0.2)
                        case 2: .spring(duration: 0.35, bounce: 0).delay(0.4)
                        default: nil
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .animation(Motion.spring, value: jar.leaves)
        .animation(Motion.spring, value: jar.sparkles)
        .accessibilityLabel(Text(L10n.companionJar))
        .accessibilityValue(Text(L10n.companionJarBoth(jar.leaves, jar.sparkles)))
        .accessibilityHint(Text(L10n.companionJarHint))
        .accessibilityIdentifier("CardJar")
    }

    /// "+10 [leaf]  +5 [sparkle]", leaving out a currency that wasn't paid: a
    /// top-up of Sparkles is not "+0" Leaves.
    private func payment(_ coins: Coins) -> some View {
        HStack(spacing: 8) {
            if coins.leaves != 0 {
                HStack(spacing: 2) { Text(L10n.companionPay(coins.leaves)); Image(systemName: Amount.Currency.leaves.symbol).foregroundStyle(Palette.leaf) }
            }
            if coins.sparkles != 0 {
                HStack(spacing: 2) { Text(L10n.companionPay(coins.sparkles)); Image(systemName: Amount.Currency.sparkles.symbol).foregroundStyle(Palette.sparkle) }
            }
        }
    }
}

/// Today's holiday: an offer to put its things out, or just its name once
/// they are.
struct HolidayChip: View {
    let store: StoreOf<CompanionFeature>
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        if let holiday = store.holidayToDress {
            Button { store.send(.dressTapped(holiday.id), animation: Motion.celebrate) } label: {
                (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))) {
                    Text(verbatim: "\(holiday.symbol) \(String(localized: holiday.id.title))")
                        .lineLimit(large ? nil : 1)
                        .truncationMode(.tail)
                    // On a fill of its own: the accent as text on glass over a night
                    // sky was nearly unreadable; this reads at 4.5:1 in every sky.
                    Text(L10n.companionDecorate)
                        .foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(theme.accentFill, in: .capsule)
                        .fixedSize()
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, large ? 18 : 10)
                .padding(.vertical, large ? 12 : 7)
                .glassControl()
                .frame(minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else if let holiday = store.activeHolidays.first {
            Text(verbatim: "\(holiday.symbol) \(String(localized: holiday.id.title))")
                .font(.caption.weight(.semibold))
                .lineLimit(large ? nil : 1)
                .truncationMode(.tail)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .glassControl()
        }
    }
}

/// Water for a plant, a pet for a pet. Counts once a day per person; every
/// tap still gets a reaction.
/// Every tap answers: the drop (or heart) bounces, a little one rises out
/// of the button, and the tap is felt a touch harder the more of them come
/// in a row. Today's care, once given, is a small check drawn on the
/// glyph — the glyph itself stays, so the button keeps answering.
struct CareButton: View {
    let store: StoreOf<CompanionFeature>
    var small = false

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Taps on Water in a row, for a reaction that grows with them.
    @State private var careCombo = 0
    @State private var lastCare = Date.distantPast

    var body: some View {
        let family = store.careFamily
        let symbol = family.symbol(.nourish)
        let cared = store.caredToday
        Button {
            let now = Date()
            careCombo = now.timeIntervalSince(lastCare) < 1.2 ? careCombo + 1 : 1
            lastCare = now
            store.send(.careTapped)
        } label: {
            Label {
                Text(family.title(.nourish))
                    .fixedSize()
            } icon: {
                Image(systemName: symbol)
                    .symbolEffect(.bounce.down.byLayer, value: reduceMotion ? 0 : store.careTick)
                    .overlay(alignment: .bottomTrailing) {
                        if cared {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: small ? 8 : 10, weight: .bold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Palette.success)
                                .offset(x: 4, y: 3)
                                .transition(.symbolEffect(.drawOn))
                        }
                    }
            }
            .font((small ? Font.caption : .subheadline).weight(.semibold))
            .padding(.horizontal, small ? 10 : 12)
            .padding(.vertical, small ? 6 : 8)
            .glassControl(tinted: cared ? nil : theme.accent.opacity(0.35))
            .overlay(alignment: .top) { CareRise(symbol: symbol, tick: store.careTick) }
            .animation(Motion.pop, value: cared)
            // The glass is smaller than a finger: the hit area is not.
            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(PressableButtonStyle(scale: 0.92))
        .sensoryFeedback(.impact(weight: .light, intensity: min(0.5 + 0.12 * Double(careCombo), 1)), trigger: store.careTick)
        .accessibilityHint(Text(L10n.companionCareHint))
        // The small check on the glyph is a picture; this is its word.
        .accessibilityValue(cared ? Text(L10n.companionCareDone) : Text(verbatim: ""))
        .accessibilityIdentifier("CompanionCare")
    }
}

/// A little drop (or heart) rising out of the Water button with each tap and
/// fading as it goes. One per tap; never under Reduce Motion.
private struct CareRise: View {
    let symbol: String
    let tick: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, tick > 0 {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(symbol == "drop.fill" ? SceneInk.water : SceneInk.heart)
                .phaseAnimator([0.0, 1.0], trigger: tick) { content, phase in
                    content
                        .offset(y: -18 * phase)
                        .opacity(phase == 0 ? 0 : 1 - phase * 0.9)
                        .scaleEffect(1 - 0.3 * phase)
                } animation: { phase in
                    phase == 1 ? .easeOut(duration: 0.6) : nil
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
