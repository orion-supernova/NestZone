// Meal prep's shared reads: how many each planned dinner cooks for, and the
// week's ingredients summed, scaled, set against the pantry and the shopping
// list. Used by meals:prepList, meals:addPrepToShopping and prep:plan.

import { Doc, Id } from "../_generated/dataModel";
import { QueryCtx } from "../_generated/server";
import { outstandingItems } from "./pending";
import { awayInRange, awayOn } from "./away";
import {
  Family,
  Unit,
  aisleFor,
  canonicalUnit,
  displayAmount,
  ingredientLines,
  nameKey,
  parseIngredient,
  parseIngredientLine,
  toBase,
} from "./ingredients";

/** Ingredient lines one recipe contributes at most. */
const LINES_PER_RECIPE = 100;
/** Pantry rows read at most (pantry.ts caps a house at this). */
export const PANTRY_CAP = 500;
/** Presence rows one range read looks at (as presence:forRange). */
const PRESENCE_CAP = 1000;

export type ServingsSource = "override" | "presence" | "recipe";

/**
 * A recipe's ingredients as amounts: its stored `ingredients_structured`, or
 * its text lines through the parser. `ok` false: list it, do not sum it.
 */
export function recipeIngredients(recipe: Doc<"recipes">) {
  if (Array.isArray(recipe.ingredients_structured) && recipe.ingredients_structured.length) {
    return recipe.ingredients_structured.slice(0, LINES_PER_RECIPE).map((e) => ({
      item: {
        qty: e.qty,
        unit: e.qty !== undefined ? (canonicalUnit(e.unit) ?? "pc") : undefined,
        name: e.name,
        note: e.note,
        raw: e.raw,
      },
      ok: e.name.trim().length > 0,
    }));
  }
  return ingredientLines(recipe.ingredients, LINES_PER_RECIPE).map(parseIngredientLine);
}

/**
 * Plates per day from "Home for dinner?", for the days *every* current
 * member has answered: home + late + their guests. A member who is away that
 * day (away.ts) and said nothing counts as an answer of "out", as
 * `presence:forRange` reads it. A day with anybody still silent is not in
 * the map: a half-answered count would cook for too few.
 */
export async function eatingByDay(
  ctx: QueryCtx,
  home: Doc<"homes">,
  from: string,
  to: string,
): Promise<Map<string, number>> {
  const members = home.members ?? [];
  const current = new Set(members);
  const [rows, away] = await Promise.all([
    ctx.db
      .query("dinner_presence")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).gte("day", from).lte("day", to))
      .take(PRESENCE_CAP),
    awayInRange(ctx, home, from, to),
  ]);
  const plates = new Map<string, number>();
  const answered = new Map<string, Set<string>>();
  for (const r of rows) {
    if (!current.has(r.user_id)) continue;
    plates.set(r.day, (plates.get(r.day) ?? 0) + (r.status === "out" ? 0 : 1 + (r.guests ?? 0)));
    if (!answered.has(r.day)) answered.set(r.day, new Set());
    answered.get(r.day)!.add(r.user_id);
  }
  const out = new Map<string, number>();
  if (members.length === 0) return out;
  for (const [day, who] of answered) {
    if (members.every((m) => who.has(m) || awayOn(away, m, day))) out.set(day, plates.get(day) ?? 0);
  }
  return out;
}

/**
 * How many one planned dinner cooks for: the day's override, else the
 * presence count when every member has answered and it is above zero
 * (everybody out is not "cook for nobody"), else the recipe's servings.
 * `factor` scales the recipe; 1 when the recipe says no servings.
 */
export function servingsFor(
  plan: Doc<"meal_plans">,
  recipe: Doc<"recipes">,
  eating: Map<string, number>,
): { servings: number | null; source: ServingsSource; factor: number } {
  const base = recipe.servings && recipe.servings > 0 ? recipe.servings : null;
  let servings: number | null;
  let source: ServingsSource;
  if (plan.servings && plan.servings > 0) {
    servings = plan.servings;
    source = "override";
  } else if ((eating.get(plan.date) ?? 0) > 0) {
    servings = eating.get(plan.date)!;
    source = "presence";
  } else {
    servings = base;
    source = "recipe";
  }
  const factor = base && servings ? servings / base : 1;
  return { servings, source, factor };
}

/** The planned cook days in a range, with their recipes (this house's only). */
export async function plannedRecipes(
  ctx: QueryCtx,
  homeId: Id<"homes">,
  from: string,
  to: string,
  cap: number,
) {
  const plans = (
    await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) => q.eq("home_id", homeId).gte("date", from).lte("date", to))
      .take(cap)
  ).filter((p) => p.kind === "cook" && p.recipe_id);
  const ids = [...new Set(plans.map((p) => p.recipe_id!))];
  const recipes = new Map<Id<"recipes">, Doc<"recipes">>();
  for (const r of await Promise.all(ids.map((id) => ctx.db.get(id)))) {
    if (r && r.home_id === homeId) recipes.set(r._id, r);
  }
  return {
    plans: plans
      .filter((p) => recipes.has(p.recipe_id!))
      .map((p) => ({ plan: p, recipe: recipes.get(p.recipe_id!)! })),
    recipes,
  };
}

/**
 * The keys of everything on the list and not yet bought: each item's name as
 * a key, and the name the parser reads out of it, so "400g spagetti" (a line
 * `meals:shopRange` added as it stood) still covers "spagetti".
 */
export async function outstandingKeys(
  ctx: QueryCtx,
  homeId: Id<"homes">,
): Promise<Set<string>> {
  const items = await outstandingItems(ctx, homeId);
  const keys = new Set<string>();
  for (const it of items) {
    const name = it.name ?? "";
    const whole = nameKey(name);
    if (whole) keys.add(whole);
    const parsed = nameKey(parseIngredient(name).name);
    if (parsed) keys.add(parsed);
  }
  return keys;
}

export type PrepRow = {
  name: string;
  key: string;
  family: Family | null;
  /** Everything the plan needs, in a display unit; null when no amount was given. */
  qty: number | null;
  unit: Unit | null;
  /** What is left to buy after the pantry; null when no amount was given. */
  missing: { qty: number; unit: Unit } | null;
  /** The pantry covers it all (or has some, and the recipes said no amount). */
  inPantry: boolean;
  pantry: { qty: number | null; unit: string | null } | null;
  onList: boolean;
  aisle: string | null;
  fromRecipes: {
    recipeId: Id<"recipes">;
    title: string;
    date: string;
    qty: number | null;
    unit: Unit | null;
  }[];
};

export type PrepList = {
  rows: PrepRow[];
  unparsed: { raw: string; recipeId: Id<"recipes">; title: string; date: string }[];
  days: {
    date: string;
    recipeId: Id<"recipes">;
    title: string;
    servings: number | null;
    source: ServingsSource;
  }[];
};

const AISLE_ORDER = ["produce", "meat", "fish", "dairy", "bakery", "pantry", "spices", "frozen"];

/** The week's ingredients, summed (see meals:prepList). `to` is already clamped. */
export async function computePrepList(
  ctx: QueryCtx,
  home: Doc<"homes">,
  from: string,
  to: string,
  planCap: number,
): Promise<PrepList> {
  const [{ plans }, eating, onList, pantryRows] = await Promise.all([
    plannedRecipes(ctx, home._id, from, to, planCap),
    eatingByDay(ctx, home, from, to),
    outstandingKeys(ctx, home._id),
    ctx.db
      .query("pantry_items")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(PANTRY_CAP),
  ]);
  const pantry = new Map(pantryRows.map((p) => [p.name_key, p]));

  type Group = {
    name: string;
    key: string;
    family: Family | null;
    unit: Unit;
    amount: number;
    spoons: boolean;
    fromRecipes: PrepRow["fromRecipes"];
  };
  const groups = new Map<string, Group>();
  const unparsed: PrepList["unparsed"] = [];
  const days: PrepList["days"] = [];

  for (const { plan, recipe } of plans) {
    const title = recipe.title ?? "";
    const s = servingsFor(plan, recipe, eating);
    days.push({ date: plan.date, recipeId: recipe._id, title, servings: s.servings, source: s.source });
    for (const { item, ok } of recipeIngredients(recipe)) {
      const key = nameKey(item.name);
      if (!ok || !key) {
        unparsed.push({ raw: item.raw, recipeId: recipe._id, title, date: plan.date });
        continue;
      }
      let groupKey: string;
      let family: Family | null = null;
      let unit: Unit = "pc";
      let amount = 0;
      if (item.qty !== undefined) {
        const b = toBase(item.qty * s.factor, item.unit);
        family = b.family;
        unit = b.unit;
        amount = b.amount;
        groupKey = `${key}|${family}|${family === "count" ? unit : ""}`;
      } else {
        groupKey = `${key}|none`;
      }
      let g = groups.get(groupKey);
      if (!g) {
        g = { name: item.name.trim(), key, family, unit, amount: 0, spoons: true, fromRecipes: [] };
        groups.set(groupKey, g);
      }
      g.amount += amount;
      if (item.unit !== "tsp" && item.unit !== "tbsp") g.spoons = false;
      // Each recipe's share in a display unit too (2 tbsp, not 30 ml).
      const share =
        item.qty !== undefined && family
          ? displayAmount(family, amount, unit, item.unit === "tsp" || item.unit === "tbsp")
          : null;
      g.fromRecipes.push({
        recipeId: recipe._id,
        title,
        date: plan.date,
        qty: share?.qty ?? null,
        unit: share?.unit ?? null,
      });
    }
  }

  const rows: PrepRow[] = [...groups.values()].map((g) => {
    const shown = g.family ? displayAmount(g.family, g.amount, g.unit, g.spoons) : null;
    const p = pantry.get(g.key);
    let missingBase = g.family ? g.amount : 0;
    let inPantry = false;
    if (p) {
      const pUnit = canonicalUnit(p.unit);
      if (p.qty === undefined || !g.family) {
        // "We have some": enough, as far as anybody said.
        missingBase = 0;
        inPantry = true;
      } else {
        const have = toBase(p.qty, pUnit);
        if (have.family === g.family && (g.family !== "count" || have.unit === g.unit)) {
          missingBase = Math.max(0, g.amount - have.amount);
          inPantry = missingBase <= 1e-9;
        }
      }
    }
    const missing =
      g.family && missingBase > 1e-9 ? displayAmount(g.family, missingBase, g.unit, g.spoons) : null;
    return {
      name: g.name,
      key: g.key,
      family: g.family,
      qty: shown?.qty ?? null,
      unit: shown?.unit ?? null,
      missing: g.family ? (missing ?? { qty: 0, unit: shown!.unit }) : null,
      inPantry,
      pantry: p ? { qty: p.qty ?? null, unit: p.unit ?? null } : null,
      onList: onList.has(g.key),
      aisle: aisleFor(g.name) ?? null,
      fromRecipes: g.fromRecipes,
    };
  });
  const rank = (a: string | null) => (a ? AISLE_ORDER.indexOf(a) : AISLE_ORDER.length);
  rows.sort((a, b) => rank(a.aisle) - rank(b.aisle) || a.key.localeCompare(b.key) || (a.family ?? "").localeCompare(b.family ?? ""));
  days.sort((a, b) => a.date.localeCompare(b.date));
  return { rows, unparsed, days };
}
