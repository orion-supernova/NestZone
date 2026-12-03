import Charts
import ComposableArchitecture
import SwiftUI

/// Money over months (Plus): bars by category or by person, 6, 12 or 24
/// months, and what events and problems cost in the window.
struct MoneyChartsSheet: View {
    let homeID: HomeID
    let month: CalendarMonth
    let currency: String
    let members: IdentifiedArrayOf<User>

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Shared(.pro) private var pro: ProStatus

    private enum Face: Hashable { case category, person }

    @State private var read = LiveRead<ChartsPayload>()
    @State private var months = 6
    @State private var face: Face = .category
    @State private var grown = false
    /// Flattened once when the answer changes, never in `body`.
    @State private var categoryRows: [CategoryBar] = []
    @State private var personRows: [PersonBar] = []
    @State private var summary = ""

    private struct CategoryBar: Identifiable {
        let month: Date
        let category: SpendCategory
        let total: Int
        var id: String { "\(month.timeIntervalSince1970)-\(category.rawValue)" }
    }

    private struct PersonBar: Identifiable {
        let month: Date
        let userID: UserID
        let share: Int
        var id: String { "\(month.timeIntervalSince1970)-\(userID.rawValue)" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    if pro.isPro { live } else { teaser }
                }
                .padding(.vertical, Metrics.stackSpacing)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.mpChartsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: L10n.commonClose)) { dismiss() }
                }
            }
        }
        .task(id: "\(months)-\(pro.isPro)") {
            guard pro.isPro else { return }
            await read.run { moneyPlus.charts(homeID, month, months, currency) }
        }
        .onChange(of: read.value) { _, payload in
            guard let payload else { return }
            flatten(payload)
        }
    }

    // MARK: Live

    @ViewBuilder
    private var live: some View {
        VStack(spacing: Metrics.stackSpacing) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach([6, 12, 24], id: \.self) { count in
                        Chip(String(localized: L10n.mpMonthsCount(count)), isSelected: months == count) {
                            grown = false
                            read.reset()
                            categoryRows = []
                            personRows = []
                            months = count
                        }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
            }
            .scrollIndicators(.hidden)

            InnerSwitch(
                options: [Face.category, .person], selected: face,
                title: { $0 == .category ? L10n.mpByCategory : L10n.mpByPerson }
            ) { face = $0 }

            if let payload = read.value {
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Money.text(payload.months.reduce(0) { $0 + $1.total }, currency: payload.currency))
                            .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                        Text(L10n.mpTotalInMonths(months)).font(.caption).foregroundStyle(.secondaryText)
                        chart(payload)
                        legend
                        if payload.truncated {
                            Text(L10n.mpChartTruncated).font(.caption).foregroundStyle(.secondaryText)
                        }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)

                if !payload.events.isEmpty { linkCard(L10n.mpEventsSpend, "calendar", payload.events, payload.currency) }
                if !payload.issues.isEmpty { linkCard(L10n.mpIssuesSpend, "wrench.adjustable.fill", payload.issues, payload.currency) }
            } else if read.failed {
                EmptyStateView(title: L10n.mpChartsFailedTitle, message: L10n.mpChartsFailedMessage, symbol: "chart.bar", isCompact: true)
            } else {
                SkeletonList(rows: 3, height: 120)
                    .padding(.horizontal, Metrics.screenPadding)
                    .redacted(reason: .placeholder)
            }
        }
    }

    private func chart(_ payload: ChartsPayload) -> some View {
        Chart {
            switch face {
            case .category:
                ForEach(categoryRows) { row in
                    BarMark(
                        x: .value("Month", row.month, unit: .month),
                        y: .value("Total", grown ? Double(row.total) / 100 : 0)
                    )
                    .foregroundStyle(by: .value("Category", row.category.rawValue))
                }
            case .person:
                ForEach(personRows) { row in
                    BarMark(
                        x: .value("Month", row.month, unit: .month),
                        y: .value("Share", grown ? Double(row.share) / 100 : 0)
                    )
                    .foregroundStyle(by: .value("Person", row.userID.rawValue))
                }
            }
        }
        .chartForegroundStyleScale(domain: scaleDomain, range: scaleRange)
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .month, count: months > 12 ? 3 : (months > 6 ? 2 : 1))) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(Money.compactText(Int(amount * 100), currency: payload.currency))
                    }
                }
            }
        }
        .frame(height: 220)
        .drawIn($grown, animation: Motion.dataDraw)
        .animation(reduceMotion ? nil : Motion.dataDraw, value: grown)
        // Each bar reads out to VoiceOver as month and amount, via the summary
        // and the audio graph the marks provide.
        .accessibilityLabel(Text(L10n.mpChartsTitle))
        .accessibilityValue(Text(summary))
    }

    private var scaleDomain: [String] {
        switch face {
        case .category: SpendCategory.allCases.map(\.rawValue)
        case .person: members.map(\.id.rawValue)
        }
    }

    private var scaleRange: [Color] {
        switch face {
        case .category: SpendCategory.allCases.map(\.tint)
        case .person: members.map { MemberTint.color(for: $0.id.rawValue) }
        }
    }

    private var legend: some View {
        FlowLayout(spacing: 8) {
            switch face {
            case .category:
                ForEach(presentCategories, id: \.self) { category in
                    Label { Text(category.title).font(.caption) } icon: {
                        Circle().fill(category.tint).frame(width: 8, height: 8)
                    }
                }
            case .person:
                ForEach(members) { member in
                    Label { Text(member.displayName).font(.caption) } icon: {
                        Circle().fill(MemberTint.color(for: member.id.rawValue)).frame(width: 8, height: 8)
                    }
                }
            }
        }
    }

    private var presentCategories: [SpendCategory] {
        let present = Set(categoryRows.map(\.category))
        return SpendCategory.allCases.filter { present.contains($0) }
    }

    private func linkCard(_ title: LocalizedStringResource, _ symbol: String, _ rows: [ChartLink], _ currency: String) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title, symbol: symbol)
                ForEach(rows) { row in
                    HStack {
                        Text(row.title ?? String(localized: L10n.mpDeletedItem)).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(Money.text(row.spent, currency: currency))
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    private func flatten(_ payload: ChartsPayload) {
        categoryRows = payload.months.flatMap { month in
            month.categories.map { CategoryBar(month: month.date, category: $0.category, total: $0.total) }
        }
        personRows = payload.months.flatMap { month in
            month.people.filter { members[id: $0.userID] != nil }.map { PersonBar(month: month.date, userID: $0.userID, share: $0.share) }
        }
        summary = payload.months.map {
            "\($0.date.formatted(.dateTime.month(.wide))): \(Money.text($0.total, currency: payload.currency))"
        }.joined(separator: ", ")
        grown = false
        // The bars rise once the numbers are in, never before.
        withAnimation(reduceMotion ? nil : Motion.dataDraw) { grown = true }
    }

    // MARK: Free house

    private var teaser: some View {
        VStack(spacing: 16) {
            GlassCard {
                Chart(Self.sample) { bar in
                    BarMark(x: .value("M", bar.index), y: .value("T", bar.value))
                        .foregroundStyle(theme.accent.opacity(0.5))
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .frame(height: 160)
                .blur(radius: 3)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, Metrics.screenPadding)
            VStack(spacing: 6) {
                PlusTag()
                Text(L10n.mpChartsLockedTitle).font(.headline)
                Text(L10n.mpChartsLockedMessage).font(.subheadline).foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Metrics.screenPadding)
            PrimaryButton(L10n.mpSeePlus) { paywall.request(.finance) }
                .padding(.horizontal, Metrics.screenPadding)
        }
    }

    private struct SampleBar: Identifiable { let index: Int; let value: Double; var id: Int { index } }
    private static let sample: [SampleBar] = [4, 6, 5, 8, 7, 9].enumerated().map { SampleBar(index: $0, value: $1) }
}
