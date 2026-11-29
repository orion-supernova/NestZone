import SwiftUI

/// Lists: a chore card and a shopping card, overlapping at different angles.
/// Once the page is on show a shopping line gets ticked and then a chore is
/// done, the way they would be in the house; both are put back when the page
/// is left.
struct ListsArt: View {
    let isCurrent: Bool

    @State private var milkDone = false
    @State private var dishesDone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(OnboardingStyle.blue.glow).frame(width: 320, height: 320)

            choreCard
                .frame(width: 236)
                .heroCard()
                .offset(x: -24, y: -72)
                .popIn(0, isCurrent: isCurrent, scale: 0.9)

            shoppingCard
                .frame(width: 226)
                .heroCard()
                .offset(x: 38, y: 64)
                .popIn(1, isCurrent: isCurrent, scale: 0.9)
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .task(id: isCurrent) { await play() }
    }

    private var choreCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            header("checklist", L10n.tabBarTasks, Palette.oceanBlue)
            row(L10n.onboardingSampleChoreBins, done: true, face: .sam)
            row(L10n.onboardingSampleChoreVacuum, done: false, face: .mia)
            row(L10n.onboardingSampleChoreDishes, done: dishesDone, face: .ada)
        }
        .padding(14)
    }

    private var shoppingCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            header("cart.fill", L10n.tabBarShopping, Palette.cyan)
            row(L10n.firstWinMilk, done: milkDone, face: nil)
            row(L10n.firstWinBread, done: false, face: nil)
            row(L10n.firstWinToiletPaper, done: false, face: nil)
        }
        .padding(14)
    }

    private func header(_ symbol: String, _ title: LocalizedStringResource, _ tint: Color) -> some View {
        Label {
            Text(title).font(.system(.footnote, design: .rounded, weight: .bold))
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .foregroundStyle(.secondaryText)
    }

    private func row(_ title: LocalizedStringResource, done: Bool, face: OnboardingFace?) -> some View {
        HStack(spacing: 9) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.body)
                .foregroundStyle(done ? Palette.success : Palette.textTertiary)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            Text(title)
                .font(.subheadline.weight(.medium))
                .strikethrough(done)
                .foregroundStyle(done ? Palette.textSecondary : .primary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if let face { face.sized(22) }
        }
    }

    private func play() async {
        guard isCurrent else {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { milkDone = false; dishesDone = false }
            return
        }
        let tick = reduceMotion ? Motion.fade : Motion.pop
        try? await Task.sleep(for: .milliseconds(1100))
        guard !Task.isCancelled else { return }
        withAnimation(tick) { milkDone = true }
        try? await Task.sleep(for: .milliseconds(800))
        guard !Task.isCancelled else { return }
        withAnimation(tick) { dishesDone = true }
    }
}
