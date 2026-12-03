// Landlord links: a read-only web page of chosen problems, for someone outside
// the house (the landlord, the agent, the insurer). Served by http.ts at
// `/p/<token>` on the public host (nestzone.walhallaa.com, see http.ts for the
// tunnel rule it needs).
//
// Like an invite (lib/invites.ts): the token is shown once, only its SHA-256
// is stored, it expires (30 days by default, 90 at most), and a revoke pulls
// `expires_at` down to now. 128 random bits: a link that shows photos of the
// inside of a home is not one to guess.
//
// What the page shows: each chosen problem's title, details, where, how bad,
// its status, when it was reported, its photos and its timeline (status moves,
// the visit, comments with their photos, each author by first name only). Not
// the house's chat, not anybody's email or phone, and money only when the
// link was made with `includeCosts`. A photo under a report is left out
// (`report_holds`), whoever reported it. A problem deleted since, or moved out
// of the house, simply is not there.
//
// Plus (`issues`) to make one; listing and revoking stay free.

import { v } from "convex/values";
import { internalMutation, internalQuery, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { hashToken } from "./lib/invites";
import { clean, invalid } from "./lib/houseRecords";
import { firstName } from "./lib/liveActivity";
import { houseOffset } from "./lib/away";
import { pageSystemBody, type SharePage } from "./lib/landlordPage";

const DAY_MS = 24 * 60 * 60 * 1000;
const DEFAULT_DAYS = 30;
const MAX_DAYS = 90;
const MAX_ISSUES = 20;
/** Live links a house keeps; making one past this revokes the oldest. */
const LIVE_SHARES = 20;
/** Timeline entries one problem shows on the page. */
const PAGE_ENTRIES = 100;
/** Distinct photo files one page checks for report holds (one read each). */
const MAX_PAGE_FILES = 300;

/** 16 random bytes, base64url without padding: 22 characters. */
function newShareToken(): string {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function shareLinkBase(): string {
  const base = process.env.SHARE_LINK_BASE ?? "https://nestzone.walhallaa.com/p";
  return base.replace(/\/+$/, "");
}

/**
 * Makes a link. Returns the token once (with the URL to share); only its hash
 * is kept. Every problem must be this house's and still open.
 */
export const create = mutation({
  args: {
    homeId: v.id("homes"),
    issueIds: v.array(v.id("issues")),
    includeCosts: v.optional(v.boolean()),
    note: v.optional(v.string()),
    /** 1 to 90; 30 when absent. */
    days: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "issues");
    const ids = [...new Set(args.issueIds)];
    if (ids.length === 0) throw invalid("Pick at least one problem");
    if (ids.length > MAX_ISSUES) throw invalid(`At most ${MAX_ISSUES} problems in one link`);
    const issues = await Promise.all(ids.map((id) => ctx.db.get(id)));
    for (const issue of issues) {
      if (!issue || issue.home_id !== home._id) throw invalid("That problem isn't in this home");
      if (!issue.is_open) throw invalid("Only open problems can be shared");
    }
    const days = args.days === undefined ? DEFAULT_DAYS : Math.round(args.days);
    if (!Number.isFinite(days) || days < 1 || days > MAX_DAYS) throw invalid(`A link lasts 1 to ${MAX_DAYS} days`);

    const now = Date.now();
    // The cap: the oldest live links are revoked first.
    const live = await ctx.db
      .query("issue_shares")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).gt("expires_at", now))
      .take(200);
    const excess = live.length + 1 - LIVE_SHARES;
    if (excess > 0) {
      const oldest = live.slice().sort((a, b) => a.created - b.created).slice(0, excess);
      await Promise.all(oldest.map((s) => ctx.db.patch(s._id, { revoked_at: now, expires_at: now })));
    }

    const token = newShareToken();
    const expiresAt = now + days * DAY_MS;
    const id = await ctx.db.insert("issue_shares", {
      home_id: home._id,
      token: await hashToken(token),
      created_by: user._id,
      issue_ids: ids,
      include_costs: args.includeCosts ?? false,
      note: clean(args.note, 300),
      created: now,
      expires_at: expiresAt,
    });
    return { id, token, url: `${shareLinkBase()}/${token}`, expires_at: expiresAt };
  },
});

/** The house's links that still work, newest first, with their problems' titles. Live. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const now = Date.now();
    const rows = await ctx.db
      .query("issue_shares")
      .withIndex("by_home", (q) => q.eq("home_id", homeId).gt("expires_at", now))
      .take(100);
    const out = await Promise.all(
      rows.map(async (s) => {
        const issues = await Promise.all(s.issue_ids.map((id) => ctx.db.get(id)));
        return {
          _id: s._id,
          created: s.created,
          created_by: s.created_by,
          expires_at: s.expires_at,
          include_costs: s.include_costs,
          note: s.note ?? null,
          issues: issues
            .filter((i) => i !== null && i.home_id === homeId)
            .map((i) => ({ _id: i!._id, title: i!.title ?? "", status: i!.status })),
        };
      }),
    );
    return out.sort((a, b) => b.created - a.created);
  },
});

/** Revokes a link at once. Free; any member may. */
export const revoke = mutation({
  args: { id: v.id("issue_shares") },
  handler: async (ctx, { id }) => {
    const share = await ctx.db.get(id);
    if (!share) return { ok: true };
    await requireDocHome(ctx, share, "Link");
    if (share.revoked_at !== undefined) return { ok: true };
    const now = Date.now();
    await ctx.db.patch(id, { revoked_at: now, expires_at: Math.min(share.expires_at, now) });
    return { ok: true };
  },
});

/**
 * The page's data for a token's hash, or null when it does not exist, was
 * revoked or has expired (the page then says only that). For http.ts.
 */
export const page = internalQuery({
  args: { hash: v.string() },
  handler: async (ctx, { hash }): Promise<SharePage | null> => {
    const share = await ctx.db
      .query("issue_shares")
      .withIndex("by_token", (q) => q.eq("token", hash))
      .first();
    const now = Date.now();
    if (!share || share.revoked_at !== undefined || share.expires_at <= now) return null;
    const home = await ctx.db.get(share.home_id);
    if (!home) return null;

    const names = new Map<string, string>();
    const nameOf = async (id: Id<"users"> | undefined) => {
      if (!id) return null;
      if (!names.has(id)) {
        const u = await ctx.db.get(id);
        names.set(id, firstName(u?.name) || "Someone");
      }
      return names.get(id) ?? null;
    };

    // Everything first, then one lookup per distinct file for the report
    // holds (in parallel, capped), so a page of twenty problems with a
    // hundred entries each stays well inside a query's read limits.
    const loaded: {
      issue: Doc<"issues">;
      entries: Doc<"issue_comments">[];
      visit: Doc<"events"> | null;
    }[] = [];
    for (const id of share.issue_ids) {
      const issue = await ctx.db.get(id);
      if (!issue || issue.home_id !== share.home_id) continue;
      const [newest, visit] = await Promise.all([
        // The newest entries, shown oldest first.
        ctx.db
          .query("issue_comments")
          .withIndex("by_issue", (q) => q.eq("issue_id", id))
          .order("desc")
          .take(PAGE_ENTRIES),
        issue.event_id ? ctx.db.get(issue.event_id) : Promise.resolve(null),
      ]);
      loaded.push({ issue, entries: newest.reverse(), visit });
    }
    const files = new Set<Id<"_storage">>();
    const addPair = (photos: Id<"_storage">[] = [], thumbs: Id<"_storage">[] = []) => {
      photos.forEach((id, i) => {
        files.add(id);
        if (thumbs[i]) files.add(thumbs[i]);
      });
    };
    for (const { issue, entries } of loaded) {
      addPair(issue.photos, issue.photo_thumbs);
      for (const e of entries) addPair(e.photos, e.photo_thumbs);
    }
    // Past the cap a photo is left off the page rather than shown unchecked.
    const checked = [...files].slice(0, MAX_PAGE_FILES);
    const holds = await Promise.all(
      checked.map((id) =>
        ctx.db
          .query("report_holds")
          .withIndex("by_storage", (q) => q.eq("storage_id", id))
          .first(),
      ),
    );
    const clear = new Set(checked.filter((_, i) => holds[i] === null));
    /** Photo URLs (thumbnail, full), minus any a report holds or that has gone. */
    const pictures = async (photos: Id<"_storage">[] = [], thumbs: Id<"_storage">[] = []) => {
      const out: { thumb: string; full: string }[] = [];
      for (let i = 0; i < photos.length; i++) {
        const id = photos[i];
        const thumb = thumbs[i] ?? id;
        if (!clear.has(id) || !clear.has(thumb)) continue;
        const [full, small] = await Promise.all([ctx.storage.getUrl(id), ctx.storage.getUrl(thumb)]);
        if (full) out.push({ full, thumb: small ?? full });
      }
      return out;
    };

    const issues: SharePage["issues"] = [];
    for (const { issue, entries, visit } of loaded) {
      const id = issue._id;
      let costs: SharePage["issues"][number]["costs"] = null;
      if (share.include_costs) {
        const expenses = await ctx.db
          .query("expenses")
          .withIndex("by_issue", (q) => q.eq("issue_id", id))
          .take(100);
        const spent = new Map<string, number>();
        for (const e of expenses) {
          if (e.home_id !== share.home_id) continue;
          spent.set(e.currency, (spent.get(e.currency) ?? 0) + e.amount);
        }
        costs = {
          estimate:
            issue.cost_estimate !== undefined && issue.currency
              ? { amount: issue.cost_estimate, currency: issue.currency }
              : null,
          spent: [...spent.entries()].map(([currency, amount]) => ({ currency, amount })),
        };
      }
      const timeline: SharePage["issues"][number]["timeline"] = [];
      for (const e of entries) {
        const body =
          e.body && e.kind === "system" ? pageSystemBody(e.body, await nameOf(e.assignee_id)) : e.body;
        timeline.push({
          kind: e.kind,
          author: await nameOf(e.author_id),
          body: body ?? null,
          from: e.from_status ?? null,
          to: e.to_status ?? null,
          at: e.created,
          photos: await pictures(e.photos, e.photo_thumbs),
        });
      }
      issues.push({
        title: issue.title ?? "",
        details: issue.details ?? null,
        area: issue.area,
        category: issue.category,
        severity: issue.severity,
        status: issue.status,
        reported_at: issue.created ?? issue._creationTime,
        due_by: issue.due_by ?? null,
        resolved_at: issue.resolved_at ?? null,
        visit:
          visit && visit.home_id === share.home_id
            ? { starts_at: visit.starts_at, ends_at: visit.ends_at }
            : null,
        photos: await pictures(issue.photos, issue.photo_thumbs),
        timeline,
        costs,
      });
    }
    return {
      home: home.name?.trim() || "A home on NestZone",
      tz: await houseOffset(ctx, share.home_id),
      note: share.note ?? null,
      expires_at: share.expires_at,
      generated_at: now,
      issues,
    };
  },
});

/** Daily (crons.ts): links that ended more than a day ago. Chains while there is more. */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const old = await ctx.db
      .query("issue_shares")
      .withIndex("by_expires", (q) => q.lt("expires_at", Date.now() - DAY_MS))
      .take(200);
    await Promise.all(old.map((s) => ctx.db.delete(s._id)));
    if (old.length === 200) await ctx.scheduler.runAfter(0, internal.issueShares.sweep, {});
    return { deleted: old.length };
  },
});

