import { query, mutation, MutationCtx } from "./_generated/server";
import { Doc, Id } from "./_generated/dataModel";
import { v } from "convex/values";
import { internal } from "./_generated/api";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { outstandingItems, outstandingNames } from "./lib/pending";
import { noteGrowth } from "./lib/companion";
import { proAllows } from "./lib/pro";
import { liveEnd, shoppingChanged } from "./lib/liveNudge";
import { TRIP_MAX_MS, firstName } from "./lib/liveActivity";

// Shown as the notification title; the body carries what actually changed.
const NOTIFY_TITLE = "Added to the list";

const category = v.union(
  v.literal("groceries"),
  v.literal("household"),
  v.literal("cleaning"),
  v.literal("other"),
);

type Category = "groceries" | "household" | "cleaning" | "other";

/** What the list adds under when nobody picks an aisle. */
const DEFAULT_CATEGORY: Category = "groceries";

/**
 * The category a write may keep. Shopping categories are Household Pro, but
 * every build already on a phone sends one with every item — so a house
 * without Pro is never refused, its item is quietly filed under the default
 * instead (and an item sent without one stays without one). Always the
 * category as sent while PRO_ENFORCE is off.
 */
async function allowedCategory(
  ctx: MutationCtx,
  home: Doc<"homes">,
  picked: Category | undefined,
  /** The item's category now: an edit that keeps it is never refiled. */
  current?: Category,
): Promise<Category | undefined> {
  if (picked === undefined || picked === current) return picked;
  return (await proAllows(ctx, home)) ? picked : DEFAULT_CATEGORY;
}

/**
 * How many bought items the list carries back with it.
 *
 * A shopping list is the things you still need plus a short tail of what you
 * just got, and the screen shows exactly that: an outstanding section and a
 * "purchased" one under it. Bought rows are never deleted by ticking them —
 * they keep their flag and stay — so collecting the whole table meant the list
 * screen downloaded every item the household had ever bought, growing with its
 * history and shrinking for no reason but a manual "clear purchased".
 *
 * Five hundred is far past the end of anything anyone scrolls, so nothing
 * visible changes today; it just stops being unbounded tomorrow. And because
 * clearing works on what the screen is holding, the window is also exactly what
 * a person can act on — the list and the button agree.
 */
const DONE_WINDOW = 500;

export const listByHome = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const [outstanding, bought] = await Promise.all([
      outstandingItems(ctx, homeId),
      // `true` is never the missing value — nothing writes a bought item
      // without saying so — so unlike the outstanding half this is one bucket.
      // `.order("desc")` runs down the index's implicit `_creationTime`, newest
      // first, which is the end of the list a person is still interested in.
      ctx.db
        .query("shopping_items")
        .withIndex("by_home_purchased", (q) =>
          q.eq("home_id", homeId).eq("is_purchased", true),
        )
        .order("desc")
        .take(DONE_WINDOW),
    ]);
    return [...outstanding, ...bought];
  },
});

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    name: v.string(),
    description: v.optional(v.string()),
    quantity: v.optional(v.number()),
    category: v.optional(category),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    const now = Date.now();
    const createdId = await ctx.db.insert("shopping_items", {
      home_id: args.homeId,
      name: args.name,
      description: args.description,
      quantity: args.quantity,
      category: await allowedCategory(ctx, home, args.category),
      is_purchased: false,
      created_by: user._id,
      updated_by: user._id,
      created: now,
      updated: now,
    });
    await shoppingChanged(ctx, args.homeId);

    // Tell the rest of the household. Scheduled rather than awaited: a mutation
    // must not block on APNs, and a failed push must never roll back the write.
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: args.homeId,
      actor: user._id,
      title: user.name ? `${user.name} added` : NOTIFY_TITLE,
      body: args.name,
      category: "shopping",
      topic: "shopping.added",
    });

    return createdId;
  },
});

/// The most a single typed list may add. Far past anything a person types in
/// one go — "süt, yumurta, ekmek" is three — and low enough that one mutation
/// stays well inside its one-second budget. Add anything caps its preview at
/// the same number, so what a person is shown is what is sent; this only ever
/// refuses a caller that skipped that.
const MANY_LIMIT = 50;

/// A bound on the names read before any of them is checked, so the loop below
/// stays short whatever a caller sends. Generous, because duplicates and names
/// already on the list are dropped after it and only what is left counts
/// against `MANY_LIMIT`.
const MANY_INPUT_LIMIT = 500;

/// Several things typed at once — "süt, yumurta, ekmek" from Add anything — in
/// one round trip.
///
/// Beside `create` rather than instead of it: every build already in people's
/// hands calls `create`, and keeps doing so. Same per-item fields, same
/// membership check, but one write, one live push and one notification for the
/// batch, for the reasons `createFromRecipe` below gives.
///
/// Names already on the list and not yet bought are skipped, as they are for a
/// recipe, and so is a name typed twice in the same breath — "milk" said twice
/// is still one carton. Returns the ids actually inserted, so the caller can
/// say how many it added rather than how many it sent.
export const createMany = mutation({
  args: {
    homeId: v.id("homes"),
    names: v.array(v.string()),
    category: v.optional(category),
  },
  returns: v.array(v.id("shopping_items")),
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    const picked = await allowedCategory(ctx, home, args.category);

    if (args.names.length > MANY_INPUT_LIMIT) {
      throw new Error(`At most ${MANY_LIMIT} items at once`);
    }
    const cleaned = args.names.map((n) => n.trim()).filter((n) => n.length > 0);

    const outstanding = await outstandingNames(ctx, args.homeId);
    const seen = new Set<string>();
    const wanted: string[] = [];
    for (const name of cleaned) {
      const key = name.toLowerCase();
      if (outstanding.has(key) || seen.has(key)) continue;
      seen.add(key);
      wanted.push(name);
    }
    // Counted after the duplicates are gone: sixty names that are ten things
    // is ten things. Refused whole rather than truncated — dropping the tail
    // of somebody's list without a word is the one outcome they could not
    // notice.
    if (wanted.length > MANY_LIMIT) {
      throw new Error(`At most ${MANY_LIMIT} items at once`);
    }

    const now = Date.now();
    // One round of inserts, not one at a time — see `createFromRecipe`.
    const ids = await Promise.all(
      wanted.map((name) =>
        ctx.db.insert("shopping_items", {
          home_id: args.homeId,
          name,
          // What the list screen adds under when nobody picks an aisle.
          category: picked ?? DEFAULT_CATEGORY,
          is_purchased: false,
          created_by: user._id,
          updated_by: user._id,
          created: now,
          updated: now,
        }),
      ),
    );

    if (wanted.length > 0) {
      await shoppingChanged(ctx, args.homeId);
      // One notification for the batch. The names themselves rather than a
      // count: "Milk, eggs, bread" is what the rest of the house wants to read,
      // and it needs no translating on a server that cannot know the language.
      const shown = wanted.slice(0, 3).join(", ");
      const more = wanted.length > 3 ? ` +${wanted.length - 3}` : "";
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: args.homeId,
        actor: user._id,
        title: user.name ? `${user.name} added` : NOTIFY_TITLE,
        body: `${shown}${more}`,
        category: "shopping",
        topic: "shopping.added",
      });
    }

    return ids;
  },
});

/// Everything a recipe needs, in one round trip.
///
/// One mutation rather than one per ingredient: a twelve-line recipe was
/// twelve writes, twelve subscription pushes and twelve notifications. Names
/// already on the list and not yet bought are skipped, so sending the same
/// recipe twice does not double it up.
export const createFromRecipe = mutation({
  args: {
    homeId: v.id("homes"),
    recipeId: v.id("recipes"),
    recipeTitle: v.string(),
    names: v.array(v.string()),
    category: v.optional(category),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    const picked = await allowedCategory(ctx, home, args.category);

    const outstanding = await outstandingNames(ctx, args.homeId);

    const now = Date.now();
    const wanted = args.names
      .map((n) => n.trim())
      .filter((n) => n.length > 0)
      .filter((n) => !outstanding.has(n.toLowerCase()));

    // Written in one round, not one ingredient at a time. A mutation gets one
    // second of execution and awaiting each insert spends it on round trips —
    // which is how the same loop in `events:stockUp` timed out on a real menu.
    // The transaction commits together either way.
    await Promise.all(
      wanted.map((name) =>
        ctx.db.insert("shopping_items", {
          home_id: args.homeId,
          name,
          category: picked ?? DEFAULT_CATEGORY,
          is_purchased: false,
          recipe_id: args.recipeId,
          recipe_title: args.recipeTitle,
          created_by: user._id,
          updated_by: user._id,
          created: now,
          updated: now,
        }),
      ),
    );

    if (wanted.length > 0) {
      await shoppingChanged(ctx, args.homeId);
      // One notification for the batch, not one per ingredient.
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: args.homeId,
        actor: user._id,
        title: user.name ? `${user.name} added` : NOTIFY_TITLE,
        body: `${wanted.length} ${wanted.length === 1 ? "item" : "items"} for ${args.recipeTitle}`,
        category: "shopping",
        topic: "shopping.added",
      });
    }

    return { added: wanted.length, skipped: args.names.length - wanted.length };
  },
});

export const setPurchased = mutation({
  args: { id: v.id("shopping_items"), is_purchased: v.boolean() },
  handler: async (ctx, { id, is_purchased }) => {
    const user = await requireUser(ctx);
    const item = await ctx.db.get(id);
    if (!item) throw new Error("Item not found");
    await requireDocHome(ctx, item, "Item");
    await ctx.db.patch(id, { is_purchased, updated_by: user._id, updated: Date.now() });
    // A trip to the shops grows Nestie (convex/companion.ts).
    await noteGrowth(ctx, item.home_id, { kind: "shopping", id });
    // Whoever is at the shops sees it (liveActivity.ts), and an open trip
    // counts what was ticked during it.
    await shoppingChanged(ctx, item.home_id, { id, purchased: is_purchased });
    return await ctx.db.get(id);
  },
});

export const update = mutation({
  args: {
    id: v.id("shopping_items"),
    name: v.optional(v.string()),
    description: v.optional(v.string()),
    quantity: v.optional(v.number()),
    category: v.optional(category),
  },
  handler: async (ctx, { id, ...fields }) => {
    const user = await requireUser(ctx);
    const item = await ctx.db.get(id);
    if (!item) throw new Error("Item not found");
    const home = await requireDocHome(ctx, item, "Item");
    if (fields.category !== undefined) {
      fields.category = await allowedCategory(ctx, home, fields.category, item.category);
    }
    await ctx.db.patch(id, { ...fields, updated_by: user._id, updated: Date.now() });
    if (fields.name !== undefined) await shoppingChanged(ctx, item.home_id);
    return await ctx.db.get(id);
  },
});

export const remove = mutation({
  args: { id: v.id("shopping_items") },
  handler: async (ctx, { id }) => {
    const item = await ctx.db.get(id);
    if (!item) return { ok: true };
    await requireDocHome(ctx, item, "Item");
    await ctx.db.delete(id);
    await shoppingChanged(ctx, item.home_id);
    return { ok: true };
  },
});

/// Clears a whole group — an aisle, a meal, everything already bought — in one
/// write.
///
/// One mutation rather than one `remove` per row. Fired individually, each
/// delete landed on its own and pushed its own `listByHome` update, so a client
/// that had optimistically dropped the whole group watched the survivors flicker
/// back in and then disappear one at a time. A single transaction means a single
/// push, and the group is gone in one frame.
export const removeMany = mutation({
  args: { ids: v.array(v.id("shopping_items")) },
  handler: async (ctx, { ids }) => {
    // Read, check, then delete — each phase in one round rather than one item
    // at a time, for the reason `createFromRecipe` above gives.
    const items = await Promise.all(ids.map((id) => ctx.db.get(id)));
    // Already gone — another member got there first, which is not an error.
    const present = items.filter((it): it is NonNullable<typeof it> => it !== null);
    await Promise.all(present.map((item) => requireDocHome(ctx, item, "Item")));
    await Promise.all(present.map((item) => ctx.db.delete(item._id)));
    for (const homeId of new Set(present.map((item) => item.home_id))) {
      await shoppingChanged(ctx, homeId);
    }
    return { removed: present.length };
  },
});

// ---------------------------------------------------------------------------
// Shopping trips (free)
//
// "I'm at the shops": the shopper starts a trip, their phone starts a Live
// Activity for it and registers its update token (`liveActivity:
// registerActivity`, kind "shoppingTrip", ref = the trip id), and every write
// to the list above pushes the activity what is left (coalesced, at most once
// every 5 s). The rest of the house hears "<name> is shopping" once, as an
// ordinary push (topic `shopping.trip`, switchable; no feed row, it is a
// moment, not a record; builds from 2.1.0 only, the first that can switch it
// off). Ending the trip ends the activity; a trip nobody ends is over after
// eight hours (`liveActivity:tick`).

/** A second "is shopping" within this long of the same person's last trip stays quiet. */
const ANNOUNCE_QUIET_MS = 30 * 60 * 1000;

/** The house's open trips, each with the shopper's first name. Live. */
export const trips = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    const user = await requireUser(ctx);
    await requireHomeMember(ctx, homeId);
    const now = Date.now();
    const open = await ctx.db
      .query("shopping_trips")
      .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("ended_at", undefined))
      .take(20);
    const live = open.filter((t) => t.started_at > now - TRIP_MAX_MS);
    return await Promise.all(
      live.map(async (t) => {
        const shopper = await ctx.db.get(t.user_id);
        return {
          _id: t._id,
          user_id: t.user_id,
          name: firstName(shopper?.name) || null,
          started_at: t.started_at,
          mine: t.user_id === user._id,
        };
      }),
    );
  },
});

/**
 * Starts the caller's trip in this house, or returns the one already open.
 * `{ tripId, created }`; the phone registers its activity against `tripId`.
 */
export const startTrip = mutation({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    const now = Date.now();
    const open = await ctx.db
      .query("shopping_trips")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).eq("ended_at", undefined))
      .take(20);
    const mine = open.find((t) => t.user_id === user._id && t.started_at > now - TRIP_MAX_MS);
    if (mine) return { tripId: mine._id, created: false };

    // Quiet when the same person was shopping a moment ago (an app restart,
    // a second shop on the same run).
    const recent = await ctx.db
      .query("shopping_trips")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).gt("ended_at", now - ANNOUNCE_QUIET_MS))
      .take(20);
    const announce = !recent.some((t) => t.user_id === user._id && t.announced);

    const tripId: Id<"shopping_trips"> = await ctx.db.insert("shopping_trips", {
      home_id: home._id,
      user_id: user._id,
      started_at: now,
      announced: announce,
    });
    if (announce) {
      const name = firstName(user.name);
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: home._id,
        actor: user._id,
        title: name ? `${name} is shopping` : "Someone is shopping",
        body: "Need anything? Add it to the list now.",
        category: "shopping",
        topic: "shopping.trip",
        collapseId: `trip-${tripId}`,
        skipFeed: true,
        minAppVersion: "2.1.0",
      });
    }
    return { tripId, created: true };
  },
});

/** Ends a trip: the shopper's own (anyone in the house may end a forgotten one). */
export const endTrip = mutation({
  args: { tripId: v.id("shopping_trips") },
  handler: async (ctx, { tripId }) => {
    const trip = await ctx.db.get(tripId);
    if (!trip) return { ok: true };
    await requireDocHome(ctx, trip, "Trip");
    if (trip.ended_at === undefined) {
      await ctx.db.patch(tripId, { ended_at: Date.now() });
      await liveEnd(ctx, "shoppingTrip", tripId);
    }
    return { ok: true };
  },
});
