// Currency conversion for display (2.1.0, Plus): "what is the whole house's
// balance in euros?". The ledger never changes currency: an expense, a bill
// and a settlement are each in their own, and every sum `finance:summary`
// makes stays in one. This only reads them and says what they come to at the
// day's rate, labelled with that day.
//
// Rates: the European Central Bank's euro reference rates
// (eurofxref-daily.xml): about 30 currencies, TRY, SEK, USD and GBP among
// them, no key needed, published on working days around 16:00 CET. Fetched
// daily by `refresh` (crons.ts) into `fx_rates`, one row per ECB day, the
// last 30 kept. A currency the ECB does not publish is reported back as not
// converted, never guessed.
//
// Queries are never refused (Plus gates features, never data); `plus` in an
// answer says whether the house has it, for the screen to decide.

import { v } from "convex/values";
import { internalAction, internalMutation, query } from "./_generated/server";
import type { QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Id } from "./_generated/dataModel";
import { requireHomeMember, requireUser } from "./lib/auth";
import { proAllows } from "./lib/pro";
import { convertMinor, netBalances, parseEcbDaily, settleTransfers } from "./lib/money";

const ECB_DAILY = "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml";
/** Rate rows kept. */
const KEEP = 30;

async function latestRates(ctx: QueryCtx) {
  const row = await ctx.db.query("fx_rates").withIndex("by_date").order("desc").first();
  if (!row) return null;
  const rates = new Map<string, number>(row.rates.map((r) => [r.currency, r.rate]));
  rates.set("EUR", 1);
  return { date: row.date, rates };
}

/** Fetches today's ECB rates and stores them. Safe to run again: one row per ECB day. */
export const refresh = internalAction({
  args: {},
  returns: v.object({ date: v.union(v.string(), v.null()), stored: v.boolean() }),
  handler: async (ctx): Promise<{ date: string | null; stored: boolean }> => {
    let xml: string;
    try {
      const response = await fetch(ECB_DAILY, { headers: { Accept: "application/xml" } });
      if (!response.ok) {
        console.error(`fx:refresh ECB answered ${response.status}`);
        return { date: null, stored: false };
      }
      xml = await response.text();
    } catch (error) {
      console.error(`fx:refresh could not reach the ECB: ${String(error)}`);
      return { date: null, stored: false };
    }
    const parsed = parseEcbDaily(xml.slice(0, 200_000));
    if (!parsed) {
      console.error("fx:refresh could not read the ECB file");
      return { date: null, stored: false };
    }
    const stored: boolean = await ctx.runMutation(internal.fx.store, parsed);
    return { date: parsed.date, stored };
  },
});

export const store = internalMutation({
  args: {
    date: v.string(),
    rates: v.array(v.object({ currency: v.string(), rate: v.number() })),
  },
  returns: v.boolean(),
  handler: async (ctx, { date, rates }) => {
    const existing = await ctx.db
      .query("fx_rates")
      .withIndex("by_date", (q) => q.eq("date", date))
      .first();
    const now = Date.now();
    if (existing) {
      await ctx.db.patch(existing._id, { rates, fetched_at: now });
    } else {
      await ctx.db.insert("fx_rates", { date, base: "EUR", rates, fetched_at: now });
    }
    // Keep the last 30 days of rates, the rest go.
    const old = await ctx.db
      .query("fx_rates")
      .withIndex("by_date")
      .order("desc")
      .take(KEEP + 20);
    await Promise.all(old.slice(KEEP).map((r) => ctx.db.delete(r._id)));
    return !existing;
  },
});

/** The latest euro reference rates: `{ date, base: "EUR", rates }`, or null before the first fetch. */
export const latest = query({
  args: {},
  handler: async (ctx) => {
    await requireUser(ctx);
    const row = await ctx.db.query("fx_rates").withIndex("by_date").order("desc").first();
    return row ? { date: row.date, base: row.base, rates: row.rates } : null;
  },
});

/**
 * Everybody's all-time balance in every currency, and what it comes to in
 * `to` at the latest rate. Display only: `transfers` is a settle-up plan
 * over the converted balances, for reading, never written; a person settles
 * in a ledger currency. `unconverted` lists currencies without a rate, whose
 * balances are left out of the converted figures. Reads the house's whole
 * ledger, like `finance:summary`.
 */
export const convertBalances = query({
  args: { homeId: v.id("homes"), to: v.string() },
  handler: async (ctx, { homeId, to }) => {
    const home = await requireHomeMember(ctx, homeId);
    const target = to.trim().toUpperCase();
    const [fx, expenses, settlements, plus] = await Promise.all([
      latestRates(ctx),
      ctx.db.query("expenses").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      ctx.db.query("settlements").withIndex("by_home", (q) => q.eq("home_id", homeId)).collect(),
      proAllows(ctx, home),
    ]);

    const currencies = [...new Set([...expenses.map((e) => e.currency), ...settlements.map((s) => s.currency)])];
    const perPerson = new Map<string, { currency: string; net: number }[]>();
    const converted = new Map<string, number>();
    const unconverted: string[] = [];
    for (const currency of currencies) {
      const { net } = netBalances(
        expenses.filter((e) => e.currency === currency),
        settlements.filter((s) => s.currency === currency),
      );
      const canConvert = fx !== null && convertMinor(0, currency, target, fx.rates) !== null;
      if (!canConvert) unconverted.push(currency);
      for (const [userId, value] of net) {
        if (value === 0) continue;
        const parts = perPerson.get(userId) ?? [];
        parts.push({ currency, net: value });
        perPerson.set(userId, parts);
        if (canConvert && fx) {
          converted.set(userId, (converted.get(userId) ?? 0) + (convertMinor(value, currency, target, fx.rates) ?? 0));
        }
      }
    }

    const people = new Set<string>([...(home.members ?? []), ...perPerson.keys()]);
    const members = [...people].map((userId) => ({
      userId: userId as Id<"users">,
      isMember: (home.members ?? []).includes(userId as Id<"users">),
      net: converted.get(userId) ?? 0,
      parts: perPerson.get(userId) ?? [],
    }));

    return {
      to: target,
      date: fx?.date ?? null,
      plus,
      members,
      transfers: settleTransfers(members),
      unconverted,
    };
  },
});
