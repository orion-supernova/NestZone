// The recipe browser's sites (Meals → Explore → the web). Browsing is free;
// saving a recipe from a page is Plus (`recipeImport`, on `recipes:create`).
//
// `list` is the live read: the suggested sites for the app's language (a
// server constant, lib/recipeSites.ts), the sites this house added, and the
// domains the in-app browser may navigate within. `add` verifies a site
// really carries recipes before keeping it (the fetch is Node,
// recipeSitesNode.ts, fenced like a recipe import); `remove` is any member.
//
// Errors are `ConvexError`s with a `code`: `SITE_INVALID` (not a web
// address), `SITE_BLOCKED` (a domain never allowed), `SITE_NO_RECIPE` (the
// page and the recipe-looking links on it carry no schema.org Recipe),
// `SITE_LIMIT` (30 sites in the house), `RATE_LIMITED` (20 adds a day per
// person), and from the fetch `IMPORT_BLOCKED` / `IMPORT_FAILED`.

import { ConvexError, v } from "convex/values";
import { action, internalMutation, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireHomeMember, requireUser, requireDocHome } from "./lib/auth";
import {
  SITE_ADDS_PER_DAY,
  SITES_PER_HOUSE,
  blockedDomains,
  isBlocked,
  parseSiteUrl,
  siteHost,
  suggestedFor,
  suggestedSite,
} from "./lib/recipeSites";

const siteShape = v.object({
  _id: v.id("recipe_sites"),
  domain: v.string(),
  name: v.string(),
  url: v.string(),
});

function utcDay(at: number): string {
  return new Date(at).toISOString().slice(0, 10);
}

/**
 * The suggested sites (for `language`, falling back to English), the
 * house's own, and `allowedDomains`: every one of those domains, minus the
 * blocklist. The browser allows a domain and its subdomains. No Plus gate.
 */
export const list = query({
  args: { homeId: v.id("homes"), language: v.optional(v.string()) },
  handler: async (ctx, { homeId, language }) => {
    await requireHomeMember(ctx, homeId);
    const blocked = blockedDomains();
    const suggested = suggestedFor(language).filter((s) => !isBlocked(s.domain, blocked));
    const rows = await ctx.db
      .query("recipe_sites")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(SITES_PER_HOUSE * 2);
    const house = rows
      .filter((r) => !isBlocked(r.domain, blocked))
      .map((r) => ({
        _id: r._id,
        domain: r.domain,
        name: r.name,
        url: r.start_url,
        added_by: r.added_by,
      }));
    const allowedDomains = [
      ...new Set([...suggested.map((s) => s.domain), ...house.map((h) => h.domain)]),
    ];
    return {
      suggested: suggested.map(({ domain, name, url }) => ({ domain, name, url })),
      house,
      allowedDomains,
    };
  },
});

/** Takes a site off the house's list. Any member; a site already gone is fine. */
export const remove = mutation({
  args: { id: v.id("recipe_sites") },
  handler: async (ctx, { id }) => {
    const site = await ctx.db.get(id);
    if (!site) return { ok: true };
    await requireDocHome(ctx, site, "Recipe site");
    await ctx.db.delete(id);
    return { ok: true };
  },
});

/**
 * Before anything is fetched: the caller is a member; a domain the house
 * already has comes straight back; the house has room; and the caller has
 * started fewer than 20 adds today (counted here, so a site that then fails
 * still counts). Refused URLs never reach this, and cost nothing.
 */
export const begin = internalMutation({
  args: { homeId: v.id("homes"), domain: v.string() },
  handler: async (ctx, { homeId, domain }) => {
    const user = await requireUser(ctx);
    await requireHomeMember(ctx, homeId);
    const existing = await ctx.db
      .query("recipe_sites")
      .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("domain", domain))
      .first();
    if (existing) {
      return {
        existing: { _id: existing._id, domain: existing.domain, name: existing.name, url: existing.start_url },
      };
    }
    const count = (
      await ctx.db
        .query("recipe_sites")
        .withIndex("by_home", (q) => q.eq("home_id", homeId))
        .take(SITES_PER_HOUSE)
    ).length;
    if (count >= SITES_PER_HOUSE) {
      throw new ConvexError({ code: "SITE_LIMIT", limit: SITES_PER_HOUSE });
    }

    // The import counter's row for today carries the adds too (`site_adds`),
    // so the daily sweep and account deletion already cover it.
    const day = utcDay(Date.now());
    const row = await ctx.db
      .query("recipe_import_counts")
      .withIndex("by_user_day", (q) => q.eq("user_id", user._id).eq("day", day))
      .first();
    const adds = row?.site_adds ?? 0;
    if (adds >= SITE_ADDS_PER_DAY) {
      throw new ConvexError({ code: "RATE_LIMITED", limit: SITE_ADDS_PER_DAY });
    }
    if (row) await ctx.db.patch(row._id, { site_adds: adds + 1 });
    else await ctx.db.insert("recipe_import_counts", { user_id: user._id, day, count: 0, site_adds: 1 });
    return { existing: null };
  },
});

/** Keeps a verified site. The same domain twice returns the row already there. */
export const insert = internalMutation({
  args: { homeId: v.id("homes"), domain: v.string(), name: v.string(), url: v.string() },
  handler: async (ctx, { homeId, domain, name, url }) => {
    const user = await requireUser(ctx);
    await requireHomeMember(ctx, homeId);
    const existing = await ctx.db
      .query("recipe_sites")
      .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("domain", domain))
      .first();
    if (existing) {
      return { _id: existing._id, domain: existing.domain, name: existing.name, url: existing.start_url };
    }
    const count = (
      await ctx.db
        .query("recipe_sites")
        .withIndex("by_home", (q) => q.eq("home_id", homeId))
        .take(SITES_PER_HOUSE)
    ).length;
    if (count >= SITES_PER_HOUSE) {
      throw new ConvexError({ code: "SITE_LIMIT", limit: SITES_PER_HOUSE });
    }
    const id = await ctx.db.insert("recipe_sites", {
      home_id: homeId,
      domain,
      name,
      start_url: url,
      added_by: user._id,
      created: Date.now(),
    });
    return { _id: id, domain, name, url };
  },
});

/**
 * Adds a recipe site to the house, once the server has seen that it carries
 * recipes: the page itself has a schema.org Recipe (JSON-LD or microdata),
 * or one of up to three recipe-looking links on it does, all within ten
 * seconds. A suggested site is added without fetching. Free (no Plus).
 * Returns `{ _id, domain, name, url }`; a domain the house already has
 * returns that row.
 */
export const add = action({
  args: { homeId: v.id("homes"), url: v.string() },
  returns: siteShape,
  handler: async (
    ctx,
    { homeId, url },
  ): Promise<{ _id: Id<"recipe_sites">; domain: string; name: string; url: string }> => {
    const parsed = parseSiteUrl(url);
    if (!parsed) throw new ConvexError({ code: "SITE_INVALID" });
    const domain = siteHost(parsed.hostname);
    if (!domain.includes(".")) throw new ConvexError({ code: "SITE_INVALID" });
    const blocked = blockedDomains();
    if (isBlocked(domain, blocked)) throw new ConvexError({ code: "SITE_BLOCKED" });

    const started: { existing: { _id: Id<"recipe_sites">; domain: string; name: string; url: string } | null } =
      await ctx.runMutation(internal.recipeSites.begin, { homeId, domain });
    if (started.existing) return started.existing;

    const known = suggestedSite(domain);
    if (known) {
      return await ctx.runMutation(internal.recipeSites.insert, {
        homeId,
        domain,
        name: known.name,
        url: known.url,
      });
    }

    const verified: { domain: string; name: string; url: string } = await ctx.runAction(
      internal.recipeSitesNode.verify,
      { url: parsed.toString(), domain },
    );
    // A redirect may land on another site (a short link): that one is what
    // the browser will show, so it is the one checked and kept.
    if (isBlocked(verified.domain, blocked)) {
      throw new ConvexError({ code: "SITE_BLOCKED" });
    }
    return await ctx.runMutation(internal.recipeSites.insert, { homeId, ...verified });
  },
});
