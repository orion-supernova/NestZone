// What a recipe write may store, coerced: recipes:create and recipes:update
// both go through here. Never refuses: every build already on a phone sends
// these fields, so an out-of-range value is brought into range rather than
// rejected. Whole numbers only for the counts, because the app decodes them as
// Swift `Int` and a fraction there fails the whole recipe list. Pure, so
// scripts/test-ingredients.mjs can run it.

import { MAX_LINE, unitFromText, type Unit } from "./ingredients";

export const RECIPE_LIMITS = {
  title: 200,
  description: 5000,
  ingredients: 100,
  ingredientLength: MAX_LINE,
  steps: 100,
  stepLength: 2000,
  tags: 20,
  tagLength: 40,
  servings: [1, 100] as const,
  minutes: [0, 10080] as const,
  /** A non-string entry (an old object-shaped line) kept only below this, as JSON. */
  objectEntry: 1000,
  structured: 100,
};

export type RecipeFields = {
  title?: string;
  description?: string;
  ingredients?: unknown;
  steps?: unknown;
  prep_time?: number;
  cook_time?: number;
  servings?: number;
  tags?: string[];
};

function wholeIn(n: number | undefined, [lo, hi]: readonly [number, number]): number | undefined {
  if (typeof n !== "number" || !Number.isFinite(n)) return undefined;
  return Math.min(hi, Math.max(lo, Math.round(n)));
}

function lines(value: unknown, count: number, length: number): unknown {
  if (typeof value === "string") return value.slice(0, count * length);
  if (!Array.isArray(value)) return undefined;
  const out: unknown[] = [];
  for (const entry of value) {
    if (out.length >= count) break;
    if (typeof entry === "string") out.push(entry.slice(0, length));
    else if (entry !== null && entry !== undefined) {
      let size = Infinity;
      try {
        size = JSON.stringify(entry).length;
      } catch {
        // unserialisable: dropped
      }
      if (size <= RECIPE_LIMITS.objectEntry) out.push(entry);
    }
  }
  return out;
}

/**
 * The fields as they may be stored. A key absent from the input stays absent
 * (an update leaves it alone); a value that cannot be made sensible is
 * absent too. A title is trimmed and cut, and an empty one is absent: an
 * update keeps the old title rather than refusing.
 */
export function cleanRecipeFields(input: RecipeFields): RecipeFields {
  const L = RECIPE_LIMITS;
  const out: RecipeFields = {};
  if (input.title !== undefined) {
    const title = input.title.trim().slice(0, L.title);
    if (title) out.title = title;
  }
  if (input.description !== undefined) out.description = input.description.slice(0, L.description);
  if (input.ingredients !== undefined) {
    const v = lines(input.ingredients, L.ingredients, L.ingredientLength);
    if (v !== undefined) out.ingredients = v;
  }
  if (input.steps !== undefined) {
    const v = lines(input.steps, L.steps, L.stepLength);
    if (v !== undefined) out.steps = v;
  }
  if (input.servings !== undefined) {
    const v = wholeIn(input.servings, L.servings);
    if (v !== undefined) out.servings = v;
  }
  for (const key of ["prep_time", "cook_time"] as const) {
    if (input[key] !== undefined) {
      const v = wholeIn(input[key], L.minutes);
      if (v !== undefined) out[key] = v;
    }
  }
  if (input.tags !== undefined) {
    const seen = new Set<string>();
    out.tags = [];
    for (const t of input.tags) {
      const tag = t.trim().slice(0, L.tagLength);
      if (!tag || seen.has(tag)) continue;
      seen.add(tag);
      out.tags.push(tag);
      if (out.tags.length >= L.tags) break;
    }
  }
  return out;
}

export type StoredStructured = { qty?: number; unit?: string; name: string; note?: string; raw: string };

/**
 * `structuredIngredients` as stored: named entries only, at most 100, sane
 * lengths. A unit the parser knows but that is not canonical ("dl", "oz",
 * "su bardağı") is converted, quantity and all; a unit it does not know
 * drops the quantity too, since a number with no meaning would be summed as
 * pieces. A quantity with no unit is pieces.
 */
export function cleanStructured(entries: StoredStructured[]): StoredStructured[] {
  const out: StoredStructured[] = [];
  for (const e of entries.slice(0, RECIPE_LIMITS.structured)) {
    const name = e.name.trim().slice(0, 200);
    if (!name) continue;
    const row: StoredStructured = { name, raw: (e.raw ?? "").trim().slice(0, MAX_LINE) || name };
    if (typeof e.qty === "number" && Number.isFinite(e.qty) && e.qty > 0 && e.qty < 1e6) {
      let unit: Unit | undefined = "pc";
      let factor = 1;
      if (e.unit !== undefined && e.unit.trim() !== "") {
        const known = unitFromText(e.unit);
        unit = known?.unit;
        factor = known?.factor ?? 1;
      }
      if (unit) {
        row.qty = Math.round(e.qty * factor * 1000) / 1000;
        row.unit = unit;
      }
    }
    const note = e.note?.trim().slice(0, 200);
    if (note) row.note = note;
    out.push(row);
  }
  return out;
}
