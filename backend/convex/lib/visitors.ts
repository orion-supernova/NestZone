// Nestie's visitors: who drops by a house, and on which of its days.
//
// A pure function of the house's id and its date. Nothing is stored, and
// nothing anybody did, bought or opened changes the answer, so every phone in
// the house sees the same visitor and a day nobody looked can still be worked
// out later. A visit gives nothing: a reward here would pay people for
// opening the app.
//
// Days come in 14-day cycles, each split into six short windows with one
// visit somewhere in each: six a fortnight, one to four days apart. Who comes
// is a shuffled bag, so nobody comes back until everybody has been.

import { DAY_MS, addDays, dayOf, dayStart } from "./companion";

/** The visitors, in dated editions. */
type Edition = { from: string; visitors: readonly string[] };

/**
 * Add an edition, never edit one: a past visit must stay what it was. A new
 * edition takes over at the first cycle that starts on or after `from`, so
 * date it at least `VISIT_DAYS_AHEAD` days after the deploy that brings it, or
 * a visit a phone was already told about changes. A build that doesn't know an
 * id draws nothing for it. At least three visitors each (see `visitorAt`), and
 * never an animal the shop sells, which would read as an advert.
 */
export const EDITIONS: readonly Edition[] = [
  { from: "2026-01-01", visitors: ["butterfly", "ladybird", "bumblebee", "snail", "robin", "firefly"] },
];

export const CYCLE_DAYS = 14;
/**
 * The windows' lengths. No two threes side by side, over the cycle's edge
 * either: that is what keeps two visits at most four days apart.
 */
const WINDOWS = [2, 3, 2, 2, 3, 2] as const;

/** What `forHome` sends: yesterday, today and a week ahead, so a card left open overnight has tomorrow. */
export const VISIT_DAYS_BACK = 1;
export const VISIT_DAYS_AHEAD = 7;

export type Visit = {
  /** Who: an id from the edition. */
  visitor: string;
  /** The house's day, `YYYY-MM-DD`. */
  day: string;
  /** For the drawing (where it lands, which way it looks): a whole number under 2^32. */
  seed: number;
};

/** FNV-1a with a final mix, so ids that differ in one letter don't answer alike. */
function hash(text: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    h = Math.imul(h ^ text.charCodeAt(i), 0x01000193);
  }
  h = Math.imul(h ^ (h >>> 16), 0x85ebca6b);
  h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35);
  return (h ^ (h >>> 16)) >>> 0;
}

/** Days since 1970 of a `YYYY-MM-DD`. */
function dayNumber(day: string): number {
  return Math.round(Date.parse(`${day}T00:00:00Z`) / DAY_MS);
}

function firstCycle(edition: Edition): number {
  return Math.ceil(dayNumber(edition.from) / CYCLE_DAYS);
}

function shuffled(visitors: readonly string[], key: string): string[] {
  const bag = [...visitors];
  for (let i = bag.length - 1; i > 0; i--) {
    const j = hash(`${key}:${i}`) % (i + 1);
    [bag[i], bag[j]] = [bag[j], bag[i]];
  }
  return bag;
}

/** The `n`th visitor of an edition, drawn from bag after bag. */
function visitorAt(homeId: string, edition: Edition, n: number): string {
  const size = edition.visitors.length;
  const bagKey = (bag: number) => `${homeId}:bag:${edition.from}:${bag}`;
  const bag = Math.floor(n / size);
  const order = shuffled(edition.visitors, bagKey(bag));
  // The last out of one bag is not the first out of the next. Swapping the
  // first two leaves every bag's last alone, so the bag before can be read as
  // it was shuffled; that needs three or more visitors.
  if (bag > 0 && size > 2 && shuffled(edition.visitors, bagKey(bag - 1))[size - 1] === order[0]) {
    [order[0], order[1]] = [order[1], order[0]];
  }
  return order[n % size];
}

/** Who visits this house on this day of its own: one, or nobody. */
export function visitsFor(
  homeId: string,
  day: string,
  editions: readonly Edition[] = EDITIONS,
): Visit[] {
  const today = dayNumber(day);
  if (!Number.isFinite(today)) return [];
  const cycle = Math.floor(today / CYCLE_DAYS);
  const edition = editions.filter((e) => firstCycle(e) <= cycle).at(-1);
  if (!edition) return [];

  const dayInCycle = today - cycle * CYCLE_DAYS;
  let start = 0;
  let slot = 0;
  while (dayInCycle >= start + WINDOWS[slot]) start += WINDOWS[slot++];
  if (dayInCycle !== start + (hash(`${homeId}:day:${cycle}:${slot}`) % WINDOWS[slot])) return [];

  const n = (cycle - firstCycle(edition)) * WINDOWS.length + slot;
  return [{ visitor: visitorAt(homeId, edition, n), day, seed: hash(`${homeId}:seed:${day}`) }];
}

/**
 * The visits around `now`, each lasting its whole day in the house's own time.
 * None until the house has an offset: a day that later moved would take its
 * visitor with it.
 */
export function visitsAround(
  homeId: string,
  now: number,
  tzOffset: number | undefined,
): { id: string; from: number; until: number; seed: number }[] {
  if (tzOffset === undefined) return [];
  const today = dayOf(now, tzOffset);
  const visits = [];
  for (let n = -VISIT_DAYS_BACK; n <= VISIT_DAYS_AHEAD; n++) {
    for (const { visitor, day, seed } of visitsFor(homeId, addDays(today, n))) {
      visits.push({
        id: visitor,
        from: dayStart(day, tzOffset),
        until: dayStart(addDays(day, 1), tzOffset),
        seed,
      });
    }
  }
  return visits;
}
