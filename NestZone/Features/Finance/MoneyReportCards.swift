import ComposableArchitecture
import SwiftUI

/// The month in the house: total against the month before, where it went,
/// who paid, budgets and bills. Plus; a free house sees the card blurred and
/// the way to Plus, never the figures.
struct MonthReportCard: View {
    let homeID: HomeID
    let month: CalendarMonth
    let currency: String
    let members: IdentifiedArrayOf<User>

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Shared(.pro) private var pro: ProStatus
    @State private var read = LiveRead<MonthReport>()
    @State private var grown = false

    var body: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionHeader(L10n.mpReportTitle, symbol: "doc.text.magnifyingglass")
                    PlusMark(isLocked: !pro.isPro)
                }
                if pro.isPro, let report = read.value, report.count > 0 {
                    unlocked(report)
                } else if pro.isPro, read.value != nil {
                    Text(L10n.mpReportEmpty).font(.subheadline).foregroundStyle(.secondaryText)
                } else if pro.isPro {
                    Text(L10n.mpReportEmpty).font(.subheadline).foregroundStyle(.secondaryText).redacted(reason: .placeholder)
                } else {
                    locked
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .segmentTask(id: "\(month.id)-\(currency)-\(pro.isPro)") {
            guard pro.isPro else { return }
            await read.run { moneyPlus.monthReport(homeID, month, currency) }
        }
        .drawIn($grown)
    }

    private func unlocked(_ report: MonthReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.text(report.total, currency: report.currency))
                    .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                if let change = report.change, report.previousTotal > 0 {
                    Label {
                        Text(L10n.mpReportChange(abs(change)))
                    } icon: {
                        Image(systemName: change > 0 ? "arrow.up.right" : "arrow.down.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(change > 0 ? Palette.warningText : Palette.successText)
                    .accessibilityLabel(Text(change > 0 ? L10n.mpReportMore(abs(change)) : L10n.mpReportLess(abs(change))))
                }
            }
            ForEach(report.categories.prefix(3)) { line in
                HStack(spacing: 8) {
                    Image(systemName: line.category.symbol).foregroundStyle(line.category.tint).frame(width: 22)
                    Text(line.category.title).font(.subheadline)
                    Spacer()
                    Text(Money.text(line.total, currency: report.currency))
                        .font(.subheadline.weight(.medium)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if let top = report.people.first, top.paid > 0 {
                Text(L10n.mpReportPaidMost(members[id: top.userID]?.displayName ?? String(localized: L10n.issuesSomeone), Money.text(top.paid, currency: report.currency)))
                    .font(.footnote).foregroundStyle(.secondaryText)
            }
            if report.bills.count > 0 {
                Text(L10n.mpReportBills(report.bills.count, Money.text(report.bills.total, currency: report.currency)))
                    .font(.footnote).foregroundStyle(.secondaryText)
            }
            let over = report.budgets.filter(\.over)
            if !over.isEmpty {
                Label { Text(L10n.mpReportOver(over.map { String(localized: $0.category.title) }.formatted())) } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.footnote).foregroundStyle(Palette.warningText)
            }
        }
    }

    private var locked: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "€ 0 000")
                    .font(.system(.title, design: .rounded, weight: .bold))
                RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(height: 10)
                RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(width: 140, height: 10)
            }
            .blur(radius: 4)
            .accessibilityHidden(true)
            Text(L10n.mpReportLocked).font(.subheadline).foregroundStyle(.secondaryText)
            SecondaryButton(L10n.mpSeePlus) { paywall.request(.finance) }
        }
    }
}

/// The balances in another currency, for looking at (Plus). Always says it is
/// approximate and whose rate it used: nobody settles in a converted figure.
struct ConvertedBalanceCard: View {
    let homeID: HomeID
    let target: String
    let currentUserID: UserID?
    let members: IdentifiedArrayOf<User>
    let onClear: () -> Void

    @Dependency(\.moneyPlus) private var moneyPlus
    @State private var read = LiveRead<ConvertedBalances>()

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(L10n.mpConvertedTitle(target), symbol: "arrow.left.arrow.right.circle")
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondaryText)
                            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    }
                    .accessibilityLabel(Text(L10n.commonClose))
                }
                if let answer = read.value {
                    ForEach(answer.members.filter { $0.isMember || $0.net != 0 }) { member in
                        HStack {
                            Text(member.userID == currentUserID ? String(localized: L10n.financeYou) : (members[id: member.userID]?.displayName ?? String(localized: L10n.issuesSomeone)))
                                .font(.subheadline)
                            Spacer()
                            Text(Money.text(member.net, currency: answer.to))
                                .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(member.net >= 0 ? Palette.successText : Palette.warningText)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(answer.date.map { L10n.mpConvertedNote($0) } ?? L10n.mpConvertedNoRates)
                        .font(.caption).foregroundStyle(.secondaryText)
                    if !answer.unconverted.isEmpty {
                        Text(L10n.mpConvertedLeftOut(answer.unconverted.formatted()))
                            .font(.caption).foregroundStyle(.secondaryText)
                    }
                } else {
                    SkeletonList(rows: 2, height: 24).redacted(reason: .placeholder)
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .segmentTask(id: target) { await read.run { moneyPlus.convertedBalances(homeID, target) } }
    }
}

/// Who paid what for an event and who owes whom, under its budget. Free to
/// read; the server says whether the house has Plus, and a free house sees one
/// line and the way to it instead of the split.
struct EventMoneyCard: View {
    let eventID: EventID
    let members: IdentifiedArrayOf<User>
    let currentUserID: UserID?

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @State private var read = LiveRead<EventLedger?>()

    var body: some View {
        content.segmentTask(id: eventID) { await read.run { moneyPlus.eventLedger(eventID) } }
    }

    @ViewBuilder
    private var content: some View {
        if let ledger = read.value ?? nil, ledger.spent > 0 || !ledger.people.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionHeader(L10n.mpEventMoney, symbol: "arrow.left.arrow.right")
                        PlusMark(isLocked: !ledger.plus)
                    }
                    if ledger.plus {
                        ForEach(ledger.people) { person in
                            HStack {
                                Text(name(person.userID)).font(.subheadline)
                                Spacer()
                                Text(Money.text(person.net, currency: ledger.currency))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(person.net >= 0 ? Palette.successText : Palette.warningText)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        ForEach(ledger.transfers) { transfer in
                            Text(L10n.mpEventOwes(name(transfer.from), name(transfer.to), Money.text(transfer.amount, currency: ledger.currency)))
                                .font(.footnote).foregroundStyle(.secondaryText)
                        }
                        if ledger.otherCurrencyCount > 0 {
                            Text(L10n.mpEventOtherCurrency(ledger.otherCurrencyCount)).font(.caption).foregroundStyle(.secondaryText)
                        }
                    } else {
                        Text(L10n.mpEventMoneyLocked).font(.subheadline).foregroundStyle(.secondaryText)
                        SecondaryButton(L10n.mpSeePlus) { paywall.request(.calendarPlus) }
                    }
                }
            }
        } else {
            Color.clear.frame(height: 0)
        }
    }

    private func name(_ id: UserID) -> String {
        id == currentUserID ? String(localized: L10n.financeYou) : (members[id: id]?.displayName ?? String(localized: L10n.issuesSomeone))
    }
}

/// Bills coming due, a few quiet rows under the calendar's filters. Bills are
/// money, not events: nothing here is an event, opens a sheet or writes. A free
/// house sees nothing at all (the server sends `plus: false`). Three rows at
/// most; the rest are "N more", which opens Money on its Bills.
struct BillsDueCard: View {
    let homeID: HomeID
    let from: Date
    let to: Date
    let onMore: () -> Void

    @Dependency(\.moneyPlus) private var moneyPlus
    @State private var read = LiveRead<BillsInRange>()

    private struct Window: Hashable { let homeID: HomeID; let from: Date; let to: Date }
    private static let rows = 3

    var body: some View {
        content.segmentTask(id: Window(homeID: homeID, from: from, to: to)) {
            await read.run { moneyPlus.billsInRange(homeID, from, to) }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let answer = read.value, answer.plus, !answer.bills.isEmpty {
            let shown = Array(answer.bills.prefix(Self.rows))
            let more = answer.bills.count - shown.count
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(L10n.mpBillsDue, symbol: "banknote")
                    ForEach(shown) { bill in
                        HStack(spacing: 10) {
                            Text(bill.dueAt.date.formatted(.dateTime.day().month(.abbreviated)))
                                .font(.caption.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(bill.overdue ? AnyShapeStyle(Palette.dangerText) : AnyShapeStyle(.secondary))
                                .frame(width: 52, alignment: .leading)
                            Image(systemName: bill.category.symbol).foregroundStyle(bill.category.tint).frame(width: 20)
                            Text(bill.title).font(.subheadline).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(Money.text(bill.amount, currency: bill.currency))
                                .font(.subheadline.weight(.medium)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if more > 0 {
                        Button(action: onMore) {
                            Text(L10n.mpBillsMore(more)).font(.footnote.weight(.semibold))
                                .frame(minHeight: Metrics.minTapTarget, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.accentText)
                    }
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
        } else {
            Color.clear.frame(height: 0)
        }
    }
}
