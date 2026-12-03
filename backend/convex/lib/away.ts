// "I'm away": what more than one module needs to know about it.
//
// `away.ts` owns the functions; this is the read that `presence:forRange`,
// `calendarShare:freeSlots`/`clashes` and the Sunday digest share, and the
// day arithmetic that turns a house's `YYYY-MM-DD` into instants.

import { Doc, Id } from "../_generated/dataModel";
import { QueryCtx } from "../_generated/server";

export const DAY_MS = 24 * 60 * 60 * 1000;
const MINUTE_MS = 60 * 1000;
const DAY = /^\d{4}-\d{2}-\d{2}$/;

/** Away rows one range read looks at. A house is a handful of people. */
export const AWAY_READ_CAP = 200;

/** Whether `day` is a real calendar date, not just the right shape. */
export function realDay(day: string): boolean {
  if (!DAY.test(day)) return false;
  const at = Date.parse(`${day}T00:00:00Z`);
  return Number.isFinite(at) && new Date(at).toISOString().slice(0, 10) === day;
}

/** `YYYY-MM-DD` of an instant, in a fixed offset (minutes east of UTC). */
export function dayOf(at: number, tzOffsetMinutes = 0): string {
  return new Date(at + tzOffsetMinutes * MINUTE_MS).toISOString().slice(0, 10);
}

/** The instant a house day begins, in a fixed offset. */
export function dayStart(day: string, tzOffsetMinutes = 0): number {
  return Date.parse(`${day}T00:00:00Z`) - tzOffsetMinutes * MINUTE_MS;
}

/** `day` moved by `n` days. */
export function addDays(day: string, n: number): string {
  return dayOf(Date.parse(`${day}T00:00:00Z`) + n * DAY_MS);
}

/**
 * The away rows of `home` that touch any day from `from` to `to` (inclusive):
 * one index range on `to >= from`, the start checked in memory, current
 * members only.
 */
export async function awayInRange(
  ctx: QueryCtx,
  home: Doc<"homes">,
  from: string,
  to: string,
): Promise<Doc<"away">[]> {
  const members = new Set(home.members ?? []);
  const rows = await ctx.db
    .query("away")
    .withIndex("by_home", (q) => q.eq("home_id", home._id).gte("to", from))
    .take(AWAY_READ_CAP);
  return rows.filter((r) => r.from <= to && members.has(r.user_id));
}

/** Whether `userId` is away on `day`, by these rows. */
export function awayOn(rows: Doc<"away">[], userId: Id<"users">, day: string): boolean {
  return rows.some((r) => r.user_id === userId && r.from <= day && day <= r.to);
}

/**
 * The house's own clock, as far as the server knows it: Nestie's
 * `tz_offset`, else the zone its latest-ending event was written in, else
 * UTC. For reads and sweeps that have no phone to ask.
 */
export async function houseOffset(ctx: QueryCtx, homeId: Id<"homes">): Promise<number> {
  const companion = await ctx.db
    .query("companion_homes")
    .withIndex("by_home", (q) => q.eq("home_id", homeId))
    .first();
  if (companion?.tz_offset !== undefined) return companion.tz_offset;
  const event = await ctx.db
    .query("events")
    .withIndex("by_home_series_end", (q) => q.eq("home_id", homeId))
    .order("desc")
    .first();
  return event?.tz_offset ?? 0;
}
