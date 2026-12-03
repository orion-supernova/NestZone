// Export (2.1.0, Plus): a house's expenses and payments for a date range,
// in one currency, as a CSV file, plus the same figures as JSON the phone
// lays out as a PDF.
//
// The file is made on the server so every build gets the same columns, and
// it lives a day: a `finance_exports` row records it, `discard` is scheduled
// for the moment it expires, and the daily `sweep` catches any that slipped.
// A year at most per file and 5,000 rows; ten files per person a day.
//
// Columns: type (expense or payment), date (house time, from the phone's
// offset), title, category, amount, currency, paid by (several payers as
// "Ayşe 40.00; Mert 20.00"), one share column per person, note, event,
// problem. Amounts are plain decimals in the currency's own digits, so a
// spreadsheet adds them up.

import { ConvexError, v } from "convex/values";
import { action, internalMutation, internalQuery } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { getAuthUserId } from "@convex-dev/auth/server";
import { proAllows, proRequired } from "./lib/pro";
import { discardFile } from "./lib/moderation";
import { csvLine, dayAt, decimalString, payerParts } from "./lib/money";

const DAY_MS = 24 * 60 * 60 * 1000;
/** The widest range one file covers. */
const MAX_RANGE_MS = 366 * DAY_MS;
/** Rows one file holds at most. */
const MAX_ROWS = 5000;
/** Rows the PDF JSON lists (its totals count everything). */
const MAX_PDF_ROWS = 500;
/** Files one person may make in a day. */
const DAILY_LIMIT = 10;
/** How long a file lives. */
const KEEP_MS = DAY_MS;

/** Starts an export: checks who and what, counts it against the daily limit. */
export const begin = internalMutation({
  args: { userId: v.id("users"), homeId: v.id("homes") },
  returns: v.id("finance_exports"),
  handler: async (ctx, { userId, homeId }) => {
    const home = await ctx.db.get(homeId);
    if (!home || !(home.members ?? []).includes(userId)) throw new Error("Not a member of this home");
    if (!(await proAllows(ctx, home))) throw proRequired("finance");
    const now = Date.now();
    const today = await ctx.db
      .query("finance_exports")
      .withIndex("by_user_created", (q) => q.eq("user_id", userId).gte("created", now - DAY_MS))
      .take(DAILY_LIMIT);
    if (today.length >= DAILY_LIMIT) throw new ConvexError({ code: "RATE_LIMITED" });
    return await ctx.db.insert("finance_exports", {
      home_id: homeId,
      user_id: userId,
      expires_at: now + KEEP_MS,
      created: now,
    });
  },
});

/** The rows of one export, and the names of the people in them. */
export const collect = internalQuery({
  args: {
    homeId: v.id("homes"),
    currency: v.string(),
    from: v.number(),
    to: v.number(),
  },
  handler: async (ctx, { homeId, currency, from, to }) => {
    const home = await ctx.db.get(homeId);
    if (!home) throw new ConvexError({ code: "NOT_FOUND" });
    const [expenseRows, settlementRows] = await Promise.all([
      ctx.db
        .query("expenses")
        .withIndex("by_home_spent", (q) => q.eq("home_id", homeId).gte("spent_at", from).lt("spent_at", to))
        .take(MAX_ROWS + 1),
      ctx.db
        .query("settlements")
        .withIndex("by_home_currency_settled", (q) =>
          q.eq("home_id", homeId).eq("currency", currency).gte("settled_at", from).lt("settled_at", to),
        )
        .take(MAX_ROWS + 1),
    ]);
    const expenses = expenseRows.filter((e) => e.currency === currency);
    const ids = new Set<Id<"users">>(home.members ?? []);
    for (const e of expenses) {
      for (const p of payerParts(e)) ids.add(p.user_id);
      for (const s of e.splits) ids.add(s.user_id);
    }
    for (const s of settlementRows) {
      ids.add(s.from_user);
      ids.add(s.to_user);
    }
    const people = await Promise.all(
      [...ids].map(async (id) => ({ id, name: (await ctx.db.get(id))?.name?.trim() || "Someone" })),
    );
    const titleOf = async (id: Id<"events"> | Id<"issues"> | undefined) => {
      if (!id) return "";
      const doc = (await ctx.db.get(id)) as Doc<"events"> | Doc<"issues"> | null;
      return doc && doc.home_id === homeId ? (doc.title ?? "") : "";
    };
    const links = new Map<string, string>();
    for (const e of expenses) {
      if (e.event_id && !links.has(e.event_id)) links.set(e.event_id, await titleOf(e.event_id));
      if (e.issue_id && !links.has(e.issue_id)) links.set(e.issue_id, await titleOf(e.issue_id));
    }
    return {
      homeName: home.name ?? "",
      truncated: expenseRows.length > MAX_ROWS || settlementRows.length > MAX_ROWS,
      people,
      expenses: expenses.slice(0, MAX_ROWS).map((e) => ({
        spentAt: e.spent_at,
        title: e.title ?? "",
        category: e.category ?? "other",
        amount: e.amount,
        payers: payerParts(e),
        splits: e.splits,
        note: e.note ?? "",
        event: e.event_id ? (links.get(e.event_id) ?? "") : "",
        issue: e.issue_id ? (links.get(e.issue_id) ?? "") : "",
      })),
      settlements: settlementRows.slice(0, MAX_ROWS).map((s) => ({
        settledAt: s.settled_at,
        from: s.from_user,
        to: s.to_user,
        amount: s.amount,
        note: s.note ?? "",
      })),
    };
  },
});

/** Files the stored CSV on its row and schedules its deletion. */
export const finish = internalMutation({
  args: { exportId: v.id("finance_exports"), storageId: v.id("_storage") },
  returns: v.null(),
  handler: async (ctx, { exportId, storageId }) => {
    const row = await ctx.db.get(exportId);
    if (!row) {
      await ctx.storage.delete(storageId);
      return null;
    }
    await ctx.db.patch(exportId, { storage_id: storageId });
    await ctx.scheduler.runAt(row.expires_at, internal.financeExport.discard, { exportId });
    return null;
  },
});

/** Deletes an export's file and its row. Idempotent. */
export const discard = internalMutation({
  args: { exportId: v.id("finance_exports") },
  returns: v.null(),
  handler: async (ctx, { exportId }) => {
    const row = await ctx.db.get(exportId);
    if (!row) return null;
    await discardFile(ctx, row.storage_id);
    await ctx.db.delete(exportId);
    return null;
  },
});

/** The belt to `discard`'s braces: every export past its time (crons.ts, daily). */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const old = await ctx.db
      .query("finance_exports")
      .withIndex("by_expires", (q) => q.lt("expires_at", Date.now()))
      .take(200);
    for (const row of old) {
      await discardFile(ctx, row.storage_id);
      await ctx.db.delete(row._id);
    }
    return { deleted: old.length };
  },
});

/**
 * Makes a CSV of the house's expenses and payments in `currency` from `from`
 * to `to` (instants; a year at most), and returns its URL (good for a day)
 * with the same figures as JSON for a PDF. Plus; `RATE_LIMITED` past ten a
 * day. `tzOffsetMinutes` dates the rows in house time.
 */
export const csv = action({
  args: {
    homeId: v.id("homes"),
    currency: v.string(),
    from: v.number(),
    to: v.number(),
    tzOffsetMinutes: v.optional(v.number()),
  },
  handler: async (
    ctx,
    args,
  ): Promise<{
    url: string | null;
    expiresAt: number;
    fileName: string;
    rows: number;
    truncated: boolean;
    report: unknown;
  }> => {
    const userId = await getAuthUserId(ctx);
    if (!userId) throw new Error("Not authenticated");
    if (!(args.to > args.from)) throw new Error("The range has to end after it starts");
    if (args.to - args.from > MAX_RANGE_MS) throw new Error("Export a year at most at once");
    const offset = Math.max(-14 * 60, Math.min(14 * 60, Math.round(args.tzOffsetMinutes ?? 0)));
    const currency = args.currency.trim().toUpperCase();

    const exportId = await ctx.runMutation(internal.financeExport.begin, {
      userId,
      homeId: args.homeId,
    });
    const data = await ctx.runQuery(internal.financeExport.collect, {
      homeId: args.homeId,
      currency,
      from: args.from,
      to: args.to,
    });

    const names = new Map<string, string>(data.people.map((p) => [p.id, p.name]));
    const nameOf = (id: string) => names.get(id) ?? "Someone";
    // Share columns for everyone who appears, members first as listed.
    const columns = data.people.map((p) => p.id);
    const money = (minor: number) => decimalString(minor, currency);

    const lines: string[] = [
      csvLine([
        "Type", "Date", "Title", "Category", "Amount", "Currency", "Paid by",
        ...columns.map((id) => `Share: ${nameOf(id)}`),
        "Note", "Event", "Problem",
      ]),
    ];
    type Row = { at: number; line: string };
    const rows: Row[] = [];
    for (const e of data.expenses) {
      const shares = new Map<string, number>(e.splits.map((s) => [s.user_id, s.amount]));
      rows.push({
        at: e.spentAt,
        line: csvLine([
          "expense",
          dayAt(e.spentAt, offset),
          e.title,
          e.category,
          money(e.amount),
          currency,
          e.payers.length === 1
            ? nameOf(e.payers[0].user_id)
            : e.payers.map((p) => `${nameOf(p.user_id)} ${money(p.amount)}`).join("; "),
          ...columns.map((id) => (shares.has(id) ? money(shares.get(id) ?? 0) : "")),
          e.note,
          e.event,
          e.issue,
        ]),
      });
    }
    for (const s of data.settlements) {
      rows.push({
        at: s.settledAt,
        line: csvLine([
          "payment",
          dayAt(s.settledAt, offset),
          `${nameOf(s.from)} paid ${nameOf(s.to)}`,
          "",
          money(s.amount),
          currency,
          nameOf(s.from),
          ...columns.map(() => ""),
          s.note,
          "",
          "",
        ]),
      });
    }
    rows.sort((a, b) => a.at - b.at);
    // A BOM so Excel reads the file as UTF-8 (ş, ğ, å stay letters).
    const text = "﻿" + [...lines, ...rows.map((r) => r.line)].join("\r\n") + "\r\n";

    const storageId = await ctx.storage.store(new Blob([text], { type: "text/csv" }));
    await ctx.runMutation(internal.financeExport.finish, { exportId, storageId });
    const url = await ctx.storage.getUrl(storageId);

    // The same figures for a PDF the phone lays out.
    const byCategory = new Map<string, number>();
    const paid = new Map<string, number>();
    const share = new Map<string, number>();
    let total = 0;
    for (const e of data.expenses) {
      total += e.amount;
      byCategory.set(e.category, (byCategory.get(e.category) ?? 0) + e.amount);
      for (const p of e.payers) paid.set(p.user_id, (paid.get(p.user_id) ?? 0) + p.amount);
      for (const s of e.splits) share.set(s.user_id, (share.get(s.user_id) ?? 0) + s.amount);
    }
    const from = dayAt(args.from, offset);
    const to = dayAt(args.to - 1, offset);
    const report = {
      title: data.homeName,
      from,
      to,
      currency,
      total,
      expenseCount: data.expenses.length,
      paymentCount: data.settlements.length,
      paymentsTotal: data.settlements.reduce((acc, s) => acc + s.amount, 0),
      categories: [...byCategory.entries()]
        .map(([category, value]) => ({ category, total: value }))
        .sort((a, b) => b.total - a.total),
      people: columns.map((id) => ({
        userId: id,
        name: nameOf(id),
        paid: paid.get(id) ?? 0,
        share: share.get(id) ?? 0,
      })),
      rows: data.expenses.slice(-MAX_PDF_ROWS).map((e) => ({
        date: dayAt(e.spentAt, offset),
        title: e.title,
        category: e.category,
        amount: e.amount,
        paidBy: e.payers.map((p) => nameOf(p.user_id)).join(", "),
      })),
      rowsTruncated: data.expenses.length > MAX_PDF_ROWS,
    };

    return {
      url,
      expiresAt: Date.now() + KEEP_MS,
      fileName: `NestZone ${from} to ${to} ${currency}.csv`,
      rows: rows.length,
      truncated: data.truncated,
      report,
    };
  },
});
