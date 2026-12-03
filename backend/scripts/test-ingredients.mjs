// Unit tests for convex/lib/ingredients.ts, convex/lib/prepPlan.ts and
// convex/lib/recipeFields.ts.
// Run: node scripts/test-ingredients.mjs  (bundles both with esbuild first)
import { build } from "esbuild";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const here = dirname(fileURLToPath(import.meta.url));
const out = join(mkdtempSync(join(tmpdir(), "nz-ingredients-")), "bundle.mjs");
await build({
  stdin: {
    contents: `export * from "./convex/lib/ingredients.ts"; export * from "./convex/lib/prepPlan.ts"; export * from "./convex/lib/recipeFields.ts";`,
    resolveDir: join(here, ".."),
    loader: "ts",
  },
  bundle: true, format: "esm", platform: "node", outfile: out, logLevel: "error",
});
const L = await import(pathToFileURL(out).href);

let passed = 0, failed = 0;
function check(name, fn) {
  try { fn(); passed++; } catch (e) { failed++; console.log(`FAIL ${name}\n  ${e.message.split("\n").join("\n  ")}`); }
}
function parses(raw, want, ok = true) {
  check(`parse ${JSON.stringify(raw)}`, () => {
    const { item, ok: got } = L.parseIngredientLine(raw);
    const picked = { qty: item.qty, unit: item.unit, name: item.name };
    if (want.note !== undefined) picked.note = item.note;
    assert.deepEqual(picked, want);
    assert.equal(got, ok, "ok flag");
  });
}

// Turkish
parses("2 su bardağı un", { qty: 400, unit: "ml", name: "un" });
parses("1 çay bardağı süt", { qty: 100, unit: "ml", name: "süt" });
parses("2 yemek kaşığı zeytinyağı", { qty: 2, unit: "tbsp", name: "zeytinyağı" });
parses("1 tatlı kaşığı tuz", { qty: 10, unit: "ml", name: "tuz" });
parses("1 çay kaşığı karabiber", { qty: 1, unit: "tsp", name: "karabiber" });
parses("Bir tutam tuz", { qty: 1, unit: "pinch", name: "tuz" });
parses("yarım demet maydanoz", { qty: 0.5, unit: "bunch", name: "maydanoz" });
parses("bir buçuk su bardağı su", { qty: 300, unit: "ml", name: "su" });
parses("3 diş sarımsak, ezilmiş", { qty: 3, unit: "clove", name: "sarımsak", note: "ezilmiş" });
parses("1 büyük kuru soğan, küçük küçük doğranmış", { qty: 1, unit: "pc", name: "kuru soğan", note: "büyük, küçük küçük doğranmış" });
parses("500g kuru fasulye, akşamdan ıslatılmış", { qty: 500, unit: "g", name: "kuru fasulye" });
parses("2-3 adet domates", { qty: 3, unit: "pc", name: "domates" });
parses("1 kutu nohut", { qty: 1, unit: "can", name: "nohut" });
parses("Taze çekilmiş karabiber", { qty: undefined, unit: undefined, name: "Taze çekilmiş karabiber" });
parses("Tuz (isteğe göre)", { qty: undefined, unit: undefined, name: "Tuz", note: "isteğe göre" });
// Swedish
parses("1,5 dl mjölk", { qty: 150, unit: "ml", name: "mjölk" });
parses("2 msk smör", { qty: 2, unit: "tbsp", name: "smör" });
parses("1 tsk salt", { qty: 1, unit: "tsp", name: "salt" });
parses("1 krm peppar", { qty: 1, unit: "ml", name: "peppar" });
parses("en nypa salt", { qty: 1, unit: "pinch", name: "salt" });
parses("ett ägg", { qty: 1, unit: "pc", name: "ägg" });
parses("2 st gula lökar", { qty: 2, unit: "pc", name: "gula lökar" });
parses("1 burk krossade tomater", { qty: 1, unit: "can", name: "krossade tomater" });
parses("3 vitlöksklyftor", { qty: 3, unit: "pc", name: "vitlöksklyftor" });
parses("4 dl vatten", { qty: 400, unit: "ml", name: "vatten" });
parses("salt efter smak", { qty: undefined, unit: undefined, name: "salt", note: "efter smak" });
parses("2 stora potatisar", { qty: 2, unit: "pc", name: "potatisar" });
// English
parses("200g butter", { qty: 200, unit: "g", name: "butter" });
parses("a pinch of salt", { qty: 1, unit: "pinch", name: "salt" });
parses("½ cup sugar", { qty: 0.5, unit: "cup", name: "sugar" });
parses("1½ cups flour", { qty: 1.5, unit: "cup", name: "flour" });
parses("1 1/2 tsp baking soda", { qty: 1.5, unit: "tsp", name: "baking soda" });
parses("1/4 tsp cayenne", { qty: 0.25, unit: "tsp", name: "cayenne" });
parses("2 to 3 tbsp olive oil", { qty: 3, unit: "tbsp", name: "olive oil" });
parses("3 large eggs", { qty: 3, unit: "pc", name: "eggs", note: "large" });
parses("2 x 400g cans chopped tomatoes", { qty: 800, unit: "g", name: "cans chopped tomatoes" });
parses("1 lb ground beef", { qty: 453.6, unit: "g", name: "ground beef" });
parses("1 lemon", { qty: 1, unit: "pc", name: "lemon" });
parses("2 garlic cloves", { qty: 2, unit: "pc", name: "garlic cloves" });
parses("1.5 kg potatoes", { qty: 1.5, unit: "kg", name: "potatoes" });
parses("1,500 g flour", { qty: 1500, unit: "g", name: "flour" });
parses("about 2 l stock", { qty: 2, unit: "l", name: "stock" });
parses("a few sprigs of thyme", { qty: undefined, unit: undefined, name: "a few sprigs of thyme" });
parses("Freshly ground black pepper", { qty: undefined, unit: undefined, name: "Freshly ground black pepper" });
parses("- 100 ml cream (or milk)", { qty: 100, unit: "ml", name: "cream", note: "or milk" });
parses("Juice of 1 lemon", { qty: undefined, unit: undefined, name: "Juice of 1 lemon" }, false);
parses("", { qty: undefined, unit: undefined, name: "" }, false);

// Names
check("nameKey plurals and diacritics", () => {
  const same = [
    ["Tomatoes", "tomato"], ["Domatesler", "domates"], ["gurkor", "gurka"], ["lökar", "lök"],
    ["Eggs", "egg"], ["berries", "berry"], ["Soğanlar", "soğan"], ["SÜT", "süt"],
    ["Fresh parsley", "parsley"], ["tomater", "tomat"], ["İncir", "incir"], ["Sugars", "sugar"],
  ];
  for (const [a, b] of same) assert.equal(L.nameKey(a), L.nameKey(b), `${a} ~ ${b}`);
  assert.notEqual(L.nameKey("rice"), L.nameKey("flour"));
});

// Amounts
check("displayAmount", () => {
  assert.deepEqual(L.displayAmount("mass", 1250, "pc"), { qty: 1.25, unit: "kg" });
  assert.deepEqual(L.displayAmount("mass", 333, "pc"), { qty: 335, unit: "g" });
  assert.deepEqual(L.displayAmount("volume", 30, "pc", true), { qty: 2, unit: "tbsp" });
  assert.deepEqual(L.displayAmount("volume", 7.5, "pc", true), { qty: 1.5, unit: "tsp" });
  assert.deepEqual(L.displayAmount("volume", 1400, "pc"), { qty: 1.4, unit: "l" });
  assert.deepEqual(L.displayAmount("count", 2.2, "pc"), { qty: 2.5, unit: "pc" });
  assert.equal(L.formatAmount(1.5, "kg"), "1.5 kg");
  assert.equal(L.formatAmount(3, "pc"), "3");
});
check("toBase", () => {
  assert.deepEqual(L.toBase(2, "tbsp"), { family: "volume", unit: "ml", amount: 30 });
  assert.deepEqual(L.toBase(1.5, "kg"), { family: "mass", unit: "g", amount: 1500 });
  assert.deepEqual(L.toBase(2, "clove"), { family: "count", unit: "clove", amount: 2 });
});
check("aisleFor", () => {
  assert.equal(L.aisleFor("tomatoes"), "produce");
  assert.equal(L.aisleFor("süt"), "dairy");
  assert.equal(L.aisleFor("mjölk"), "dairy");
  assert.equal(L.aisleFor("black pepper"), "spices");
  assert.equal(L.aisleFor("un"), "pantry");
  assert.equal(L.aisleFor("widgets"), undefined);
});

// Durations
const minutes = [
  ["Bake for 25 minutes", 25], ["Simmer 10-15 min", 15], ["1 1/2 hours in the oven", 90],
  ["Fırında 40 dakika pişirin", 40], ["1,5 saat demlendirin", 90], ["Yarım saat dinlendirin", 30],
  ["Låt sjuda i 20 minuter", 20], ["Grädda i ugnen 1 timme", 60], ["Marinate overnight", 480],
  ["Akşamdan ıslatın", 480], ["Låt vila en halvtimme", 30], ["Stir well", null],
  ["Cook 1 h 20 min", 80], ["Heat to 200 degrees", null],
];
for (const [text, want] of minutes) check(`minutes ${JSON.stringify(text)}`, () => assert.equal(L.stepMinutes(text), want));

check("classifyStep", () => {
  assert.equal(L.classifyStep("Bake for 25 minutes").passive, true);
  assert.equal(L.classifyStep("Add the rest of the flour").passive, false);
  assert.equal(L.classifyStep("Fry the onions for 8 minutes").passive, false);
  assert.equal(L.classifyStep("Boil the pasta for 10 minutes").passive, true);
  assert.equal(L.classifyStep("Boil the kettle for 2 minutes").passive, false);
  const pre = L.classifyStep("Preheat the oven to 200°C");
  assert.deepEqual([pre.passive, pre.durationMinutes, pre.estimated], [true, 10, true]);
  assert.equal(L.classifyStep("Fırını 180 dereceye ısıtın").passive, true);
  const chop = L.classifyStep("Chop the onions");
  assert.deepEqual([chop.passive, chop.durationMinutes, chop.estimated], [false, 5, true]);
});

check("planPrep: the long bake goes in first, active work fills the wait", () => {
  const plan = L.planPrep([
    { recipeId: "salad", steps: ["Chop the cucumber", "Dress the salad"] },
    { recipeId: "stew", steps: ["Brown the beef", "Simmer for 90 minutes", "Season"] },
  ]);
  const at = (r, i) => plan.steps.find((s) => s.recipeId === r && s.stepIndex === i);
  assert.equal(at("stew", 0).startAtMinute, 0);
  assert.equal(at("stew", 1).startAtMinute, 5);
  assert.equal(at("stew", 1).passive, true);
  assert.equal(at("salad", 0).startAtMinute, 5);
  assert.equal(at("salad", 1).startAtMinute, 10);
  assert.equal(at("stew", 2).startAtMinute, 95);
  assert.equal(plan.totalMinutes, 100);
  assert.equal(plan.activeMinutes, 20);
  for (let i = 1; i < plan.steps.length; i++) assert.ok(plan.steps[i].startAtMinute >= plan.steps[i - 1].startAtMinute);
});
check("planPrep: deterministic and in recipe order", () => {
  const input = [
    { recipeId: "a", steps: ["Marinate overnight", "Grill 10 minutes"] },
    { recipeId: "b", steps: ["Preheat the oven", "Bake 30 minutes"] },
    { recipeId: "c", steps: [] },
  ];
  assert.deepEqual(L.planPrep(input), L.planPrep(input));
  const plan = L.planPrep(input);
  assert.equal(plan.steps[0].recipeId, "a");
  assert.equal(plan.steps[0].startAtMinute, 0);
  assert.equal(plan.totalMinutes, 490);
});


// --- Review fixes ---------------------------------------------------------

// 1. Long input: every entry point cuts first, and nothing backtracks.
{
  const inputs = {
    digits: "1".repeat(20000), digitsSpaced: "1 ".repeat(10000), slashes: "1/".repeat(10000),
    commas: "1,".repeat(10000), spaces: " ".repeat(20000) + "x", letters: "a".repeat(20000),
    times: "2 x ".repeat(5000), punct: ".,".repeat(10000) + "a", brackets: "(".repeat(20000),
    hours: "1 hour ".repeat(3000), preheat: "firin " + "a ".repeat(10000) + "isit",
    dashes: "2-".repeat(10000), fractions: "1½ ".repeat(7000),
  };
  const fns = ["normalizeNumbers", "parseIngredientLine", "nameKey", "aisleFor", "stepMinutes", "classifyStep"];
  for (const [label, input] of Object.entries(inputs)) {
    for (const fn of fns) {
      check(`20k ${label} through ${fn} < 50 ms`, () => {
        const t = performance.now();
        L[fn](input);
        const ms = performance.now() - t;
        assert.ok(ms < 50, `${ms.toFixed(1)} ms`);
      });
    }
  }
  check("long lines are cut before parsing and storing", () => {
    assert.ok(L.parseIngredientLine("x".repeat(20000)).item.raw.length <= 300);
    assert.ok(L.ingredientLines(["y".repeat(20000)])[0].length <= 300);
    assert.ok(L.stepLines(["z".repeat(20000)])[0].length <= 1000);
    const t = performance.now();
    L.planPrep([{ recipeId: "r", steps: L.stepLines(Array(60).fill("Bake 1 hour ".repeat(2000))) }]);
    assert.ok(performance.now() - t < 200);
  });
}

// 2. One cleaner for create and update: coerce, never refuse.
check("cleanRecipeFields", () => {
  const c = L.cleanRecipeFields({
    title: "  " + "T".repeat(300) + " ", servings: 2.6, prep_time: -5, cook_time: 99999.4,
    tags: [" a ", "a", "", ...Array.from({ length: 30 }, (_, i) => `tag${i}` + "x".repeat(50))],
    description: "d".repeat(9000),
    ingredients: ["i".repeat(1000), { name: "obj" }, { big: "o".repeat(5000) }, null, ...Array(200).fill("salt")],
    steps: ["s".repeat(5000), ...Array(200).fill("stir")],
  });
  assert.equal(c.title.length, 200);
  assert.equal(c.servings, 3);
  assert.ok(Number.isInteger(c.servings));
  assert.equal(c.prep_time, 0);
  assert.equal(c.cook_time, 10080);
  assert.equal(c.tags.length, 20);
  assert.equal(c.tags[0], "a");
  assert.ok(c.tags.every((t) => t.length <= 40));
  assert.equal(c.description.length, 5000);
  assert.equal(c.ingredients.length, 100);
  assert.equal(c.ingredients[0].length, 300);
  assert.deepEqual(c.ingredients[1], { name: "obj" });
  assert.equal(c.steps.length, 100);
  assert.equal(c.steps[0].length, 2000);
  assert.deepEqual(L.cleanRecipeFields({ servings: 0 }), { servings: 1 });
  assert.deepEqual(L.cleanRecipeFields({ servings: 1e9 }), { servings: 100 });
  assert.deepEqual(L.cleanRecipeFields({ servings: NaN, title: "   " }), {});
  assert.deepEqual(L.cleanRecipeFields({}), {});
});

// 3. One shopping item per name.
check("groupShopRows joins amounts per name", () => {
  const g = L.groupShopRows([
    { name: "Onions", qty: 500, unit: "g" },
    { name: "onion", qty: 2, unit: "pc" },
    { name: "Milk", qty: 400, unit: "ml" },
    { name: "milk", qty: 0.5, unit: "l" },
    { name: "Salt" },
    { name: "salt", qty: 1, unit: "pinch" },
    { name: "Pepper" },
    { name: "  " },
  ]);
  assert.deepEqual(g.map((x) => [x.name, x.text]), [
    ["Onions", "500 g + 2 pc"], ["Milk", "900 ml"], ["Salt", "1 pinch"], ["Pepper", ""],
  ]);
  assert.deepEqual(g[0].rows, [0, 1]);
  assert.equal(g[1].amounts.length, 1);
  assert.equal(L.groupShopRows([{ name: "Flour", qty: 600, unit: "g" }, { name: "flour", qty: 500, unit: "g" }])[0].text, "1.1 kg");
});

// 4. English words are not cut by the Swedish and Turkish rules.
check("nameKey keeps English kitchen words whole", () => {
  assert.notEqual(L.nameKey("creamer"), L.nameKey("cream"));
  assert.equal(L.nameKey("butter"), "butter");
  assert.equal(L.nameKey("paneer"), "paneer");
  assert.equal(L.nameKey("Crackers"), L.nameKey("cracker"));
  assert.equal(L.nameKey("capers"), "caper");
  assert.equal(L.nameKey("sugar"), "sugar");
  assert.equal(L.nameKey("dinner"), "dinner");
  assert.equal(L.nameKey("tomater"), L.nameKey("tomat"));
  assert.equal(L.nameKey("gurkor"), L.nameKey("gurka"));
  assert.equal(L.nameKey("Soğanlar"), L.nameKey("soğan"));
});

// 5. A preheat runs beside the recipe; only oven steps wait for it.
check("planPrep: preheat holds only the oven step", () => {
  const plan = L.planPrep([
    { recipeId: "r", steps: ["Preheat the oven to 200°C", "Chop the vegetables", "Bake for 30 minutes"] },
  ]);
  const at = (i) => plan.steps.find((s) => s.stepIndex === i);
  assert.equal(at(0).startAtMinute, 0);
  assert.equal(at(1).startAtMinute, 0);
  assert.equal(at(2).startAtMinute, 10);
  assert.equal(plan.totalMinutes, 40);
  const long = L.planPrep([
    { recipeId: "r", steps: ["Preheat the oven", "Chop 20 minutes", "Roast 15 minutes"] },
  ]);
  assert.equal(long.steps.find((s) => s.stepIndex === 2).startAtMinute, 20);
  const noOven = L.planPrep([{ recipeId: "r", steps: ["Preheat the oven", "Serve"] }]);
  assert.equal(noOven.steps.find((s) => s.stepIndex === 1).startAtMinute, 0);
  assert.equal(noOven.totalMinutes, 10);
});

// 6. Rounded before the unit is picked.
check("displayAmount rounds, then picks the unit", () => {
  assert.deepEqual(L.displayAmount("mass", 998, "pc"), { qty: 1, unit: "kg" });
  assert.deepEqual(L.displayAmount("mass", 997.6, "pc"), { qty: 1, unit: "kg" });
  assert.deepEqual(L.displayAmount("volume", 996, "pc"), { qty: 1, unit: "l" });
  assert.deepEqual(L.displayAmount("volume", 14.9, "pc", true), { qty: 1, unit: "tbsp" });
  assert.deepEqual(L.displayAmount("volume", 59, "pc", true), { qty: 60, unit: "ml" });
  for (let g = 1; g < 3000; g += 0.7) {
    const d = L.displayAmount("mass", g, "pc");
    assert.ok(!(d.unit === "g" && d.qty >= 1000), `${g} -> ${d.qty} g`);
  }
});

// 7. Structured units go through the parser's table.
check("cleanStructured converts or drops units", () => {
  const out = L.cleanStructured([
    { qty: 2, unit: "dl", name: "milk", raw: "2 dl milk" },
    { qty: 8, unit: "oz", name: "cheese", raw: "8 oz cheese" },
    { qty: 1, unit: "su bardağı", name: "un", raw: "1 su bardağı un" },
    { qty: 2, unit: "tbsp", name: "oil", raw: "" },
    { qty: 3, unit: "handfuls", name: "spinach", raw: "3 handfuls spinach" },
    { qty: 4, name: "eggs", raw: "4 eggs" },
    { qty: -1, unit: "g", name: "x", raw: "x" },
    { name: "   ", raw: "nothing" },
  ]);
  assert.deepEqual(out.map((e) => [e.name, e.qty, e.unit]), [
    ["milk", 200, "ml"], ["cheese", 226.8, "g"], ["un", 200, "ml"], ["oil", 2, "tbsp"],
    ["spinach", undefined, undefined], ["eggs", 4, "pc"], ["x", undefined, undefined],
  ]);
  assert.equal(out[3].raw, "oil");
  assert.equal(L.unitFromText("Su Bardağı").factor, 200);
  assert.equal(L.unitFromText("bogus"), null);
});

// Number words: an amount only where it reads as one.
parses("five spice powder", { qty: undefined, unit: undefined, name: "five spice powder" });
parses("Five-spice powder", { qty: undefined, unit: undefined, name: "Five-spice powder" });
parses("two eggs", { qty: 2, unit: "pc", name: "eggs" });
parses("three onions, sliced", { qty: 3, unit: "pc", name: "onions" });
parses("one tablespoon honey", { qty: 1, unit: "tbsp", name: "honey" });
parses("a lemon", { qty: 1, unit: "pc", name: "lemon" });
parses("half a lemon", { qty: 0.5, unit: "pc", name: "lemon" });
parses("on top of the cake: sprinkles", { qty: undefined, unit: undefined, name: "on top of the cake: sprinkles" });
parses("on adet yumurta", { qty: 10, unit: "pc", name: "yumurta" });
parses("on yumurta", { qty: 10, unit: "pc", name: "yumurta" });
parses("On domates", { qty: 10, unit: "pc", name: "domates" });
parses("on dis sarimsak", { qty: 10, unit: "clove", name: "sarimsak" });
parses("on tane ceviz", { qty: 10, unit: "pc", name: "ceviz" });
parses("on zeytin", { qty: 10, unit: "pc", name: "zeytin" });
parses("on buyuk patates", { qty: 10, unit: "pc", name: "patates", note: "buyuk" });
parses("on kuru kayisi", { qty: 10, unit: "pc", name: "kuru kayisi" });
parses("on the side: pickles", { qty: undefined, unit: undefined, name: "on the side: pickles" });
parses("on toast", { qty: undefined, unit: undefined, name: "on toast" });
parses("bes yumurta", { qty: 5, unit: "pc", name: "yumurta" });
parses("dort domates", { qty: 4, unit: "pc", name: "domates" });
parses("uc limon", { qty: 3, unit: "pc", name: "limon" });
parses("alti dilim ekmek", { qty: 6, unit: "slice", name: "ekmek" });
parses("üç domates", { qty: 3, unit: "pc", name: "domates" });
parses("beş yumurta", { qty: 5, unit: "pc", name: "yumurta" });
parses("on köfte", { qty: 10, unit: "pc", name: "köfte" });
parses("iki yumurta", { qty: 2, unit: "pc", name: "yumurta" });
parses("dört domates", { qty: 4, unit: "pc", name: "domates" });
parses("iki of the best tomatoes", { qty: undefined, unit: undefined, name: "iki of the best tomatoes" });
parses("sex ägg", { qty: 6, unit: "pc", name: "ägg" });
parses("tre morötter", { qty: 3, unit: "pc", name: "morötter" });
parses("a few sprigs of thyme and some rosemary", { qty: undefined, unit: undefined, name: "a few sprigs of thyme and some rosemary" });

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
