// Recurring expenses (2.1.0, Plus): "Netflix, every month", "the cleaner,
// every week". A rule is a template copied from an expense, written again as
// an ordinary expense at every occurrence by the hourly sweep below.
//
// Not a bill. A bill is a schedule somebody pays by hand (and is reminded
// of); a recurring expense is money that leaves on its own, so the house only
// wants it in the ledger on the day. Each occurrence is its own expense, so
// editing or deleting one never touches the rule or the others.
//
// Idempotent per occurrence: the expense carries `recurrence_id` and
// `recurrence_at` (the occurrence's instant), the sweep looks for that pair
// before it writes, and `next_at` moves in the same transaction as the write.
// A missed run catches up at most three occurrences per rule; a longer gap
// (a paused rule, a lapsed Plus) is skipped, never dumped into the ledger.
//
// The calendar is the bills' (lib/money.ts `nextDue`): an anchor day for
// monthly and yearly, an IANA zone (daylight saving included) or a fixed
// offset, else UTC. A rule whose payer has left the house pauses itself.
// Pausing and removing are never refused; creating, editing and resuming
// are Plus, and a house without Plus writes nothing (its rules wait).

import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { proAllows, requirePro } from "./lib/pro";
import {
  type Payer,
  type Split,
  cleanTimeZone,
  formatMoney,
  localDay,
  nextDue,
  requireAmount,
  requireAnchorDay,
  requireTzOffset,
  rescalePayers,
  splitByWeight,
  splitEvenly,
  zoneFor,
} from "./lib/money";

const cycleArg = v.union(v.literal("weekly"), v.literal("monthly"), v.literal("yearly"));
type RuleCycle = "weekly" | "monthly" | "yearly";

/** Rules one house keeps at most. */
const MAX_RULES = 50;
/** Occurrences one rule may catch up in one run. */
const MAX_CATCHUP = 3;
/** Due rules one sweep transaction handles; it chains while there are more. */
const SWEEP_BATCH = 50;
/** Chained sweep runs per hour, at most. */
const SWEEP_MAX_ROUNDS = 20;

function ruleZone(rule: { time_zone?: string; tz_offset?: number }) {
  return zoneFor(rule.time_zone, rule.tz_offset);
}

/** The first occurrence after `after`, stepping from `from` by the rule's calendar. */
function firstAfter(
  from: number,
  after: number,
  cycle: RuleCycle,
  anchorDay: number | undefined,
  zone: (at: number) => number,
): number {
  let at = from;
  // Bounded: a weekly rule from ten years back is ~520 steps.
  for (let i = 0; i < 2000 && at <= after; i++) at = nextDue(at, cycle, anchorDay, zone);
  return at;
}

/**
 * The template's money for today's house: the stored split when everybody in
 * it still lives here, else the same kind of split over who is left. Null
 * when nobody who paid or nobody in the split is left (the rule pauses).
 */
export function occurrenceMoney(
  rule: Pick<
    Doc<"expense_recurrences">,
    "amount" | "paid_by" | "payers" | "split_mode" | "splits" | "weights"
  >,
  members: Id<"users">[],
): {
  paidBy: Id<"users">;
  payers: Payer[] | undefined;
  splits: Split[];
  /** The weights to store: the rule's, narrowed to who is left; only for a `shares` split. */
  weights: { user_id: Id<"users">; weight: number }[] | undefined;
} | null {
  const current = new Set<string>(members);
  let paidBy = rule.paid_by;
  let payers = rule.payers;
  if (payers && payers.some((p) => !current.has(p.user_id))) payers = undefined;
  if (!current.has(paidBy)) {
    if (!rule.payers) return null;
    const left = rule.payers.filter((p) => current.has(p.user_id));
    if (left.length === 0) return null;
    paidBy = left.reduce((a, b) => (b.amount > a.amount ? b : a)).user_id;
  }
  const people = rule.splits.map((s) => s.user_id);
  const sharesWeights =
    rule.split_mode === "shares" && rule.weights?.length
      ? rule.weights.filter((w) => current.has(w.user_id) && w.weight > 0)
      : undefined;
  if (people.every((id) => current.has(id))) {
    return { paidBy, payers, splits: rule.splits, weights: sharesWeights };
  }
  const left = people.filter((id) => current.has(id));
  if (left.length === 0) return null;
  if (rule.split_mode === "equal") {
    return { paidBy, payers, splits: splitEvenly(rule.amount, left), weights: undefined };
  }
  const weights = sharesWeights?.length
    ? sharesWeights
    : rule.splits
      .filter((s) => current.has(s.user_id))
      .map((s) => ({ user_id: s.user_id, weight: s.amount }));
  if (weights.length === 0) return null;
  return {
    paidBy,
    payers,
    splits: splitByWeight(rule.amount, weights),
    weights: sharesWeights?.length ? sharesWeights : undefined,
  };
}

/** A template's money carried to a new amount, the same kind of split. */
function rescaled(
  rule: Doc<"expense_recurrences">,
  amount: number,
): Pick<Doc<"expense_recurrences">, "splits" | "payers" | "weights" | "paid_by"> {
  const splits =
    rule.split_mode === "equal"
      ? splitEvenly(amount, rule.splits.map((s) => s.user_id))
      : rule.split_mode === "shares" && rule.weights?.length
        ? splitByWeight(amount, rule.weights)
        : splitByWeight(
            amount,
            rule.splits.map((s) => ({ user_id: s.user_id, weight: s.amount })),
          );
  return {
    splits,
    weights: rule.weights,
    ...(rule.payers
      ? (() => {
          const kept = rescalePayers(rule.payers, amount);
          return { payers: kept.payers, paid_by: kept.paidBy };
        })()
      : { payers: undefined, paid_by: rule.paid_by }),
  };
}

/** The template fields an expense gives a rule. */
function templateOf(expense: Doc<"expenses">) {
  return {
    title: expense.title ?? "Expense",
    amount: expense.amount,
    currency: expense.currency,
    category: expense.category,
    paid_by: expense.paid_by,
    payers: expense.payers,
    split_mode: expense.split_mode,
    splits: expense.splits,
    weights: expense.weights,
    note: expense.note,
    event_id: expense.event_id,
    issue_id: expense.issue_id,
  };
}

// ---------------------------------------------------------------------------
// Reads

/** The house's recurring expenses, soonest next first. Never refused. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("expense_recurrences")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(MAX_RULES);
    return rows.sort((a, b) => Number(b.active) - Number(a.active) || a.next_at - b.next_at);
  },
});

// ---------------------------------------------------------------------------
// Writes

/**
 * Makes an expense repeat (Plus): a rule copied from it, first written at the
 * next occurrence after now (counted from the expense's own date, so "the
 * 1st of every month" stays the 1st). The expense becomes the rule's first
 * occurrence. An expense that already repeats has its rule's schedule changed.
 */
export const set = mutation({
  args: {
    expenseId: v.id("expenses"),
    cycle: cycleArg,
    /** Day of the month (1-31) for monthly and yearly. Absent: the expense's day. */
    anchorDay: v.optional(v.number()),
    timeZone: v.optional(v.string()),
    tzOffset: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(args.expenseId);
    if (!expense) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, expense, "Expense");
    await requirePro(ctx, home, "finance");

    const tzOffset = args.tzOffset === undefined ? undefined : requireTzOffset(args.tzOffset);
    const timeZone = cleanTimeZone(args.timeZone);
    const zone = zoneFor(timeZone, tzOffset);
    const anchorDay =
      args.cycle === "weekly"
        ? undefined
        : args.anchorDay !== undefined
          ? requireAnchorDay(args.anchorDay)
          : localDay(expense.spent_at, zone);
    const now = Date.now();
    const nextAt = firstAfter(expense.spent_at, now, args.cycle, anchorDay, zone);

    const existing = expense.recurrence_id ? await ctx.db.get(expense.recurrence_id) : null;
    if (existing && existing.home_id === home._id) {
      await ctx.db.patch(existing._id, {
        cycle: args.cycle,
        anchor_day: anchorDay,
        time_zone: timeZone,
        tz_offset: tzOffset,
        next_at: firstAfter(existing.last_at ?? expense.spent_at, now, args.cycle, anchorDay, zone),
        updated: now,
      });
      return existing._id;
    }

    const count = await ctx.db
      .query("expense_recurrences")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(MAX_RULES);
    if (count.length >= MAX_RULES) {
      throw new Error(`A house keeps at most ${MAX_RULES} recurring expenses`);
    }

    const id = await ctx.db.insert("expense_recurrences", {
      home_id: home._id,
      ...templateOf(expense),
      cycle: args.cycle,
      anchor_day: anchorDay,
      time_zone: timeZone,
      tz_offset: tzOffset,
      next_at: nextAt,
      active: true,
      last_at: expense.spent_at,
      last_expense_id: expense._id,
      source_expense_id: expense._id,
      created_by: user._id,
      created: now,
      updated: now,
    });
    await ctx.db.patch(expense._id, { recurrence_id: id, recurrence_at: expense.spent_at });
    return id;
  },
});

/**
 * Edits a rule (Plus): what it writes from now on. Expenses it already wrote
 * keep what they were. `fromExpenseId` takes the whole template again from an
 * expense of the house (title, amount, payers, split), the way to change who
 * shares it.
 */
export const update = mutation({
  args: {
    id: v.id("expense_recurrences"),
    title: v.optional(v.string()),
    amount: v.optional(v.number()),
    note: v.optional(v.union(v.string(), v.null())),
    cycle: v.optional(cycleArg),
    /** `null` follows the next date's day again. */
    anchorDay: v.optional(v.union(v.number(), v.null())),
    timeZone: v.optional(v.string()),
    tzOffset: v.optional(v.number()),
    /** The next occurrence, moved by hand (must be in the future). */
    nextAt: v.optional(v.number()),
    fromExpenseId: v.optional(v.id("expenses")),
  },
  handler: async (ctx, args) => {
    await requireUser(ctx);
    const rule = await ctx.db.get(args.id);
    if (!rule) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, rule, "Recurring expense");
    await requirePro(ctx, home, "finance");

    let template: Partial<Doc<"expense_recurrences">> = {};
    if (args.fromExpenseId) {
      const source = await ctx.db.get(args.fromExpenseId);
      if (!source || source.home_id !== home._id) throw new ConvexError({ code: "NOT_FOUND" });
      template = templateOf(source);
    } else if (args.amount !== undefined && args.amount !== rule.amount) {
      const amount = requireAmount(args.amount);
      template = { amount, ...rescaled(rule, amount) };
    }
    const title = args.title?.trim();

    const cycle = args.cycle ?? rule.cycle;
    const tzOffset = args.tzOffset === undefined ? rule.tz_offset : requireTzOffset(args.tzOffset);
    const timeZone = args.timeZone === undefined ? rule.time_zone : cleanTimeZone(args.timeZone);
    const zone = zoneFor(timeZone, tzOffset);
    const now = Date.now();
    let nextAt = rule.next_at;
    if (args.nextAt !== undefined) {
      if (!Number.isFinite(args.nextAt) || args.nextAt <= now) {
        throw new Error("The next date has to be in the future");
      }
      nextAt = args.nextAt;
    }
    const anchorDay =
      cycle === "weekly"
        ? undefined
        : typeof args.anchorDay === "number"
          ? requireAnchorDay(args.anchorDay)
          : args.anchorDay === null || rule.anchor_day === undefined || args.nextAt !== undefined
            ? localDay(nextAt, zone)
            : rule.anchor_day;
    if (args.nextAt === undefined && (args.cycle !== undefined || args.anchorDay !== undefined)) {
      // A new schedule counts on from the last occurrence written.
      nextAt = firstAfter(rule.last_at ?? rule.next_at, now, cycle, anchorDay, zone);
    }

    await ctx.db.patch(args.id, {
      ...template,
      ...(title ? { title } : {}),
      ...(args.note !== undefined ? { note: args.note?.trim() || undefined } : {}),
      cycle,
      anchor_day: anchorDay,
      time_zone: timeZone,
      tz_offset: tzOffset,
      next_at: nextAt,
      updated: now,
    });
    return await ctx.db.get(args.id);
  },
});

/** Stops a rule writing, until resumed. Never refused. */
export const pause = mutation({
  args: { id: v.id("expense_recurrences") },
  handler: async (ctx, { id }) => {
    await requireUser(ctx);
    const rule = await ctx.db.get(id);
    if (!rule) throw new ConvexError({ code: "NOT_FOUND" });
    await requireDocHome(ctx, rule, "Recurring expense");
    if (!rule.active) return rule;
    const now = Date.now();
    await ctx.db.patch(id, { active: false, paused_at: now, updated: now });
    return await ctx.db.get(id);
  },
});

/** Starts a paused rule again from its next occurrence after now (Plus). */
export const resume = mutation({
  args: { id: v.id("expense_recurrences") },
  handler: async (ctx, { id }) => {
    await requireUser(ctx);
    const rule = await ctx.db.get(id);
    if (!rule) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, rule, "Recurring expense");
    await requirePro(ctx, home, "finance");
    if (rule.active) return rule;
    const now = Date.now();
    await ctx.db.patch(id, {
      active: true,
      paused_at: undefined,
      next_at: firstAfter(rule.next_at, now - 1, rule.cycle, rule.anchor_day, ruleZone(rule)),
      updated: now,
    });
    return await ctx.db.get(id);
  },
});

/** Deletes a rule. Never refused; the expenses it wrote stay, as history. */
export const remove = mutation({
  args: { id: v.id("expense_recurrences") },
  handler: async (ctx, { id }) => {
    const rule = await ctx.db.get(id);
    if (!rule) return { ok: true };
    await requireDocHome(ctx, rule, "Recurring expense");
    await ctx.db.delete(id);
    return { ok: true };
  },
});

// ---------------------------------------------------------------------------
// The sweep (crons.ts, hourly)

async function writeOccurrence(
  ctx: MutationCtx,
  rule: Doc<"expense_recurrences">,
  home: Doc<"homes">,
  at: number,
): Promise<Id<"expenses"> | null | "paused"> {
  const already = await ctx.db
    .query("expenses")
    .withIndex("by_recurrence", (q) => q.eq("recurrence_id", rule._id).eq("recurrence_at", at))
    .first();
  if (already) return null;
  const money = occurrenceMoney(rule, home.members ?? []);
  if (!money) return "paused";
  const now = Date.now();
  return await ctx.db.insert("expenses", {
    home_id: rule.home_id,
    title: rule.title,
    amount: rule.amount,
    currency: rule.currency,
    category: rule.category,
    paid_by: money.paidBy,
    ...(money.payers ? { payers: money.payers } : {}),
    splits: money.splits,
    split_mode: rule.split_mode,
    weights: money.weights,
    note: rule.note,
    spent_at: at,
    event_id: rule.event_id,
    issue_id: rule.issue_id,
    recurrence_id: rule._id,
    recurrence_at: at,
    created_by: rule.created_by,
    created: now,
    updated: now,
  });
}

/**
 * Writes every occurrence that is due. One batch of rules per transaction,
 * chaining while a full batch came back. See the top of the file.
 */
export const sweep = internalMutation({
  args: { round: v.optional(v.number()) },
  returns: v.object({ written: v.number(), more: v.boolean() }),
  handler: async (ctx, { round }) => {
    const n = round ?? 0;
    const now = Date.now();
    const due = await ctx.db
      .query("expense_recurrences")
      .withIndex("by_active_next", (q) => q.eq("active", true).lte("next_at", now))
      .take(SWEEP_BATCH);
    let written = 0;

    for (const rule of due) {
      const home = await ctx.db.get(rule.home_id);
      const zone = ruleZone(rule);
      const step = (at: number) => nextDue(at, rule.cycle, rule.anchor_day, zone);
      if (!home) {
        await ctx.db.delete(rule._id);
        continue;
      }
      // A house without Plus writes nothing; its rules wait, and when Plus
      // comes back they start from the next date, not with a backlog.
      if (!(await proAllows(ctx, home))) {
        await ctx.db.patch(rule._id, { next_at: firstAfter(rule.next_at, now, rule.cycle, rule.anchor_day, zone) });
        continue;
      }

      let at = rule.next_at;
      let last: { at: number; id: Id<"expenses"> } | null = null;
      let paused = false;
      for (let i = 0; i < MAX_CATCHUP && at <= now; i++) {
        const result = await writeOccurrence(ctx, rule, home, at);
        if (result === "paused") {
          paused = true;
          break;
        }
        if (result) {
          last = { at, id: result };
          written += 1;
        }
        at = step(at);
      }
      // Anything older than the catch-up is skipped, not written.
      if (at <= now) at = firstAfter(at, now, rule.cycle, rule.anchor_day, zone);

      await ctx.db.patch(rule._id, {
        next_at: at,
        ...(paused ? { active: false, paused_at: now } : {}),
        ...(last ? { last_at: last.at, last_expense_id: last.id } : {}),
        updated: now,
      });
      if (paused) {
        console.log(`financeRecurring:sweep paused ${rule._id}: nobody in it lives in the house`);
        continue;
      }
      if (last) {
        const money = occurrenceMoney(rule, home.members ?? []);
        const people = money
          ? [...new Set([money.paidBy, ...(money.payers ?? []).map((p) => p.user_id), ...money.splits.map((s) => s.user_id)])]
          : [];
        await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
          userIds: people,
          homeId: home._id,
          title: rule.title,
          body: `Added for this ${rule.cycle === "weekly" ? "week" : rule.cycle === "monthly" ? "month" : "year"} · ${formatMoney(rule.amount, rule.currency)}`,
          category: "finance",
          topic: "finance.expenses",
          link: `expense:${last.id}`,
        });
      }
    }

    const more = due.length === SWEEP_BATCH;
    if (written > 0) console.log(`financeRecurring:sweep round ${n}: wrote ${written}`);
    if (more && n + 1 < SWEEP_MAX_ROUNDS) {
      await ctx.scheduler.runAfter(0, internal.financeRecurring.sweep, { round: n + 1 });
    }
    return { written, more };
  },
});
