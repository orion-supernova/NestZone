import ComposableArchitecture
import SwiftUI

#if DEBUG
/// Each step of the first run on its own, with no session and no network, for
/// screenshots on a simulator that cannot sign in:
///
///     -onboardingGallery tour:<pageIndex> | paywall | plus | firstWin
///
/// `paywall` wants `-storeDemo 1` for its demo packages. `firstWin` takes
/// `-firstWinTyped "<text>"` to fill the field and `-firstWinReady 1` for the
/// done state. Every store here is standalone and in preview mode: nothing
/// reaches the server, no home is made and nothing is stored.
struct OnboardingGallery: View {
    let step: String

    @State private var showsFirstWin = true
    // Held, so a redraw never starts the step over; only the asked-for one is made.
    @State private var tour: StoreOf<OnboardingFeature>?
    @State private var paywall: StoreOf<PaywallFeature>?
    @State private var firstWin: StoreOf<FirstWinFeature>?

    init(step: String) {
        self.step = step
        let defaults = UserDefaults.standard
        let parts = step.split(separator: ":").map(String.init)
        switch parts.first {
        case "paywall":
            _paywall = State(initialValue: Store(
                initialState: PaywallFeature.State(feature: nil, context: .onboarding, isPreview: true, houseName: "The Millers")
            ) { PaywallFeature() })
        case "firstWin":
            var state = FirstWinFeature.State(homeID: HomeID(rawValue: "gallery"), isPreview: true)
            state.text = defaults.string(forKey: "firstWinTyped") ?? ""
            if defaults.bool(forKey: "firstWinReady") { state.added = "Milk" }
            _firstWin = State(initialValue: Store(initialState: state) { FirstWinFeature() })
        case "plus":
            break
        default:
            var state = OnboardingFeature.State(mode: .preview)
            state.index = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
            _tour = State(initialValue: Store(initialState: state) { OnboardingFeature() })
        }
    }

    var body: some View {
        content
            .appTheme(.basic)
    }

    @ViewBuilder
    private var content: some View {
        switch step.split(separator: ":").first {
        case "paywall":
            if let paywall { PaywallView(store: paywall) }
        case "plus":
            PlusWelcomeView(houseName: "The Millers") {}
        case "firstWin":
            ZStack { Backdrop(tint: Palette.violet) }
                .sheet(isPresented: $showsFirstWin) { if let firstWin { FirstWinView(store: firstWin) } }
        default:
            if let tour { OnboardingView(store: tour) }
        }
    }
}
#endif
