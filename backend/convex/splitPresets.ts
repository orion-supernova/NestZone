// A house's saved splits (2.1.0, Plus to write): "Rent: 60/40", "Groceries:
// the three of us". Picked in the composer (`finance:createExpense`'s
// `presetId`), which narrows a preset to the people still in the house.
//
// Equal or shares only: an exact split is a set of amounts, and a preset is
// for amounts that change. A percentage is shares that add up to 100. Reading
// is never refused, nor is removing (Plus gates features, never data); the
// house's, so it goes with the house (HOME_TABLES).

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requireMembers } from "./lib/relations";
import { requirePro } from "./lib/pro";

/** Presets one house keeps at most. */
const MAX_PRESETS = 30;
const MAX_NAME = 60;

const presetMode = v.union(v.literal("equal"), v.literal("shares"));
const financeCategory = v.union(
  v.literal("groceries"),
  v.literal("utilities"),
  v.literal("rent"),
  v.literal("household"),
  v.literal("dining"),
  v.literal("transport"),
  v.literal("health"),
  v.literal("entertainment"),
  v.literal("subscriptions"),
  v.literal("other"),
);
const weightRows = v.array(v.object({ userId: v.id("users"), weight: v.number() }));

/** The stored people of a preset, checked: someone in it, no negative share. */
function presetPeople(
  mode: "equal" | "shares",
  participants: Id<"users">[] | undefined,
  weights: { userId: Id<"users">; weight: number }[] | undefined,
): Pick<Doc<"split_presets">, "participants" | "weights"> {
  if (mode === "equal") {
    const people = [...new Set(participants ?? [])];
    if (people.length === 0) throw new Error("Choose who this is split between");
    return { participants: people, weights: undefined };
  }
  const rows = (weights ?? []).filter((w) => {
    if (!Number.isFinite(w.weight) || w.weight < 0) throw new Error("A share can't be negative");
    return w.weight > 0;
  });
  if (rows.length === 0) throw new Error("Give at least one person a share");
  return {
    participants: undefined,
    weights: rows.map((w) => ({ user_id: w.userId, weight: w.weight })),
  };
}

function cleanName(raw: string): string {
  const name = raw.trim().slice(0, MAX_NAME);
  if (!name) throw new Error("Give the split a name");
  return name;
}

/** The house's saved splits, by name. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("split_presets")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(MAX_PRESETS);
    return rows.sort((a, b) => a.name.localeCompare(b.name));
  },
});

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    name: v.string(),
    mode: presetMode,
    participants: v.optional(v.array(v.id("users"))),
    weights: v.optional(weightRows),
    /** The category it suggests in the composer, if any. */
    category: v.optional(financeCategory),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "finance");
    const people = presetPeople(args.mode, args.participants, args.weights);
    await requireMembers(
      ctx,
      home,
      [...(people.participants ?? []), ...(people.weights ?? []).map((w) => w.user_id)],
      "Split",
    );
    const existing = await ctx.db
      .query("split_presets")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(MAX_PRESETS);
    if (existing.length >= MAX_PRESETS) {
      throw new Error(`A house keeps at most ${MAX_PRESETS} saved splits`);
    }
    const now = Date.now();
    return await ctx.db.insert("split_presets", {
      home_id: home._id,
      name: cleanName(args.name),
      mode: args.mode,
      ...people,
      category: args.category,
      created_by: user._id,
      created: now,
      updated: now,
    });
  },
});

export const update = mutation({
  args: {
    id: v.id("split_presets"),
    name: v.optional(v.string()),
    mode: v.optional(presetMode),
    participants: v.optional(v.array(v.id("users"))),
    weights: v.optional(weightRows),
    /** `null` clears it. */
    category: v.optional(v.union(financeCategory, v.null())),
  },
  handler: async (ctx, args) => {
    await requireUser(ctx);
    const preset = await ctx.db.get(args.id);
    if (!preset) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, preset, "Split");
    await requirePro(ctx, home, "finance");
    const mode = args.mode ?? preset.mode;
    const changesPeople =
      args.mode !== undefined || args.participants !== undefined || args.weights !== undefined;
    const people = changesPeople
      ? presetPeople(
          mode,
          args.participants ?? preset.participants,
          args.weights ??
            preset.weights?.map((w) => ({ userId: w.user_id, weight: w.weight })),
        )
      : { participants: preset.participants, weights: preset.weights };
    if (changesPeople) {
      await requireMembers(
        ctx,
        home,
        [...(people.participants ?? []), ...(people.weights ?? []).map((w) => w.user_id)],
        "Split",
      );
    }
    await ctx.db.patch(args.id, {
      name: args.name === undefined ? preset.name : cleanName(args.name),
      mode,
      participants: people.participants,
      weights: people.weights,
      category: args.category === undefined ? preset.category : (args.category ?? undefined),
      updated: Date.now(),
    });
    return await ctx.db.get(args.id);
  },
});

/** Deletes a saved split. Never refused; expenses made with it keep their split. */
export const remove = mutation({
  args: { id: v.id("split_presets") },
  handler: async (ctx, { id }) => {
    const preset = await ctx.db.get(id);
    if (!preset) return { ok: true };
    await requireDocHome(ctx, preset, "Split");
    await ctx.db.delete(id);
    return { ok: true };
  },
});
