// What the money says, read only (2.1.0): the charts past the month, an
// event's ledger, bills on the calendar and the dock, the month in the house
// (and its push on the 1st), and a receipt's lines matched to the shopping
// list. Nothing here writes money.
//
// Every query is bounded by an index range and a cap, and none is refused for
// a house without Plus (Plus gates features, never data): the Plus ones say
// `plus` in their answer, and the screen decides. The monthly push is Plus.

import { v } from "convex/values";
import { internalMutation, query } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember } from "./lib/auth";
import { homeProStatus, proAllows } from "./lib/pro";
import { houseOffset } from "./lib/away";
import { nameKey } from "./lib/ingredients";
import {
  MONTH_NAMES,
  billZone,
  firstMorning,
  formatMoney,
  isMonthly,
  localDay,
  maybeFirstMorning,
  monthStart,
  netBalances,
  nextDue,
  payerParts,
  percentChange,
  previousMonth,
  settleTransfers,
} from "./lib/money";

/** Months the charts read at most. */
const MAX_CHART_MONTHS = 24;
/** Expenses one chart read looks at, at most; `truncated` says when it stopped. */
const MAX_CHART_ROWS = 8000;
/** Events and problems the charts list, the biggest spend first. */
const MAX_CHART_LINKS = 20;
/** Expenses one event's ledger reads. */
const MAX_EVENT_EXPENSES = 500;
/** The widest window `billsInRange` answers for. */
const MAX_BILL_RANGE_MS = 92 * 24 * 60 * 60 * 1000;
/** Occurrences one bill contributes to a window, at most. */
const MAX_BILL_OCCURRENCES = 60;
/** Expenses one month's report reads (two months: this one and the one before). */
const MAX_REPORT_ROWS = 4000;
/** Recently bought shopping items a receipt is matched against. */
const MAX_BOUGHT = 500;
/** Homes one report sweep transaction looks at. */
const REPORT_PAGE = 20;

const bump = (map: Map<string, number>, key: string, by: number) =>
  map.set(key, (map.get(key) ?? 0) + by);

/** The currency used most among these expenses, or null. */
function mainCurrency(expenses: Doc<"expenses">[]): string | null {
  const votes = new Map<string, number>();
  for (const e of expenses) bump(votes, e.currency, 1);
  return [...votes.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))[0]?.[0] ?? null;
}

// ---------------------------------------------------------------------------
// Charts (Plus)

/**
 * Monthly totals for the last `months` months up to and including
 * `year`/`month` (24 at most), in one currency: per category and per person
 * (what they paid, what their share was), and the events and problems money
 * went on in that window. `currency` absent: the one used most in the window.
 */
export const charts = query({
  args: {
    homeId: v.id("homes"),
    year: v.number(),
    month: v.number(),
    months: v.optional(v.number()),
    currency: v.optional(v.string()),
    tzOffsetMinutes: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const home = await requireHomeMember(ctx, args.homeId);
    const count = Math.max(1, Math.min(Math.floor(args.months ?? 12), MAX_CHART_MONTHS));
    const offset = args.tzOffsetMinutes ?? 0;
    const start = monthStart(args.year, args.month - count + 1, offset);
    const end = monthStart(args.year, args.month + 1, offset);
    const rows = await ctx.db
      .query("expenses")
      .withIndex("by_home_spent", (q) =>
        q.eq("home_id", args.homeId).gte("spent_at", start).lt("spent_at", end),
      )
      .take(MAX_CHART_ROWS + 1);
    const truncated = rows.length > MAX_CHART_ROWS;
    const window = truncated ? rows.slice(0, MAX_CHART_ROWS) : rows;
    const currencies = [...new Set(window.map((e) => e.currency))];
    const currency = args.currency ?? mainCurrency(window);
    const expenses = window.filter((e) => e.currency === currency);

    const series = [];
    for (let back = count - 1; back >= 0; back--) {
      const at = new Date(Date.UTC(args.year, args.month - 1 - back, 1));
      const y = at.getUTCFullYear();
      const m = at.getUTCMonth() + 1;
      const from = monthStart(y, m, offset);
      const to = monthStart(y, m + 1, offset);
      const inMonth = expenses.filter((e) => e.spent_at >= from && e.spent_at < to);
      const byCategory = new Map<string, number>();
      const paid = new Map<string, number>();
      const share = new Map<string, number>();
      let total = 0;
      for (const e of inMonth) {
        total += e.amount;
        bump(byCategory, e.category ?? "other", e.amount);
        for (const p of payerParts(e)) bump(paid, p.user_id, p.amount);
        for (const s of e.splits) bump(share, s.user_id, s.amount);
      }
      const people = new Set([...paid.keys(), ...share.keys()]);
      series.push({
        year: y,
        month: m,
        total,
        count: inMonth.length,
        categories: [...byCategory.entries()]
          .map(([category, value]) => ({ category, total: value }))
          .sort((a, b) => b.total - a.total),
        people: [...people].map((userId) => ({
          userId: userId as Id<"users">,
          paid: paid.get(userId) ?? 0,
          share: share.get(userId) ?? 0,
        })),
      });
    }

    // Spend per event and per problem in the window, titles read through.
    const byEvent = new Map<string, number>();
    const byIssue = new Map<string, number>();
    for (const e of expenses) {
      if (e.event_id) bump(byEvent, e.event_id, e.amount);
      if (e.issue_id) bump(byIssue, e.issue_id, e.amount);
    }
    const top = (map: Map<string, number>) =>
      [...map.entries()].sort((a, b) => b[1] - a[1]).slice(0, MAX_CHART_LINKS);
    const events = await Promise.all(
      top(byEvent).map(async ([id, spent]) => {
        const doc = await ctx.db.get(id as Id<"events">);
        return {
          eventId: id as Id<"events">,
          title: doc && doc.home_id === home._id ? (doc.title ?? "") : null,
          spent,
        };
      }),
    );
    const issues = await Promise.all(
      top(byIssue).map(async ([id, spent]) => {
        const doc = await ctx.db.get(id as Id<"issues">);
        return {
          issueId: id as Id<"issues">,
          title: doc && doc.home_id === home._id ? (doc.title ?? "") : null,
          spent,
        };
      }),
    );

    return {
      currency,
      currencies,
      months: series,
      events,
      issues,
      truncated,
      plus: await proAllows(ctx, home),
    };
  },
});

// ---------------------------------------------------------------------------
// An event's ledger

/**
 * The money of one event, as a small ledger of its own: its budget against
 * what was spent (in the event's currency), who paid and whose share, the
 * balances among the people in it and the fewest payments that clear them
 * (display: settling is `finance:settle`, in the house's ledger, as always),
 * and the expenses themselves. `null` when the event has gone.
 */
export const eventLedger = query({
  args: { eventId: v.id("events") },
  handler: async (ctx, { eventId }) => {
    const event = await ctx.db.get(eventId);
    if (!event) return null;
    const home = await requireDocHome(ctx, event, "Event");
    const linked = await ctx.db
      .query("expenses")
      .withIndex("by_event", (q) => q.eq("event_id", eventId))
      .take(MAX_EVENT_EXPENSES);
    const mine = linked.filter((e) => e.home_id === home._id);
    const currency = event.currency ?? mainCurrency(mine);
    const expenses = mine.filter((e) => e.currency === currency);
    const { paid, owed, net } = netBalances(expenses, []);
    const people = [...new Set([...paid.keys(), ...owed.keys()])].map((userId) => ({
      userId: userId as Id<"users">,
      paid: paid.get(userId) ?? 0,
      share: owed.get(userId) ?? 0,
      net: net.get(userId) ?? 0,
    }));
    const spent = expenses.reduce((acc, e) => acc + e.amount, 0);
    return {
      eventId,
      title: event.title ?? "",
      startsAt: event.starts_at,
      currency,
      budget: event.budget ?? null,
      spent,
      left: event.budget != null ? event.budget - spent : null,
      people,
      transfers: settleTransfers(people),
      // Counted, not summed, when in another currency: the same asymmetry
      // `finance:summary` keeps.
      otherCurrencyCount: mine.length - expenses.length,
      expenses: expenses
        .sort((a, b) => b.spent_at - a.spent_at)
        .map((e) => ({
          _id: e._id,
          title: e.title ?? "",
          amount: e.amount,
          paidBy: e.paid_by,
          payers: payerParts(e),
          spentAt: e.spent_at,
        })),
      plus: await proAllows(ctx, home),
    };
  },
});

// ---------------------------------------------------------------------------
// Bills on the calendar and the dock

/**
 * Every due date of the house's bills from `from` to `to` (92 days at most),
 * projected forward on each bill's own calendar (the same `nextDue` paying it
 * uses), soonest first. Nothing is written: the calendar and the dock draw
 * these beside events, and paying stays `finance:payBill`. `isNext` marks a
 * bill's current due date (the one a payment settles); `overdue` is a current
 * due date already past.
 */
export const billsInRange = query({
  args: { homeId: v.id("homes"), from: v.number(), to: v.number() },
  handler: async (ctx, { homeId, from, to }) => {
    const home = await requireHomeMember(ctx, homeId);
    const end = Math.min(to, from + MAX_BILL_RANGE_MS);
    const now = Date.now();
    const bills = await ctx.db
      .query("bills")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(500);
    const out: {
      billId: Id<"bills">;
      title: string;
      amount: number;
      currency: string;
      category: string | null;
      dueAt: number;
      isNext: boolean;
      overdue: boolean;
      responsible: Id<"users"> | null;
    }[] = [];
    for (const bill of bills) {
      if (bill.is_archived) continue;
      const zone = billZone(bill);
      const anchor = isMonthly(bill.cycle)
        ? (bill.anchor_day ?? localDay(bill.due_date, zone))
        : undefined;
      let at = bill.due_date;
      for (let i = 0; i < MAX_BILL_OCCURRENCES * 4 && at <= end; i++) {
        // An overdue current date is shown on the day the range opens with.
        const isNext = at === bill.due_date;
        if (at >= from || (isNext && at < from && from <= now)) {
          out.push({
            billId: bill._id,
            title: bill.title ?? "",
            amount: bill.amount,
            currency: bill.currency,
            category: bill.category ?? null,
            dueAt: at,
            isNext,
            overdue: isNext && at < now,
            responsible: bill.responsible ?? null,
          });
          if (out.filter((o) => o.billId === bill._id).length >= MAX_BILL_OCCURRENCES) break;
        }
        if (bill.cycle === "once") break;
        const next = nextDue(at, bill.cycle, anchor, zone);
        if (next <= at) break;
        at = next;
      }
    }
    out.sort((a, b) => a.dueAt - b.dueAt);
    return { bills: out, plus: await proAllows(ctx, home) };
  },
});

// ---------------------------------------------------------------------------
// The month in the house (Plus)

async function buildMonthReport(
  ctx: QueryCtx,
  home: Doc<"homes">,
  year: number,
  month: number,
  offset: number,
  wanted?: string,
) {
  const start = monthStart(year, month, offset);
  const end = monthStart(year, month + 1, offset);
  const prevStart = monthStart(year, month - 1, offset);
  const [rows, settlementRows, budgets] = await Promise.all([
    ctx.db
      .query("expenses")
      .withIndex("by_home_spent", (q) =>
        q.eq("home_id", home._id).gte("spent_at", prevStart).lt("spent_at", end),
      )
      .take(MAX_REPORT_ROWS),
    ctx.db
      .query("settlements")
      .withIndex("by_home_settled", (q) =>
        q.eq("home_id", home._id).gte("settled_at", start).lt("settled_at", end),
      )
      .take(1000),
    ctx.db.query("budgets").withIndex("by_home", (q) => q.eq("home_id", home._id)).take(100),
  ]);
  const thisMonthAll = rows.filter((e) => e.spent_at >= start);
  const currency = wanted ?? mainCurrency(thisMonthAll) ?? mainCurrency(rows);
  const current = thisMonthAll.filter((e) => e.currency === currency);
  const previous = rows.filter((e) => e.spent_at < start && e.currency === currency);

  const byCategory = new Map<string, number>();
  const prevByCategory = new Map<string, number>();
  const paid = new Map<string, number>();
  const share = new Map<string, number>();
  let total = 0;
  let billsTotal = 0;
  let billsCount = 0;
  for (const e of current) {
    total += e.amount;
    bump(byCategory, e.category ?? "other", e.amount);
    for (const p of payerParts(e)) bump(paid, p.user_id, p.amount);
    for (const s of e.splits) bump(share, s.user_id, s.amount);
    if (e.bill_id) {
      billsCount += 1;
      billsTotal += e.amount;
    }
  }
  let prevTotal = 0;
  for (const e of previous) {
    prevTotal += e.amount;
    bump(prevByCategory, e.category ?? "other", e.amount);
  }
  const categories = [...byCategory.entries()]
    .map(([category, value]) => ({
      category,
      total: value,
      previous: prevByCategory.get(category) ?? 0,
      change: percentChange(value, prevByCategory.get(category) ?? 0),
    }))
    .sort((a, b) => b.total - a.total);
  const people = [...new Set([...paid.keys(), ...share.keys()])].map((userId) => ({
    userId: userId as Id<"users">,
    paid: paid.get(userId) ?? 0,
    share: share.get(userId) ?? 0,
    net: (paid.get(userId) ?? 0) - (share.get(userId) ?? 0),
  }));
  const settlements = settlementRows.filter((s) => s.currency === currency);
  return {
    year,
    month,
    currency,
    total,
    count: current.length,
    previousTotal: prevTotal,
    change: percentChange(total, prevTotal),
    categories,
    topCategories: categories.slice(0, 3).map((c) => c.category),
    people: people.sort((a, b) => b.paid - a.paid),
    bills: { count: billsCount, total: billsTotal },
    settlements: {
      count: settlements.length,
      total: settlements.reduce((acc, s) => acc + s.amount, 0),
    },
    budgets: budgets
      .filter((b) => b.currency === currency)
      .map((b) => {
        const spent = byCategory.get(b.category) ?? 0;
        return { category: b.category, limit: b.limit, spent, over: spent > b.limit };
      }),
  };
}

/**
 * One month of the house's money, for the report card: totals by category
 * (and against the month before), the top three, who paid and whose share it
 * was, bills paid, payments made, and every budget's result. In one currency:
 * `currency`, else the one used most that month.
 */
export const monthReport = query({
  args: {
    homeId: v.id("homes"),
    year: v.number(),
    month: v.number(),
    tzOffsetMinutes: v.optional(v.number()),
    currency: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const home = await requireHomeMember(ctx, args.homeId);
    const report = await buildMonthReport(
      ctx,
      home,
      args.year,
      args.month,
      args.tzOffsetMinutes ?? 0,
      args.currency,
    );
    return { ...report, plus: await proAllows(ctx, home) };
  },
});

/** The report as one push line: "Spent ₺4,200, 8% less than October. Most on groceries." */
function reportBody(
  report: Awaited<ReturnType<typeof buildMonthReport>>,
): string {
  const parts: string[] = [];
  const spent = `Spent ${formatMoney(report.total, report.currency ?? "EUR")}`;
  const before = MONTH_NAMES[(report.month + 10) % 12];
  if (report.change === null || report.change === 0) parts.push(`${spent}.`);
  else if (report.change < 0) parts.push(`${spent}, ${-report.change}% less than ${before}.`);
  else parts.push(`${spent}, ${report.change}% more than ${before}.`);
  const top = report.topCategories[0];
  if (top) parts.push(`Most on ${top}.`);
  if (report.bills.count > 0) {
    parts.push(`${report.bills.count} ${report.bills.count === 1 ? "bill" : "bills"} paid.`);
  }
  return parts.join(" ");
}

async function alreadySent(ctx: MutationCtx, homeId: Id<"homes">, month: string) {
  return await ctx.db
    .query("finance_reports_sent")
    .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("month", month))
    .first();
}

/**
 * The 1st's report push (crons.ts, hourly): to every member of a Plus house
 * that spent anything last month, between 09:00 and 11:59 house time on the
 * 1st, once (a `finance_reports_sent` row is written before the push is
 * scheduled). Only to builds from 2.1.0 (`minAppVersion`), which can switch
 * `finance.report` off. Every run outside the hours the 1st's morning can be
 * anywhere returns at once; inside them it pages through every home, the way
 * the Sunday digest does (digest.ts).
 */
export const runMonthReports = internalMutation({
  args: {
    cursor: v.optional(v.union(v.string(), v.null())),
    page: v.optional(v.number()),
    startedAt: v.optional(v.number()),
  },
  returns: v.object({ sent: v.number(), more: v.boolean() }),
  handler: async (ctx, { cursor, page, startedAt }) => {
    const now = startedAt ?? Date.now();
    if (!maybeFirstMorning(now)) return { sent: 0, more: false };
    const n = page ?? 0;
    // This page only finds the houses whose morning it is (two small reads
    // each); each house's report is its own transaction (`monthReportFor`),
    // so one house with a heavy month cannot stop the rest of the chain.
    const result = await ctx.db.query("homes").paginate({ cursor: cursor ?? null, numItems: REPORT_PAGE });
    let scheduled = 0;
    for (const home of result.page) {
      if ((home.members ?? []).length === 0 || home.demo_seed) continue;
      const tz = await houseOffset(ctx, home._id);
      if (!firstMorning(now, tz) || !firstMorning(Date.now(), tz)) continue;
      await ctx.scheduler.runAfter(0, internal.financeInsights.monthReportFor, {
        homeId: home._id,
        at: now,
        tz,
      });
      scheduled += 1;
    }
    const more = !result.isDone;
    if (more) {
      await ctx.scheduler.runAfter(0, internal.financeInsights.runMonthReports, {
        cursor: result.continueCursor,
        page: n + 1,
        startedAt: now,
      });
    }
    if (scheduled > 0) console.log(`financeInsights:runMonthReports page ${n}: ${scheduled} houses`);
    return { sent: scheduled, more };
  },
});

/**
 * One house's report push (scheduled by `runMonthReports`). The key is
 * written before the push is scheduled, so a retry or a second run sends
 * nothing twice.
 */
export const monthReportFor = internalMutation({
  args: { homeId: v.id("homes"), at: v.number(), tz: v.number() },
  returns: v.boolean(),
  handler: async (ctx, { homeId, at, tz }) => {
    const home = await ctx.db.get(homeId);
    if (!home || (home.members ?? []).length === 0) return false;
    const { year, month } = previousMonth(at, tz);
    const key = `${year}-${String(month).padStart(2, "0")}`;
    if (await alreadySent(ctx, home._id, key)) return false;
    if (!(await homeProStatus(ctx, home)).pro) return false;
    const report = await buildMonthReport(ctx, home, year, month, tz);
    await ctx.db.insert("finance_reports_sent", { home_id: home._id, month: key, sent_at: Date.now() });
    if (report.count === 0 || report.currency === null) return false;
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: home._id,
      title: `Your house's ${MONTH_NAMES[month - 1]}`,
      body: reportBody(report),
      category: "finance",
      topic: "finance.report",
      collapseId: `report-${home._id}-${key}`,
      // Older builds cannot switch `finance.report` off, so they never get it.
      minAppVersion: "2.1.0",
    });
    return true;
  },
});

/** Drops sent-report keys older than 14 months (crons.ts, daily). */
export const sweepReportKeys = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const cutoff = Date.now() - 14 * 31 * 24 * 60 * 60 * 1000;
    const old = await ctx.db
      .query("finance_reports_sent")
      .withIndex("by_sent", (q) => q.lt("sent_at", cutoff))
      .take(500);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    return { deleted: old.length };
  },
});

// ---------------------------------------------------------------------------
// Receipt lines and the shopping list

/** Whether two name keys are about the same thing: equal, or one's words all in the other. */
function sameThing(a: string, b: string): boolean {
  if (!a || !b) return false;
  if (a === b) return true;
  const wa = a.split(" ");
  const wb = new Set(b.split(" "));
  const shorter = wa.length <= wb.size ? wa : b.split(" ");
  const longer = wa.length <= wb.size ? wb : new Set(wa);
  return shorter.length > 0 && shorter.every((w) => w.length > 1 && longer.has(w));
}

/**
 * An expense's receipt lines matched to what the house ticked off the
 * shopping list lately (`days`, 14 by default, 60 at most), by the same name
 * rules the shopping list merges by (lib/ingredients.ts `nameKey`: case,
 * accents, plurals and "fresh" folded away). Per line: the matching items,
 * most recently ticked first. Read only; linking is `finance:linkShoppingItems`.
 */
export const receiptMatches = query({
  args: { expenseId: v.id("expenses"), days: v.optional(v.number()) },
  handler: async (ctx, { expenseId, days }) => {
    const expense = await ctx.db.get(expenseId);
    if (!expense) return null;
    const home = await requireDocHome(ctx, expense, "Expense");
    const window = Math.max(1, Math.min(Math.floor(days ?? 14), 60)) * 24 * 60 * 60 * 1000;
    const since = expense.spent_at - window;
    const until = expense.spent_at + 2 * 24 * 60 * 60 * 1000;
    const bought = (
      await ctx.db
        .query("shopping_items")
        .withIndex("by_home_purchased", (q) => q.eq("home_id", home._id).eq("is_purchased", true))
        .order("desc")
        .take(MAX_BOUGHT)
    ).filter((item) => {
      const at = item.updated ?? item._creationTime;
      return at >= since && at <= until;
    });
    const keyed = bought.map((item) => ({ item, key: nameKey(item.name ?? "") }));
    const links = await ctx.db
      .query("expense_trip_items")
      .withIndex("by_expense", (q) => q.eq("expense_id", expenseId))
      .take(200);
    const linked = new Set<string>(links.map((l) => l.item_id));
    return {
      lines: (expense.items ?? []).map((line, index) => {
        const key = nameKey(line.name);
        return {
          index,
          name: line.name,
          matches: keyed
            .filter((k) => sameThing(key, k.key))
            .slice(0, 5)
            .map(({ item }) => ({
              itemId: item._id,
              name: item.name ?? "",
              boughtAt: item.updated ?? item._creationTime,
              linkedHere: linked.has(item._id),
            })),
        };
      }),
      plus: await proAllows(ctx, home),
    };
  },
});

/**
 * "Done shopping": what a set of ticked items would make as an expense. The
 * items (named), the events and problems they are tagged to (so the composer
 * can put the expense on them), and which are already on an expense (with
 * that expense's title, amount and currency, so a second trip total is never
 * counted twice). `tripTotal` is the sum, per currency, of the distinct
 * expenses those items are already on.
 */
export const tripSummary = query({
  args: { homeId: v.id("homes"), itemIds: v.array(v.id("shopping_items")) },
  handler: async (ctx, { homeId, itemIds }) => {
    const home = await requireHomeMember(ctx, homeId);
    const ids = [...new Set(itemIds)].slice(0, 200);
    const items = (await Promise.all(ids.map((id) => ctx.db.get(id)))).filter(
      (i): i is Doc<"shopping_items"> => i !== null && i.home_id === homeId,
    );
    const links = await Promise.all(
      items.map((i) =>
        ctx.db
          .query("expense_trip_items")
          .withIndex("by_item", (q) => q.eq("item_id", i._id))
          .first(),
      ),
    );
    const expenseIds = [...new Set(links.flatMap((l) => (l ? [l.expense_id] : [])))];
    const expenses = new Map<string, Doc<"expenses">>();
    for (const e of await Promise.all(expenseIds.map((id) => ctx.db.get(id)))) {
      if (e && e.home_id === homeId) expenses.set(e._id, e);
    }
    const tripTotal = new Map<string, number>();
    for (const e of expenses.values()) bump(tripTotal, e.currency, e.amount);
    const groceries = items.filter((i) => (i.category ?? "groceries") === "groceries").length;
    return {
      items: items.map((item, i) => {
        const expense = links[i] ? expenses.get(links[i]!.expense_id) : undefined;
        return {
          itemId: item._id,
          name: item.name ?? "",
          eventId: item.event_id ?? null,
          issueId: item.issue_id ?? null,
          expense: expense
            ? { id: expense._id, title: expense.title ?? "", amount: expense.amount, currency: expense.currency }
            : null,
        };
      }),
      eventIds: [...new Set(items.flatMap((i) => (i.event_id ? [i.event_id] : [])))],
      issueIds: [...new Set(items.flatMap((i) => (i.issue_id ? [i.issue_id] : [])))],
      suggestedCategory: groceries * 2 >= items.length ? "groceries" : "household",
      tripTotal: [...tripTotal.entries()].map(([currency, total]) => ({ currency, total })),
      plus: await proAllows(ctx, home),
    };
  },
});
