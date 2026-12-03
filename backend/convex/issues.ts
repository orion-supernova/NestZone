// House problems.
//
// Everything in a shared home that is broken, and what the household is doing
// about it. This is deliberately not a second task list. A chore is a thing to
// *do* and it is finished the moment somebody does it; a problem is a thing that
// is *wrong*. It can outlive three attempts to fix it, it costs money, it needs
// parts, somebody has to be called, and — the part no task list can express —
// the same one comes back next winter. So it keeps its own state machine, its
// own history, and links out to the modules that already own the work rather
// than copying any of it:
//
//   the chore     -> tasks.issue_id
//   the visit     -> issues.event_id
//   the parts     -> shopping_items.issue_id
//   what it cost  -> expenses.issue_id
//
// Two reads serve the whole module and both are bounded by something a person
// has to act on to grow — what is still open, plus a window of what was fixed —
// rather than by the household's history. `byHome` is one query and not three
// on purpose: the counters, the charts and the rows under them are computed from
// the same read, so a badge saying "2 urgent" can never sit above three urgent
// rows. It is the same bargain `events:detail` and `finance:summary` make.

import {
  query,
  mutation,
  internalQuery,
  internalMutation,
  internalAction,
} from "./_generated/server";
import { v } from "convex/values";
import { Doc, Id } from "./_generated/dataModel";
import { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { discardIssuePhotos, requireMembers } from "./lib/relations";
import { outstandingNames } from "./lib/pending";
import { anyHomeAllows, proAllows, proEnforced, proRequired, requirePro } from "./lib/pro";
import { noteGrowth } from "./lib/companion";
import { discardFile } from "./lib/moderation";
import { claimFiles, claimNewFile } from "./lib/files";
import { coerceCurrency, insertChore, priorityFor, requireHouseRow } from "./lib/houseRecords";
import { shoppingChanged } from "./lib/liveNudge";

// ---------------------------------------------------------------------------
// Vocabulary
//
// Repeated from the schema rather than imported, exactly as `finance.ts` repeats
// its category union: these are argument validators, and a schema field
// validator is not one.

const issueStatus = v.union(
  v.literal("reported"),
  v.literal("acknowledged"),
  v.literal("scheduled"),
  v.literal("inProgress"),
  v.literal("blocked"),
  v.literal("fixed"),
  v.literal("wontFix"),
);

const issueSeverity = v.union(
  v.literal("cosmetic"),
  v.literal("minor"),
  v.literal("major"),
  v.literal("urgent"),
);

const issueArea = v.union(
  v.literal("kitchen"),
  v.literal("bathroom"),
  v.literal("bedroom"),
  v.literal("living"),
  v.literal("hallway"),
  v.literal("laundry"),
  v.literal("garage"),
  v.literal("garden"),
  v.literal("balcony"),
  v.literal("basement"),
  v.literal("roof"),
  v.literal("exterior"),
  v.literal("whole"),
  v.literal("other"),
);

const issueCategory = v.union(
  v.literal("plumbing"),
  v.literal("electrical"),
  v.literal("heating"),
  v.literal("appliance"),
  v.literal("furniture"),
  v.literal("structural"),
  v.literal("internet"),
  v.literal("pest"),
  v.literal("damp"),
  v.literal("safety"),
  v.literal("cosmetic"),
  v.literal("other"),
);

const shoppingCategory = v.union(
  v.literal("groceries"),
  v.literal("household"),
  v.literal("cleaning"),
  v.literal("other"),
);

type Status =
  | "reported"
  | "acknowledged"
  | "scheduled"
  | "inProgress"
  | "blocked"
  | "fixed"
  | "wontFix";
type Severity = "cosmetic" | "minor" | "major" | "urgent";
type Issue = Doc<"issues">;

// ---------------------------------------------------------------------------
// Constants

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * How many settled problems the module carries back with it.
 *
 * Same bargain as `tasks:listByHome` and `shopping:listByHome`, and for the same
 * reason: fixing something does not remove the row, it flips a flag, so a
 * household that uses this accumulates fixed problems forever. Two hundred is
 * well past where anybody scrolls their own repair history, and it is also
 * exactly the window every figure on the History face is computed over — so the
 * list and the statistics above it agree by construction.
 */
const CLOSED_WINDOW = 200;

/** Pictures per problem. Past this the detail sheet stops being readable. */
const MAX_PHOTOS = 6;

/**
 * Pictures on one comment: an "after" shot and a close-up, not an album.
 * `purgeHomeBatch` (lib/relations.ts) sizes its batch on this.
 */
const MAX_COMMENT_PHOTOS = 4;

/** Parts that can be sent to the shopping list in one go. */
const MAX_PARTS = 40;

/** A comment, not an essay. Long enough for what actually happened. */
const MAX_COMMENT = 2000;

/** Longest a text field on a problem may be. */
const MAX_TEXT = 4000;

/**
 * The largest estimate this will hold, in minor units — the same ceiling
 * `finance.ts` puts on the ledger, for the same reason: `v.number()` is float64
 * and integer arithmetic over it stops being exact past 2^53.
 */
const MAX_MINOR_UNITS = 1_000_000_000_000;

/** Months of repair spend the History face totals. */
const SPEND_LOOKBACK_MONTHS = 12;

/**
 * How long a problem may sit untouched before the sweep says something.
 *
 * Long enough that a weekend counts as nothing happening rather than as
 * neglect, short enough that a leak nobody chased does not quietly become
 * furniture.
 */
const STALE_DAYS = 7;

/**
 * How far back the sweep still looks for a problem nobody has been told about.
 *
 * The nudge is recorded against `<last_activity_at>:stale`, so a problem that
 * has been announced once is never announced again until somebody touches it —
 * which means looking further back than this only ever re-reads problems that
 * have already had their nudge. The window exists for the other case: a stretch
 * where the cron did not run.
 */
const STALE_SWEEP_DAYS = 90;

/** How many problems one sweep will announce, so a bad day cannot fan out. */
const MAX_NUDGES = 60;

// ---------------------------------------------------------------------------
// Status

/** Whether a problem in this state is still outstanding. */
function isOpenStatus(status: Status): boolean {
  return status !== "fixed" && status !== "wontFix";
}

/**
 * How far along a status is, for sorting and for the stepper the client draws.
 *
 * `blocked` deliberately shares a rank with `inProgress`: being stuck on a part
 * is not progress, but it is not a step backwards either, and a household that
 * sees "blocked" sort below "reported" reads it as the problem having been
 * forgotten.
 */
function statusRank(status: Status): number {
  switch (status) {
    case "reported":
      return 0;
    case "acknowledged":
      return 1;
    case "scheduled":
      return 2;
    case "inProgress":
      return 3;
    case "blocked":
      return 3;
    case "fixed":
      return 4;
    case "wontFix":
      return 4;
  }
}

function severityRank(severity: Severity): number {
  switch (severity) {
    case "cosmetic":
      return 0;
    case "minor":
      return 1;
    case "major":
      return 2;
    case "urgent":
      return 3;
  }
}

// ---------------------------------------------------------------------------
// Text and numbers

function clean(value: string | undefined, limit = MAX_TEXT): string | undefined {
  const trimmed = value?.trim();
  return trimmed ? trimmed.slice(0, limit) : undefined;
}

/** Rejects anything that is not a whole, positive, representable amount. */
function requireEstimate(amount: number): number {
  if (!Number.isFinite(amount) || Math.round(amount) !== amount) {
    throw new Error("An estimate has to be a whole number of cents");
  }
  if (amount <= 0) throw new Error("An estimate has to be more than zero");
  if (amount > MAX_MINOR_UNITS) throw new Error("That estimate is too large");
  return amount;
}

/**
 * Turns `_storage` ids into something the client can load *and* delete.
 *
 * Both halves, deliberately. Resolved URLs alone would mean the phone had to
 * work an id back out of a URL in order to remove a picture — and a signed
 * storage URL is not required to contain one, so that guess would delete the
 * wrong photo or none at all. A file that has gone is dropped instead of
 * becoming a broken image.
 */
async function photoRefs(
  ctx: { storage: { getUrl: (id: Id<"_storage">) => Promise<string | null> } },
  ids: Id<"_storage">[] | undefined,
): Promise<{ id: Id<"_storage">; url: string }[]> {
  if (!ids?.length) return [];
  const urls = await Promise.all(ids.map((id) => ctx.storage.getUrl(id)));
  return ids.flatMap((id, index) =>
    urls[index] === null ? [] : [{ id, url: urls[index] as string }],
  );
}

/**
 * A comment's photos as the client draws and deletes them: the id, the full
 * picture's URL and the thumbnail's (the picture again when there is none). A
 * file that has gone is dropped.
 */
async function commentPhotoRefs(
  ctx: { storage: { getUrl: (id: Id<"_storage">) => Promise<string | null> } },
  entry: Doc<"issue_comments">,
): Promise<{ id: Id<"_storage">; url: string; thumb_url: string }[]> {
  const photos = entry.photos ?? [];
  if (photos.length === 0) return [];
  const thumbs = entry.photo_thumbs ?? [];
  const [full, small] = await Promise.all([
    Promise.all(photos.map((id) => ctx.storage.getUrl(id))),
    Promise.all(photos.map((id, i) => ctx.storage.getUrl(thumbs[i] ?? id))),
  ]);
  return photos.flatMap((id, i) => {
    const url = full[i];
    if (url === null) return [];
    return [{ id, url, thumb_url: small[i] ?? url }];
  });
}

// ---------------------------------------------------------------------------
// The timeline
//
// Every entry is written through here, so a problem's history is a complete
// account of it rather than whatever each mutation remembered to log. The
// insert also stamps `last_activity_at`, which is what makes "nobody has touched
// this in a week" answerable — and what retires the stale nudge, since the key
// carries the activity time it was sent for.

type EntryKind = "comment" | "status" | "link" | "system";

async function record(
  ctx: MutationCtx,
  issue: Issue,
  entry: {
    kind: EntryKind;
    author?: Id<"users">;
    body?: string;
    from?: Status;
    to?: Status;
    photos?: Id<"_storage">[];
    thumbs?: Id<"_storage">[];
    /** On an "Assigned to …" entry: who, so a page can name them its own way. */
    assignee?: Id<"users">;
  },
  patch: Record<string, unknown> = {},
): Promise<void> {
  const now = Date.now();
  await ctx.db.insert("issue_comments", {
    issue_id: issue._id,
    home_id: issue.home_id,
    author_id: entry.author,
    kind: entry.kind,
    body: entry.body,
    from_status: entry.from,
    to_status: entry.to,
    ...(entry.photos?.length ? { photos: entry.photos, photo_thumbs: entry.thumbs } : {}),
    ...(entry.assignee ? { assignee_id: entry.assignee } : {}),
    created: now,
  });
  // Re-read rather than trust the caller's copy. `update` patches `due_by` and
  // `reminded` before calling this, so pruning against the document it loaded
  // would put back the very key that patch had just retired — a stale nudge key
  // that can never match anything again, resurrected on every edit.
  const fresh = (await ctx.db.get(issue._id)) ?? issue;
  await ctx.db.patch(issue._id, {
    ...patch,
    last_activity_at: now,
    // Any activity opens a new quiet stretch, so the nudge sent for the last
    // one stops counting and the next one is free to fire on its own account.
    // Exactly how paying a bill retires its reminders.
    reminded: prunedReminded(fresh.reminded, fresh.due_by),
    updated: now,
  });
}

/**
 * Drops the nudge keys that no longer apply.
 *
 * The overdue key is keyed by the due date, so moving the date retires it; the
 * stale key is keyed by the activity time, so any activity retires it — and
 * since this is called from `record`, which is what *causes* activity, the
 * stale key never survives a write. What is kept is the overdue key for the
 * date still standing.
 */
function prunedReminded(
  reminded: string[] | undefined,
  dueBy: number | undefined,
): string[] {
  if (!reminded?.length) return [];
  const keep = dueBy === undefined ? null : `${dueBy}:overdue`;
  return keep === null ? [] : reminded.filter((key) => key === keep);
}

// ---------------------------------------------------------------------------
// Reads

/**
 * The whole module, in one subscription.
 *
 * Rows and aggregates together, and deliberately so: the board's counters, the
 * room grid, the severity split and the list under them are all derived from
 * this one read, so none of them can contradict another. Three queries would be
 * three websocket subscriptions per open screen, three pushes on every comment,
 * and three chances for a badge to disagree with the list it sits over.
 *
 * Bounded by `by_home_open`: every outstanding problem, plus the `CLOSED_WINDOW`
 * most recently *reported* of the settled ones — every Convex index ends in
 * `_creationTime`, so that is the cheap bound, and the History face sorts what
 * comes back by when it was fixed. A fixed problem is a row that never goes
 * away on its own, so collecting them all would make this query slower every
 * month a household used it — the mistake `stats:forHome` and `events:detail`
 * were both rebuilt to stop making.
 */
export const byHome = query({
  args: { homeId: v.id("homes"), tzOffsetMinutes: v.optional(v.number()) },
  handler: async (ctx, { homeId, tzOffsetMinutes }) => {
    await requireHomeMember(ctx, homeId);
    const now = Date.now();
    const offset = tzOffsetMinutes ?? 0;

    const [open, closed, outstandingParts, recentSpend] = await Promise.all([
      ctx.db
        .query("issues")
        .withIndex("by_home_open", (q) => q.eq("home_id", homeId).eq("is_open", true))
        .collect(),
      ctx.db
        .query("issues")
        .withIndex("by_home_open", (q) => q.eq("home_id", homeId).eq("is_open", false))
        .order("desc")
        .take(CLOSED_WINDOW),
      // Parts still to buy, per problem.
      //
      // Free, in the sense that matters: this is the *outstanding* half of the
      // shopping list, which `lib/pending.ts` already reads for the Home tab
      // and which is bounded by what somebody has to buy rather than by what
      // the household has ever bought. Counting it here is what lets a row say
      // "2 parts still to get" without one indexed read per problem on screen.
      ctx.db
        .query("shopping_items")
        .withIndex("by_home_purchased", (q) =>
          q.eq("home_id", homeId).eq("is_purchased", false),
        )
        .collect(),
      // A year of repairs, and only a year. Bounded on the date rather than
      // collected whole, for the reason above — and a year is the window the
      // question is actually asked over ("what has this house cost us").
      ctx.db
        .query("expenses")
        .withIndex("by_home_spent", (q) =>
          q
            .eq("home_id", homeId)
            .gte("spent_at", now - SPEND_LOOKBACK_MONTHS * 30 * DAY_MS),
        )
        .collect(),
    ]);

    const rows = [...open, ...closed];

    // --- Per-problem rollups ------------------------------------------------
    const partsOpen = new Map<string, number>();
    for (const item of outstandingParts) {
      if (!item.issue_id) continue;
      partsOpen.set(item.issue_id, (partsOpen.get(item.issue_id) ?? 0) + 1);
    }

    const spentByIssue = new Map<string, { amount: number; currency: string }>();
    let repairYear = 0;
    let repairMonth = 0;
    let repairCurrency: string | null = null;
    const monthStart = startOfMonth(now, offset);
    for (const expense of recentSpend) {
      if (!expense.issue_id) continue;
      const previous = spentByIssue.get(expense.issue_id);
      // Per-problem sums are scoped to one currency, like every other sum in
      // this app: adding 500 lira to 20 euros is not a number, and no rate is
      // ever invented on a household's behalf. The first receipt sets it.
      if (!previous) {
        spentByIssue.set(expense.issue_id, {
          amount: expense.amount,
          currency: expense.currency,
        });
      } else if (previous.currency === expense.currency) {
        previous.amount += expense.amount;
      }
      // The year and month totals are scoped to one currency for the same
      // reason the per-problem ones are, and to the same currency the first
      // receipt was written in: adding 500 lira to 20 euros is not a number,
      // and no rate is ever invented on a household's behalf. A household that
      // pays for repairs in two currencies sees the figure for its main one.
      if (repairCurrency === null) repairCurrency = expense.currency;
      if (expense.currency !== repairCurrency) continue;
      repairYear += expense.amount;
      if (expense.spent_at >= monthStart) repairMonth += expense.amount;
    }

    // First photo only. The list draws one thumbnail per row, and resolving
    // every picture on every problem would be a storage read per photo on every
    // push — for pictures nothing on this screen is going to draw.
    const thumbnails = await Promise.all(
      rows.map((issue) => {
        // The board-sized copy where there is one, the full picture where there
        // is not. Reaching straight for `photos[0]` is what this screen used to
        // do, and it meant every row downloading a 2000-pixel photograph to
        // fill a 44-point square — once per device, for every problem in the
        // household. Older problems still take that path; new ones cost about a
        // tenth of it.
        const source = issue.photo_thumbs?.[0] ?? issue.photos?.[0];
        return source ? ctx.storage.getUrl(source) : null;
      }),
    );

    const issues = rows.map((issue, index) => ({
      ...issue,
      thumbnail_url: thumbnails[index],
      photo_count: issue.photos?.length ?? 0,
      /** Parts on the shopping list for this that nobody has bought yet. */
      parts_open: partsOpen.get(issue._id) ?? 0,
      /** What it has cost so far, in the currency its first receipt was in. */
      spent: spentByIssue.get(issue._id)?.amount ?? 0,
      spent_currency: spentByIssue.get(issue._id)?.currency ?? null,
      // Sent rather than left to the client so every screen ages a problem
      // against the same clock — the server's — instead of against a phone
      // whose own clock may be minutes out.
      age_days: Math.floor((now - (issue.created ?? issue._creationTime)) / DAY_MS),
    }));

    // --- Aggregates ---------------------------------------------------------
    const byStatus = new Map<string, number>();
    const bySeverity = new Map<string, number>();
    const byArea = new Map<string, number>();
    const byCategory = new Map<string, number>();
    const bump = (map: Map<string, number>, key: string) =>
      map.set(key, (map.get(key) ?? 0) + 1);

    let urgent = 0;
    let overdue = 0;
    let unassigned = 0;
    let oldestOpenAt: number | null = null;

    for (const issue of open) {
      bump(byStatus, issue.status);
      bump(bySeverity, issue.severity);
      bump(byArea, issue.area);
      bump(byCategory, issue.category);
      if (issue.severity === "urgent") urgent++;
      if (issue.due_by !== undefined && issue.due_by < now) overdue++;
      if (!issue.assigned_to) unassigned++;
      const reported = issue.created ?? issue._creationTime;
      if (oldestOpenAt === null || reported < oldestOpenAt) oldestOpenAt = reported;
    }

    // How long the household actually takes, over the settled window.
    //
    // Only problems that were *fixed* count. A `wontFix` was closed by a
    // decision rather than by work, and folding those in would make a household
    // that gave up on three things look fast.
    const fixed = closed.filter((i) => i.status === "fixed" && i.resolved_at !== undefined);
    const durations = fixed
      .map((i) => (i.resolved_at ?? 0) - (i.created ?? i._creationTime))
      .filter((ms) => ms >= 0)
      .sort((a, b) => a - b);
    const medianFixMs = durations.length
      ? durations[Math.floor(durations.length / 2)]
      : null;
    const fixedThisMonth = fixed.filter((i) => (i.resolved_at ?? 0) >= monthStart).length;

    // Where this house keeps going wrong.
    //
    // The one thing a list of problems cannot tell you by being read: that the
    // kitchen plumbing has now been fixed three times. Counted over everything
    // in the window, open and settled alike, because a fault that came back is
    // a fault that came back whatever state the latest report is in.
    const repeats = new Map<string, { area: string; category: string; count: number }>();
    for (const issue of rows) {
      const key = `${issue.area}|${issue.category}`;
      const entry = repeats.get(key);
      if (entry) entry.count++;
      else repeats.set(key, { area: issue.area, category: issue.category, count: 1 });
    }

    return {
      issues,
      summary: {
        open: open.length,
        closed: closed.length,
        urgent,
        overdue,
        unassigned,
        oldestOpenAt,
        fixedThisMonth,
        medianFixMs,
        repairSpentYear: repairYear,
        repairSpentMonth: repairMonth,
        repairCurrency,
        byStatus: [...byStatus.entries()].map(([status, count]) => ({ status, count })),
        bySeverity: [...bySeverity.entries()].map(([severity, count]) => ({
          severity,
          count,
        })),
        byArea: [...byArea.entries()]
          .map(([area, count]) => ({ area, count }))
          .sort((a, b) => b.count - a.count),
        byCategory: [...byCategory.entries()]
          .map(([category, count]) => ({ category, count }))
          .sort((a, b) => b.count - a.count),
        repeats: [...repeats.values()]
          .filter((r) => r.count > 1)
          .sort((a, b) => b.count - a.count)
          .slice(0, 6),
      },
    };
  },
});

/** Epoch-ms of local midnight on the 1st of the month `at` falls in. */
function startOfMonth(at: number, offsetMinutes: number): number {
  const local = new Date(at + offsetMinutes * 60_000);
  return (
    Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), 1) - offsetMinutes * 60_000
  );
}

/**
 * Everything hanging off one problem, in one subscription.
 *
 * The same argument `events:detail` makes: the timeline, the parts, the
 * receipts, the chore and the visit are five queries otherwise, five pushes on
 * every change, and five chances for the spend total to disagree with the list
 * under it. Rolled up here they are computed from one read.
 *
 * Every outward link is resolved *through* rather than trusted. A chore somebody
 * deleted, a visit that was cancelled, a receipt from a home this problem does
 * not belong to — each simply stops being shown, because the link was never an
 * owner. That is the same promise `expenses.event_id` makes, and it is why
 * closing a problem never has to reach into four other tables.
 */
export const detail = query({
  args: { id: v.id("issues") },
  handler: async (ctx, { id }) => {
    const issue = await ctx.db.get(id);
    if (!issue) return null;
    await requireDocHome(ctx, issue, "Problem");

    const [entries, parts, expenses, photos] = await Promise.all([
      ctx.db
        .query("issue_comments")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
      ctx.db
        .query("shopping_items")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
      ctx.db
        .query("expenses")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
      photoRefs(ctx, issue.photos),
    ]);

    const [task, event, history, asset, contact] = await Promise.all([
      issue.task_id ? ctx.db.get(issue.task_id) : Promise.resolve(null),
      issue.event_id ? ctx.db.get(issue.event_id) : Promise.resolve(null),
      // What has gone wrong here before.
      //
      // Read from the settled bucket only: the point is "this has been fixed
      // twice already", and the other open problems are on the same screen
      // anyway. Bounded by the same window the module's list uses, so the
      // history a problem claims is history the household can actually go and
      // look at.
      ctx.db
        .query("issues")
        .withIndex("by_home_open", (q) =>
          q.eq("home_id", issue.home_id).eq("is_open", false),
        )
        .order("desc")
        .take(CLOSED_WINDOW),
      issue.asset_id ? ctx.db.get(issue.asset_id) : Promise.resolve(null),
      issue.contact_id ? ctx.db.get(issue.contact_id) : Promise.resolve(null),
    ]);

    const currency = issue.currency ?? expenses[0]?.currency ?? null;
    const spent = expenses
      .filter((e) => currency === null || e.currency === currency)
      .reduce((total, e) => total + e.amount, 0);

    return {
      issue: {
        ...issue,
        photo_refs: photos,
        photo_count: photos.length,
      },
      timeline: (
        await Promise.all(
          entries.map(async (entry) => ({
            _id: entry._id,
            kind: entry.kind,
            author_id: entry.author_id ?? null,
            body: entry.body ?? null,
            from_status: entry.from_status ?? null,
            to_status: entry.to_status ?? null,
            created: entry.created,
            // Additive (2.1.0): a comment's photos, each with its thumbnail.
            // Empty for every entry without any.
            photo_refs: await commentPhotoRefs(ctx, entry),
          })),
        )
      ).sort((a, b) => a.created - b.created),
      parts: parts
        .map((item) => ({
          _id: item._id,
          name: item.name ?? "",
          is_purchased: item.is_purchased ?? false,
          category: item.category ?? "other",
        }))
        .sort(
          (a, b) =>
            Number(a.is_purchased) - Number(b.is_purchased) ||
            a.name.localeCompare(b.name),
        ),
      parts_total: parts.length,
      parts_purchased: parts.filter((p) => p.is_purchased).length,
      expenses: expenses
        .map((e) => ({
          _id: e._id,
          title: e.title ?? "",
          amount: e.amount,
          currency: e.currency,
          category: e.category ?? "other",
          paid_by: e.paid_by,
          spent_at: e.spent_at,
        }))
        .sort((a, b) => b.spent_at - a.spent_at),
      currency,
      spent,
      /** The chore, if there is one and it still exists. */
      task:
        task && task.home_id === issue.home_id
          ? {
              _id: task._id,
              title: task.title ?? "",
              is_completed: task.is_completed ?? false,
              assigned_to: task.assigned_to ?? null,
              due_date: task.due_date ?? null,
            }
          : null,
      /** The visit, if there is one and it still exists. */
      event:
        event && event.home_id === issue.home_id
          ? {
              _id: event._id,
              title: event.title ?? "",
              starts_at: event.starts_at,
              ends_at: event.ends_at,
              location: event.location ?? null,
            }
          : null,
      /** The appliance it is about (2.1.0), if it still exists here. */
      asset:
        asset && asset.home_id === issue.home_id
          ? {
              _id: asset._id,
              name: asset.name,
              kind: asset.kind,
              brand: asset.brand ?? null,
              model: asset.model ?? null,
              warranty_until: asset.warranty_until ?? null,
            }
          : null,
      /** Who is coming to fix it (2.1.0), if they are still in the book. */
      contact:
        contact && contact.home_id === issue.home_id
          ? {
              _id: contact._id,
              name: contact.name,
              role: contact.role,
              phone: contact.phone ?? null,
              email: contact.email ?? null,
            }
          : null,
      /** Times this exact fault has been settled before, newest first. */
      previously: history
        .filter(
          (h) =>
            h._id !== issue._id &&
            h.area === issue.area &&
            h.category === issue.category,
        )
        .slice(0, 5)
        .map((h) => ({
          _id: h._id,
          title: h.title ?? "",
          status: h.status,
          resolved_at: h.resolved_at ?? null,
          resolution: h.resolution ?? null,
        })),
    };
  },
});

// ---------------------------------------------------------------------------
// Writing a problem

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    details: v.optional(v.string()),
    area: issueArea,
    category: issueCategory,
    severity: issueSeverity,
    assignedTo: v.optional(v.id("users")),
    dueBy: v.optional(v.number()),
    costEstimate: v.optional(v.number()),
    currency: v.optional(v.string()),
    vendorName: v.optional(v.string()),
    vendorPhone: v.optional(v.string()),
    vendorUrl: v.optional(v.string()),
    warrantyUntil: v.optional(v.number()),
    photos: v.optional(v.array(v.id("_storage"))),
    photoThumbs: v.optional(v.array(v.id("_storage"))),
    /** The appliance or fixture it is about (assets.ts, 2.1.0). */
    assetId: v.optional(v.id("home_assets")),
    /** Who is coming to fix it (contacts.ts, 2.1.0). */
    contactId: v.optional(v.id("home_contacts")),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    // House problems are Plus (lib/pro.ts). Reading, deleting and ticking a
    // linked chore stay free; filing and working one are not.
    await requirePro(ctx, home, "issues");
    if (args.assetId) await requireHouseRow(ctx, "home_assets", args.assetId, home._id);
    if (args.contactId) await requireHouseRow(ctx, "home_contacts", args.contactId, home._id);

    const title = clean(args.title, 200);
    if (!title) throw new Error("Say what is wrong");
    if (args.assignedTo) {
      await requireMembers(ctx, home, [args.assignedTo], "Problem");
    }
    // Only files this house uploaded (lib/files.ts): a storage id read off
    // another house's signed URL is refused, or deleting this problem would
    // delete their photo.
    const photos = args.photos?.slice(0, MAX_PHOTOS);
    const photoThumbs = args.photoThumbs?.slice(0, MAX_PHOTOS);
    await claimFiles(ctx, photos ?? [], { homeId: home._id, userId: user._id, kind: "issue_photo" });
    await claimFiles(ctx, photoThumbs ?? [], { homeId: home._id, userId: user._id, kind: "issue_thumb" });

    const now = Date.now();
    const id = await ctx.db.insert("issues", {
      home_id: args.homeId,
      title,
      details: clean(args.details),
      area: args.area,
      category: args.category,
      severity: args.severity,
      status: "reported",
      is_open: true,
      reported_by: user._id,
      assigned_to: args.assignedTo,
      photos,
      photo_thumbs: photoThumbs,
      photo_uploaders: photos?.length ? photos.map(() => user._id) : undefined,
      due_by: args.dueBy,
      cost_estimate:
        args.costEstimate === undefined ? undefined : requireEstimate(args.costEstimate),
      currency: coerceCurrency(args.currency),
      vendor_name: clean(args.vendorName, 120),
      vendor_phone: clean(args.vendorPhone, 40),
      vendor_url: clean(args.vendorUrl, 500),
      warranty_until: args.warrantyUntil,
      asset_id: args.assetId,
      contact_id: args.contactId,
      // Whoever reports it is by definition affected by it, so the count starts
      // at one rather than at nought. A "+1" control that reads 0 next to the
      // person who just filed the report is a control that has to be explained.
      me_too: [user._id],
      last_activity_at: now,
      reminded: [],
      created: now,
      updated: now,
    });

    // Scheduled, never awaited: a mutation must not block on APNs, and a push
    // that fails must not roll the report back.
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: args.homeId,
      actor: user._id,
      title:
        args.severity === "urgent"
          ? "Something urgent needs fixing"
          : user.name
            ? `${user.name} reported a problem`
            : "New house problem",
      body: title,
      category: "issues",
      topic: "issues.new",
      link: `issue:${id}`,
    });

    // Deliberately no second push for the assignee.
    //
    // `notifyHome` excludes only the actor, so a report filed *and* handed to
    // somebody would reach that person twice for one event — which is how an
    // app gets muted. The household-wide fact is the one that matters when
    // something breaks; `issues:assign` carries the personal nudge for every
    // handoff after this one.

    return id;
  },
});

export const update = mutation({
  args: {
    id: v.id("issues"),
    title: v.optional(v.string()),
    details: v.optional(v.string()),
    area: v.optional(issueArea),
    category: v.optional(issueCategory),
    severity: v.optional(issueSeverity),
    /** `null` clears the date; absent leaves it alone. */
    dueBy: v.optional(v.union(v.number(), v.null())),
    /** `null` clears the estimate; absent leaves it alone. */
    costEstimate: v.optional(v.union(v.number(), v.null())),
    currency: v.optional(v.string()),
    vendorName: v.optional(v.string()),
    vendorPhone: v.optional(v.string()),
    vendorUrl: v.optional(v.string()),
    warrantyUntil: v.optional(v.union(v.number(), v.null())),
    /** `null` detaches the asset; absent leaves it (2.1.0). */
    assetId: v.optional(v.union(v.id("home_assets"), v.null())),
    /** `null` detaches the contact; absent leaves it (2.1.0). */
    contactId: v.optional(v.union(v.id("home_contacts"), v.null())),
  },
  handler: async (ctx, { id, ...fields }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");
    if (fields.assetId) await requireHouseRow(ctx, "home_assets", fields.assetId, home._id);
    if (fields.contactId) await requireHouseRow(ctx, "home_contacts", fields.contactId, home._id);

    const title = fields.title === undefined ? issue.title : clean(fields.title, 200);
    if (fields.title !== undefined && !title) throw new Error("Say what is wrong");

    const dueBy =
      fields.dueBy === undefined ? issue.due_by : (fields.dueBy ?? undefined);

    await ctx.db.patch(id, {
      title,
      details:
        fields.details === undefined ? issue.details : clean(fields.details),
      area: fields.area ?? issue.area,
      category: fields.category ?? issue.category,
      severity: fields.severity ?? issue.severity,
      due_by: dueBy,
      cost_estimate:
        fields.costEstimate === undefined
          ? issue.cost_estimate
          : fields.costEstimate === null
            ? undefined
            : requireEstimate(fields.costEstimate),
      currency:
        fields.currency === undefined ? issue.currency : (coerceCurrency(fields.currency) ?? issue.currency),
      vendor_name:
        fields.vendorName === undefined
          ? issue.vendor_name
          : clean(fields.vendorName, 120),
      vendor_phone:
        fields.vendorPhone === undefined
          ? issue.vendor_phone
          : clean(fields.vendorPhone, 40),
      vendor_url:
        fields.vendorUrl === undefined ? issue.vendor_url : clean(fields.vendorUrl, 500),
      warranty_until:
        fields.warrantyUntil === undefined
          ? issue.warranty_until
          : (fields.warrantyUntil ?? undefined),
      asset_id: fields.assetId === undefined ? issue.asset_id : (fields.assetId ?? undefined),
      contact_id: fields.contactId === undefined ? issue.contact_id : (fields.contactId ?? undefined),
      // Moving the date opens a new deadline, so the nudge sent for the old one
      // stops counting and the new one is free to fire.
      reminded:
        dueBy === issue.due_by
          ? issue.reminded
          : prunedReminded(issue.reminded, dueBy),
      updated: Date.now(),
    });

    // Getting worse is news; every other edit is bookkeeping and stays quiet.
    if (
      fields.severity &&
      severityRank(fields.severity) > severityRank(issue.severity) &&
      fields.severity === "urgent"
    ) {
      await record(ctx, issue, {
        kind: "system",
        author: user._id,
        body: "Raised to urgent",
      });
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: issue.home_id,
        actor: user._id,
        title: "A problem just got urgent",
        body: title ?? "A house problem",
        category: "issues",
        topic: "issues.updates",
        link: `issue:${id}`,
      });
    }

    return await ctx.db.get(id);
  },
});

/**
 * Moves a problem along, and writes the move into its history.
 *
 * The one mutation allowed to touch `status`, so `is_open` — which two indexes
 * and every count in the module depend on — cannot fall out of step with it.
 */
export const setStatus = mutation({
  args: {
    id: v.id("issues"),
    status: issueStatus,
    /** Why it is stuck, for `blocked`; what fixed it, for `fixed`. */
    note: v.optional(v.string()),
  },
  handler: async (ctx, { id, status, note }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");
    if (issue.status === status) return await ctx.db.get(id);

    const now = Date.now();
    const settled = !isOpenStatus(status);
    const text = clean(note, MAX_COMMENT);

    await record(
      ctx,
      issue,
      {
        kind: "status",
        author: user._id,
        body: text,
        from: issue.status,
        to: status,
      },
      {
        status,
        is_open: !settled,
        blocked_reason: status === "blocked" ? text : undefined,
        // Reopening a problem takes back *when* and *by whom* it was settled:
        // a row that says it is broken and also says who fixed it and when is
        // a row nobody can read, and it would go on counting toward the
        // household's time-to-fix figures for a repair that did not hold.
        //
        // *What* fixed it stays (2.1.0). "The plumber tightened the trap" is
        // exactly what the house needs when the leak comes back, which is
        // when it used to be erased; the client draws it as "Last time" on
        // an open problem. Fixing it again replaces it (with the new note, or
        // with none).
        // A fix without a note clears it: an older note is not this fix's.
        resolution: status === "fixed" ? text : issue.resolution,
        resolved_at: settled ? now : undefined,
        resolved_by: settled ? user._id : undefined,
      },
    );

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: issue.home_id,
      actor: user._id,
      title:
        status === "fixed"
          ? "Fixed"
          : status === "blocked"
            ? "A repair is stuck"
            : "A problem moved on",
      body:
        status === "fixed" && user.name
          ? `${user.name} fixed ${issue.title ?? "a house problem"}`
          : (issue.title ?? "A house problem"),
      category: "issues",
      topic: "issues.updates",
      link: `issue:${id}`,
    });

    // A fix grows Nestie, and reopening takes it back (convex/companion.ts).
    if (status === "fixed" || issue.status === "fixed") {
      await noteGrowth(ctx, issue.home_id, { kind: "issue", id });
    }

    return await ctx.db.get(id);
  },
});

export const assign = mutation({
  args: {
    id: v.id("issues"),
    /**
     * `null` takes the name off it.
     *
     * A nullable union rather than `v.optional`, because the client always
     * sends the key: an absent argument would read as "leave it alone", and
     * unassigning has to be sayable. `events:rsvp` takes the same shape for the
     * same reason — and Convex rejects an explicit null against `v.optional`,
     * so the two have to agree.
     */
    userId: v.union(v.id("users"), v.null()),
  },
  handler: async (ctx, { id, userId: requested }) => {
    // `null` on the wire, `undefined` in the document: Convex removes a field
    // patched with `undefined`, and "nobody" is the absence of an assignee
    // rather than a null stored under one.
    const userId = requested ?? undefined;
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");
    if (issue.assigned_to === userId) return await ctx.db.get(id);
    if (userId) await requireMembers(ctx, home, [userId], "Problem");

    const assignee = userId ? await ctx.db.get(userId) : null;
    await record(
      ctx,
      issue,
      {
        kind: "system",
        author: user._id,
        body: assignee
          ? `Assigned to ${assignee.name ?? "a member of the household"}`
          : "Unassigned",
        assignee: assignee?._id,
      },
      { assigned_to: userId },
    );

    if (userId && userId !== user._id) {
      await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
        userIds: [userId],
        actor: user._id,
        homeId: issue.home_id,
        title: user.name ? `${user.name} asked you to fix this` : "A repair for you",
        body: issue.title ?? "A house problem",
        category: "issues",
        topic: "issues.updates",
        link: `issue:${id}`,
      });
    }

    return await ctx.db.get(id);
  },
});

/**
 * "This is happening to me too."
 *
 * The cheapest useful signal a shared house has: one person reporting a cold
 * radiator is a note, three people reporting it is the heating. It costs a tap,
 * it needs no words, and it is what sorts the list.
 */
export const toggleMeToo = mutation({
  args: { id: v.id("issues") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");

    const current = issue.me_too ?? [];
    const has = current.some((u) => u === user._id);
    // Not routed through `record`: agreeing with a report is not an event in
    // its history, and a timeline that fills up with "+1" is a timeline nobody
    // reads. It deliberately does not count as activity either — a problem
    // three people have agreed about and nobody has acted on is exactly the one
    // the stale sweep exists to find.
    await ctx.db.patch(id, {
      me_too: has ? current.filter((u) => u !== user._id) : [...current, user._id],
      updated: Date.now(),
    });
    return { affected: has ? current.length - 1 : current.length + 1 };
  },
});

export const remove = mutation({
  args: { id: v.id("issues") },
  handler: async (ctx, { id }) => {
    const issue = await ctx.db.get(id);
    // Already gone — another member got there first, which is not an error.
    if (!issue) return { ok: true };
    await requireDocHome(ctx, issue, "Problem");

    const [entries, parts, expenses] = await Promise.all([
      ctx.db
        .query("issue_comments")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
      ctx.db
        .query("shopping_items")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
      ctx.db
        .query("expenses")
        .withIndex("by_issue", (q) => q.eq("issue_id", id))
        .collect(),
    ]);

    // The history goes with the problem — it is *of* it, and means nothing on
    // its own. Everything else is detached rather than deleted, exactly as
    // `unlinkEvent` detaches a cancelled party's: the washer is still needed
    // and the plumber's invoice is still money that moved, and a household's
    // balances must not change because somebody tidied a list. The chore is
    // left entirely alone; its dangling `issue_id` is read through a `get` that
    // now finds nothing, which is the same way every other link in this module
    // handles its target going away.
    await Promise.all([
      ...entries.map((e) => ctx.db.delete(e._id)),
      ...parts.map((p) =>
        ctx.db.patch(p._id, { issue_id: undefined, issue_title: undefined }),
      ),
      ...expenses.map((e) => ctx.db.patch(e._id, { issue_id: undefined })),
    ]);
    await ctx.db.delete(id);
    // Its pictures go with it — both copies. They used to stay in storage for
    // good, pointed at by nothing. Through `discardFile`, so a photo under
    // report is kept until a moderator settles it. Its comments' photos too.
    await discardIssuePhotos(ctx, issue);
    for (const entry of entries) await discardIssuePhotos(ctx, entry);
    return { ok: true };
  },
});

// ---------------------------------------------------------------------------
// The timeline

export const comment = mutation({
  args: {
    id: v.id("issues"),
    body: v.string(),
    /**
     * Pictures with the comment (2.1.0), uploaded through `uploadUrl` like a
     * problem's photos, at most four. With photos the text may be empty.
     */
    photos: v.optional(v.array(v.id("_storage"))),
    /** Board-sized copies, one per `photos` entry and in the same order. */
    thumbs: v.optional(v.array(v.id("_storage"))),
  },
  handler: async (ctx, { id, body, photos: askedPhotos, thumbs: askedThumbs }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");

    const text = clean(body, MAX_COMMENT);
    const photos: Id<"_storage">[] = [];
    const thumbs: Id<"_storage">[] = [];
    for (const [index, storageId] of (askedPhotos ?? []).entries()) {
      if (photos.length >= MAX_COMMENT_PHOTOS) break;
      if (photos.includes(storageId)) continue;
      const thumb = askedThumbs?.[index] ?? storageId;
      if (thumb !== storageId && (photos.includes(thumb) || thumbs.includes(thumb))) continue;
      // Only files just uploaded and attached to nothing yet (lib/files.ts):
      // `removeComment` deletes them, so a problem photo or a recipe picture
      // must never be attachable here.
      const owner = { homeId: home._id, userId: user._id };
      await claimNewFile(ctx, storageId, { ...owner, kind: "issue_photo" });
      if (thumb !== storageId) await claimNewFile(ctx, thumb, { ...owner, kind: "issue_thumb" });
      photos.push(storageId);
      thumbs.push(thumb);
    }
    if (!text && photos.length === 0) throw new Error("Write something first");

    await record(ctx, issue, { kind: "comment", author: user._id, body: text, photos, thumbs });

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: issue.home_id,
      actor: user._id,
      title: user.name
        ? `${user.name} on ${issue.title ?? "a house problem"}`
        : "New note on a house problem",
      body: text ?? (photos.length === 1 ? "Added a photo" : `Added ${photos.length} photos`),
      category: "issues",
      topic: "issues.updates",
      link: `issue:${id}`,
    });

    return { ok: true };
  },
});

export const removeComment = mutation({
  args: { id: v.id("issue_comments") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const entry = await ctx.db.get(id);
    if (!entry) return { ok: true };
    await requireDocHome(ctx, entry, "Note");
    // Only what somebody wrote, and only by the person who wrote it. The rest
    // of the timeline is the record of what happened, and a history anybody can
    // edit is not a history.
    if (entry.kind !== "comment" || entry.author_id !== user._id) {
      throw new Error("Only your own notes can be removed");
    }
    await ctx.db.delete(id);
    // Its photos go with it, through `discardFile` (a reported one is kept).
    await discardIssuePhotos(ctx, entry);
    return { ok: true };
  },
});

/**
 * Takes one photo (and its thumbnail) off a comment and frees both through
 * `discardFile`. For `moderation:deleteContent`; no permission check.
 * Returns whether it was there.
 */
export async function detachCommentPhoto(
  ctx: MutationCtx,
  entry: Doc<"issue_comments">,
  storageId: Id<"_storage">,
): Promise<boolean> {
  const photos = entry.photos ?? [];
  const thumbs = entry.photo_thumbs ?? [];
  const index = photos.indexOf(storageId);
  if (index === -1) return false;
  await ctx.db.patch(entry._id, {
    photos: photos.filter((_, at) => at !== index),
    photo_thumbs: thumbs.filter((_, at) => at !== index),
  });
  const thumb = thumbs[index];
  await discardFile(ctx, storageId);
  if (thumb && thumb !== storageId) await discardFile(ctx, thumb);
  return true;
}

// ---------------------------------------------------------------------------
// Photos

/**
 * A one-shot URL the phone can PUT an image to.
 *
 * The bytes never pass through a mutation: Convex hands out a signed upload URL,
 * the client posts straight to it, and what comes back is a storage id that
 * `attachPhotos` files against the problem. That keeps a five-megapixel photo
 * out of the transaction that records it.
 */
export const uploadUrl = mutation({
  // `homeId` is optional because builds before Plus send no arguments; with
  // it, the gate is that house's. Without it, the caller must belong to at
  // least one Plus house. A URL is only good for `attachPhotos` / `create`,
  // which refuse a free house anyway, so this only spares an upload that
  // could never be filed.
  args: { homeId: v.optional(v.id("homes")) },
  handler: async (ctx, { homeId }) => {
    const user = await requireUser(ctx);
    if (homeId) {
      const home = await requireHomeMember(ctx, homeId);
      await requirePro(ctx, home, "issues");
    } else if (proEnforced() && !(await anyHomeAllows(ctx, user))) {
      throw proRequired("issues");
    }
    return await ctx.storage.generateUploadUrl();
  },
});

export const attachPhotos = mutation({
  args: {
    id: v.id("issues"),
    storageIds: v.array(v.id("_storage")),
    /// Board-sized copies, one per `storageIds` entry and in the same order.
    thumbIds: v.optional(v.array(v.id("_storage"))),
  },
  handler: async (ctx, { id, storageIds, thumbIds }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");
    if (storageIds.length === 0) return { photos: issue.photos?.length ?? 0 };

    const existing = issue.photos ?? [];
    const merged = [...existing];
    // Padded with the pictures themselves, not with holes. A problem
    // photographed before thumbnails existed has a shorter array than its
    // photos, and the two have to line up again before anything is appended or
    // index 0 stops meaning photo 0.
    //
    // It pads with `existing[i]` rather than `undefined` because Convex rejects
    // an array containing `undefined` outright — which would have failed the
    // whole mutation for every problem that already has photos, i.e. every
    // problem in every deployed household. Pairing a legacy picture with itself
    // is also exactly what `byHome`'s `photo_thumbs[0] ?? photos[0]` fallback
    // already means, and `removePhoto` knows not to delete a file twice when
    // the two ids are the same.
    const mergedThumbs = [...(issue.photo_thumbs ?? [])];
    while (mergedThumbs.length < existing.length) {
      mergedThumbs.push(existing[mergedThumbs.length]);
    }

    // Who attached each one, padded with `null` for photos from before it was
    // recorded, the way the thumbnails are padded with the pictures.
    const mergedUploaders: (Id<"users"> | null)[] = [...(issue.photo_uploaders ?? [])];
    while (mergedUploaders.length < existing.length) mergedUploaders.push(null);
    mergedUploaders.length = existing.length;

    for (const [index, storageId] of storageIds.entries()) {
      if (merged.length >= MAX_PHOTOS) break;
      if (merged.includes(storageId)) continue;
      const thumb = thumbIds?.[index] ?? storageId;
      // Only files this house uploaded (lib/files.ts): a storage id read off
      // another house's signed URL is refused, or `removePhoto` would then
      // delete their photo.
      const owner = { homeId: home._id, userId: user._id };
      await claimFiles(ctx, [storageId], { ...owner, kind: "issue_photo" });
      if (thumb !== storageId) await claimFiles(ctx, [thumb], { ...owner, kind: "issue_thumb" });
      merged.push(storageId);
      mergedThumbs.push(thumb);
      mergedUploaders.push(user._id);
    }

    await record(
      ctx,
      issue,
      {
        kind: "system",
        author: user._id,
        body:
          merged.length - existing.length === 1
            ? "Added a photo"
            : `Added ${merged.length - existing.length} photos`,
      },
      { photos: merged, photo_thumbs: mergedThumbs, photo_uploaders: mergedUploaders },
    );
    return { photos: merged.length };
  },
});

export const removePhoto = mutation({
  args: { id: v.id("issues"), storageId: v.id("_storage") },
  handler: async (ctx, { id, storageId }) => {
    await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    await requireDocHome(ctx, issue, "Problem");
    const { photos } = await detachPhoto(ctx, issue, storageId);
    return { photos };
  },
});

/**
 * Takes one photo off a problem and reclaims its files. Shared by
 * `removePhoto` and `moderation:deleteContent`, so a moderator's removal has
 * exactly the effects a member's does. No permission check: callers do that.
 */
export async function detachPhoto(
  ctx: MutationCtx,
  issue: Doc<"issues">,
  storageId: Id<"_storage">,
): Promise<{ photos: number; removed: boolean }> {
  // By index, so the thumbnail that goes is the one belonging to the picture
  // that goes. Filtering each array on its own id would work until the same
  // file were ever attached twice, and then it would silently misalign every
  // row after it.
  const photos = issue.photos ?? [];
  const thumbs = issue.photo_thumbs ?? [];
  const index = photos.indexOf(storageId);
  if (index === -1) return { photos: photos.length, removed: false };

  const remaining = photos.filter((_, at) => at !== index);
  const remainingThumbs = thumbs.filter((_, at) => at !== index);
  // Kept in step only where it exists: a problem from before uploaders were
  // recorded has none, and inventing a row of nulls for it says nothing.
  const uploaders = issue.photo_uploaders;
  await ctx.db.patch(issue._id, {
    photos: remaining,
    photo_thumbs: remainingThumbs,
    ...(uploaders ? { photo_uploaders: uploaders.filter((_, at) => at !== index) } : {}),
    updated: Date.now(),
  });

  // Deleted, not orphaned. A file nothing points at is a file nothing will
  // ever point at again, and storage that only grows is storage somebody
  // eventually pays for. The thumbnail goes with it — unless it *is* the
  // picture, which is what an older problem's fallback pairing means.
  // Through `discardFile`, which keeps a photo under report until a moderator
  // has looked at it.
  const thumb = thumbs[index];
  await discardFile(ctx, storageId);
  if (thumb && thumb !== storageId) await discardFile(ctx, thumb);
  return { photos: remaining.length, removed: true };
}

// ---------------------------------------------------------------------------
// The plan
//
// Three mutations that reach into three other modules, and all three write the
// *other* table's row rather than a copy of it. A repair that needs a chore, a
// visit and two parts should leave the task list, the calendar and the shopping
// list each holding exactly one more real row — not a private shadow of one
// that the rest of the app cannot see.

/**
 * Turns a problem into a chore somebody can be handed.
 *
 * Deliberately one-way and deliberately not automatic: not every problem needs
 * a chore ("call the landlord" is not a chore anybody in this house can do), and
 * a task list that silently doubled as the problem list would be the second list
 * this module exists to avoid.
 */
export const makeChore = mutation({
  args: {
    id: v.id("issues"),
    assignedTo: v.optional(v.id("users")),
    dueDate: v.optional(v.number()),
  },
  handler: async (ctx, { id, assignedTo, dueDate }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");

    // Already has one that still exists. Two chores for one fault is how a
    // household ends up arguing about which of them was done.
    if (issue.task_id) {
      const existing = await ctx.db.get(issue.task_id);
      if (existing) return { taskId: existing._id, created: false };
    }

    const assignee = assignedTo ?? issue.assigned_to;
    if (assignee) await requireMembers(ctx, home, [assignee], "Chore");

    // The same insert `maintenance:makeChore` uses (lib/houseRecords.ts).
    // Severity is the same statement priority is, in a vocabulary the task
    // list already speaks. Cosmetic and minor both map to `low`: a task list
    // with four priorities would be a fourth thing to keep in step.
    const taskId = await insertChore(ctx, {
      homeId: issue.home_id,
      title: issue.title ?? "Fix it",
      description: issue.details,
      createdBy: user._id,
      assignee,
      priority: priorityFor(issue.severity),
      dueDate: dueDate ?? issue.due_by,
      issueId: issue._id,
    });

    await record(
      ctx,
      issue,
      { kind: "link", author: user._id, body: "Made it a chore" },
      {
        task_id: taskId,
        // A problem somebody has taken on is no longer merely reported. Left at
        // `reported` it would go on being counted as untriaged and go on being
        // swept as neglected, which is exactly wrong for the one that just got
        // a name against it.
        ...(issue.status === "reported"
          ? { status: "acknowledged" as const, is_open: true }
          : {}),
      },
    );

    if (assignee && assignee !== user._id) {
      await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
        userIds: [assignee],
        actor: user._id,
        homeId: issue.home_id,
        title: user.name ? `${user.name} assigned you a repair` : "A repair for you",
        body: issue.title ?? "A house problem",
        category: "tasks",
        topic: "tasks.assigned",
        link: `issue:${id}`,
      });
    }

    return { taskId, created: true };
  },
});

/**
 * Books the visit — the plumber, the engineer, the landlord's inspection.
 *
 * An ordinary calendar event that happens to know what it is for, rather than a
 * private appointment only this screen can see: the household's Saturday should
 * show the boiler engineer alongside everything else it is doing.
 */
export const scheduleVisit = mutation({
  args: {
    id: v.id("issues"),
    startsAt: v.number(),
    endsAt: v.number(),
    /** Whose visit it is. Defaults to the problem's vendor. */
    title: v.optional(v.string()),
    location: v.optional(v.string()),
    /** Whole minutes before to nudge the household. */
    reminders: v.optional(v.array(v.number())),
    /**
     * Minutes east of UTC where the visit was booked.
     *
     * A one-off cannot drift the way a series can, so nothing here reads it —
     * but every other row in `events` carries one, and an appointment written
     * without it is the row that trips up whatever reads them next.
     */
    tzOffset: v.optional(v.number()),
    /**
     * Who is coming, from the contacts book (2.1.0). Names the problem's
     * contact and stamps their `last_used_at`. Absent: the problem's own.
     */
    contactId: v.optional(v.id("home_contacts")),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(args.id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    // House problems are Plus, and so is the calendar event this writes;
    // one gate, named for the screen the person is on.
    await requirePro(ctx, home, "issues");
    if (args.endsAt < args.startsAt) throw new Error("The visit ends before it starts");

    const contactId = args.contactId ?? issue.contact_id;
    const contact = contactId ? await ctx.db.get(contactId) : null;
    if (args.contactId && (!contact || contact.home_id !== home._id)) {
      throw new Error("That contact isn't in this home");
    }
    const who = contact && contact.home_id === home._id ? contact.name : issue.vendor_name;

    const title =
      clean(args.title, 200) ??
      (who
        ? `${who} · ${issue.title ?? "repair"}`
        : `Repair: ${issue.title ?? "house problem"}`);

    const reminders = [...new Set(args.reminders ?? [])]
      .filter((m) => Number.isFinite(m) && m >= 0)
      .map((m) => Math.round(m))
      .sort((a, b) => b - a)
      .slice(0, 3);

    const now = Date.now();

    // One problem, one visit ahead of it.
    //
    // A second tap on "book a visit" used to insert a second event and point
    // the problem at it, leaving the first standing in the household's calendar
    // with nothing referring to it — an appointment nobody could find their way
    // back to and nobody would think to cancel. So an upcoming visit is *moved*
    // rather than duplicated. One that has already happened is left alone: a
    // second callout is a real thing, and rewriting the record of the first
    // would lose what actually took place.
    const booked = issue.event_id ? await ctx.db.get(issue.event_id) : null;
    const rebooking =
      booked && booked.home_id === issue.home_id && booked.ends_at >= now
        ? booked
        : null;

    let eventId: Id<"events">;
    if (rebooking) {
      eventId = rebooking._id;
      await ctx.db.patch(eventId, {
        title,
        location: clean(args.location, 200),
        starts_at: args.startsAt,
        ends_at: args.endsAt,
        tz_offset: args.tzOffset ?? rebooking.tz_offset,
        series_end: args.endsAt,
        reminders,
        // A new time opens a new set of nudges; the ones sent for the old one
        // are about an appointment that is no longer happening.
        reminded: [],
        updated: now,
      });
    } else {
      eventId = await ctx.db.insert("events", {
        home_id: issue.home_id,
        title,
        notes: issue.details,
        location: clean(args.location, 200),
        kind: "appointment",
        starts_at: args.startsAt,
        ends_at: args.endsAt,
        is_all_day: false,
        tz_offset: args.tzOffset ?? 0,
        // A one-off, so the series ends when the appointment does — the
        // denormalised bound `events.by_home_series_end` ranges over.
        series_end: args.endsAt,
        reminders,
        reminded: [],
        created_by: user._id,
        created: now,
        updated: now,
      });
    }

    await record(
      ctx,
      issue,
      {
        kind: "link",
        author: user._id,
        body: rebooking ? "Moved the visit" : "Booked a visit",
      },
      {
        event_id: eventId,
        ...(args.contactId ? { contact_id: args.contactId } : {}),
        // A date in the diary is what "scheduled" means. Anything already
        // further along — being worked on, stuck, fixed — is left where it is.
        ...(statusRank(issue.status) < statusRank("scheduled")
          ? { status: "scheduled" as const, is_open: true }
          : {}),
      },
    );

    if (contact && contact.home_id === home._id) {
      await ctx.db.patch(contact._id, { last_used_at: now });
    }

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: issue.home_id,
      actor: user._id,
      title: rebooking ? "A repair visit moved" : "A repair visit is booked",
      body: title,
      category: "calendar",
      topic: "issues.updates",
      link: `issue:${args.id}`,
    });

    return { eventId };
  },
});

/**
 * Sends the parts to the shopping list, in one write.
 *
 * One mutation rather than one per part, for the reason
 * `shopping:createFromRecipe` gives: five parts is otherwise five writes, five
 * subscription pushes and five notifications. Anything already outstanding is
 * skipped — matched against the household's *whole* list rather than this
 * problem's slice, because a washer already on the list for the bathroom tap is
 * a washer you have.
 */
export const addParts = mutation({
  args: {
    id: v.id("issues"),
    names: v.array(v.string()),
    category: v.optional(shoppingCategory),
  },
  handler: async (ctx, { id, names, category }) => {
    const user = await requireUser(ctx);
    const issue = await ctx.db.get(id);
    if (!issue) throw new Error("Problem not found");
    const home = await requireDocHome(ctx, issue, "Problem");
    await requirePro(ctx, home, "issues");
    // Shopping categories are Household Pro: a free house's parts go under
    // this function's own default, never refused (see shopping.ts).
    const pickedCategory = (await proAllows(ctx, home)) ? category : undefined;

    const outstanding = await outstandingNames(ctx, issue.home_id);
    const seen = new Set<string>();
    const wanted: string[] = [];
    for (const raw of names.slice(0, MAX_PARTS)) {
      const name = raw.trim();
      if (!name) continue;
      const key = name.toLowerCase();
      if (outstanding.has(key) || seen.has(key)) continue;
      seen.add(key);
      wanted.push(name);
    }
    if (wanted.length === 0) {
      return { added: 0, skipped: names.filter((n) => n.trim()).length };
    }

    const now = Date.now();
    // Written in one round, not one part at a time: a mutation gets one second
    // of execution and awaiting each insert spends it on round trips.
    await Promise.all(
      wanted.map((name) =>
        ctx.db.insert("shopping_items", {
          home_id: issue.home_id,
          name,
          // Parts are hardware, not groceries. The list groups by aisle and
          // this is the aisle a washer is on.
          category: pickedCategory ?? "household",
          is_purchased: false,
          issue_id: issue._id,
          issue_title: issue.title ?? "",
          created_by: user._id,
          updated_by: user._id,
          created: now,
          updated: now,
        }),
      ),
    );

    // Somebody at the shops sees the parts land (liveActivity.ts).
    await shoppingChanged(ctx, issue.home_id);

    await record(ctx, issue, {
      kind: "link",
      author: user._id,
      body:
        wanted.length === 1
          ? `Added ${wanted[0]} to the shopping list`
          : `Added ${wanted.length} parts to the shopping list`,
    });

    // One notification for the batch, not one per part.
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: issue.home_id,
      actor: user._id,
      title: user.name ? `${user.name} added parts` : "Parts added to the list",
      body: `${wanted.length} for ${issue.title ?? "a repair"}`,
      category: "shopping",
      topic: "shopping.added",
      link: `issue:${id}`,
    });

    return { added: wanted.length, skipped: names.length - wanted.length };
  },
});

// ---------------------------------------------------------------------------
// Called from other modules

/**
 * Notes on a problem's timeline that its chore was finished.
 *
 * Called by `tasks:update`. Deliberately *not* a fix: "call the plumber" is a
 * chore somebody can finish while the tap goes on dripping, so the app says what
 * happened and leaves the household to say whether it worked. What it does do is
 * count as activity, which is right — somebody did the thing that was asked.
 */
export const noteChoreDone = internalMutation({
  args: { issueId: v.id("issues"), userId: v.id("users"), title: v.string() },
  handler: async (ctx, { issueId, userId, title }) => {
    const issue = await ctx.db.get(issueId);
    // The problem was deleted while its chore lived on. Nothing to say.
    if (!issue || !issue.is_open) return;
    await record(ctx, issue, {
      kind: "system",
      author: userId,
      body: `Finished the chore: ${title}`,
    });
  },
});

// ---------------------------------------------------------------------------
// The stale sweep
//
// A problem is only a problem while somebody remembers it. `crons.ts` runs this
// once a day and it says two things out loud: a repair with a date on it that
// has passed, and one nobody has touched in a week.
//
// Idempotence is the whole design, exactly as it is for the bill sweep. Every
// send is recorded before it goes out, keyed by the thing that caused it — the
// due date, or the moment activity last stopped — so a retry, a redeploy or a
// clock that runs it twice sends nothing twice, and any activity at all retires
// the key and lets the next quiet stretch nudge once on its own account.

type Nudge = {
  issueId: Id<"issues">;
  homeId: Id<"homes">;
  key: string;
  title: string;
  severity: Severity;
  reason: "overdue" | "stale";
  days: number;
};

export const pendingNudges = internalQuery({
  args: {},
  handler: async (ctx): Promise<Nudge[]> => {
    const now = Date.now();
    // Only the open problems that have been quiet long enough to have anything
    // to say. This is the one read in the module that serves every household at
    // once, so it is bounded on both ends — without the range it would be a
    // scan of every open problem in the deployment, growing with the number of
    // people using the app rather than with the work actually due.
    const rows = await ctx.db
      .query("issues")
      .withIndex("by_open_activity", (q) =>
        q
          .eq("is_open", true)
          .gte("last_activity_at", now - STALE_SWEEP_DAYS * DAY_MS)
          .lte("last_activity_at", now - STALE_DAYS * DAY_MS),
      )
      .collect();

    const due: Nudge[] = [];
    for (const issue of rows) {
      const sent = new Set(issue.reminded ?? []);

      // A date that has passed is the louder of the two, and it is the only one
      // a household explicitly asked for.
      if (issue.due_by !== undefined && issue.due_by < now) {
        const key = `${issue.due_by}:overdue`;
        if (!sent.has(key)) {
          due.push({
            issueId: issue._id,
            homeId: issue.home_id,
            key,
            title: issue.title ?? "A house problem",
            severity: issue.severity,
            reason: "overdue",
            days: Math.floor((now - issue.due_by) / DAY_MS),
          });
          continue;
        }
      }

      // Cosmetic problems are the ones a household has decided not to care
      // about yet. Nagging about the scuffed skirting board is how the useful
      // nudges get muted along with it.
      if (issue.severity === "cosmetic") continue;

      const key = `${issue.last_activity_at}:stale`;
      if (sent.has(key)) continue;
      due.push({
        issueId: issue._id,
        homeId: issue.home_id,
        key,
        title: issue.title ?? "A house problem",
        severity: issue.severity,
        reason: "stale",
        days: Math.floor((now - issue.last_activity_at) / DAY_MS),
      });
    }

    // Loudest first, so a capped sweep drops the least urgent rather than
    // whichever the index happened to yield last.
    return due
      .sort(
        (a, b) =>
          severityRank(b.severity) - severityRank(a.severity) || b.days - a.days,
      )
      .slice(0, MAX_NUDGES);
  },
});

export const markNudged = internalMutation({
  args: { issueId: v.id("issues"), key: v.string() },
  handler: async (ctx, { issueId, key }) => {
    const issue = await ctx.db.get(issueId);
    if (!issue) return;
    const reminded = issue.reminded ?? [];
    if (reminded.includes(key)) return;
    // Not through `record`: telling somebody about a problem is not something
    // that happened *to* the problem, and stamping `last_activity_at` here
    // would make the sweep reset the very clock it is reading.
    await ctx.db.patch(issueId, { reminded: [...reminded, key] });
  },
});

/**
 * Announces every problem that has gone quiet or gone past its date.
 *
 * Marked as sent *before* the push goes out. A duplicate nudge is a worse
 * failure than a missed one — people mute an app that repeats itself, and the
 * problem is on the screen either way.
 */
export const sweepStale = internalAction({
  args: {},
  handler: async (ctx): Promise<{ sent: number }> => {
    const due: Nudge[] = await ctx.runQuery(internal.issues.pendingNudges, {});
    let sent = 0;

    for (const nudge of due) {
      await ctx.runMutation(internal.issues.markNudged, {
        issueId: nudge.issueId,
        key: nudge.key,
      });
      await ctx.runAction(internal.push.notifyHome, {
        homeId: nudge.homeId,
        title: nudge.reason === "overdue" ? "A repair is overdue" : "Still not fixed",
        body: nudgeBody(nudge),
        category: "issues",
        topic: "issues.reminders",
        link: `issue:${nudge.issueId}`,
      });
      sent++;
    }

    return { sent };
  },
});

function nudgeBody(nudge: Nudge): string {
  const days = Math.max(nudge.days, 1);
  const unit = days === 1 ? "day" : "days";
  return nudge.reason === "overdue"
    ? `${nudge.title} was due ${days} ${unit} ago`
    : `Nobody has touched ${nudge.title} in ${days} ${unit}`;
}

// MARK: - Exported for tests / other modules

export const __internals = { isOpenStatus, statusRank, severityRank, prunedReminded };
