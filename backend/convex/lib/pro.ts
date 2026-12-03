// Household Pro: who carries it, and the one check every Pro write makes.
//
// A house is Pro while any current member holds an unexpired `pro`
// entitlement (a `pro_entitlements` row, written from RevenueCat's answer by
// convex/pro.ts) — and the house is one of the `PLUS_HOMES_PER_PERSON`
// homes that member's Plus covers (the ones they chose, then join order,
// `coveredHomes`), so one subscription cannot carry every house its owner
// walks into. Read per member: a house is a handful of people, so this
// is a handful of indexed point reads, never a scan.
//
// Three switches, all deployment env vars:
//   PRO_ENFORCE        "on" makes `requirePro` refuse and the coercions
//                      apply. Unset, every gate is a no-op: one deployment
//                      serves builds that have no paywall, and they must keep
//                      working until the census says they are gone.
//   PRO_SANDBOX        "on" counts sandbox purchases (TestFlight, App Review).
//   PRO_COMP_USER_IDS  comma-separated user ids that are always Pro — the
//                      owner's own testing, never a sales channel.
//
// Reads never call any of this to refuse. Pro gates features, never the
// household's own data: a house that stops paying keeps reading everything it
// wrote.

import { ConvexError } from "convex/values";
import { Doc, Id } from "../_generated/dataModel";
import { QueryCtx, MutationCtx } from "../_generated/server";

/**
 * What a refusal names, so the app's paywall opens on what was reached for.
 * Mirrors the app's `ProFeature` registry. A hint, not a contract: an unknown
 * value must degrade to a generic paywall on the client.
 */
export type ProFeature =
  | "calendar"
  | "calendarPlus"
  | "mealPlanning"
  | "recipeImport"
  | "finance"
  | "shoppingCategories"
  | "customMovieLists"
  | "archiveNow"
  | "eventFromElsewhere"
  | "expenseFromElsewhere"
  | "issues"
  | "multipleHomes"
  | "houseSize"
  | "matureContent"
  | "messages";

export type ProStatus = {
  pro: boolean;
  /** Whose entitlement makes the house Pro. Absent when it isn't. */
  carriedBy?: Id<"users">;
  /** When the carrier's access ends; `null` is lifetime (or comped). */
  expiresAt?: number | null;
  willRenew?: boolean;
};

export function proEnforced(): boolean {
  return process.env.PRO_ENFORCE === "on";
}

function sandboxCounts(): boolean {
  return process.env.PRO_SANDBOX === "on";
}

function compedUsers(): Set<string> {
  return new Set(
    (process.env.PRO_COMP_USER_IDS ?? "")
      .split(",")
      .map((s) => s.trim())
      .filter((s) => s.length > 0),
  );
}

/** Whether one entitlement row grants Pro at `now`. */
export function entitlementActive(row: Doc<"pro_entitlements">, now: number): boolean {
  if (row.is_sandbox && !sandboxCounts()) return false;
  return row.expires_at === null || row.expires_at > now;
}

/** A person's own row, if any. One per person; `.first()` tolerates a race. */
export async function entitlementOf(
  ctx: QueryCtx | MutationCtx,
  userId: Id<"users">,
): Promise<Doc<"pro_entitlements"> | null> {
  return await ctx.db
    .query("pro_entitlements")
    .withIndex("by_user", (q) => q.eq("user_id", userId))
    .first();
}

/**
 * How many homes one person's Plus covers. A house is Plus through a member,
 * so without a cap one subscription that joins five houses makes all five
 * Plus. With it, a person's Plus covers the first homes they joined, in join
 * order, and any further home they are in gets nothing from them (it is still
 * Plus if another member there carries Plus with room to spare). Nobody is
 * refused a home or taken out of one for it: a third home is simply not
 * covered. Comped people follow the same cap.
 */
export const PLUS_HOMES_PER_PERSON = 2;

/**
 * How many people a house without Plus may have. A third person joins only a
 * Plus house, or brings Plus with them (their own, with a slot free, which
 * covers the house the moment they are in). Nobody is ever taken out for it:
 * a house that is already bigger, or whose Plus lapses, keeps everyone and
 * only stops taking new people.
 */
export const FREE_HOUSE_MEMBERS = 2;

/**
 * Whether `user` joining `home` needs Plus for the house's size: they are not
 * in it yet, it already has `FREE_HOUSE_MEMBERS` people, nobody's Plus covers
 * it, and their own Plus would not cover it either. Ignores `PRO_ENFORCE`, so
 * `invites:preview` can say it ahead; `joinHome` refuses only when enforced.
 */
export async function houseNeedsPlus(
  ctx: QueryCtx | MutationCtx,
  user: Doc<"users">,
  home: Doc<"homes">,
): Promise<boolean> {
  const members = home.members ?? [];
  if (members.includes(user._id)) return false;
  if (members.length < FREE_HOUSE_MEMBERS) return false;
  if ((await homeProStatus(ctx, home)).pro) return false;
  if (!(await userHasPro(ctx, user._id))) return true;
  return (await coveredHomes(ctx, user)).length >= PLUS_HOMES_PER_PERSON;
}

/**
 * How many times one person may move their Plus off a home within
 * `PLUS_MOVE_WINDOW_MS`. Moving is how a person picks which homes their Plus
 * covers; without a limit one subscription could rotate through every house
 * its owner belongs to. Filling a free slot is not a move and is never
 * limited.
 */
export const PLUS_MOVE_LIMIT = 3;
export const PLUS_MOVE_WINDOW_MS = 30 * 24 * 60 * 60 * 1000;

/** The moves that still count against the limit at `now`, oldest first. */
export function recentMoves(user: Doc<"users">, now: number): number[] {
  return (user.plus_moves ?? []).filter((t) => t > now - PLUS_MOVE_WINDOW_MS).sort((a, b) => a - b);
}

/** When the next move is allowed: `null` when one is allowed now. */
export function nextMoveAt(user: Doc<"users">, now: number): number | null {
  const moves = recentMoves(user, now);
  if (moves.length < PLUS_MOVE_LIMIT) return null;
  return moves[moves.length - PLUS_MOVE_LIMIT] + PLUS_MOVE_WINDOW_MS;
}

/**
 * The homes a person's own Plus covers, in order: first the homes they chose
 * (`users.plus_homes`), then, for any slot left, the homes in their
 * `home_id` mirror in join order; at most `PLUS_HOMES_PER_PERSON`, and only
 * homes that still exist and still list them.
 *
 * Join order is the order of `users.home_id`. Every writer appends on join
 * (`homes.create`, `homes.join`, `demo.seedHousehold`: a `Set` of the old
 * array plus the new id, which keeps the order and puts the new one last) and
 * every remover filters (`departHome`, `cascadeDeleteHome`), which keeps the
 * order of what is left; leaving and coming back is a new join, at the end.
 * A person who never chose has no `plus_homes` and is covered in join order,
 * as everybody was before choosing existed. A chosen home they left frees its
 * slot, which the next home in join order takes.
 *
 * Says nothing about whether the person carries Plus; ask `userHasPro`.
 */
export async function coveredHomes(
  ctx: QueryCtx | MutationCtx,
  user: Doc<"users">,
): Promise<Id<"homes">[]> {
  const covered: Id<"homes">[] = [];
  const seen = new Set<Id<"homes">>();
  for (const id of [...(user.plus_homes ?? []), ...(user.home_id ?? [])]) {
    if (covered.length >= PLUS_HOMES_PER_PERSON) break;
    if (seen.has(id)) continue;
    seen.add(id);
    const home = await ctx.db.get(id);
    if (home && (home.members ?? []).includes(user._id)) covered.push(id);
  }
  return covered;
}

/**
 * Whether this member's Plus, if they carry it, reaches `home`: whether
 * `home` is among the homes `coveredHomes` gives them.
 *
 * A member whose mirror lacks `home` (it should never, but the two are
 * separate documents) is treated as having joined it last: covered only
 * while a slot is free.
 */
async function coversHome(
  ctx: QueryCtx | MutationCtx,
  userId: Id<"users">,
  home: Doc<"homes">,
): Promise<boolean> {
  if (!(home.members ?? []).includes(userId)) return false;
  const user = await ctx.db.get(userId);
  if (!user) return false;
  const covered = await coveredHomes(ctx, user);
  if (covered.includes(home._id)) return true;
  const listed = (user.home_id ?? []).includes(home._id) || (user.plus_homes ?? []).includes(home._id);
  return !listed && covered.length < PLUS_HOMES_PER_PERSON;
}

/** One member whose Plus covers a house, and how long for. */
export type Carrier = {
  userId: Id<"users">;
  expiresAt: number | null;
  willRenew: boolean;
};

/**
 * Who carries Plus for `home`, best first, at most `limit` of them.
 *
 * A member carries it for this home only when they hold Plus (an active
 * entitlement, or the comp list) *and* this home is one their Plus covers
 * (`coveredHomes`). Coverage is checked only for members who hold Plus, and
 * only until `limit` are found, so a house nobody pays for costs what it
 * always did: one indexed read per member.
 *
 * `prefer` comes first when they carry it — the caller, so "your Plus covers
 * this house" is said to the person who pays rather than to whoever sorts
 * first. Then lifetime beats a date, and the latest date wins; a comped member
 * comes after every paying one. `exclude` is left out entirely, to ask "would
 * this house still be Plus without them?".
 */
export async function homeCarriers(
  ctx: QueryCtx | MutationCtx,
  home: Doc<"homes">,
  opts: { prefer?: Id<"users">; exclude?: Id<"users">; limit?: number } = {},
): Promise<Carrier[]> {
  const limit = opts.limit ?? Number.POSITIVE_INFINITY;
  const members = (home.members ?? []).filter((m) => m !== opts.exclude);
  if (members.length === 0 || limit <= 0) return [];

  const comped = compedUsers();
  const now = Date.now();
  const rows = await Promise.all(members.map((m) => entitlementOf(ctx, m)));
  const active = rows.filter(
    (r): r is Doc<"pro_entitlements"> => r !== null && entitlementActive(r, now),
  );
  // A comped member with a paid row is judged by the row: same answer, and
  // the row has a real end date to show.
  const compedOnly = members.filter((m) => comped.has(m) && !active.some((r) => r.user_id === m));
  if (active.length === 0 && compedOnly.length === 0) return [];

  const candidates: Carrier[] = [
    ...[...active]
      .sort((a, b) => {
        if (a.expires_at === null) return b.expires_at === null ? 0 : -1;
        if (b.expires_at === null) return 1;
        return b.expires_at - a.expires_at;
      })
      .map((r) => ({ userId: r.user_id, expiresAt: r.expires_at, willRenew: r.will_renew })),
    ...compedOnly.map((m) => ({ userId: m, expiresAt: null, willRenew: true })),
  ];
  const preferred = candidates.findIndex((c) => c.userId === opts.prefer);
  if (preferred > 0) candidates.unshift(...candidates.splice(preferred, 1));

  const carriers: Carrier[] = [];
  for (const candidate of candidates) {
    if (carriers.length >= limit) break;
    if (await coversHome(ctx, candidate.userId, home)) carriers.push(candidate);
  }
  return carriers;
}

/**
 * Whether `home` is Pro, and who carries it: the first of `homeCarriers`.
 */
export async function homeProStatus(
  ctx: QueryCtx | MutationCtx,
  home: Doc<"homes">,
  prefer?: Id<"users">,
  exclude?: Id<"users">,
): Promise<ProStatus> {
  const [first] = await homeCarriers(ctx, home, { prefer, exclude, limit: 1 });
  if (!first) return { pro: false };
  return {
    pro: true,
    carriedBy: first.userId,
    expiresAt: first.expiresAt,
    willRenew: first.willRenew,
  };
}

/**
 * Whether this one person carries Plus themselves: their own active
 * entitlement, or the comp list. Not "is any house of theirs Plus" — that is
 * `homeProStatus` — and not capped: a person past `PLUS_HOMES_PER_PERSON`
 * homes still has Plus, it just covers only the first ones. For what Plus
 * grants a person rather than a house (more than one home, mature titles).
 */
export async function userHasPro(
  ctx: QueryCtx | MutationCtx,
  userId: Id<"users">,
): Promise<boolean> {
  if (compedUsers().has(userId)) return true;
  const row = await entitlementOf(ctx, userId);
  return row !== null && entitlementActive(row, Date.now());
}

/**
 * Whether a Plus feature that names no house may be used by this person: true
 * when enforcement is off, when they carry Plus themselves, or when any home
 * they belong to is Plus. For the few functions that take no `homeId` (old
 * builds call them without one). A person has a handful of homes, so this is
 * a handful of point reads.
 */
export async function anyHomeAllows(
  ctx: QueryCtx | MutationCtx,
  user: Doc<"users">,
): Promise<boolean> {
  if (!proEnforced()) return true;
  if (await userHasPro(ctx, user._id)) return true;
  for (const id of user.home_id ?? []) {
    const home = await ctx.db.get(id);
    if (!home || !(home.members ?? []).includes(user._id)) continue;
    if ((await homeProStatus(ctx, home)).pro) return true;
  }
  return false;
}

async function loadHome(
  ctx: QueryCtx | MutationCtx,
  home: Doc<"homes"> | Id<"homes">,
): Promise<Doc<"homes"> | null> {
  return typeof home === "string" ? await ctx.db.get(home) : home;
}

/**
 * Whether a Pro-only *choice* may stand for this house: true when enforcement
 * is off or the house is Pro. For the coercions (shopping categories), where
 * a free house's write still lands with the free value instead.
 */
export async function proAllows(
  ctx: QueryCtx | MutationCtx,
  home: Doc<"homes"> | Id<"homes">,
): Promise<boolean> {
  if (!proEnforced()) return true;
  const doc = await loadHome(ctx, home);
  if (!doc) return false;
  return (await homeProStatus(ctx, doc)).pro;
}

/**
 * Refuses a Pro write for a house without Pro.
 *
 * Throws `ConvexError({ code: "PRO_REQUIRED", feature })` — structured, so the
 * app can tell it from every other failure and open the paywall on `feature`
 * (convex-swift hands the data over as JSON). A no-op while `PRO_ENFORCE` is
 * not "on". Call it after the membership check, so a stranger learns nothing
 * about a house's plan.
 */
export async function requirePro(
  ctx: QueryCtx | MutationCtx,
  home: Doc<"homes"> | Id<"homes">,
  feature: ProFeature,
): Promise<void> {
  if (await proAllows(ctx, home)) return;
  throw proRequired(feature);
}

/** The refusal itself, for a gate that has already decided. */
export function proRequired(feature: ProFeature): ConvexError<{ code: string; feature: string }> {
  return new ConvexError({ code: "PRO_REQUIRED", feature });
}
