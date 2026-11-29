import ComposableArchitecture
import SwiftUI

/// One page of the tour: a hero that is a small live copy of the real screen,
/// an eyebrow, a headline, one line, and a few short reasons.
struct OnboardingPageView: View {
    let store: StoreOf<OnboardingFeature>
    let page: OnboardingFeature.Page
    let isCurrent: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if page.heroHeight > 0 {
                    art
                        .frame(height: page.heroHeight)
                        .padding(.top, 4)
                }
                VStack(spacing: 14) {
                    Text(page.eyebrow)
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .tracking(1.1)
                        .foregroundStyle(.secondaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(page.style.soft, in: .capsule)
                        .popIn(page.heroHeight > 0 ? 3 : 0, isCurrent: isCurrent, scale: 0.9)
                    Text(title)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .popIn(page.heroHeight > 0 ? 4 : 1, isCurrent: isCurrent, scale: 0.96)
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                        .popIn(page.heroHeight > 0 ? 5 : 2, isCurrent: isCurrent, scale: 0.96)
                }
                .padding(.top, page.heroHeight > 0 ? 10 : 28)
                .padding(.horizontal, 8)

                benefits
                extra
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, Metrics.stackSpacing)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Pieces

    @ViewBuilder
    private var art: some View {
        switch page {
        case .welcome: WelcomeArt(isCurrent: isCurrent)
        case .household: EmptyView()
        case .lists: ListsArt(isCurrent: isCurrent)
        case .plans: PlansArt(isCurrent: isCurrent)
        case .house: HouseArt(isCurrent: isCurrent)
        case .nestie: NestieArt(isCurrent: isCurrent)
        case .start: WelcomeArt(isCurrent: isCurrent, compact: true)
        case .done: DoneArt(isCurrent: isCurrent)
        }
    }

    private var benefits: some View {
        let items = page.benefits
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(items.indices, id: \.self) { index in
                HStack(spacing: 14) {
                    Image(systemName: items[index].symbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(page.style.tint)
                        .frame(width: 38, height: 38)
                        .background(page.style.soft, in: .rect(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                    Text(items[index].text)
                        .font(.subheadline.weight(.medium))
                    Spacer(minLength: 0)
                }
                .popIn(6 + index, isCurrent: isCurrent, scale: 0.96)
            }
        }
        .padding(.top, items.isEmpty ? 0 : 22)
        .padding(.horizontal, 6)
    }

    private var title: LocalizedStringResource {
        switch page {
        case .welcome: L10n.onboardingWelcomeTitle
        case .household: L10n.onboardingHouseholdTitle
        case .lists: L10n.onboardingListsTitle
        case .plans: L10n.onboardingPlansTitle
        case .house: L10n.onboardingHouseTitle
        case .nestie: L10n.onboardingNestieTitle
        case .start: L10n.onboardingStartTitle
        case .done: L10n.onboardingDoneTitle
        }
    }

    private var text: LocalizedStringResource {
        switch page {
        case .welcome: L10n.onboardingWelcomeText
        case .household: L10n.onboardingHouseholdText
        case .lists: L10n.onboardingListsText
        case .plans: L10n.onboardingPlansText
        case .house: L10n.onboardingHouseText
        case .nestie: L10n.onboardingNestieText
        case .start: L10n.onboardingStartText
        case .done: L10n.onboardingDoneText
        }
    }

    @ViewBuilder
    private var extra: some View {
        switch page {
        case .household:
            HouseholdGrid(selected: store.household, isCurrent: isCurrent) { store.send(.householdPicked($0)) }
                .padding(.top, 24)
        case .start:
            StartCards(isCurrent: isCurrent, create: { store.send(.createTapped) }, join: { store.send(.joinTapped) })
                .padding(.top, 22)
        default:
            EmptyView()
        }
    }
}
