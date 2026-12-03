// Calendar arithmetic for recurring house maintenance (convex/maintenance.ts):
// "every N days / weeks / months / years", counted from one anchor, in the
// house's own IANA time zone.
//
// Anchor-safe: occurrence k is always computed from the anchor, never from the
// previous occurrence, so "every month from 31 January" is 28 (or 29)
// February, then 31 March, not 28 March for ever after. The wall-clock time of
// the anchor is kept across daylight-saving changes (a filter due at 09:00 is
// due at 09:00 in July too).
//
// Pure and dependency-free (Intl only), so scripts/test-records.mjs can run it.

export type EveryUnit = "day" | "week" | "month" | "year";
export type Every = { unit: EveryUnit; n: number };

/** The most of any unit one step may be: daily for a year, yearly for ten. */
export const MAX_EVERY: Record<EveryUnit, number> = { day: 365, week: 104, month: 60, year: 10 };

export type Wall = { y: number; m: number; d: number; h: number; mi: number; s: number };

const formatters = new Map<string, Intl.DateTimeFormat>();

function formatter(timeZone: string): Intl.DateTimeFormat {
  let f = formatters.get(timeZone);
  if (!f) {
    f = new Intl.DateTimeFormat("en-US", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
      hourCycle: "h23",
    });
    formatters.set(timeZone, f);
  }
  return f;
}

/** The wall clock at instant `at` in `timeZone`. */
export function wallAt(at: number, timeZone: string): Wall {
  const parts = formatter(timeZone).formatToParts(new Date(at));
  const get = (type: string) => Number(parts.find((p) => p.type === type)?.value ?? "0");
  return { y: get("year"), m: get("month"), d: get("day"), h: get("hour") % 24, mi: get("minute"), s: get("second") };
}

/** Minutes `timeZone` is ahead of UTC at instant `at`. */
export function offsetMinutes(at: number, timeZone: string): number {
  const w = wallAt(at, timeZone);
  const asUtc = Date.UTC(w.y, w.m - 1, w.d, w.h, w.mi, w.s);
  return Math.round((asUtc - Math.floor(at / 1000) * 1000) / 60000);
}

/**
 * The instant a wall-clock time names in `timeZone`. Two passes, so an
 * instant near a daylight-saving change uses the offset in force then; a wall
 * time that does not exist (skipped by spring-forward) lands an hour later,
 * as a phone's alarm does.
 */
export function wallToInstant(w: Wall, timeZone: string): number {
  const guess = Date.UTC(w.y, w.m - 1, w.d, w.h, w.mi, w.s);
  const first = guess - offsetMinutes(guess, timeZone) * 60000;
  const second = guess - offsetMinutes(first, timeZone) * 60000;
  return second;
}

export function daysInMonth(y: number, m: number): number {
  return new Date(Date.UTC(y, m, 0)).getUTCDate();
}

/** `w` moved `k` steps of `every`, on the calendar, the day clamped to the month. */
export function stepWall(w: Wall, every: Every, k: number): Wall {
  const steps = every.n * k;
  switch (every.unit) {
    case "day":
    case "week": {
      const days = every.unit === "day" ? steps : steps * 7;
      const t = new Date(Date.UTC(w.y, w.m - 1, w.d + days));
      return { ...w, y: t.getUTCFullYear(), m: t.getUTCMonth() + 1, d: t.getUTCDate() };
    }
    case "month": {
      const total = w.y * 12 + (w.m - 1) + steps;
      const y = Math.floor(total / 12);
      const m = (total % 12) + 1;
      return { ...w, y, m, d: Math.min(w.d, daysInMonth(y, m)) };
    }
    case "year": {
      const y = w.y + steps;
      return { ...w, y, d: Math.min(w.d, daysInMonth(y, w.m)) };
    }
  }
}

/** Occurrence `k` (0 is the anchor itself). */
export function occurrence(anchor: number, every: Every, k: number, timeZone: string): number {
  return wallToInstant(stepWall(wallAt(anchor, timeZone), every, k), timeZone);
}

const APPROX_MS: Record<EveryUnit, number> = {
  day: 86_400_000,
  week: 7 * 86_400_000,
  month: 28 * 86_400_000,
  year: 365 * 86_400_000,
};

/**
 * The first occurrence strictly after `after`, at index `fromK` or later.
 * Jumps close by estimate (a month is at least 28 days, so the estimate never
 * overshoots), then steps; bounded.
 */
export function nextAfter(
  anchor: number,
  every: Every,
  timeZone: string,
  after: number,
  fromK = 0,
): { k: number; at: number } {
  let k = fromK;
  if (after > anchor) {
    const estimate = Math.floor((after - anchor) / (APPROX_MS[every.unit] * every.n)) - 2;
    // A month estimate counts 28-day months, so it can be up to ~10% high:
    // pull it back before stepping forward.
    const safe = every.unit === "month" ? Math.floor(estimate * 0.9) : estimate;
    if (safe > k) k = safe;
  }
  for (let i = 0; i < 10_000; i++) {
    const at = occurrence(anchor, every, k, timeZone);
    if (at > after) {
      // The estimate may have stepped past an earlier valid index: walk back.
      while (k > fromK) {
        const prev = occurrence(anchor, every, k - 1, timeZone);
        if (prev > after) k -= 1;
        else break;
      }
      return { k, at: occurrence(anchor, every, k, timeZone) };
    }
    k += 1;
  }
  throw new Error("Recurrence did not converge");
}

/**
 * Where a maintenance task goes when it is done at `now`: done early (before
 * it was due), to the occurrence after the one that was due; done late, to
 * the first occurrence after now. Never backwards.
 */
export function rollOnDone(
  task: { anchor: number; every: Every; time_zone: string; cycle: number; next_due: number },
  now: number,
): { cycle: number; next_due: number } {
  const after = Math.max(now, task.next_due);
  const next = nextAfter(task.anchor, task.every, task.time_zone, after, task.cycle + 1);
  return { cycle: next.k, next_due: next.at };
}

/** Throws unless `every` is a whole number of a known unit, inside its bound. */
export function requireEvery(every: Every): Every {
  const n = every.n;
  if (!Number.isInteger(n) || n < 1 || n > MAX_EVERY[every.unit]) {
    throw new Error(`Every must be 1 to ${MAX_EVERY[every.unit]} ${every.unit}s`);
  }
  return every;
}
