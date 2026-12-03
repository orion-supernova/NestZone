import ComposableArchitecture
import SwiftUI

/// Export (Plus): a range and a currency, then the house's ledger as a CSV for
/// a spreadsheet and a PDF for a person.
struct MoneyExportSheet: View {
    let homeID: HomeID
    let currencies: [String]
    let currency: String

    @Dependency(\.moneyPlus) private var moneyPlus
    @Dependency(\.paywall) private var paywall
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Shared(.pro) private var pro: ProStatus

    private enum Phase: Equatable {
        case idle, working
        case ready(csv: URL, pdf: URL?, rows: Int, truncated: Bool)
        case failed(String)
    }

    private enum Range: Hashable, CaseIterable {
        case thisMonth, lastMonth, threeMonths, thisYear, custom
        var title: LocalizedStringResource {
            switch self {
            case .thisMonth: L10n.mpRangeThisMonth
            case .lastMonth: L10n.mpRangeLastMonth
            case .threeMonths: L10n.mpRangeThree
            case .thisYear: L10n.mpRangeYear
            case .custom: L10n.mpRangeCustom
            }
        }
    }

    @State private var range: Range = .lastMonth
    @State private var from = Date()
    @State private var to = Date()
    @State private var picked = ""
    @State private var phase: Phase = .idle

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.stackSpacing) {
                    if !pro.isPro {
                        GlassCard {
                            VStack(spacing: 8) {
                                PlusTag()
                                Text(L10n.mpExportLocked).font(.subheadline).multilineTextAlignment(.center)
                                PrimaryButton(L10n.mpSeePlus) { paywall.request(.finance) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(L10n.mpExportRange, symbol: "calendar")
                            FlowLayout(spacing: 8) {
                                ForEach(Range.allCases, id: \.self) { option in
                                    Chip(String(localized: option.title), isSelected: range == option) {
                                        range = option
                                        apply(option)
                                    }
                                }
                            }
                            if range == .custom {
                                DatePicker(String(localized: L10n.mpExportFrom), selection: $from, in: ...to, displayedComponents: .date)
                                DatePicker(String(localized: L10n.mpExportTo), selection: $to, in: from..., displayedComponents: .date)
                            }
                        }
                    }
                    if currencies.count > 1 {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeader(L10n.mpExportCurrency, symbol: "coloncurrencysign.circle")
                                FlowLayout(spacing: 8) {
                                    ForEach(currencies, id: \.self) { code in
                                        Chip(code, isSelected: picked == code) { picked = code }
                                    }
                                }
                            }
                        }
                    }
                    result
                }
                .padding(Metrics.screenPadding)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.mpExportTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: L10n.commonClose)) { dismiss() }
                }
            }
            .onAppear {
                picked = currency
                apply(.lastMonth)
            }
            .onDisappear { clearFiles() }
        }
    }

    @ViewBuilder
    private var result: some View {
        switch phase {
        case .idle, .working:
            PrimaryButton(L10n.mpExportMake, symbol: "square.and.arrow.up", isLoading: phase == .working) {
                if pro.isPro { make() } else { paywall.request(.finance) }
            }
        case let .ready(csv, pdf, rows, truncated):
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Label { Text(L10n.mpExportReady(rows)) } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.successText)
                    }
                    .font(.subheadline.weight(.semibold))
                    if truncated { Text(L10n.mpExportTruncated).font(.caption).foregroundStyle(.secondaryText) }
                    ShareLink(item: csv) {
                        Label { Text(L10n.mpExportCSV) } icon: { Image(systemName: "tablecells") }
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(.glass)
                    if let pdf {
                        ShareLink(item: pdf) {
                            Label { Text(L10n.mpExportPDF) } icon: { Image(systemName: "doc.richtext") }
                                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        }
                        .buttonStyle(.glass)
                    }
                    Button(String(localized: L10n.mpExportAgain)) { clearFiles(); phase = .idle }
                        .font(.footnote.weight(.semibold))
                }
            }
        case let .failed(message):
            VStack(spacing: 12) {
                Text(message).font(.subheadline).foregroundStyle(Palette.dangerText)
                PrimaryButton(L10n.mpExportMake, symbol: "arrow.clockwise") { make() }
            }
        }
    }

    /// The files only exist to be shared; they are not kept.
    private func clearFiles() {
        if case let .ready(csv, pdf, _, _) = phase {
            try? FileManager.default.removeItem(at: csv)
            if let pdf { try? FileManager.default.removeItem(at: pdf) }
        }
    }

    private func apply(_ option: Range) {
        let calendar = Calendar.current
        let now = Date()
        let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        switch option {
        case .thisMonth:
            from = startOfMonth; to = now
        case .lastMonth:
            from = calendar.date(byAdding: .month, value: -1, to: startOfMonth) ?? now
            to = calendar.date(byAdding: .day, value: -1, to: startOfMonth) ?? now
        case .threeMonths:
            from = calendar.date(byAdding: .month, value: -3, to: startOfMonth) ?? now; to = now
        case .thisYear:
            from = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now; to = now
        case .custom: break
        }
    }

    private func make() {
        phase = .working
        let calendar = Calendar.current
        // `to` is a day, and the server's range ends before its upper bound.
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        // A year at most: the server answers for no more, and a longer range
        // would be refused after the wait.
        let start = max(calendar.startOfDay(for: from), calendar.date(byAdding: .day, value: -366, to: end) ?? from)
        let code = picked.isEmpty ? currency : picked
        Task {
            do {
                let answer = try await moneyPlus.exportCSV(homeID, code, start, end)
                guard let text = answer.url, let remote = URL(string: text) else {
                    phase = .failed(String(localized: L10n.mpExportFailed))
                    return
                }
                let (downloaded, response) = try await URLSession.shared.download(from: remote)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    try? FileManager.default.removeItem(at: downloaded)
                    phase = .failed(String(localized: L10n.mpExportFailed))
                    return
                }
                let csv = FileManager.default.temporaryDirectory.appendingPathComponent(answer.fileName)
                try? FileManager.default.removeItem(at: csv)
                try FileManager.default.moveItem(at: downloaded, to: csv)
                let pdf = answer.report.flatMap { MoneyPDF.render($0, fileName: answer.fileName) }
                phase = .ready(csv: csv, pdf: pdf, rows: answer.rows, truncated: answer.truncated)
            } catch {
                phase = .failed(AppError(error).errorDescription ?? String(localized: L10n.mpExportFailed))
            }
        }
    }
}
