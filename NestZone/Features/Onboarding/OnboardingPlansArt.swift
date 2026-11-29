import SwiftUI

/// Plans: this week as a strip, an event with its people, and tonight's
/// dinner, stacked at slightly different angles.
struct PlansArt: View {
    let isCurrent: Bool

    @Environment(\.theme) private var theme

    private struct Day: Identifiable {
        let id: Int
        let letter: String
        let number: String
        let isToday: Bool
        let hasEvent: Bool
    }

    /// This week from its first day, worked out once: letters and numbers in
    /// the person's own calendar and language.
    private static let week: [Day] = {
        let calendar = Calendar.current
        let today = Date()
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            let weekday = calendar.component(.weekday, from: date)
            return Day(
                id: offset,
                letter: calendar.veryShortWeekdaySymbols[weekday - 1],
                number: String(calendar.component(.day, from: date)),
                isToday: calendar.isDate(date, inSameDayAs: today),
                hasEvent: [1, 3, 5].contains(offset)
            )
        }
    }()

    /// 19:00, in the person's own clock style.
    private static let evening: String = {
        let date = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }()

    var body: some View {
        ZStack {
            Circle().fill(OnboardingStyle.pink.glow).frame(width: 330, height: 330)

            weekStrip
                .heroCard()
                .offset(y: -84)
                .popIn(0, isCurrent: isCurrent, scale: 0.92)

            eventCard
                .frame(width: 176)
                .heroCard()
                .offset(x: -80, y: 38)
                .popIn(1, isCurrent: isCurrent)

            dinnerCard
                .frame(width: 168)
                .heroCard()
                .offset(x: 84, y: 82)
                .popIn(2, isCurrent: isCurrent)
        }
        .floats(isCurrent)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(Self.week) { day in
                VStack(spacing: 6) {
                    Text(verbatim: day.letter)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondaryText)
                    Text(verbatim: day.number)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(day.isToday ? AnyShapeStyle(.onAccent) : AnyShapeStyle(.primary))
                        .frame(width: 32, height: 32)
                        .background {
                            if day.isToday { Circle().fill(theme.accentFill) }
                        }
                    Circle()
                        .fill(day.hasEvent ? Palette.hotPink : .clear)
                        .frame(width: 5, height: 5)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(width: 308)
    }

    private var eventCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "calendar").foregroundStyle(Palette.hotPink)
                Text(verbatim: Self.evening).foregroundStyle(.secondaryText)
            }
            .font(.system(.caption, design: .rounded, weight: .bold))
            Text(L10n.onboardingSampleEvent)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .lineLimit(1)
            HStack(spacing: -8) {
                OnboardingFace.ada.sized(26)
                OnboardingFace.sam.sized(26)
                OnboardingFace.mia.sized(26)
            }
        }
        .padding(14)
    }

    private var dinnerCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "fork.knife")
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.amber)
                .frame(width: 36, height: 36)
                .background(OnboardingStyle.amber.soft, in: .rect(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.onboardingSampleTonight)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                Text(L10n.onboardingSampleDinner)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
            }
        }
        .padding(12)
    }
}
