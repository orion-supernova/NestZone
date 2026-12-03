// The pantry (2.1.0, meal prep): what the house already has in, so the
// week's prep list (meals:prepList) does not send anybody out for flour that
// is in the cupboard.
//
// One row per name, keyed by `nameKey` (lib/ingredients.ts): "Tomatoes" and
// "tomato" are one row, and setting either updates it. A row without an
// amount means "we have some" and covers any amount a recipe asks for.
//
// Free to read. Writing is Dinner Plus (`mealPlanning`); taking things out
// (`remove`, `clear`) never refuses, because Plus gates features, never the
// house's data. Quiet: no push, no feed row. Deleted with the house
// (HOME_TABLES, lib/relations.ts).
//
// Later, not now: "add what I bought to the pantry". Ticking a shopping item
// (shopping:setPurchased) changes nothing here today. When it is wanted it
// is an opt-in, per house, that upserts the item's name and its
// `amount_qty`/`amount_unit` here when it is ticked off; never automatic,
// because a pantry that fills itself with things already eaten is worse than
// an empty one.

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { canonicalUnit, nameKey } from "./lib/ingredients";
import { PANTRY_CAP } from "./lib/mealPrep";

const CLEAR_BATCH = 500;

/** The house's pantry, by name. Live. Never refuses for a free house. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("pantry_items")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(PANTRY_CAP);
    return rows.map((r) => ({
      _id: r._id,
      name: r.name,
      name_key: r.name_key,
      qty: r.qty ?? null,
      unit: r.unit ?? null,
      updated: r.updated,
      updated_by: r.updated_by,
    }));
  },
});

/**
 * Puts a thing in the pantry, or changes how much there is: an upsert by
 * name (`nameKey`). `qty` absent means "we have some" (and clears an amount
 * stored before); `unit` is a lib/ingredients.ts unit, anything else is
 * pieces. At most 500 things per house. Dinner Plus. Returns the row's id.
 */
export const set = mutation({
  args: {
    homeId: v.id("homes"),
    name: v.string(),
    qty: v.optional(v.number()),
    unit: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "mealPlanning");
    const name = args.name.trim().slice(0, 120);
    const key = nameKey(name);
    if (!key) throw new ConvexError({ code: "INVALID", message: "A pantry item needs a name" });
    const qty =
      typeof args.qty === "number" && Number.isFinite(args.qty) && args.qty > 0 && args.qty < 1e6
        ? Math.round(args.qty * 1000) / 1000
        : undefined;
    const unit = qty !== undefined ? (canonicalUnit(args.unit) ?? "pc") : undefined;

    const existing = await ctx.db
      .query("pantry_items")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).eq("name_key", key))
      .first();
    const fields = { name, qty, unit, updated: Date.now(), updated_by: user._id };
    if (existing) {
      await ctx.db.patch(existing._id, fields);
      return existing._id;
    }
    const count = (
      await ctx.db
        .query("pantry_items")
        .withIndex("by_home", (q) => q.eq("home_id", home._id))
        .take(PANTRY_CAP)
    ).length;
    if (count >= PANTRY_CAP) {
      throw new ConvexError({ code: "LIMIT", message: `At most ${PANTRY_CAP} pantry items` });
    }
    return await ctx.db.insert("pantry_items", { home_id: home._id, name_key: key, ...fields });
  },
});

/** Takes one thing out. Never refuses; gone already is fine. */
export const remove = mutation({
  args: { id: v.id("pantry_items") },
  handler: async (ctx, { id }) => {
    const row = await ctx.db.get(id);
    if (!row) return { ok: true };
    await requireDocHome(ctx, row, "Pantry item");
    await ctx.db.delete(id);
    return { ok: true };
  },
});

/** Empties the pantry (the house's whole cap in one write). Never refuses. */
export const clear = mutation({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("pantry_items")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(CLEAR_BATCH);
    await Promise.all(rows.map((r) => ctx.db.delete(r._id)));
    return { removed: rows.length };
  },
});
