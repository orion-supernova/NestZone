import { query, mutation, QueryCtx } from "./_generated/server";
import { v } from "convex/values";
import { WithoutSystemFields } from "convex/server";
import { Doc } from "./_generated/dataModel";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { requireRef, requireSameHome } from "./lib/relations";
import { outstandingNames } from "./lib/pending";
import { requirePro } from "./lib/pro";
import { internal } from "./_generated/api";
import { noteGrowth } from "./lib/companion";

// What is for dinner, by calendar day.
//
// Three shapes, one row: cook a recipe, order in, or go out. A cook plan is a
// pointer, and the recipe is read through on the way out so the Home tab can
// show and open it without subscribing to the whole recipe collection. A cook
// plan whose recipe has since been deleted is dropped rather than returned
// half-empty — there would be nothing to show or open.

const mealKind = v.union(v.literal("cook"), v.literal("order"), v.literal("out"));

/**
 * A meal plan as the screens draw it: the event and the recipe read through.
 * Null for a cook plan whose recipe has since been deleted.
 */
async function resolvePlan(ctx: QueryCtx, plan: Doc<"meal_plans">) {
  // The event this meal belongs to, read through for the same reason the
  // recipe is: the Home tab shows tonight without subscribing to the
  // calendar, and can open the event that owns the shopping and the
  // budget straight from the card. An event deleted since simply drops
  // off rather than leaving a dangling id.
  const event = plan.event_id ? await ctx.db.get(plan.event_id) : null;
  const withEvent = {
    ...plan,
    event: event
      ? { _id: event._id, title: event.title ?? "", kind: event.kind ?? "general" }
      : null,
  };
  if (plan.kind !== "cook") return { ...withEvent, recipe: null };
  // A cook plan with a name and no recipe stands on its own.
  if (!plan.recipe_id) return { ...withEvent, recipe: null };
  const recipe = await ctx.db.get(plan.recipe_id);
  return recipe ? { ...withEvent, recipe } : null;
}

async function resolvePlans(ctx: QueryCtx, plans: Doc<"meal_plans">[]) {
  const resolved = await Promise.all(plans.map((plan) => resolvePlan(ctx, plan)));
  return resolved
    .filter((p): p is NonNullable<typeof p> => p !== null)
    .sort((a, b) => a.date.localeCompare(b.date));
}

export const forHome = query({
  args: { homeId: v.id("homes"), from: v.string() },
  handler: async (ctx, { homeId, from }) => {
    await requireHomeMember(ctx, homeId);
    const plans = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) => q.eq("home_id", homeId).gte("date", from))
      .collect();
    return await resolvePlans(ctx, plans);
  },
});

const DAY_MS = 24 * 60 * 60 * 1000;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
/** The widest range `range` and `shopRange` take, in days. */
const MAX_RANGE_DAYS = 14;

/** `YYYY-MM-DD` of a UTC instant. */
function utcDay(at: number): string {
  return new Date(at).toISOString().slice(0, 10);
}

/** `to`, pulled in to at most `MAX_RANGE_DAYS` days from `from` inclusive. */
function clampedEnd(from: string, to: string): string {
  const start = Date.parse(`${from}T00:00:00Z`);
  const last = utcDay(start + (MAX_RANGE_DAYS - 1) * DAY_MS);
  return to < last ? to : last;
}

function validRange(from: string, to: string): boolean {
  return DATE.test(from) && DATE.test(to) && Number.isFinite(Date.parse(`${from}T00:00:00Z`)) && from <= to;
}

/**
 * Dinner from `from` to `to` (`YYYY-MM-DD`, inclusive, at most 14 days; a
 * longer range is cut), the same rows `forHome` gives: the week plan. Live.
 * Never refuses for a free house.
 */
export const range = query({
  args: { homeId: v.id("homes"), from: v.string(), to: v.string() },
  handler: async (ctx, { homeId, from, to }) => {
    await requireHomeMember(ctx, homeId);
    if (!validRange(from, to)) return [];
    const last = clampedEnd(from, to);
    const plans = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) =>
        q.eq("home_id", homeId).gte("date", from).lte("date", last),
      )
      .take(MAX_RANGE_DAYS * 2);
    return await resolvePlans(ctx, plans);
  },
});

/**
 * Whether planning dinner on `date` reaches past what is free: today and
 * tomorrow are, anything later is the week plan (`mealPlanning`).
 *
 * `date` is the house's own day as the phone sends it, and the server only
 * knows UTC. The phone's "today" is within a day of the server's UTC day
 * either way (UTC−12 to UTC+14), so the free days end at most two days after
 * the UTC day. The check is tolerant on purpose: a house far west of UTC gets
 * one extra free day, and nobody anywhere is refused tomorrow.
 */
function beyondTomorrow(date: string, now: number): boolean {
  return date > utcDay(now + 2 * DAY_MS);
}

export const set = mutation({
  args: {
    homeId: v.id("homes"),
    date: v.string(),
    kind: mealKind,
    recipeId: v.optional(v.id("recipes")),
    title: v.optional(v.string()),
    cuisine: v.optional(v.string()),
    place: v.optional(v.string()),
    /** The calendar event this meal belongs to, if it is part of one. */
    eventId: v.optional(v.id("events")),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    // Today and tomorrow are free; the rest of the week is the week plan.
    if (beyondTomorrow(args.date, Date.now())) await requirePro(ctx, home, "mealPlanning");

    // A meal may only point at an event this household can see — otherwise the
    // Home tab would read a title out of another home.
    if (args.eventId) {
      const event = await requireRef(ctx, args.eventId, "Event");
      requireSameHome(event, args.homeId, "Event");
    }

    if (args.kind === "cook") {
      // Either a recipe or a name — "leftovers" is a perfectly good answer to
      // what is for dinner, and does not deserve a recipe row.
      if (!args.recipeId && !args.title?.trim()) {
        throw new Error("Cooking needs a recipe or a name");
      }
      if (args.recipeId) {
        const recipe = await ctx.db.get(args.recipeId);
        if (!recipe) throw new Error("Recipe not found");
        // A plan may only point at a recipe this home can actually see.
        await requireDocHome(ctx, recipe, "Recipe");
      }
    } else if (!args.cuisine && !args.place) {
      throw new Error("Ordering in or going out needs a cuisine or a place");
    }

    const fields = {
      kind: args.kind,
      // Cleared rather than left behind: switching from cooking to a takeaway
      // must not leave last night's recipe hanging off the row.
      recipe_id: args.kind === "cook" ? args.recipeId : undefined,
      // A typed name belongs to a recipe-less cook plan only; picking a recipe
      // later must not leave the old text behind it.
      title: args.kind === "cook" && !args.recipeId ? args.title?.trim() : undefined,
      cuisine: args.kind === "cook" ? undefined : args.cuisine,
      place: args.kind === "cook" ? undefined : args.place,
      // Absent means "leave the link alone", so re-deciding the same evening's
      // dinner does not silently detach it from the party it belongs to.
      ...(args.eventId ? { event_id: args.eventId } : {}),
      planned_by: user._id,
    };

    // What the notification says the household is eating. A cook plan names
    // the recipe it points at; the other two name where the food is coming
    // from.
    const recipeTitle = args.recipeId
      ? (await ctx.db.get(args.recipeId))?.title
      : undefined;
    const what =
      args.kind === "cook"
        ? (recipeTitle ?? args.title?.trim() ?? "dinner")
        : (args.place ?? args.cuisine ?? "dinner");

    // One dinner per day: deciding again replaces rather than stacks up.
    const existing = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) =>
        q.eq("home_id", args.homeId).eq("date", args.date),
      )
      .unique();

    // Tell the rest of the household. Scheduled rather than awaited: a
    // mutation must not block on APNs, and a failed push must never roll back
    // the plan. Collapsed on the day, because re-deciding tonight's dinner
    // should replace the earlier answer rather than stack a second one beside
    // it.
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: args.homeId,
      actor: user._id,
      title: user.name ? `${user.name} planned dinner` : "Dinner is planned",
      body:
        args.kind === "cook"
          ? `Cooking ${what}`
          : args.kind === "order"
            ? `Ordering ${what}`
            : `Going out: ${what}`,
      category: "meals",
      topic: "meals",
      collapseId: `meal-${args.homeId}-${args.date}`,
    });

    const now = Date.now();
    // Dinner decided grows Nestie, on the evening itself (convex/companion.ts).
    await noteGrowth(ctx, args.homeId, { kind: "meal", date: args.date });
    if (existing) {
      await ctx.db.patch(existing._id, { ...fields, updated: now });
      return existing._id;
    }
    return await ctx.db.insert("meal_plans", {
      home_id: args.homeId,
      date: args.date,
      ...fields,
      created: now,
      updated: now,
    });
  },
});

export const clear = mutation({
  args: { homeId: v.id("homes"), date: v.string() },
  handler: async (ctx, { homeId, date }) => {
    await requireHomeMember(ctx, homeId);
    const existing = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) => q.eq("home_id", homeId).eq("date", date))
      .unique();
    if (existing) {
      await ctx.db.delete(existing._id);
      // Dinner called off: Nestie stops counting it (convex/companion.ts).
      await noteGrowth(ctx, homeId, { kind: "meal", date });
    }
    return { ok: true };
  },
});

/** Lines one `shopRange` adds at most. A fortnight of dinners, not a shop's stock. */
const SHOP_RANGE_LIMIT = 200;

/**
 * Everything the recipes planned from `from` to `to` need, onto the shopping
 * list in one write: the week's shop. Plus (`mealPlanning`). At most 14 days.
 *
 * Names already on the list and not yet bought are skipped, and so is a name
 * two recipes share, the same rule as `events:stockUp` and
 * `shopping:createFromRecipe`; so a second tap adds only what is new since the
 * first. Each line keeps its recipe (`recipe_id`, `recipe_title`), as a
 * recipe's own "add to the list" does. Up to 200 lines; the rest count as
 * `skipped`. Returns `{ added, skipped, recipes }` (recipes read). One push
 * for the batch.
 */
export const shopRange = mutation({
  args: { homeId: v.id("homes"), from: v.string(), to: v.string() },
  handler: async (ctx, { homeId, from, to }) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    await requirePro(ctx, home, "mealPlanning");
    if (!validRange(from, to)) return { added: 0, skipped: 0, recipes: 0 };
    const last = clampedEnd(from, to);

    const plans = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) =>
        q.eq("home_id", homeId).gte("date", from).lte("date", last),
      )
      .take(MAX_RANGE_DAYS * 2);
    const recipeIds = [
      ...new Set(
        plans.filter((p) => p.kind === "cook" && p.recipe_id).map((p) => p.recipe_id!),
      ),
    ];
    const recipes = (await Promise.all(recipeIds.map((id) => ctx.db.get(id)))).filter(
      (r): r is Doc<"recipes"> => r !== null && r.home_id === homeId,
    );
    if (recipes.length === 0) return { added: 0, skipped: 0, recipes: 0 };

    const outstanding = await outstandingNames(ctx, homeId);
    const now = Date.now();
    let skipped = 0;
    const pending: WithoutSystemFields<Doc<"shopping_items">>[] = [];
    for (const recipe of recipes) {
      const ingredients: unknown[] = Array.isArray(recipe.ingredients) ? recipe.ingredients : [];
      for (const raw of ingredients) {
        const name = typeof raw === "string" ? raw.trim() : "";
        if (!name) continue;
        const key = name.toLowerCase();
        if (outstanding.has(key) || pending.length >= SHOP_RANGE_LIMIT) {
          skipped++;
          continue;
        }
        outstanding.add(key);
        pending.push({
          home_id: homeId,
          name,
          category: "groceries",
          is_purchased: false,
          recipe_id: recipe._id,
          recipe_title: recipe.title ?? "",
          created_by: user._id,
          updated_by: user._id,
          created: now,
          updated: now,
        });
      }
    }

    // One round of inserts, for the reason `events:stockUp` gives.
    await Promise.all(pending.map((doc) => ctx.db.insert("shopping_items", doc)));
    const added = pending.length;
    if (added > 0) {
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId,
        actor: user._id,
        title: user.name ? `${user.name} added` : "Added to the list",
        body: `${added} ${added === 1 ? "item" : "items"} for the week's dinners`,
        category: "shopping",
        topic: "shopping.added",
      });
    }
    return { added, skipped, recipes: recipes.length };
  },
});
