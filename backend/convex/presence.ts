// "Home for dinner?": who is eating in, on which day.
//
// One answer per person, home and day (`dinner_presence`): home, out, or
// late, with how many people they are bringing and a short note. `day` is
// the house's own calendar day as the phone sends it (`YYYY-MM-DD`), the same
// reckoning as `meal_plans.date`: dinner is a day, not an instant.
//
// Plus (`calendarPlus`): giving an answer. Taking one back never is, and
// neither is reading. Quiet by design: no push and no feed row. Whoever cooks
// looks at the day; a buzz every time somebody says "home" is noise.
//
// Kept for 30 days after the day (`sweep`, daily), deleted with a person who
// leaves the house (`departHome`) or deletes their account, and with the house.

import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import { Id } from "./_generated/dataModel";
import { requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { awayInRange, awayOn } from "./lib/away";
import { tonightChanged } from "./lib/liveNudge";

const DAY_MS = 24 * 60 * 60 * 1000;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
/** The widest range `forRange` answers for, in days. */
const MAX_RANGE_DAYS = 14;
/** How far ahead an answer may be given, from the server's UTC day. */
const MAX_AHEAD_DAYS = 31;
const MAX_GUESTS = 20;
const MAX_NOTE = 140;
/** Rows `forRange` reads: a household's fortnight is far fewer. */
const RANGE_CAP = 1000;
const KEEP_DAYS = 30;
const SWEEP_BATCH = 400;

const status = v.union(v.literal("home"), v.literal("out"), v.literal("late"));

function invalid(message: string): ConvexError<{ code: string; message: string }> {
  return new ConvexError({ code: "INVALID", message });
}

/** `YYYY-MM-DD` of a UTC instant. */
function utcDay(at: number): string {
  return new Date(at).toISOString().slice(0, 10);
}

/** Whether `day` is a real calendar date, not just the right shape. */
function realDay(day: string): boolean {
  if (!DAY.test(day)) return false;
  const at = Date.parse(`${day}T00:00:00Z`);
  return Number.isFinite(at) && utcDay(at) === day;
}

/** The days from `from` to `to` inclusive, at most `MAX_RANGE_DAYS`. */
function daysBetween(from: string, to: string): string[] {
  const start = Date.parse(`${from}T00:00:00Z`);
  const out: string[] = [];
  for (let i = 0; i < MAX_RANGE_DAYS; i++) {
    const day = utcDay(start + i * DAY_MS);
    if (day > to) break;
    out.push(day);
  }
  return out;
}

/**
 * The caller's answer for one day: `home`, `out` or `late`, with `guests`
 * (0–20, beyond themselves) and a `note` (up to 140 characters); `status:
 * null` takes the answer back. Calendar Plus to answer, never to take back.
 * The day may be yesterday (the phone's clock is the house's, the server's is
 * UTC, so "today" can be the server's yesterday) up to a month ahead.
 * Returns the row's id, or null when cleared.
 */
export const set = mutation({
  args: {
    homeId: v.id("homes"),
    day: v.string(),
    status: v.union(status, v.null()),
    guests: v.optional(v.number()),
    note: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    if (!realDay(args.day)) throw invalid("A day is YYYY-MM-DD");

    const existing = await ctx.db
      .query("dinner_presence")
      .withIndex("by_user_home_day", (q) =>
        q.eq("user_id", user._id).eq("home_id", home._id).eq("day", args.day),
      )
      .first();

    if (args.status === null) {
      if (existing) {
        await ctx.db.delete(existing._id);
        // Tonight's Live Activity counts heads (liveActivity.ts).
        await tonightChanged(ctx, home._id, args.day);
      }
      return null;
    }

    await requirePro(ctx, home, "calendarPlus");
    const now = Date.now();
    if (args.day < utcDay(now - 2 * DAY_MS) || args.day > utcDay(now + MAX_AHEAD_DAYS * DAY_MS)) {
      throw invalid("That day is too far away");
    }
    const guests =
      args.guests === undefined || !Number.isFinite(args.guests)
        ? undefined
        : Math.min(MAX_GUESTS, Math.max(0, Math.round(args.guests)));
    const note = args.note?.trim().slice(0, MAX_NOTE) || undefined;
    const fields = {
      status: args.status,
      guests: guests || undefined,
      note,
      updated: now,
    };
    // Tonight's Live Activity counts heads (liveActivity.ts); coalesced.
    await tonightChanged(ctx, home._id, args.day);
    if (existing) {
      await ctx.db.patch(existing._id, fields);
      return existing._id;
    }
    return await ctx.db.insert("dinner_presence", {
      home_id: home._id,
      user_id: user._id,
      day: args.day,
      ...fields,
    });
  },
});

/**
 * Who is in for dinner, `from` to `to` (`YYYY-MM-DD`, inclusive, at most 14
 * days; anything past is cut). Live. Never refuses for a free house.
 *
 * `rows` are the answers of current members. `days` has one entry per day in
 * the range, answered or not: how many said home, out or late, the guests
 * they are bringing, `eating` (home + late + guests: the plates to cook for),
 * and the members who have not answered yet. A member who is away that day
 * (away.ts) and gave no answer counts as `out`, not unanswered; `away` and
 * `away_ids` say which of the out are away.
 */
export const forRange = query({
  args: { homeId: v.id("homes"), from: v.string(), to: v.string() },
  handler: async (ctx, { homeId, from, to }) => {
    const home = await requireHomeMember(ctx, homeId);
    if (!realDay(from) || !realDay(to) || to < from) return { rows: [], days: [] };
    const days = daysBetween(from, to);
    const last = days[days.length - 1];

    const members = home.members ?? [];
    const current = new Set(members);
    const rows = (
      await ctx.db
        .query("dinner_presence")
        .withIndex("by_home", (q) => q.eq("home_id", home._id).gte("day", from).lte("day", last))
        .take(RANGE_CAP)
    ).filter((r) => current.has(r.user_id));
    const away = await awayInRange(ctx, home, from, last);

    return {
      rows: rows.map((r) => ({
        _id: r._id,
        user_id: r.user_id,
        day: r.day,
        status: r.status,
        guests: r.guests ?? 0,
        note: r.note ?? null,
        updated: r.updated,
      })),
      days: days.map((day) => {
        const those = rows.filter((r) => r.day === day);
        const count = (s: "home" | "out" | "late") => those.filter((r) => r.status === s).length;
        const guests = those
          .filter((r) => r.status !== "out")
          .reduce((sum, r) => sum + (r.guests ?? 0), 0);
        const answered = new Set<Id<"users">>(those.map((r) => r.user_id));
        // Away and silent reads as out. An answer given for the day wins:
        // somebody back early says "home" and is counted as home.
        const awayIds = members.filter((m) => !answered.has(m) && awayOn(away, m, day));
        return {
          day,
          home: count("home"),
          out: count("out") + awayIds.length,
          late: count("late"),
          guests,
          eating: count("home") + count("late") + guests,
          unanswered: members.filter((m) => !answered.has(m) && !awayIds.includes(m)),
          /** Of `out`, how many are out because they said they are away. */
          away: awayIds.length,
          away_ids: awayIds,
        };
      }),
    };
  },
});

/**
 * Daily (crons.ts): answers for days more than 30 days past. Four hundred a
 * run, chaining while there is more. Idempotent.
 */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const cutoff = utcDay(Date.now() - KEEP_DAYS * DAY_MS);
    const old = await ctx.db
      .query("dinner_presence")
      .withIndex("by_day", (q) => q.lt("day", cutoff))
      .take(SWEEP_BATCH);
    await Promise.all(old.map((r) => ctx.db.delete(r._id)));
    if (old.length === SWEEP_BATCH) {
      await ctx.scheduler.runAfter(0, internal.presence.sweep, {});
    }
    if (old.length > 0) console.log(`presence:sweep deleted ${old.length}`);
    return { deleted: old.length };
  },
});
