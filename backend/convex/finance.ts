// Bills & Finance.
//
// Three things live here and they are deliberately different shapes:
//
//   expenses    — money that was spent, and who it was spent on behalf of
//   settlements — money moved between members to square up; never a spend
//   bills       — a *schedule*, not a spend. Paying one writes an expense.
//
// Everything is in **minor units** (cents) as integers. The split maths is the
// reason: a three-way division of 10.00 has to come out as 334 + 333 + 333, and
// in floating-point euros it does not. `v.number()` is float64, so these are
// integer-valued doubles and every helper below rounds explicitly.
//
// The client draws charts, rings and a leaderboard from `summary`, which is one
// pass over the home's ledger returning about a kilobyte. It does not download
// the ledger to derive them — the same reasoning as `stats:forHome`.

import {
  query,
  mutation,
  internalQuery,
  internalMutation,
  internalAction,
} from "./_generated/server";
import { ConvexError, v } from "convex/values";
import { Doc, Id } from "./_generated/dataModel";
import { internal } from "./_generated/api";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { requireMembers, requireRef, requireSameHome } from "./lib/relations";
import { proAllows, requirePro } from "./lib/pro";
import { claimNewFile } from "./lib/files";
import { discardMoneyFiles, moneyFileSummary, moneyFilesOf } from "./lib/moneyFiles";
import { discardFile } from "./lib/moderation";
import { awayInRange } from "./lib/away";
import { emailFor } from "./lib/users";
import {
  type Cycle,
  type Split,
  type Zone,
  DAY_MS,
  UTC_ZONE,
  addLocal,
  billZone,
  cleanTimeZone,
  formatMoney,
  isMonthly,
  localDay,
  monthKey,
  monthStart,
  netBalances,
  nextDue,
  requireAmount,
  requireAnchorDay,
  requireTzOffset,
  resolveSplits,
  settleTransfers,
  splitByWeight,
  splitEvenly,
  zoneFor,
  dayNumber,
  type StoredItem,
  awayWeights,
  cleanItems,
  dayAt,
  daysBetween,
  itemizedSplits,
  itemsAssigned,
  normalizePayers,
  payerParts,
  presenceWeights,
  previousDue,
  realDay,
  rescalePayers,
  itemsAfterEdit,
} from "./lib/money";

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

const billCycle = v.union(
  v.literal("once"),
  v.literal("weekly"),
  v.literal("biweekly"),
  v.literal("monthly"),
  v.literal("quarterly"),
  v.literal("yearly"),
);

const splitMode = v.union(
  v.literal("equal"),
  v.literal("shares"),
  v.literal("exact"),
);

/**
 * How a bill's payment is shared (2.1.0). No `exact`: a variable bill's amount
 * changes every cycle, and fixed amounts that no longer add up would refuse
 * the payment.
 */
const billSplitMode = v.union(v.literal("equal"), v.literal("shares"));

/**
 * How an expense is split, as the composer asks (2.1.0 adds `presence`:
 * "split by who was home for dinner", Plus). Stored as one of `splitMode`
 * whatever was asked, so older builds read every expense.
 */
const expenseSplitMode = v.union(
  v.literal("equal"),
  v.literal("shares"),
  v.literal("exact"),
  v.literal("presence"),
);

/** One receipt line as the phone sends it (2.1.0). */
const itemRow = v.object({
  name: v.string(),
  amount: v.number(),
  assignedTo: v.optional(v.array(v.id("users"))),
});

/** One payer's part (2.1.0). */
const payerRow = v.object({ userId: v.id("users"), amount: v.number() });

/** A range of the house's days, `YYYY-MM-DD`, both ends included. */
const dayRange = v.object({ from: v.string(), to: v.string() });

const weightRows = v.array(v.object({ userId: v.id("users"), weight: v.number() }));

/** How many nudges one bill may carry. Four is how a bill gets muted. */
const MAX_REMINDERS = 3;
/** The furthest ahead a reminder may be set. */
const MAX_REMINDER_DAYS = 30;
/** Months of history the spend chart shows, including the selected one. */
const SERIES_MONTHS = 6;
/**
 * How soon after a payment another `payBill` without `expectedDue` is taken
 * for the same tap arriving twice (a retry after a timeout, two phones) and
 * answered `alreadyPaid` instead of paying the bill a second time.
 */
const REPEAT_PAY_WINDOW_MS = 15_000;
/** Payments one `listSettlements` page returns at most. */
const MAX_SETTLEMENT_PAGE = 100;
/** Rows `finance:search` returns at most. */
const MAX_SEARCH_RESULTS = 50;
/** How often one person may nudge another about one currency. */
const NUDGE_INTERVAL_MS = 24 * 60 * 60 * 1000;
/**
 * How many events the Finance screen rolls up.
 *
 * A household plans a handful of things at a time; a list of every party it
 * has ever held is a different screen (the calendar) pretending to be this one.
 */
const MAX_EVENT_ROLLUP = 12;
/**
 * How far back an event with a budget but no spend yet is still worth showing.
 *
 * Bounded on purpose: without it, "which events have a budget" is a scan of
 * every event the household has ever held, and `summary` is on the hot path of
 * a screen that re-runs on every ledger push.
 */
const EVENT_LOOKBACK_MONTHS = 6;
/**
 * How many house problems the Finance screen rolls up, on the same terms as
 * `MAX_EVENT_ROLLUP`. The working set is what is still wrong, not the history
 * of everything that ever broke — that is the House Problems screen.
 */
const MAX_REPAIR_ROLLUP = 12;
/** Receipt photos one expense carries at most. */
export const MAX_RECEIPTS = 4;
/** The longest range "split by who was home" reads, in days. */
const MAX_PRESENCE_DAYS = 31;
/** Shopping items one "Done shopping" may link. */
const MAX_TRIP_ITEMS = 200;
/** Comments deleted with an expense, at most (a household writes a handful). */
const MAX_COMMENTS_DELETED = 500;

// The arithmetic (splits, balances, the calendar a bill rolls on) lives in
// lib/money.ts, shared with the other money modules and tested on its own.

/**
 * A bill's share settings, checked against the amount it carries now so a
 * bill that could never be paid is refused when it is written, not on the day
 * it is due. Returns the stored shape; `undefined` mode means "everyone,
 * equally", as every bill before 2.1.0.
 */
function billSplitFields(
  amount: number,
  mode: "equal" | "shares" | undefined,
  participants: Id<"users">[] | undefined,
  weights: { userId: Id<"users">; weight: number }[] | undefined,
): {
  split_mode: "equal" | "shares" | undefined;
  split_participants: Id<"users">[] | undefined;
  split_weights: { user_id: Id<"users">; weight: number }[] | undefined;
} {
  if (mode === undefined) {
    return { split_mode: undefined, split_participants: undefined, split_weights: undefined };
  }
  for (const w of weights ?? []) {
    if (!Number.isFinite(w.weight) || w.weight < 0) {
      throw new Error("A share can't be negative");
    }
  }
  // Refuses an empty split the way an expense's would.
  resolveSplits(amount, mode, participants ?? [], weights, undefined);
  return mode === "equal"
    ? {
        split_mode: "equal",
        split_participants: [...new Set(participants ?? [])],
        split_weights: undefined,
      }
    : {
        split_mode: "shares",
        split_participants: undefined,
        split_weights: (weights ?? [])
          .filter((w) => w.weight > 0)
          .map((w) => ({ user_id: w.userId, weight: w.weight })),
      };
}

/**
 * Who shares one payment of a bill: its own settings, narrowed to the people
 * still in the house (a person who left is not put in debt by a bill paid
 * after they went), or everyone equally when it has none or nobody is left.
 */
function billSplits(
  bill: Doc<"bills">,
  amount: number,
  members: Id<"users">[],
): { splits: Split[]; mode: "equal" | "shares"; weights?: { user_id: Id<"users">; weight: number }[] } {
  const current = new Set<string>(members);
  if (bill.split_mode === "equal") {
    const people = (bill.split_participants ?? []).filter((id) => current.has(id));
    if (people.length > 0) return { splits: splitEvenly(amount, people), mode: "equal" };
  } else if (bill.split_mode === "shares") {
    const rows = (bill.split_weights ?? []).filter((w) => current.has(w.user_id) && w.weight > 0);
    if (rows.length > 0) {
      return { splits: splitByWeight(amount, rows), mode: "shares", weights: rows };
    }
  }
  return { splits: splitEvenly(amount, members), mode: "equal" };
}

// ---------------------------------------------------------------------------
// Reminders

/** Whole days, deduplicated, soonest-to-due last, and never more than three. */
function cleanReminders(days: number[] | undefined): number[] {
  if (!days) return [];
  const kept = new Set<number>();
  for (const raw of days) {
    if (!Number.isFinite(raw)) continue;
    const day = Math.round(raw);
    if (day < 0 || day > MAX_REMINDER_DAYS) continue;
    kept.add(day);
  }
  return [...kept].sort((a, b) => b - a).slice(0, MAX_REMINDERS);
}

/**
 * Drops the keys belonging to a cycle that has closed.
 *
 * Keys carry the due date they were sent for, so paying a bill — which moves
 * `due_date` — retires all of them at once, and the list cannot grow without
 * bound over a bill's life.
 */
function prunedReminded(reminded: string[] | undefined, dueDate: number): string[] {
  const prefix = `${dueDate}:`;
  return (reminded ?? []).filter((key) => key.startsWith(prefix));
}


// ---------------------------------------------------------------------------
// Balances
//
// Shared by `summary` (what the screen draws) and `nudge` (whether there is a
// debt to nudge about), so the two can never disagree about who owes whom.


/**
 * The people a balance is shown for, in the order the screen lists them: the
 * membership, then anyone else still carrying a balance. A deleted account
 * still carries its balance: its row stays, nameless and not a member, so the
 * nets still sum to zero and settle-up can clear it. A member whose user row
 * is missing (none should be) is dropped.
 */
async function balanceRows(
  ctx: QueryCtx,
  home: Doc<"homes">,
  net: Map<string, number>,
): Promise<{ id: Id<"users">; doc: Doc<"users"> | null; isMember: boolean }[]> {
  const memberIds = home.members ?? [];
  const involved = new Set<string>(memberIds.map(String));
  for (const [id, value] of net) if (value !== 0) involved.add(id);
  const ids = [...involved] as Id<"users">[];
  const docs = await Promise.all(ids.map((id) => ctx.db.get(id)));
  const isMember = new Set(memberIds.map(String));
  return ids
    .map((id, i) => ({ id, doc: docs[i], isMember: isMember.has(id) }))
    .filter(({ id, doc, isMember: member }) => doc !== null || ((net.get(id) ?? 0) !== 0 && !member));
}


/** Everyone an expense is about: whoever paid and everyone in the split. */
export function expensePeople(
  expense: Pick<Doc<"expenses">, "paid_by" | "splits" | "payers" | "amount">,
): Id<"users">[] {
  return [
    ...new Set([
      ...payerParts(expense).map((p) => p.user_id),
      expense.paid_by,
      ...expense.splits.map((s) => s.user_id),
    ]),
  ];
}

/** The split an expense is stored with, and where it came from. */
type ResolvedSplit = {
  splits: Split[];
  split_mode: "equal" | "shares" | "exact";
  weights: { user_id: Id<"users">; weight: number }[] | undefined;
  split_source: Doc<"expenses">["split_source"];
};

/**
 * Every way an expense can be split, resolved to the shape that is stored.
 * Exactly one source wins, in this order:
 *   1. `presetId`: a saved split of the house (Plus), narrowed to members.
 *   2. Receipt lines naming people (`items`): the lines decide, stored `exact`.
 *   3. `presence`: weights from "home for dinner?" over the range (Plus),
 *      stored `shares` (or `equal` when nobody answered).
 *   4. `equal`, `shares`, `exact` as they always were.
 * Every path ends in splits that sum to `amount` exactly.
 */
async function resolveExpenseSplit(
  ctx: MutationCtx,
  home: Doc<"homes">,
  amount: number,
  input: {
    mode: "equal" | "shares" | "exact" | "presence";
    participants: Id<"users">[];
    weights?: { userId: Id<"users">; weight: number }[];
    exact?: { userId: Id<"users">; amount: number }[];
    items?: StoredItem[];
    presence?: { from: string; to: string };
    presetId?: Id<"split_presets">;
  },
): Promise<ResolvedSplit> {
  const members = home.members ?? [];
  const current = new Set<string>(members);

  if (input.presetId) {
    await requirePro(ctx, home, "finance");
    const preset = await ctx.db.get(input.presetId);
    if (!preset || preset.home_id !== home._id) throw new ConvexError({ code: "NOT_FOUND" });
    const people = (preset.participants ?? []).filter((id) => current.has(id));
    const weights = (preset.weights ?? []).filter((w) => current.has(w.user_id) && w.weight > 0);
    if (preset.mode === "equal" ? people.length === 0 : weights.length === 0) {
      throw new Error("Nobody in this saved split lives here any more");
    }
    return preset.mode === "equal"
      ? {
          splits: splitEvenly(amount, people),
          split_mode: "equal",
          weights: undefined,
          split_source: { kind: "preset", preset_id: preset._id },
        }
      : {
          splits: splitByWeight(amount, weights),
          split_mode: "shares",
          weights,
          split_source: { kind: "preset", preset_id: preset._id },
        };
  }

  if (input.items && itemsAssigned(input.items)) {
    const everyone = input.participants.length > 0 ? input.participants : members;
    return {
      splits: itemizedSplits(amount, input.items, everyone),
      split_mode: "exact",
      weights: undefined,
      split_source: { kind: "items" },
    };
  }

  if (input.mode === "presence") {
    await requirePro(ctx, home, "finance");
    const range = input.presence;
    if (!range || !realDay(range.from) || !realDay(range.to) || range.from > range.to) {
      throw new Error("Choose the days to split by");
    }
    const days = daysBetween(range.from, range.to, MAX_PRESENCE_DAYS + 1);
    if (days.length > MAX_PRESENCE_DAYS) throw new Error(`Choose at most ${MAX_PRESENCE_DAYS} days`);
    const people = input.participants.length > 0 ? input.participants : members;
    if (people.length === 0) throw new Error("Choose who this is split between");
    const [answers, away] = await Promise.all([
      ctx.db
        .query("dinner_presence")
        .withIndex("by_home", (q) =>
          q.eq("home_id", home._id).gte("day", range.from).lte("day", range.to),
        )
        .take(1000),
      awayInRange(ctx, home, range.from, range.to),
    ]);
    const { weights, equal } = presenceWeights(people, days, answers, away);
    const source = { kind: "presence" as const, from: range.from, to: range.to };
    return equal
      ? { splits: splitEvenly(amount, people), split_mode: "equal", weights: undefined, split_source: source }
      : { splits: splitByWeight(amount, weights), split_mode: "shares", weights, split_source: source };
  }

  return {
    splits: resolveSplits(amount, input.mode, input.participants, input.weights, input.exact),
    split_mode: input.mode,
    weights: input.weights?.map((w) => ({ user_id: w.userId, weight: w.weight })),
    split_source: undefined,
  };
}

/**
 * Claims freshly uploaded receipt photos for an expense: at most `room`, each
 * with its small copy (or itself), only files nothing has claimed yet
 * (`claimNewFile`), since deleting the expense deletes them.
 */
async function takeReceipts(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  userId: Id<"users">,
  photos: Id<"_storage">[] | undefined,
  thumbs: Id<"_storage">[] | undefined,
  room: number,
  taken: Id<"_storage">[] = [],
): Promise<{ photos: Id<"_storage">[]; thumbs: Id<"_storage">[] }> {
  const outPhotos: Id<"_storage">[] = [];
  const outThumbs: Id<"_storage">[] = [];
  for (const [index, storageId] of (photos ?? []).entries()) {
    if (outPhotos.length >= room) break;
    if (outPhotos.includes(storageId) || taken.includes(storageId)) continue;
    const thumb = thumbs?.[index] ?? storageId;
    if (thumb !== storageId && (outPhotos.includes(thumb) || outThumbs.includes(thumb))) continue;
    await claimNewFile(ctx, storageId, { homeId, userId, kind: "expense_receipt" });
    if (thumb !== storageId) await claimNewFile(ctx, thumb, { homeId, userId, kind: "expense_thumb" });
    outPhotos.push(storageId);
    outThumbs.push(thumb);
  }
  return { photos: outPhotos, thumbs: outThumbs };
}

/** Frees every receipt photo of an expense that has gone, through `discardFile`. */
export async function discardReceipts(
  ctx: MutationCtx,
  expense: Pick<Doc<"expenses">, "receipts" | "receipt_thumbs">,
): Promise<number> {
  const ids = new Set<Id<"_storage">>([...(expense.receipts ?? []), ...(expense.receipt_thumbs ?? [])]);
  for (const id of ids) await discardFile(ctx, id);
  return ids.size;
}

/**
 * Takes one receipt photo (and its small copy) off an expense and frees both.
 * For `removeReceipt` and `moderation:deleteContent`; no permission check.
 * Returns whether it was there.
 */
export async function detachReceipt(
  ctx: MutationCtx,
  expense: Doc<"expenses">,
  storageId: Id<"_storage">,
): Promise<boolean> {
  const photos = expense.receipts ?? [];
  const thumbs = expense.receipt_thumbs ?? [];
  const uploaders = expense.receipt_uploaders ?? [];
  let index = photos.indexOf(storageId);
  if (index === -1) index = thumbs.indexOf(storageId);
  if (index === -1) return false;
  const photo = photos[index];
  const thumb = thumbs[index];
  await ctx.db.patch(expense._id, {
    receipts: photos.filter((_, at) => at !== index),
    receipt_thumbs: thumbs.filter((_, at) => at !== index),
    receipt_uploaders: uploaders.filter((_, at) => at !== index),
  });
  await discardFile(ctx, photo);
  if (thumb && thumb !== photo) await discardFile(ctx, thumb);
  return true;
}

/**
 * Everything that hangs off an expense and goes with it: its receipts (through
 * `discardFile`), its comments, and its links to shopping items. The expense
 * row itself is the caller's to delete.
 */
export async function cascadeExpense(ctx: MutationCtx, expense: Doc<"expenses">): Promise<void> {
  await discardReceipts(ctx, expense);
  // Its documents (2.2.0): PDFs and anything else in `money_files`.
  await discardMoneyFiles(ctx, expense._id);
  // In batches until none are left: links are capped at MAX_TRIP_ITEMS per
  // expense and comments are few, so this is a pass or two.
  for (;;) {
    const links = await ctx.db
      .query("expense_trip_items")
      .withIndex("by_expense", (q) => q.eq("expense_id", expense._id))
      .take(MAX_TRIP_ITEMS);
    await Promise.all(links.map((r) => ctx.db.delete(r._id)));
    if (links.length < MAX_TRIP_ITEMS) break;
  }
  for (;;) {
    const comments = await ctx.db
      .query("expense_comments")
      .withIndex("by_expense", (q) => q.eq("expense_id", expense._id))
      .take(MAX_COMMENTS_DELETED);
    await Promise.all(comments.map((r) => ctx.db.delete(r._id)));
    if (comments.length < MAX_COMMENTS_DELETED) break;
  }
}

/**
 * Links shopping items to the expense they were bought with ("Done
 * shopping", Plus). A link, never a copy: the item keeps its own name and
 * state, and an item is on one expense at most (linking it again moves it).
 */
async function linkTripItems(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  expenseId: Id<"expenses">,
  itemIds: Id<"shopping_items">[],
): Promise<number> {
  const ids = [...new Set(itemIds)];
  if (ids.length > MAX_TRIP_ITEMS) throw new Error(`At most ${MAX_TRIP_ITEMS} items at once`);
  const items = await Promise.all(ids.map((id) => ctx.db.get(id)));
  for (const item of items) {
    if (!item || item.home_id !== homeId) throw new ConvexError({ code: "NOT_FOUND" });
  }
  // At most MAX_TRIP_ITEMS on one expense, counting what it already has.
  const existing = await ctx.db
    .query("expense_trip_items")
    .withIndex("by_expense", (q) => q.eq("expense_id", expenseId))
    .take(MAX_TRIP_ITEMS + 1);
  const already = new Set<string>(existing.map((l) => l.item_id));
  const adding = ids.filter((id) => !already.has(id)).length;
  if (existing.length + adding > MAX_TRIP_ITEMS) {
    throw new Error(`An expense holds at most ${MAX_TRIP_ITEMS} shopping items`);
  }
  const now = Date.now();
  for (const id of ids) {
    const old = await ctx.db
      .query("expense_trip_items")
      .withIndex("by_item", (q) => q.eq("item_id", id))
      .take(5);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    await ctx.db.insert("expense_trip_items", {
      home_id: homeId,
      expense_id: expenseId,
      item_id: id,
      created: now,
    });
  }
  return ids.length;
}

/**
 * An expense row as the ledger reads it: the document with the titles of the
 * event and the problem it was spent on, read through rather than copied.
 */
async function withLinkTitles(
  ctx: QueryCtx,
  homeId: Id<"homes">,
  rows: Doc<"expenses">[],
) {
  // Read through, not denormalised. `shopping_items` keeps a copy of the
  // event title because the shopping screen subscribes to items alone; the
  // ledger already reads its rows here, so one `get` per *distinct* event in
  // the month buys the same label without a copy that can go stale when the
  // party is renamed. A row whose event has since been deleted simply loses
  // its label — the money still moved, which is why the link was never an
  // owner.
  const titles = new Map<string, string | null>();
  const linked = [...new Set(rows.flatMap((e) => (e.event_id ? [e.event_id] : [])))];
  for (const [index, event] of (
    await Promise.all(linked.map((id) => ctx.db.get(id)))
  ).entries()) {
    titles.set(
      linked[index],
      event && event.home_id === homeId ? (event.title ?? "") : null,
    );
  }

  // The same read-through for money spent fixing something. Without it the
  // plumber's invoice is an unexplained line in the ledger and nothing says
  // that a leak in the bathroom is the reason for it — which is exactly the
  // gap the event label was added to close, one module over.
  const repairs = new Map<string, string | null>();
  const broken = [...new Set(rows.flatMap((e) => (e.issue_id ? [e.issue_id] : [])))];
  for (const [index, issue] of (
    await Promise.all(broken.map((id) => ctx.db.get(id)))
  ).entries()) {
    repairs.set(
      broken[index],
      issue && issue.home_id === homeId ? (issue.title ?? "") : null,
    );
  }

  // The first receipt's small copy, for the row's thumbnail (2.1.0). One
  // signed URL per row that has a receipt; most rows have none. An expense
  // with only documents (a PDF receipt, 2.2.0) shows the first one's small
  // copy instead; that read is skipped when every row has a photo or there
  // are no rows.
  const bare = rows.filter((e) => !(e.receipt_thumbs?.[0] ?? e.receipts?.[0]));
  const documents = new Map<string, { count: number; thumb: Id<"_storage"> | undefined }>();
  if (bare.length > 3) {
    for (const [id, summary] of await moneyFileSummary(ctx, homeId, "expense")) documents.set(id, summary);
  } else {
    // One expense's page, or a short list: its own rows, so the read does not
    // depend on every other expense's documents.
    for (const e of bare) {
      const files = await moneyFilesOf(ctx, e._id);
      documents.set(e._id, { count: files.length, thumb: files.find((f) => f.thumb)?.thumb });
    }
  }
  const thumbUrls = await Promise.all(
    rows.map((e) => {
      const thumb = e.receipt_thumbs?.[0] ?? e.receipts?.[0] ?? documents.get(e._id)?.thumb;
      return thumb ? ctx.storage.getUrl(thumb) : Promise.resolve(null);
    }),
  );

  return rows.map((e, i) => ({
    ...e,
    event_title: e.event_id ? (titles.get(e.event_id) ?? null) : null,
    issue_title: e.issue_id ? (repairs.get(e.issue_id) ?? null) : null,
    receipt_thumb_url: thumbUrls[i],
    // Documents on an expense with no receipt photo (2.2.0): the row's
    // paperclip when none of them has a small copy to show.
    file_count: documents.get(e._id)?.count ?? 0,
  }));
}

// ---------------------------------------------------------------------------
// Reads

/**
 * One month of the ledger, newest first.
 *
 * Month-scoped rather than "everything": the screen is driven by a month
 * scrubber, and a household two years in would otherwise ship its whole history
 * to draw one page.
 */
export const listExpenses = query({
  args: {
    homeId: v.id("homes"),
    year: v.number(),
    month: v.number(),
    tzOffsetMinutes: v.optional(v.number()),
  },
  handler: async (ctx, { homeId, year, month, tzOffsetMinutes }) => {
    await requireHomeMember(ctx, homeId);
    const offset = tzOffsetMinutes ?? 0;
    const start = monthStart(year, month, offset);
    const end = monthStart(year, month + 1, offset);

    const rows = await ctx.db
      .query("expenses")
      .withIndex("by_home_spent", (q) =>
        q.eq("home_id", homeId).gte("spent_at", start).lt("spent_at", end),
      )
      .order("desc")
      .collect();

    return await withLinkTitles(ctx, homeId, rows);
  },
});

/**
 * Expenses across the household's whole history whose title or note matches
 * `query`, best match first, at most fifty (title matches before note
 * matches). The same row shape as `listExpenses`, so the ledger draws them
 * with the same code. Free text is matched by the search index's own rules
 * (whole words, the last one as a prefix).
 */
export const search = query({
  args: {
    homeId: v.id("homes"),
    query: v.string(),
    currency: v.optional(v.string()),
    limit: v.optional(v.number()),
  },
  handler: async (ctx, { homeId, query: text, currency, limit }) => {
    await requireHomeMember(ctx, homeId);
    const wanted = text.trim().slice(0, 200);
    if (!wanted) return [];
    const cap = Math.max(1, Math.min(Math.floor(limit ?? MAX_SEARCH_RESULTS), MAX_SEARCH_RESULTS));

    const [byTitle, byNote] = await Promise.all([
      ctx.db
        .query("expenses")
        .withSearchIndex("search_title", (q) => {
          const scoped = q.search("title", wanted).eq("home_id", homeId);
          return currency ? scoped.eq("currency", currency) : scoped;
        })
        .take(cap),
      ctx.db
        .query("expenses")
        .withSearchIndex("search_note", (q) => {
          const scoped = q.search("note", wanted).eq("home_id", homeId);
          return currency ? scoped.eq("currency", currency) : scoped;
        })
        .take(cap),
    ]);

    const seen = new Set<string>();
    const rows: Doc<"expenses">[] = [];
    for (const e of [...byTitle, ...byNote]) {
      if (seen.has(e._id) || rows.length >= cap) continue;
      seen.add(e._id);
      rows.push(e);
    }
    return await withLinkTitles(ctx, homeId, rows);
  },
});

/** Every bill the household still keeps, soonest due first. */
export const listBills = query({
  args: { homeId: v.id("homes"), includeArchived: v.optional(v.boolean()) },
  handler: async (ctx, { homeId, includeArchived }) => {
    await requireHomeMember(ctx, homeId);
    const bills = await ctx.db
      .query("bills")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .collect();
    // How many documents each carries (2.2.0), for the paperclip on its row.
    const documents = bills.length > 0
      ? await moneyFileSummary(ctx, homeId, "bill")
      : new Map<string, { count: number }>();
    return bills
      .filter((b) => (includeArchived ? true : !b.is_archived))
      .sort((a, b) => a.due_date - b.due_date)
      .map((b) => ({ ...b, file_count: documents.get(b._id)?.count ?? 0 }));
  },
});

/**
 * One budget per category, as every build before 2.1.0 expects: they match a
 * budget to its spend by category alone (`BudgetProgress.id` is the
 * category), so two rows for groceries would draw one with the other's
 * spend. When a category has budgets in several currencies, the one written
 * last stands for it, the same one in `listBudgets` and `summary.budgets`,
 * which is what an older build saw before (setting it replaced the old one).
 */
function onePerCategory(budgets: Doc<"budgets">[]): Doc<"budgets">[] {
  const latest = new Map<string, Doc<"budgets">>();
  const at = (b: Doc<"budgets">) => b.updated ?? b.created ?? b._creationTime;
  for (const b of budgets) {
    const kept = latest.get(b.category);
    if (!kept || at(b) > at(kept) || (at(b) === at(kept) && b._id > kept._id)) {
      latest.set(b.category, b);
    }
  }
  return budgets.filter((b) => latest.get(b.category)?._id === b._id);
}

/**
 * The house's budgets. One per category unless `allCurrencies` (2.1.0), which
 * returns every row: a category can hold one per currency.
 */
export const listBudgets = query({
  args: { homeId: v.id("homes"), allCurrencies: v.optional(v.boolean()) },
  handler: async (ctx, { homeId, allCurrencies }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("budgets")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .collect();
    return allCurrencies ? rows : onePerCategory(rows);
  },
});

/**
 * Payment history, newest first: the most recent `limit` (20 by default, 100
 * at most), in one currency or all of them. Read by index, so it costs the
 * page and not the household's history.
 *
 * Paging back: pass the last row shown as `before` (its `settled_at`) and
 * `beforeCreationTime` (its `_creationTime`). Rows are ordered by
 * `settled_at`, then `_creationTime`, so payments that share a `settled_at`
 * are never skipped. `before` alone pages strictly below that time.
 */
export const listSettlements = query({
  args: {
    homeId: v.id("homes"),
    limit: v.optional(v.number()),
    currency: v.optional(v.string()),
    before: v.optional(v.number()),
    beforeCreationTime: v.optional(v.number()),
  },
  handler: async (ctx, { homeId, limit, currency, before, beforeCreationTime }) => {
    await requireHomeMember(ctx, homeId);
    const take = Math.max(1, Math.min(Math.floor(limit ?? 20), MAX_SETTLEMENT_PAGE));

    // One index range: all of the house (or one currency), optionally pinned
    // to one `settled_at` and below a creation time, or strictly below a
    // `settled_at`. `_creationTime` is every index's implicit last field.
    const page = (range: {
      at?: number;
      below?: number;
      createdBelow?: number;
    }) =>
      currency
        ? ctx.db
            .query("settlements")
            .withIndex("by_home_currency_settled", (q) => {
              const scoped = q.eq("home_id", homeId).eq("currency", currency);
              if (range.at !== undefined) {
                return scoped.eq("settled_at", range.at).lt("_creationTime", range.createdBelow ?? 0);
              }
              return range.below === undefined ? scoped : scoped.lt("settled_at", range.below);
            })
            .order("desc")
            .take(take)
        : ctx.db
            .query("settlements")
            .withIndex("by_home_settled", (q) => {
              const scoped = q.eq("home_id", homeId);
              if (range.at !== undefined) {
                return scoped.eq("settled_at", range.at).lt("_creationTime", range.createdBelow ?? 0);
              }
              return range.below === undefined ? scoped : scoped.lt("settled_at", range.below);
            })
            .order("desc")
            .take(take);

    if (before === undefined) return await page({});
    const ties =
      beforeCreationTime === undefined
        ? []
        : await page({ at: before, createdBelow: beforeCreationTime });
    if (ties.length >= take) return ties;
    const older = await page({ below: before });
    return [...ties, ...older].slice(0, take);
  },
});

/**
 * Everything the Finance screen draws, computed in one pass.
 *
 * Balances are all-time and the spend figures are month-scoped, and that
 * asymmetry is the point: what you owe somebody does not reset in January, but
 * what the household spent very much does.
 *
 * Cost, and the plan for it (audit wave 2, not done yet). This reads every
 * expense and settlement the house ever wrote, on every push. The all-time
 * parts are the balances (`netBalances`), the currency vote, and the event and
 * repair rollups (which show an old event or problem with spend however old).
 * The bounded version keeps the output identical:
 *   1. `finance_balances` (home, currency, user: paid, owed, sent, received)
 *      and `finance_currency_counts` (home, currency: expenses), written in
 *      the same transaction by every money write: create/update/remove
 *      expense, settle/removeSettlement, payBill, `demo.ts`, and the purge.
 *   2. A self-scheduling internal backfill per home, writing a `ledger_ready`
 *      mark on the home only when its rows sum to what this pass computes.
 *   3. `summary` reads the rows for a ready home; the month, the previous
 *      month and the six-month series by `by_home_spent` over six months;
 *      events and repairs by `by_event` / `by_issue` per id, with "has spend"
 *      kept as a per-home set of linked ids. Until every home is ready, this
 *      pass stays as the fallback.
 * Skipped in wave 1 because every money write would have to keep it exact on
 * the same deploy, and a drift there is a wrong balance on somebody's phone.
 */
export const summary = query({
  args: {
    homeId: v.id("homes"),
    year: v.number(),
    month: v.number(),
    tzOffsetMinutes: v.optional(v.number()),
    /**
     * Which currency the aggregates are about. Omitted means "whichever this
     * household mostly uses", which is what the screen opens on.
     *
     * Everything below is scoped to one currency because adding 500 lira to 20
     * dollars is not a number. A household that pays rent in one currency and a
     * holiday in another gets two sets of figures, and no conversion is
     * invented on its behalf.
     */
    currency: v.optional(v.string()),
  },
  handler: async (ctx, { homeId, year, month, tzOffsetMinutes, currency: wanted }) => {
    const caller = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    const offset = tzOffsetMinutes ?? 0;

    // Recent and upcoming events are read here rather than down in the events
    // section because a budgeted event is one of the things that decides which
    // currency this screen is *about* — see the vote below.
    const [allExpenses, allSettlements, allBills, budgets, recentEvents, openIssues] =
      await Promise.all([
      ctx.db.query("expenses").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db.query("settlements").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db.query("bills").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db.query("budgets").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db
        .query("events")
        .withIndex("by_home_series_end", (q) =>
          q
            .eq("home_id", homeId)
            .gte("series_end", monthStart(year, month - EVENT_LOOKBACK_MONTHS, offset)),
        )
        .collect(),
      // Every problem that is still wrong. Bounded by `is_open` rather than by
      // a date, because a problem is not over when its month is — the boiler
      // quoted in March is still costing money in June. Closed ones that money
      // was actually spent on are picked up by id below, the same way an old
      // event with receipts is.
      ctx.db
        .query("issues")
        .withIndex("by_home_open", (q) => q.eq("home_id", homeId).eq("is_open", true))
        .collect(),
    ]);

    // Every currency the household actually writes in, most-used first. The
    // screen offers these and nothing else — an empty picker of 150 ISO codes
    // is a worse answer than the three a household really uses.
    //
    // A budget set on an event votes like any other written amount. It did not
    // used to, and the omission hid it twice over: the event rollup is scoped
    // to the selected currency, so a party budgeted in the composer's default
    // currency was filtered out — and because that currency was in no ballot,
    // it was not in the picker either, so there was no way to switch to the
    // figures it had been dropped from. A household whose ledger was still
    // empty had no selected currency at all, and its only budgeted event fell
    // out of a screen that had nothing else to show.
    const votes = new Map<string, number>();
    const bump = (map: Map<string, number>, key: string, by: number) =>
      map.set(key, (map.get(key) ?? 0) + by);
    for (const e of allExpenses) bump(votes, e.currency, 1);
    for (const b of allBills) if (!b.is_archived) bump(votes, b.currency, 1);
    for (const b of budgets) bump(votes, b.currency, 1);
    for (const ev of recentEvents) {
      if (ev.budget != null && ev.budget > 0 && ev.currency) bump(votes, ev.currency, 1);
    }
    // And so does what a household expects a repair to cost. `cost_estimate`
    // is the same kind of statement as an event's budget — a cap on one thing,
    // in its own currency — and it was just as invisible here.
    for (const issue of openIssues) {
      if (issue.cost_estimate != null && issue.cost_estimate > 0 && issue.currency) {
        bump(votes, issue.currency, 1);
      }
    }
    const currencies = [...votes.entries()]
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .map(([code]) => code);

    // The asked-for currency, if the household uses it; otherwise its main one.
    const currency =
      wanted && (votes.has(wanted) || currencies.length === 0)
        ? wanted
        : (currencies[0] ?? wanted ?? null);

    const expenses = allExpenses.filter((e) => e.currency === currency);
    const settlements = allSettlements.filter((s) => s.currency === currency);

    const start = monthStart(year, month, offset);
    const end = monthStart(year, month + 1, offset);

    // --- Balances, all time ------------------------------------------------
    //
    // Positive means the household owes them. An expense credits whoever paid
    // and debits everyone it was split across; a settlement moves the same
    // money the other way without anything being spent.
    const { paid: paidAll, owed: owedAll, net } = netBalances(expenses, settlements);

    // --- The selected month ------------------------------------------------
    const inMonth = expenses.filter((e) => e.spent_at >= start && e.spent_at < end);
    const byCategory = new Map<string, number>();
    const paidMonth = new Map<string, number>();
    const shareMonth = new Map<string, number>();
    let monthTotal = 0;

    for (const e of inMonth) {
      monthTotal += e.amount;
      bump(byCategory, e.category ?? "other", e.amount);
      for (const p of payerParts(e)) bump(paidMonth, p.user_id, p.amount);
      for (const s of e.splits) bump(shareMonth, s.user_id, s.amount);
    }

    const prevStart = monthStart(year, month - 1, offset);
    const prevTotal = expenses
      .filter((e) => e.spent_at >= prevStart && e.spent_at < start)
      .reduce((acc, e) => acc + e.amount, 0);

    // --- Six months of history --------------------------------------------
    const buckets = new Map<string, number>();
    for (const e of expenses) bump(buckets, monthKey(e.spent_at, offset), e.amount);

    const series: { year: number; month: number; total: number }[] = [];
    for (let back = SERIES_MONTHS - 1; back >= 0; back--) {
      const at = new Date(Date.UTC(year, month - 1 - back, 1));
      const y = at.getUTCFullYear();
      const m = at.getUTCMonth() + 1;
      series.push({ year: y, month: m, total: buckets.get(`${y}-${m}`) ?? 0 });
    }

    // --- People ------------------------------------------------------------
    //
    // Built from the membership *plus* anyone carrying a balance, so a person
    // who has left the household still shows what is owed to or by them rather
    // than quietly taking the money with them.
    const members = (await balanceRows(ctx, home, net))
      .map(({ id, doc, isMember }) => ({
        userId: id,
        name: doc?.name ?? null,
        // Only the caller's own: an email is never a housemate's to read.
        email: emailFor(caller, doc),
        isMember,
        paid: paidAll.get(id) ?? 0,
        owed: owedAll.get(id) ?? 0,
        net: net.get(id) ?? 0,
        paidThisMonth: paidMonth.get(id) ?? 0,
        shareThisMonth: shareMonth.get(id) ?? 0,
      }));

    // --- Settling up -------------------------------------------------------
    const transfers = settleTransfers(members);

    // --- Budgets -----------------------------------------------------------
    //
    // Counted in the budget's *own* currency rather than the selected one. A
    // grocery budget set in lira is a statement about lira groceries, and it
    // must not fill up because somebody bought coffee in euros.
    const spentByCurrencyCategory = new Map<string, number>();
    for (const e of allExpenses) {
      if (e.spent_at < start || e.spent_at >= end) continue;
      bump(spentByCurrencyCategory, `${e.currency}|${e.category ?? "other"}`, e.amount);
    }
    const budgetRow = (b: Doc<"budgets">) => ({
      budgetId: b._id,
      category: b.category,
      limit: b.limit,
      currency: b.currency,
      spent: spentByCurrencyCategory.get(`${b.currency}|${b.category}`) ?? 0,
    });
    // `budgets` stays one row per category for builds that match by category
    // (see `onePerCategory`); `budgetsAll` (2.1.0) is every row, keyed by
    // `budgetId`, for builds that know a category can hold several.
    const budgetRows = onePerCategory(budgets).map(budgetRow);
    const allBudgetRows = budgets.map(budgetRow);

    // --- Events ------------------------------------------------------------
    //
    // The one place the calendar's money reaches Finance. Both halves of it
    // were already stored and neither was ever shown here: an event keeps its
    // own cap on its own document (`events.budget`, in the event's own
    // currency), and money spent on it is ordinary ledger rows carrying an
    // `event_id`. So a budget set for Saturday's party appeared nowhere in
    // Finance at all, and its expenses appeared as unexplained lines in the
    // ledger with nothing tying them to the party.
    //
    // Deliberately *not* month-scoped, unlike everything above. An expense for
    // an event is dated to the event — the composer does that on purpose — so
    // the deposit paid in March for an April party is in neither month you
    // would think to look in. An event is a thing with a beginning and an end,
    // and what it cost is a total over that, not over whichever month the
    // scrubber is parked on.
    const linkedByEvent = new Map<string, Doc<"expenses">[]>();
    for (const e of allExpenses) {
      if (!e.event_id) continue;
      const list = linkedByEvent.get(e.event_id);
      if (list) list.push(e);
      else linkedByEvent.set(e.event_id, [e]);
    }

    // `recentEvents` reaches back far enough that an event budgeted but not yet
    // spent on still shows — otherwise setting a budget and coming here to look
    // at it shows nothing until the first receipt lands. It is read at the top
    // of the handler, with the vote it takes part in.
    const eventDocs = new Map<string, Doc<"events">>();
    for (const ev of recentEvents) eventDocs.set(ev._id, ev);
    // An event with spend on it always shows, however old — the money is in
    // the ledger either way, and a row nobody can explain is worse than an old
    // one. Only the ones the window missed cost a read.
    const missing = [...linkedByEvent.keys()].filter((id) => !eventDocs.has(id));
    for (const ev of await Promise.all(
      missing.map((id) => ctx.db.get(id as Id<"events">)),
    )) {
      if (ev) eventDocs.set(ev._id, ev);
    }

    const eventRows = [...eventDocs.values()]
      .filter((ev) => ev.home_id === homeId)
      .map((ev) => {
        const linked = linkedByEvent.get(ev._id) ?? [];
        // The event's own currency wins; with none set it is whatever its
        // receipts were written in. The same rule its own plan card follows.
        const evCurrency = ev.currency ?? linked[0]?.currency ?? null;
        return {
          eventId: ev._id,
          title: ev.title ?? "",
          startsAt: ev.starts_at,
          kind: ev.kind ?? null,
          currency: evCurrency,
          budget: ev.budget ?? null,
          // Scoped to the event's own currency, like every other sum here.
          spent: linked
            .filter((e) => evCurrency === null || e.currency === evCurrency)
            .reduce((total, e) => total + e.amount, 0),
          // A count, not a sum, so it is not scoped — the same asymmetry the
          // overdue-bills badge follows.
          expenseCount: linked.length,
        };
      })
      // An event denominated in a currency this screen is not showing belongs
      // to the other set of figures, not to this one.
      .filter((row) => row.currency === currency)
      .filter((row) => row.budget !== null || row.expenseCount > 0)
      .sort((a, b) => b.startsAt - a.startsAt)
      .slice(0, MAX_EVENT_ROLLUP);

    // --- Repairs -----------------------------------------------------------
    //
    // The other half of the calendar's story, and it was missing for the same
    // reason. A house problem carries `cost_estimate` on its own document, in
    // its own currency, and the money actually spent fixing it is ordinary
    // ledger rows carrying an `issue_id`. The ledger already labels those rows
    // with the problem's title; what it could not say was whether the boiler
    // had eaten its estimate, because the estimate was never read here.
    //
    // Not month-scoped, for the reason events are not: a repair is a thing
    // with a beginning and an end. The deposit paid to the plumber in March
    // and the balance paid in May are one repair, not two months.
    const linkedByIssue = new Map<string, Doc<"expenses">[]>();
    for (const e of allExpenses) {
      if (!e.issue_id) continue;
      const list = linkedByIssue.get(e.issue_id);
      if (list) list.push(e);
      else linkedByIssue.set(e.issue_id, [e]);
    }

    const issueDocs = new Map<string, Doc<"issues">>();
    for (const issue of openIssues) issueDocs.set(issue._id, issue);
    // A problem that has been paid for always shows, fixed or not — the money
    // is in the ledger either way, and a row nobody can explain is worse than
    // a closed one. Only the ones `by_home_open` missed cost a read.
    const missingIssues = [...linkedByIssue.keys()].filter((id) => !issueDocs.has(id));
    for (const issue of await Promise.all(
      missingIssues.map((id) => ctx.db.get(id as Id<"issues">)),
    )) {
      if (issue) issueDocs.set(issue._id, issue);
    }

    const repairRows = [...issueDocs.values()]
      .filter((issue) => issue.home_id === homeId)
      .map((issue) => {
        const linked = linkedByIssue.get(issue._id) ?? [];
        // The problem's own currency wins; with none set it is whatever its
        // receipts were written in. The same rule its own money card follows.
        const isCurrency = issue.currency ?? linked[0]?.currency ?? null;
        return {
          issueId: issue._id,
          title: issue.title ?? "",
          severity: issue.severity ?? null,
          status: issue.status ?? null,
          isOpen: issue.is_open ?? true,
          currency: isCurrency,
          estimate: issue.cost_estimate ?? null,
          spent: linked
            .filter((e) => isCurrency === null || e.currency === isCurrency)
            .reduce((total, e) => total + e.amount, 0),
          // A count, not a sum, so it is not scoped — the same asymmetry the
          // overdue-bills badge follows.
          expenseCount: linked.length,
          lastActivityAt: issue.last_activity_at ?? issue._creationTime,
        };
      })
      .filter((row) => row.currency === currency)
      .filter((row) => row.estimate !== null || row.expenseCount > 0)
      .sort((a, b) => b.lastActivityAt - a.lastActivityAt)
      .slice(0, MAX_REPAIR_ROLLUP);

    return {
      year,
      month,
      currency,
      currencies,
      monthTotal,
      previousMonthTotal: prevTotal,
      expenseCount: inMonth.length,
      members,
      transfers,
      series,
      categories: [...byCategory.entries()]
        .map(([category, total]) => ({ category, total }))
        .sort((a, b) => b.total - a.total),
      budgets: budgetRows,
      budgetsAll: allBudgetRows,
      events: eventRows,
      repairs: repairRows,
      // No bill digest: the client has the whole bill list live and counts it
      // there. A count computed here would be scoped to one currency while the
      // list on screen is not, so "2 overdue" would sit above three overdue
      // rows.
    };
  },
});

// ---------------------------------------------------------------------------
// Expenses

export const createExpense = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    amount: v.number(),
    currency: v.string(),
    category: v.optional(financeCategory),
    paidBy: v.id("users"),
    spentAt: v.number(),
    /** `presence` (2.1.0, Plus) needs `presence`; the stored mode is never it. */
    mode: expenseSplitMode,
    participants: v.array(v.id("users")),
    weights: v.optional(
      v.array(v.object({ userId: v.id("users"), weight: v.number() })),
    ),
    exact: v.optional(
      v.array(v.object({ userId: v.id("users"), amount: v.number() })),
    ),
    note: v.optional(v.string()),
    billId: v.optional(v.id("bills")),
    /** Set when this was spent on something in the calendar. */
    eventId: v.optional(v.id("events")),
    /** Set when this was spent fixing something — the plumber, the part. */
    issueId: v.optional(v.id("issues")),
    // --- 2.1.0, all optional ------------------------------------------------
    /**
     * Several payers, parts summing to `amount`. Wins over `paidBy` (which
     * old builds always send; send the largest payer there).
     */
    payers: v.optional(v.array(payerRow)),
    /**
     * The receipt's lines. When any names people, the lines decide the split
     * (tax, tip or a discount shared in proportion) and `mode` is ignored.
     */
    items: v.optional(v.array(itemRow)),
    /** Receipt photos from `receiptUploadUrl`, at most four, with small copies. */
    receipts: v.optional(v.array(v.id("_storage"))),
    receiptThumbs: v.optional(v.array(v.id("_storage"))),
    /** With `mode: "presence"`: the house days to split by. */
    presence: v.optional(dayRange),
    /** A saved split of the house (Plus); wins over `mode`. */
    presetId: v.optional(v.id("split_presets")),
    /** "Done shopping" (Plus): the shopping items this paid for, linked. */
    fromShoppingTrip: v.optional(v.object({ itemIds: v.array(v.id("shopping_items")) })),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    // Expenses are free (owner, 2026-12-03): Money's basics are free; bills,
    // budgets and the history charts stay Plus.
    const amount = requireAmount(args.amount);

    const title = args.title.trim();
    if (!title) throw new Error("Give the expense a name");

    // An expense may only point at an event this household can see — otherwise
    // the event's plan would total money from a home it has no access to.
    if (args.eventId) {
      const event = await requireRef(ctx, args.eventId, "Event");
      requireSameHome(event, args.homeId, "Event");
    }
    // The same guard for a repair, and for the same reason: a problem's "what
    // it cost" must never total a receipt from a house it cannot see.
    if (args.issueId) {
      const issue = await requireRef(ctx, args.issueId, "Problem");
      requireSameHome(issue, args.homeId, "Problem");
    }
    if (args.fromShoppingTrip) await requirePro(ctx, home, "finance");

    const items = args.items ? cleanItems(args.items) : undefined;
    const paid = args.payers
      ? normalizePayers(amount, args.payers)
      : { paidBy: args.paidBy, payers: undefined };

    const touched = new Set<Id<"users">>([paid.paidBy, ...args.participants]);
    for (const p of paid.payers ?? []) touched.add(p.user_id);
    for (const w of args.weights ?? []) touched.add(w.userId);
    for (const e of args.exact ?? []) touched.add(e.userId);
    for (const i of items ?? []) for (const id of i.assigned_to ?? []) touched.add(id);
    await requireMembers(ctx, home, [...touched], "Expense");

    const split = await resolveExpenseSplit(ctx, home, amount, {
      mode: args.mode,
      participants: args.participants,
      weights: args.weights,
      exact: args.exact,
      items,
      presence: args.presence,
      presetId: args.presetId,
    });

    const receipts = await takeReceipts(
      ctx,
      home._id,
      user._id,
      args.receipts,
      args.receiptThumbs,
      MAX_RECEIPTS,
    );

    const now = Date.now();
    const id = await ctx.db.insert("expenses", {
      home_id: args.homeId,
      title,
      amount,
      currency: args.currency,
      category: args.category,
      paid_by: paid.paidBy,
      ...(paid.payers ? { payers: paid.payers } : {}),
      splits: split.splits,
      split_mode: split.split_mode,
      weights: split.weights,
      ...(split.split_source ? { split_source: split.split_source } : {}),
      ...(items && items.length > 0 ? { items } : {}),
      ...(receipts.photos.length > 0
        ? {
            receipts: receipts.photos,
            receipt_thumbs: receipts.thumbs,
            receipt_uploaders: receipts.photos.map(() => user._id),
          }
        : {}),
      note: args.note?.trim() || undefined,
      spent_at: args.spentAt,
      bill_id: args.billId,
      event_id: args.eventId,
      issue_id: args.issueId,
      created_by: user._id,
      created: now,
      updated: now,
    });

    if (args.fromShoppingTrip && args.fromShoppingTrip.itemIds.length > 0) {
      await linkTripItems(ctx, home._id, id, args.fromShoppingTrip.itemIds);
    }

    // Scheduled, never awaited: a mutation must not block on APNs, and a push
    // that fails must not roll the expense back. Addressed to the people it is
    // about (2.1.0): the whole house used to hear every coffee somebody else
    // split with one person. Filed in the feed for the same people.
    await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: expensePeople({ paid_by: paid.paidBy, payers: paid.payers, splits: split.splits, amount }),
      actor: user._id,
      homeId: args.homeId,
      title: user.name ? `${user.name} added an expense` : "New expense",
      body: `${title} · ${formatMoney(amount, args.currency)}`,
      category: "finance",
      topic: "finance.expenses",
      link: `expense:${id}`,
    });

    return id;
  },
});

export const updateExpense = mutation({
  args: {
    id: v.id("expenses"),
    title: v.optional(v.string()),
    amount: v.optional(v.number()),
    currency: v.optional(v.string()),
    category: v.optional(financeCategory),
    paidBy: v.optional(v.id("users")),
    spentAt: v.optional(v.number()),
    mode: v.optional(expenseSplitMode),
    participants: v.optional(v.array(v.id("users"))),
    weights: v.optional(
      v.array(v.object({ userId: v.id("users"), weight: v.number() })),
    ),
    exact: v.optional(
      v.array(v.object({ userId: v.id("users"), amount: v.number() })),
    ),
    note: v.optional(v.string()),
    /** `null` unlinks it from its event; absent leaves the link alone. */
    eventId: v.optional(v.union(v.id("events"), v.null())),
    /** `null` unlinks it from its problem; absent leaves the link alone. */
    issueId: v.optional(v.union(v.id("issues"), v.null())),
    // --- 2.1.0 ---------------------------------------------------------------
    /**
     * Several payers; `null` goes back to one (`paidBy`, else the largest).
     * Absent: kept, scaled to a new amount in proportion; a different
     * `paidBy` alone (an older build) makes it one payer again.
     */
    payers: v.optional(v.union(v.array(payerRow), v.null())),
    /**
     * The receipt's lines; `null` removes them. Absent: kept, and when they
     * decide the split and nothing else about the split is sent, the split is
     * worked out from them again for the new amount.
     */
    items: v.optional(v.union(v.array(itemRow), v.null())),
    presence: v.optional(dayRange),
    presetId: v.optional(v.id("split_presets")),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(args.id);
    if (!expense) throw new Error("Expense not found");
    const home = await requireDocHome(ctx, expense, "Expense");
    // Free, like createExpense.

    if (args.eventId) {
      const event = await requireRef(ctx, args.eventId, "Event");
      requireSameHome(event, home._id, "Event");
    }
    if (args.issueId) {
      const issue = await requireRef(ctx, args.issueId, "Problem");
      requireSameHome(issue, home._id, "Problem");
    }

    const amount = args.amount === undefined ? expense.amount : requireAmount(args.amount);

    // Who paid. Several payers are kept (and scaled to a new amount) unless
    // the caller says otherwise; an older build changing `paidBy` means one
    // payer, the one it names.
    let paidBy: Id<"users">;
    let payers: Doc<"expenses">["payers"];
    if (args.payers) {
      const paid = normalizePayers(amount, args.payers);
      paidBy = paid.paidBy;
      payers = paid.payers;
    } else if (args.payers === null || !expense.payers?.length) {
      paidBy = args.paidBy ?? expense.paid_by;
      payers = undefined;
    } else if (args.paidBy !== undefined && args.paidBy !== expense.paid_by) {
      paidBy = args.paidBy;
      payers = undefined;
    } else {
      const kept = rescalePayers(expense.payers, amount);
      paidBy = kept.paidBy;
      payers = kept.payers;
    }

    // The receipt's lines decide the split only while nobody asks for another
    // one. Every build sends the split it shows on an edit (mode and
    // participants at least), so a split sent without `items` is a person
    // choosing a different split: lines that decided the old one go (lines
    // assigned to nobody never decided anything and stay, for display).
    const otherSplitAsked =
      args.mode !== undefined ||
      args.participants !== undefined ||
      args.weights !== undefined ||
      args.exact !== undefined ||
      args.presence !== undefined ||
      args.presetId !== undefined;
    const items = itemsAfterEdit(expense.items, args.items, otherSplitAsked);

    // Re-resolving the split on every edit is the point: changing the total of
    // an equal split has to move everyone's share with it, and leaving the old
    // amounts in place is exactly how a ledger stops balancing.
    const participants =
      args.participants ?? expense.splits.map((s) => s.user_id);
    const splitAsked = otherSplitAsked || args.items !== undefined;
    const mode = args.mode ?? expense.split_mode;
    const weights =
      args.weights ??
      expense.weights?.map((w) => ({ userId: w.user_id, weight: w.weight }));
    const exact =
      args.exact ??
      (mode === "exact"
        ? expense.splits.map((s) => ({ userId: s.user_id, amount: s.amount }))
        : undefined);

    const touched = new Set<Id<"users">>([paidBy, ...participants]);
    for (const p of payers ?? []) touched.add(p.user_id);
    for (const w of weights ?? []) touched.add(w.userId);
    for (const e of exact ?? []) touched.add(e.userId);
    if (args.items) for (const i of items ?? []) for (const id of i.assigned_to ?? []) touched.add(id);
    await requireMembers(ctx, home, [...touched], "Expense");

    let split: ResolvedSplit;
    if (!splitAsked && itemsAssigned(items)) {
      // The receipt still decides: the same lines over the new amount.
      split = {
        splits: itemizedSplits(amount, items ?? [], participants),
        split_mode: "exact",
        weights: undefined,
        split_source: { kind: "items" },
      };
    } else if (!splitAsked) {
      // An exact split whose total changed cannot be carried over untouched —
      // `resolveSplits` refuses it, which is the correct answer. A presence or
      // preset split is stored as shares and so moves with the amount, and it
      // keeps saying where it came from.
      split = {
        splits: resolveSplits(amount, expense.split_mode, participants, weights, exact),
        split_mode: expense.split_mode,
        weights: weights?.map((w) => ({ user_id: w.userId, weight: w.weight })),
        split_source: expense.split_source,
      };
    } else {
      split = await resolveExpenseSplit(ctx, home, amount, {
        mode,
        participants,
        weights,
        exact,
        items,
        presence: args.presence,
        presetId: args.presetId,
      });
    }
    const splits = split.splits;

    const nextTitle = args.title?.trim() || expense.title;
    const nextCurrency = args.currency ?? expense.currency;
    await ctx.db.patch(args.id, {
      title: nextTitle,
      amount,
      currency: nextCurrency,
      category: args.category ?? expense.category,
      paid_by: paidBy,
      payers,
      splits,
      split_mode: split.split_mode,
      weights: split.weights,
      split_source: split.split_source,
      items: items && items.length > 0 ? items : undefined,
      note: args.note === undefined ? expense.note : args.note.trim() || undefined,
      spent_at: args.spentAt ?? expense.spent_at,
      event_id:
        args.eventId === undefined
          ? expense.event_id
          : (args.eventId ?? undefined),
      issue_id:
        args.issueId === undefined
          ? expense.issue_id
          : (args.issueId ?? undefined),
      updated: Date.now(),
    });

    // Somebody changed what you owe: the people in it before or after hear it.
    // Only for a change to the money (amount, currency, payer, who owes what,
    // the date); a new title or note is bookkeeping and stays quiet.
    const shares = (rows: Split[]) =>
      rows
        .map((r) => `${r.user_id}:${r.amount}`)
        .sort()
        .join(",");
    const after = { paid_by: paidBy, payers, splits, amount };
    const moneyChanged =
      amount !== expense.amount ||
      nextCurrency !== expense.currency ||
      shares(payerParts(after)) !== shares(payerParts(expense)) ||
      (args.spentAt ?? expense.spent_at) !== expense.spent_at ||
      shares(splits) !== shares(expense.splits);
    if (moneyChanged) await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: [...new Set([...expensePeople(expense), ...expensePeople(after)])],
      actor: user._id,
      homeId: home._id,
      title: user.name ? `${user.name} changed an expense` : "An expense changed",
      body: `${nextTitle ?? "Expense"} · ${formatMoney(amount, nextCurrency)}`,
      category: "finance",
      topic: "finance.expenses",
      link: `expense:${args.id}`,
    });
    return await ctx.db.get(args.id);
  },
});

export const removeExpense = mutation({
  args: { id: v.id("expenses") },
  handler: async (ctx, { id }) => {
    const expense = await ctx.db.get(id);
    // Already gone — another member got there first, which is not an error.
    if (!expense) return { ok: true };
    const user = await requireUser(ctx);
    const home = await requireDocHome(ctx, expense, "Expense");
    await ctx.db.delete(id);
    // Its receipts (a reported one is kept), comments and shopping links.
    await cascadeExpense(ctx, expense);
    // A deleted expense moves balances as much as a new one does.
    await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: expensePeople(expense),
      actor: user._id,
      homeId: home._id,
      title: user.name ? `${user.name} deleted an expense` : "An expense was deleted",
      body: `${expense.title ?? "Expense"} · ${formatMoney(expense.amount, expense.currency)}`,
      category: "finance",
      topic: "finance.expenses",
    });
    return { ok: true };
  },
});

// ---------------------------------------------------------------------------
// Receipts and the expense page (2.1.0, free)

/**
 * A one-shot URL to upload a receipt photo to, for `createExpense`'s
 * `receipts` or `attachReceipts`. Free: a receipt is part of the basics.
 */
export const receiptUploadUrl = mutation({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    return await ctx.storage.generateUploadUrl();
  },
});

/** Adds receipt photos to an expense, up to four in all. Any member may. */
export const attachReceipts = mutation({
  args: {
    id: v.id("expenses"),
    photos: v.array(v.id("_storage")),
    thumbs: v.optional(v.array(v.id("_storage"))),
  },
  handler: async (ctx, { id, photos, thumbs }) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(id);
    if (!expense) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, expense, "Expense");
    const have = expense.receipts ?? [];
    const room = MAX_RECEIPTS - have.length;
    if (room <= 0) throw new Error(`An expense keeps at most ${MAX_RECEIPTS} receipt photos`);
    const taken = await takeReceipts(ctx, home._id, user._id, photos, thumbs, room, have);
    if (taken.photos.length === 0) return { added: 0 };
    await ctx.db.patch(id, {
      receipts: [...have, ...taken.photos],
      receipt_thumbs: [...(expense.receipt_thumbs ?? have), ...taken.thumbs],
      receipt_uploaders: [
        ...(expense.receipt_uploaders ?? have.map(() => expense.created_by)),
        ...taken.photos.map(() => user._id),
      ],
      updated: Date.now(),
    });
    return { added: taken.photos.length };
  },
});

/**
 * Takes a receipt photo off an expense (either copy's id) and frees it. The
 * person who attached it, who paid, or who wrote the expense may.
 */
export const removeReceipt = mutation({
  args: { id: v.id("expenses"), storageId: v.id("_storage") },
  handler: async (ctx, { id, storageId }) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(id);
    if (!expense) return { removed: false };
    await requireDocHome(ctx, expense, "Expense");
    const index = Math.max(
      (expense.receipts ?? []).indexOf(storageId),
      (expense.receipt_thumbs ?? []).indexOf(storageId),
    );
    if (index === -1) return { removed: false };
    const uploader = expense.receipt_uploaders?.[index];
    const allowed =
      uploader === user._id ||
      expense.created_by === user._id ||
      payerParts(expense).some((p) => p.user_id === user._id);
    if (!allowed) throw new ConvexError({ code: "FORBIDDEN" });
    return { removed: await detachReceipt(ctx, expense, storageId) };
  },
});

/**
 * One expense in full, for its own page: the row as the ledger reads it, its
 * receipts with URLs, the shopping items it paid for, and the recurring rule
 * that wrote it. `null` when it has gone.
 */
export const detail = query({
  args: { id: v.id("expenses") },
  handler: async (ctx, { id }) => {
    const expense = await ctx.db.get(id);
    if (!expense) return null;
    const home = await requireDocHome(ctx, expense, "Expense");
    const [row] = await withLinkTitles(ctx, home._id, [expense]);
    const photos = expense.receipts ?? [];
    const thumbs = expense.receipt_thumbs ?? [];
    const receipts = await Promise.all(
      photos.map(async (photo, i) => {
        const thumb = thumbs[i] ?? photo;
        const [url, thumbUrl] = await Promise.all([
          ctx.storage.getUrl(photo),
          thumb === photo ? Promise.resolve(null) : ctx.storage.getUrl(thumb),
        ]);
        return {
          id: photo,
          thumbId: thumb,
          url,
          thumbUrl: thumbUrl ?? url,
          uploadedBy: expense.receipt_uploaders?.[i] ?? null,
        };
      }),
    );
    const links = await ctx.db
      .query("expense_trip_items")
      .withIndex("by_expense", (q) => q.eq("expense_id", id))
      .take(MAX_TRIP_ITEMS);
    const items = await Promise.all(links.map((l) => ctx.db.get(l.item_id)));
    const rule = expense.recurrence_id ? await ctx.db.get(expense.recurrence_id) : null;
    return {
      expense: row,
      payers: payerParts(expense),
      receipts,
      tripItems: links.map((l, i) => ({
        itemId: l.item_id,
        // A deleted item keeps its link until the expense goes; it has no name.
        name: items[i]?.name ?? null,
        isPurchased: items[i]?.is_purchased ?? null,
      })),
      recurrence: rule
        ? {
            id: rule._id,
            cycle: rule.cycle,
            nextAt: rule.next_at,
            active: rule.active,
          }
        : null,
      commentCount: expense.comment_count ?? 0,
    };
  },
});

/**
 * Links shopping items to an expense after the fact ("these were in that
 * shop"). Plus, like `fromShoppingTrip`. An item already on another expense
 * moves to this one.
 */
export const linkShoppingItems = mutation({
  args: { id: v.id("expenses"), itemIds: v.array(v.id("shopping_items")) },
  handler: async (ctx, { id, itemIds }) => {
    await requireUser(ctx);
    const expense = await ctx.db.get(id);
    if (!expense) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, expense, "Expense");
    await requirePro(ctx, home, "finance");
    return { linked: await linkTripItems(ctx, home._id, id, itemIds) };
  },
});

/** Takes shopping items off whatever expense they were linked to. Never refused. */
export const unlinkShoppingItems = mutation({
  args: { homeId: v.id("homes"), itemIds: v.array(v.id("shopping_items")) },
  handler: async (ctx, { homeId, itemIds }) => {
    await requireHomeMember(ctx, homeId);
    let removed = 0;
    for (const itemId of [...new Set(itemIds)].slice(0, MAX_TRIP_ITEMS)) {
      const rows = await ctx.db
        .query("expense_trip_items")
        .withIndex("by_item", (q) => q.eq("item_id", itemId))
        .take(5);
      for (const r of rows) {
        if (r.home_id !== homeId) continue;
        await ctx.db.delete(r._id);
        removed += 1;
      }
    }
    return { removed };
  },
});

// ---------------------------------------------------------------------------
// Settling up

/**
 * Records a payment between two people.
 *
 * Never behind Plus (2.1.0): a debt is the household's data, and a house
 * whose Plus lapsed has to be able to clear what it owes. Recorded by the
 * receiver, it is confirmed at once: they are the one who would say "got it".
 */
export const settle = mutation({
  args: {
    homeId: v.id("homes"),
    fromUser: v.id("users"),
    toUser: v.id("users"),
    amount: v.number(),
    currency: v.string(),
    note: v.optional(v.string()),
    settledAt: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    return await recordSettlement(ctx, user, home, args);
  },
});

/**
 * Writes a payment between two people and tells the house: `settle`'s body,
 * shared with a payment request marked paid (paymentRequests.ts), so the two
 * can never record a payment differently.
 */
export async function recordSettlement(
  ctx: MutationCtx,
  user: Doc<"users">,
  home: Doc<"homes">,
  args: {
    fromUser: Id<"users">;
    toUser: Id<"users">;
    amount: number;
    currency: string;
    note?: string;
    settledAt?: number;
  },
): Promise<Id<"settlements">> {
  const amount = requireAmount(args.amount);
  if (args.fromUser === args.toUser) {
    throw new Error("A payment needs two different people");
  }
  // At least one side lives here. The other may be somebody who has left or
  // deleted their account and still carries a balance (finance:summary
  // keeps their row for exactly this): settling it is how the house clears
  // it. A settlement grants nothing to the person it names.
  const members = new Set<string>(home.members ?? []);
  const fromIn = members.has(args.fromUser);
  const toIn = members.has(args.toUser);
  if (!fromIn && !toIn) {
    throw new Error("Settlement includes a user who is not a member of this home");
  }

  const now = Date.now();
  const byReceiver = user._id === args.toUser;
  const id = await ctx.db.insert("settlements", {
    home_id: home._id,
    from_user: args.fromUser,
    to_user: args.toUser,
    amount,
    currency: args.currency,
    note: args.note?.trim() || undefined,
    settled_at: args.settledAt ?? now,
    created_by: user._id,
    ...(byReceiver ? { confirmed_at: now, confirmed_by: user._id } : {}),
    created: now,
    updated: now,
  });

  await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
    homeId: home._id,
    actor: user._id,
    title: "Settled up",
    body: user.name ? `${user.name} recorded a payment` : "A payment was recorded",
    category: "finance",
    topic: "finance.expenses",
    planExempt: true,
  });

  return id;
}

/**
 * Takes a payment back: the undo, and the fix for one recorded by mistake.
 * Free, like recording it. Only somebody the payment is about (who paid, who
 * was paid, or who recorded it) may: a payment between two housemates is not
 * a third one's to erase. Old builds never call this.
 */
export const removeSettlement = mutation({
  args: { id: v.id("settlements") },
  handler: async (ctx, { id }) => {
    const row = await ctx.db.get(id);
    if (!row) return { ok: true };
    const user = await requireUser(ctx);
    await requireDocHome(ctx, row, "Settlement");
    if (user._id !== row.from_user && user._id !== row.to_user && user._id !== row.created_by) {
      throw new ConvexError({ code: "FORBIDDEN" });
    }
    await ctx.db.delete(id);
    return { ok: true };
  },
});

/**
 * The receiver's "got it". A record, not a gate: the balances moved when the
 * payment was recorded. Idempotent; tells whoever paid.
 */
export const confirmSettlement = mutation({
  args: { id: v.id("settlements") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, row, "Settlement");
    if (row.to_user !== user._id) {
      // Only the person who was paid can say they were.
      throw new ConvexError({ code: "FORBIDDEN" });
    }
    if (row.confirmed_at !== undefined) return await ctx.db.get(id);

    const now = Date.now();
    await ctx.db.patch(id, { confirmed_at: now, confirmed_by: user._id, updated: now });

    if (row.from_user !== user._id) {
      await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
        userIds: [row.from_user],
        actor: user._id,
        homeId: home._id,
        title: user.name ? `${user.name} got your payment` : "Payment received",
        body: formatMoney(row.amount, row.currency),
        category: "finance",
        topic: "finance.expenses",
        planExempt: true,
      });
    }
    return await ctx.db.get(id);
  },
});

/**
 * Reminds somebody that they owe the caller, in one currency.
 *
 * Only when they do, by the same settle-up plan the screen draws (a transfer
 * from them to the caller), and only once a day per pair and currency: a
 * nudge that can be sent every minute is harassment with a button. Free, like
 * every part of clearing a debt.
 *
 * Answers `sent` (with the amount), `tooSoon` (with when the next one may go)
 * or `nothingOwed`. Never a refusal for those, so the button can say why.
 */
export const nudge = mutation({
  args: { homeId: v.id("homes"), toUserId: v.id("users"), currency: v.string() },
  handler: async (ctx, { homeId, toUserId, currency }) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, homeId);
    if (toUserId === user._id) throw new Error("You can't nudge yourself");
    await requireMembers(ctx, home, [toUserId], "Reminder");

    const now = Date.now();
    const last = await ctx.db
      .query("finance_nudges")
      .withIndex("by_home", (q) =>
        q
          .eq("home_id", homeId)
          .eq("from_user", user._id)
          .eq("to_user", toUserId)
          .eq("currency", currency),
      )
      .unique();
    if (last && now - last.sent_at < NUDGE_INTERVAL_MS) {
      return { status: "tooSoon" as const, nextAt: last.sent_at + NUDGE_INTERVAL_MS };
    }

    // The same reading of the ledger `summary` does.
    const [expenses, settlements] = await Promise.all([
      ctx.db.query("expenses").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db.query("settlements").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
    ]);
    const { net } = netBalances(
      expenses.filter((e) => e.currency === currency),
      settlements.filter((s) => s.currency === currency),
    );
    const rows = (await balanceRows(ctx, home, net)).map(({ id }) => ({
      userId: id,
      net: net.get(id) ?? 0,
    }));
    const owed = settleTransfers(rows).find(
      (t) => t.from === toUserId && t.to === user._id,
    );
    if (!owed) return { status: "nothingOwed" as const };

    if (last) await ctx.db.patch(last._id, { sent_at: now });
    else {
      await ctx.db.insert("finance_nudges", {
        home_id: homeId,
        from_user: user._id,
        to_user: toUserId,
        currency,
        sent_at: now,
      });
    }

    const name = user.name?.trim();
    await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: [toUserId],
      actor: user._id,
      homeId,
      title: name ? `${name} reminds you` : "A reminder from your house",
      body: name
        ? `You owe ${name} ${formatMoney(owed.amount, currency)}`
        : `You owe ${formatMoney(owed.amount, currency)}`,
      category: "finance",
      topic: "finance.reminders",
      planExempt: true,
    });
    return { status: "sent" as const, amount: owed.amount };
  },
});

// ---------------------------------------------------------------------------
// Bills

export const createBill = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    amount: v.number(),
    currency: v.string(),
    category: v.optional(financeCategory),
    cycle: billCycle,
    dueDate: v.number(),
    responsible: v.optional(v.id("users")),
    autoSplit: v.optional(v.boolean()),
    reminders: v.optional(v.array(v.number())),
    /**
     * The day of the month it belongs to (1-31), for a monthly, quarterly or
     * yearly bill. Absent: the day `dueDate` falls on, on the house's
     * calendar. Send 31 for "the last day of every month".
     */
    anchorDay: v.optional(v.number()),
    /** The phone's offset from UTC, minutes east. Absent: UTC, as before. */
    tzOffset: v.optional(v.number()),
    /**
     * The phone's IANA zone ("Europe/Istanbul"). Wins over `tzOffset` when
     * the server can read it, so a bill keeps its time across daylight saving.
     */
    timeZone: v.optional(v.string()),
    /** Who shares a payment. Absent: everyone, equally. */
    splitMode: v.optional(billSplitMode),
    /** For `equal`: who is in it. */
    participants: v.optional(v.array(v.id("users"))),
    /** For `shares`: the weights. */
    weights: v.optional(weightRows),
    /**
     * Share each payment by the days of its cycle each person was not away
     * (2.1.0). Absent: no.
     */
    splitByAway: v.optional(v.boolean()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "finance");
    const amount = requireAmount(args.amount);
    const title = args.title.trim();
    if (!title) throw new Error("Give the bill a name");
    if (args.responsible) {
      await requireMembers(ctx, home, [args.responsible], "Bill");
    }
    const tzOffset = args.tzOffset === undefined ? undefined : requireTzOffset(args.tzOffset);
    const timeZone = cleanTimeZone(args.timeZone);
    const anchorDay = isMonthly(args.cycle)
      ? args.anchorDay !== undefined
        ? requireAnchorDay(args.anchorDay)
        : localDay(args.dueDate, zoneFor(timeZone, tzOffset))
      : undefined;
    const sharedWith = [...(args.participants ?? []), ...(args.weights ?? []).map((w) => w.userId)];
    if (sharedWith.length) await requireMembers(ctx, home, sharedWith, "Bill");
    const split = billSplitFields(amount, args.splitMode, args.participants, args.weights);

    const now = Date.now();
    const id = await ctx.db.insert("bills", {
      home_id: args.homeId,
      title,
      amount,
      currency: args.currency,
      category: args.category,
      cycle: args.cycle,
      due_date: args.dueDate,
      responsible: args.responsible,
      auto_split: args.autoSplit ?? true,
      is_archived: false,
      reminders: cleanReminders(args.reminders),
      reminded: [],
      anchor_day: anchorDay,
      tz_offset: tzOffset,
      time_zone: timeZone,
      ...split,
      ...(args.splitByAway ? { split_by_away: true } : {}),
      created_by: user._id,
      created: now,
      updated: now,
    });

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: args.homeId,
      actor: user._id,
      title: "New bill",
      body: title,
      category: "finance",
      topic: "finance.expenses",
    });

    return id;
  },
});

export const updateBill = mutation({
  args: {
    id: v.id("bills"),
    title: v.optional(v.string()),
    amount: v.optional(v.number()),
    currency: v.optional(v.string()),
    category: v.optional(financeCategory),
    cycle: v.optional(billCycle),
    dueDate: v.optional(v.number()),
    responsible: v.optional(v.id("users")),
    autoSplit: v.optional(v.boolean()),
    isArchived: v.optional(v.boolean()),
    reminders: v.optional(v.array(v.number())),
    /**
     * The day of the month (1-31); `null` lets it follow `dueDate` again.
     * Absent: kept, unless `dueDate` moves to another day, when it follows
     * the new date (what an older build editing the date means). Send it with
     * every `dueDate` that should keep a different anchor.
     */
    anchorDay: v.optional(v.union(v.number(), v.null())),
    /** The phone's offset from UTC, minutes east. Absent: kept. */
    tzOffset: v.optional(v.number()),
    /** The phone's IANA zone. Absent: kept. */
    timeZone: v.optional(v.string()),
    /** Who shares a payment; `null` goes back to everyone, equally. Absent: kept. */
    splitMode: v.optional(v.union(billSplitMode, v.null())),
    participants: v.optional(v.array(v.id("users"))),
    weights: v.optional(weightRows),
    /** Share by days not away (2.1.0). Absent: kept. */
    splitByAway: v.optional(v.boolean()),
  },
  handler: async (ctx, { id, anchorDay: askedAnchor, tzOffset: askedTz, timeZone: askedZone, splitMode, participants, weights, splitByAway, ...fields }) => {
    await requireUser(ctx);
    const bill = await ctx.db.get(id);
    if (!bill) throw new Error("Bill not found");
    const home = await requireDocHome(ctx, bill, "Bill");
    await requirePro(ctx, home, "finance");
    if (fields.responsible) {
      await requireMembers(ctx, home, [fields.responsible], "Bill");
    }

    const dueDate = fields.dueDate ?? bill.due_date;
    const amount = fields.amount === undefined ? bill.amount : requireAmount(fields.amount);
    const cycle = fields.cycle ?? bill.cycle;
    const tzOffset = askedTz === undefined ? bill.tz_offset : requireTzOffset(askedTz);
    const timeZone = askedZone === undefined ? bill.time_zone : cleanTimeZone(askedZone);
    const derived = localDay(dueDate, zoneFor(timeZone, tzOffset));
    const anchorDay = !isMonthly(cycle)
      ? undefined
      : typeof askedAnchor === "number"
        ? requireAnchorDay(askedAnchor)
        : askedAnchor === null || dueDate !== bill.due_date || bill.anchor_day === undefined
          ? derived
          : bill.anchor_day;

    // The split: replaced when a mode is sent, cleared with `null`, else kept
    // (and re-checked against a changed amount only when it is replaced).
    let split: Partial<ReturnType<typeof billSplitFields>> = {};
    if (splitMode === null) split = billSplitFields(amount, undefined, undefined, undefined);
    else if (splitMode !== undefined) {
      const sharedWith = [...(participants ?? []), ...(weights ?? []).map((w) => w.userId)];
      if (sharedWith.length) await requireMembers(ctx, home, sharedWith, "Bill");
      split = billSplitFields(amount, splitMode, participants, weights);
    }

    await ctx.db.patch(id, {
      title: fields.title?.trim() || bill.title,
      amount,
      currency: fields.currency ?? bill.currency,
      category: fields.category ?? bill.category,
      cycle,
      due_date: dueDate,
      anchor_day: anchorDay,
      tz_offset: tzOffset,
      time_zone: timeZone,
      ...split,
      split_by_away: splitByAway === undefined ? bill.split_by_away : splitByAway || undefined,
      responsible: fields.responsible ?? bill.responsible,
      auto_split: fields.autoSplit ?? bill.auto_split,
      is_archived: fields.isArchived ?? bill.is_archived,
      reminders:
        fields.reminders === undefined ? bill.reminders : cleanReminders(fields.reminders),
      // Moving the date opens a new cycle, so the nudges already sent for the
      // old one stop counting and the new ones are free to fire.
      reminded: prunedReminded(bill.reminded, dueDate),
      updated: Date.now(),
    });
    return await ctx.db.get(id);
  },
});

/**
 * Pays a bill: writes the expense it just became, and rolls the schedule on.
 *
 * One mutation rather than "add an expense, then edit the bill" by hand. A bill
 * that is paid but still says it is due is the single most confusing state this
 * screen can be in, and two round trips is exactly how a household gets there.
 */
export const payBill = mutation({
  args: {
    id: v.id("bills"),
    /** Who actually paid it. Defaults to whoever is tapping. */
    paidBy: v.optional(v.id("users")),
    /** Overrides the bill's own amount for a variable bill — power, water. */
    amount: v.optional(v.number()),
    paidAt: v.optional(v.number()),
    /**
     * The `due_date` the person was looking at when they tapped Pay.
     * - It is the bill's current due date: paid as normal (unless that is a
     *   one-off already paid, which answers `alreadyPaid`).
     * - It is the due date the last payment settled (somebody else paid it,
     *   or this tap arrived twice): nothing is written, `alreadyPaid: true`.
     * - Anything else (the date was edited since): refused with
     *   `ConvexError{code:"BILL_CHANGED", dueDate}`, so the phone can say
     *   "this bill changed, have a look" instead of paying a cycle nobody saw.
     */
    expectedDue: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const bill = await ctx.db.get(args.id);
    if (!bill) throw new Error("Bill not found");
    const home = await requireDocHome(ctx, bill, "Bill");
    await requirePro(ctx, home, "finance");

    // Paying twice is the one mistake here that moves money. With
    // `expectedDue`, a bill whose date has moved (or a one-off already paid
    // and put away) has been paid. Without it (older builds), a second
    // payment within seconds of the last is the same tap arriving twice.
    // Mutations are serialised, so two phones racing see each other's write.
    const now = Date.now();
    const expected = args.expectedDue;
    const repeat =
      expected !== undefined
        ? (expected === bill.last_paid_due && expected !== bill.due_date) ||
          // A one-off keeps its date when paid; paid and put away is paid.
          (expected === bill.due_date &&
            bill.cycle === "once" &&
            bill.is_archived === true &&
            bill.last_paid_at !== undefined)
        : bill.last_pay_written_at !== undefined &&
          now - bill.last_pay_written_at < REPEAT_PAY_WINDOW_MS;
    if (!repeat && expected !== undefined && expected !== bill.due_date) {
      throw new ConvexError({ code: "BILL_CHANGED", dueDate: bill.due_date });
    }
    if (repeat) {
      const last = bill.last_expense_id ? await ctx.db.get(bill.last_expense_id) : null;
      return {
        expenseId: last?._id ?? null,
        alreadyPaid: true,
        paidBy: last?.paid_by ?? null,
        paidAt: bill.last_paid_at ?? null,
        dueDate: bill.due_date,
      };
    }

    const amount = requireAmount(args.amount ?? bill.amount);
    const paidBy = args.paidBy ?? user._id;
    await requireMembers(ctx, home, [paidBy], "Bill");
    const paidAt = args.paidAt ?? now;

    // A shared bill splits across the household (or the people and shares
    // set on it); one somebody carries alone lands wholly on the person
    // responsible for it, so the household's spend still records it but
    // nobody is quietly put in debt for it.
    const members = home.members ?? [];
    const shared = bill.auto_split !== false && members.length > 0;
    let resolved: {
      splits: Split[];
      mode: "equal" | "shares" | "exact";
      weights?: { user_id: Id<"users">; weight: number }[];
    } = shared
      ? billSplits(bill, amount, members)
      : {
          splits: [{ user_id: bill.responsible ?? paidBy, amount }],
          mode: "exact" as const,
          weights: undefined,
        };

    // "A bill that knows you were away" (2.1.0): the same people and shares,
    // each scaled by the days of the cycle just ending that they were not
    // away. Worked out now and stored as shares, so it never changes later.
    let splitSource: Doc<"expenses">["split_source"];
    if (shared && bill.split_by_away && bill.cycle !== "once") {
      const zone = billZone(bill);
      const anchor = isMonthly(bill.cycle)
        ? (bill.anchor_day ?? localDay(bill.due_date, zone))
        : undefined;
      const start = previousDue(bill.due_date, bill.cycle, anchor, zone);
      const offset = zone(bill.due_date);
      const from = dayAt(start, offset);
      const to = dayAt(bill.due_date - 1, offset);
      const days = daysBetween(from, to, 400);
      const base =
        resolved.mode === "shares" && resolved.weights
          ? resolved.weights
          : resolved.splits.map((s) => ({ user_id: s.user_id, weight: 1 }));
      const away = await awayInRange(ctx, home, from, to);
      if (away.length > 0) {
        const { weights } = awayWeights(base, days, away);
        resolved = { splits: splitByWeight(amount, weights), mode: "shares", weights };
        splitSource = { kind: "away", from, to };
      }
    }

    const expenseId = await ctx.db.insert("expenses", {
      home_id: bill.home_id,
      title: bill.title ?? "Bill",
      amount,
      currency: bill.currency,
      category: bill.category,
      paid_by: paidBy,
      splits: resolved.splits,
      split_mode: resolved.mode,
      weights: resolved.weights,
      ...(splitSource ? { split_source: splitSource } : {}),
      spent_at: paidAt,
      bill_id: bill._id,
      created_by: user._id,
      created: now,
      updated: now,
    });

    // A one-off is done rather than due again; anything recurring moves to its
    // next date so the timeline never shows a bill that has just been paid.
    let dueDate = bill.due_date;
    if (bill.cycle === "once") {
      await ctx.db.patch(bill._id, {
        is_archived: true,
        last_paid_at: paidAt,
        last_expense_id: expenseId,
        last_pay_written_at: now,
        last_paid_due: bill.due_date,
        updated: now,
      });
    } else {
      // A bill from before anchors gets one now, from the date it is paying,
      // so it stops drifting from this payment on (it was rolled on UTC and
      // still is, without a `tz_offset`).
      const anchor = isMonthly(bill.cycle)
        ? (bill.anchor_day ?? localDay(bill.due_date, billZone(bill)))
        : undefined;
      dueDate = nextDue(bill.due_date, bill.cycle, anchor, billZone(bill));
      await ctx.db.patch(bill._id, {
        due_date: dueDate,
        anchor_day: anchor,
        last_paid_at: paidAt,
        last_expense_id: expenseId,
        last_pay_written_at: now,
        last_paid_due: bill.due_date,
        // A new cycle: every nudge sent for the one just paid is retired, so
        // the next round fires on its own schedule.
        reminded: prunedReminded(bill.reminded, dueDate),
        updated: now,
      });
    }

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: bill.home_id,
      actor: user._id,
      title: "Bill paid",
      body: user.name ? `${user.name} paid ${bill.title ?? "a bill"}` : (bill.title ?? "A bill was paid"),
      category: "finance",
      topic: "finance.expenses",
    });

    return { expenseId, alreadyPaid: false, paidBy, paidAt, dueDate };
  },
});

export const removeBill = mutation({
  args: { id: v.id("bills") },
  handler: async (ctx, { id }) => {
    const bill = await ctx.db.get(id);
    if (!bill) return { ok: true };
    await requireDocHome(ctx, bill, "Bill");
    // The expenses it produced keep their `bill_id`; they are history and stay.
    // Its own documents go with it (2.2.0).
    await discardMoneyFiles(ctx, id);
    await ctx.db.delete(id);
    return { ok: true };
  },
});

// ---------------------------------------------------------------------------
// Budgets

/** Sets (or replaces) the monthly ceiling for one category. */
export const setBudget = mutation({
  args: {
    homeId: v.id("homes"),
    category: financeCategory,
    limit: v.number(),
    currency: v.string(),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "finance");
    const limit = requireAmount(args.limit, "Budget");

    // One budget per category *and currency*. Setting groceries in euros
    // used to replace the lira one; now it stands beside it. A category holds
    // at most a handful of rows (one per currency the house uses).
    const existing = (
      await ctx.db
        .query("budgets")
        .withIndex("by_home_category", (q) =>
          q.eq("home_id", args.homeId).eq("category", args.category),
        )
        .take(50)
    ).find((b) => b.currency === args.currency);

    const now = Date.now();
    if (existing) {
      await ctx.db.patch(existing._id, { limit, updated: now });
      return existing._id;
    }
    return await ctx.db.insert("budgets", {
      home_id: args.homeId,
      category: args.category,
      limit,
      currency: args.currency,
      created_by: user._id,
      created: now,
      updated: now,
    });
  },
});

export const removeBudget = mutation({
  args: { id: v.id("budgets") },
  handler: async (ctx, { id }) => {
    const budget = await ctx.db.get(id);
    if (!budget) return { ok: true };
    await requireDocHome(ctx, budget, "Budget");
    await ctx.db.delete(id);
    return { ok: true };
  },
});

// ---------------------------------------------------------------------------
// The reminder sweep
//
// A bill is a date, and a date is only useful if something says it out loud
// before it passes. `crons.ts` runs this once a day; it looks for bills whose
// nudge falls today and pushes one notification per bill per nudge.
//
// Idempotence is the whole design. The sweep is naturally at-least-once — a
// retry, a redeploy, a clock that runs it twice — so every send is recorded
// against `<due_date>:<daysBefore>` and a key that is already there is skipped.
// Without that, a household with a rent reminder would be told about the rent
// every morning until they paid it.

/** One bill that is asking to be announced today. */
type DueNudge = {
  billId: Id<"bills">;
  homeId: Id<"homes">;
  key: string;
  title: string;
  amount: number;
  currency: string;
  /** Whole days until due; negative once it is late. */
  daysUntil: number;
};

/**
 * How far past its date the sweep still looks for a bill nobody has been told
 * about.
 *
 * The late nudge is recorded against `<due_date>:overdue`, so a bill that has
 * been announced once is never announced again however long it stays unpaid —
 * which means looking further back than this only ever re-reads bills that have
 * already had their nudge. The window exists for the other case: a stretch where
 * the cron did not run. Three months of it.
 */
const OVERDUE_SWEEP_DAYS = 90;

export const pendingReminders = internalQuery({
  args: {},
  handler: async (ctx): Promise<DueNudge[]> => {
    const now = Date.now();
    // Only the bills near enough their date to have anything to say. This
    // served every household in the deployment from one unindexed scan of the
    // whole `bills` table, so the daily sweep got slower with every account
    // that ever signed up — and a query gets one second, after which nobody's
    // reminders go out at all.
    const bills = await ctx.db
      .query("bills")
      .withIndex("by_due_date", (q) =>
        q
          .gte("due_date", now - OVERDUE_SWEEP_DAYS * DAY_MS)
          .lte("due_date", now + (MAX_REMINDER_DAYS + 1) * DAY_MS),
      )
      .collect();
    const due: DueNudge[] = [];

    for (const bill of bills) {
      if (bill.is_archived) continue;
      const sent = new Set(bill.reminded ?? []);
      // Counted on the house's calendar when the bill knows it, so "due
      // tomorrow" means the house's tomorrow; UTC days otherwise, as before.
      const zone = billZone(bill);
      const daysUntil = dayNumber(bill.due_date, zone) - dayNumber(now, zone);

      const fire = (suffix: string) => {
        const key = `${bill.due_date}:${suffix}`;
        if (sent.has(key)) return;
        due.push({
          billId: bill._id,
          homeId: bill.home_id,
          key,
          title: bill.title ?? "A bill",
          amount: bill.amount,
          currency: bill.currency,
          daysUntil,
        });
      };

      // The nudges the household actually asked for.
      for (const day of cleanReminders(bill.reminders)) {
        if (daysUntil === day) fire(String(day));
      }

      // And one late nudge, whether or not any were configured: a bill that
      // has quietly gone past its date is the case a reminder exists for.
      if (daysUntil < 0) fire("overdue");
    }

    return due;
  },
});

export const markReminded = internalMutation({
  args: { billId: v.id("bills"), key: v.string() },
  handler: async (ctx, { billId, key }) => {
    const bill = await ctx.db.get(billId);
    if (!bill) return;
    const reminded = bill.reminded ?? [];
    if (reminded.includes(key)) return;
    await ctx.db.patch(billId, { reminded: [...reminded, key] });
  },
});

/**
 * Announces every bill that is due for a nudge today.
 *
 * Marked as sent *before* the push goes out. A duplicate reminder is a worse
 * failure than a missed one — people mute an app that repeats itself, and the
 * bill is still on the screen either way.
 */
export const sweepReminders = internalAction({
  args: {},
  handler: async (ctx): Promise<{ sent: number }> => {
    const due: DueNudge[] = await ctx.runQuery(internal.finance.pendingReminders, {});
    let sent = 0;

    for (const nudge of due) {
      await ctx.runMutation(internal.finance.markReminded, {
        billId: nudge.billId,
        key: nudge.key,
      });
      await ctx.runAction(internal.push.notifyHome, {
        homeId: nudge.homeId,
        title: nudge.daysUntil < 0 ? "Bill overdue" : "Bill due soon",
        body: reminderBody(nudge),
        category: "finance",
        topic: "finance.reminders",
      });
      sent++;
    }

    return { sent };
  },
});

function reminderBody(nudge: DueNudge): string {
  // Minor units are not formatted here: the server has no locale, and the
  // notification is a nudge to open the screen rather than a statement of
  // account. The bill's name and its timing are what make it actionable.
  if (nudge.daysUntil < 0) {
    const late = -nudge.daysUntil;
    return `${nudge.title} was due ${late} ${late === 1 ? "day" : "days"} ago`;
  }
  if (nudge.daysUntil === 0) return `${nudge.title} is due today`;
  return `${nudge.title} is due in ${nudge.daysUntil} ${nudge.daysUntil === 1 ? "day" : "days"}`;
}

/**
 * One-off: settlements recorded before "got it" existed count as confirmed,
 * so nobody is asked to confirm a payment from last spring. Stamps
 * `confirmed_at` with when the row was written and leaves `confirmed_by`
 * empty (nobody tapped anything). Idempotent and self-scheduling:
 * `npx convex run finance:backfillConfirmed '{}'`.
 */
export const backfillConfirmed = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db
      .query("settlements")
      .paginate({ cursor: cursor ?? null, numItems: 200 });
    let stamped = 0;
    for (const row of page.page) {
      if (row.confirmed_at !== undefined) continue;
      await ctx.db.patch(row._id, { confirmed_at: row.created ?? row._creationTime });
      stamped++;
    }
    console.log(`backfillConfirmed: ${stamped} of ${page.page.length}`);
    if (!page.isDone) {
      await ctx.scheduler.runAfter(0, internal.finance.backfillConfirmed, {
        cursor: page.continueCursor,
      });
    }
  },
});
