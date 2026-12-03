// Ingredient lines, understood: "2 su bardağı un", "1,5 dl mjölk", "200g
// butter", "a pinch of salt". Best effort and deterministic, for meal prep
// (meals:prepList, meals:addPrepToShopping, pantry.ts). Pure: no Convex
// imports, so `scripts/test-ingredients.mjs` can run it under node.
//
// What it does, in order:
//   1. Unicode fractions (½ ¼ ¾ ⅓ …) and "1 1/2", "1/2", "1,5" become numbers.
//   2. A leading amount: a number, a range ("2-3", "2 to 3", "2 ile 3",
//      "2–3": the upper end is taken, so the shop never comes up short), a
//      multiplier ("2 x 400 g"), or a number word in en/tr/sv ("a", "one",
//      "bir", "yarım", "bir buçuk", "en", "ett", "två", "halv").
//   3. A unit right after it, glued or not ("200g", "200 g"), from the table
//      below. Units outside the canonical set are converted on the spot:
//      oz/lb to g, cl/dl to ml, Turkish cups and the dessert spoon to ml,
//      Swedish krm to ml. Cups are metric (240 ml), su bardağı 200 ml, çay
//      bardağı 100 ml, yemek kaşığı = tbsp (15 ml), tatlı kaşığı 10 ml, çay
//      kaşığı = tsp (5 ml), msk = tbsp, tsk = tsp.
//   4. The rest is the name; a size word ("large", "büyük", "stor") and
//      anything after a comma, in brackets, or a trailing "to taste" / "efter
//      smak" / "isteğe göre" goes to `note`.
//   5. An amount with no unit is pieces (`pc`).
//
// A line with no amount at all ("salt", "Taze çekilmiş karabiber") is still
// an ingredient, just without a quantity. A line is *unparsed* (`ok: false`)
// only when there is no name left, or when it has a digit the parser did not
// read as the amount ("Juice of 1 lemon"): summing those would be a guess.

export const CANONICAL_UNITS = [
  "g", "kg", "ml", "l", "tsp", "tbsp", "cup", "pc",
  "pinch", "clove", "can", "pack", "bunch", "slice",
] as const;
export type Unit = (typeof CANONICAL_UNITS)[number];
export type Family = "mass" | "volume" | "count";

/** The longest ingredient line read; the rest is cut before parsing. */
export const MAX_LINE = 300;

export type StructuredIngredient = {
  qty?: number;
  unit?: Unit;
  name: string;
  note?: string;
  raw: string;
};

const UNIT_SET = new Set<string>(CANONICAL_UNITS);

/** A canonical unit, or undefined for anything else (lenient on input). */
export function canonicalUnit(unit: string | undefined | null): Unit | undefined {
  if (!unit) return undefined;
  const u = unit.trim().toLowerCase();
  return UNIT_SET.has(u) ? (u as Unit) : undefined;
}

/** Grams or millilitres per unit, for the units that convert. */
const BASE: Partial<Record<Unit, { family: "mass" | "volume"; factor: number }>> = {
  g: { family: "mass", factor: 1 },
  kg: { family: "mass", factor: 1000 },
  ml: { family: "volume", factor: 1 },
  l: { family: "volume", factor: 1000 },
  tsp: { family: "volume", factor: 5 },
  tbsp: { family: "volume", factor: 15 },
  cup: { family: "volume", factor: 240 },
};

export function familyOf(unit: Unit | undefined): Family {
  return (unit && BASE[unit]?.family) || "count";
}

/**
 * The amount in its family's base (g or ml), or in its own unit for counts.
 * `pc` for a count with no unit.
 */
export function toBase(qty: number, unit: Unit | undefined): { family: Family; unit: Unit; amount: number } {
  const b = unit ? BASE[unit] : undefined;
  if (b) return { family: b.family, unit: b.family === "mass" ? "g" : "ml", amount: qty * b.factor };
  return { family: "count", unit: unit ?? "pc", amount: qty };
}

// ---------------------------------------------------------------------------
// Folding: one character in, one character out, so an index into the folded
// string is an index into the original.

const FOLD: Record<string, string> = {
  ı: "i", İ: "i", I: "i", ğ: "g", Ğ: "g", ş: "s", Ş: "s", ç: "c", Ç: "c",
  ö: "o", Ö: "o", ü: "u", Ü: "u", å: "a", Å: "a", ä: "a", Ä: "a",
  é: "e", É: "e", è: "e", ê: "e", ë: "e", á: "a", à: "a", â: "a",
  í: "i", î: "i", ï: "i", ó: "o", ò: "o", ô: "o", ø: "o", Ø: "o",
  ú: "u", ù: "u", û: "u", ñ: "n", ß: "s", æ: "a", Æ: "a",
  "–": "-", "—": "-", "×": "x", "⁄": "/",
};

/** Lowercase, Latin diacritics off, same length as the input. */
export function fold(s: string): string {
  let out = "";
  for (const ch of s) {
    const mapped = FOLD[ch];
    if (mapped !== undefined) {
      out += mapped;
      continue;
    }
    const lower = ch.toLowerCase();
    out += lower.length === ch.length ? lower : ch;
  }
  return out;
}

const UNICODE_FRACTIONS: Record<string, number> = {
  "½": 1 / 2, "⅓": 1 / 3, "⅔": 2 / 3, "¼": 1 / 4, "¾": 3 / 4, "⅕": 1 / 5,
  "⅖": 2 / 5, "⅗": 3 / 5, "⅘": 4 / 5, "⅙": 1 / 6, "⅚": 5 / 6, "⅛": 1 / 8,
  "⅜": 3 / 8, "⅝": 5 / 8, "⅞": 7 / 8,
};

function trimNumber(n: number): string {
  return String(Math.round(n * 1000) / 1000);
}

/**
 * Numbers in one spelling: "1½" and "1 ½" → "1.5", "1 1/2" → "1.5",
 * "1/2" → "0.5", "1,5" → "1.5", "1,500" → "1500". Exported for prepPlan.ts.
 */
export function normalizeNumbers(s: string): string {
  let t = s.replace(/(?:(?<!\d)(\d+)\s*)?([½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞])/g, (_m, whole: string | undefined, f: string) =>
    trimNumber((whole ? Number(whole) : 0) + UNICODE_FRACTIONS[f]),
  );
  t = t.replace(/⁄/g, "/");
  t = t.replace(/(?<![\d/])(\d+)\s+(\d+)\/(\d+)/g, (m, w: string, n: string, d: string) =>
    Number(d) > 0 ? trimNumber(Number(w) + Number(n) / Number(d)) : m,
  );
  t = t.replace(/(?<![\d/])(\d+)\/(\d+)/g, (m, n: string, d: string) =>
    Number(d) > 0 ? trimNumber(Number(n) / Number(d)) : m,
  );
  // Thousands: a comma or point followed by exactly three digits and no more.
  t = t.replace(/(\d),(\d{3})(?!\d)/g, "$1$2");
  t = t.replace(/(\d),(\d{1,2})(?!\d)/g, "$1.$2");
  return t;
}

// ---------------------------------------------------------------------------
// Units. Phrases are folded (see `fold`). `factor` turns one of the phrase's
// units into `unit`.

type UnitEntry = { phrases: string[]; unit: Unit; factor: number };

const UNITS: UnitEntry[] = [
  { phrases: ["g", "gr", "gram", "grams", "gramme", "grammes", "grami", "gramm"], unit: "g", factor: 1 },
  { phrases: ["kg", "kilo", "kilos", "kilogram", "kilograms", "kilogrami"], unit: "kg", factor: 1 },
  { phrases: ["oz", "ounce", "ounces"], unit: "g", factor: 28.35 },
  { phrases: ["lb", "lbs", "pound", "pounds"], unit: "g", factor: 453.6 },
  { phrases: ["ml", "mililitre", "millilitre", "millilitres", "milliliter", "milliliters", "mililitre"], unit: "ml", factor: 1 },
  { phrases: ["cl"], unit: "ml", factor: 10 },
  { phrases: ["dl", "deciliter", "decilitre"], unit: "ml", factor: 100 },
  { phrases: ["l", "lt", "liter", "liters", "litre", "litres", "litresi", "litre"], unit: "l", factor: 1 },
  { phrases: ["fl oz", "fluid ounce", "fluid ounces"], unit: "ml", factor: 29.57 },
  { phrases: ["tsp", "teaspoon", "teaspoons", "tsk", "cay kasigi", "cay kasik", "ck"], unit: "tsp", factor: 1 },
  { phrases: ["tbsp", "tbs", "tablespoon", "tablespoons", "msk", "yemek kasigi", "yemek kasik", "yk", "kasik", "kasigi"], unit: "tbsp", factor: 1 },
  { phrases: ["tatli kasigi", "tatli kasik", "tk"], unit: "ml", factor: 10 },
  { phrases: ["krm", "kryddmatt"], unit: "ml", factor: 1 },
  { phrases: ["cup", "cups", "kopp", "koppar"], unit: "cup", factor: 1 },
  { phrases: ["su bardagi", "su bardak", "bardak", "bardagi"], unit: "ml", factor: 200 },
  { phrases: ["cay bardagi", "cay bardak"], unit: "ml", factor: 100 },
  { phrases: ["pinch", "pinches", "dash", "dashes", "nypa", "nypor", "tutam"], unit: "pinch", factor: 1 },
  { phrases: ["clove", "cloves", "dis", "klyfta", "klyftor"], unit: "clove", factor: 1 },
  { phrases: ["can", "cans", "tin", "tins", "burk", "burkar", "konserve", "kutu"], unit: "can", factor: 1 },
  { phrases: ["pack", "packs", "package", "packages", "packet", "packets", "paket", "paketi", "forp", "forpackning", "forpackningar", "pkt"], unit: "pack", factor: 1 },
  { phrases: ["bunch", "bunches", "knippe", "knippa", "knippen", "demet"], unit: "bunch", factor: 1 },
  { phrases: ["slice", "slices", "skiva", "skivor", "dilim"], unit: "slice", factor: 1 },
  { phrases: ["piece", "pieces", "pcs", "pc", "st", "styck", "stycken", "adet", "tane"], unit: "pc", factor: 1 },
];

const UNIT_PHRASES: { phrase: string; entry: UnitEntry }[] = UNITS.flatMap((entry) =>
  entry.phrases.map((phrase) => ({ phrase, entry })),
).sort((a, b) => b.phrase.length - a.phrase.length);

const BOUNDARY = /^(?:$|[\s.,;:()/-])/;

function matchUnit(folded: string, at: number): { entry: UnitEntry; length: number } | null {
  for (const { phrase, entry } of UNIT_PHRASES) {
    if (!folded.startsWith(phrase, at)) continue;
    const after = folded.slice(at + phrase.length);
    if (!BOUNDARY.test(after)) continue;
    // "st." "gr." "pkt."
    const dot = after.startsWith(".") && phrase.length <= 4 ? 1 : 0;
    return { entry, length: phrase.length + dot };
  }
  return null;
}

/**
 * A unit as somebody wrote it ("dl", "oz", "su bardağı", "tbsp") as a
 * canonical unit and the factor into it, or null when it is not one the
 * parser knows. For amounts that arrive already split (`structuredIngredients`).
 */
export function unitFromText(text: string | undefined | null): { unit: Unit; factor: number } | null {
  if (!text) return null;
  const f = fold(text.trim().slice(0, 40));
  if (!f) return null;
  if (UNIT_SET.has(f)) return { unit: f as Unit, factor: 1 };
  const m = matchUnit(f, 0);
  if (m && m.length >= f.length) return { unit: m.entry.unit, factor: m.entry.factor };
  return null;
}

// Number words, folded. Only read at the very start of a line, followed by
// more text.
const NUMBER_WORDS: Record<string, number> = {
  a: 1, an: 1, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7,
  eight: 8, nine: 9, ten: 10, twelve: 12, dozen: 12, half: 0.5,
  bir: 1, iki: 2, uc: 3, dort: 4, bes: 5, alti: 6, yedi: 7, sekiz: 8, dokuz: 9, on: 10,
  yarim: 0.5, ceyrek: 0.25,
  en: 1, ett: 1, tva: 2, tre: 3, fyra: 4, fem: 5, sex: 6, sju: 7, atta: 8, nio: 9, tio: 10,
  halv: 0.5, halvt: 0.5, halva: 0.5,
};
const EN_WORDS = new Set(["a", "an", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "twelve", "dozen", "half"]);
const TR_WORDS = new Set(["bir", "iki", "uc", "dort", "bes", "alti", "yedi", "sekiz", "dokuz", "on", "yarim", "ceyrek"]);
/** Words that say a line is English, where a Turkish number word is not one. */
const ENGLISH_LINE = /\b(?:of|the|and|for|with|to|or|into)\b/;
const TURKISH_LETTERS = /[ğşıİçöüĞŞÇÖÜ]/;
/**
 * Turkish words, folded, that say a line is Turkish when it has no Turkish
 * letters ("on yumurta"): things counted by the piece, and the everyday words
 * around them. A word list beats letter detection: plenty of Turkish lines
 * are plain ASCII.
 */
const TURKISH_HINTS = new Set([
  // counted things
  "yumurta", "domates", "patates", "sogan", "sarimsak", "kofte", "biber", "limon", "ceviz",
  "findik", "zeytin", "havuc", "elma", "armut", "muz", "portakal", "mandalina", "salatalik",
  "kabak", "patlican", "mantar", "hurma", "kayisi", "incir", "erik", "badem", "karpuz",
  "kavun", "simit", "ekmek", "yufka", "lavas", "pide", "sucuk", "sosis", "tavuk", "but",
  "pirzola", "kiraz", "cilek", "nane", "maydanoz", "dereotu", "marul", "pirasa", "kereviz",
  "enginar", "bamya", "karnabahar", "brokoli", "lahana", "turp", "pancar", "fasulye",
  // units and the words around them
  "adet", "tane", "dilim", "dis", "demet", "tutam", "kutu", "paket", "bardak", "bardagi",
  "kasik", "kasigi", "su", "cay", "yemek", "tatli", "buyuk", "kucuk", "orta", "boy", "iri",
  "kuru", "taze", "yesil", "kirmizi", "sivri", "dolmalik", "carliston", "ve", "ile", "icin",
  "kadar", "biraz", "tuz", "yag", "un", "seker", "dogranmis", "rendelenmis", "kiyilmis",
  "ezilmis", "haslanmis", "soyulmus", "ince", "kalin", "yarim",
]);

/**
 * Whether a leading number word is an amount. A unit after it always makes
 * it one ("a pinch", "bir tutam", "en nypa"). Without a unit: English "a"/
 * "one"/"half" before a short name ("a lemon"); English two-and-up only
 * before a plural ("two eggs", never "five spice"); Turkish words only on a
 * line that does not read as English, and "on" (ten) only with Turkish
 * letters on the line; Swedish words before a short name.
 */
function numberWordIsAmount(word: string, restFolded: string, raw: string): boolean {
  const rest = restFolded.trim();
  if (!rest) return false;
  // The name part only: what follows a comma or a bracket is a note.
  const words = rest.split(/[,;(]/)[0].trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return false;
  const value = NUMBER_WORDS[word];
  if (value === 1 && VAGUE_AFTER_ONE.has(words[0])) return false;
  const afterHalf = rest.replace(/^(?:bucuk|half|halv)\s+/, "");
  if (matchUnit(afterHalf, 0)) return true;
  if (EN_WORDS.has(word)) {
    if (value <= 1 || word === "dozen") return words.length <= 3;
    return /[^s]s$/.test(words[0]) && words.length <= 4;
  }
  if (TR_WORDS.has(word)) {
    if (ENGLISH_LINE.test(rest)) return false;
    // "on" is also English: ten only on a line that reads as Turkish, by its
    // letters or by a word from the list ("on yumurta", "on adet köfte"),
    // never "on top of the cake".
    if (word === "on" && !TURKISH_LETTERS.test(raw) && !words.some((w) => TURKISH_HINTS.has(w))) {
      return false;
    }
    return words.length <= 4;
  }
  return words.length <= 4;
}

/** After "a"/"an"/"en"/"bir": words that mean "some", not "one". */
const VAGUE_AFTER_ONE = new Set([
  "few", "little", "bit", "couple", "handful", "splash", "drizzle", "knob", "some",
  "kac", "az", "biraz", "avuc", "par", "nagra", "lite", "skvatt", "klick",
]);

const LEADING_FILLER = /^(?:about|approx\.?|approximately|around|ca\.?|cirka|ungefar|yaklasik|asagi yukari)\s+/;

const SIZE_WORDS = new Set([
  "large", "medium", "small", "big", "medium-sized", "extra-large",
  "buyuk", "orta", "kucuk", "boy", "orta boy", "iri",
  "stor", "stora", "liten", "litet", "sma", "medelstor", "medelstora",
]);

const TRAILING_NOTES = [
  "to taste", "for serving", "for garnish", "optional", "as needed",
  "istege gore", "istege bagli", "yeteri kadar", "damak tadina gore",
  "efter smak", "till servering", "valfritt",
];

const RANGE = /^\s*(?:-|to|or|ile|veya|till|a|à)\s*(\d+(?:\.\d+)?)/;

/**
 * One line, read. Never throws. `ok` false: the line is listed as unparsed
 * rather than summed (see the header).
 */
export function parseIngredientLine(rawInput: string): { item: StructuredIngredient; ok: boolean } {
  const raw = (rawInput ?? "").toString().slice(0, MAX_LINE).trim();
  let text = normalizeNumbers(raw.replace(/^[\s\-•*·–—]+/, "")).trim();
  let folded = fold(text);

  const filler = LEADING_FILLER.exec(folded);
  if (filler) {
    text = text.slice(filler[0].length);
    folded = folded.slice(filler[0].length);
  }

  let qty: number | undefined;
  let unit: Unit | undefined;
  let at = 0;

  const num = /^(\d+(?:\.\d+)?)/.exec(folded);
  if (num) {
    qty = Number(num[1]);
    at = num[0].length;
    const range = RANGE.exec(folded.slice(at));
    // "2 a 3" only with spaces: "200 a" is not a range.
    if (range && Number(range[1]) >= qty) {
      qty = Number(range[1]);
      at += range[0].length;
    }
    const times = /^\s*x\s*(\d+(?:\.\d+)?)/.exec(folded.slice(at));
    if (times) {
      qty *= Number(times[1]);
      at += times[0].length;
    }
  } else {
    const word = /^([a-z]+)\s+/.exec(folded);
    // Turkish number words written without their letters ("uc", "dort",
    // "bes", "alti") are in NUMBER_WORDS already, folded.
    if (word && word[1] in NUMBER_WORDS) {
      if (numberWordIsAmount(word[1], folded.slice(word[0].length), raw)) {
        qty = NUMBER_WORDS[word[1]];
        at = word[0].length;
        // "bir buçuk" 1.5, "a half" 0.5, "en halv" 0.5
        const half = /^(?:bucuk|half|halv)\s+/.exec(folded.slice(at));
        if (half) {
          qty = word[1] === "bir" ? 1.5 : 0.5;
          at += half[0].length;
        }
        // "half a lemon"
        const article = qty === 0.5 ? /^(?:a|an)\s+/.exec(folded.slice(at)) : null;
        if (article) at += article[0].length;
      }
    }
  }

  if (qty !== undefined) {
    while (folded[at] === " ") at++;
    const u = matchUnit(folded, at);
    if (u) {
      qty = qty * u.entry.factor;
      unit = u.entry.unit;
      at += u.length;
    } else {
      unit = "pc";
    }
    const of = /^\s*(?:of|av)\s+/.exec(folded.slice(at));
    if (of) at += of[0].length;
    if (!Number.isFinite(qty) || qty <= 0) qty = undefined;
  }

  let rest = text.slice(at).trim();
  const notes: string[] = [];

  // Brackets to the note.
  rest = rest.replace(/\(([^)]*)\)/g, (_m, inner: string) => {
    if (inner.trim()) notes.push(inner.trim());
    return " ";
  });
  // After the first comma, or a " - ", to the note.
  const cut = /,|\s-\s|;/.exec(rest);
  if (cut) {
    const tail = rest.slice(cut.index + cut[0].length).trim();
    if (tail) notes.push(tail);
    rest = rest.slice(0, cut.index);
  }
  rest = rest.replace(/\s+/g, " ").trim();

  // Size words at the front.
  for (;;) {
    const f = fold(rest);
    const two = /^([a-z-]+ [a-z-]+)\s+/.exec(f);
    if (two && SIZE_WORDS.has(two[1])) {
      notes.unshift(rest.slice(0, two[1].length));
      rest = rest.slice(two[0].length).trim();
      continue;
    }
    const one = /^([a-z-]+)\s+/.exec(f);
    if (one && SIZE_WORDS.has(one[1])) {
      notes.unshift(rest.slice(0, one[1].length));
      rest = rest.slice(one[0].length).trim();
      continue;
    }
    break;
  }
  // Trailing "to taste" and friends.
  {
    const f = fold(rest);
    for (const t of TRAILING_NOTES) {
      if (f.endsWith(" " + t) || f === t) {
        notes.push(rest.slice(rest.length - t.length).trim());
        rest = rest.slice(0, rest.length - t.length).trim();
        break;
      }
    }
  }
  rest = rest.replace(/^[\s.,;:-]+|[\s.,;:-]+$/g, "");

  const item: StructuredIngredient = { name: rest, raw };
  if (qty !== undefined) item.qty = Math.round(qty * 1000) / 1000;
  if (unit !== undefined && qty !== undefined) item.unit = unit;
  if (notes.length) item.note = notes.join(", ");

  const ok = rest.length > 0 && !(qty === undefined && /\d/.test(rest));
  return { item, ok };
}

/** `parseIngredientLine` without the confidence. */
export function parseIngredient(raw: string): StructuredIngredient {
  return parseIngredientLine(raw).item;
}

/**
 * A recipe's ingredient lines as text, whatever shape they were stored in:
 * strings, or objects with a `name`/`text` (and maybe `amount`/`quantity`).
 */
export function ingredientLines(stored: unknown, cap = 100): string[] {
  if (!Array.isArray(stored)) return [];
  const out: string[] = [];
  for (const entry of stored) {
    if (out.length >= cap) break;
    if (typeof entry === "string") {
      const line = entry.slice(0, MAX_LINE).trim();
      if (line) out.push(line);
    } else if (entry && typeof entry === "object") {
      const o = entry as Record<string, unknown>;
      const name = typeof o.name === "string" ? o.name : typeof o.text === "string" ? o.text : "";
      const amount =
        typeof o.amount === "string" || typeof o.amount === "number"
          ? String(o.amount)
          : typeof o.quantity === "string" || typeof o.quantity === "number"
            ? String(o.quantity)
            : "";
      const line = `${String(amount).slice(0, 40)} ${name.slice(0, MAX_LINE)}`.trim().slice(0, MAX_LINE);
      if (line) out.push(line);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Names, compared.

const DROP_WORDS = new Set(["fresh", "taze", "farsk", "farska", "organic", "organik", "ekologisk"]);

/**
 * English kitchen words the Swedish and Turkish plural rules would cut
 * ("butter" is not the plural of "butt", "creamer" not of "cream"). Checked
 * after the English rule, so "crackers" is "cracker" and stays there.
 */
const KEEP_WORDS = new Set([
  "butter", "creamer", "paneer", "water", "pepper", "ginger", "cider", "vinegar", "sugar",
  "cheddar", "caviar", "liver", "oyster", "lobster", "cucumber", "coriander", "powder",
  "flower", "cauliflower", "cracker", "burger", "lager", "beer", "caper", "juniper",
  "flavor", "flavour", "liquor", "chowder", "cheeseburger", "dinner", "lemongrass",
  "mortar", "tartar", "nectar", "molasses", "dollar", "collar", "cellar", "poppadom",
  "parmesan", "kosher", "summer", "winter", "silver", "leftover", "starter", "boiler",
  "roaster", "fryer", "broiler", "mixer", "seltzer", "porter", "bitter", "liqueur",
  "sambar", "jaggery", "amber", "lavender", "oregano", "turmeric", "tamarind",
]);

/** One word's simple plural off: tr, then en, then sv (see `nameKey`). */
function stem(word: string): string {
  let w = word;
  if (KEEP_WORDS.has(w)) return w;
  if (w.length >= 6 && /(?:ler|lar)$/.test(w) && !KEEP_WORDS.has(w)) w = w.slice(0, -3);
  if (w.length >= 5 && w.endsWith("ies")) w = w.slice(0, -3) + "y";
  else if (w.length >= 5 && w.endsWith("oes")) w = w.slice(0, -2);
  else if (w.length >= 5 && /(?:ches|shes|sses|xes)$/.test(w)) w = w.slice(0, -2);
  else if (w.length >= 4 && w.endsWith("s") && !/(?:ss|us|is)$/.test(w)) w = w.slice(0, -1);
  if (KEEP_WORDS.has(w)) return w;
  if (w.length >= 5 && w.endsWith("or")) w = w.slice(0, -2) + "a";
  else if (w.length >= 5 && w.endsWith("ar")) w = w.slice(0, -2);
  // Not after a double consonant ("butter", "dinner", "morötter"): Swedish
  // -er plurals rarely double, English -er nouns often do.
  else if (w.length >= 6 && w.endsWith("er") && w[w.length - 3] !== w[w.length - 4]) w = w.slice(0, -2);
  return w;
}

/**
 * What two names are compared by: folded (case and diacritics), punctuation
 * off, "fresh"/"taze"/"färsk" off, and every word's simple plural off
 * (en -s/-es/-ies, tr -ler/-lar, sv -or/-ar/-er). The same rules run on both
 * sides, so "Tomatoes" meets "tomato" and "Domatesler" meets "domates"; a
 * stem is never shown to anybody. Irregular plurals do not meet.
 */
export function nameKey(name: string): string {
  const words = fold((name ?? "").slice(0, MAX_LINE))
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
    .split(" ")
    .filter((w) => w && !DROP_WORDS.has(w));
  return words.map(stem).join(" ");
}

// ---------------------------------------------------------------------------
// Amounts, shown.

function roundTo(n: number, step: number): number {
  return Math.round(Math.round(n / step) * step * 1000) / 1000;
}

/**
 * A base amount (g, ml, or a count in its own unit) in the unit a person
 * would write it in: kg from 1000 g, l from 1000 ml, tbsp/tsp for a small
 * volume measured in spoons, and counts rounded up to a half.
 */
export function displayAmount(
  family: Family,
  amount: number,
  countUnit: Unit,
  spoons = false,
): { qty: number; unit: Unit } {
  // Rounded first, then the unit picked from the rounded amount, so 998 g is
  // "1 kg", never "1000 g".
  if (family === "mass") {
    const g = amount >= 50 ? roundTo(amount, 5) : Math.max(1, Math.round(amount));
    if (g >= 1000) return { qty: roundTo(g / 1000, 0.05), unit: "kg" };
    return { qty: g, unit: "g" };
  }
  if (family === "volume") {
    if (spoons && amount < 60) {
      const tsp = Math.max(0.25, roundTo(amount / 5, 0.25));
      if (tsp < 3) return { qty: tsp, unit: "tsp" };
      const tbsp = Math.max(1, roundTo(amount / 15, 0.5));
      if (tbsp * 15 < 60) return { qty: tbsp, unit: "tbsp" };
    }
    const ml = amount >= 100 ? roundTo(amount, 10) : Math.max(1, roundTo(amount, 5));
    if (ml >= 1000) return { qty: roundTo(ml / 1000, 0.05), unit: "l" };
    return { qty: ml, unit: "ml" };
  }
  return { qty: Math.ceil(amount * 2 - 1e-9) / 2, unit: countUnit };
}

/** "500 g", "1.5 kg", "2 tbsp", "3". The fallback text old builds show. */
export function formatAmount(qty: number | undefined | null, unit: Unit | undefined | null): string {
  if (qty === undefined || qty === null) return "";
  const n = String(Math.round(qty * 100) / 100);
  if (!unit || unit === "pc") return n;
  return `${n} ${unit}`;
}

// ---------------------------------------------------------------------------
// Aisles: a coarse guess by keyword, for grouping a prep list. Stems are
// matched against `nameKey` words by prefix.

const AISLES: [string, string[]][] = [
  ["produce", [
    "onion", "garlic", "tomato", "potato", "carrot", "lemon", "lime", "apple", "banana", "bell pepper",
    "cucumber", "lettuce", "spinach", "parsley", "dill", "basil", "mint", "coriander", "cilantro",
    "celery", "zucchini", "courgette", "eggplant", "aubergine", "mushroom", "ginger", "avocado",
    "sogan", "sarimsak", "domate", "patates", "havuc", "limon", "elma", "biber", "salatalik",
    "marul", "ispanak", "maydanoz", "dereotu", "nane", "kabak", "patlican", "mantar", "zencefil",
    "lok", "vitlok", "tomat", "potatis", "morot", "citron", "apel", "gurka", "sallad",
    "persilja", "basilika", "svamp", "ingefara",
  ]],
  ["dairy", [
    "milk", "butter", "cheese", "cream", "yogurt", "yoghurt", "egg", "parmesan", "mozzarella",
    "pecorino", "feta", "sut", "tereyag", "peynir", "krema", "yogurt", "yumurta", "kasar",
    "mjolk", "smor", "ost", "gradde", "yoghurt", "agg", "filmjolk",
  ]],
  ["meat", [
    "chicken", "beef", "pork", "lamb", "mince", "bacon", "sausage", "guanciale", "pancetta", "ham",
    "tavuk", "dana", "kuzu", "kiyma", "sucuk", "pastirma", "kyckling", "notkott", "flask",
    "lamm", "fars", "korv", "skinka",
  ]],
  ["fish", ["salmon", "tuna", "cod", "shrimp", "prawn", "fish", "somon", "ton", "balik", "karides", "lax", "torsk", "rakor", "fisk"]],
  ["bakery", ["bread", "bun", "tortilla", "pita", "ekmek", "lavas", "bazlama", "brod", "tunnbrod"]],
  ["spices", [
    "salt", "pepper", "cumin", "paprika", "cinnamon", "oregano", "thyme", "chili", "turmeric",
    "tuz", "karabiber", "kimyon", "pul biber", "tarcin", "kekik", "zerdecal", "nane",
    "peppar", "spiskummin", "kanel", "timjan",
  ]],
  ["pantry", [
    "flour", "sugar", "rice", "pasta", "spaghetti", "noodle", "oil", "vinegar", "bean", "lentil",
    "chickpea", "stock", "broth", "honey", "tomato paste", "un", "seker", "pirinc", "bulgur",
    "makarna", "spagetti", "yag", "sirke", "fasulye", "mercimek", "nohut", "bal", "salca",
    "mjol", "socker", "ris", "olja", "vinager", "bona", "linser", "kikart", "buljong",
  ]],
  ["frozen", ["frozen", "dondurulmus", "fryst"]],
];

/** A coarse aisle for a name, or undefined. */
export function aisleFor(name: string): string | undefined {
  const key = nameKey(name);
  if (!key) return undefined;
  const words = key.split(" ");
  for (const [aisle, stems] of AISLES) {
    for (const s of stems) {
      const sk = nameKey(s);
      if (sk.includes(" ")) {
        if (key.includes(sk)) return aisle;
      } else if (words.some((w) => w === sk || (sk.length >= 4 && w.startsWith(sk)))) {
        return aisle;
      }
    }
  }
  return undefined;
}

// ---------------------------------------------------------------------------
// Shopping rows, one per name (meals:addPrepToShopping).

export type ShopRow = { name: string; qty?: number; unit?: Unit };
export type ShopGroup = {
  key: string;
  name: string;
  /** Summed per family (and per unit for counts), in display units. */
  amounts: { qty: number; unit: Unit }[];
  /** The amounts as one line: "500 g + 400 ml", "3", "" with none. */
  text: string;
  /** The input rows this group was made of, by index. */
  rows: number[];
};

/**
 * Rows grouped by `nameKey`, first-seen order and name. Amounts of one family
 * are summed (mass, volume, each count unit on its own); a name with an
 * amount in one row and none in another keeps the amount. Rows with no name
 * are left out. Nothing with an amount is dropped.
 */
export function groupShopRows(rows: ShopRow[]): ShopGroup[] {
  type Acc = { key: string; name: string; parts: Map<string, { family: Family; unit: Unit; amount: number; spoons: boolean }>; rows: number[] };
  const groups = new Map<string, Acc>();
  rows.forEach((r, i) => {
    const key = nameKey(r.name);
    if (!key) return;
    let g = groups.get(key);
    if (!g) {
      g = { key, name: r.name.trim(), parts: new Map(), rows: [] };
      groups.set(key, g);
    }
    g.rows.push(i);
    if (r.qty === undefined || !Number.isFinite(r.qty) || r.qty <= 0) return;
    const b = toBase(r.qty, r.unit ?? "pc");
    const partKey = b.family === "count" ? `count:${b.unit}` : b.family;
    const spoon = r.unit === "tsp" || r.unit === "tbsp";
    const p = g.parts.get(partKey);
    if (p) {
      p.amount += b.amount;
      p.spoons = p.spoons && spoon;
    } else {
      g.parts.set(partKey, { family: b.family, unit: b.unit, amount: b.amount, spoons: spoon });
    }
  });
  return [...groups.values()].map((g) => {
    const amounts = [...g.parts.values()].map((p) => displayAmount(p.family, p.amount, p.unit, p.spoons));
    const text = amounts
      .map((a) => (amounts.length > 1 && a.unit === "pc" ? `${formatAmount(a.qty, a.unit)} pc` : formatAmount(a.qty, a.unit)))
      .join(" + ");
    return { key: g.key, name: g.name, amounts, text, rows: g.rows };
  });
}
