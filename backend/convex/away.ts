// "I'm away": a person says which of the house's days they are not there.
//
// A run of days, `from` to `to` inclusive, in the house's own reckoning
// (`YYYY-MM-DD`). It changes what the rest of the app says about them, and
// nothing they own: "home for dinner?" reads them as out (`presence:forRange`),
// "find a time" and the clash check read them as busy all day
// (`calendarShare:freeSlots`, `clashes`), and the Sunday digest names them.
// Their chores stay theirs: `choresToCover` lists the ones falling due while
// they are gone so the app can *offer* to hand them on. Nothing here
// reassigns a chore.
//
// Plus (`calendarPlus`): saying you are away. Taking it back never is, and
// neither is reading. One push to the house when it is set.
//
// Bounded: a run is at most 60 days, a person has at most 10 that have not
// ended in a home. Ended runs go 30 days after their last day (`sweep`,
// daily), and all of a person's go when they leave the home, delete their
// account, or the home goes.

import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import { requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { openTasks } from "./lib/pending";
import { addDays, awayInRange, dayOf, dayStart, realDay } from "./lib/away";

const MAX_RUN_DAYS = 60;
const MAX_ACTIVE_PER_PERSON = 10;
const MAX_NOTE = 140;
/** How far ahead a run may start, from the server's UTC day. */
const MAX_AHEAD_DAYS = 366;
/** The widest range `forRange` and `choresToCover` answer for. */
const MAX_RANGE_DAYS = 92;
const KEEP_DAYS = 30;
const SWEEP_BATCH = 400;

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

function invalid(message: string): ConvexError<{ code: string; message: string }> {
  return new ConvexError({ code: "INVALID", message });
}

/** "Fri 5 Dec", for a house day. English, like every server push. */
function shortDay(day: string): string {
  const d = new Date(`${day}T00:00:00Z`);
  return `${WEEKDAYS[d.getUTCDay()]} ${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}`;
}

function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000);
}

/** `to`, pulled in so the range is at most `max` days. */
function capRange(from: string, to: string, max: number): string {
  const last = addDays(from, max - 1);
  return to < last ? to : last;
}

/**
 * Says the caller is away from `from` to `to` (inclusive, the house's own
 * days), with an optional note (140 characters). Calendar Plus.
 *
 * At most 60 days; may not end before yesterday (the phone's today can be
 * the server's yesterday) or start more than a year ahead; at most 10 runs
 * that have not ended per person and home (`INVALID` past it). Tells the
 * house "<name> is away Fri 5 Dec – Sun 7 Dec". Returns the id.
 */
export const set = mutation({
  args: {
    homeId: v.id("homes"),
    from: v.string(),
    to: v.string(),
    note: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "calendarPlus");

    if (!realDay(args.from) || !realDay(args.to)) throw invalid("A day is YYYY-MM-DD");
    if (args.to < args.from) throw invalid("Away ends before it starts");
    if (daysBetween(args.from, args.to) + 1 > MAX_RUN_DAYS) {
      throw invalid(`Away is at most ${MAX_RUN_DAYS} days`);
    }
    const now = Date.now();
    const yesterday = dayOf(now - 86_400_000);
    if (args.to < yesterday) throw invalid("That is already over");
    if (args.from > dayOf(now + MAX_AHEAD_DAYS * 86_400_000)) throw invalid("That is too far ahead");

    const active = await ctx.db
      .query("away")
      .withIndex("by_user_home", (q) =>
        q.eq("user_id", user._id).eq("home_id", home._id).gte("to", yesterday),
      )
      .take(MAX_ACTIVE_PER_PERSON);
    if (active.length >= MAX_ACTIVE_PER_PERSON) throw invalid("Too many away dates");

    const id = await ctx.db.insert("away", {
      home_id: home._id,
      user_id: user._id,
      from: args.from,
      to: args.to,
      note: args.note?.trim().slice(0, MAX_NOTE) || undefined,
      created: now,
      updated: now,
    });

    const when =
      args.from === args.to ? shortDay(args.from) : `${shortDay(args.from)} – ${shortDay(args.to)}`;
    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: home._id,
      actor: user._id,
      title: home.name ?? "NestZone",
      body: `${user.name ?? "Someone"} is away ${when}`,
      category: "calendar",
      topic: "calendar.events",
      collapseId: `away-${id}`,
    });
    return id;
  },
});

/** Takes back one away run. Only its person; never Plus; idempotent. Silent. */
export const clear = mutation({
  args: { id: v.id("away") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) return { ok: true };
    await requireHomeMember(ctx, row.home_id);
    if (row.user_id !== user._id) {
      throw new ConvexError({ code: "FORBIDDEN", message: "Only they can take it back" });
    }
    await ctx.db.delete(id);
    return { ok: true };
  },
});

/**
 * Who is away on any day from `from` to `to` (inclusive, at most 92 days),
 * current members only, soonest first:
 * `[{ _id, user_id, from, to, note, created }]`. Live. Never refuses.
 */
export const forRange = query({
  args: { homeId: v.id("homes"), from: v.string(), to: v.string() },
  handler: async (ctx, { homeId, from, to }) => {
    const home = await requireHomeMember(ctx, homeId);
    if (!realDay(from) || !realDay(to) || to < from) return [];
    const rows = await awayInRange(ctx, home, from, capRange(from, to, MAX_RANGE_DAYS));
    return rows
      .map((r) => ({
        _id: r._id,
        user_id: r.user_id,
        from: r.from,
        to: r.to,
        note: r.note ?? null,
        created: r.created,
      }))
      .sort((a, b) => a.from.localeCompare(b.from) || a.to.localeCompare(b.to));
  },
});

/**
 * Open chores that fall due while their person is away: for each away run
 * touching `from`–`to` (inclusive, at most 92 days), the chores assigned to
 * that person with a due date inside the run. So the app can offer "hand
 * these on?"; nothing is reassigned here. Due dates are read in the house's
 * fixed `timeZoneOffsetMinutes` (minutes east of UTC; default UTC). Live.
 * Never refuses.
 *
 * Returns `[{ away_id, user_id, from, to, chores: [{ _id, title, due_date }] }]`,
 * only runs that have any.
 */
export const choresToCover = query({
  args: {
    homeId: v.id("homes"),
    from: v.string(),
    to: v.string(),
    timeZoneOffsetMinutes: v.optional(v.number()),
  },
  handler: async (ctx, { homeId, from, to, timeZoneOffsetMinutes }) => {
    const home = await requireHomeMember(ctx, homeId);
    if (!realDay(from) || !realDay(to) || to < from) return [];
    const rows = await awayInRange(ctx, home, from, capRange(from, to, MAX_RANGE_DAYS));
    if (rows.length === 0) return [];
    const tz = Math.max(-840, Math.min(840, Math.round(timeZoneOffsetMinutes ?? 0)));
    const open = (await openTasks(ctx, home._id)).filter(
      (t) => t.assigned_to !== undefined && t.due_date !== undefined,
    );
    return rows
      .map((r) => {
        const start = dayStart(r.from, tz);
        const end = dayStart(addDays(r.to, 1), tz);
        return {
          away_id: r._id,
          user_id: r.user_id,
          from: r.from,
          to: r.to,
          chores: open
            .filter((t) => t.assigned_to === r.user_id && t.due_date! >= start && t.due_date! < end)
            .map((t) => ({ _id: t._id, title: t.title ?? "", due_date: t.due_date! }))
            .sort((a, b) => a.due_date - b.due_date),
        };
      })
      .filter((r) => r.chores.length > 0);
  },
});

/**
 * Daily (crons.ts): away runs whose last day is more than 30 days past.
 * Chains while there is more. Idempotent.
 */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const cutoff = dayOf(Date.now() - KEEP_DAYS * 86_400_000);
    const old = await ctx.db
      .query("away")
      .withIndex("by_to", (q) => q.lt("to", cutoff))
      .take(SWEEP_BATCH);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    if (old.length === SWEEP_BATCH) await ctx.scheduler.runAfter(0, internal.away.sweep, {});
    if (old.length > 0) console.log(`away:sweep deleted ${old.length}`);
    return { deleted: old.length };
  },
});
