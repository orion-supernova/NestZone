import Foundation

/// One run of text the camera read off a page, where it stands and how tall
/// it is. Coordinates are Vision's: 0...1 across the page, origin bottom-left,
/// so a larger `y` is higher up.
public struct CookbookTextBox: Equatable, Sendable {
    public var text: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(text: String, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
}

/// What a cookbook page said, as far as it could be told: a draft for the
/// person to check, never a recipe.
public struct ScannedRecipe: Equatable, Sendable {
    public var title: String?
    public var summary: String?
    public var servings: Int?
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var ingredients: [String] = []
    public var steps: [String] = []

    public init(
        title: String? = nil, summary: String? = nil, servings: Int? = nil,
        prepMinutes: Int? = nil, cookMinutes: Int? = nil,
        ingredients: [String] = [], steps: [String] = []
    ) {
        self.title = title
        self.summary = summary
        self.servings = servings
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.ingredients = ingredients
        self.steps = steps
    }

    /// Nothing worth putting in the composer: no ingredient, no step and no
    /// title. A page with only one of them still helps, so it is kept.
    public var isEmpty: Bool {
        ingredients.isEmpty && steps.isEmpty && (title ?? "").isEmpty
    }
}

/// Reads the recognised text of one or more cookbook pages into a
/// `ScannedRecipe`. Pure and total: any input, however odd, gives an answer,
/// and the work is bounded by the caps below, so a page of noise costs a few
/// milliseconds and never a crash.
///
/// It is a heuristic and says so: headings in English, Turkish and Swedish
/// start the ingredient and method blocks, and a page without headings falls
/// back to what a line looks like (a quantity and a unit is an ingredient, a
/// numbered or long sentence is a step).
public enum CookbookPageParser {
    // MARK: Bounds

    static let maxPages = 12
    static let maxBoxesPerPage = 800
    static let maxLineLength = 400
    static let maxIngredients = 80
    static let maxSteps = 40
    static let maxTitleLength = 120
    static let maxSummaryLength = 280

    // MARK: Entry

    public static func parse(pages: [[CookbookTextBox]], locale: Locale = .current) -> ScannedRecipe {
        var lines: [Line] = []
        for (index, page) in pages.prefix(maxPages).enumerated() {
            lines.append(contentsOf: readingOrder(of: page, pageIndex: index))
        }
        guard !lines.isEmpty else { return ScannedRecipe() }

        var result = ScannedRecipe()
        var rest: [Line] = []

        // Servings and times are read from any line that says them, and those
        // lines leave the text: "Serves 4" is not an ingredient.
        for line in lines {
            var claimed = false
            if let yield = servings(in: line.text) {
                if result.servings == nil { result.servings = yield }
                claimed = true
            }
            let timed = times(in: line.text)
            for (kind, minutes) in timed {
                switch kind {
                case .prep where result.prepMinutes == nil: result.prepMinutes = minutes
                case .cook where result.cookMinutes == nil: result.cookMinutes = minutes
                default: break
                }
            }
            if !timed.isEmpty { claimed = true }
            if !claimed { rest.append(line) }
        }

        let sections = split(rest)
        result.title = title(from: sections.head, locale: locale)

        var ingredientLines = sections.ingredients
        var methodLines = sections.method
        // A page without headings: sort the lines by what they look like.
        if ingredientLines.isEmpty && methodLines.isEmpty {
            let sorted = sortByShape(sections.head, title: result.title)
            ingredientLines = sorted.ingredients
            methodLines = sorted.method
        } else {
            // The blurb is only the blurb where headings say what the rest is.
            result.summary = summary(from: sections.head, title: result.title)
        }
        // Headed "Ingredients" but never "Method": the steps follow the list.
        if methodLines.isEmpty, let cut = ingredientLines.firstIndex(where: { isNumberedStep($0.text) || ($0.text.count >= 60 && !startsWithQuantity($0.text)) }) {
            methodLines = Array(ingredientLines[cut...])
            ingredientLines = Array(ingredientLines[..<cut])
        }
        result.ingredients = Array(ingredients(from: ingredientLines).prefix(maxIngredients))
        result.steps = Array(steps(from: methodLines).prefix(maxSteps))
        return result
    }

    // MARK: Lines

    struct Line: Equatable {
        var text: String
        var minY: Double
        var maxY: Double
        var height: Double
        var page: Int
    }

    /// Boxes in the order a person reads them: columns one after the other,
    /// top to bottom in each, a heading that spans both columns between them.
    static func readingOrder(of boxes: [CookbookTextBox], pageIndex: Int) -> [Line] {
        let clean = boxes.prefix(maxBoxesPerPage).compactMap { box -> CookbookTextBox? in
            guard box.x.isFinite, box.y.isFinite, box.width.isFinite, box.height.isFinite,
                  box.width > 0, box.height > 0,
                  abs(box.x) < 4, abs(box.y) < 4, box.width < 4, box.height < 4 else { return nil }
            let text = box.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            var copy = box
            copy.text = String(text.prefix(maxLineLength))
            return copy
        }
        guard !clean.isEmpty else { return [] }

        guard let gutter = gutter(in: clean) else {
            return rows(from: clean, page: pageIndex)
        }
        var output: [Line] = []
        var left: [CookbookTextBox] = []
        var right: [CookbookTextBox] = []
        func flush() {
            output.append(contentsOf: rows(from: left, page: pageIndex))
            output.append(contentsOf: rows(from: right, page: pageIndex))
            left = []
            right = []
        }
        for box in clean.sorted(by: { $0.midY > $1.midY }) {
            if box.x < gutter.lowerBound && box.x + box.width > gutter.upperBound {
                flush()
                output.append(contentsOf: rows(from: [box], page: pageIndex))
            } else if box.midX < gutter.lowerBound + (gutter.upperBound - gutter.lowerBound) / 2 {
                left.append(box)
            } else {
                right.append(box)
            }
        }
        flush()
        return output
    }

    /// The empty strip between two columns, if the page has two: a stretch of
    /// the page's width that no narrow box covers, with real text (not a
    /// table's quantities) standing on each side of it.
    static func gutter(in boxes: [CookbookTextBox]) -> ClosedRange<Double>? {
        let narrow = boxes.filter { $0.width < 0.5 }
        guard narrow.count >= 8 else { return nil }
        let bins = 50
        var covered = [Int](repeating: 0, count: bins)
        for box in narrow {
            let low = min(max(box.x, 0), 1)
            let high = min(max(box.x + box.width, 0), 1)
            let first = min(bins - 1, Int((low * Double(bins)).rounded(.down)))
            let last = max(first, min(bins - 1, Int((high * Double(bins)).rounded(.down))))
            for bin in first...last { covered[bin] += 1 }
        }
        // The longest empty run in the middle 40% of the page.
        var best: (start: Int, length: Int)?
        var runStart: Int?
        for bin in 15...35 {
            if covered[bin] == 0 {
                if runStart == nil { runStart = bin }
                let length = bin - (runStart ?? bin) + 1
                if length > (best?.length ?? 0) { best = (runStart ?? bin, length) }
            } else {
                runStart = nil
            }
        }
        guard let best, best.length >= 2 else { return nil }
        let lower = Double(best.start) / Double(bins)
        let upper = Double(best.start + best.length) / Double(bins)
        let leftBoxes = narrow.filter { $0.x + $0.width <= lower }
        let rightBoxes = narrow.filter { $0.x >= upper }
        guard leftBoxes.count >= 3, rightBoxes.count >= 3,
              median(leftBoxes.map(\.width)) >= 0.18, median(rightBoxes.map(\.width)) >= 0.18
        else { return nil }
        return lower...upper
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    /// Boxes that share a height on the page are one row, read left to right
    /// ("2 cups" and "flour" set in two cells come back as one line).
    static func rows(from boxes: [CookbookTextBox], page: Int) -> [Line] {
        guard !boxes.isEmpty else { return [] }
        var groups: [[CookbookTextBox]] = []
        for box in boxes.sorted(by: { $0.midY > $1.midY }) {
            if let reference = groups.last?.first,
               abs(reference.midY - box.midY) < max(reference.height, box.height) * 0.5 {
                groups[groups.count - 1].append(box)
            } else {
                groups.append([box])
            }
        }
        return groups.compactMap { group in
            let ordered = group.sorted { $0.x < $1.x }
            let text = ordered.map(\.text).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !isPageNumber(text) else { return nil }
            return Line(
                text: String(text.prefix(maxLineLength)),
                minY: ordered.map(\.y).min() ?? 0,
                maxY: ordered.map { $0.y + $0.height }.max() ?? 0,
                height: ordered.map(\.height).max() ?? 0,
                page: page
            )
        }
    }

    private static func isPageNumber(_ text: String) -> Bool {
        text.count <= 3 && text.allSatisfy { $0.isNumber }
    }

    // MARK: Headings

    enum Heading { case ingredients, method, stop }

    /// Compared without case, accents or punctuation, so "Gör så här:" and
    /// "GOR SA HAR" are one phrase, and Turkish dotless i is an i.
    static func fold(_ text: String) -> String {
        let plain = text.replacingOccurrences(of: "ı", with: "i").replacingOccurrences(of: "İ", with: "i")
        let folded = plain.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        var lastWasSpace = true
        for character in folded {
            if character.isLetter || character.isNumber {
                out.append(character)
                lastWasSpace = false
            } else if !lastWasSpace {
                out.append(" ")
                lastWasSpace = true
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    private static let ingredientHeadings: Set<String> = [
        "ingredients", "ingredient", "what you need", "you will need", "you ll need", "youll need",
        "malzemeler", "malzeme", "gerekli malzemeler", "gerekenler",
        "ingredienser", "ingrediens", "du behover", "det har behover du", "dessa behover du", "behover du",
    ]
    private static let methodHeadings: Set<String> = [
        "method", "directions", "instructions", "preparation", "steps", "how to make it", "procedure",
        "yapilisi", "hazirlanisi", "yapim", "yapim asamalari", "nasil yapilir",
        "gor sa har", "sa gor du", "tillagning", "instruktioner", "metod", "utforande",
    ]
    private static let stopHeadings: Set<String> = [
        "notes", "note", "tips", "tip", "variations", "variation", "nutrition", "nutrition facts", "per serving",
        "notlar", "not", "ipucu", "ipuclari", "puf noktasi", "besin degerleri",
        "anteckningar", "tips och tricks", "naringsvarde", "naringsinnehall",
    ]
    /// What may follow a heading's phrase on the same line ("Ingredients for
    /// the sauce"), and nothing else.
    private static let headingTails = ["for ", "till ", "icin ", "serves ", "makes ", "ger "]

    static func heading(_ text: String) -> Heading? {
        guard text.count <= 50, !text.hasSuffix(".") else { return nil }
        let folded = fold(text)
        guard !folded.isEmpty, folded.split(separator: " ").count <= 6,
              !folded.contains(where: \.isNumber) else { return nil }
        if ingredientHeadings.contains(folded) { return .ingredients }
        if methodHeadings.contains(folded) { return .method }
        if stopHeadings.contains(folded) { return .stop }
        for phrase in ingredientHeadings where folded.hasPrefix(phrase + " ") {
            let tail = folded.dropFirst(phrase.count + 1)
            if headingTails.contains(where: { tail.hasPrefix($0) }) { return .ingredients }
        }
        return nil
    }

    struct Sections {
        var head: [Line] = []
        var ingredients: [Line] = []
        var method: [Line] = []
    }

    /// Everything before the first heading is the head (title, a blurb); a
    /// heading opens its block until the next one. A "Notes" or "Tips" block
    /// is read past and left out.
    static func split(_ lines: [Line]) -> Sections {
        var sections = Sections()
        var current: Heading?
        var seenHeading = false
        for line in lines {
            if let kind = heading(line.text) {
                current = kind
                seenHeading = true
                continue
            }
            switch current {
            case .ingredients: sections.ingredients.append(line)
            case .method: sections.method.append(line)
            case .stop: break
            case nil: if !seenHeading { sections.head.append(line) }
            }
        }
        return sections
    }

    // MARK: Title and summary

    /// The tallest line of the first page's head, the first one winning a
    /// tie; a second line of the same size straight under it is the rest of
    /// the title. An all-capitals title is set in sentence case.
    static func title(from head: [Line], locale: Locale) -> String? {
        let firstPage = head.filter { $0.page == (head.first?.page ?? 0) }
        let candidates = firstPage.enumerated().filter {
            $0.element.text.contains(where: \.isLetter) && $0.element.text.count >= 2
        }
        guard let tallest = candidates.map(\.element.height).max() else { return nil }
        guard let pick = candidates.first(where: { $0.element.height >= tallest * 0.9 }) else { return nil }
        var text = pick.element.text
        let next = pick.offset + 1
        if firstPage.indices.contains(next) {
            let following = firstPage[next]
            let gap = pick.element.minY - following.maxY
            if following.height >= pick.element.height * 0.85, gap < pick.element.height * 0.8,
               !text.hasSuffix("."), text.count + following.text.count < maxTitleLength,
               following.text.contains(where: \.isLetter) {
                text += " " + following.text
            }
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let letters = text.filter(\.isLetter)
        if letters.count >= 4, letters.allSatisfy(\.isUppercase) {
            let lower = text.lowercased(with: locale)
            text = lower.prefix(1).uppercased(with: locale) + lower.dropFirst()
        }
        let capped = String(text.prefix(maxTitleLength))
        return capped.isEmpty ? nil : capped
    }

    /// A long line between the title and the first heading is the book's
    /// blurb for the dish.
    static func summary(from head: [Line], title: String?) -> String? {
        let blurb = head.filter { line in
            line.text.count >= 50 && !(title ?? "").contains(line.text)
        }
        guard !blurb.isEmpty else { return nil }
        let joined = blurb.prefix(4).map(\.text).joined(separator: " ")
        return String(joined.prefix(maxSummaryLength))
    }

    // MARK: Servings and times

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    /// "Serves 4" (the label first) and "4 kişilik" (the number first), both
    /// at the start of a short line: a step that says "divide into 4
    /// portions" is a step, not the yield.
    private static let servingPatterns: [NSRegularExpression] = [
        // A label that means servings by itself: "Serves 4", "Yield: 4", "Porsiyon: 4".
        "^\\W*(?:serves|servings?|makes|yields?|feeds|porsiyon|ki[sş]i\\s*say[ıi]s[ıi]|portioner|antal\\s+portioner)\\s*[:\\-]?\\s*(?:about\\s+|ca\\.?\\s*)?(\\d{1,3})",
        // A bare "for", "för" or "ger" needs a servings word after the number:
        // "For 20 minutes, until golden" is a step.
        "^\\W*(?:for|f[oö]r|ger)\\s+(\\d{1,3})(?:\\s*[-–]\\s*\\d{1,3})?\\s*(?:servings|portions|people|persons|portioner|personer|pers\\b|port\\b)",
        // The number first: "4 servings", "4 kişilik", "4 portioner".
        "^\\W*(\\d{1,3})(?:\\s*[-–]\\s*\\d{1,3})?\\s*(?:servings|portions|people|persons|ki[sş]ilik|ki[sş]i\\b|por[sş]iyon|portioner|portion\\b|port\\b|personer|pers\\b)",
    ].compactMap(regex)

    static func servings(in text: String) -> Int? {
        guard text.count <= 40 else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        for pattern in servingPatterns {
            guard let match = pattern.firstMatch(in: text, range: range), match.numberOfRanges > 1,
                  let numberRange = Range(match.range(at: 1), in: text),
                  let value = Int(text[numberRange]), (1...100).contains(value) else { continue }
            return value
        }
        return nil
    }

    enum TimeKind { case prep, cook, total }

    /// A label, a colon or dash, and up to two number-and-unit pairs.
    private static let timePattern = regex(
        "(?<![\\p{L}])(prep(?:aration)?(?:\\s+time)?|cook(?:ing)?(?:\\s+time)?|bak(?:e|ing)(?:\\s+time)?|total(?:\\s+time)?|time|"
            + "haz[ıi]rl[ıi]k(?:\\s+s[uü]resi)?|haz[ıi]rlama(?:\\s+s[uü]resi)?|pi[sş]irme(?:\\s+s[uü]resi)?|toplam(?:\\s+s[uü]re)?|s[uü]re|"
            + "f[oö]rberedelse(?:tid)?|tillagningstid|tillagning|ugnstid|total\\s*tid|tid)\\s*[:\\-]\\s*"
            + "((?:\\d{1,3}\\s*[\\p{L}]{1,10}\\.?\\s*){1,2})"
    )
    private static let hoursPattern = regex("(\\d{1,3})\\s*(?:h|hr|hrs|hour|hours|saat|tim|timmar|timme)\\b")
    private static let minutesPattern = regex("(\\d{1,3})\\s*(?:m|min|mins|minute|minutes|dk|dakika|minuter|minut)\\b")

    /// Labelled durations on a line ("Prep: 15 min", "Pişirme süresi: 1 saat
    /// 20 dk"). Only a label with a colon or dash counts, so "Bake for 25
    /// minutes" stays a step.
    static func times(in text: String) -> [(TimeKind, Int)] {
        guard text.count <= 90, let pattern = timePattern else { return [] }
        let whole = NSRange(text.startIndex..., in: text)
        var found: [(TimeKind, Int)] = []
        for match in pattern.matches(in: text, range: whole).prefix(3) {
            guard match.numberOfRanges > 2,
                  let labelRange = Range(match.range(at: 1), in: text),
                  let valueRange = Range(match.range(at: 2), in: text),
                  let minutes = duration(in: String(text[valueRange])), minutes > 0 else { continue }
            let label = fold(String(text[labelRange]))
            let kind: TimeKind
            if label.hasPrefix("total") || label.hasPrefix("toplam") {
                kind = .total
            } else if label.hasPrefix("prep") || label.hasPrefix("hazirl") || label.hasPrefix("forberedelse") {
                kind = .prep
            } else {
                kind = .cook
            }
            found.append((kind, min(minutes, 10080)))
        }
        return found
    }

    static func duration(in text: String) -> Int? {
        let range = NSRange(text.startIndex..., in: text)
        func number(_ pattern: NSRegularExpression?) -> Int? {
            guard let match = pattern?.firstMatch(in: text, range: range), match.numberOfRanges > 1,
                  let numberRange = Range(match.range(at: 1), in: text) else { return nil }
            return Int(text[numberRange])
        }
        let hours = number(hoursPattern)
        let minutes = number(minutesPattern)
        guard hours != nil || minutes != nil else { return nil }
        return (hours ?? 0) * 60 + (minutes ?? 0)
    }

    // MARK: Ingredients

    private static let quantityStart = regex(
        "^[\\s•\\-\\*·▪◦]*(?:\\d|[½¼¾⅓⅔⅛⅜⅝⅞]|(?:a|an|one|two|three|bir|iki|üç|en|ett|två|tre)\\s+"
            + "(?:pinch|dash|handful|knob|clove|cup|tbsp|tsp|tutam|avuç|diş|bardak|nypa|näve|tsk|msk|klyfta)\\b)"
    )
    /// "1. Mix", "2) Bake", "Step 3", "Adım 4", "Steg 5". "1 cup" and "1.5 l"
    /// are quantities, never markers.
    private static let stepMarker = regex("^\\s*(?:\\d{1,2}\\s*[.)]\\s+\\S|(?:step|ad[ıi]m|steg)\\s*\\d{1,2}\\b)")
    private static let stepMarkerPrefix = regex("^\\s*(?:(?:step|ad[ıi]m|steg)\\s*\\d{1,2}|\\d{1,2}\\s*[.)])\\s*[.:)\\-]?\\s*")
    private static let bulletPrefix = regex("^[\\s•\\*·▪◦\\-–]+")
    private static let continuationWords: Set<String> = [
        "for", "to", "plus", "or", "and", "ve", "veya", "icin", "och", "eller", "till",
    ]

    static func startsWithQuantity(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return quantityStart?.firstMatch(in: text, range: range) != nil
    }

    static func isNumberedStep(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return stepMarker?.firstMatch(in: text, range: range) != nil
    }

    static func stripBullet(_ text: String) -> String {
        guard let pattern = bulletPrefix else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return pattern.stringByReplacingMatches(in: text, range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// One line per ingredient. A line that ends mid-thought ("2 tbsp oil,"
    /// then "plus extra for frying") is joined to the one after; a line that
    /// only names a part of the dish ("For the sauce:") is a sub-heading and
    /// is dropped.
    static func ingredients(from lines: [Line]) -> [String] {
        var out: [String] = []
        for line in lines {
            let text = stripBullet(line.text)
            guard !text.isEmpty, text.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            if text.hasSuffix(":") { continue }
            if let last = out.last, isContinuation(text, of: last) {
                out[out.count - 1] = join(last, text)
            } else {
                out.append(text)
            }
        }
        return out
    }

    private static func isContinuation(_ text: String, of previous: String) -> Bool {
        guard startsWithQuantity(previous), !startsWithQuantity(text),
              let first = text.first, first.isLowercase || first == "(" else { return false }
        if previous.hasSuffix(",") || previous.hasSuffix("(") || previous.hasSuffix("-") { return true }
        let firstWord = fold(String(text.prefix(while: { $0 != " " })))
        return continuationWords.contains(firstWord)
    }

    private static func join(_ a: String, _ b: String) -> String {
        if a.hasSuffix("-"), let first = b.first, first.isLowercase { return String(a.dropLast()) + b }
        return a + " " + b
    }

    // MARK: Steps

    /// Numbered steps where the page numbers them; otherwise paragraphs,
    /// told apart by the space above them. Lines that wrap are joined.
    static func steps(from lines: [Line]) -> [String] {
        let body = lines.filter { line in
            line.text.contains(where: { $0.isLetter || $0.isNumber })
        }
        guard !body.isEmpty else { return [] }
        let numbered = body.filter { isNumberedStep($0.text) }.count >= 2
        var out: [String] = []
        var previous: Line?
        for line in body {
            var text = line.text.trimmingCharacters(in: .whitespaces)
            let startsStep: Bool
            if numbered {
                startsStep = isNumberedStep(text)
            } else if let previous {
                let gap = previous.minY - line.maxY
                let sentenceEnd = previous.text.last.map { ".!?".contains($0) } ?? false
                let capital = text.first?.isUppercase ?? false
                // A jump back up the page is the next column's first line.
                startsStep = gap > line.height * 0.8 || gap < -line.height * 2 || (sentenceEnd && capital && gap > line.height * 0.45)
            } else {
                startsStep = true
            }
            if startsStep, numbered, let prefix = stepMarkerPrefix,
               let match = prefix.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               let range = Range(match.range, in: text) {
                text.removeSubrange(range)
            }
            if startsStep || out.isEmpty {
                out.append(text)
            } else {
                out[out.count - 1] = join(out[out.count - 1], text)
            }
            previous = line
        }
        return out
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 }
    }

    // MARK: A page with no headings

    /// By shape alone: a line that opens with a quantity is an ingredient; a
    /// numbered line, or a long one that reads as a sentence, is a step.
    /// The title's own line and short fragments are left out.
    static func sortByShape(_ lines: [Line], title: String?) -> (ingredients: [Line], method: [Line]) {
        var ingredients: [Line] = []
        var method: [Line] = []
        for line in lines {
            let text = line.text
            if let title, title.hasPrefix(text) || text == title { continue }
            if isNumberedStep(text) {
                method.append(line)
            } else if startsWithQuantity(text), text.count <= 90 {
                ingredients.append(line)
            } else if text.count >= 40, text.contains(" ") {
                method.append(line)
            }
        }
        // Without a single ingredient, a few stray long lines are not a method.
        if ingredients.isEmpty && method.count < 2 { return ([], []) }
        return (ingredients, method)
    }
}
