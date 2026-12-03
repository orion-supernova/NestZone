import UIKit

/// The export's PDF, laid out on the phone from the figures the server sent
/// (`ExportReport`): a title, the total, where it went, who paid and who owes
/// their share, and the lines, paginated. Plain on purpose: it is printed or
/// forwarded to somebody who has never seen the app.
enum MoneyPDF {
    private static let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private static let margin: CGFloat = 40

    static func render(_ report: ExportReport, fileName: String) -> URL? {
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let name = fileName.replacingOccurrences(of: ".csv", with: ".pdf")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let currency = report.currency
        func money(_ value: Int) -> String { Money.text(value, currency: currency) }

        do {
            try renderer.writePDF(to: url) { context in
                var y = margin
                func newPage() { context.beginPage(); y = margin }
                func ensure(_ height: CGFloat) { if y + height > page.height - margin { newPage() } }

                @discardableResult
                func draw(_ text: String, font: UIFont, color: UIColor = .label, x: CGFloat = margin, width: CGFloat? = nil, align: NSTextAlignment = .left) -> CGFloat {
                    let style = NSMutableParagraphStyle()
                    style.alignment = align
                    style.lineBreakMode = .byTruncatingTail
                    let w = width ?? page.width - margin * 2
                    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
                    let height = ceil(font.lineHeight)
                    (text as NSString).draw(in: CGRect(x: x, y: y, width: w, height: height), withAttributes: attributes)
                    return height
                }
                func row(_ left: String, _ right: String, font: UIFont = .systemFont(ofSize: 11), color: UIColor = .label) {
                    ensure(18)
                    let half = (page.width - margin * 2) * 0.62
                    let h = draw(left, font: font, color: color, width: half)
                    draw(right, font: font, color: color, x: margin + half, width: page.width - margin * 2 - half, align: .right)
                    y += h + 5
                }
                func heading(_ text: String) {
                    ensure(40)
                    y += 14
                    y += draw(text.uppercased(), font: .systemFont(ofSize: 10, weight: .semibold), color: .secondaryLabel) + 6
                }

                context.beginPage()
                y += draw(report.title, font: .systemFont(ofSize: 24, weight: .bold)) + 4
                y += draw("\(report.from) – \(report.to)", font: .systemFont(ofSize: 12), color: .secondaryLabel) + 18
                y += draw(money(report.total), font: .monospacedDigitSystemFont(ofSize: 32, weight: .bold)) + 2
                y += draw(String(localized: L10n.mpPdfSpentIn(report.expenseCount)), font: .systemFont(ofSize: 12), color: .secondaryLabel) + 4
                if report.paymentCount > 0 {
                    y += draw(String(localized: L10n.mpPdfPayments(report.paymentCount, money(report.paymentsTotal))), font: .systemFont(ofSize: 12), color: .secondaryLabel)
                }

                heading(String(localized: L10n.mpPdfCategories))
                for line in report.categories {
                    let category = SpendCategory(rawValue: line.category) ?? .other
                    row(String(localized: category.title), money(line.total))
                }

                heading(String(localized: L10n.mpPdfPeople))
                row(String(localized: L10n.mpPdfPaidShare), "", font: .systemFont(ofSize: 10), color: .secondaryLabel)
                for person in report.people {
                    row(person.name, "\(money(person.paid))  /  \(money(person.share))")
                }

                heading(String(localized: L10n.mpPdfLines))
                for line in report.rows {
                    row("\(line.date)  \(line.title)", money(line.amount))
                }
                if report.rowsTruncated {
                    y += draw(String(localized: L10n.mpPdfTruncated), font: .italicSystemFont(ofSize: 10), color: .secondaryLabel)
                }
            }
            return url
        } catch {
            return nil
        }
    }
}
