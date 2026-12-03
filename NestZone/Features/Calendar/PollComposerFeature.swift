import ComposableArchitecture
import Foundation

/// Proposing times for "When suits everyone?": a name, two to eight start
/// times and one length for all of them. Calendar Plus.
@Reducer
public struct PollComposerFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var title = ""
        public var note = ""
        public var options: [Option]
        public var minutes = 120
        public var isSubmitting = false
        public var shakes = 0
        public var inlineError: String?

        public struct Option: Equatable, Identifiable, Sendable {
            public var id: UUID
            public var start: Date
        }

        public static let minOptions = 2
        public static let maxOptions = 8
        public static let lengths = [60, 120, 180, 240]

        public init(homeID: HomeID, now: Date = Date(), calendar: Calendar = .current, uuid: () -> UUID = { UUID() }) {
            self.homeID = homeID
            // Two evenings to start from: the next two days at 19:00.
            let base = calendar.startOfDay(for: now)
            func evening(_ days: Int) -> Date {
                let day = calendar.date(byAdding: .day, value: days, to: base) ?? base
                return calendar.date(bySettingHour: 19, minute: 0, second: 0, of: day) ?? day
            }
            let first = evening(0) > now ? 0 : 1
            self.options = [
                Option(id: uuid(), start: evening(first)),
                Option(id: uuid(), start: evening(first + 1)),
            ]
        }

        var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

        public var canSubmit: Bool {
            !trimmedTitle.isEmpty
                && options.count >= Self.minOptions
                && !isSubmitting
        }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case addOptionTapped
        case removeOption(UUID)
        case lengthPicked(Int)
        case submitTapped
        case saved
        case failed(AppError)
        case delegate(Delegate)

        public enum Delegate: Equatable { case saved }
    }

    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.paywall) var paywall
    @Dependency(\.uuid) var uuid
    @Shared(.pro) var pro: ProStatus

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .addOptionTapped:
                guard state.options.count < State.maxOptions, let last = state.options.map(\.start).max() else { return .none }
                let next = Calendar.current.date(byAdding: .day, value: 1, to: last) ?? last.addingTimeInterval(86_400)
                state.options.append(State.Option(id: uuid(), start: next))
                return .none

            case let .removeOption(id):
                guard state.options.count > State.minOptions else { return .none }
                state.options.removeAll { $0.id == id }
                return .none

            case let .lengthPicked(minutes):
                state.minutes = minutes
                return .none

            case .submitTapped:
                guard state.canSubmit else { return .none }
                guard pro.isPro else { return .run { _ in paywall.request(.calendarPlus) } }
                state.isSubmitting = true
                state.inlineError = nil
                let length = Double(state.minutes) * 60
                // The same minute twice is one choice.
                var seen = Set<Date>()
                let starts = state.options.map(\.start).filter { seen.insert($0.rounded(to: 60)).inserted }
                guard starts.count >= State.minOptions else {
                    state.shakes += 1
                    return .none
                }
                let poll = NewTimePoll(
                    homeID: state.homeID,
                    title: state.trimmedTitle,
                    note: state.note,
                    options: starts.map { DateInterval(start: $0, duration: length) }
                )
                return .run { send in
                    try await calendarPlus.createPoll(poll)
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .saved:
                return .send(.delegate(.saved))

            case let .failed(error):
                state.isSubmitting = false
                state.shakes += 1
                guard !error.isSilent else { return .none }
                state.inlineError = error.errorDescription
                return .none

            case .binding, .delegate:
                return .none
            }
        }
    }
}

private extension Date {
    /// Down to a whole multiple of `seconds`, so near-identical picks compare equal.
    func rounded(to seconds: Double) -> Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 / seconds).rounded(.down) * seconds)
    }
}
