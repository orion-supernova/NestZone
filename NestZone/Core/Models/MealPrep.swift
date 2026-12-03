import Foundation

// Meal prep (2.1.0): what the week's dinners need, what the house already has
// in, and cooking several recipes in one go. The shapes are the server's
// (`meals:prepList`, `pantry:list`, `prep:plan`, `prep:list`), read leniently:
// a field a later server adds, or one that arrives as an unexpected type,
// degrades that field and never the screen.

public enum PantryTable {}
public enum PrepSessionsTable {}
public typealias PantryItemID = ConvexID<PantryTable>
public typealias PrepSessionID = ConvexID<PrepSessionsTable>

/// Where a day's head count came from (`servingsFor` on the server).
public enum ServingsSource: String, Sendable, Equatable, Hashable, Decodable {
    /// Somebody set it on the plan.
    case override
    /// The house's "Home for dinner?" answers.
    case presence
    /// The recipe's own servings.
    case recipe
}

// MARK: - The week's list

/// An amount with its unit, as the server sums it (`g`, `kg`, `ml`, `l`, `tsp`,
/// `tbsp`, `cup`, `pc`, `pinch`, `clove`, `can`, `pack`, `bunch`, `slice`).
public struct PrepAmount: Decodable, Equatable, Hashable, Sendable {
    public var qty: Double
    public var unit: String

    public init(qty: Double, unit: String) {
        self.qty = qty
        self.unit = unit
    }
}

/// `meals:prepList` → `rows[]`.
public struct PrepRow: Decodable, Equatable, Identifiable, Sendable {
    public var name: String
    public var key: String
    public var qty: Double?
    public var unit: String?
    /// What is left to buy after the pantry; nil with no amount.
    public var missing: PrepAmount?
    public var inPantry: Bool
    public var pantry: PantryHave?
    public var onList: Bool
    public var aisle: String?
    public var fromRecipes: [Source]

    /// The server groups by name and unit family, so a name and its unit
    /// tell two rows apart.
    public var id: String { "\(key)|\(unit ?? "-")" }

    public struct PantryHave: Decodable, Equatable, Hashable, Sendable {
        public var qty: Double?
        public var unit: String?

        enum CodingKeys: String, CodingKey { case qty, unit }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            qty = (try? c.decodeIfPresent(Double.self, forKey: .qty)) ?? nil
            unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? nil
        }
    }

    public struct Source: Decodable, Equatable, Hashable, Sendable {
        public var recipeID: RecipeID
        public var title: String
        public var date: String
        public var qty: Double?
        public var unit: String?

        enum CodingKeys: String, CodingKey { case recipeID = "recipeId", title, date, qty, unit }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
            date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
            qty = (try? c.decodeIfPresent(Double.self, forKey: .qty)) ?? nil
            unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? nil
        }
    }

    enum CodingKeys: String, CodingKey {
        case name, key, qty, unit, missing, inPantry, pantry, onList, aisle, fromRecipes
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        key = (try? c.decodeIfPresent(String.self, forKey: .key)) ?? name.lowercased()
        qty = (try? c.decodeIfPresent(Double.self, forKey: .qty)) ?? nil
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? nil
        missing = (try? c.decodeIfPresent(PrepAmount.self, forKey: .missing)) ?? nil
        inPantry = (try? c.decodeIfPresent(Bool.self, forKey: .inPantry)) ?? false
        pantry = (try? c.decodeIfPresent(PantryHave.self, forKey: .pantry)) ?? nil
        onList = (try? c.decodeIfPresent(Bool.self, forKey: .onList)) ?? false
        aisle = (try? c.decodeIfPresent(String.self, forKey: .aisle)) ?? nil
        fromRecipes = (try? c.decodeIfPresent([Source].self, forKey: .fromRecipes)) ?? []
    }
}

/// An ingredient line the server could not read as an amount and a name.
public struct PrepUnparsed: Decodable, Equatable, Hashable, Sendable {
    public var raw: String
    public var recipeID: RecipeID
    public var title: String
    public var date: String

    enum CodingKeys: String, CodingKey { case raw, recipeID = "recipeId", title, date }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        raw = (try? c.decodeIfPresent(String.self, forKey: .raw)) ?? ""
        recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
    }
}

/// One planned recipe on one day and how many it cooks for.
public struct PrepDay: Decodable, Equatable, Hashable, Sendable {
    public var date: String
    public var recipeID: RecipeID
    public var title: String
    public var servings: Int?
    public var source: ServingsSource

    enum CodingKeys: String, CodingKey { case date, recipeID = "recipeId", title, servings, source }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
        recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        servings = c.decodeNumberIfPresent(forKey: .servings)
        source = c.decodeLenient(ServingsSource.self, forKey: .source, default: .recipe)
    }
}

/// `meals:prepList`.
public struct PrepList: Decodable, Equatable, Sendable {
    public var from: String
    public var to: String
    public var rows: [PrepRow]
    public var unparsed: [PrepUnparsed]
    public var days: [PrepDay]

    enum CodingKeys: String, CodingKey { case from, to, rows, unparsed, days }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = (try? c.decodeIfPresent(String.self, forKey: .from)) ?? ""
        to = (try? c.decodeIfPresent(String.self, forKey: .to)) ?? ""
        rows = (try? c.decodeIfPresent([PrepRow].self, forKey: .rows)) ?? []
        unparsed = (try? c.decodeIfPresent([PrepUnparsed].self, forKey: .unparsed)) ?? []
        days = (try? c.decodeIfPresent([PrepDay].self, forKey: .days)) ?? []
    }

    public init(from: String, to: String, rows: [PrepRow] = [], unparsed: [PrepUnparsed] = [], days: [PrepDay] = []) {
        self.from = from
        self.to = to
        self.rows = rows
        self.unparsed = unparsed
        self.days = days
    }
}

/// `meals:addPrepToShopping`.
public struct AddPrepResult: Decodable, Equatable, Sendable {
    public var added: Int
    public var skipped: Int
    public var onList: Int
    public var inPantry: Int

    enum CodingKeys: String, CodingKey { case added, skipped, onList, inPantry }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        added = c.decodeNumber(forKey: .added)
        skipped = c.decodeNumber(forKey: .skipped)
        onList = c.decodeNumber(forKey: .onList)
        inPantry = c.decodeNumber(forKey: .inPantry)
    }

    public init(added: Int = 0, skipped: Int = 0, onList: Int = 0, inPantry: Int = 0) {
        self.added = added
        self.skipped = skipped
        self.onList = onList
        self.inPantry = inPantry
    }
}

// MARK: - Pantry

/// `pantry:list`.
public struct PantryItem: Decodable, Equatable, Identifiable, Sendable {
    public var id: PantryItemID
    public var name: String
    public var nameKey: String
    /// Nil is "we have some", which covers any amount.
    public var qty: Double?
    public var unit: String?

    enum CodingKeys: String, CodingKey { case id = "_id", name, nameKey = "name_key", qty, unit }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(PantryItemID.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        nameKey = (try? c.decodeIfPresent(String.self, forKey: .nameKey)) ?? name.lowercased()
        qty = (try? c.decodeIfPresent(Double.self, forKey: .qty)) ?? nil
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? nil
    }

    public init(id: PantryItemID, name: String, qty: Double? = nil, unit: String? = nil) {
        self.id = id
        self.name = name
        self.nameKey = name.lowercased()
        self.qty = qty
        self.unit = unit
    }
}

// MARK: - Prep sessions

/// One step of a merged prep plan (`prep:plan` → `steps[]`).
public struct PrepStep: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public var recipeID: RecipeID
    public var stepIndex: Int
    public var text: String
    /// The time the step says, in minutes; nil when it says none.
    public var minutes: Int?
    /// What the schedule used: `minutes`, or an estimate.
    public var durationMinutes: Int
    public var passive: Bool
    public var startAtMinute: Int

    public var id: String { "\(recipeID.rawValue)#\(stepIndex)" }

    enum CodingKeys: String, CodingKey {
        case recipeID = "recipeId", stepIndex, text, minutes, durationMinutes, passive, startAtMinute
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
        stepIndex = c.decodeNumber(forKey: .stepIndex)
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        minutes = c.decodeNumberIfPresent(forKey: .minutes)
        durationMinutes = max(1, c.decodeNumber(forKey: .durationMinutes, default: 5))
        passive = (try? c.decodeIfPresent(Bool.self, forKey: .passive)) ?? false
        startAtMinute = max(0, c.decodeNumber(forKey: .startAtMinute))
    }

    public init(
        recipeID: RecipeID, stepIndex: Int, text: String, minutes: Int?,
        durationMinutes: Int, passive: Bool, startAtMinute: Int
    ) {
        self.recipeID = recipeID
        self.stepIndex = stepIndex
        self.text = text
        self.minutes = minutes
        self.durationMinutes = durationMinutes
        self.passive = passive
        self.startAtMinute = startAtMinute
    }
}

/// One day a prepped recipe is eaten, and how many portions to put aside.
public struct PrepPortion: Decodable, Equatable, Hashable, Sendable {
    public var date: String
    public var servings: Int?
    public var source: ServingsSource

    enum CodingKeys: String, CodingKey { case date, servings, source }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
        servings = c.decodeNumberIfPresent(forKey: .servings)
        source = c.decodeLenient(ServingsSource.self, forKey: .source, default: .recipe)
    }
}

/// `prep:plan` → `recipes[]`.
public struct PrepPlanRecipe: Decodable, Equatable, Hashable, Sendable {
    public var recipeID: RecipeID
    public var title: String
    public var servings: Int?
    public var portions: [PrepPortion]

    enum CodingKeys: String, CodingKey { case recipeID = "recipeId", title, servings, portions }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        servings = c.decodeNumberIfPresent(forKey: .servings)
        portions = (try? c.decodeIfPresent([PrepPortion].self, forKey: .portions)) ?? []
    }

    public init(recipeID: RecipeID, title: String, servings: Int? = nil, portions: [PrepPortion] = []) {
        self.recipeID = recipeID
        self.title = title
        self.servings = servings
        self.portions = portions
    }
}

/// `prep:plan`: the recipes' steps merged into one order for one cook.
public struct PrepPlan: Decodable, Equatable, Sendable {
    public var steps: [PrepStep]
    /// Until the last thing is done.
    public var totalMinutes: Int
    /// Hands busy.
    public var activeMinutes: Int
    public var recipes: [PrepPlanRecipe]

    enum CodingKeys: String, CodingKey { case steps, totalMinutes, activeMinutes, recipes }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = (try? c.decodeIfPresent([PrepStep].self, forKey: .steps)) ?? []
        totalMinutes = c.decodeNumber(forKey: .totalMinutes)
        activeMinutes = c.decodeNumber(forKey: .activeMinutes)
        recipes = (try? c.decodeIfPresent([PrepPlanRecipe].self, forKey: .recipes)) ?? []
    }

    public init(steps: [PrepStep], totalMinutes: Int, activeMinutes: Int, recipes: [PrepPlanRecipe]) {
        self.steps = steps
        self.totalMinutes = totalMinutes
        self.activeMinutes = activeMinutes
        self.recipes = recipes
    }
}

/// `prep:list` / `prep:get`: a saved session. Its steps are the merged plan as
/// it stood when it was saved, so it reads the same later even if a recipe
/// has changed.
public struct PrepSession: Decodable, Equatable, Identifiable, Sendable {
    public var id: PrepSessionID
    public var title: String
    public var plannedFor: String?
    public var steps: [PrepStep]
    public var totalMinutes: Int
    public var created: Timestamp?
    public var recipes: [Recipe]

    public struct Recipe: Decodable, Equatable, Hashable, Sendable {
        public var recipeID: RecipeID
        public var title: String?
        /// The recipe has been deleted since the session was saved.
        public var gone: Bool

        enum CodingKeys: String, CodingKey { case recipeID = "recipeId", title, gone }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil
            gone = (try? c.decodeIfPresent(Bool.self, forKey: .gone)) ?? false
        }
    }

    /// A stored step is snake_case; this reads one.
    private struct Stored: Decodable {
        var recipeID: RecipeID
        var stepIndex: Int
        var text: String
        var minutes: Int?
        var duration: Int
        var passive: Bool
        var start: Int

        enum CodingKeys: String, CodingKey {
            case recipeID = "recipe_id", stepIndex = "step_index", text, minutes
            case duration = "duration_minutes", passive, start = "start_at_minute"
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            recipeID = try c.decode(RecipeID.self, forKey: .recipeID)
            stepIndex = c.decodeNumber(forKey: .stepIndex)
            text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
            minutes = c.decodeNumberIfPresent(forKey: .minutes)
            duration = max(1, c.decodeNumber(forKey: .duration, default: 5))
            passive = (try? c.decodeIfPresent(Bool.self, forKey: .passive)) ?? false
            start = max(0, c.decodeNumber(forKey: .start))
        }
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id", title, plannedFor = "planned_for", steps
        case totalMinutes = "total_minutes", created, recipes
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(PrepSessionID.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        plannedFor = (try? c.decodeIfPresent(String.self, forKey: .plannedFor)) ?? nil
        let stored = (try? c.decodeIfPresent([Stored].self, forKey: .steps)) ?? []
        steps = stored.map {
            PrepStep(
                recipeID: $0.recipeID, stepIndex: $0.stepIndex, text: $0.text, minutes: $0.minutes,
                durationMinutes: $0.duration, passive: $0.passive, startAtMinute: $0.start
            )
        }
        totalMinutes = c.decodeNumber(forKey: .totalMinutes)
        created = (try? c.decodeIfPresent(Timestamp.self, forKey: .created)) ?? nil
        recipes = (try? c.decodeIfPresent([Recipe].self, forKey: .recipes)) ?? []
    }

    /// The plan as a screen draws it, without portion labels (those are read
    /// fresh, and only for recipes that still exist).
    public var plan: PrepPlan {
        let active = steps.filter { !$0.passive }.reduce(0) { $0 + $1.durationMinutes }
        return PrepPlan(
            steps: steps,
            totalMinutes: totalMinutes,
            activeMinutes: active,
            recipes: recipes.map { PrepPlanRecipe(recipeID: $0.recipeID, title: $0.title ?? "") }
        )
    }

    public var hasGoneRecipe: Bool { recipes.contains { $0.gone } }
}

// MARK: - Recipe editor

/// `recipes:parseLines`: one ingredient line as the server reads it.
public struct ParsedIngredient: Decodable, Equatable, Hashable, Sendable {
    public var qty: Double?
    public var unit: String?
    public var name: String
    public var note: String?
    public var raw: String
    /// False where the line would be listed as unparsed.
    public var ok: Bool

    enum CodingKeys: String, CodingKey { case qty, unit, name, note, raw, ok }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        qty = (try? c.decodeIfPresent(Double.self, forKey: .qty)) ?? nil
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? nil
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? nil
        raw = (try? c.decodeIfPresent(String.self, forKey: .raw)) ?? ""
        ok = (try? c.decodeIfPresent(Bool.self, forKey: .ok)) ?? false
    }

    public init(qty: Double? = nil, unit: String? = nil, name: String, note: String? = nil, raw: String, ok: Bool) {
        self.qty = qty
        self.unit = unit
        self.name = name
        self.note = note
        self.raw = raw
        self.ok = ok
    }
}

/// A recipe's stored ingredient as an amount (`ingredients_structured`).
public struct StructuredIngredient: Codable, Equatable, Hashable, Sendable {
    public var qty: Double?
    public var unit: String?
    public var name: String
    public var note: String?
    public var raw: String

    public init(qty: Double? = nil, unit: String? = nil, name: String, note: String? = nil, raw: String) {
        self.qty = qty
        self.unit = unit
        self.name = name
        self.note = note
        self.raw = raw
    }

    public init(_ parsed: ParsedIngredient) {
        self.init(qty: parsed.qty, unit: parsed.unit, name: parsed.name, note: parsed.note, raw: parsed.raw)
    }
}

// MARK: - Bundled recipe photos

/// Who took a bundled recipe's photo, where it is from and under what
/// licence: shown under the picture, and the link goes to the page.
public struct ImageCredit: Decodable, Equatable, Hashable, Sendable {
    public var author: String
    public var source: String
    public var license: String
    public var url: URL?

    enum CodingKeys: String, CodingKey { case author, source, license, url }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        author = ((try? c.decodeIfPresent(String.self, forKey: .author)) ?? nil) ?? ""
        source = ((try? c.decodeIfPresent(String.self, forKey: .source)) ?? nil) ?? ""
        license = ((try? c.decodeIfPresent(String.self, forKey: .license)) ?? nil) ?? ""
        url = ((try? c.decodeIfPresent(String.self, forKey: .url)) ?? nil).flatMap { URL(string: $0) }
    }

    public init(author: String, source: String, license: String, url: URL?) {
        self.author = author
        self.source = source
        self.license = license
        self.url = url
    }

    /// The licence's own page, for the licences the photos carry.
    public var licenseURL: URL? {
        let name = license.uppercased().trimmingCharacters(in: .whitespaces)
        if name == "CC0" || name.hasPrefix("CC0 ") {
            return URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")
        }
        let parts = name.split(separator: " ").map(String.init)
        guard parts.count >= 3, parts[0] == "CC", let version = parts.last,
              version.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
        let kind = parts[1...(parts.count - 2)].joined(separator: "-").lowercased()
        guard ["by", "by-sa", "by-nc", "by-nd", "by-nc-sa", "by-nc-nd"].contains(kind) else { return nil }
        return URL(string: "https://creativecommons.org/licenses/\(kind)/\(version)/")
    }

    /// Public-domain dedications ask for no credit, and nothing was changed
    /// that they would need to say.
    public var asksForChangeNote: Bool { !license.uppercased().hasPrefix("CC0") }

    /// A credit with nobody to credit is no credit.
    public var isUsable: Bool { !author.isEmpty || !source.isEmpty }
}

/// A picture bundled with the app (an asset), and its credit.
public struct BundledPhoto: Equatable, Hashable, Sendable {
    public var asset: String
    public var credit: ImageCredit?

    public init(asset: String, credit: ImageCredit?) {
        self.asset = asset
        self.credit = credit
    }
}
