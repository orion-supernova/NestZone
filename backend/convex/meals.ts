import { query, mutation, QueryCtx } from "./_generated/server";
import { v } from "convex/values";
import { WithoutSystemFields } from "convex/server";
import { Doc, Id } from "./_generated/dataModel";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { requireRef, requireSameHome } from "./lib/relations";
import { outstandingNames } from "./lib/pending";
import { requirePro } from "./lib/pro";
import { internal } from "./_generated/api";
import { noteGrowth } from "./lib/companion";
import { shoppingChanged, tonightChanged } from "./lib/liveNudge";
import { computePrepList, outstandingKeys } from "./lib/mealPrep";
import { canonicalUnit, groupShopRows, type Unit } from "./lib/ingredients";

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
    /**
     * How many to cook for that day (2.1.0), 1–50. Absent leaves it as it
     * was; null takes the override off (meal prep then counts "Home for
     * dinner?", else the recipe's servings).
     */
    servings: v.optional(v.union(v.number(), v.null())),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    // Today and tomorrow are free; the rest of the week is the week plan.
    if (beyondTomorrow(args.date, Date.now())) await requirePro(ctx, home, "mealPlanning");
    // Tonight's Live Activity shows the plan (liveActivity.ts). Scheduled
    // work runs after this write commits, so it reads the new plan.
    await tonightChanged(ctx, home._id, args.date);
    const servings = args.servings === undefined ? undefined : cleanServings(args.servings);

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
      // Same rule: absent leaves the override alone; null (cleaned to
      // undefined) takes it off.
      ...(args.servings !== undefined ? { servings } : {}),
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
      // A different dish is a different headcount question: an override set
      // for last plan's recipe does not carry over to a new one, unless this
      // call says how many.
      const changedDish =
        existing.kind !== fields.kind || existing.recipe_id !== fields.recipe_id;
      const servingsPatch =
        args.servings === undefined && changedDish && existing.servings !== undefined
          ? { servings: undefined }
          : {};
      await ctx.db.patch(existing._id, { ...fields, ...servingsPatch, updated: now });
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

/** A servings override as stored: 1–50, whole; null is none. */
function cleanServings(raw: number | null): number | undefined {
  if (raw === null || !Number.isFinite(raw)) return undefined;
  return Math.min(50, Math.max(1, Math.round(raw)));
}

/**
 * Sets or takes off (null) how many one planned dinner cooks for, without
 * re-sending the plan (2.1.0). The same free days as `set`: today and
 * tomorrow, the rest is `mealPlanning`. Taking it off never refuses. A day
 * with nothing planned is left alone. Returns the plan's id, or null.
 */
export const setServings = mutation({
  args: { homeId: v.id("homes"), date: v.string(), servings: v.union(v.number(), v.null()) },
  handler: async (ctx, { homeId, date, servings }) => {
    const home = await requireHomeMember(ctx, homeId);
    if (servings !== null && beyondTomorrow(date, Date.now())) {
      await requirePro(ctx, home, "mealPlanning");
    }
    const existing = await ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) => q.eq("home_id", homeId).eq("date", date))
      .unique();
    if (!existing) return null;
    await ctx.db.patch(existing._id, { servings: cleanServings(servings), updated: Date.now() });
    return existing._id;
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
      await tonightChanged(ctx, homeId, date);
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
    // Whoever is at the shops sees the new lines (liveActivity.ts).
    if (added > 0) await shoppingChanged(ctx, homeId);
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

/**
 * The week's meal prep (2.1.0): every recipe planned from `from` to `to`
 * (`YYYY-MM-DD`, inclusive, at most 14 days; a longer range is cut), its
 * ingredients scaled to the day and summed. Live. Never refuses for a free
 * house; the writes it leads to are Plus (`addPrepToShopping`, pantry.ts).
 *
 * Each day cooks for its override (`servings`), else the day's "Home for
 * dinner?" count (home + late + guests) when that is above zero, else the
 * recipe's own servings; the recipe is scaled by that over its servings (1
 * when it says none). Ingredients come from `ingredients_structured`, else
 * the lines through lib/ingredients.ts. They are summed by name
 * (`nameKey`: case, diacritics and simple en/tr/sv plurals off) and unit
 * family: mass in g, volume in ml (cups and spoons converted), counts per
 * unit (pieces, cloves, cans…); the same name in two families is two rows.
 *
 * `rows`: `{ name, key, family, qty, unit, missing, inPantry, pantry, onList,
 * aisle, fromRecipes: [{ recipeId, title, date, qty, unit }] }`, by aisle
 * then name. `qty`/`unit` is the whole need in a display unit (kg from 1000
 * g, l from 1000 ml, tbsp/tsp for small spoon amounts), null when no recipe
 * gave an amount ("salt"). `missing` is what is left after the pantry (null
 * with no amount). `inPantry` is the pantry covering all of it, or having
 * "some" of a thing with no amount. `onList` is a matching name on the
 * shopping list, not yet bought. `aisle` is a coarse keyword guess or null.
 * `unparsed`: lines that could not be read as an amount and a name, with
 * their recipe and day, not summed. `days`: each planned recipe, its day and
 * how many it cooks for (`source`: override, presence or recipe).
 */
export const prepList = query({
  args: { homeId: v.id("homes"), from: v.string(), to: v.string() },
  handler: async (ctx, { homeId, from, to }) => {
    const home = await requireHomeMember(ctx, homeId);
    if (!validRange(from, to)) return { from, to, rows: [], unparsed: [], days: [] };
    const last = clampedEnd(from, to);
    const list = await computePrepList(ctx, home, from, last, MAX_RANGE_DAYS * 2);
    return { from, to: last, ...list };
  },
});

/** Lines one `addPrepToShopping` adds at most, as `shopRange`. */
const PREP_ADD_LIMIT = SHOP_RANGE_LIMIT;

/**
 * The week's meal prep onto the shopping list (2.1.0). Plus
 * (`mealPlanning`). Range as `prepList`.
 *
 * Without `rows`, what `prepList` says is missing: every row that is not on
 * the list and not covered by the pantry, at its `missing` amount (or no
 * amount). With `rows` (the client's edited copy, at most 200), exactly
 * those: `name`, and `qty`/`unit` (a lib/ingredients.ts unit; anything else
 * is dropped, the quantity kept as pieces).
 *
 * Rows are grouped by name (`nameKey`) first: one item per name, its amounts
 * summed per family and joined ("500 g + 400 ml"), an amount kept over a row
 * without one; rows folded in count as skipped. A name already on the list
 * and not yet bought is skipped. Each item gets the amount as text in
 * `description` (what every build shows), `quantity` for pieces, the amount
 * as numbers (`amount_qty`, `amount_unit`, only when it is one amount) and the range
 * (`prep_from`, `prep_to`) so the list can group "for this week's meals"; an
 * item whose rows all came from one recipe also keeps it (`recipe_id`, `recipe_title`),
 * as `shopRange` does. Groceries. One push for the batch. Returns
 * `{ added, skipped, onList, inPantry }`: skipped counts the duplicates and
 * anything past 200, `onList`/`inPantry` the computed rows left out for
 * those reasons (0 with `rows`). `meals:shopRange` is unchanged for older
 * builds.
 */
export const addPrepToShopping = mutation({
  args: {
    homeId: v.id("homes"),
    from: v.string(),
    to: v.string(),
    rows: v.optional(
      v.array(
        v.object({
          name: v.string(),
          qty: v.optional(v.number()),
          unit: v.optional(v.string()),
        }),
      ),
    ),
  },
  handler: async (ctx, { homeId, from, to, rows }) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    await requirePro(ctx, home, "mealPlanning");
    const none = { added: 0, skipped: 0, onList: 0, inPantry: 0 };
    if (!validRange(from, to)) return none;
    const last = clampedEnd(from, to);
    if (rows && rows.length > PREP_ADD_LIMIT) {
      throw new Error(`At most ${PREP_ADD_LIMIT} items at once`);
    }

    type Wanted = {
      name: string;
      qty?: number;
      unit?: Unit;
      recipe?: { id: Id<"recipes">; title: string };
    };
    let wanted: Wanted[];
    let onListCount = 0;
    let inPantryCount = 0;
    if (rows) {
      wanted = rows.map((r) => {
        const qty =
          typeof r.qty === "number" && Number.isFinite(r.qty) && r.qty > 0 && r.qty < 1e6
            ? Math.round(r.qty * 100) / 100
            : undefined;
        return {
          name: r.name.trim().slice(0, 120),
          qty,
          unit: qty !== undefined ? (canonicalUnit(r.unit) ?? "pc") : undefined,
        };
      });
    } else {
      const list = await computePrepList(ctx, home, from, last, MAX_RANGE_DAYS * 2);
      wanted = [];
      for (const row of list.rows) {
        if (row.onList) {
          onListCount++;
          continue;
        }
        if (row.inPantry) {
          inPantryCount++;
          continue;
        }
        const recipes = new Set(row.fromRecipes.map((f) => f.recipeId));
        const first = row.fromRecipes[0];
        wanted.push({
          name: row.name.slice(0, 120),
          qty: row.missing?.qty,
          unit: row.missing?.unit,
          recipe: recipes.size === 1 && first ? { id: first.recipeId, title: first.title } : undefined,
        });
      }
    }

    // One item per name: "500 g + 400 ml" rather than two lines of onions,
    // an amount kept over a row without one (lib/ingredients.ts).
    const groups = groupShopRows(wanted);
    const outstanding = await outstandingKeys(ctx, homeId);
    const now = Date.now();
    let skipped = wanted.length - groups.reduce((n, g) => n + g.rows.length, 0);
    const pending: WithoutSystemFields<Doc<"shopping_items">>[] = [];
    for (const g of groups) {
      if (outstanding.has(g.key) || pending.length >= PREP_ADD_LIMIT) {
        skipped += g.rows.length;
        continue;
      }
      // Rows folded into this one count as skipped duplicates.
      skipped += g.rows.length - 1;
      outstanding.add(g.key);
      const single = g.amounts.length === 1 ? g.amounts[0] : undefined;
      const pieces = single?.unit === "pc";
      // The recipe link only when every row came from that one recipe.
      const links = g.rows.map((i) => wanted[i].recipe);
      const first = links[0];
      const onlyRecipe = first && links.every((r) => r?.id === first.id) ? first : undefined;
      pending.push({
        home_id: homeId,
        name: g.name.slice(0, 120),
        ...(g.text && !pieces ? { description: g.text } : {}),
        ...(pieces ? { quantity: Math.ceil(single!.qty) } : {}),
        ...(single ? { amount_qty: single.qty, amount_unit: single.unit } : {}),
        category: "groceries",
        is_purchased: false,
        prep_from: from,
        prep_to: last,
        ...(onlyRecipe ? { recipe_id: onlyRecipe.id, recipe_title: onlyRecipe.title } : {}),
        created_by: user._id,
        updated_by: user._id,
        created: now,
        updated: now,
      });
    }

    // One round of inserts, for the reason `events:stockUp` gives.
    await Promise.all(pending.map((doc) => ctx.db.insert("shopping_items", doc)));
    const added = pending.length;
    // Whoever is at the shops sees the new lines (liveActivity.ts).
    if (added > 0) await shoppingChanged(ctx, homeId);
    if (added > 0) {
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId,
        actor: user._id,
        title: user.name ? `${user.name} added` : "Added to the list",
        body: `${added} ${added === 1 ? "item" : "items"} for the week's meals`,
        category: "shopping",
        topic: "shopping.added",
      });
    }
    return { added, skipped, onList: onListCount, inPantry: inPantryCount };
  },
});
