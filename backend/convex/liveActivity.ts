// Live Activities the server keeps up to date (all free): the shopping trip,
// movie night and Tonight. Shapes and payloads are in lib/liveActivity.ts
// (read its header before changing anything the phone decodes); the write-side
// hooks other modules call are in lib/liveNudge.ts; the APNs sender is
// push.ts `sendLiveActivity`.
//
// Tokens. A running activity's update token is registered with
// `registerActivity` (one row per token, `live_activities`); a device's
// push-to-start token per activity type with `registerStartToken`
// (`live_start_tokens`). Both carry the device's ordinary APNs token when the
// app sends it, so `push:unregisterDevice` (sign-out) drops them too;
// `unregisterLive` does it explicitly; account deletion, leaving a house and
// the house purge delete them; APNs 410 / BadDeviceToken prunes them.
//
// Flow. A change calls `liveNudge` (coalesced, at most one push per ref every
// 5 s) → `flush` (action) → `takeFlush` (builds the state, marks the channel)
// → `sendLiveActivity`. `tick` (crons.ts, every 15 minutes) ends what is due,
// ends forgotten trips, cleans up, and once an hour runs `tonightRun`, which
// push-to-starts Tonight at 16:00 where the device is (its zone, else the
// house's). Each registrant ends by its own `ends_at`; ends go at APNs
// priority 10, updates at 5.

import { ConvexError, v } from "convex/values";
import { internalAction, internalMutation, mutation, MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireHomeMember, requireUser } from "./lib/auth";
import { liveKind, apnsEnvironment } from "./lib/recordTables";
import {
  ACTIVITY_LIFETIME_MS,
  ATTRIBUTES_TYPE,
  LiveKind,
  TRIP_MAX_MS,
  fitPayload,
  movieState,
  shoppingState,
  short,
  inTonightWindow,
  tonightAlert,
  tonightClock,
  tonightEndFor,
  tonightState,
  tonightWorthStarting,
  type ContentState,
  type LivePayloadInput,
  type TonightState,
} from "./lib/liveActivity";
import { liveNudge } from "./lib/liveNudge";
import { deliveryFor, isValidTimeZone, prefsOf } from "./lib/notificationPrefs";
import { outstandingItems } from "./lib/pending";
import { awayInRange, awayOn, dayStart, realDay, DAY_MS } from "./lib/away";
import { expand, seriesFor } from "./events";
import { sendLiveActivity, type LiveTarget } from "./push";

const HOUR_MS = 60 * 60 * 1000;
const MAX_TOKEN = 400;
/** Tokens one `tonightRun` page looks at. */
const TONIGHT_PAGE = 100;
/** Cleanup batches. */
const CLEAN_BATCH = 200;
/** Push-to-start tokens not re-registered for this long are forgotten. */
const START_TOKEN_TTL_MS = 60 * DAY_MS;

function invalid(message: string) {
  return new ConvexError({ code: "INVALID", message });
}

function cleanToken(token: string): string {
  const t = token.trim();
  if (!/^[0-9a-fA-F]{16,400}$/.test(t) || t.length > MAX_TOKEN) throw invalid("Not a push token");
  return t.toLowerCase();
}

// MARK: - Registration

/**
 * This device's push-to-start token for one activity type. Upserted by token,
 * so the app can send it on every launch; a token that moved to another
 * person moves with them.
 */
export const registerStartToken = mutation({
  args: {
    kind: liveKind,
    token: v.string(),
    environment: apnsEnvironment,
    /** The device's ordinary APNs token, so sign-out takes this with it. */
    deviceToken: v.optional(v.string()),
    appVersion: v.optional(v.string()),
    /**
     * The device's IANA zone (`TimeZone.current.identifier`). Tonight starts
     * at 16:00 there; without it the house's own clock is used, and a house
     * with none gets no Tonight start.
     */
    timeZone: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const token = cleanToken(args.token);
    const timeZone = args.timeZone && isValidTimeZone(args.timeZone) ? args.timeZone : undefined;
    const now = Date.now();
    const existing = await ctx.db
      .query("live_start_tokens")
      .withIndex("by_token", (q) => q.eq("token", token))
      .first();
    const fields = {
      user_id: user._id,
      kind: args.kind,
      environment: args.environment,
      ...(args.deviceToken ? { device_token: args.deviceToken.trim().toLowerCase() } : {}),
      ...(args.appVersion ? { app_version: args.appVersion.slice(0, 32) } : {}),
      ...(timeZone ? { time_zone: timeZone } : {}),
      updated: now,
    };
    if (existing) {
      await ctx.db.patch(existing._id, fields);
      return existing._id;
    }
    // One per device and type: an older token of this device for this type is
    // replaced (iOS rotates them).
    if (args.deviceToken) {
      const device = args.deviceToken.trim().toLowerCase();
      const old = await ctx.db
        .query("live_start_tokens")
        .withIndex("by_device", (q) => q.eq("device_token", device))
        .take(20);
      await Promise.all(old.filter((r) => r.kind === args.kind).map((r) => ctx.db.delete(r._id)));
    }
    return await ctx.db.insert("live_start_tokens", { ...fields, token, created: now });
  },
});

/** Where `ref` must point for `kind`, and when the server ends it. */
async function checkRef(
  ctx: MutationCtx,
  user: Doc<"users">,
  home: Doc<"homes">,
  kind: LiveKind,
  ref: string,
  now: number,
  timeZone: string | undefined,
): Promise<number> {
  switch (kind) {
    case "shoppingTrip": {
      const id = ctx.db.normalizeId("shopping_trips", ref);
      const trip = id ? await ctx.db.get(id) : null;
      if (!trip || trip.home_id !== home._id) throw invalid("No such trip");
      if (trip.user_id !== user._id) throw invalid("That is someone else's trip");
      if (trip.ended_at !== undefined) throw invalid("That trip is over");
      return trip.started_at + TRIP_MAX_MS;
    }
    case "movieNight": {
      const id = ctx.db.normalizeId("polls", ref);
      const poll = id ? await ctx.db.get(id) : null;
      if (!poll || poll.home_id !== home._id || poll.type !== "movie") throw invalid("No such round");
      return now + 8 * HOUR_MS;
    }
    case "tonight": {
      const [homePart, day] = ref.split(":");
      if (homePart !== home._id || !day || !realDay(day)) throw invalid("Tonight is <homeId>:<YYYY-MM-DD>");
      // 23:00 in the device's zone, else the house's; with neither, the
      // activity's lifetime caps it.
      const offset = timeZone ? null : await knownHouseOffset(ctx, home._id);
      return tonightEndFor(day, { timeZone, offset }) ?? now + ACTIVITY_LIFETIME_MS;
    }
  }
}

/**
 * A running activity's update token (`Activity.pushTokenUpdates`). `ref` is
 * the trip id (`shoppingTrip`, the caller's own open trip), the poll id
 * (`movieNight`, a movie round of this house) or `<homeId>:<YYYY-MM-DD>`
 * (`tonight`). Answers with a push of the current state shortly after.
 */
export const registerActivity = mutation({
  args: {
    kind: liveKind,
    homeId: v.id("homes"),
    ref: v.string(),
    token: v.string(),
    environment: apnsEnvironment,
    deviceToken: v.optional(v.string()),
    /** The device's IANA zone: a Tonight activity ends at 23:00 there. */
    timeZone: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    const token = cleanToken(args.token);
    const now = Date.now();
    const timeZone = args.timeZone && isValidTimeZone(args.timeZone) ? args.timeZone : undefined;
    const ends = Math.min(
      await checkRef(ctx, user, home, args.kind, args.ref, now, timeZone),
      now + ACTIVITY_LIFETIME_MS,
    );
    const existing = await ctx.db
      .query("live_activities")
      .withIndex("by_token", (q) => q.eq("token", token))
      .first();
    const fields = {
      user_id: user._id,
      home_id: home._id,
      kind: args.kind,
      ref: args.ref,
      environment: args.environment,
      ...(args.deviceToken ? { device_token: args.deviceToken.trim().toLowerCase() } : {}),
      ...(timeZone ? { time_zone: timeZone } : {}),
      ends_at: ends,
      updated: now,
    };
    let id: Id<"live_activities">;
    if (existing) {
      await ctx.db.patch(existing._id, fields);
      id = existing._id;
    } else {
      id = await ctx.db.insert("live_activities", { ...fields, token, created: now });
    }
    await liveNudge(ctx, args.kind, args.ref, home._id);
    return id;
  },
});

/** The phone ended an activity (or the person dismissed it): stop pushing to it. */
export const endActivity = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db
      .query("live_activities")
      .withIndex("by_token", (q) => q.eq("token", token.trim().toLowerCase()))
      .first();
    if (row && row.user_id === user._id) await ctx.db.delete(row._id);
  },
});

/**
 * Forgets the caller's Live Activity tokens: those registered with this
 * device token, and any listed. For sign-out (`push:unregisterDevice` does
 * the device's part already when the app sent its device token).
 */
export const unregisterLive = mutation({
  args: {
    deviceToken: v.optional(v.string()),
    tokens: v.optional(v.array(v.string())),
  },
  handler: async (ctx, { deviceToken, tokens }) => {
    const user = await requireUser(ctx);
    const rows: (Doc<"live_start_tokens"> | Doc<"live_activities">)[] = [];
    if (deviceToken) {
      const device = deviceToken.trim().toLowerCase();
      rows.push(
        ...(await ctx.db.query("live_start_tokens").withIndex("by_device", (q) => q.eq("device_token", device)).take(50)),
        ...(await ctx.db.query("live_activities").withIndex("by_device", (q) => q.eq("device_token", device)).take(100)),
      );
    }
    for (const raw of (tokens ?? []).slice(0, 20)) {
      const token = raw.trim().toLowerCase();
      const [start, running] = await Promise.all([
        ctx.db.query("live_start_tokens").withIndex("by_token", (q) => q.eq("token", token)).first(),
        ctx.db.query("live_activities").withIndex("by_token", (q) => q.eq("token", token)).first(),
      ]);
      if (start) rows.push(start);
      if (running) rows.push(running);
    }
    const mine = rows.filter((r) => r.user_id === user._id);
    await Promise.all(mine.map((r) => ctx.db.delete(r._id)));
    return { removed: mine.length };
  },
});

// MARK: - Building the states

/** What Tonight shows for `home` on house day `day`. */
async function buildTonight(
  ctx: MutationCtx,
  home: Doc<"homes">,
  day: string,
  tz: number,
  now: number,
): Promise<TonightState> {
  const start = dayStart(day, tz);
  const end = start + DAY_MS;
  const [plan, answers, away, series, members] = await Promise.all([
    ctx.db
      .query("meal_plans")
      .withIndex("by_home_date", (q) => q.eq("home_id", home._id).eq("date", day))
      .first(),
    ctx.db
      .query("dinner_presence")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).eq("day", day))
      .take(100),
    awayInRange(ctx, home, day, day),
    seriesFor(ctx, home._id, Math.max(now, start), end),
    Promise.all((home.members ?? []).map((id) => ctx.db.get(id))),
  ]);

  let dinner: { kind: "cook" | "order" | "out"; title: string | null } | null = null;
  if (plan) {
    let title: string | null = plan.title ?? plan.place ?? plan.cuisine ?? null;
    if (plan.kind === "cook" && plan.recipe_id) {
      const recipe = await ctx.db.get(plan.recipe_id);
      if (recipe && recipe.home_id === home._id && recipe.title) title = recipe.title;
    }
    dinner = { kind: plan.kind, title };
  }

  // The next thing on tonight: a timed occurrence from 15:00 house time that
  // has not ended yet.
  const evening = start + 15 * HOUR_MS;
  let event: { title: string; start: number; end: number } | null = null;
  for (const e of series) {
    if (e.is_all_day) continue;
    const duration = Math.max(0, e.ends_at - e.starts_at);
    for (const at of expand(e, evening, end)) {
      if (at < evening || at >= end || at + duration <= now) continue;
      if (!event || at < event.start) event = { title: e.title ?? "", start: at, end: at + duration };
    }
  }

  const present = members.filter((m): m is Doc<"users"> => m !== null);
  return tonightState({
    dinner,
    event,
    members: present.map((m) => ({ id: m._id, name: m.name })),
    answers: answers.map((a) => ({ user_id: a.user_id, status: a.status, guests: a.guests })),
    away: present.filter((m) => awayOn(away, m._id, day)).map((m) => m._id),
    now,
  });
}

type FlushGroup = { targets: LiveTarget[]; payload: unknown; priority: 5 | 10 };
type FlushPlan = { groups: FlushGroup[] } | null;

/**
 * The house's offset in minutes when the house has said (Nestie's clock, or
 * its newest event), else null. Unlike `houseOffset`, never a silent UTC.
 */
async function knownHouseOffset(ctx: MutationCtx, homeId: Id<"homes">): Promise<number | null> {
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
  return event?.tz_offset ?? null;
}

const asTarget = (r: Doc<"live_activities">): LiveTarget => ({
  table: "live_activities",
  id: r._id,
  token: r.token,
  environment: r.environment,
});

/**
 * One coalesced push for `kind`/`ref`: builds the current state once, ends
 * each registrant whose own `ends_at` has come (or every one, when the thing
 * itself is over or `final` says so) and updates the rest. Ends are sent at
 * priority 10 and updates at 5. Ended rows are deleted, so nothing more is
 * sent to them.
 */
export const takeFlush = internalMutation({
  args: { kind: liveKind, ref: v.string(), final: v.optional(v.boolean()) },
  handler: async (ctx, { kind, ref, final }): Promise<FlushPlan> => {
    const now = Date.now();
    const [rows, channel] = await Promise.all([
      ctx.db
        .query("live_activities")
        .withIndex("by_ref", (q) => q.eq("kind", kind).eq("ref", ref))
        .take(100),
      ctx.db
        .query("live_channels")
        .withIndex("by_ref", (q) => q.eq("kind", kind).eq("ref", ref))
        .first(),
    ]);
    if (rows.length === 0) {
      if (channel) await ctx.db.delete(channel._id);
      return null;
    }
    const homeId = rows[0].home_id;
    const home = await ctx.db.get(homeId);

    // `over`: the thing itself is finished, so every registrant ends.
    let over = final === true || !home;
    let state: ContentState;
    let endExtras: Partial<LivePayloadInput> = { dismissAt: now };

    switch (kind) {
      case "shoppingTrip": {
        const id = ctx.db.normalizeId("shopping_trips", ref);
        const trip = id ? await ctx.db.get(id) : null;
        over = over || !trip || trip.ended_at !== undefined;
        const outstanding = home ? await outstandingItems(ctx, homeId) : [];
        state = shoppingState({ outstanding, bought: trip?.bought_ids?.length ?? 0, now, ended: over });
        endExtras = { dismissAt: now + 10 * 60 * 1000 };
        break;
      }
      case "movieNight": {
        const id = ctx.db.normalizeId("polls", ref);
        const poll = id ? await ctx.db.get(id) : null;
        const [items, votes] = poll
          ? await Promise.all([
              ctx.db.query("poll_items").withIndex("by_poll", (q) => q.eq("poll_id", poll._id)).take(500),
              ctx.db.query("poll_votes").withIndex("by_poll", (q) => q.eq("poll_id", poll._id)).take(5000),
            ])
          : [[], []];
        const movie = movieState({
          title: poll?.title,
          members: (home?.members ?? []) as string[],
          items,
          votes: votes.map((x) => ({ target_external_id: x.target_external_id, user_id: x.user_id, vote: x.vote })),
          now,
        });
        state = movie;
        // Decided (everyone has swiped, polls.ts): the card switches to the
        // result and stays on the Lock Screen for the evening, then goes
        // by itself (4 h is the most iOS keeps an ended activity).
        const decided = poll?.decided_at !== undefined;
        over = over || !poll || poll.status === "closed" || movie.winner !== null || decided;
        if (movie.winner) {
          endExtras = { dismissAt: now + 2 * HOUR_MS, alert: { title: "It's a match", body: movie.winner.title } };
        }
        if (decided && poll?.status !== "closed") {
          endExtras = { ...endExtras, dismissAt: now + 4 * HOUR_MS };
        }
        break;
      }
      case "tonight": {
        const day = ref.split(":")[1] ?? "";
        const zoned = rows.find((r) => r.time_zone);
        const clock = zoned ? tonightClock(now, { timeZone: zoned.time_zone }) : null;
        const tz = clock?.offset ?? (home ? await knownHouseOffset(ctx, homeId) : null) ?? 0;
        state = home
          ? await buildTonight(ctx, home, day, tz, now)
          : tonightState({ dinner: null, event: null, members: [], answers: [], away: [], now });
        break;
      }
    }

    const ending = over ? rows : rows.filter((r) => r.ends_at <= now);
    const going = over ? [] : rows.filter((r) => r.ends_at > now);
    const groups: FlushGroup[] = [];
    if (ending.length > 0) {
      groups.push({
        targets: ending.map(asTarget),
        payload: fitPayload({ event: "end", contentState: state, now, ...endExtras }),
        priority: 10,
      });
    }
    // Updates, grouped by when each registrant's activity goes stale (Tonight
    // at 23:00 in its own zone; the others share one group).
    const byStale = new Map<number, Doc<"live_activities">[]>();
    for (const r of going) {
      const key = kind === "tonight" ? r.ends_at : 0;
      byStale.set(key, [...(byStale.get(key) ?? []), r]);
    }
    for (const [staleAt, list] of byStale) {
      groups.push({
        targets: list.map(asTarget),
        payload: fitPayload({
          event: "update",
          contentState: state,
          now,
          ...(staleAt > 0 ? { staleAt } : {}),
        }),
        priority: 5,
      });
    }

    await Promise.all(ending.map((r) => ctx.db.delete(r._id)));
    if (going.length === 0) {
      if (channel) await ctx.db.delete(channel._id);
    } else if (channel) {
      await ctx.db.patch(channel._id, { scheduled: false, last_push_at: now });
    } else {
      await ctx.db.insert("live_channels", { home_id: homeId, kind, ref, scheduled: false, last_push_at: now });
    }
    return { groups };
  },
});

/** Sends one coalesced push (scheduled by `liveNudge` / `liveEnd`). */
export const flush = internalAction({
  args: { kind: liveKind, ref: v.string(), final: v.optional(v.boolean()) },
  handler: async (ctx, args): Promise<{ sent: number; dropped: number }> => {
    const plan: FlushPlan = await ctx.runMutation(internal.liveActivity.takeFlush, args);
    let sent = 0;
    let dropped = 0;
    for (const group of plan?.groups ?? []) {
      const result = await sendLiveActivity(ctx, group.targets, group.payload, { priority: group.priority });
      sent += result.sent;
      dropped += result.dropped;
    }
    return { sent, dropped };
  },
});

// MARK: - The clock

/**
 * Every 15 minutes (crons.ts): ends the activities whose time is up (Tonight
 * at 23:00, anything past an activity's lifetime), ends trips nobody ended,
 * cleans up old rows, and on the first run of each hour starts `tonightRun`.
 */
export const tick = internalMutation({
  args: {},
  returns: v.object({ ended: v.number(), trips: v.number(), cleaned: v.number() }),
  handler: async (ctx) => {
    const now = Date.now();

    // 1. Activities due to end: one push per ref, which ends the registrants
    //    whose own `ends_at` has come and updates any others.
    const due = await ctx.db
      .query("live_activities")
      .withIndex("by_ends", (q) => q.lte("ends_at", now))
      .take(CLEAN_BATCH);
    const refs = new Map<string, { kind: LiveKind; ref: string }>();
    for (const r of due) refs.set(`${r.kind}|${r.ref}`, { kind: r.kind, ref: r.ref });
    for (const { kind, ref } of refs.values()) {
      await ctx.scheduler.runAfter(0, internal.liveActivity.flush, { kind, ref });
    }

    // 2. Trips left open: over after TRIP_MAX_MS.
    const stale = await ctx.db
      .query("shopping_trips")
      .withIndex("by_open_started", (q) => q.eq("ended_at", undefined).lt("started_at", now - TRIP_MAX_MS))
      .take(50);
    await Promise.all(stale.map((t) => ctx.db.patch(t._id, { ended_at: now })));

    // 3. Cleanup: start records past three days, ended trips past a week,
    //    idle channels, and push-to-start tokens nobody re-registered.
    const [starts, oldTrips, channels, tokens] = await Promise.all([
      ctx.db.query("tonight_starts").withIndex("by_sent", (q) => q.lt("sent_at", now - 3 * DAY_MS)).take(CLEAN_BATCH),
      ctx.db
        .query("shopping_trips")
        .withIndex("by_open_started", (q) => q.gt("ended_at", 0).lt("ended_at", now - 7 * DAY_MS))
        .take(CLEAN_BATCH),
      ctx.db
        .query("live_channels")
        .withIndex("by_last_push", (q) => q.lt("last_push_at", now - DAY_MS))
        .take(CLEAN_BATCH),
      ctx.db
        .query("live_start_tokens")
        .withIndex("by_updated", (q) => q.lt("updated", now - START_TOKEN_TTL_MS))
        .take(CLEAN_BATCH),
    ]);
    // A channel waiting on its first push has last_push_at 0: leave it alone.
    const idle = channels.filter((c) => !c.scheduled);
    await Promise.all([...starts, ...oldTrips, ...idle, ...tokens].map((r) => ctx.db.delete(r._id)));

    if (new Date(now).getUTCMinutes() < 15) {
      await ctx.scheduler.runAfter(0, internal.liveActivity.tonightRun, { startedAt: now });
    }
    return {
      ended: refs.size,
      trips: stale.length,
      cleaned: starts.length + oldTrips.length + idle.length + tokens.length,
    };
  },
});

/**
 * Tonight's push-to-start: every device with a Tonight start token, for each
 * house its person is in, once per device and house day, when it is 16:00 to
 * 17:59 where the device is (its `time_zone`, exact across daylight saving;
 * else the house's own offset; a token with neither is skipped, never judged
 * in UTC) and the house has a dinner plan or something on tonight. A person
 * who turned `tonight.live` off gets none. Pages through the tokens, chaining
 * by cursor; one run judges by the time it started.
 */
export const tonightRun = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())), startedAt: v.number() },
  returns: v.object({ started: v.number(), more: v.boolean() }),
  handler: async (ctx, { cursor, startedAt }) => {
    const now = startedAt;
    const page = await ctx.db
      .query("live_start_tokens")
      .withIndex("by_kind_user", (q) => q.eq("kind", "tonight"))
      .paginate({ cursor: cursor ?? null, numItems: TONIGHT_PAGE });

    const users = new Map<Id<"users">, Doc<"users"> | null>();
    const homes = new Map<Id<"homes">, Doc<"homes"> | null>();
    const offsets = new Map<Id<"homes">, number | null>();
    const states = new Map<string, TonightState | null>();
    type Send = { home: Doc<"homes">; day: string; state: TonightState; staleAt: number; targets: LiveTarget[] };
    const sends = new Map<string, Send>();

    const userIds = [...new Set(page.page.map((r) => r.user_id))];
    const prefs = await prefsOf(ctx, userIds);

    for (const row of page.page) {
      if (!users.has(row.user_id)) users.set(row.user_id, await ctx.db.get(row.user_id));
      const user = users.get(row.user_id);
      if (!user) continue;
      if (deliveryFor(prefs.get(user._id), "tonight.live", now) === "off") continue;
      for (const homeId of user.home_id ?? []) {
        if (!homes.has(homeId)) homes.set(homeId, await ctx.db.get(homeId));
        const home = homes.get(homeId);
        if (!home || home.demo_seed || !(home.members ?? []).includes(user._id)) continue;
        let clock = row.time_zone ? tonightClock(now, { timeZone: row.time_zone }) : null;
        if (!clock) {
          if (!offsets.has(homeId)) offsets.set(homeId, await knownHouseOffset(ctx, homeId));
          clock = tonightClock(now, { offset: offsets.get(homeId) });
        }
        if (!inTonightWindow(clock)) continue;
        const stateKey = `${homeId}|${clock.day}|${clock.offset}`;
        if (!states.has(stateKey)) {
          const state = await buildTonight(ctx, home, clock.day, clock.offset, now);
          states.set(stateKey, tonightWorthStarting(state) ? state : null);
        }
        const state = states.get(stateKey);
        if (!state) continue;
        const sent = await ctx.db
          .query("tonight_starts")
          .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("day", clock.day).eq("user_id", user._id))
          .take(10);
        if (sent.some((x) => x.token === row.token)) continue;
        await ctx.db.insert("tonight_starts", {
          home_id: homeId,
          user_id: user._id,
          day: clock.day,
          token: row.token,
          sent_at: now,
        });
        const sendKey = `${stateKey}|${clock.endsAt}`;
        const entry = sends.get(sendKey) ?? { home, day: clock.day, state, staleAt: clock.endsAt, targets: [] };
        entry.targets.push({ table: "live_start_tokens", id: row._id, token: row.token, environment: row.environment });
        sends.set(sendKey, entry);
      }
    }

    let started = 0;
    for (const send of sends.values()) {
      const payload = fitPayload({
        event: "start",
        contentState: send.state,
        now,
        staleAt: send.staleAt,
        alert: tonightAlert(send.state),
        attributesType: ATTRIBUTES_TYPE.tonight,
        attributes: {
          homeId: send.home._id,
          homeName: short(send.home.name, 40),
          day: send.day,
        },
        relevance: 50,
      });
      await ctx.scheduler.runAfter(0, internal.push.liveSend, {
        targets: send.targets,
        payload,
        priority: 10,
      });
      started += send.targets.length;
    }

    const more = !page.isDone;
    if (more) {
      await ctx.scheduler.runAfter(0, internal.liveActivity.tonightRun, {
        cursor: page.continueCursor,
        startedAt,
      });
    }
    if (started > 0) console.log(`liveActivity:tonightRun started ${started}`);
    return { started, more };
  },
});

