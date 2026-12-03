import Foundation

/// Reads a recipe from the structured data a recipe page already publishes
/// for search engines (schema.org `Recipe`, as JSON-LD, or microdata the page
/// script turned into the same shape).
///
/// Pages are untidy: the recipe may sit in an `@graph` or a list, instructions
/// come as one string, a list of strings, `HowToStep`s or `HowToSection`s of
/// them, a yield as a number, a string or a list, a time as an ISO-8601
/// duration, and an image as a string, a list or an object. All of it is read
/// leniently; what is missing is nil, never a throw.
enum RecipeJSONLD {
    static func recipe(fromScripts scripts: [String], pageURL: String, siteName: String?) -> RecipeDraft? {
        for script in scripts {
            guard let data = script.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let node = findRecipe(in: object),
                  let draft = draft(from: node, pageURL: pageURL, siteName: siteName),
                  draft.isUsable else { continue }
            return draft
        }
        return nil
    }

    // MARK: Finding the node

    private static func findRecipe(in object: Any, depth: Int = 0) -> [String: Any]? {
        guard depth < 6 else { return nil }
        if let list = object as? [Any] {
            for item in list { if let found = findRecipe(in: item, depth: depth + 1) { return found } }
            return nil
        }
        guard let node = object as? [String: Any] else { return nil }
        if isRecipe(node) { return node }
        if let graph = node["@graph"], let found = findRecipe(in: graph, depth: depth + 1) { return found }
        // A page wrapper that holds the recipe as `mainEntity` or `about`.
        for key in ["mainEntity", "mainEntityOfPage", "about", "itemListElement"] {
            if let inner = node[key], let found = findRecipe(in: inner, depth: depth + 1) { return found }
        }
        return nil
    }

    private static func isRecipe(_ node: [String: Any]) -> Bool {
        let type = node["@type"]
        if let name = type as? String { return name.hasSuffix("Recipe") }
        if let names = type as? [Any] { return names.contains { ($0 as? String)?.hasSuffix("Recipe") == true } }
        return false
    }

    // MARK: Reading it

    private static func draft(from node: [String: Any], pageURL: String, siteName: String?) -> RecipeDraft? {
        guard let title = text(node["name"]) ?? text(node["headline"]), !title.isEmpty else { return nil }
        let ingredients = strings(node["recipeIngredient"] ?? node["ingredients"])
        let steps = instructions(node["recipeInstructions"])
        let prep = minutes(node["prepTime"])
        var cook = minutes(node["cookTime"])
        if cook == nil, let total = minutes(node["totalTime"]) {
            cook = max(total - (prep ?? 0), 0)
        }
        return RecipeDraft(
            title: title,
            summary: text(node["description"]).flatMap { $0.isEmpty ? nil : String($0.prefix(400)) },
            ingredients: ingredients,
            steps: steps,
            servings: yield(node["recipeYield"]),
            prepMinutes: prep,
            cookMinutes: cook,
            imageURL: imageURL(node["image"], base: pageURL),
            sourceURL: pageURL,
            sourceName: siteName
        )
    }

    /// A string, with the markup and entities pages leave in.
    static func text(_ value: Any?) -> String? {
        guard let raw = value as? String else { return nil }
        return clean(raw)
    }

    static func clean(_ raw: String) -> String {
        var out = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let named: [String: String] = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">",
            "&nbsp;": " ", "&#8217;": "’", "&#8211;": "–", "&frac12;": "½", "&frac14;": "¼", "&frac34;": "¾",
        ]
        for (entity, replacement) in named { out = out.replacingOccurrences(of: entity, with: replacement) }
        return out.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func strings(_ value: Any?) -> [String] {
        if let list = value as? [Any] { return list.compactMap { text($0) }.filter { !$0.isEmpty } }
        if let single = text(value), !single.isEmpty { return [single] }
        return []
    }

    private static func instructions(_ value: Any?, depth: Int = 0) -> [String] {
        guard depth < 4 else { return [] }
        if let single = value as? String {
            // One block of prose: a step to a line.
            let lines = single.components(separatedBy: CharacterSet.newlines)
                .map(clean).filter { !$0.isEmpty }
            return lines
        }
        guard let list = value as? [Any] else {
            if let node = value as? [String: Any] { return instructions([node], depth: depth + 1) }
            return []
        }
        var out: [String] = []
        for item in list {
            if let line = item as? String {
                let cleaned = clean(line)
                if !cleaned.isEmpty { out.append(cleaned) }
            } else if let node = item as? [String: Any] {
                if let nested = node["itemListElement"] {
                    // A HowToSection: its steps, in order.
                    out += instructions(nested, depth: depth + 1)
                } else if let line = text(node["text"]) ?? text(node["name"]), !line.isEmpty {
                    out.append(line)
                }
            } else if let nested = item as? [Any] {
                out += instructions(nested, depth: depth + 1)
            }
        }
        return out
    }

    private static func yield(_ value: Any?) -> Int? {
        if let number = value as? Int { return number > 0 ? number : nil }
        if let number = value as? Double { return number >= 1 ? Int(number) : nil }
        if let list = value as? [Any] {
            for item in list { if let found = yield(item) { return found } }
            return nil
        }
        guard let string = value as? String,
              let range = string.range(of: "\\d+", options: .regularExpression),
              let number = Int(string[range]), number > 0 else { return nil }
        return number
    }

    /// `PT1H30M`, `P0DT45M`, `PT90S`: whole minutes, rounded up.
    static func minutes(_ value: Any?) -> Int? {
        guard let string = (value as? String)?.uppercased(), string.hasPrefix("P") else { return nil }
        let parts = string.dropFirst().split(separator: "T", maxSplits: 1, omittingEmptySubsequences: false)
        func number(_ text: Substring, _ unit: Character) -> Double {
            guard let end = text.firstIndex(of: unit) else { return 0 }
            let start = text[..<end].lastIndex { !($0.isNumber || $0 == "." || $0 == ",") }
                .map { text.index(after: $0) } ?? text.startIndex
            return Double(text[start..<end].replacingOccurrences(of: ",", with: ".")) ?? 0
        }
        let datePart = parts.first ?? ""
        let timePart = parts.count > 1 ? parts[1] : ""
        let seconds = number(datePart, "D") * 86_400 + number(timePart, "H") * 3600
            + number(timePart, "M") * 60 + number(timePart, "S")
        guard seconds > 0 else { return nil }
        return Int((seconds / 60).rounded(.up))
    }

    private static func imageURL(_ value: Any?, base: String) -> URL? {
        if let string = value as? String { return URL(string: string, relativeTo: URL(string: base))?.absoluteURL }
        if let list = value as? [Any] {
            for item in list { if let found = imageURL(item, base: base) { return found } }
            return nil
        }
        if let node = value as? [String: Any] { return imageURL(node["url"] ?? node["contentUrl"], base: base) }
        return nil
    }
}
