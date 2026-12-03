import Foundation

/// One day of the Meals week strip: what is planned, and the words for it,
/// formatted once when the week changes rather than in a `body`.
struct WeekDay: Equatable, Identifiable, Sendable {
    /// `YYYY-MM-DD`.
    let key: String
    /// 0 is today.
    let offset: Int
    let weekday: String
    let number: String
    let plan: MealPlan?

    var id: String { key }
    var isToday: Bool { offset == 0 }

    /// Today and the six days after it, with whatever is planned on each.
    static func week(from plans: [MealPlan], now: Date = Date(), calendar: Calendar = .current) -> [WeekDay] {
        let byDay = Dictionary(plans.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            let key = MealDate.key(date, calendar: calendar)
            return WeekDay(
                key: key,
                offset: offset,
                weekday: date.formatted(.dateTime.weekday(.abbreviated).locale(L10n.locale)),
                number: date.formatted(.dateTime.day().locale(L10n.locale)),
                plan: byDay[key]
            )
        }
    }
}
