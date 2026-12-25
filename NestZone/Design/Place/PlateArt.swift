import SwiftUI

/// A dish on its plate, seen from above, in cut paper. For a recipe with no
/// photograph, and for tonight's dinner.
///
/// The same words always give the same plate (`name` seeds it, and words in it
/// choose the food: a soup is a soup). One still canvas of static paths, so a
/// grid of them costs a bitmap each and nothing per frame.
public struct PlateArt: View {
    let name: String
    let dish: Dish?
    @Environment(\.colorScheme) private var scheme

    public init(name: String) {
        self.name = name
        dish = Dish.of(name)
    }

    /// The plate somebody picked, else what its name says, else what is in it.
    public init(recipe: Recipe) {
        name = recipe.title
        dish = Dish.of(recipe)
    }

    /// One dish by itself, for the picker and a cuisine.
    init(dish: Dish?, seed: String = "") {
        name = seed
        self.dish = dish
    }

    /// A plate with nothing on it: a day nobody has decided yet.
    public init(empty: Bool) {
        name = ""
        dish = nil
    }

    public var body: some View {
        let dish = dish
        let seed = HomePaper.seed(name)
        let isDark = scheme == .dark
        Canvas(rendersAsynchronously: true) { context, size in
            let scale = min(size.width, size.height) / 120
            context.translateBy(x: (size.width - 120 * scale) / 2, y: (size.height - 120 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            PlatePainter.draw(context, dish: dish, seed: seed, isDark: isDark)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// What can be on a plate, chosen by the words in a dish's name, in English,
/// Turkish and Swedish.
enum Dish: CaseIterable, Sendable {
    case lentilSoup, manti, menemen, kofte, meatballs, soup, curry, dumplings, tacos, pizza, burger, pasta, rice, salad, fish,
         steak, eggs, pancakes, cake, bread, potatoes, coffee, juice

    /// Words that choose a dish, folded (no accents, dotless i as i). A word
    /// ending in "=" has to be a whole word, so "ris" is not "crisp".
    private var words: [String] {
        switch self {
        case .lentilSoup: ["mercimek", "lentil", "linssoppa", "linser", "dal="]
        case .manti: ["manti=", "mantisi", "kayseri manti"]
        case .menemen: ["menemen", "shakshuka", "sakshuka"]
        case .kofte: ["kofte", "kofta", "kebab", "kebap", "adana"]
        case .meatballs: ["meatball", "kottbull", "kottfarsbull", "frikadell"]
        case .soup: ["soup", "corba", "soppa", "ramen", "broth", "chowder", "pho=", "stew", "gryta", "yahni"]
        case .curry: ["curry", "korma", "tikka", "masala", "kori"]
        case .dumplings: ["dumpling", "gyoza", "ravioli", "pierogi", "wonton", "momo=", "dimsum", "dim sum", "knodel"]
        case .tacos: ["taco", "burrito", "fajita", "quesadilla", "nacho", "tortilla", "wrap="]
        case .pizza: ["pizza", "lahmacun", "pide=", "flatbread", "focaccia"]
        case .burger: ["burger", "burgar", "slider"]
        case .pasta: ["pasta", "spaghetti", "spagetti", "makarna", "noodle", "nudlar", "lasagn", "carbonara", "bolognese",
                      "penne", "tagliatelle", "gnocchi", "eriste"]
        case .rice: ["risotto", "rice=", "ris=", "pilav", "pilaf", "paella", "biryani", "sushi", "fried rice", "bowl="]
        case .salad: ["salad", "salata", "sallad", "coleslaw", "tabbouleh", "kisir", "poke="]
        case .fish: ["fish", "balik", "fisk", "salmon", "lax=", "laxfile", "somon", "tuna", "shrimp", "karides", "rakor",
                     "cod=", "torsk", "hamsi", "seafood"]
        case .steak: ["steak", "biftek", "beef", "lamb", "pork", "chicken", "tavuk", "kyckling", "schnitzel", "roast",
                      "entrecote", "stek=", "et=", "kuzu", "ribs", "sausage", "korv=", "sosis"]
        case .eggs: ["egg=", "eggs=", "agg=", "yumurta", "omelet", "omlet", "frittata", "scramble"]
        case .pancakes: ["pancake", "pannkak", "waffle", "vaffl", "krep", "crepe", "breakfast", "kahvalti", "frukost",
                         "porridge", "grot=", "pogaca", "borek"]
        case .cake: ["cake", "kaka=", "pasta tatlisi", "dessert", "tatli", "efterratt", "pie=", "paj=", "brownie", "cookie",
                     "muffin", "tiramisu", "baklava", "pudding", "puding", "sutlac", "kladdkaka", "tarta"]
        case .bread: ["bread", "ekmek=", "ekmegi", "brod=", "simit", "sourdough", "bagel", "sandwich", "tost=", "toast"]
        case .potatoes: ["potato", "patates", "potatis", "fries=", "pommes"]
        case .coffee: ["coffee", "kahve=", "kaffe=", "latte=", "espresso", "cappuccino"]
        case .juice: ["smoothie", "juice", "lemonade", "limonata", "ayran", "saft="]
        }
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .replacing("ı", with: "i")
            .replacing("eggplant", with: "aubergine")
            .replacing("aggplanta", with: "aubergine")
    }

    /// What is stored for a dish somebody picks: the field on the server is one
    /// emoji, and a version of the app from before the plates draws it.
    var icon: String {
        switch self {
        case .lentilSoup: "🫘"
        case .manti, .dumplings: "🥟"
        case .menemen, .eggs: "🍳"
        case .kofte: "🥙"
        case .meatballs: "🍖"
        case .soup: "🍲"
        case .curry: "🍛"
        case .tacos: "🌮"
        case .pizza: "🍕"
        case .burger: "🍔"
        case .pasta: "🍝"
        case .rice: "🍚"
        case .salad: "🥗"
        case .fish: "🐟"
        case .steak: "🥩"
        case .pancakes: "🥞"
        case .cake: "🍰"
        case .bread: "🍞"
        case .potatoes: "🥔"
        case .coffee: "☕"
        case .juice: "🥤"
        }
    }

    /// One plate for each stored icon.
    static let pickable: [Dish] = allCases.filter { $0 != .manti && $0 != .menemen }

    /// The plate for a stored icon or a guessed one.
    static func of(icon: String) -> Dish? {
        switch icon {
        case "🍳", "🥓": .eggs
        case "🥞", "🧇", "🥣": .pancakes
        case "🥐", "🍞", "🥪", "🧀", "🥨": .bread
        case "🍔", "🌭": .burger
        case "🍕": .pizza
        case "🌮", "🌯": .tacos
        case "🥙", "🧆": .kofte
        case "🍖": .meatballs
        case "🥗", "🥕", "🥦", "🥑", "🍅", "🌶️", "🍋", "🍆": .salad
        case "🍲", "🥘", "🍜": .soup
        case "🍝": .pasta
        case "🍛": .curry
        case "🍚", "🍣", "🥡": .rice
        case "🍤", "🐟", "🦐": .fish
        case "🍗", "🥩": .steak
        case "🍟", "🥔": .potatoes
        case "🫘": .lentilSoup
        case "🥟": .dumplings
        case "🍓", "🍰", "🧁", "🍪", "🍩", "🍮", "🍨": .cake
        case "🥤": .juice
        case "☕": .coffee
        default: nil
        }
    }

    static func of(_ recipe: Recipe) -> Dish {
        if let icon = recipe.icon, let picked = of(icon: icon) { return picked }
        return named(recipe.title) ?? of(icon: RecipeEmoji.guess(for: recipe)) ?? of(recipe.title)
    }

    static func of(_ cuisine: Cuisine?) -> Dish? {
        switch cuisine {
        case .turkish: .kofte
        case .italian: .pasta
        case .chinese: .dumplings
        case .japanese: .rice
        case .indian: .curry
        case .mexican: .tacos
        case .thai, .korean: .soup
        case .mediterranean: .salad
        case .american: .burger
        case .seafood: .fish
        case .other, nil: nil
        }
    }

    static func of(_ name: String) -> Dish {
        if let match = named(name) { return match }
        // No word to go by: something that could be anybody's dinner.
        let fallbacks: [Dish] = [.curry, .pasta, .rice, .salad, .fish, .steak]
        return fallbacks[Int(HomePaper.seed(name) % UInt32(fallbacks.count))]
    }

    private static func named(_ name: String) -> Dish? {
        let text = folded(name)
        let parts = text.split { !$0.isLetter }.map(String.init)
        return allCases.first { dish in
            dish.words.contains { word in
                if word.hasSuffix("=") { return parts.contains(String(word.dropLast())) }
                return text.contains(word)
            }
        }
    }
}

/// The drawing, in a space 120 square. The plate and its rim are the same for
/// every dish; the food is one function each.
private enum PlatePainter {
    private static func ink(_ hex: UInt32) -> GraphicsContext.Shading {
        .color(
            Color(
                .sRGB,
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        )
    }

    private static let white = ink(0xFFFDF7)
    private static let cream = ink(0xF7E3BE)
    private static let paleCream = ink(0xFFF3D6)
    private static let yellow = ink(0xF5C64A)
    private static let yolk = ink(0xF2A826)
    private static let gold = ink(0xE8A23A)
    private static let orange = ink(0xEDA02F)
    private static let red = ink(0xD8432B)
    private static let deepRed = ink(0xA92E1C)
    private static let coral = ink(0xF0845F)
    private static let pink = ink(0xFFC4A8)
    private static let green = ink(0x2E7A46)
    private static let leafGreen = ink(0x3B8C54)
    private static let lime = ink(0x8DB255)
    private static let paleLime = ink(0xA9CB6C)
    private static let sage = ink(0xDCEAD8)
    private static let brown = ink(0x9A6440)
    private static let darkBrown = ink(0x6B3F28)
    private static let crust = ink(0xD99B52)
    private static let plum = ink(0x7B2F5B)
    private static let rims = [ink(0x2B4A9E), ink(0xC93F29), ink(0x1C5747), ink(0x7B2F5B)]

    private static let leaf = Path { p in
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -14), control: CGPoint(x: -9, y: -8))
        p.addQuadCurve(to: .zero, control: CGPoint(x: 9, y: -8))
    }

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private static func dot(_ c: GraphicsContext, _ x: Double, _ y: Double, _ r: Double, _ shading: GraphicsContext.Shading) {
        c.fill(circle(x, y, r), with: shading)
    }

    private static func at(_ c: GraphicsContext, _ x: Double, _ y: Double, turn: Double = 0, scale: Double = 1) -> GraphicsContext {
        var copy = c
        copy.translateBy(x: x, y: y)
        if turn != 0 { copy.rotate(by: .degrees(turn)) }
        if scale != 1 { copy.scaleBy(x: scale, y: scale) }
        return copy
    }

    private static func basil(_ c: GraphicsContext, _ x: Double, _ y: Double, turn: Double, scale: Double = 1) {
        at(c, x, y, turn: turn, scale: scale).fill(leaf, with: leafGreen)
    }

    private static func line(
        _ c: GraphicsContext, _ from: CGPoint, _ control: CGPoint, _ to: CGPoint, _ shading: GraphicsContext.Shading, _ width: Double
    ) {
        let path = Path { p in
            p.move(to: from)
            p.addQuadCurve(to: to, control: control)
        }
        c.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// A few specks scattered over the food, steady for the same dish.
    private static func specks(_ c: GraphicsContext, _ seed: UInt32, _ shading: GraphicsContext.Shading, count: Int, radius: Double = 1.3) {
        for index in 0..<count {
            let angle = HomePaper.chance(seed, UInt32(index)) * 2 * .pi
            let far = 6 + HomePaper.chance(seed, UInt32(index) &+ 97) * 27
            dot(c, 60 + cos(angle) * far, 60 + sin(angle) * far, radius, shading)
        }
    }

    static func draw(_ context: GraphicsContext, dish: Dish?, seed: UInt32, isDark: Bool) {
        context.fill(circle(62, 65, 54), with: .color(.black.opacity(0.16)))
        let rim = rims[Int((seed >> 3) % UInt32(rims.count))]
        context.fill(circle(60, 60, 54), with: rim)
        // A ring of tiny cream dots on some plates, as on a painted one.
        if seed % 3 == 0 {
            for index in 0..<16 {
                let angle = Double(index) / 16 * 2 * .pi
                dot(context, 60 + cos(angle) * 48.5, 60 + sin(angle) * 48.5, 1.7, cream)
            }
        }
        context.fill(circle(60, 60, 43), with: white)
        context.stroke(circle(60, 60, 43), with: .color(.black.opacity(0.07)), lineWidth: 2)
        if let dish {
            food(context, dish, seed: seed)
        } else {
            context.stroke(circle(60, 60, 30), with: .color(.black.opacity(0.08)), lineWidth: 1.5)
            line(context, CGPoint(x: 42, y: 46), CGPoint(x: 46, y: 38), CGPoint(x: 56, y: 36), .color(.black.opacity(0.06)), 4)
        }
        if isDark { context.fill(circle(60, 60, 54), with: .color(.black.opacity(0.16))) }
    }

    private static func food(_ c: GraphicsContext, _ dish: Dish, seed: UInt32) {
        switch dish {
        case .lentilSoup: soup(c, broth: orange, swirl: ink(0xFFE3A3), seed: seed, lemon: true)
        case .soup:
            let pick = seed % 3
            soup(
                c, broth: pick == 0 ? red : pick == 1 ? ink(0x8DB255) : ink(0xE9B44C),
                swirl: paleCream, seed: seed, lemon: false
            )
        case .curry: curry(c, seed: seed)
        case .manti: manti(c, seed: seed)
        case .menemen: menemen(c, seed: seed)
        case .kofte: kofte(c)
        case .meatballs: meatballs(c)
        case .dumplings: dumplings(c, seed: seed)
        case .tacos: tacos(c)
        case .pizza: pizza(c, seed: seed)
        case .burger: burger(c)
        case .pasta: pasta(c, seed: seed)
        case .rice: rice(c, seed: seed)
        case .salad: salad(c)
        case .fish: fish(c)
        case .steak: steak(c, seed: seed)
        case .eggs: eggs(c)
        case .pancakes: pancakes(c)
        case .cake: cake(c)
        case .bread: bread(c)
        case .potatoes: potatoes(c, seed: seed)
        case .coffee: coffee(c)
        case .juice: juice(c)
        }
    }

    private static func soup(
        _ c: GraphicsContext, broth: GraphicsContext.Shading, swirl: GraphicsContext.Shading, seed: UInt32, lemon: Bool
    ) {
        dot(c, 60, 60, 39, broth)
        line(c, CGPoint(x: 34, y: 56), CGPoint(x: 48, y: 36), CGPoint(x: 62, y: 52), swirl, 6)
        line(c, CGPoint(x: 62, y: 52), CGPoint(x: 74, y: 66), CGPoint(x: 88, y: 46), swirl, 6)
        if lemon {
            dot(c, 72, 74, 14, ink(0xFBE27A))
            dot(c, 72, 74, 10.5, ink(0xFFF3B8))
            for index in 0..<4 {
                let angle = Double(index) / 4 * .pi
                line(
                    c, CGPoint(x: 72 - cos(angle) * 9, y: 74 - sin(angle) * 9), CGPoint(x: 72, y: 74),
                    CGPoint(x: 72 + cos(angle) * 9, y: 74 + sin(angle) * 9), ink(0xFBE27A), 2
                )
            }
            specks(c, seed, deepRed, count: 9)
        } else {
            specks(c, seed, paleCream, count: 7, radius: 1.8)
        }
        basil(c, 44, 80, turn: 60)
        basil(c, 50, 82, turn: 110, scale: 0.7)
    }

    private static func curry(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 39, lime)
        line(c, CGPoint(x: 28, y: 50), CGPoint(x: 52, y: 14), CGPoint(x: 88, y: 32), paleLime, 8)
        for (x, y, turn) in [(46.0, 52.0, -20.0), (70.0, 68.0, 24.0), (52.0, 78.0, 70.0)] {
            at(c, x, y, turn: turn).fill(Path(roundedRect: CGRect(x: -9, y: -6, width: 18, height: 12), cornerRadius: 3), with: cream)
        }
        basil(c, 72, 46, turn: 62)
        basil(c, 42, 74, turn: -74)
        basil(c, 76, 52, turn: 140, scale: 0.7)
        line(c, CGPoint(x: 60, y: 30), CGPoint(x: 68, y: 36), CGPoint(x: 64, y: 44), red, 4)
        line(c, CGPoint(x: 84, y: 76), CGPoint(x: 80, y: 86), CGPoint(x: 72, y: 88), red, 4)
    }

    private static func manti(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 39, paleCream)
        for (index, spot) in [(46.0, 42.0), (66.0, 40.0), (80.0, 54.0), (38.0, 58.0), (56.0, 56.0), (72.0, 68.0),
                               (44.0, 74.0), (60.0, 78.0), (56.0, 34.0)].enumerated() {
            let one = at(c, spot.0, spot.1, turn: Double(index) * 37)
            dot(one, 0, 0, 7.5, cream)
            line(one, CGPoint(x: -5, y: -3), CGPoint(x: 0, y: 2), CGPoint(x: 5, y: -3), crust, 1.8)
            line(one, CGPoint(x: 0, y: -6), CGPoint(x: 1, y: -1), CGPoint(x: 0, y: 1), crust, 1.8)
        }
        // Yoghurt, then the red butter over it.
        line(c, CGPoint(x: 32, y: 52), CGPoint(x: 54, y: 44), CGPoint(x: 62, y: 62), white, 10)
        line(c, CGPoint(x: 62, y: 62), CGPoint(x: 72, y: 80), CGPoint(x: 88, y: 66), white, 10)
        line(c, CGPoint(x: 30, y: 62), CGPoint(x: 52, y: 74), CGPoint(x: 58, y: 54), red, 2.5)
        line(c, CGPoint(x: 58, y: 54), CGPoint(x: 66, y: 38), CGPoint(x: 86, y: 52), red, 2.5)
        specks(c, seed, deepRed, count: 14)
        specks(c, seed &+ 5, green, count: 10)
    }

    private static func menemen(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 39, red)
        for (x, y) in [(44.0, 46.0), (76.0, 54.0), (52.0, 76.0)] {
            dot(c, x, y, 13, white)
            dot(c, x + 1, y - 1, 6.5, yolk)
            dot(c, x - 1, y - 3, 1.8, white)
        }
        for (x, y, turn) in [(64.0, 34.0, 20.0), (34.0, 66.0, 100.0), (72.0, 76.0, -30.0), (60.0, 58.0, 60.0), (86.0, 66.0, 80.0)] {
            line(at(c, x, y, turn: turn), CGPoint(x: -7, y: 3), CGPoint(x: 0, y: -5), CGPoint(x: 7, y: 3), green, 4)
        }
        specks(c, seed, ink(0x3B2112), count: 12, radius: 0.9)
    }

    private static func kofte(_ c: GraphicsContext) {
        // Rice to one side, four patties with their griddle marks, a tomato and a pepper.
        for (x, y, r) in [(40.0, 46.0, 17.0), (52.0, 38.0, 14.0), (34.0, 60.0, 12.0)] { dot(c, x, y, r, paleCream) }
        specks(c, 11, crust, count: 8, radius: 0.9)
        for (x, y, turn) in [(68.0, 52.0, -28.0), (56.0, 68.0, -28.0), (78.0, 68.0, -28.0), (64.0, 82.0, -28.0)] {
            let one = at(c, x, y, turn: turn)
            one.fill(Path(ellipseIn: CGRect(x: -13, y: -8, width: 26, height: 16)), with: brown)
            for dx in [-6.0, 0, 6] {
                line(one, CGPoint(x: dx - 2, y: -5), CGPoint(x: dx, y: 0), CGPoint(x: dx + 2, y: 5), darkBrown, 2)
            }
        }
        dot(c, 82, 38, 10, red)
        dot(c, 82, 38, 4, coral)
        line(c, CGPoint(x: 26, y: 74), CGPoint(x: 34, y: 92), CGPoint(x: 52, y: 92), green, 6)
    }

    private static func meatballs(_ c: GraphicsContext) {
        // Mash, gravy, meatballs and a spoon of lingonberries.
        dot(c, 44, 48, 19, paleCream)
        line(c, CGPoint(x: 34, y: 46), CGPoint(x: 44, y: 36), CGPoint(x: 54, y: 48), cream, 4)
        line(c, CGPoint(x: 50, y: 74), CGPoint(x: 70, y: 54), CGPoint(x: 90, y: 68), crust, 14)
        for (x, y) in [(62.0, 70.0), (76.0, 62.0), (78.0, 78.0), (64.0, 84.0), (88.0, 66.0)] {
            dot(c, x, y, 8.5, brown)
            dot(c, x - 2.5, y - 3, 2.4, crust)
        }
        for (x, y) in [(68.0, 34.0), (75.0, 38.0), (71.0, 42.0), (80.0, 34.0), (64.0, 40.0), (77.0, 45.0)] {
            dot(c, x, y, 4, deepRed)
            dot(c, x - 1, y - 1.4, 1, white)
        }
        basil(c, 36, 78, turn: -40)
    }

    private static func dumplings(_ c: GraphicsContext, seed: UInt32) {
        let fold = Path { p in
            p.move(to: CGPoint(x: -15, y: 3))
            p.addCurve(to: CGPoint(x: 15, y: 3), control1: CGPoint(x: -13, y: -16), control2: CGPoint(x: 13, y: -16))
            p.addQuadCurve(to: CGPoint(x: -15, y: 3), control: CGPoint(x: 0, y: 12))
        }
        for (x, y, turn) in [(48.0, 36.0, -14.0), (70.0, 46.0, 30.0), (44.0, 56.0, -40.0), (66.0, 68.0, 8.0), (46.0, 80.0, 24.0)] {
            let one = at(c, x, y, turn: turn)
            one.fill(fold, with: cream)
            for dx in [-7.0, -2, 3, 8] {
                line(one, CGPoint(x: dx, y: -8), CGPoint(x: dx - 1, y: -4), CGPoint(x: dx - 2, y: -2), crust, 1.6)
            }
        }
        dot(c, 82, 76, 11, ink(0x2B4A9E))
        dot(c, 82, 76, 8, darkBrown)
        specks(c, seed, leafGreen, count: 8, radius: 1.4)
    }

    private static func tacos(_ c: GraphicsContext) {
        let shell = Path { p in
            p.move(to: CGPoint(x: -21, y: 0))
            p.addCurve(to: CGPoint(x: 21, y: 0), control1: CGPoint(x: -19, y: 27), control2: CGPoint(x: 19, y: 27))
            p.closeSubpath()
        }
        for (x, y, turn) in [(46.0, 36.0, -20.0), (70.0, 56.0, 16.0), (48.0, 70.0, -8.0)] {
            let one = at(c, x, y, turn: turn)
            for (dx, r) in [(-13.0, 6.0), (-3.0, 7.0), (8.0, 6.5), (15.0, 4.5)] { dot(one, dx, 0, r, lime) }
            for dx in [-9.0, 3, 12] { dot(one, dx, -2, 3.6, red) }
            dot(one, -3, -3, 3, brown)
            one.fill(shell, with: yellow)
            line(one, CGPoint(x: -14, y: 6), CGPoint(x: 0, y: 18), CGPoint(x: 14, y: 6), gold, 2.5)
        }
    }

    private static func pizza(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 40, crust)
        dot(c, 60, 60, 35, red)
        dot(c, 60, 60, 32, ink(0xF8D775))
        for (x, y) in [(48.0, 46.0), (72.0, 48.0), (44.0, 68.0), (66.0, 74.0), (62.0, 60.0), (78.0, 66.0)] {
            dot(c, x, y, 6, deepRed)
            dot(c, x - 1.5, y - 1, 1.2, pink)
            dot(c, x + 2, y + 2, 1.2, pink)
        }
        basil(c, 58, 44, turn: 40, scale: 0.9)
        basil(c, 54, 72, turn: -100, scale: 0.9)
        for index in 0..<3 {
            let angle = Double(index) / 3 * .pi + 0.3
            line(
                c, CGPoint(x: 60 - cos(angle) * 39, y: 60 - sin(angle) * 39), CGPoint(x: 60, y: 60),
                CGPoint(x: 60 + cos(angle) * 39, y: 60 + sin(angle) * 39), white, 1.4
            )
        }
    }

    private static func burger(_ c: GraphicsContext) {
        // Fries behind, then lettuce showing round the edge of the bun.
        for (x, turn) in [(70.0, 20.0), (76.0, 36.0), (82.0, 50.0), (78.0, 8.0), (86.0, 66.0)] {
            at(c, x, 40, turn: turn).fill(Path(roundedRect: CGRect(x: -3, y: -16, width: 6, height: 32), cornerRadius: 1.5), with: yellow)
        }
        for index in 0..<11 {
            let angle = Double(index) / 11 * 2 * .pi
            dot(c, 54 + cos(angle) * 24, 66 + sin(angle) * 24, 7, lime)
        }
        dot(c, 54, 66, 27, yolk)
        dot(c, 54, 66, 25, crust)
        dot(c, 50, 61, 16, ink(0xE8B06A))
        for (x, y, turn) in [(44.0, 58.0, 20.0), (58.0, 54.0, -30.0), (62.0, 70.0, 50.0), (48.0, 74.0, -10.0), (54.0, 64.0, 80.0)] {
            at(c, x, y, turn: turn).fill(Path(ellipseIn: CGRect(x: -2.4, y: -1.4, width: 4.8, height: 2.8)), with: paleCream)
        }
    }

    private static func pasta(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 36, ink(0xF8D775))
        for index in 0..<9 {
            let angle = Double(index) / 9 * 2 * .pi + HomePaper.chance(seed, 3)
            let start = CGPoint(x: 60 + cos(angle) * 30, y: 60 + sin(angle) * 30)
            let end = CGPoint(x: 60 + cos(angle + 2.2) * 26, y: 60 + sin(angle + 2.2) * 26)
            let control = CGPoint(x: 60 + cos(angle + 1.1) * 38, y: 60 + sin(angle + 1.1) * 38)
            line(c, start, control, end, index.isMultiple(of: 2) ? yolk : ink(0xFFE7A0), 3)
        }
        dot(c, 60, 58, 18, red)
        dot(c, 52, 52, 8, red)
        dot(c, 68, 66, 9, red)
        dot(c, 56, 54, 5, deepRed)
        dot(c, 66, 63, 4, deepRed)
        basil(c, 62, 58, turn: 30)
        basil(c, 58, 58, turn: -60, scale: 0.8)
        specks(c, seed, paleCream, count: 9, radius: 1.6)
    }

    private static func rice(_ c: GraphicsContext, seed: UInt32) {
        dot(c, 60, 60, 39, ink(0xF6E4B8))
        line(c, CGPoint(x: 30, y: 64), CGPoint(x: 40, y: 40), CGPoint(x: 64, y: 42), paleCream, 7)
        line(c, CGPoint(x: 64, y: 42), CGPoint(x: 86, y: 46), CGPoint(x: 92, y: 62), paleCream, 7)
        // Mushrooms.
        for (x, y, s) in [(52.0, 56.0, 1.0), (76.0, 76.0, 0.85)] {
            let one = at(c, x, y, scale: s)
            one.fill(Path { p in
                p.move(to: CGPoint(x: -14, y: 2))
                p.addCurve(to: CGPoint(x: 14, y: 2), control1: CGPoint(x: -14, y: -17), control2: CGPoint(x: 14, y: -17))
                p.closeSubpath()
            }, with: brown)
            one.fill(Path(roundedRect: CGRect(x: -4, y: 1, width: 8, height: 10), cornerRadius: 2), with: cream)
        }
        basil(c, 48, 82, turn: 70)
        basil(c, 74, 46, turn: 55)
        specks(c, seed, green, count: 10)
    }

    private static func salad(_ c: GraphicsContext) {
        for (x, y, r) in [(46.0, 44.0, 18.0), (74.0, 46.0, 17.0), (42.0, 68.0, 17.0), (68.0, 74.0, 19.0), (60.0, 58.0, 18.0)] {
            dot(c, x, y, r, lime)
        }
        for (x, y, turn) in [(40.0, 52.0, -40.0), (78.0, 66.0, 100.0), (60.0, 42.0, 10.0), (50.0, 82.0, 210.0)] {
            at(c, x, y, turn: turn, scale: 1.4).fill(leaf, with: leafGreen)
        }
        for (x, y) in [(48.0, 62.0), (72.0, 56.0), (62.0, 78.0)] {
            dot(c, x, y, 8, red)
            dot(c, x, y, 4.5, coral)
            dot(c, x - 1.5, y - 1, 1, paleCream)
            dot(c, x + 1.8, y + 1.4, 1, paleCream)
        }
        for (x, y) in [(62.0, 52.0), (40.0, 74.0)] {
            dot(c, x, y, 9, green)
            dot(c, x, y, 7, sage)
            dot(c, x, y, 2, paleLime)
        }
        for (x, y, turn) in [(72.0, 42.0, 15.0), (56.0, 68.0, 40.0), (82.0, 58.0, -20.0), (52.0, 38.0, -30.0)] {
            at(c, x, y, turn: turn).fill(Path(roundedRect: CGRect(x: -4, y: -4, width: 8, height: 8), cornerRadius: 1.5), with: white)
        }
        line(c, CGPoint(x: 66, y: 62), CGPoint(x: 76, y: 70), CGPoint(x: 86, y: 66), plum, 3)
    }

    private static func fish(_ c: GraphicsContext) {
        dot(c, 60, 60, 39, sage)
        c.fill(Path { p in
            p.move(to: CGPoint(x: 32, y: 62))
            p.addCurve(to: CGPoint(x: 88, y: 46), control1: CGPoint(x: 40, y: 40), control2: CGPoint(x: 70, y: 32))
            p.addCurve(to: CGPoint(x: 32, y: 62), control1: CGPoint(x: 84, y: 70), control2: CGPoint(x: 52, y: 82))
        }, with: coral)
        line(c, CGPoint(x: 44, y: 62), CGPoint(x: 48, y: 50), CGPoint(x: 58, y: 44), pink, 3.5)
        line(c, CGPoint(x: 58, y: 64), CGPoint(x: 62, y: 50), CGPoint(x: 72, y: 44), pink, 3.5)
        line(c, CGPoint(x: 72, y: 60), CGPoint(x: 75, y: 52), CGPoint(x: 80, y: 46), pink, 3.5)
        for (x, y, r) in [(48.0, 82.0, 8.0), (66.0, 84.0, 8.0), (82.0, 74.0, 7.0)] {
            dot(c, x, y, r, yellow)
            dot(c, x - 2, y - 2, 1.6, paleCream)
        }
        line(c, CGPoint(x: 38, y: 72), CGPoint(x: 42, y: 76), CGPoint(x: 48, y: 80), leafGreen, 3)
        line(c, CGPoint(x: 74, y: 88), CGPoint(x: 80, y: 86), CGPoint(x: 82, y: 82), leafGreen, 3)
        dot(c, 38, 40, 9, ink(0xFBE27A))
        dot(c, 38, 40, 6, ink(0xFFF3B8))
    }

    private static func steak(_ c: GraphicsContext, seed: UInt32) {
        let cut = Path { p in
            p.move(to: CGPoint(x: -24, y: -4))
            p.addCurve(to: CGPoint(x: 8, y: -20), control1: CGPoint(x: -24, y: -22), control2: CGPoint(x: -4, y: -22))
            p.addCurve(to: CGPoint(x: 26, y: 8), control1: CGPoint(x: 22, y: -18), control2: CGPoint(x: 30, y: -6))
            p.addCurve(to: CGPoint(x: -24, y: -4), control1: CGPoint(x: 20, y: 26), control2: CGPoint(x: -24, y: 18))
        }
        let piece = at(c, 54, 66, turn: -16)
        piece.fill(cut, with: darkBrown)
        at(c, 53, 64, turn: -16, scale: 0.86).fill(cut, with: brown)
        for dx in [-14.0, -2, 10] {
            line(piece, CGPoint(x: dx - 3, y: -10), CGPoint(x: dx, y: -1), CGPoint(x: dx + 6, y: 9), darkBrown, 3.4)
        }
        dot(piece, 4, -4, 5, paleCream)
        // Greens and roast potatoes.
        for (x, y) in [(70.0, 34.0), (80.0, 42.0), (62.0, 32.0)] {
            dot(c, x, y, 7, green)
            dot(c, x - 1, y - 2, 4, leafGreen)
        }
        for (x, y, turn) in [(84.0, 62.0, 20.0), (80.0, 76.0, -30.0), (40.0, 36.0, 40.0)] {
            at(c, x, y, turn: turn).fill(Path(roundedRect: CGRect(x: -7, y: -6, width: 14, height: 12), cornerRadius: 4), with: gold)
        }
        specks(c, seed, ink(0x2A1730), count: 6, radius: 0.8)
    }

    private static func eggs(_ c: GraphicsContext) {
        let white1 = Path { p in
            p.move(to: CGPoint(x: -20, y: 0))
            p.addCurve(to: CGPoint(x: 2, y: -18), control1: CGPoint(x: -22, y: -16), control2: CGPoint(x: -8, y: -20))
            p.addCurve(to: CGPoint(x: 19, y: 2), control1: CGPoint(x: 12, y: -16), control2: CGPoint(x: 22, y: -10))
            p.addCurve(to: CGPoint(x: -20, y: 0), control1: CGPoint(x: 14, y: 22), control2: CGPoint(x: -18, y: 18))
        }
        for (x, y, turn) in [(48.0, 48.0, 0.0), (66.0, 70.0, 140.0)] {
            at(c, x, y, turn: turn).fill(white1, with: ink(0xF2E9D2))
            at(c, x, y - 1.5, turn: turn, scale: 0.92).fill(white1, with: paleCream)
            dot(c, x, y, 8.5, yolk)
            dot(c, x - 2.5, y - 3, 2.2, paleCream)
        }
        at(c, 80, 40, turn: 30).fill(Path(roundedRect: CGRect(x: -10, y: -13, width: 20, height: 24), cornerRadius: 6), with: crust)
        at(c, 80, 40, turn: 30).fill(Path(roundedRect: CGRect(x: -7, y: -10, width: 14, height: 18), cornerRadius: 4), with: ink(0xF4D9A0))
        dot(c, 38, 74, 7, red)
        dot(c, 38, 74, 3, coral)
        basil(c, 36, 62, turn: -30)
    }

    private static func pancakes(_ c: GraphicsContext) {
        for (x, y) in [(64.0, 66.0), (58.0, 62.0), (60.0, 56.0)] {
            dot(c, x, y + 2, 28, darkBrown)
            dot(c, x, y, 28, crust)
            dot(c, x, y - 1, 23, ink(0xF0BE6E))
        }
        line(c, CGPoint(x: 46, y: 52), CGPoint(x: 62, y: 66), CGPoint(x: 72, y: 48), ink(0xB96A1E), 6)
        at(c, 58, 52, turn: 14).fill(Path(roundedRect: CGRect(x: -7, y: -7, width: 14, height: 14), cornerRadius: 3), with: ink(0xFBE27A))
        for (x, y, hue) in [(70.0, 58.0, 0), (66.0, 70.0, 1), (76.0, 66.0, 0), (46.0, 66.0, 1), (52.0, 72.0, 0)] {
            dot(c, x, y, 5, hue == 0 ? deepRed : ink(0x34457E))
            dot(c, x - 1.4, y - 1.6, 1.2, white)
        }
        basil(c, 72, 48, turn: 50, scale: 0.8)
    }

    private static func bread(_ c: GraphicsContext) {
        let loaf = Path(roundedRect: CGRect(x: -31, y: -17, width: 62, height: 34), cornerRadius: 17)
        at(c, 60, 63, turn: -24).fill(loaf, with: darkBrown)
        let top = at(c, 59, 59, turn: -24)
        top.fill(loaf, with: crust)
        at(top, 0, -3, scale: 0.84).fill(loaf, with: ink(0xE8B468))
        for dx in [-17.0, -3, 11] {
            line(top, CGPoint(x: dx - 3, y: -11), CGPoint(x: dx + 6, y: -3), CGPoint(x: dx + 6, y: 9), paleCream, 4)
        }
        // Butter, and what the knife left behind.
        at(c, 84, 82, turn: 14).fill(Path(roundedRect: CGRect(x: -7, y: -5, width: 14, height: 10), cornerRadius: 3), with: ink(0xFBE27A))
        for (x, y) in [(38.0, 86.0), (46.0, 91.0), (34.0, 78.0), (88.0, 42.0)] { dot(c, x, y, 1.6, crust) }
    }

    private static func potatoes(_ c: GraphicsContext, seed: UInt32) {
        let wedge = Path { p in
            p.move(to: CGPoint(x: -16, y: 5))
            p.addQuadCurve(to: CGPoint(x: 16, y: 5), control: CGPoint(x: 0, y: -17))
            p.addQuadCurve(to: CGPoint(x: -16, y: 5), control: CGPoint(x: 0, y: 11))
        }
        for (x, y, turn) in [(44.0, 48.0, -30.0), (72.0, 42.0, 18.0), (40.0, 72.0, 200.0), (82.0, 64.0, 96.0),
                             (62.0, 82.0, 168.0), (60.0, 60.0, -8.0)] {
            at(c, x, y + 2.5, turn: turn).fill(wedge, with: darkBrown)
            at(c, x, y, turn: turn).fill(wedge, with: gold)
            at(c, x, y + 0.6, turn: turn, scale: 0.72).fill(wedge, with: ink(0xFBD98A))
        }
        specks(c, seed, green, count: 12, radius: 1.5)
        basil(c, 80, 84, turn: 120, scale: 0.8)
    }

    /// The plate is its saucer.
    private static func coffee(_ c: GraphicsContext) {
        at(c, 90, 44, turn: -32).stroke(
            Path(roundedRect: CGRect(x: -9, y: -6, width: 18, height: 12), cornerRadius: 6), with: coral, lineWidth: 5
        )
        dot(c, 61, 63, 31, .color(.black.opacity(0.12)))
        dot(c, 60, 60, 31, coral)
        dot(c, 60, 60, 26, darkBrown)
        dot(c, 60, 60, 24, brown)
        // A heart poured in milk.
        let heart = Path { p in
            p.move(to: CGPoint(x: 0, y: 13))
            p.addCurve(to: CGPoint(x: 0, y: -5), control1: CGPoint(x: -22, y: -2), control2: CGPoint(x: -9, y: -17))
            p.addCurve(to: CGPoint(x: 0, y: 13), control1: CGPoint(x: 9, y: -17), control2: CGPoint(x: 22, y: -2))
        }
        at(c, 60, 60, turn: -14).fill(heart, with: paleCream)
        at(c, 30, 88, turn: 38).fill(Path(roundedRect: CGRect(x: -7, y: -5, width: 14, height: 10), cornerRadius: 2), with: white)
        at(c, 30, 88, turn: 38).stroke(Path(roundedRect: CGRect(x: -7, y: -5, width: 14, height: 10), cornerRadius: 2), with: cream, lineWidth: 1.5)
    }

    /// A glass from above, with a slice on the rim.
    private static func juice(_ c: GraphicsContext) {
        dot(c, 62, 64, 31, .color(.black.opacity(0.12)))
        dot(c, 60, 60, 31, ink(0xDCE8F5))
        dot(c, 60, 60, 27, orange)
        dot(c, 56, 56, 20, yellow)
        for (x, y, turn) in [(50.0, 66.0, 18.0), (66.0, 72.0, -24.0)] {
            at(c, x, y, turn: turn).fill(Path(roundedRect: CGRect(x: -7, y: -7, width: 14, height: 14), cornerRadius: 3), with: .color(.white.opacity(0.6)))
        }
        dot(c, 80, 44, 14, orange)
        dot(c, 80, 44, 11, ink(0xFFE3A3))
        for index in 0..<3 {
            let angle = Double(index) / 3 * .pi + 0.3
            line(
                c, CGPoint(x: 80 - cos(angle) * 10, y: 44 - sin(angle) * 10), CGPoint(x: 80, y: 44),
                CGPoint(x: 80 + cos(angle) * 10, y: 44 + sin(angle) * 10), orange, 1.8
            )
        }
        line(c, CGPoint(x: 56, y: 58), CGPoint(x: 44, y: 42), CGPoint(x: 32, y: 26), red, 5)
        basil(c, 68, 58, turn: 40, scale: 0.8)
    }

    private static func cake(_ c: GraphicsContext) {
        let wedge = Path { p in
            p.move(to: CGPoint(x: -28, y: 4))
            p.addLine(to: CGPoint(x: 22, y: -24))
            p.addQuadCurve(to: CGPoint(x: 26, y: 24), control: CGPoint(x: 36, y: 0))
            p.closeSubpath()
        }
        at(c, 58, 65).fill(wedge, with: darkBrown)
        at(c, 58, 59).fill(wedge, with: ink(0xF4D9A0))
        at(c, 58, 56).fill(wedge, with: pink)
        line(c, CGPoint(x: 80, y: 34), CGPoint(x: 92, y: 56), CGPoint(x: 84, y: 80), paleCream, 5)
        for (x, y) in [(70.0, 50.0), (56.0, 58.0)] {
            dot(c, x, y, 7, red)
            dot(c, x - 2, y - 2.5, 1.6, white)
            basil(c, x, y - 4, turn: 24, scale: 0.55)
        }
        dot(c, 72, 66, 4, ink(0x34457E))
        for (x, y) in [(34.0, 40.0), (46.0, 32.0), (38.0, 80.0), (52.0, 88.0)] { dot(c, x, y, 2, gold) }
    }
}
