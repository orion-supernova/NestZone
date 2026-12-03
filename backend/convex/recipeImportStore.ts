// The database half of importing a recipe from a link (recipeImport.ts is the
// Node half, which can only run actions). Who may import, and how often.

import { ConvexError, v } from "convex/values";
import { internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import { requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";

/** Imports one person may start per UTC day. */
export const IMPORTS_PER_DAY = 30;
const SWEEP_BATCH = 400;

function utcDay(at: number): string {
  return new Date(at).toISOString().slice(0, 10);
}

/**
 * Lets one import start, before anything is fetched: the caller is signed
 * in, in the house, the house has Plus (`recipeImport`), and they have
 * started fewer than 30 today (UTC). Counts the attempt, so a link that then
 * fails still counts: the fetch is the cost being limited, whatever it found.
 * Throws `PRO_REQUIRED` or `RATE_LIMITED`.
 */
export const begin = internalMutation({
  args: { homeId: v.id("homes") },
  returns: v.null(),
  handler: async (ctx, { homeId }) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    await requirePro(ctx, home, "recipeImport");

    const day = utcDay(Date.now());
    const row = await ctx.db
      .query("recipe_import_counts")
      .withIndex("by_user_day", (q) => q.eq("user_id", user._id).eq("day", day))
      .first();
    if (row && row.count >= IMPORTS_PER_DAY) {
      throw new ConvexError({ code: "RATE_LIMITED", limit: IMPORTS_PER_DAY });
    }
    if (row) await ctx.db.patch(row._id, { count: row.count + 1 });
    else await ctx.db.insert("recipe_import_counts", { user_id: user._id, day, count: 1 });
    return null;
  },
});

/** Daily (crons.ts): counters for days before today. Chains while there is more. */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const today = utcDay(Date.now());
    const old = await ctx.db
      .query("recipe_import_counts")
      .withIndex("by_day", (q) => q.lt("day", today))
      .take(SWEEP_BATCH);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    if (old.length === SWEEP_BATCH) {
      await ctx.scheduler.runAfter(0, internal.recipeImportStore.sweep, {});
    }
    return { deleted: old.length };
  },
});
