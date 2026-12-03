// The database side of a movie round's phases (lib/movieRound.ts is the
// pure side): polls.ts and lib/membership.ts both bring a round up to date.

import { Doc, Id } from "../_generated/dataModel";
import { MutationCtx } from "../_generated/server";
import { liveEnd, movieRoundChanged } from "./liveNudge";
import { phasePatch, roundProgress } from "./movieRound";

/** Votes and items a round's phase is read from; a round is thirty cards. */
const ROUND_ITEMS_MAX = 500;
const ROUND_VOTES_MAX = 5000;

export async function movieProgress(ctx: MutationCtx, poll: Doc<"polls">) {
  const [home, items, votes] = await Promise.all([
    ctx.db.get(poll.home_id),
    ctx.db.query("poll_items").withIndex("by_poll", (q) => q.eq("poll_id", poll._id)).take(ROUND_ITEMS_MAX),
    ctx.db.query("poll_votes").withIndex("by_poll", (q) => q.eq("poll_id", poll._id)).take(ROUND_VOTES_MAX),
  ]);
  return roundProgress({
    items,
    votes,
    members: (home?.members ?? []) as string[],
    startedWith: poll.started_with as string[] | undefined,
  });
}

/**
 * Brings an open movie round's phase up to date after its votes changed:
 * who has finished, and whether everyone has (`decided_at`, `result`). The
 * round stays `active` once decided, so its matches stay in front of the
 * house for the evening; the sweep closes it later. Writes to the poll only
 * when a phase moved, so an ordinary swipe re-publishes no list.
 */
export async function refreshMovieRound(
  ctx: MutationCtx,
  poll: Doc<"polls">,
  now: number,
  stamp: "lastVote" | "now" = "lastVote",
) {
  if (poll.type !== "movie" || poll.status === "closed") return null;
  const progress = await movieProgress(ctx, poll);
  const patch = phasePatch(poll, progress, now, stamp);
  if (patch) {
    await ctx.db.patch(poll._id, {
      finished_ids: patch.finished_ids as Id<"users">[],
      decided_at: patch.decided_at,
      result: patch.result,
    });
    // The Live Activity hears it: decided, it switches to the result and
    // ends itself after the evening (liveActivity.ts).
    await movieRoundChanged(ctx, poll);
  }
  return progress;
}

/** Ends a movie round: closed for everyone, its Live Activities ended. */
export async function closeMovieRound(ctx: MutationCtx, poll: Doc<"polls">, now: number) {
  await ctx.db.patch(poll._id, { status: "closed", closed_at: now, updated: now });
  await liveEnd(ctx, "movieNight", poll._id);
}

/** A house's open movie rounds. One normally; a few at most from before
 * `polls:create` ended the old one. */
export async function openMovieRounds(ctx: MutationCtx, homeId: Id<"homes">) {
  return await ctx.db
    .query("polls")
    .withIndex("by_home_type_status", (q) => q.eq("home_id", homeId).eq("type", "movie").eq("status", "active"))
    .take(10);
}

/**
 * Somebody left the house: the round may have been waiting only for them.
 * Decided this way, it is stamped now so it still gets its evening.
 */
export async function membersLeftMovieRounds(ctx: MutationCtx, homeId: Id<"homes">) {
  const now = Date.now();
  for (const poll of await openMovieRounds(ctx, homeId)) {
    await refreshMovieRound(ctx, poll, now, "now");
  }
}
