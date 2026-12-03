import SwiftUI

/// A countdown the system draws and keeps. The range runs from when the timer
/// began, so the text is "time left" at any moment the activity is looked at.
struct CookingCountdown: View {
    let timer: CookingTimer

    var body: some View {
        Text(timerInterval: timer.startsAt...timer.endsAt, pauseTime: nil, countsDown: true, showsHours: timer.total >= 3600)
            .monospacedDigit()
    }
}

/// The ring that drains with the timer, or a bell once it has rung. A ring
/// from `ProgressView(timerInterval:)` is drawn by the system from the two
/// dates and needs no update to move.
struct CookingTimerRing: View {
    let timer: CookingTimer
    let tint: Color
    let isDone: Bool
    var size: CGFloat = 28

    var body: some View {
        Group {
            if isDone {
                Image(systemName: "bell.fill")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: size, height: size)
                    .background(tint.opacity(0.18), in: .circle)
            } else {
                ProgressView(timerInterval: timer.startsAt...timer.endsAt, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(tint)
                .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One timer: its ring, the time left (or "Time's up") and where it began.
struct CookingTimerChip: View {
    let timer: CookingTimer
    let tint: Color
    let locale: Locale
    var showsLabel = true

    var body: some View {
        let isDone = timer.isDone()
        HStack(spacing: 8) {
            CookingTimerRing(timer: timer, tint: tint, isDone: isDone)
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if isDone {
                        Text(CookingActivityText.timesUp(locale))
                    } else {
                        CookingCountdown(timer: timer)
                    }
                }
                .font(.system(.title3, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

                if showsLabel {
                    Text(timer.label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
