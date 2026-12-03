import Foundation

/// What a receipt's text says, as far as a heuristic can tell: the shop, the
/// date, the total and the lines. Pure text in, values out, so it can be tested
/// without a camera; `ReceiptScanner` feeds it the rows Vision read.
///
/// Prices are whole minor units. A discount is a negative line. Everything is a
/// guess a person confirms on the composer, never a write.
public struct ParsedReceipt: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var name: String
        public var amount: Int
    }

    public var merchant: String?
    public var date: Date?
    /// The receipt's own total, when it names one; else the lines' sum.
    public var total: Int?
    public var lines: [Line]
    /// "EUR", "SEK", "TRY"... when the text names one.
    public var currency: String?
}

public enum ReceiptParser {

    // MARK: Vocabulary (English, Turkish, Swedish)

    /// The words of the line that carries what is to be paid, strongest first.
    private static let strongTotals = [
        "att betala", "summa att betala", "amount due", "total due", "balance due",
        "grand total", "genel toplam", "odenecek", "ödenecek", "tutar", "totalt att betala",
    ]
    private static let totalWords = ["total", "toplam", "summa", "totalt", "sum"]
    /// Not a line of goods, and not the total either.
    private static let skipWords = [
        "subtotal", "sub total", "ara toplam", "delsumma", "moms", "vat", "kdv", "tax", "mva",
        "change", "para üstü", "para ustu", "växel", "vaxel", "cash", "nakit", "kontant",
        "card", "kart", "kort", "visa", "mastercard", "amex", "debit", "credit", "bankkort",
        "avrundning", "öresavrundning", "rounding", "yuvarlama", "tip", "bahşiş", "dricks",
        "tel", "org", "fiş no", "fis no", "kvitto", "receipt", "kassa", "terminal", "ref",
        "datum", "date", "tarih", "kasiyer", "cashier", "points", "poäng", "bonus", "erhållen",
        "mottaget", "tendered", "iban", "swish", "orgnr", "www", "http",
    ]
    private static let discountWords = [
        "rabatt", "discount", "indirim", "kampanj", "avdrag", "kupong", "coupon", "kupon", "promo",
    ]
    private static let currencyMarkers: [(String, String)] = [
        ("sek", "SEK"), (" kr", "SEK"), ("₺", "TRY"), (" tl", "TRY"), ("try", "TRY"),
        ("€", "EUR"), ("eur", "EUR"), ("$", "USD"), ("usd", "USD"), ("£", "GBP"), ("gbp", "GBP"),
    ]

    // MARK: Entry

    public static func parse(rows rawRows: [String], now: Date = Date()) -> ParsedReceipt {
        let rows = rawRows
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var result = ParsedReceipt(merchant: nil, date: nil, total: nil, lines: [], currency: nil)
        result.merchant = merchant(in: rows)
        result.date = rows.lazy.compactMap { date(in: $0, now: now) }.first
        result.currency = currency(in: rows)

        // Goods come before the first subtotal or total; what follows is
        // payment, tax and change.
        var goodsEnded = false
        var totals: [(strong: Bool, amount: Int)] = []
        var allPrices: [Int] = []

        for row in rows {
            let lower = row.lowercased()
            guard let priced = trailingPrice(in: row) else { continue }
            allPrices.append(priced.amount)

            if hasWord(lower, in: strongTotals), isShortLine(lower) {
                totals.append((true, abs(priced.amount)))
                goodsEnded = true
                continue
            }
            let isSubtotal = hasWord(lower, in: ["subtotal", "sub total", "ara toplam", "delsumma"])
            if isSubtotal { goodsEnded = true; continue }
            if hasWord(lower, in: totalWords), isShortLine(lower), !hasWord(lower, in: ["moms", "vat", "kdv", "tax", "mva"]) {
                totals.append((false, abs(priced.amount)))
                goodsEnded = true
                continue
            }
            if goodsEnded { continue }
            if hasWord(lower, in: skipWords) { continue }

            var amount = priced.amount
            if hasWord(lower, in: discountWords), amount > 0 { amount = -amount }
            let name = cleaned(priced.name)
            result.lines.append(.init(name: name.isEmpty ? "—" : name, amount: amount))
        }

        // The strongest named total; else the last "total"; else the biggest
        // price on the page, else the lines' sum.
        if let strong = totals.last(where: { $0.strong }) {
            result.total = strong.amount
        } else if let last = totals.last {
            result.total = last.amount
        } else if let biggest = allPrices.max(), biggest > 0, result.lines.isEmpty {
            result.total = biggest
        } else if !result.lines.isEmpty {
            result.total = result.lines.reduce(0) { $0 + $1.amount }
        }
        return result
    }

    // MARK: Prices

    /// The price at the end of a row, and the words before it. `-12,50`, `12,50-`
    /// and `(12,50)` are all negative.
    static func trailingPrice(in row: String) -> (name: String, amount: Int)? {
        var tokens = row.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        // Peel what trails a price: currency words, a tax class letter, a star.
        var index = tokens.count - 1
        while index >= 0 {
            let token = tokens[index]
            if let amount = price(token) {
                // "12,50 EUR": the price is the token we stopped on.
                let name = tokens[..<index].joined(separator: " ")
                return (name, amount)
            }
            let bare = token.lowercased().trimmingCharacters(in: .punctuationCharacters)
            let ignorable = bare.count <= 1 || ["kr", "tl", "sek", "eur", "try", "usd", "gbp", "x"].contains(bare)
                || token.hasPrefix("%") || token.hasSuffix("%") || token == "*"
            guard ignorable else { return nil }
            index -= 1
        }
        tokens.removeAll()
        return nil
    }

    /// One token as minor units: needs a decimal separator and two digits after
    /// it. `1.234,56`, `1,234.56`, `12.50`, `12,50` all read.
    static func price(_ raw: String) -> Int? {
        var token = raw
        var negative = false
        if token.hasPrefix("(") && token.hasSuffix(")") { negative = true; token = String(token.dropFirst().dropLast()) }
        if token.hasPrefix("-") || token.hasPrefix("−") { negative = true; token.removeFirst() }
        if token.hasSuffix("-") { negative = true; token.removeLast() }
        token = token.trimmingCharacters(in: CharacterSet(charactersIn: "€$£₺*"))
        for suffix in ["kr", "KR", "TL", "tl", "SEK"] where token.hasSuffix(suffix) {
            token = String(token.dropLast(suffix.count))
        }
        guard let last = token.lastIndex(where: { $0 == "," || $0 == "." }) else { return nil }
        let cents = token[token.index(after: last)...]
        guard cents.count == 2, cents.allSatisfy(\.isNumber) else { return nil }
        let whole = token[..<last].filter { $0.isNumber }
        guard !whole.isEmpty || token.startsWith(char: last), whole.count <= 9 else { return nil }
        // Anything but digits and separators means this is a word, not a price.
        guard token.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) else { return nil }
        let value = (Int(whole) ?? 0) * 100 + (Int(cents) ?? 0)
        return negative ? -value : value
    }

    /// A one-word keyword has to be a whole word of the row ("tax" is not in
    /// "taxi"); only a phrase is matched as text.
    private static func hasWord(_ lower: String, in words: [String]) -> Bool {
        let tokens = Set(lower.split(whereSeparator: { !$0.isLetter }).map(String.init))
        return words.contains { $0.contains(" ") ? lower.contains($0) : tokens.contains($0) }
    }

    /// A line that is a total says little besides the keyword and the amount.
    private static func isShortLine(_ lower: String) -> Bool {
        lower.split(whereSeparator: { !$0.isLetter }).count <= 3
    }

    private static func cleaned(_ name: String) -> String {
        var text = name
        // "2 x" or "2x" quantity prefix, and runs of dots and dashes.
        let parts = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if parts.count >= 2, Int(parts[0].replacingOccurrences(of: "x", with: "")) != nil,
           parts[1].lowercased() == "x" || parts[0].lowercased().hasSuffix("x") {
            text = parts.dropFirst(parts[1].lowercased() == "x" ? 2 : 1).joined(separator: " ")
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .-_*:"))
        return String(text.prefix(60))
    }

    // MARK: Shop, date, currency

    private static func merchant(in rows: [String]) -> String? {
        for row in rows.prefix(6) {
            let lower = row.lowercased()
            let letters = row.filter(\.isLetter).count
            guard letters >= 3, trailingPrice(in: row) == nil,
                  !hasWord(lower, in: skipWords), date(in: row, now: Date()) == nil,
                  !row.contains("@") else { continue }
            return String(row.prefix(40)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// `dd.mm.yyyy`, `dd/mm/yy`, `yyyy-mm-dd`, within three years back and a day
    /// ahead (a receipt from the future is a misread).
    static func date(in row: String, now: Date) -> Date? {
        let calendar = Calendar(identifier: .gregorian)
        let separators = CharacterSet(charactersIn: "./-")
        for token in row.split(whereSeparator: { $0 == " " || $0 == "," }) {
            let parts = token.components(separatedBy: separators)
            guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
                  let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2]) else { continue }
            var comps = DateComponents()
            if parts[0].count == 4 { comps.year = a; comps.month = b; comps.day = c }
            else { comps.day = a; comps.month = b; comps.year = c < 100 ? 2000 + c : c }
            guard let date = calendar.date(from: comps),
                  calendar.dateComponents([.month, .day], from: date).month == comps.month else { continue }
            let earliest = calendar.date(byAdding: .year, value: -3, to: now) ?? now
            let latest = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            if date >= earliest && date <= latest { return date }
        }
        return nil
    }

    private static func currency(in rows: [String]) -> String? {
        let text = " " + rows.joined(separator: "\n").lowercased()
        return currencyMarkers.first { text.contains($0.0) }?.1
    }
}

private extension String {
    func startsWith(char: String.Index) -> Bool { startIndex == char }
}
