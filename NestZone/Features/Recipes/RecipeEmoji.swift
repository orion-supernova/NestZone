import Foundation
import Synchronization

/// The food emoji a recipe wears on its cover when nobody has given it a photo
/// or picked one: read off the dish's name first, then its ingredients, then
/// its tags, in English, Turkish and Swedish.
///
/// Words are matched whole-word-first: a word counts when it *starts with* the
/// keyword ("çorbası", "pannkakor", "chickens") and, for the short ones, only
/// when it is the keyword itself or its plural, so "ris" does not find
/// "price" and "egg" does not find "eggplant". The tables are built once; a
/// guess is remembered per recipe so a list never repeats the work.
enum RecipeEmoji {
    static let fallback = "🍽️"

    /// What a recipe shows: the icon somebody picked, else the guess.
    static func of(_ recipe: Recipe) -> String {
        if let icon = recipe.icon, !icon.isEmpty { return icon }
        return guess(for: recipe)
    }

    /// The guess alone: what "Back to automatic" returns to.
    static func guess(for recipe: Recipe) -> String {
        let key = "\(recipe.id.rawValue)|\(recipe.title)|\(recipe.ingredients.count)|\(recipe.tags.count)"
        if let known = remembered.withLock({ $0[key] }) { return known }
        let found = resolve(title: recipe.title, ingredients: recipe.ingredients, tags: recipe.tags)
        remembered.withLock { $0[key] = found }
        return found
    }

    static func resolve(title: String, ingredients: [String], tags: [String]) -> String {
        let titleWords = words(title)
        if let hit = firstMatch(titleWords, in: dishes) { return hit }
        // Coffee and tea are a dish only when the name says so: a cake with
        // coffee in it is a cake, and the title pass has already seen "cake".
        if let hit = firstMatch(titleWords, in: drinks) { return hit }
        let ingredientWords = ingredients.flatMap(words)
        if let hit = firstMatch(ingredientWords, in: staples) { return hit }
        let tagWords = tags.flatMap(words)
        if let hit = firstMatch(tagWords, in: tagged) { return hit }
        return fallback
    }

    // MARK: Matching

    private struct Entry {
        let emoji: String
        /// Folded keywords. A keyword of three letters or fewer needs the whole
        /// word (or its plural); longer ones match as a prefix.
        let keywords: [String]
    }

    private static let remembered = Mutex<[String: String]>([:])

    private static func firstMatch(_ words: [String], in table: [Entry]) -> String? {
        guard !words.isEmpty else { return nil }
        for entry in table where entry.keywords.contains(where: { keyword in
            words.contains { matches($0, keyword) }
        }) {
            return entry.emoji
        }
        return nil
    }

    private static func matches(_ word: String, _ keyword: String) -> Bool {
        if keyword.hasPrefix("=") {
            let whole = String(keyword.dropFirst())
            return word == whole || word == whole + "s" || word == whole + "n" || word == whole + "ar"
                || word == whole + "lar" || word == whole + "ler" || word == whole + "i"
        }
        if keyword.count <= 3 {
            return word == keyword || word == keyword + "s" || word == keyword + "ar" || word == keyword + "lar"
        }
        return word.hasPrefix(keyword)
    }

    /// Lowercased, accents folded, split into words. Turkish dotless "ı" is
    /// folded to "i" too, so "balık" and "balik" are one word.
    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
            .replacingOccurrences(of: "ı", with: "i")
            .split { !$0.isLetter }
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    /// One word per keyword; a leading "=" asks for the whole word (or its
    /// plural) instead of a prefix.
    private static func entry(_ emoji: String, _ keywords: String...) -> Entry {
        Entry(emoji: emoji, keywords: keywords.compactMap { raw in
            guard let folded = words(raw).first else { return nil }
            return raw.hasPrefix("=") ? "=" + folded : folded
        })
    }

    // MARK: Tables, most specific first

    /// What the dish is. The order is the priority: a chicken soup is a soup,
    /// a carrot cake is a cake.
    private static let dishes: [Entry] = [
        entry("🍆", "eggplant", "aubergine", "patlican", "aubergin"),
        entry("🍳", "menemen", "omelet", "omelette", "omelett", "scrambled", "yumurta", "=egg", "=agg", "frittata", "shakshuka", "sahanda"),
        entry("🍲", "soup", "corba", "soppa", "chowder", "broth", "bouillon"),
        entry("🥘", "stew", "guvec", "gryta", "casserole", "ragu", "tagine", "kavurma"),
        entry("🥟", "dumpling", "manti", "pierogi", "gyoza", "dumplings", "dumplingar", "kroppkakor"),
        entry("🍝", "pasta", "makarna", "spaghetti", "lasagna", "lasagne", "penne", "noodle", "noodles", "nudlar", "macaroni", "makaron", "carbonara", "bolognese"),
        entry("🥗", "salad", "salata", "sallad", "coleslaw", "tabbouleh", "kisir"),
        entry("🍚", "rice", "pilav", "pilaf", "=ris", "risotto", "biryani", "pirinc", "bulgur", "congee", "sushi"),
        entry("🐟", "fish", "balik", "=fisk", "=lax", "somon", "salmon", "tuna", "cod", "torsk", "hamsi", "levrek", "karides", "shrimp", "rakor", "seafood"),
        entry("🍗", "chicken", "tavuk", "kyckling", "kalkon", "turkey", "hindi", "wings", "kanat", "tikka", "tandoori"),
        entry("🍖", "meat", "kofte", "kottbullar", "meatball", "meatballs", "kebab", "kebap", "steak", "biftek", "kotlet", "roast", "kavurma", "kott", "lamb", "kuzu", "lamm", "beef", "dana", "pork", "flask", "ribs", "kaburga"),
        entry("🥞", "pancake", "pancakes", "pannkaka", "pannkakor", "krep", "crepe", "crepes", "waffle", "waffles", "vafflor", "gozleme", "pankek", "plattar"),
        entry("🍰", "cake", "kek", "tarta", "=tart", "=kaka", "tarte", "cheesecake", "brownie", "muffin", "cupcake", "sufle", "souffle"),
        entry("🍪", "cookie", "cookies", "kurabiye", "biscuit", "kex", "kakor", "cracker", "biskuvi"),
        entry("🍛", "curry", "korma", "masala", "=dal", "dhal", "kerry"),
        entry("🍔", "burger", "hamburger", "hamburgare", "cheeseburger"),
        entry("🌮", "taco", "tacos", "burrito", "fajita", "quesadilla", "tortilla", "=wrap", "durum", "enchilada"),
        entry("🍕", "pizza", "pide", "lahmacun", "calzone", "focaccia"),
        entry("🥪", "sandwich", "sandvic", "toast", "tost", "smorgas", "macka", "panini", "=sub"),
        entry("🍞", "bread", "ekmek", "brod", "=bun", "pogaca", "simit", "loaf", "sourdough", "bagel", "limpa"),
        entry("🫘", "lentil", "mercimek", "linser", "=bean", "fasulye", "bonor", "nohut", "chickpea", "kikarter", "hummus", "falafel"),
        entry("🥔", "potato", "patates", "potatis", "fries", "gratin", "=mash", "puree", "pommes"),
        entry("🍮", "dessert", "tatli", "efterratt", "pudding", "sutlac", "custard", "=flan", "tiramisu", "mousse", "baklava", "kunefe", "halva", "helva"),
        entry("🍨", "dondurma", "=glass", "sorbet", "gelato"),
        entry("🥤", "smoothie", "milkshake", "=shake", "juice", "saft", "lemonade", "limonata", "ayran"),
        entry("🥣", "porridge", "oatmeal", "oats", "granola", "yulaf", "gröt", "grot", "muesli", "cereal", "overnight"),
        entry("🥙", "gyro", "doner", "shawarma", "pita", "falukorv"),
        entry("🧆", "mucver", "fritter", "fritters", "patty", "vegeburger"),
        entry("🍜", "ramen", "=pho", "udon", "laksa", "laksa"),
        entry("🥞", "brunch"),
    ]

    /// Only when the title says so.
    private static let drinks: [Entry] = [
        entry("☕", "coffee", "kahve", "kaffe", "latte", "espresso", "cappuccino", "mocha", "tea", "=cay", "=te", "chai", "kakao", "cocoa", "chocolate", "cikolata"),
    ]

    /// What the dish is made of, when its name did not say. Proteins and the
    /// main starch first: they are what a plate is called after.
    private static let staples: [Entry] = [
        entry("🐟", "salmon", "somon", "=lax", "tuna", "cod", "fish", "balik", "=fisk", "shrimp", "karides", "rakor"),
        entry("🍗", "chicken", "tavuk", "kyckling", "turkey", "hindi", "kalkon"),
        entry("🍖", "beef", "dana", "kiyma", "mince", "farsch", "lamb", "kuzu", "lamm", "pork", "flask", "sausage", "sucuk", "korv"),
        entry("🍝", "pasta", "makarna", "spaghetti", "penne", "noodles", "nudlar"),
        entry("🍚", "rice", "pirinc", "=ris", "bulgur"),
        entry("🫘", "lentils", "mercimek", "linser", "chickpeas", "nohut", "kikarter", "beans"),
        entry("🍳", "eggs", "yumurta", "agg"),
        entry("🥔", "potato", "patates", "potatis"),
        entry("🍞", "bread", "ekmek", "brod", "flour", "=un", "mjol", "yeast", "maya", "jast"),
        entry("🥗", "lettuce", "marul", "=salat", "cucumber", "salatalik", "gurka", "tomato", "domates", "tomat"),
    ]

    /// The recipe's own tags.
    private static let tagged: [Entry] = [
        entry("🍮", "dessert"),
        entry("🍳", "breakfast"),
        entry("🥗", "vegan", "vegetarian", "healthy"),
        entry("🥨", "snack"),
        entry("🥪", "lunch"),
    ]
}
