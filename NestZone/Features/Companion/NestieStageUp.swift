import ComposableArchitecture
import SwiftUI

/// A new stage, celebrated once: a sheet of yellow paper over the room with
/// the one that grew and what it is now. It gives nothing; the house's coins
/// for the stage were paid by the server as ever.
struct NestieStageUp: View {
    let store: StoreOf<CompanionFeature>
    let close: () -> Void

    @State private var shown = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let paper = Ink.color(0xF7D774)
    private static let ink = Ink.color(0x2A1730)
    private static let tints = [Ink.color(0xC93F29), Ink.color(0x2B4A9E), Ink.color(0x1C5747), Color.white]

    var body: some View {
        ZStack {
            Self.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    if let look = store.look {
                        ScenePortrait(
                            companion: look, progress: store.progress, mood: .bright, stage: store.stage,
                            now: Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date(),
                            colourway: look.colour ?? 0
                        )
                        .frame(width: 270, height: typeSize.isAccessibilitySize ? 160 : 286)
                        .clipShape(.rect(cornerRadius: 40))
                        .scaleEffect(shown || reduceMotion ? 1 : 0.8)
                        .accessibilityHidden(true)
                    }
                    Text(L10n.nestieGrewNew(name))
                        .displayFont(.largeTitle)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(CompanionMath.stageTitle(store.stage, isPet: store.isPet, isReady: store.isReady, potted: store.isPotted, species: store.species))
                        .font(.title3)
                        .multilineTextAlignment(.center)
                    Button(action: close) {
                        Text(L10n.nestieLovely)
                            .font(.body.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(minWidth: 200, minHeight: 52)
                            .background(Self.ink, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityIdentifier("StageUpDone")
                }
                .foregroundStyle(Self.ink)
                .padding(24)
                .frame(maxWidth: .infinity)
                .opacity(shown ? 1 : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
            ConfettiBurst(trigger: burst, tints: Self.tints)
        }
        .sensoryFeedback(.success, trigger: burst)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .task {
            await FrameTick.next()
            withAnimation(reduceMotion ? Motion.fade : Motion.celebrate) { shown = true }
            if !reduceMotion { burst += 1 }
            AccessibilityNotification.Announcement(String(localized: L10n.nestieGrewNew(name))).post()
        }
    }

    private var name: String {
        store.name ?? store.species.map { String(localized: $0.title) } ?? ""
    }
}
