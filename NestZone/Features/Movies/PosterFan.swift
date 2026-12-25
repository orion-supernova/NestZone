import SwiftUI

/// Three posters held like a hand of cards. A sideways finger spreads them, a
/// tap opens or closes the fan; with no real posters they are paper ones.
struct PosterFan: View {
    let posters: [URL]
    var cardSize = CGSize(width: 90, height: 134)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    @GestureState private var pull: CGFloat = 0
    @State private var taps = 0

    /// 0 closed, 1 spread.
    private var spread: Double {
        min(max((isOpen ? 1 : 0) + Double(pull) / 90, 0), 1.25)
    }

    var body: some View {
        let spread = spread
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let side = Double(index - 1)
                card(index)
                    .rotationEffect(.degrees(side * (7 + spread * 10)), anchor: .bottom)
                    .offset(x: side * (20 + spread * 26), y: abs(side) * (4 + spread * 6) - (index == 1 ? spread * 8 : 0))
                    .zIndex(index == 1 ? 1 : 0)
            }
        }
        .frame(width: cardSize.width + 110, height: cardSize.height + 26)
        .animation(reduceMotion ? nil : Motion.pop, value: isOpen)
        .animation(reduceMotion ? nil : Motion.pop, value: pull == 0)
        .contentShape(.rect)
        .onTapGesture {
            taps += 1
            isOpen.toggle()
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12).updating($pull) { value, pull, _ in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                pull = abs(value.translation.width)
            }
        )
        .sensoryFeedback(.impact(flexibility: .soft), trigger: taps)
        .accessibilityHidden(true)
    }

    private func card(_ index: Int) -> some View {
        Group {
            if index < posters.count {
                RemoteImage(url: posters[index], targetSize: cardSize) { PaperPoster(index: index) }
            } else {
                PaperPoster(index: index)
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .clipShape(.rect(cornerRadius: 10, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.black.opacity(0.25))
                .offset(x: 2, y: 5)
        }
    }
}
