// The Sunday digest: one short push a week, to every member of a Plus house,
// about the week ahead (Calendar Plus).
//
// "3 things on: Game night, Dinner at Mert's. 4 chores due, 2 bills,
// 5 dinners planned. Ayşe is away." Sent from 18:00 on Sunday in the
// house's own time. The server has no stored zone per house, so it uses the
// best it has (`houseOffset`: Nestie's `tz_offset`, else the zone of the
// house's latest-ending event, else UTC); a house with neither hears it at
// 18:00 UTC.
//
// How it runs: an hourly cron (crons.ts) that does nothing outside the hours
// when it can be Sunday evening somewhere (UTC Sunday 04:00 to Monday 11:59).
// Inside them it walks every home in pages, and sends to a house whose local
// time is Sunday 18:00–23:59 (so a missed hour is caught by the next run, and
// nobody hears it on Monday), whose Plus is live (`homeProStatus`, not the
// enforcement switch: a digest is something Plus gives, not a gate), and
// which has no `home_digests` row for that Sunday. The row is written before
// the push is scheduled, so a rerun never sends twice: idempotent per house
// per week, like the reminder sweeps' keys.
//
// The push: category `calendar` (a tap opens the calendar), topic
// `home.digest`, so a person can switch it off on its own; only to builds
// from 2.1.0 (`minAppVersion`), the first that can; the house's feed is
// left alone (`skipFeed`): a weekly summary of the feed is not news for it.
// A house with nothing on at all gets nothing.

import { v } from "convex/values";
import { internalMutation, MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc } from "./_generated/dataModel";
import { homeProStatus } from "./lib/pro";
import { openTasks } from "./lib/pending";
import { addDays, awayInRange, dayOf, houseOffset } from "./lib/away";
import { expand, seriesFor } from "./events";

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;
const WEEK_MS = 7 * DAY_MS;
/** Homes looked at per transaction. Each is a few indexed reads. */
const PAGE = 20;
/** How long a sent-key is kept. */
const KEEP_MS = 8 * WEEK_MS;
const SEND_HOUR = 18;

/** Whether UTC `now` can be Sunday 18:00–23:59 somewhere between UTC−12 and UTC+14. */
function maybeSundayEvening(now: number): boolean {
  const d = new Date(now);
  const day = d.getUTCDay();
  const hour = d.getUTCHours();
  return (day === 0 && hour >= 4) || (day === 1 && hour <= 11);
}

/** Whether `at` is Sunday from 18:00 on, at this offset. */
function sundayEvening(at: number, tz: number): boolean {
  const local = new Date(at + tz * 60_000);
  return local.getUTCDay() === 0 && local.getUTCHours() >= SEND_HOUR;
}

function plural(n: number, one: string, many: string): string {
  return `${n} ${n === 1 ? one : many}`;
}

/** The week ahead for one house, as a push body, or null if nothing is on. */
async function summarise(
  ctx: MutationCtx,
  home: Doc<"homes">,
  now: number,
  tz: number,
): Promise<string | null> {
  const end = now + WEEK_MS;
  const today = dayOf(now, tz);
  const lastDay = addDays(today, 6);

  // Events: occurrences starting in the week, soonest first.
  const series = await seriesFor(ctx, home._id, now, end);
  const occurrences: { start: number; title: string }[] = [];
  for (const event of series) {
    for (const start of expand(event, now, end)) {
      if (start >= now) occurrences.push({ start, title: event.title ?? "" });
    }
  }
  occurrences.sort((a, b) => a.start - b.start);

  const [tasks, bills, meals, away] = await Promise.all([
    openTasks(ctx, home._id),
    ctx.db
      .query("bills")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(200),
    ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) =>
        q.eq("home_id", home._id).gte("date", today).lte("date", lastDay),
      )
      .take(14),
    awayInRange(ctx, home, today, lastDay),
  ]);
  const chores = tasks.filter(
    (t) => t.due_date !== undefined && t.due_date >= now && t.due_date < end,
  ).length;
  const billsDue = bills.filter(
    (b) => b.is_archived !== true && b.due_date >= now && b.due_date < end,
  ).length;
  const awayNames = [
    ...new Set(
      (
        await Promise.all([...new Set(away.map((r) => r.user_id))].map((id) => ctx.db.get(id)))
      ).map((u) => u?.name?.trim() || "Someone"),
    ),
  ];

  const parts: string[] = [];
  if (occurrences.length > 0) {
    const names = occurrences
      .slice(0, 2)
      .map((o) => o.title.trim())
      .filter((t) => t.length > 0);
    parts.push(
      plural(occurrences.length, "thing on", "things on") + (names.length ? `: ${names.join(", ")}` : ""),
    );
  }
  const counts: string[] = [];
  if (chores > 0) counts.push(plural(chores, "chore due", "chores due"));
  if (billsDue > 0) counts.push(plural(billsDue, "bill", "bills"));
  if (meals.length > 0) counts.push(plural(meals.length, "dinner planned", "dinners planned"));
  if (counts.length > 0) parts.push(counts.join(", "));
  if (awayNames.length > 0) {
    parts.push(`${awayNames.slice(0, 3).join(", ")} ${awayNames.length === 1 ? "is" : "are"} away`);
  }
  if (parts.length === 0) return null;
  return parts.map((p) => (p.endsWith(".") ? p : `${p}.`)).join(" ");
}

/**
 * The hourly digest run (crons.ts). One page of homes per transaction,
 * chaining by cursor through every home, however many there are; every page
 * judges by the time the run started (`startedAt`), so one run is one
 * decision. See the top of the file.
 */
export const run = internalMutation({
  args: {
    cursor: v.optional(v.union(v.string(), v.null())),
    page: v.optional(v.number()),
    startedAt: v.optional(v.number()),
  },
  returns: v.object({ sent: v.number(), more: v.boolean() }),
  handler: async (ctx, { cursor, page, startedAt }) => {
    const now = startedAt ?? Date.now();
    if (!maybeSundayEvening(now)) return { sent: 0, more: false };
    const n = page ?? 0;

    const result = await ctx.db
      .query("homes")
      .paginate({ cursor: cursor ?? null, numItems: PAGE });
    let sent = 0;
    for (const home of result.page) {
      if ((home.members ?? []).length === 0 || home.demo_seed) continue;
      const tz = await houseOffset(ctx, home._id);
      // Sunday evening when the run started, and still Sunday now: a chain
      // that crosses local midnight sends nothing on Monday.
      if (!sundayEvening(now, tz) || !sundayEvening(Date.now(), tz)) continue;
      const week = dayOf(now, tz);

      const already = await ctx.db
        .query("home_digests")
        .withIndex("by_home", (q) => q.eq("home_id", home._id).eq("week", week))
        .first();
      if (already) continue;
      if (!(await homeProStatus(ctx, home)).pro) continue;

      const body = await summarise(ctx, home, now, tz);
      await ctx.db.insert("home_digests", { home_id: home._id, week, sent_at: now });
      if (!body) continue;
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: home._id,
        title: "Your week ahead",
        body,
        category: "calendar",
        topic: "home.digest",
        collapseId: `digest-${home._id}-${week}`,
        skipFeed: true,
        // Older builds cannot switch `home.digest` off, so they never get it.
        minAppVersion: "2.1.0",
      });
      sent += 1;
    }

    const more = !result.isDone;
    if (more) {
      await ctx.scheduler.runAfter(0, internal.digest.run, {
        cursor: result.continueCursor,
        page: n + 1,
        startedAt: now,
      });
    }
    if (sent > 0) console.log(`digest:run page ${n}: sent ${sent}`);
    return { sent, more };
  },
});

/** Daily (crons.ts): sent-keys older than eight weeks. Chains while there is more. */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const old = await ctx.db
      .query("home_digests")
      .withIndex("by_sent", (q) => q.lt("sent_at", Date.now() - KEEP_MS))
      .take(400);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    if (old.length === 400) await ctx.scheduler.runAfter(0, internal.digest.sweep, {});
    return { deleted: old.length };
  },
});
