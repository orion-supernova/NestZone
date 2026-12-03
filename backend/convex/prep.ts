// Prep sessions (2.1.0, meal prep): cooking several recipes in one go, with
// their steps merged into one order for one cook (lib/prepPlan.ts, where
// every heuristic is written down).
//
// `plan` is a read and never refuses. Saving a session is Dinner Plus
// (`mealPlanning`); reading and removing one never refuse. Quiet: no push,
// no feed row. Deleted with the house (HOME_TABLES, lib/relations.ts). A
// session whose recipes were deleted since keeps its saved steps; `get`
// says which recipes are gone.

import { ConvexError, v } from "convex/values";
import { mutation, query, QueryCtx } from "./_generated/server";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { planPrep, stepLines } from "./lib/prepPlan";
import { eatingByDay, plannedRecipes, servingsFor } from "./lib/mealPrep";
import { addDays, realDay } from "./lib/away";

/** Recipes one session cooks at most. */
const MAX_RECIPES = 8;
/** Days of the meal plan the portion labels look at. */
const LABEL_DAYS = 14;
const LIST_CAP = 50;
/** Characters of a step's text a saved session keeps. */
const STORED_STEP = 500;

function invalid(message: string) {
  return new ConvexError({ code: "INVALID", message });
}

/** The recipes, in the order given, once each, all of one house the caller is in. */
async function loadRecipes(ctx: QueryCtx, ids: Id<"recipes">[]) {
  const unique = [...new Set(ids)];
  if (unique.length === 0) throw invalid("Pick at least one recipe");
  if (unique.length > MAX_RECIPES) throw invalid(`At most ${MAX_RECIPES} recipes at once`);
  const recipes = await Promise.all(unique.map((id) => ctx.db.get(id)));
  const found = recipes.filter((r): r is Doc<"recipes"> => r !== null);
  if (found.length !== unique.length) throw new Error("Recipe not found");
  const home = await requireDocHome(ctx, found[0], "Recipe");
  if (found.some((r) => r.home_id !== home._id)) throw new Error("Recipe not found");
  return { home, recipes: found };
}

function merged(recipes: Doc<"recipes">[]) {
  return planPrep(recipes.map((r) => ({ recipeId: r._id, steps: stepLines(r.steps) })));
}

/**
 * The recipes' steps merged into one plan for one cook (lib/prepPlan.ts):
 * `steps: [{ recipeId, stepIndex, text, minutes, durationMinutes, estimated,
 * passive, startAtMinute }]` in the order to do them, `totalMinutes` (until
 * the last thing is done), `activeMinutes` (hands busy). `minutes` is what
 * the step says, null when it says nothing; `durationMinutes` what the plan
 * used (5 for an active step with no time, 10 for a preheat).
 *
 * `recipes: [{ recipeId, title, servings, portions: [{ date, servings,
 * source }] }]`: for the labels on the boxes, each recipe's planned days in
 * `from`–`to` (`YYYY-MM-DD`, at most 14 days; absent: from yesterday, UTC,
 * for 14 days) and how many each cooks for, by the same rule as
 * `meals:prepList`. 1–8 recipes, all of one house. Never refuses for a free
 * house.
 */
export const plan = query({
  args: {
    recipeIds: v.array(v.id("recipes")),
    from: v.optional(v.string()),
    to: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const { home, recipes } = await loadRecipes(ctx, args.recipeIds);
    const from =
      args.from && realDay(args.from)
        ? args.from
        : new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const cap = addDays(from, LABEL_DAYS - 1);
    const to = args.to && realDay(args.to) && args.to >= from && args.to < cap ? args.to : cap;

    const [{ plans }, eating] = await Promise.all([
      plannedRecipes(ctx, home._id, from, to, LABEL_DAYS * 2),
      eatingByDay(ctx, home, from, to),
    ]);
    const result = merged(recipes);
    return {
      ...result,
      recipes: recipes.map((r) => ({
        recipeId: r._id,
        title: r.title ?? "",
        servings: r.servings ?? null,
        portions: plans
          .filter((p) => p.recipe._id === r._id)
          .map((p) => {
            const s = servingsFor(p.plan, p.recipe, eating);
            return { date: p.plan.date, servings: s.servings, source: s.source };
          }),
      })),
    };
  },
});

/**
 * Saves a session: a title (up to 80 characters), 1–8 recipes of this house,
 * and optionally the day it is planned for. The merged plan is computed and
 * stored with it (`steps`, `total_minutes`), so it reads the same later even
 * if a recipe changes. Dinner Plus. Returns the id.
 */
export const create = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    recipeIds: v.array(v.id("recipes")),
    plannedFor: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "mealPlanning");
    const title = args.title.trim().slice(0, 80);
    if (!title) throw invalid("A prep session needs a title");
    if (args.plannedFor !== undefined && !realDay(args.plannedFor)) throw invalid("A day is YYYY-MM-DD");
    const { home: recipesHome, recipes } = await loadRecipes(ctx, args.recipeIds);
    if (recipesHome._id !== home._id) throw new Error("Recipe not found");
    const result = merged(recipes);
    return await ctx.db.insert("prep_sessions", {
      home_id: home._id,
      title,
      recipe_ids: recipes.map((r) => r._id),
      planned_for: args.plannedFor,
      created_by: user._id,
      created: Date.now(),
      steps: result.steps.map((s) => ({
        recipe_id: s.recipeId,
        step_index: s.stepIndex,
        // Cut so a session of 8 recipes stays far below a document's 1 MiB.
        text: s.text.slice(0, STORED_STEP),
        minutes: s.minutes ?? undefined,
        duration_minutes: s.durationMinutes,
        passive: s.passive,
        start_at_minute: s.startAtMinute,
      })),
      total_minutes: result.totalMinutes,
    });
  },
});

async function readable(ctx: QueryCtx, session: Doc<"prep_sessions">) {
  const recipes = await Promise.all(session.recipe_ids.map((id) => ctx.db.get(id)));
  return {
    ...session,
    recipes: session.recipe_ids.map((id, i) => ({
      recipeId: id,
      title: recipes[i]?.title ?? null,
      gone: recipes[i] === null,
    })),
  };
}

/** One session, with its recipes' titles (`gone` for a recipe deleted since). */
export const get = query({
  args: { id: v.id("prep_sessions") },
  handler: async (ctx, { id }) => {
    const session = await ctx.db.get(id);
    if (!session) return null;
    await requireDocHome(ctx, session, "Prep session");
    return await readable(ctx, session);
  },
});

/** The house's sessions, newest first, at most 50. Live. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("prep_sessions")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .order("desc")
      .take(LIST_CAP);
    return await Promise.all(rows.map((r) => readable(ctx, r)));
  },
});

/** Deletes a session. Never refuses; gone already is fine. */
export const remove = mutation({
  args: { id: v.id("prep_sessions") },
  handler: async (ctx, { id }) => {
    const session = await ctx.db.get(id);
    if (!session) return { ok: true };
    await requireDocHome(ctx, session, "Prep session");
    await ctx.db.delete(id);
    return { ok: true };
  },
});
