import ComposableArchitecture
import SwiftUI

/// Everything of Nestie's that is presented: its alert, its sheets, the
/// ceremonies, and the pictures and demo hooks that go with them.
///
/// Attached once to a host that is always there (the tab bar) and once inside
/// Nestie's room, and only the top one presents: SwiftUI shows one thing from
/// one place, so two live presenters would drop a sheet or show it twice. It
/// is the same pattern as `customizeSheet(when:)`.
struct CompanionPresentations: ViewModifier {
    @Bindable var store: StoreOf<CompanionFeature>
    /// Whether this is the layer on top now.
    let isTop: Bool
    /// The host that is always there also warms the finale and runs the demos.
    var runsTasks = false

    @Environment(\.dynamicTypeSize) private var typeSize
    #if DEBUG
    /// `-labLarge 1` opens the Lab pulled all the way up, to photograph it.
    @State private var detent = UserDefaults.standard.bool(forKey: "labLarge") ? PresentationDetent.large : .medium
    #else
    @State private var detent = PresentationDetent.medium
    #endif

    func body(content: Content) -> some View {
        content
            .alert(alert)
            .sheet(item: Binding(
                get: { !isTop || store.sheet?.isMoment == true ? nil : store.sheet },
                set: { if $0 == nil, isTop { store.send(.sheetDismissed) } }
            )) { sheet in
                CompanionSheet(store: store, sheet: sheet, detent: $detent)
            }
            // The finale's stills are drawn here, while the ceremony's first
            // beats are on screen (or before it opens at all): a dozen painters
            // in the cascade's own frame stuttered it.
            .task(id: FinaleWarm(album: store.finaleAlbum, big: typeSize.isAccessibilitySize)) {
                guard runsTasks, !store.finaleAlbum.isEmpty else { return }
                await FinaleView.warm(store.finaleAlbum, home: store.homeID, big: typeSize.isAccessibilitySize)
            }
            .fullScreenCover(isPresented: Binding(
                get: { isTop && store.sheet?.isMoment == true },
                set: { if !$0, isTop { store.send(.sheetDismissed) } }
            )) {
                if store.sheet == .welcome {
                    WelcomeGiftView(store: store)
                } else {
                    CeremonyView(store: store)
                }
            }
            .onChange(of: store.sheet == nil) { _, closed in if closed { detent = .medium } }
            .onChange(of: detent == .large && store.sheet != nil) { _, full in
                if isTop { store.send(.sheetFullChanged(full)) }
            }
            #if DEBUG || MEASURE
            .task { if runsTasks { await demo() } }
            #endif
    }

    /// The feature's alert, from the top layer only.
    private var alert: Binding<Store<AlertState<CompanionFeature.Action.Alert>, CompanionFeature.Action.Alert>?> {
        let binding = $store.scope(state: \.alert, action: \.alert)
        return Binding(
            get: { isTop ? binding.wrappedValue : nil },
            set: { if isTop { binding.wrappedValue = $0 } }
        )
    }

    #if DEBUG || MEASURE
    /// Development builds can be driven from the command line, for
    /// screenshots of states that otherwise need a finger:
    /// `simctl launch … -companionDemo care` (or decorate, album, holidays,
    /// lab, choose, pick, celebrate, dress, shop, store, buy, makeup, short,
    /// topup, pay, info). The ones that need a jar or growth of their own
    /// (`grow`, `labgrow`, `pick`, `buy`, `makeup`, `short`, `topup`) set the
    /// pretend house up first, so they only do anything on the bench or with
    /// the Lab's pretend house on.
    private func demo() async {
        guard let demo = UserDefaults.standard.string(forKey: "companionDemo") else { return }
        try? await Task.sleep(for: .seconds(2.5))
        switch demo {
        case "care": store.send(.careTapped)
        case "stroke": store.send(.care(.cuddle))
        case "light": store.send(.care(.delight))
        case "waterspam":
            // Water tapped over and over, the way a person does when it's fun.
            for _ in 0..<12 {
                store.send(.careTapped)
                try? await Task.sleep(for: .milliseconds(120))
            }
        case "decorate":
            store.send(.decorateTapped)
            if let spot = UserDefaults.standard.string(forKey: "companionSpot").flatMap(Spot.init(rawValue:)) {
                store.send(.spotPicked(spot))
            }
        case "album": store.send(.albumTapped)
        case "holidays": store.send(.holidaysTapped)
        #if DEBUG
        case "lab": store.send(.labTapped)
        case "grow": store.send(.lab(.command(.addPoints(12))))
        case "labgrow":
            // With the lab open at half height, the card must still play it.
            store.send(.labTapped)
            try? await Task.sleep(for: .seconds(1.5))
            store.send(.lab(.command(.addPoints(12))))
        #endif
        case "choose": store.send(.chooseTapped)
        #if DEBUG
        case "pick":
            // Choose again and grow it: with the old seed kept, this once left
            // the previous species' tree on screen.
            store.send(.chose(.magnolia))
            store.send(.lab(.command(.addPoints(60))))
        #endif
        case "celebrate": store.send(.celebrateTapped)
        case "shop": store.send(.shopTapped)
        case "store":
            store.send(.shopTapped)
            try? await Task.sleep(for: .seconds(1))
            store.send(.storeTapped)
        case "buy", "makeup", "short", "topup":
            // The card before buying the kilim (250 Leaves): with the jar as
            // it is, with 60 Leaves and Sparkles to make up the rest, or with
            // 60 Leaves and none — and then off to the store and back.
            store.send(.decorateTapped)
            store.send(.spotPicked(.ground))
            #if DEBUG
            if demo != "buy" {
                store.send(.lab(.command(.setLeaves(60))))
                store.send(.lab(.command(.setSparkles(demo == "makeup" ? 300 : 0))))
            }
            #endif
            try? await Task.sleep(for: .seconds(1))
            store.send(.itemTapped(.decor(.kilim)), animation: ShopMotion.cardIn)
            guard demo == "topup" else { return }
            try? await Task.sleep(for: .seconds(2.5))
            store.send(.cardStoreTapped)
            try? await Task.sleep(for: .seconds(2.5))
            if let pack = store.packs.first { store.send(.packTapped(pack)) }
        case "pay":
            // Bought: the coins fly from the jar, the card says it's in.
            store.send(.shopTapped)
            try? await Task.sleep(for: .seconds(1.2))
            store.send(.itemTapped(.decor(.bow)), animation: ShopMotion.cardIn)
            try? await Task.sleep(for: .seconds(1.5))
            store.send(.cardBuyTapped, animation: Motion.spring)
        case "info":
            store.send(.shopTapped)
            try? await Task.sleep(for: .seconds(1.2))
            store.send(.itemTapped(.species(.hedgehog)), animation: ShopMotion.cardIn)
        default: break
        }
    }
    #endif
}

/// What the finale's pictures are drawn for: the album and the size.
private struct FinaleWarm: Equatable {
    let album: [Species]
    let big: Bool
}
