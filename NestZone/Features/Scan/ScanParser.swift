import Foundation

/// What the scanner could read off a receipt or a bill. Everything it is not
/// sure of is `nil`: the person fills it in, and nothing is made up for them.
///
/// Amounts are hundredths, whatever the currency; the composer converts.
public struct ScanDraft: Equatable, Sendable {
    public var merchant: String?
    /// The day on the receipt.
    public var date: Date?
    /// The day a bill wants to be paid by.
    public var dueDate: Date?
    /// Only a total the paper names itself. Lines are never added up to
    /// invent one.
    public var total: Int?
    public var currency: String?
    /// The currency is only a bare "$", which many countries write.
    public var isBareDollar: Bool
    /// A receipt's goods; a bill has none.
    public var lines: [ParsedReceipt.Line]

    public init(
        merchant: String? = nil, date: Date? = nil, dueDate: Date? = nil,
        total: Int? = nil, currency: String? = nil, isBareDollar: Bool = false,
        lines: [ParsedReceipt.Line] = []
    ) {
        self.merchant = merchant
        self.date = date
        self.dueDate = dueDate
        self.total = total
        self.currency = currency
        self.isBareDollar = isBareDollar
        self.lines = lines
    }
}

/// Turns the rows Vision read into a draft. Pure text in, values out, so it is
/// tested without a camera. Turkish, Swedish and English paper.
///
/// Its own vocabulary, matched after folding accents and the Turkish dotted and
/// dotless i: `"İNDİRİM".lowercased()` is not `"indirim"`, and OCR drops accents
/// as often as it keeps them. Single prices are read by `ReceiptParser`.
public enum ScanParser {

    public enum Kind: String, CaseIterable, Sendable {
        case receipt, bill
    }

    // MARK: Words (all folded)

    private static let strongTotals = [
        "att betala", "amount due", "total due", "balance due", "amount payable",
        "grand total", "genel toplam", "odenecek", "toplam tutar", "total amount", "to pay",
    ]
    private static let weakTotals: Set<String> = ["total", "toplam", "summa", "totalt", "tutar", "belopp", "sum"]
    private static let subtotals = ["subtotal", "sub total", "ara toplam", "delsumma"]
    private static let taxWords: Set<String> = ["moms", "vat", "kdv", "topkdv", "tax", "mva"]
    private static let discountWords: Set<String> = [
        "rabatt", "discount", "indirim", "kampanj", "avdrag", "kupong", "coupon", "kupon", "promo",
    ]
    /// "Toplam indirim", "Rabatter": a total of what came off, not what to pay.
    private static let discountTotalWords: Set<String> = [
        "indirimler", "indirimi", "indiriminiz", "rabatter", "rabatten",
    ]
    /// Rows that only say what was saved: neither a total nor goods.
    private static let savingsPrefixes = [
        "saving", "saved", "kazanc", "sparat", "sparade", "tasarruf", "besparing",
    ]
    /// Shopping-list endings in English, Turkish and Swedish.
    private static let plurals = ["s", "es", "lar", "ler", "ar", "er", "or"]
    /// Where people write "$" (or pesos) and mean their own.
    private static let dollarCurrencies: Set<String> = [
        "USD", "AUD", "BBD", "BMD", "BND", "BSD", "BZD", "CAD", "FJD", "GYD", "HKD", "JMD", "KYD",
        "LRD", "NAD", "NZD", "SBD", "SGD", "SRD", "TTD", "TWD", "XCD", "ARS", "CLP", "COP", "CUP",
        "DOP", "MXN", "UYU",
    ]
    private static let notGoods: Set<String> = [
        "change", "vaxel", "cash", "nakit", "kontant", "card", "kart", "kort", "visa", "mastercard",
        "amex", "debit", "credit", "bankkort", "kredi", "avrundning", "oresavrundning", "rounding",
        "yuvarlama", "tip", "bahsis", "dricks", "tel", "org", "orgnr", "fis", "kvitto", "receipt",
        "kassa", "terminal", "ref", "datum", "date", "tarih", "saat", "kasiyer", "cashier", "points",
        "poang", "bonus", "mottaget", "tendered", "iban", "swish", "www", "http", "vkn", "tckn",
        "ettn", "faktura", "fatura", "invoice", "ocr", "bankgiro", "plusgiro", "para",
    ]
    private static let dueWords = [
        "due date", "due", "pay by", "payment due", "son odeme", "vade", "forfallodag",
        "forfallodatum", "forfaller", "oss tillhanda", "betala senast", "betalas senast",
    ]

    // MARK: Entry

    public static func parse(rows rawRows: [String], kind: Kind, now: Date = Date()) -> ScanDraft {
        let rows = rawRows
            .map { tidy($0) }
            .filter { !$0.isEmpty }
        let folded = rows.map { fold($0) }

        var draft = ScanDraft()
        draft.merchant = merchant(rows: rows, folded: folded, now: now)
        draft.currency = currency(folded)
        draft.isBareDollar = draft.currency == "USD"
            && !folded.contains { $0.contains("us$") || $0.firstMatch(of: /(?:^|[^a-z])usd(?![a-z])/) != nil }
        if kind == .bill {
            draft.dueDate = dueDate(rows: rows, folded: folded, now: now)
        }
        draft.date = zip(rows, folded).lazy
            .filter { !mentions($0.1, dueWords) }
            .compactMap { day(in: $0.0, now: now, past: true) }
            .first
        draft.total = total(rows: rows, folded: folded)
        if kind == .receipt {
            draft.lines = lines(rows: rows, folded: folded)
        }
        return draft
    }

    // MARK: Text

    static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "İ", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ı", with: "i")
    }

    /// Vision's habits: a gap after the decimal comma, odd spaces.
    private static func tidy(_ row: String) -> String {
        row.replacingOccurrences(of: "\u{00A0}", with: " ")
            // Turkish tills print "*-20,00".
            .replacingOccurrences(of: "*-", with: "-")
            .replacing(/(\d),\s(\d{2})(?!\d)/) { "\($0.1),\($0.2)" }
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether a receipt line names a thing on the shopping list: its words,
    /// whole and in order, the last one allowed a plural ending on either side.
    /// So "egg" finds "Eggs" and never "Eggplant".
    static func names(_ line: String, item: String) -> Bool {
        func tokens(_ text: String) -> [String] {
            fold(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        }
        let wanted = tokens(item)
        let found = tokens(line)
        guard let last = wanted.last, wanted.joined().count >= 3, found.count >= wanted.count else { return false }
        return (0...(found.count - wanted.count)).contains { start in
            let run = found[start..<(start + wanted.count)]
            guard run.dropLast().elementsEqual(wanted.dropLast()), let end = run.last else { return false }
            return end == last || plurals.contains { end == last + $0 || last == end + $0 }
        }
    }

    /// The currency to file the paper under, given the house's own.
    static func currency(of draft: ScanDraft, house: String) -> String {
        guard let read = draft.currency else { return house }
        // "kr" is read as Swedish; a Norwegian or Danish house means its own.
        if read == "SEK", ["NOK", "DKK", "ISK"].contains(house) { return house }
        if draft.isBareDollar, dollarCurrencies.contains(house) { return house }
        return read
    }

    private static func isSavings(_ folded: String) -> Bool {
        words(folded).contains { word in
            word == "save" || word == "sparar" || savingsPrefixes.contains { word.hasPrefix($0) }
        }
    }

    private static func words(_ folded: String) -> [String] {
        folded.split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    /// A phrase as text; a single word only as a whole word ("tax" is not in
    /// "taxi").
    private static func mentions(_ folded: String, _ list: some Sequence<String>) -> Bool {
        let tokens = Set(words(folded))
        return list.contains { $0.contains(" ") ? folded.contains($0) : tokens.contains($0) }
    }

    // MARK: Total

    private enum Strength { case strong, weak }

    private static func strength(of folded: String) -> Strength? {
        if mentions(folded, subtotals) || mentions(folded, discountWords)
            || mentions(folded, discountTotalWords) || isSavings(folded) { return nil }
        let count = words(folded).count
        if mentions(folded, strongTotals), count <= 6 { return .strong }
        if mentions(folded, weakTotals), !mentions(folded, taxWords), count <= 4 { return .weak }
        return nil
    }

    private static func total(rows: [String], folded: [String]) -> Int? {
        var strong: Int?
        var weak: Int?
        for index in rows.indices {
            guard let kind = strength(of: folded[index]) else { continue }
            var amount = totalAmount(rows[index])
            // Vision sometimes reads the word and the figure as two rows.
            if amount == nil, rows.indices.contains(index + 1), words(folded[index + 1]).count <= 1 {
                amount = totalAmount(rows[index + 1])
            }
            guard let amount, amount > 0 else { continue }
            switch kind {
            case .strong: strong = amount
            case .weak: weak = amount
            }
        }
        return strong ?? weak
    }

    /// The figure on a total's row: a price with cents, or whole kronor or lira
    /// when the row names the currency. Thousands may be spaced here.
    private static func totalAmount(_ row: String) -> Int? {
        let joined = row.replacing(/(^|[^\d.,])(\d{1,3}) (\d{3}(?:[.,]\d{2})?)(?![\d.,])/) { "\($0.1)\($0.2)\($0.3)" }
        if let priced = ReceiptParser.trailingPrice(in: joined) { return abs(priced.amount) }
        let folded = fold(joined)
        if let match = folded.firstMatch(of: /(?:^|\s)(\d{1,7})\s?(?:kr|sek|tl|₺)(?![a-z])/),
           let whole = Int(match.1) {
            return whole * 100
        }
        if let match = folded.firstMatch(of: /(?:sek|₺|tl)\s?(\d{1,7})(?![\d.,])/), let whole = Int(match.1) {
            return whole * 100
        }
        return nil
    }

    // MARK: Lines

    private static func lines(rows: [String], folded: [String]) -> [ParsedReceipt.Line] {
        var found: [ParsedReceipt.Line] = []
        for index in rows.indices {
            let low = folded[index]
            // Goods come before the first subtotal or total; payment, tax and
            // change follow it.
            if mentions(low, subtotals) || strength(of: low) != nil { break }
            guard let priced = ReceiptParser.trailingPrice(in: rows[index]),
                  !isSavings(low), !mentions(low, notGoods), !mentions(low, taxWords), !mentions(low, dueWords)
            else { continue }
            var amount = priced.amount
            if mentions(low, discountWords), amount > 0 { amount = -amount }
            let name = cleaned(priced.name)
            guard name.filter(\.isLetter).count >= 2 else { continue }
            found.append(ParsedReceipt.Line(name: name, amount: amount))
        }
        return found
    }

    private static func cleaned(_ name: String) -> String {
        var parts = name.split(separator: " ").map(String.init)
        // Tax rate ("%8"), a "2 x" or "2x" count, and the star before a price.
        parts.removeAll { $0.hasPrefix("%") || $0 == "*" }
        if let first = parts.first, first.lowercased().hasSuffix("x"), Int(first.dropLast()) != nil {
            parts.removeFirst()
        } else if parts.count >= 2, Int(parts[0]) != nil, parts[1].lowercased() == "x" {
            parts.removeFirst(2)
        }
        let text = parts.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .-_*:"))
        return String(text.prefix(60))
    }

    // MARK: Shop, currency

    private static func merchant(rows: [String], folded: [String], now: Date) -> String? {
        for index in rows.indices.prefix(6) {
            let row = rows[index]
            guard row.filter(\.isLetter).count >= 3,
                  ReceiptParser.trailingPrice(in: row) == nil,
                  !mentions(folded[index], notGoods), !mentions(folded[index], dueWords),
                  strength(of: folded[index]) == nil,
                  day(in: row, now: now, past: false) == nil,
                  !row.contains("@") else { continue }
            return String(row.trimmingCharacters(in: CharacterSet(charactersIn: " *-=_#")).prefix(40))
        }
        return nil
    }

    private static func currency(_ folded: [String]) -> String? {
        let text = folded.joined(separator: "\n")
        if text.contains("₺") || text.firstMatch(of: /(?:\d|\s)tl(?![a-z])/) != nil { return "TRY" }
        if text.firstMatch(of: /(?:\d|\s)(?:sek|kr|kronor)(?![a-z])/) != nil { return "SEK" }
        if text.contains("€") || text.firstMatch(of: /(?:^|[^a-z])eur(?![a-z])/) != nil { return "EUR" }
        if text.contains("£") || text.firstMatch(of: /(?:^|[^a-z])gbp(?![a-z])/) != nil { return "GBP" }
        if text.contains("$") || text.firstMatch(of: /(?:^|[^a-z])usd(?![a-z])/) != nil { return "USD" }
        return nil
    }

    // MARK: Days

    private static let months: [String: Int] = {
        let names: [[String]] = [
            ["jan", "january", "ocak", "januari"], ["feb", "february", "subat", "februari"],
            ["mar", "march", "mart", "mars"], ["apr", "april", "nisan"],
            ["may", "mayis", "maj"], ["jun", "june", "haziran", "juni"],
            ["jul", "july", "temmuz", "juli"], ["aug", "august", "agustos", "augusti"],
            ["sep", "sept", "september", "eylul"], ["oct", "october", "ekim", "okt", "oktober"],
            ["nov", "november", "kasim"], ["dec", "december", "aralik"],
        ]
        var map: [String: Int] = [:]
        for (index, list) in names.enumerated() {
            for name in list { map[name] = index + 1 }
        }
        return map
    }()

    private static func dueDate(rows: [String], folded: [String], now: Date) -> Date? {
        for index in rows.indices where mentions(folded[index], dueWords) {
            if let found = day(in: rows[index], now: now, past: false) { return found }
            if rows.indices.contains(index + 1), let found = day(in: rows[index + 1], now: now, past: false) {
                return found
            }
        }
        return nil
    }

    /// A date written out with its year. `past` is a receipt: three years back
    /// and a day ahead. Otherwise a year back and two ahead.
    static func day(in row: String, now: Date, past: Bool) -> Date? {
        let text = fold(row)
        var candidates: [(year: Int, month: Int, day: Int)] = []
        if let m = text.firstMatch(of: /(?:^|\D)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)/),
           let y = Int(m.1), let mo = Int(m.2), let d = Int(m.3) {
            candidates.append((y, mo, d))
        }
        if let m = text.firstMatch(of: /(?:^|[^\d.,])(\d{1,2})[.\/-](\d{1,2})[.\/-](\d{4}|\d{2})(?![\d.,])/),
           let a = Int(m.1), let b = Int(m.2), var y = Int(m.3) {
            if y < 100 { y += 2000 }
            // Day first, unless only the other way round is a date.
            candidates.append(b > 12 && a <= 12 ? (y, a, b) : (y, b, a))
        }
        if let m = text.firstMatch(of: /(?:^|\D)(\d{1,2})\.?\s+([a-z]{3,9})\.?,?\s+(\d{4})(?!\d)/),
           let d = Int(m.1), let mo = months[String(m.2)], let y = Int(m.3) {
            candidates.append((y, mo, d))
        }
        if let m = text.firstMatch(of: /(?:^|[^a-z])([a-z]{3,9})\.?\s+(\d{1,2}),?\s+(\d{4})(?!\d)/),
           let mo = months[String(m.1)], let d = Int(m.2), let y = Int(m.3) {
            candidates.append((y, mo, d))
        }
        let calendar = Calendar(identifier: .gregorian)
        let earliest = calendar.date(byAdding: .year, value: past ? -3 : -1, to: now) ?? now
        let latest = calendar.date(byAdding: past ? .day : .year, value: past ? 1 : 2, to: now) ?? now
        for item in candidates {
            var parts = DateComponents()
            parts.year = item.year
            parts.month = item.month
            parts.day = item.day
            parts.hour = 12
            guard let date = calendar.date(from: parts),
                  calendar.component(.month, from: date) == item.month,
                  date >= earliest, date <= latest else { continue }
            return date
        }
        return nil
    }
}
