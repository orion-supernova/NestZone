import Foundation

/// One ingredient line, read once so a servings change can scale it.
///
/// Recipes are free text ("1½ cups flour", "2-3 cloves garlic", "salt"), so
/// the amount at the start is read off and everything after it is kept as
/// written. A line with no amount is never touched. Built once per recipe
/// (`RecipeDetailFeature.State.lines`), not per frame.
struct IngredientLine: Equatable, Sendable {
    let original: String
    /// The amount at the start, and the far end of a range ("2-3").
    let lower: Double?
    let upper: Double?
    /// What follows the amount: "cups flour".
    let rest: String
    /// Eggs, cloves, tomatoes: a thing you cannot cut to 1.3 of, so a scaled
    /// amount stays a whole number. A line with a unit (g, cup, tbsp) is
    /// measured and may be fractional.
    let isCountable: Bool
    /// Spoons and cups read better as ¼ ½ ¾ than as 0.3.
    let usesFractions: Bool

    /// What a line reads as at a given scale. `value` is for the counting
    /// transition and is the lower end of a range.
    struct Scaled: Equatable, Sendable {
        let amount: String?
        let value: Double
        let rest: String
    }

    init(_ text: String) {
        original = text
        let parsed = Self.parse(text)
        lower = parsed?.lower
        upper = parsed?.upper
        rest = parsed?.rest ?? text
        let word = Self.firstWord(of: parsed?.rest ?? "")
        isCountable = parsed != nil && !Self.units.contains(word)
        usesFractions = Self.kitchenUnits.contains(word)
    }

    var isScalable: Bool { lower != nil }

    func scaled(by factor: Double) -> Scaled {
        guard let lower else { return Scaled(amount: nil, value: 0, rest: original) }
        let low = adjust(lower * factor)
        guard let upper else {
            return Scaled(amount: format(low), value: low, rest: rest)
        }
        let high = adjust(upper * factor)
        return Scaled(amount: "\(format(low))–\(format(high))", value: low, rest: rest)
    }

    private func adjust(_ value: Double) -> Double {
        if isCountable { return max(1, value.rounded()) }
        if usesFractions {
            let whole = value.rounded(.down)
            let part = value - whole
            let nearest = Self.fractions.min { abs($0 - part) < abs($1 - part) } ?? 0
            return whole + nearest
        }
        if value >= 10 { return value.rounded() }
        if value >= 1 { return (value * 10).rounded() / 10 }
        return (value * 100).rounded() / 100
    }

    private func format(_ value: Double) -> String {
        if usesFractions, let glyph = Self.glyphs[value - value.rounded(.down)] {
            let whole = Int(value.rounded(.down))
            return whole == 0 ? glyph : "\(whole)\(glyph)"
        }
        return value.formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(L10n.locale)
        )
    }

    // MARK: Reading

    private static let fractions: [Double] = [0, 0.125, 0.25, 1.0 / 3, 0.5, 2.0 / 3, 0.75, 1]
    private static let glyphs: [Double: String] = [
        0.125: "⅛", 0.25: "¼", 1.0 / 3: "⅓", 0.5: "½", 2.0 / 3: "⅔", 0.75: "¾",
    ]
    private static let vulgar: [Character: Double] = [
        "½": 0.5, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "¼": 0.25, "¾": 0.75, "⅛": 0.125,
        "⅜": 0.375, "⅝": 0.625, "⅞": 0.875, "⅕": 0.2, "⅖": 0.4, "⅗": 0.6, "⅘": 0.8,
    ]

    /// Words that make a line a measure rather than a count, in the three
    /// languages the app speaks.
    private static let kitchenUnits: Set<String> = [
        "cup", "cups", "tbsp", "tsp", "tablespoon", "tablespoons", "teaspoon", "teaspoons",
        "bardak", "kaşık", "kasik", "su", "çay", "yemek", "tatlı", "msk", "tsk", "krm", "dl",
    ]
    private static let units: Set<String> = kitchenUnits.union([
        "g", "gr", "gram", "grams", "kg", "mg", "ml", "cl", "l", "lt", "liter", "litre", "liters",
        "litres", "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "pinch", "dash",
        "can", "cans", "tin", "tins", "packet", "pack", "paket", "kilo", "litre", "demet",
        "dilim", "tutam", "port", "burk", "paket", "förpackning", "nypa", "knippe",
    ])

    private static func firstWord(of text: String) -> String {
        let word = text.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        return word.lowercased().trimmingCharacters(in: .punctuationCharacters)
    }

    private static func parse(_ text: String) -> (lower: Double, upper: Double?, rest: String)? {
        let chars = Array(text)
        var i = 0
        while i < chars.count, chars[i].isWhitespace { i += 1 }
        guard let low = number(chars, &i), low > 0 else { return nil }
        var high: Double?
        var j = i
        while j < chars.count, chars[j] == " " { j += 1 }
        if j < chars.count, chars[j] == "-" || chars[j] == "–" {
            j += 1
            while j < chars.count, chars[j] == " " { j += 1 }
            if let value = number(chars, &j), value > low {
                high = value
                i = j
            }
        }
        let rest = String(chars[i...]).trimmingCharacters(in: .whitespaces)
        return (low, high, rest)
    }

    /// An amount: 2, 2.5, 2,5, 1/2, 1 1/2, ½ or 1½. Moves `i` past it.
    private static func number(_ chars: [Character], _ i: inout Int) -> Double? {
        var j = i
        var digits = ""
        while j < chars.count, chars[j].isASCII, chars[j].isNumber { digits.append(chars[j]); j += 1 }
        var value = Double(digits) ?? 0
        let hasWhole = !digits.isEmpty

        if hasWhole, j + 1 < chars.count, chars[j] == "." || chars[j] == ",", chars[j + 1].isASCII, chars[j + 1].isNumber {
            var tail = ""
            j += 1
            while j < chars.count, chars[j].isASCII, chars[j].isNumber { tail.append(chars[j]); j += 1 }
            value = Double("\(digits).\(tail)") ?? value
        } else if hasWhole, j < chars.count, chars[j] == "/" {
            // "1/2": the digits were the top of a fraction.
            var k = j + 1
            var bottom = ""
            while k < chars.count, chars[k].isASCII, chars[k].isNumber { bottom.append(chars[k]); k += 1 }
            guard let divisor = Double(bottom), divisor != 0 else { return nil }
            value /= divisor
            j = k
        } else if hasWhole {
            // "1 1/2": a whole number, a space, then a fraction.
            var k = j
            while k < chars.count, chars[k] == " " { k += 1 }
            if k > j, let part = slash(chars, &k) {
                value += part
                j = k
            }
        }
        if j < chars.count, let glyph = vulgar[chars[j]] {
            value += glyph
            j += 1
        } else if !hasWhole {
            return nil
        }
        i = j
        return value
    }

    /// `a/b` at `j`, or nil.
    private static func slash(_ chars: [Character], _ j: inout Int) -> Double? {
        var k = j
        var top = ""
        while k < chars.count, chars[k].isASCII, chars[k].isNumber { top.append(chars[k]); k += 1 }
        guard !top.isEmpty, k < chars.count, chars[k] == "/" else { return nil }
        k += 1
        var bottom = ""
        while k < chars.count, chars[k].isASCII, chars[k].isNumber { bottom.append(chars[k]); k += 1 }
        guard let a = Double(top), let b = Double(bottom), b != 0 else { return nil }
        j = k
        return a / b
    }
}
