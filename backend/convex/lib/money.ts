// Money: the arithmetic every money module shares, kept free of the database
// so it can be tested on its own (scripts/test-money.mjs).
//
// Everything is in **minor units** (cents) as integers. The split maths is the
// reason: a three-way division of 10.00 has to come out as 334 + 333 + 333, and
// in floating-point euros it does not. `v.number()` is float64, so these are
// integer-valued doubles and every helper below rounds explicitly.
//
// Money as words, for the few pushes that say an amount: the phone formats
// every amount it draws (`Money` in Core/Models/Finance.swift) and owns the
// locale; the server has none. A push is the one place an amount leaves as
// text, so this mirrors the phone's table of subunit digits (the stored
// integer is in minor units, and 120 lira is 12000) and formats in English,
// the language every money push is in today.

import type { Id } from "../_generated/dataModel";

export type Cycle = "once" | "weekly" | "biweekly" | "monthly" | "quarterly" | "yearly";
export type Split = { user_id: Id<"users">; amount: number };
export type Payer = { user_id: Id<"users">; amount: number };

/** What the balance arithmetic reads of an expense. */
export type LedgerExpense = {
  amount: number;
  paid_by: Id<"users">;
  payers?: Payer[];
  splits: Split[];
};
/** What the balance arithmetic reads of a settlement. */
export type LedgerSettlement = {
  from_user: Id<"users">;
  to_user: Id<"users">;
  amount: number;
};

export const DAY_MS = 24 * 60 * 60 * 1000;
/** The widest real UTC offset, in minutes (UTC+14, UTC-12, with room). */
export const MAX_TZ_OFFSET = 14 * 60;

export const ZERO_DECIMAL = new Set([
  "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
  "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF",
]);
export const THREE_DECIMAL = new Set(["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]);

/** Subunit digits of a currency, as the phone counts them. */
export function fractionDigits(currency: string): number {
  const code = currency.toUpperCase();
  if (ZERO_DECIMAL.has(code)) return 0;
  if (THREE_DECIMAL.has(code)) return 3;
  return 2;
}

/**
 * `12000` TRY as "₺120", `1250` EUR as "€12.50". Whole amounts drop their
 * zeros, the way people say them. Falls back to "120.00 TRY" for a code the
 * runtime's tables do not know.
 */
export function formatMoney(minor: number, currency: string): string {
  const digits = fractionDigits(currency);
  const value = minor / 10 ** digits;
  const shown = Number.isInteger(value) ? 0 : digits;
  try {
    return new Intl.NumberFormat("en", {
      style: "currency",
      currency: currency.toUpperCase(),
      minimumFractionDigits: shown,
      maximumFractionDigits: shown,
    }).format(value);
  } catch {
    return `${value.toFixed(shown)} ${currency.toUpperCase()}`;
  }
}

// ---------------------------------------------------------------------------
// Amounts and splits
// ---------------------------------------------------------------------------
// Money

/**
 * The largest amount this ledger will hold, in minor units.
 *
 * `v.number()` is float64, exact only to 2^53, and everything here is integer
 * arithmetic over these values — splitting, summing balances, totalling a
 * month. Past that limit the sums stop adding up silently, which is the worst
 * way for a ledger to fail. Three orders of magnitude of headroom, and still
 * ten billion in any major unit.
 */
export const MAX_MINOR_UNITS = 1_000_000_000_000;

/** Rejects anything that is not a positive whole number of minor units. */
export function requireAmount(amount: number, label = "Amount"): number {
  if (!Number.isFinite(amount) || Math.round(amount) !== amount) {
    throw new Error(`${label} must be a whole number of cents`);
  }
  if (amount <= 0) throw new Error(`${label} must be more than zero`);
  // Enforced here as well as in the field, because the field is a courtesy and
  // this is the invariant: no client version may write an amount the arithmetic
  // above cannot carry.
  if (amount > MAX_MINOR_UNITS) throw new Error(`${label} is too large`);
  return amount;
}

/**
 * Divides `total` as evenly as it goes, handing the remainder out one minor
 * unit at a time.
 *
 * The parts always sum to `total` exactly. Rounding each share independently
 * does not: three ways of 10.00 rounds to 3.33 each and loses a cent, which is
 * how a ledger ends up disagreeing with the expenses that built it.
 */
export function splitEvenly(total: number, people: Id<"users">[]): Split[] {
  const n = people.length;
  const base = Math.floor(total / n);
  const remainder = total - base * n;
  return people.map((id, i) => ({ user_id: id, amount: base + (i < remainder ? 1 : 0) }));
}

/**
 * Divides `total` in proportion to weights, by largest remainder.
 *
 * Each share is floored, then the minor units that fall out of the flooring go
 * to the shares that lost the most to it — so the parts sum to `total` and the
 * person rounded down hardest is the one rounded back up.
 */
export function splitByWeight(
  total: number,
  weights: { user_id: Id<"users">; weight: number }[],
): Split[] {
  const sum = weights.reduce((acc, w) => acc + w.weight, 0);
  if (!(sum > 0)) throw new Error("Shares have to add up to more than zero");

  const parts = weights.map((w, index) => {
    const exact = (total * w.weight) / sum;
    const floor = Math.floor(exact);
    return { index, user_id: w.user_id, amount: floor, fraction: exact - floor };
  });

  let remainder = total - parts.reduce((acc, p) => acc + p.amount, 0);
  // Biggest loser to the flooring first; ties by original order so the same
  // input always produces the same split.
  const order = [...parts].sort(
    (a, b) => b.fraction - a.fraction || a.index - b.index,
  );
  for (const part of order) {
    if (remainder <= 0) break;
    part.amount += 1;
    remainder -= 1;
  }

  return parts.map((p) => ({ user_id: p.user_id, amount: p.amount }));
}

/**
 * Turns what the composer was showing into the shares that get stored.
 *
 * The invariant — splits sum to the total, exactly — is enforced here rather
 * than trusted from the client, so no client version can write a ledger that
 * does not balance.
 */
export function resolveSplits(
  amount: number,
  mode: "equal" | "shares" | "exact",
  participants: Id<"users">[],
  weights: { userId: Id<"users">; weight: number }[] | undefined,
  exact: { userId: Id<"users">; amount: number }[] | undefined,
): Split[] {
  switch (mode) {
    case "equal": {
      if (participants.length === 0) throw new Error("Choose who this is split between");
      return splitEvenly(amount, participants);
    }
    case "shares": {
      const rows = (weights ?? []).filter((w) => w.weight > 0);
      if (rows.length === 0) throw new Error("Give at least one person a share");
      return splitByWeight(
        amount,
        rows.map((w) => ({ user_id: w.userId, weight: w.weight })),
      );
    }
    case "exact": {
      const rows = (exact ?? []).filter((e) => e.amount !== 0);
      if (rows.length === 0) throw new Error("Enter what each person owes");
      const sum = rows.reduce((acc, e) => acc + e.amount, 0);
      if (sum !== amount) {
        // Said in minor units on purpose: the client formats the difference,
        // and it is the only message here a person is expected to act on.
        throw new Error(`The amounts add up to ${sum}, not ${amount}`);
      }
      for (const row of rows) requireAmount(row.amount, "Each share");
      return rows.map((e) => ({ user_id: e.userId, amount: e.amount }));
    }
  }
}

// ---------------------------------------------------------------------------
// Calendar
//
// Every date question here is a *wall clock* question — which month an expense
// landed in, what day a bill is due — so each one is answered by shifting the
// instant by the viewer's offset and then reading UTC parts. The server has no
// timezone of its own; without the offset a household in UTC+13 would see half
// its January in December.

export function shifted(at: number, offset: number): Date {
  return new Date(at + offset * 60_000);
}

/** Epoch-ms of local midnight on the 1st. `month` is 1-12 and may overflow. */
export function monthStart(year: number, month: number, offset: number): number {
  return Date.UTC(year, month - 1, 1) - offset * 60_000;
}

export function monthKey(at: number, offset: number): string {
  const d = shifted(at, offset);
  return `${d.getUTCFullYear()}-${d.getUTCMonth() + 1}`;
}

/**
 * The next occurrence of a recurring bill.
 *
 * Month arithmetic clamps rather than rolling over: the 31st of January
 * advances to the 28th of February, not to the 3rd of March, which is what
 * `setUTCMonth` alone would do and what makes a monthly bill wander forward a
 * few days a year.
 *
 * And it clamps against the bill's *anchor*, not the day it happens to be on
 * now: without one, the 31st became the 28th in February and stayed there for
 * good. All of it on the house's own calendar (`tzOffset`, minutes east): a
 * bill due at local midnight in Istanbul is the previous day in UTC, and
 * reading the UTC day rolled the 31st local to the 1st of the month after
 * next. A bill from before either field existed passes neither and rolls on
 * UTC from its own day, exactly as it always did.
 */
export function nextDue(due: number, cycle: Cycle, anchorDay?: number, zone: Zone = UTC_ZONE): number {
  switch (cycle) {
    case "once":
      return due;
    case "weekly":
      return addLocal(due, zone, 0, 7, undefined);
    case "biweekly":
      return addLocal(due, zone, 0, 14, undefined);
    case "monthly":
      return addLocal(due, zone, 1, 0, anchorDay);
    case "quarterly":
      return addLocal(due, zone, 3, 0, anchorDay);
    case "yearly":
      return addLocal(due, zone, 12, 0, anchorDay);
  }
}

/** A house's offset from UTC at an instant, in minutes east. */
export type Zone = (at: number) => number;
export const UTC_ZONE: Zone = () => 0;

/**
 * The offset of an IANA zone at `at`, in minutes east, or null when the
 * runtime cannot say. Read off `Intl`, so it follows daylight saving.
 */
export function zoneOffsetAt(at: number, timeZone: string): number | null {
  try {
    const parts = new Intl.DateTimeFormat("en-US", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date(at));
    const n = (type: string) => Number(parts.find((p) => p.type === type)?.value);
    const local = Date.UTC(n("year"), n("month") - 1, n("day"), n("hour") % 24, n("minute"), n("second"));
    if (!Number.isFinite(local)) return null;
    return Math.round((local - Math.floor(at / 1000) * 1000) / 60_000);
  } catch {
    return null;
  }
}

/**
 * How a bill reads the calendar: its IANA zone when it has one (daylight
 * saving included), else its fixed offset, else UTC as every bill before
 * 2.1.0. A zone the runtime cannot read falls back to the fixed offset.
 */
export function billZone(bill: { time_zone?: string; tz_offset?: number }): Zone {
  return zoneFor(bill.time_zone, bill.tz_offset);
}

export function zoneFor(timeZone: string | undefined, tzOffset: number | undefined): Zone {
  const fixed = tzOffset ?? 0;
  if (!timeZone) return () => fixed;
  return (at) => zoneOffsetAt(at, timeZone) ?? fixed;
}

/**
 * Moves `due` on by whole months and days of wall-clock time. Month
 * arithmetic clamps to the anchor (or the day it is on now) and the last day
 * of the target month; the time of day rides along unchanged, across a
 * daylight-saving change too (the instant is solved against the offset in
 * force on the new date).
 */
export function addLocal(
  due: number,
  zone: Zone,
  months: number,
  days: number,
  anchorDay: number | undefined,
): number {
  const local = shifted(due, zone(due));
  const y = local.getUTCFullYear();
  const m = local.getUTCMonth();
  const d = local.getUTCDate();
  const timeOfDay = local.getTime() - Date.UTC(y, m, d);
  let target: number;
  if (months === 0) {
    target = Date.UTC(y, m, d + days) + timeOfDay;
  } else {
    const day = anchorDay ?? d;
    // `Date.UTC` carries an overflowing month into the next year.
    const lastDay = new Date(Date.UTC(y, m + months + 1, 0)).getUTCDate();
    target = Date.UTC(y, m + months, Math.min(day, lastDay)) + timeOfDay;
  }
  // Wall-clock time to an instant: guess with the old offset, then use the
  // offset in force at the guess.
  const guess = target - zone(due) * 60_000;
  return target - zone(guess) * 60_000;
}

/** The day of the month `at` falls on, on the house's calendar. */
export function localDay(at: number, zone: Zone): number {
  return shifted(at, zone(at)).getUTCDate();
}

/** Whether a cycle is counted in months, and so has a day of the month. */
export function isMonthly(cycle: Cycle): boolean {
  return cycle === "monthly" || cycle === "quarterly" || cycle === "yearly";
}

export function requireAnchorDay(day: number): number {
  if (!Number.isInteger(day) || day < 1 || day > 31) {
    throw new Error("The day of the month has to be 1 to 31");
  }
  return day;
}

/** A readable IANA zone, or undefined (an unreadable one is dropped, not refused). */
export function cleanTimeZone(raw: string | undefined): string | undefined {
  const name = raw?.trim();
  if (!name || name.length > 64) return undefined;
  return zoneOffsetAt(Date.UTC(2026, 0, 1), name) === null ? undefined : name;
}

export function requireTzOffset(minutes: number): number {
  if (!Number.isFinite(minutes) || Math.abs(minutes) > MAX_TZ_OFFSET) {
    throw new Error("That time zone offset is not one");
  }
  return Math.round(minutes);
}

/** Whole days since the epoch, on the house's calendar. */
export function dayNumber(at: number, zone: Zone = UTC_ZONE): number {
  return Math.floor((at + zone(at) * 60_000) / DAY_MS);
}

/** Every person's all-time net in one currency: positive is owed to them. */
export function netBalances(
  expenses: LedgerExpense[],
  settlements: LedgerSettlement[],
): { paid: Map<string, number>; owed: Map<string, number>; net: Map<string, number> } {
  const paid = new Map<string, number>();
  const owed = new Map<string, number>();
  const net = new Map<string, number>();
  const bump = (map: Map<string, number>, key: string, by: number) =>
    map.set(key, (map.get(key) ?? 0) + by);
  for (const e of expenses) {
    // Each payer is credited their own part (several payers, 2.1.0); one
    // payer is the whole amount, as every expense before it.
    for (const p of payerParts(e)) {
      bump(paid, p.user_id, p.amount);
      bump(net, p.user_id, p.amount);
    }
    for (const s of e.splits) {
      bump(owed, s.user_id, s.amount);
      bump(net, s.user_id, -s.amount);
    }
  }
  for (const s of settlements) {
    bump(net, s.from_user, s.amount);
    bump(net, s.to_user, -s.amount);
  }
  return { paid, owed, net };
}

/**
 * The fewest payments that clear every balance: repeatedly match whoever is
 * owed the most against whoever owes the most. A household of four with
 * tangled debts settles in three transfers rather than twelve.
 */
export function settleTransfers(
  rows: { userId: Id<"users">; net: number }[],
): { from: Id<"users">; to: Id<"users">; amount: number }[] {
  const creditors = rows
    .filter((m) => m.net > 0)
    .map((m) => ({ id: m.userId, amount: m.net }))
    .sort((a, b) => b.amount - a.amount);
  const debtors = rows
    .filter((m) => m.net < 0)
    .map((m) => ({ id: m.userId, amount: -m.net }))
    .sort((a, b) => b.amount - a.amount);

  const transfers: { from: Id<"users">; to: Id<"users">; amount: number }[] = [];
  let ci = 0;
  let di = 0;
  while (ci < creditors.length && di < debtors.length) {
    const take = Math.min(creditors[ci].amount, debtors[di].amount);
    if (take > 0) {
      transfers.push({ from: debtors[di].id, to: creditors[ci].id, amount: take });
    }
    creditors[ci].amount -= take;
    debtors[di].amount -= take;
    if (creditors[ci].amount === 0) ci++;
    if (debtors[di].amount === 0) di++;
  }
  return transfers;
}
// ---------------------------------------------------------------------------
// Several payers (2.1.0)
//
// An expense used to have one payer, `paid_by`, credited the whole amount.
// `payers` is optional beside it: when present, each payer is credited their
// own part, the parts sum to the amount, and `paid_by` is kept as the largest
// payer so a build that knows only `paid_by` still draws something true (its
// balances are the server's, so they are right whatever it draws).

/** Who paid what: `payers` when there are several, else `paid_by` for all of it. */
export function payerParts(e: LedgerExpense): Payer[] {
  if (e.payers && e.payers.length > 0) return e.payers;
  return [{ user_id: e.paid_by, amount: e.amount }];
}

/**
 * Checks the payers of an amount and answers what is stored: `payers` only
 * when more than one person paid (one payer is plain `paid_by`), and
 * `paidBy`, the largest payer (the first of equals). Duplicates are merged,
 * zero rows dropped; every part must be a positive whole number and the parts
 * must sum to `total` exactly.
 */
export function normalizePayers(
  total: number,
  rows: { userId: Id<"users">; amount: number }[],
): { paidBy: Id<"users">; payers: Payer[] | undefined } {
  const merged = new Map<Id<"users">, number>();
  for (const row of rows) {
    if (row.amount === 0) continue;
    requireAmount(row.amount, "What each person paid");
    merged.set(row.userId, (merged.get(row.userId) ?? 0) + row.amount);
  }
  if (merged.size === 0) throw new Error("Choose who paid");
  const payers = [...merged.entries()].map(([user_id, amount]) => ({ user_id, amount }));
  const sum = payers.reduce((acc, p) => acc + p.amount, 0);
  if (sum !== total) throw new Error(`The payments add up to ${sum}, not ${total}`);
  let largest = payers[0];
  for (const p of payers) if (p.amount > largest.amount) largest = p;
  return { paidBy: largest.user_id, payers: payers.length > 1 ? payers : undefined };
}

/**
 * Several payers carried over to a new total, in proportion, so an edit that
 * changes only the amount (an older build cannot send payers) keeps who paid
 * and still sums exactly.
 */
export function scalePayers(payers: Payer[], total: number): Payer[] {
  return splitByWeight(
    total,
    payers.map((p) => ({ user_id: p.user_id, weight: p.amount })),
  );
}

/**
 * `scalePayers`, then tidied the way a fresh write is (`normalizePayers`): a
 * part that rounds to zero is dropped, and one payer left is no list at all.
 */
export function rescalePayers(
  payers: Payer[],
  total: number,
): { paidBy: Id<"users">; payers: Payer[] | undefined } {
  return normalizePayers(
    total,
    scalePayers(payers, total).map((p) => ({ userId: p.user_id, amount: p.amount })),
  );
}

// ---------------------------------------------------------------------------
// Itemized receipts (2.1.0)
//
// The phone reads the receipt (Vision and the on-device model); the server
// only checks the lines and splits. Items are stored for display and, when any
// line is assigned, decide the split: each line's amount goes to the people it
// is assigned to (evenly, to the minor unit), a line assigned to nobody goes to
// everyone in the expense, and the difference between the lines and the total
// (tax, tip, a discount) is shared in proportion to what each person's lines
// came to. The result always sums to the total.

export const MAX_ITEMS = 200;
export const MAX_ITEM_NAME = 120;

export type ItemInput = { name: string; amount: number; assignedTo?: Id<"users">[] };
export type StoredItem = { name: string; amount: number; assigned_to?: Id<"users">[] };

/**
 * The lines as stored: names trimmed and cut to 120 characters, empty names
 * refused, amounts whole minor units (a negative line is a discount), the
 * people on a line deduplicated, at most 200 lines. The lines must come to
 * more than zero.
 */
export function cleanItems(items: ItemInput[]): StoredItem[] {
  if (items.length > MAX_ITEMS) throw new Error(`A receipt can have at most ${MAX_ITEMS} lines`);
  const out: StoredItem[] = [];
  for (const item of items) {
    const name = item.name.trim().slice(0, MAX_ITEM_NAME);
    if (!name) throw new Error("Every line needs a name");
    if (!Number.isFinite(item.amount) || Math.round(item.amount) !== item.amount) {
      throw new Error("A line's amount must be a whole number of cents");
    }
    if (Math.abs(item.amount) > MAX_MINOR_UNITS) throw new Error("A line's amount is too large");
    const people = item.assignedTo ? [...new Set(item.assignedTo)] : undefined;
    out.push({
      name,
      amount: item.amount,
      ...(people && people.length > 0 ? { assigned_to: people } : {}),
    });
  }
  return out;
}

/** Whether any line names people, which is what makes the lines decide the split. */
export function itemsAssigned(items: StoredItem[] | undefined): boolean {
  return (items ?? []).some((i) => (i.assigned_to ?? []).length > 0);
}

/**
 * The exact split the lines make of `total`. `everyone` is who a line
 * assigned to nobody is shared by. Throws when a person's lines come to less
 * than nothing, or when every line together comes to nothing.
 */
export function itemizedSplits(
  total: number,
  items: StoredItem[],
  everyone: Id<"users">[],
): Split[] {
  const subtotal = new Map<Id<"users">, number>();
  const order: Id<"users">[] = [];
  const add = (id: Id<"users">, by: number) => {
    if (!subtotal.has(id)) order.push(id);
    subtotal.set(id, (subtotal.get(id) ?? 0) + by);
  };
  for (const item of items) {
    const people = item.assigned_to && item.assigned_to.length > 0 ? item.assigned_to : everyone;
    if (people.length === 0) throw new Error("Choose who this is split between");
    // A negative line (a discount) is shared the same way, rounded the same
    // way: `splitEvenly` of its absolute value, negated.
    const parts = splitEvenly(Math.abs(item.amount), people);
    for (const part of parts) add(part.user_id, item.amount < 0 ? -part.amount : part.amount);
  }
  for (const id of order) {
    if ((subtotal.get(id) ?? 0) < 0) throw new Error("A person's lines can't come to less than nothing");
  }
  const weights = order
    .map((id) => ({ user_id: id, weight: subtotal.get(id) ?? 0 }))
    .filter((w) => w.weight > 0);
  if (weights.length === 0) throw new Error("The lines have to add up to more than zero");
  return splitByWeight(total, weights);
}

// ---------------------------------------------------------------------------
// Splits from the house's own days (2.1.0, Plus)

const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;

/** Whether `day` is a real `YYYY-MM-DD` date. */
export function realDay(day: string): boolean {
  if (!DAY_RE.test(day)) return false;
  const at = Date.parse(`${day}T00:00:00Z`);
  return Number.isFinite(at) && new Date(at).toISOString().slice(0, 10) === day;
}

/** The days from `from` to `to` inclusive, at most `cap` (an empty list if `to` is before `from`). */
export function daysBetween(from: string, to: string, cap: number): string[] {
  const start = Date.parse(`${from}T00:00:00Z`);
  const out: string[] = [];
  for (let i = 0; i < cap; i++) {
    const day = new Date(start + i * DAY_MS).toISOString().slice(0, 10);
    if (day > to) break;
    out.push(day);
  }
  return out;
}

/** `YYYY-MM-DD` of an instant at a fixed offset (minutes east). */
export function dayAt(at: number, tzOffsetMinutes = 0): string {
  return new Date(at + tzOffsetMinutes * 60_000).toISOString().slice(0, 10);
}

/**
 * "Split by who was home for dinner": each person's weight is the dinners
 * they said they were home (or late) for in the range, guests included, never
 * on a day they were away. People who said nothing count nothing. When nobody
 * in the split answered at all, everyone weighs the same (`equal: true`).
 */
export function presenceWeights(
  people: Id<"users">[],
  days: string[],
  answers: { user_id: Id<"users">; day: string; status: "home" | "out" | "late"; guests?: number }[],
  away: { user_id: Id<"users">; from: string; to: string }[],
): { weights: { user_id: Id<"users">; weight: number }[]; equal: boolean } {
  const inRange = new Set(days);
  const wanted = new Set(people);
  const counts = new Map<Id<"users">, number>();
  for (const a of answers) {
    if (!wanted.has(a.user_id) || !inRange.has(a.day)) continue;
    if (a.status === "out") continue;
    if (away.some((r) => r.user_id === a.user_id && r.from <= a.day && a.day <= r.to)) continue;
    const guests = Math.max(0, Math.min(20, Math.round(a.guests ?? 0)));
    counts.set(a.user_id, (counts.get(a.user_id) ?? 0) + 1 + guests);
  }
  const weights = people.map((id) => ({ user_id: id, weight: counts.get(id) ?? 0 }));
  if (weights.every((w) => w.weight === 0)) {
    return { weights: people.map((id) => ({ user_id: id, weight: 1 })), equal: true };
  }
  return { weights: weights.filter((w) => w.weight > 0), equal: false };
}

/**
 * "A bill that knows you were away": each person's base weight (1 for an
 * equal bill, their share otherwise) scaled by the days of the cycle they
 * were not away. When that leaves nobody, the base weights stand.
 */
export function awayWeights(
  base: { user_id: Id<"users">; weight: number }[],
  days: string[],
  away: { user_id: Id<"users">; from: string; to: string }[],
): { weights: { user_id: Id<"users">; weight: number }[]; awayDays: Map<Id<"users">, number> } {
  const awayDays = new Map<Id<"users">, number>();
  for (const b of base) {
    const n = days.filter((d) =>
      away.some((r) => r.user_id === b.user_id && r.from <= d && d <= r.to),
    ).length;
    awayDays.set(b.user_id, n);
  }
  const total = days.length;
  const scaled = base
    .map((b) => ({
      user_id: b.user_id,
      weight: total === 0 ? b.weight : b.weight * (total - (awayDays.get(b.user_id) ?? 0)),
    }))
    .filter((w) => w.weight > 0);
  return { weights: scaled.length > 0 ? scaled : base, awayDays };
}

/**
 * The instant a cycle that ends at `due` began: one cycle back, on the same
 * calendar rules `nextDue` moves forward by.
 */
export function previousDue(due: number, cycle: Cycle, anchorDay?: number, zone: Zone = UTC_ZONE): number {
  switch (cycle) {
    case "once":
      return due;
    case "weekly":
      return addLocal(due, zone, 0, -7, undefined);
    case "biweekly":
      return addLocal(due, zone, 0, -14, undefined);
    case "monthly":
      return addLocal(due, zone, -1, 0, anchorDay);
    case "quarterly":
      return addLocal(due, zone, -3, 0, anchorDay);
    case "yearly":
      return addLocal(due, zone, -12, 0, anchorDay);
  }
}

// ---------------------------------------------------------------------------
// Currency conversion (2.1.0, Plus): display only, the ledger never changes
// currency. Rates are the ECB's euro reference rates (units of a currency per
// euro), fetched daily (fx.ts).

/** The ECB's daily file, as `{ date, rates }`, or null when it cannot be read. */
export function parseEcbDaily(xml: string): { date: string; rates: { currency: string; rate: number }[] } | null {
  const dateMatch = /<Cube\s+time=['"](\d{4}-\d{2}-\d{2})['"]/.exec(xml);
  if (!dateMatch) return null;
  const rates: { currency: string; rate: number }[] = [];
  const re = /<Cube\s+currency=['"]([A-Z]{3})['"]\s+rate=['"]([0-9.]+)['"]/g;
  for (let m = re.exec(xml); m; m = re.exec(xml)) {
    const rate = Number(m[2]);
    if (Number.isFinite(rate) && rate > 0) rates.push({ currency: m[1], rate });
  }
  if (rates.length === 0) return null;
  return { date: dateMatch[1], rates };
}

/**
 * `minor` units of `from` in `to`'s minor units, by euro reference rates
 * (`rates.get("EUR")` is 1 whether listed or not). Null when either currency
 * has no rate.
 */
export function convertMinor(
  minor: number,
  from: string,
  to: string,
  rates: Map<string, number>,
): number | null {
  const f = from.toUpperCase();
  const t = to.toUpperCase();
  if (f === t) return minor;
  const rf = f === "EUR" ? 1 : rates.get(f);
  const rt = t === "EUR" ? 1 : rates.get(t);
  if (!rf || !rt) return null;
  const major = minor / 10 ** fractionDigits(f);
  return Math.round((major / rf) * rt * 10 ** fractionDigits(t));
}

/** A minor amount as a plain decimal string ("12.50", "120", "1.250"), for a file. */
export function decimalString(minor: number, currency: string): string {
  const digits = fractionDigits(currency);
  const sign = minor < 0 ? "-" : "";
  const abs = Math.abs(minor);
  if (digits === 0) return `${sign}${abs}`;
  const unit = 10 ** digits;
  return `${sign}${Math.floor(abs / unit)}.${String(abs % unit).padStart(digits, "0")}`;
}

// ---------------------------------------------------------------------------
// Export (2.1.0, Plus)

/** One CSV field: quoted when it has to be, and never read as a formula by a spreadsheet. */
export function csvField(raw: string | number | null | undefined): string {
  let s = raw === null || raw === undefined ? "" : String(raw);
  // A cell starting with = + - @ (or a tab/CR) is a formula to Excel and
  // Numbers; a title is not. Numbers we wrote ourselves are left alone.
  if (typeof raw === "string" && /^[=+\-@\t\r]/.test(s)) s = `'${s}`;
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

export function csvLine(fields: (string | number | null | undefined)[]): string {
  return fields.map(csvField).join(",");
}

// ---------------------------------------------------------------------------
// The month in the house (2.1.0, Plus)

export const MONTH_NAMES = [
  "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December",
];

/** The hour from which the 1st's report goes out, house time. */
export const REPORT_HOUR = 9;
/** The hour after which it no longer does (a missed hour is caught by the next). */
export const REPORT_LAST_HOUR = 11;

/**
 * Whether UTC `now` can be the 1st of a month between 09:00 and 11:59
 * somewhere between UTC-12 and UTC+14: the last day of a month from 19:00
 * UTC, or any hour of the 1st.
 */
export function maybeFirstMorning(now: number): boolean {
  const d = new Date(now);
  if (d.getUTCDate() === 1) return true;
  const tomorrow = new Date(now + DAY_MS);
  return tomorrow.getUTCDate() === 1 && d.getUTCHours() >= REPORT_HOUR + 24 - 14;
}

/** Whether `at` is the 1st, 09:00–11:59, at this offset. */
export function firstMorning(at: number, tz: number): boolean {
  const local = new Date(at + tz * 60_000);
  const hour = local.getUTCHours();
  return local.getUTCDate() === 1 && hour >= REPORT_HOUR && hour <= REPORT_LAST_HOUR;
}

/** The month before the one `at` falls in at this offset, as `{ year, month }` (1-12). */
export function previousMonth(at: number, tz: number): { year: number; month: number } {
  const local = new Date(at + tz * 60_000);
  const y = local.getUTCFullYear();
  const m = local.getUTCMonth(); // 0-based: this is already "last month" 1-based
  return m === 0 ? { year: y - 1, month: 12 } : { year: y, month: m };
}

/** A whole-number percentage change, or null when there is nothing to compare with. */
export function percentChange(now: number, before: number): number | null {
  if (before <= 0) return null;
  return Math.round(((now - before) / before) * 100);
}

// ---------------------------------------------------------------------------
// Payment requests (2.1.0): the chat card's words, for every build that only
// reads text.

export type RequestCard = {
  amount: number;
  currency: string;
  note?: string;
  status: "open" | "paid" | "cancelled";
  paid_amount?: number;
};

export function paymentCardText(row: RequestCard): string {
  const asked = formatMoney(row.amount, row.currency);
  const paid = Math.min(row.paid_amount ?? 0, row.amount);
  let head: string;
  if (row.status === "paid") {
    head = paid > 0 && paid !== row.amount
      ? `Paid: ${formatMoney(paid, row.currency)} of ${asked}`
      : `Paid: ${asked}`;
  } else if (row.status === "cancelled") {
    head = paid > 0
      ? `Payment request closed: ${formatMoney(paid, row.currency)} of ${asked} paid`
      : `Payment request cancelled: ${asked}`;
  } else if (paid > 0) {
    head = `Paid ${formatMoney(paid, row.currency)} of ${asked} · ${formatMoney(row.amount - paid, row.currency)} left`;
  } else {
    head = `Payment request: ${asked}`;
  }
  return row.note ? `${head} · ${row.note}` : head;
}

/**
 * A payment against a request: the part must be more than nothing and at most
 * what is still owed. Answers what is paid after it and whether that closes it.
 */
export function applyRequestPayment(
  asked: number,
  paidSoFar: number,
  part: number,
): { paid: number; remaining: number; closes: boolean } {
  requireAmount(part, "The payment");
  const owed = asked - paidSoFar;
  if (part > owed) throw new Error("That is more than is still owed");
  const paid = paidSoFar + part;
  return { paid, remaining: asked - paid, closes: paid >= asked };
}

/**
 * The receipt lines an edit leaves (`finance:updateExpense`). `sent` is the
 * edit's `items` (absent, `null` to remove, or new lines). Stored lines decide
 * the split only while nobody asks for another one: every build sends the
 * split it shows on an edit, so a split sent without lines drops lines that
 * were deciding it. Lines assigned to nobody never decided anything and stay.
 */
export function itemsAfterEdit(
  stored: StoredItem[] | undefined,
  sent: ItemInput[] | null | undefined,
  otherSplitAsked: boolean,
): StoredItem[] | undefined {
  if (sent === null) return undefined;
  if (sent !== undefined) return cleanItems(sent);
  if (otherSplitAsked && itemsAssigned(stored)) return undefined;
  return stored;
}
