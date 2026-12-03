// The write side of server-pushed Live Activities: what a mutation calls when
// something an activity shows has changed. Cheap when nobody is watching: one
// indexed read, and nothing is written or scheduled unless an activity for
// that thing is registered (convex/liveActivity.ts).
//
// Coalesced per activity ref: a burst of ticks at the till becomes one push,
// at most one every `MIN_GAP_MS`, the first after `DEBOUNCE_MS`.

import { Id } from "../_generated/dataModel";
import { MutationCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import { DEBOUNCE_MS, LiveKind, MIN_GAP_MS } from "./liveActivity";

const STUCK_MS = 60_000;

/** Asks for one coalesced push to every activity showing `kind`/`ref`. */
export async function liveNudge(
  ctx: MutationCtx,
  kind: LiveKind,
  ref: string,
  homeId: Id<"homes">,
): Promise<void> {
  const watching = await ctx.db
    .query("live_activities")
    .withIndex("by_ref", (q) => q.eq("kind", kind).eq("ref", ref))
    .first();
  if (!watching) return;
  const channel = await ctx.db
    .query("live_channels")
    .withIndex("by_ref", (q) => q.eq("kind", kind).eq("ref", ref))
    .first();
  const now = Date.now();
  if (channel?.ended) return;
  // One push pending already. A pending one that never ran (its action
  // failed before it could clear the flag) is retried after a minute.
  if (channel?.scheduled && now - (channel.scheduled_at ?? 0) < STUCK_MS) return;
  const delay = Math.max(DEBOUNCE_MS, (channel?.last_push_at ?? 0) + MIN_GAP_MS - now);
  if (channel) {
    await ctx.db.patch(channel._id, { scheduled: true, scheduled_at: now });
  } else {
    await ctx.db.insert("live_channels", {
      home_id: homeId,
      kind,
      ref,
      scheduled: true,
      scheduled_at: now,
      last_push_at: 0,
    });
  }
  await ctx.scheduler.runAfter(delay, internal.liveActivity.flush, { kind, ref });
}

/** Ends every activity showing `kind`/`ref` now, with a final state. */
export async function liveEnd(ctx: MutationCtx, kind: LiveKind, ref: string): Promise<void> {
  const watching = await ctx.db
    .query("live_activities")
    .withIndex("by_ref", (q) => q.eq("kind", kind).eq("ref", ref))
    .first();
  if (!watching) return;
  await ctx.scheduler.runAfter(0, internal.liveActivity.flush, { kind, ref, final: true });
}

/** The shopping list changed: every open trip in the house shows it. */
export async function shoppingChanged(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  /** An item ticked or unticked: counted on every open trip as "bought". */
  tick?: { id: Id<"shopping_items">; purchased: boolean },
): Promise<void> {
  const trips = await ctx.db
    .query("shopping_trips")
    .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("ended_at", undefined))
    .take(10);
  for (const trip of trips) {
    if (tick) {
      const ids = (trip.bought_ids ?? []).filter((id) => id !== tick.id);
      if (tick.purchased) ids.push(tick.id);
      await ctx.db.patch(trip._id, { bought_ids: ids.slice(-MAX_TRIP_BOUGHT) });
    }
    await liveNudge(ctx, "shoppingTrip", trip._id, homeId);
  }
}

/** Ticked items one trip remembers (its "bought" count). */
const MAX_TRIP_BOUGHT = 500;

/** A movie round's votes changed (or it closed or went). */
export async function movieRoundChanged(
  ctx: MutationCtx,
  poll: { _id: Id<"polls">; home_id: Id<"homes">; type?: string },
): Promise<void> {
  if (poll.type !== "movie") return;
  await liveNudge(ctx, "movieNight", poll._id, poll.home_id);
}

/** Tonight's ref for a house and its day. */
export function tonightRef(homeId: Id<"homes"> | string, day: string): string {
  return `${homeId}:${day}`;
}

/** A dinner answer or dinner plan for `day` changed. */
export async function tonightChanged(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  day: string,
): Promise<void> {
  await liveNudge(ctx, "tonight", tonightRef(homeId, day), homeId);
}

/**
 * Someone left the house (lib/membership.ts `departHome`): their activities
 * there stop being pushed, and a trip they had open ends.
 */
export async function forgetMemberLive(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  userId: Id<"users">,
): Promise<void> {
  const [rows, trips] = await Promise.all([
    ctx.db
      .query("live_activities")
      .withIndex("by_user", (q) => q.eq("user_id", userId).eq("home_id", homeId))
      .take(100),
    ctx.db
      .query("shopping_trips")
      .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("ended_at", undefined))
      .take(20),
  ]);
  await Promise.all(rows.map((r) => ctx.db.delete(r._id)));
  const now = Date.now();
  await Promise.all(
    trips.filter((t) => t.user_id === userId).map((t) => ctx.db.patch(t._id, { ended_at: now })),
  );
}
