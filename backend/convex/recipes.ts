import { query, mutation, QueryCtx, MutationCtx } from "./_generated/server";
import { ConvexError, v } from "convex/values";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { claimFile } from "./lib/files";
import { discardHomeFile } from "./lib/moderation";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requirePro } from "./lib/pro";
import { parseIngredientLine } from "./lib/ingredients";
import { RECIPE_LIMITS, cleanRecipeFields, cleanStructured } from "./lib/recipeFields";

const difficulty = v.union(v.literal("easy"), v.literal("medium"), v.literal("hard"));

export type RecipeOrigin = "own" | "explore" | "web";

/**
 * Where a recipe came from: its stored `origin`, or, for a row written before
 * the field existed, `web` when it has a `source_url` and `own` otherwise.
 */
export function recipeOrigin(recipe: Doc<"recipes">): RecipeOrigin {
  return recipe.origin ?? (recipe.source_url ? "web" : "own");
}

/** The read shape: the document, with `origin` always filled in (additive). */
function withOrigin(recipe: Doc<"recipes">): Doc<"recipes"> & { origin: RecipeOrigin } {
  return { ...recipe, origin: recipeOrigin(recipe) };
}

/**
 * The read shape for the recipe screens: `withOrigin`, plus `image_url`, the
 * photo's signed URL (null without one, or when its file has gone). Additive
 * (2.1.0): `image` stays the storage id, which is what `setImage` and a
 * delete need.
 */
async function forReader(ctx: QueryCtx, recipe: Doc<"recipes">) {
  return {
    ...withOrigin(recipe),
    image_url: recipe.image ? await ctx.storage.getUrl(recipe.image) : null,
  };
}

/**
 * Frees a recipe picture the house no longer shows: only when no recipe in
 * the house still names it (copies of one adopted recipe can share a file),
 * and only if the claim is the house's (`discardHomeFile`). Call after the
 * rows that dropped it have been written.
 */
async function freeIfUnused(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  image: Id<"_storage"> | undefined,
): Promise<void> {
  if (!image) return;
  const shelf = await ctx.db
    .query("recipes")
    .withIndex("by_home", (q) => q.eq("home_id", homeId))
    .collect();
  if (shelf.some((r) => r.image === image)) return;
  await discardHomeFile(ctx, image, homeId);
}

/**
 * What `structuredIngredients` takes (2.1.0): one entry per ingredient line,
 * the amount as numbers. `unit` is a lib/ingredients.ts unit; one the parser
 * knows but that is not canonical ("dl", "oz", "su bardağı") is converted,
 * and an unknown one drops the quantity (lib/recipeFields.ts).
 */
const structuredIngredient = v.object({
  qty: v.optional(v.number()),
  unit: v.optional(v.string()),
  name: v.string(),
  note: v.optional(v.string()),
  raw: v.string(),
});

const MAX_STRUCTURED = RECIPE_LIMITS.structured;

/**
 * A recipe's icon (2.1.0): one emoji. At most 16 UTF-16 units (a flag, a
 * family, a skin tone all fit), and no letters, digits or whitespace, so it
 * cannot carry text. Anything else is refused (`INVALID`): the app sends
 * what its picker gave it.
 */
function cleanIcon(raw: string): string {
  const icon = raw.trim();
  if (!icon || icon.length > 16 || /[\p{L}\p{N}\s]/u.test(icon)) {
    throw new ConvexError({ code: "INVALID", message: "An icon is one emoji" });
  }
  return icon;
}

/**
 * Ingredient lines as the server reads them (lib/ingredients.ts), for an
 * editor's preview: `{ qty?, unit?, name, note?, raw, ok }` per line, `ok`
 * false where the line would be listed as unparsed. At most 100 lines. Any
 * signed-in person; reads nothing.
 */
export const parseLines = query({
  args: { lines: v.array(v.string()) },
  handler: async (ctx, { lines }) => {
    await requireUser(ctx);
    return lines.slice(0, MAX_STRUCTURED).map((line) => {
      const { item, ok } = parseIngredientLine(line.slice(0, 300));
      return { ...item, ok };
    });
  },
});

export const listByHome = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("recipes")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .collect();
    return await Promise.all(rows.map((r) => forReader(ctx, r)));
  },
});

export const get = query({
  args: { id: v.id("recipes") },
  handler: async (ctx, { id }) => {
    const recipe = await ctx.db.get(id);
    if (!recipe) throw new Error("Recipe not found");
    await requireDocHome(ctx, recipe, "Recipe");
    return await forReader(ctx, recipe);
  },
});

/**
 * A one-shot URL the phone POSTs a recipe photo to (one it took, or the
 * site's photo it downloaded during an import), then hands the storage id to
 * `create`'s `image` or to `setImage`. Free: a recipe is free.
 */
export const uploadUrl = mutation({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    return await ctx.storage.generateUploadUrl();
  },
});

/**
 * Sets a recipe's photo, or takes it off with `null`. The new file must be
 * one this house uploaded (lib/files.ts); the old one is freed if it was the
 * house's (`discardHomeFile`). Returns the recipe as `get` reads it.
 */
export const setImage = mutation({
  args: { id: v.id("recipes"), image: v.union(v.id("_storage"), v.null()) },
  handler: async (ctx, { id, image }) => {
    const user = await requireUser(ctx);
    const recipe = await ctx.db.get(id);
    if (!recipe) throw new Error("Recipe not found");
    const home = await requireDocHome(ctx, recipe, "Recipe");
    if (image) {
      await claimFile(ctx, image, { homeId: home._id, userId: user._id, kind: "recipe_image" });
    }
    if (recipe.image !== (image ?? undefined)) {
      await ctx.db.patch(id, { image: image ?? undefined, updated: Date.now() });
      await freeIfUnused(ctx, home._id, recipe.image);
    }
    const fresh = await ctx.db.get(id);
    return fresh ? await forReader(ctx, fresh) : null;
  },
});

/**
 * A source link worth keeping: an absolute http(s) URL of sane length. Anything
 * else is dropped rather than refused, so a bad link never costs the recipe.
 */
function cleanSourceUrl(raw: string | undefined): string | undefined {
  const text = raw?.trim();
  if (!text || text.length > 2048) return undefined;
  try {
    const url = new URL(text);
    if (url.protocol !== "https:" && url.protocol !== "http:") return undefined;
    if (url.username || url.password) return undefined;
    return url.toString();
  } catch {
    return undefined;
  }
}

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    description: v.optional(v.string()),
    ingredients: v.optional(v.any()),
    steps: v.optional(v.any()),
    prep_time: v.optional(v.number()),
    cook_time: v.optional(v.number()),
    servings: v.optional(v.number()),
    difficulty: v.optional(difficulty),
    image: v.optional(v.id("_storage")),
    tags: v.optional(v.array(v.string())),
    // Set by the paths that adopt a bundled Explore recipe into the home. Three
    // of them exist — "add to my recipes", "plan it for tonight" and "send its
    // ingredients to the list" — and every one of them used to insert a fresh
    // copy, so a household that cooked the same dish twice ended up with the
    // same dish on the shelf three times. Hand-written recipes leave this off:
    // two of your own called "Soup" are two recipes, not a mistake.
    dedupeByTitle: v.optional(v.boolean()),
    // The page an imported recipe came from (`recipeImport:fromUrl`), stored
    // as `source_url`. Optional: every earlier build sends none.
    sourceUrl: v.optional(v.string()),
    // Where it came from (2.1.0): `own`, `explore` or `web`. Absent: `web`
    // with a source link, `explore` when adopting (`dedupeByTitle`, which
    // only the Explore paths send), else `own`.
    origin: v.optional(v.union(v.literal("own"), v.literal("explore"), v.literal("web"))),
    // The site's name for a `web` recipe ("BBC Good Food"), stored as `source_name`.
    sourceName: v.optional(v.string()),
    // The ingredients as amounts (2.1.0, meal prep), stored as
    // `ingredients_structured`. Optional: absent, the lines are parsed when
    // they are needed.
    structuredIngredients: v.optional(v.array(structuredIngredient)),
    // One emoji (2.1.0), stored as `icon`. Free.
    icon: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    const {
      homeId, dedupeByTitle, sourceUrl, origin: askedOrigin, sourceName,
      structuredIngredients, icon: askedIcon, ...rest
    } = args;
    const icon = askedIcon === undefined ? undefined : cleanIcon(askedIcon);
    const structured = structuredIngredients ? cleanStructured(structuredIngredients) : undefined;
    // Counts whole and in range, text cut to size (lib/recipeFields.ts).
    // Coerced, never refused: every build sends these.
    const { title: _title, description, ingredients, steps, prep_time, cook_time, servings, tags, ...others } = rest;
    const cleaned = cleanRecipeFields({ title: _title, description, ingredients, steps, prep_time, cook_time, servings, tags });
    const fields = { ...others, ...cleaned, title: cleaned.title ?? "" };
    const source = cleanSourceUrl(sourceUrl);
    const origin: RecipeOrigin =
      askedOrigin ?? (source ? "web" : dedupeByTitle ? "explore" : "own");
    // Saving a recipe from the web is Plus (`recipeImport`), like importing
    // one: a no-op until PRO_ENFORCE. Not counted against the import rate
    // limit: nothing is fetched here, and a draft from `recipeImport:fromUrl`
    // was already counted when it was fetched.
    if (origin === "web" || source) await requirePro(ctx, home, "recipeImport");
    const name = sourceName?.trim().slice(0, 120) || undefined;
    // Only a file this house uploaded (lib/files.ts).
    if (fields.image) {
      await claimFile(ctx, fields.image, { homeId, userId: user._id, kind: "recipe_image" });
    }

    if (dedupeByTitle) {
      const wanted = fields.title.toLowerCase();
      const existing = await ctx.db
        .query("recipes")
        .withIndex("by_home", (q) => q.eq("home_id", homeId))
        .collect();
      const match = existing.find(
        (r) => (r.title ?? "").trim().toLowerCase() === wanted,
      );
      // The caller wanted a recipe in this home with this title, and there is
      // one. Handing it back is both the honest answer and the id the caller
      // needs to point a meal plan or a shopping batch at.
      if (match) return withOrigin(match);
    }

    const now = Date.now();
    const id = await ctx.db.insert("recipes", {
      ...fields,
      source_url: source,
      source_name: name,
      origin,
      ...(structured && structured.length ? { ingredients_structured: structured } : {}),
      ...(icon ? { icon } : {}),
      home_id: homeId,
      created_by: user._id,
      created: now,
      updated: now,
    });

    // Only a recipe that is genuinely new to the shelf. The dedupe branch
    // above returns early, so adopting the same bundled recipe a second time
    // stays silent. After the insert so the tap can open this recipe; the
    // same transaction either way, so nothing is sent for a write that fails.
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId,
      actor: user._id,
      title: user.name ? `${user.name} added a recipe` : "New recipe",
      body: fields.title,
      category: "recipes",
      topic: "meals",
      link: `recipe:${id}`,
    });
    const created = await ctx.db.get(id);
    return created ? withOrigin(created) : null;
  },
});

/**
 * Edits a recipe (2.1.0). Every field is optional and absent means "leave it
 * alone"; values are coerced as `create`'s are (lib/recipeFields.ts), and an
 * empty title leaves the title as it was; `icon: null` takes the icon off and `structuredIngredients: null`
 * the amounts. Replacing `ingredients` without `structuredIngredients` drops
 * the stored amounts, which would no longer match the lines (they are then
 * parsed from the new lines when needed). The photo is `setImage`'s. Free,
 * like a recipe; editing never re-checks `recipeImport`. Returns the recipe
 * as `get` reads it.
 */
export const update = mutation({
  args: {
    id: v.id("recipes"),
    title: v.optional(v.string()),
    description: v.optional(v.string()),
    ingredients: v.optional(v.any()),
    steps: v.optional(v.any()),
    prep_time: v.optional(v.number()),
    cook_time: v.optional(v.number()),
    servings: v.optional(v.number()),
    difficulty: v.optional(difficulty),
    tags: v.optional(v.array(v.string())),
    structuredIngredients: v.optional(v.union(v.array(structuredIngredient), v.null())),
    icon: v.optional(v.union(v.string(), v.null())),
  },
  handler: async (ctx, { id, structuredIngredients, icon, difficulty: level, ...fields }) => {
    const recipe = await ctx.db.get(id);
    if (!recipe) throw new Error("Recipe not found");
    await requireDocHome(ctx, recipe, "Recipe");
    // The same coercion as `create`; an empty title keeps the old one.
    const patch: Partial<Doc<"recipes">> = { ...cleanRecipeFields(fields) };
    if (level !== undefined) patch.difficulty = level;
    if (structuredIngredients === null) {
      patch.ingredients_structured = undefined;
    } else if (structuredIngredients !== undefined) {
      const structured = cleanStructured(structuredIngredients);
      patch.ingredients_structured = structured.length ? structured : undefined;
    } else if (fields.ingredients !== undefined) {
      patch.ingredients_structured = undefined;
    }
    if (icon === null) patch.icon = undefined;
    else if (icon !== undefined) patch.icon = cleanIcon(icon);
    await ctx.db.patch(id, { ...patch, updated: Date.now() });
    const fresh = await ctx.db.get(id);
    return fresh ? await forReader(ctx, fresh) : null;
  },
});

export const remove = mutation({
  args: { id: v.id("recipes") },
  handler: async (ctx, { id }) => {
    const recipe = await ctx.db.get(id);
    if (!recipe) return { ok: true };
    const home = await requireDocHome(ctx, recipe, "Recipe");
    await ctx.db.delete(id);
    // Its picture goes with it, if it was this house's (lib/files.ts) and no
    // other copy of the recipe still shows it.
    await freeIfUnused(ctx, home._id, recipe.image);
    return { ok: true };
  },
});

/// Deletes a recipe and every duplicate copy of it in one write.
///
/// Same reasoning as `shopping:removeMany`: one delete per id meant one
/// subscription push per delete, and a shelf that had collapsed three copies
/// into one row watched two of them reappear before vanishing again.
export const removeMany = mutation({
  args: { ids: v.array(v.id("recipes")) },
  handler: async (ctx, { ids }) => {
    // Each phase in one round rather than one recipe at a time: a mutation gets
    // one second, and awaiting a get and a delete per id spends it on round
    // trips. The transaction is all-or-nothing either way.
    const found = await Promise.all(ids.map((id) => ctx.db.get(id)));
    const present = found.filter((r): r is NonNullable<typeof r> => r !== null);
    await Promise.all(present.map((recipe) => requireDocHome(ctx, recipe, "Recipe")));
    await Promise.all(present.map((recipe) => ctx.db.delete(recipe._id)));
    // Their pictures go with them, if they were the house's (lib/files.ts).
    // One at a time: two copies can name the same file.
    const seen = new Set<string>();
    for (const recipe of present) {
      if (!recipe.image || !recipe.home_id || seen.has(recipe.image)) continue;
      seen.add(recipe.image);
      await freeIfUnused(ctx, recipe.home_id, recipe.image);
    }
    return { removed: present.length };
  },
});
