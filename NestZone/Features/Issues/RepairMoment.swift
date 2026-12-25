import SwiftUI

/// A problem is fixed: a plaster goes over it, a spanner gives one last turn,
/// and both are gone again. Only the person's own fix gets here.
struct RepairMoment: View {
    let trigger: Int

    @State private var isShown = false
    @State private var isStuck = false
    /// The last one shown: coming back to the screen is not another.
    @State private var played = 0
    @State private var isTurned = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isShown {
                VStack(spacing: 10) {
                    art
                    Text(L10n.listsRepaired)
                        .displayFont(.title3)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .glassCard()
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .task(id: trigger) {
            guard trigger > played else { return }
            played = trigger
            isStuck = false
            isTurned = false
            withAnimation(Motion.pop) { isShown = true }
            AccessibilityNotification.Announcement(String(localized: L10n.listsRepaired)).post()
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(reduceMotion ? nil : Motion.pop) { isStuck = true }
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.5)) { isTurned = true }
            try? await Task.sleep(for: .seconds(1.1))
            withAnimation(Motion.fade) { isShown = false }
        }
    }

    private var art: some View {
        ZStack {
            Circle()
                .fill(Palette.repairWall)
                .frame(width: 92, height: 92)
            // The plaster, two strips crossed.
            ForEach([-45.0, 45], id: \.self) { angle in
                Capsule()
                    .fill(Palette.plaster)
                    .overlay {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Palette.plasterPad)
                            .frame(width: 22)
                    }
                    .frame(width: 70, height: 22)
                    .rotationEffect(.degrees(angle))
            }
            .scaleEffect(isStuck || reduceMotion ? 1 : 1.8)
            .opacity(isStuck ? 1 : 0)
            Image(systemName: "wrench.fill")
                .font(.title)
                .foregroundStyle(Palette.spannerSteel)
                .rotationEffect(.degrees(reduceMotion ? 0 : isTurned ? 90 : -30))
                .offset(x: 34, y: 30)
        }
        .accessibilityHidden(true)
    }
}

extension Palette {
    static let repairWall = Color(hex: "F4B9A7")
    static let plaster = Color(hex: "E9B07C")
    static let plasterPad = Color(hex: "F7E6C8")
    static let spannerSteel = Color(hex: "2B4A9E")
}
