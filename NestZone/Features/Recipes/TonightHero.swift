import SwiftUI

/// Tonight's dinner on a sheet of red paper, the plate large and running off
/// the edge with its steam, and the ways on underneath. Drawn in a place only;
/// the plain look keeps its glass card.
struct TonightHero: View {
    let plan: MealPlan?
    let onOpen: () -> Void
    let onCook: () -> Void
    let onShop: () -> Void
    let onChange: () -> Void
    let onEvent: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Turns of the plate, one for each touch.
    @State private var turns = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.dinnerTonightTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(headline)
                        .displayFont(.title)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(PlacePalette.onFieldDim)
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(PlacePalette.onField)
                .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
                .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 128)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .accessibilityElement(children: .combine)

            if let event = plan?.event {
                Button(action: onEvent) {
                    Label { Text(verbatim: event.title).lineLimit(1) } icon: { Image(systemName: "party.popper") }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PlacePalette.onField)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(Self.deep, in: .capsule)
                        .frame(minHeight: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }

            actions
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            if !typeSize.isAccessibilitySize { plate }
        }
        .background(PlacePalette.redField)
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
    }

    private var plate: some View {
        Group {
            if let name = dishName {
                PlateArt(name: name)
            } else {
                PlateArt(empty: true)
            }
        }
        .frame(width: 184, height: 184)
        .rotationEffect(.degrees(Double(turns) * 72))
        .animation(reduceMotion ? nil : Motion.pop, value: turns)
        .overlay(alignment: .top) {
            if dishName != nil {
                PlateSteam(taps: turns).frame(width: 90, height: 46).offset(y: 10).allowsHitTesting(false)
            }
        }
        .contentShape(.circle)
        .onTapGesture { turns += 1 }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: turns)
        .offset(x: 52, y: -8)
        .accessibilityHidden(true)
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if plan == nil {
                HeroButton(title: L10n.dinnerDecideButton, isMain: true, action: onOpen)
            } else {
                if plan?.recipe != nil {
                    HeroButton(title: L10n.recipesDetailStartCooking, isMain: true, action: onCook)
                    HeroButton(title: L10n.mealsAddMissingShort, isMain: false, action: onShop)
                }
                HeroButton(title: L10n.dinnerChangeButton, isMain: false, action: onChange)
            }
        }
    }

    private var dishName: String? {
        guard let plan else { return nil }
        if let title = plan.recipe?.title ?? plan.title, !title.isEmpty { return title }
        return plan.kind == .out ? nil : plan.headline
    }

    private var headline: String {
        guard let plan else { return String(localized: L10n.dinnerEmptyTitle) }
        return plan.headline ?? String(localized: plan.kind.title)
    }

    private var detail: String {
        guard let plan else { return String(localized: L10n.dinnerEmptySubtitle) }
        var parts: [String] = []
        if let recipe = plan.recipe {
            if let minutes = recipe.totalMinutes { parts.append(String(localized: L10n.recipesCardTimeFormat(minutes))) }
            if let difficulty = recipe.difficulty { parts.append(String(localized: difficulty.title)) }
        } else {
            parts.append(String(localized: plan.kind.title))
        }
        return parts.joined(separator: ", ")
    }

    static let deep = Palette.adaptive("932710", "56180F", "7A1F0C", "451007")
}

private struct HeroButton: View {
    let title: LocalizedStringResource
    let isMain: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(isMain ? Self.ink : PlacePalette.onField)
                .padding(.horizontal, 14)
                .frame(minHeight: Metrics.minTapTarget)
                .background(isMain ? AnyShapeStyle(PlacePalette.onField) : AnyShapeStyle(TonightHero.deep), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
    }

    private static let ink = Palette.adaptive("2A1730", "2A1730", "1A0D1F", "1A0D1F")
}

/// Three wisps over a hot plate: a few seconds of them when the card comes
/// into view and at each touch of the plate, then nothing, so the card rests
/// while the scenery above it moves. Never while the screen is not in front.
struct PlateSteam: View {
    let taps: Int

    @LivePhase private var phase
    @Environment(\.rootOnStage) private var rootOnStage
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = true
    @State private var isSteaming = false

    private struct Burst: Equatable {
        let taps: Int
        let isFront: Bool
    }

    var body: some View {
        let isFront = !reduceMotion && isVisible && $phase.isLive && rootOnStage && scenePhase == .active
        TimelineView(.animation(
            minimumInterval: EffectsBudget.interval(fps: EffectsBudget.shared.saver ? 15 : 30),
            paused: !isSteaming || !isFront
        )) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas(rendersAsynchronously: true) { context, size in
                context.homeSteam(size.width / 2, size.height, time: time, rise: size.height * 0.55, spread: 18, isDark: false)
            }
        }
        // Under Reduce Motion the wisps are a still picture, and stay.
        .opacity(isSteaming || reduceMotion ? 1 : 0)
        .animation(.easeInOut(duration: 0.6), value: isSteaming)
        .task(id: Burst(taps: taps, isFront: isFront)) {
            isSteaming = isFront
            guard isFront else { return }
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            isSteaming = false
        }
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .accessibilityHidden(true)
    }
}
