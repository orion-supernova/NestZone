import SwiftUI

/// What one page of the tour is dressed in: its own hue, the soft wash of it
/// that sits behind the page, and the glow that stands behind its picture.
/// Every piece is built once, here, from `Palette`, so a page's `body` never
/// makes a colour or a gradient.
struct OnboardingStyle {
    let tint: Color
    /// The hue at a whisper: icon tiles, the eyebrow's pill, a selected tile.
    let soft: Color
    /// The wash over the top of the screen while this page is the one on show.
    let wash: LinearGradient
    /// A round glow behind the hero, so the cards float in front of something.
    let glow: RadialGradient

    init(_ tint: Color) {
        self.tint = tint
        soft = tint.opacity(0.16)
        wash = LinearGradient(
            colors: [tint.opacity(0.26), tint.opacity(0.08), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        glow = RadialGradient(
            colors: [tint.opacity(0.30), tint.opacity(0.10), .clear],
            center: .center,
            startRadius: 0,
            endRadius: 150
        )
    }

    static let violet = OnboardingStyle(Palette.violet)
    static let cyan = OnboardingStyle(Palette.cyan)
    static let blue = OnboardingStyle(Palette.oceanBlue)
    static let pink = OnboardingStyle(Palette.hotPink)
    static let amber = OnboardingStyle(Palette.amber)
    static let mint = OnboardingStyle(Palette.mint)
    static let green = OnboardingStyle(Palette.emerald)
}

extension Palette {
    /// The shadow under a floating hero card: what lifts it off the wash.
    static let heroShadow = Color.black.opacity(0.16)
    /// The ring round a face, so overlapping faces read as separate people.
    static let faceRing = Color(.systemBackground)
    /// The top edge of a filled card catching the light.
    static let sheenTop = LinearGradient(
        colors: [.white.opacity(0.22), .white.opacity(0)],
        startPoint: .top,
        endPoint: .center
    )
}

extension OnboardingFeature.Page {
    var style: OnboardingStyle {
        switch self {
        case .welcome: .violet
        case .household: .cyan
        case .lists: .blue
        case .plans: .pink
        case .house: .amber
        case .nestie: .mint
        case .start: .violet
        case .done: .green
        }
    }

    var eyebrow: LocalizedStringResource {
        switch self {
        case .welcome: L10n.onboardingEyebrowWelcome
        case .household: L10n.onboardingEyebrowHousehold
        case .lists: L10n.onboardingEyebrowLists
        case .plans: L10n.onboardingEyebrowPlans
        case .house: L10n.onboardingEyebrowHouse
        case .nestie: L10n.onboardingEyebrowNestie
        case .start: L10n.onboardingEyebrowStart
        case .done: L10n.onboardingEyebrowDone
        }
    }

    /// Two or three short lines under the headline: the real information.
    var benefits: [OnboardingBenefit] {
        switch self {
        case .welcome: [
            .init("house.fill", L10n.onboardingBenefitWelcomeOne),
            .init("person.2.fill", L10n.onboardingBenefitWelcomeTwo),
            .init("lock.fill", L10n.onboardingBenefitWelcomeThree),
        ]
        case .lists: [
            .init("checklist", L10n.onboardingBenefitListsOne),
            .init("cart.fill", L10n.onboardingBenefitListsTwo),
            .init("bell.badge.fill", L10n.onboardingBenefitListsThree),
        ]
        case .plans: [
            .init("calendar", L10n.onboardingBenefitPlansOne),
            .init("fork.knife", L10n.onboardingBenefitPlansTwo),
            .init("popcorn.fill", L10n.onboardingBenefitPlansThree),
        ]
        case .house: [
            .init("note.text", L10n.onboardingBenefitHouseOne),
            .init("dollarsign.circle.fill", L10n.onboardingBenefitHouseTwo),
            .init("wrench.adjustable.fill", L10n.onboardingBenefitHouseThree),
        ]
        case .nestie: [
            .init("leaf.fill", L10n.onboardingBenefitNestieOne),
            .init("pawprint.fill", L10n.onboardingBenefitNestieTwo),
            .init("sparkles", L10n.onboardingBenefitNestieThree),
        ]
        case .done: [
            .init("person.badge.plus", L10n.onboardingBenefitDoneOne),
            .init("leaf.fill", L10n.onboardingBenefitDoneTwo),
        ]
        case .household, .start: []
        }
    }

    /// How tall the hero is; the household question has none, its tiles are
    /// the picture.
    var heroHeight: CGFloat {
        switch self {
        case .welcome: 270
        case .household: 0
        case .lists: 290
        case .plans: 275
        case .house: 270
        case .nestie: 250
        case .start: 200
        case .done: 220
        }
    }
}

/// One line under a page's headline: a glyph in a soft tile, and a sentence.
struct OnboardingBenefit: Identifiable {
    let symbol: String
    let text: LocalizedStringResource
    var id: String { symbol }

    init(_ symbol: String, _ text: LocalizedStringResource) {
        self.symbol = symbol
        self.text = text
    }
}
