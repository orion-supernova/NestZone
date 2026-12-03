// "When suits everyone?": a date poll that ends as a house event.
//
// Somebody offers two to eight times, everybody answers each one yes, maybe or
// no, and closing it on one option writes the event through the same path as
// `events:create` (`insertEvent`), with the people who said yes as its
// attendees. The poll keeps the record of how the date was picked and a link
// to what it became.
//
// Plus (`calendarPlus`): starting a poll. Answering and closing never are, so
// a house whose Plus lapses mid-poll can still finish it: answering is the
// household's own say, and closing only writes a basic event, which is free.
// Removing is never Plus either. Reads never refuse.
//
// Who may do what. A house has no owner, so any member may close a poll (the
// person who started it may be away when the house has decided). Removing is
// the starter's, or anyone's once the starter has left the house, so a poll
// is never stranded with nobody allowed to tidy it away.
//
// Kept for 30 days after closing, or 30 days after its last option has passed
// if it never closed (`sweep`, daily). The event it made is the house's and
// stays.

import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { insertEvent, shortDay } from "./events";

const DAY_MS = 24 * 60 * 60 * 1000;
const MIN_OPTIONS = 2;
const MAX_OPTIONS = 8;
const MAX_TITLE = 120;
const MAX_NOTE = 500;
const MAX_LOCATION = 200;
/** Open polls one house may have at once. A house, not a doodle service. */
const MAX_OPEN_PER_HOME = 20;
/** Recently closed polls `byHome` returns, newest first. */
const CLOSED_SHOWN = 10;
/** How long a closed poll is still listed by `byHome`. */
const CLOSED_LISTED_MS = 7 * DAY_MS;
/** How long a poll is kept once it is over. */
const KEEP_MS = 30 * DAY_MS;
/** The furthest ahead an option may be. */
const MAX_AHEAD_MS = 366 * DAY_MS;
/** The longest one option may run (a weekend away). */
const MAX_OPTION_MS = 14 * DAY_MS;
const SWEEP_BATCH = 200;

const answer = v.union(v.literal("yes"), v.literal("maybe"), v.literal("no"));
type Answer = "yes" | "maybe" | "no";

const eventKind = v.union(
  v.literal("general"),
  v.literal("houseParty"),
  v.literal("dinnerParty"),
  v.literal("movieNight"),
  v.literal("gameNight"),
  v.literal("visit"),
  v.literal("chore"),
  v.literal("dining"),
  v.literal("concert"),
  v.literal("cinema"),
  v.literal("theatre"),
  v.literal("sports"),
  v.literal("picnic"),
  v.literal("trip"),
  v.literal("birthday"),
  v.literal("anniversary"),
  v.literal("holiday"),
  v.literal("appointment"),
  v.literal("deadline"),
  v.literal("meeting"),
);

function invalid(message: string): ConvexError<{ code: string; message: string }> {
  return new ConvexError({ code: "INVALID", message });
}

function clean(text: string | undefined, max: number): string | undefined {
  const t = text?.trim().slice(0, max);
  return t ? t : undefined;
}

async function requirePoll(
  ctx: Parameters<typeof requireDocHome>[0],
  id: Id<"time_polls">,
): Promise<{ poll: Doc<"time_polls">; home: Doc<"homes"> }> {
  const poll = await ctx.db.get(id);
  if (!poll) throw new ConvexError({ code: "NOT_FOUND", message: "Poll not found" });
  const home = await requireDocHome(ctx, poll, "Poll");
  return { poll, home };
}

/**
 * The poll as the app draws it: the row, plus per option the tally of the
 * people still in the house (a person who left keeps their answers on the
 * row, the record, but no longer counts), who has answered anything, and the
 * option most people can make (most yes, then fewest no, then most maybe,
 * then soonest), which is what the close sheet offers first.
 */
function present(poll: Doc<"time_polls">, home: Doc<"homes">) {
  const members = new Set(home.members ?? []);
  const votes = poll.votes.filter((vote) => members.has(vote.user_id));
  const options = poll.options.map((o) => {
    const count = (a: Answer) =>
      votes.filter((vote) => vote.option_id === o.id && vote.answer === a).length;
    return { ...o, yes: count("yes"), maybe: count("maybe"), no: count("no") };
  });
  const best = [...options].sort(
    (a, b) => b.yes - a.yes || a.no - b.no || b.maybe - a.maybe || a.start - b.start,
  )[0];
  return {
    _id: poll._id,
    home_id: poll.home_id,
    title: poll.title,
    note: poll.note ?? null,
    location: poll.location ?? null,
    kind: poll.kind ?? "general",
    is_all_day: poll.is_all_day ?? false,
    tz_offset: poll.tz_offset ?? 0,
    created_by: poll.created_by,
    created: poll.created,
    updated: poll.updated,
    options,
    votes,
    answered_by: [...new Set(votes.map((vote) => vote.user_id))],
    best_option_id: best && best.yes > 0 ? best.id : null,
    closed_at: poll.closed_at ?? null,
    closed_by: poll.closed_by ?? null,
    chosen_option_id: poll.chosen_option_id ?? null,
    event_id: poll.event_id ?? null,
  };
}

// MARK: - Reading

/**
 * A house's date polls: every open one (soonest started first), and the ones
 * closed in the last week, newest first, up to ten. Live. Never refuses for a
 * free house.
 */
export const byHome = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    const home = await requireHomeMember(ctx, homeId);
    const now = Date.now();
    const [open, closed] = await Promise.all([
      ctx.db
        .query("time_polls")
        .withIndex("by_home", (q) => q.eq("home_id", homeId).eq("closed_at", undefined))
        .take(MAX_OPEN_PER_HOME * 2),
      ctx.db
        .query("time_polls")
        .withIndex("by_home", (q) =>
          q.eq("home_id", homeId).gte("closed_at", now - CLOSED_LISTED_MS),
        )
        .order("desc")
        .take(CLOSED_SHOWN),
    ]);
    return {
      open: open.sort((a, b) => a.created - b.created).map((p) => present(p, home)),
      closed: closed.map((p) => present(p, home)),
    };
  },
});

/**
 * One poll, with the event it became (title and when, or null once that
 * event is deleted). Live. Null when the poll is gone.
 */
export const detail = query({
  args: { id: v.id("time_polls") },
  handler: async (ctx, { id }) => {
    const poll = await ctx.db.get(id);
    if (!poll) return null;
    const home = await requireDocHome(ctx, poll, "Poll");
    const event = poll.event_id ? await ctx.db.get(poll.event_id) : null;
    return {
      ...present(poll, home),
      event:
        event && event.home_id === poll.home_id
          ? { _id: event._id, title: event.title ?? "", starts_at: event.starts_at, ends_at: event.ends_at }
          : null,
    };
  },
});

// MARK: - Writing

/**
 * Starts a poll. Calendar Plus. Two to eight options (identical ones are
 * merged; still fewer than two is refused), each ending after it starts,
 * ending in the future, no more than a year ahead and no longer than two
 * weeks. Times are epoch-ms; `isAllDay` options run local midnight to local
 * midnight, as an all-day event does. Tells the house. Returns the id.
 */
export const create = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    note: v.optional(v.string()),
    location: v.optional(v.string()),
    kind: v.optional(eventKind),
    options: v.array(v.object({ start: v.number(), end: v.number() })),
    isAllDay: v.optional(v.boolean()),
    tzOffset: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "calendarPlus");

    const title = clean(args.title, MAX_TITLE);
    if (!title) throw invalid("A poll needs a name");

    const now = Date.now();
    const seen = new Set<string>();
    const times: { start: number; end: number }[] = [];
    for (const o of args.options) {
      if (!Number.isFinite(o.start) || !Number.isFinite(o.end) || o.end <= o.start) {
        throw invalid("An option must end after it starts");
      }
      if (o.end <= now) throw invalid("An option is already over");
      if (o.start > now + MAX_AHEAD_MS) throw invalid("An option is too far ahead");
      if (o.end - o.start > MAX_OPTION_MS) throw invalid("An option is too long");
      const key = `${o.start}-${o.end}`;
      if (seen.has(key)) continue;
      seen.add(key);
      times.push({ start: Math.round(o.start), end: Math.round(o.end) });
    }
    if (times.length < MIN_OPTIONS || times.length > MAX_OPTIONS) {
      throw invalid(`A poll needs ${MIN_OPTIONS} to ${MAX_OPTIONS} different times`);
    }
    times.sort((a, b) => a.start - b.start);

    const open = await ctx.db
      .query("time_polls")
      .withIndex("by_home", (q) => q.eq("home_id", home._id).eq("closed_at", undefined))
      .take(MAX_OPEN_PER_HOME);
    if (open.length >= MAX_OPEN_PER_HOME) throw invalid("Too many open polls");

    const tzOffset = Math.max(-14 * 60, Math.min(14 * 60, Math.round(args.tzOffset ?? 0)));
    const id = await ctx.db.insert("time_polls", {
      home_id: home._id,
      title,
      note: clean(args.note, MAX_NOTE),
      location: clean(args.location, MAX_LOCATION),
      kind: args.kind,
      created_by: user._id,
      // Ids are positions, fixed at creation: options never change after.
      options: times.map((t, i) => ({ id: `o${i + 1}`, ...t })),
      votes: [],
      is_all_day: args.isAllDay === true ? true : undefined,
      tz_offset: tzOffset,
      ends_at: Math.max(...times.map((t) => t.end)),
      created: now,
      updated: now,
    });

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: home._id,
      actor: user._id,
      title: user.name ? `${user.name} asks: when suits everyone?` : "When suits everyone?",
      body: title,
      category: "calendar",
      topic: "calendar.events",
      collapseId: `timepoll-${id}`,
      link: `timePoll:${id}`,
    });
    return id;
  },
});

/**
 * The caller's answer for one option: yes, maybe or no, or `null` to take it
 * back. Any member, never Plus, only while the poll is open. Idempotent.
 * Silent: answers are many and small, and the poll's own screen is live.
 */
export const vote = mutation({
  args: {
    id: v.id("time_polls"),
    optionId: v.string(),
    answer: v.union(answer, v.null()),
  },
  handler: async (ctx, { id, optionId, answer: given }) => {
    const user = await requireUser(ctx);
    const { poll } = await requirePoll(ctx, id);
    if (poll.closed_at !== undefined) {
      throw new ConvexError({ code: "CLOSED", message: "This poll is closed" });
    }
    if (!poll.options.some((o) => o.id === optionId)) throw invalid("No such option");

    const votes = poll.votes.filter((x) => !(x.user_id === user._id && x.option_id === optionId));
    if (given !== null) votes.push({ user_id: user._id, option_id: optionId, answer: given });
    await ctx.db.patch(id, { votes, updated: Date.now() });
    return { ok: true };
  },
});

/**
 * Settles the poll on one option and makes it a house event, in one write:
 * the poll's title, note, location and kind, the option's times, the house
 * members who said yes as attendees (none said yes: the event names nobody,
 * which is the whole house). Refused (`INVALID`) on an option that has
 * already ended. Any member, never Plus (see the top of the file). Closing a closed poll returns what it already became, so a double
 * tap makes one event. Tells the house "It's set", with a link to the event.
 */
export const close = mutation({
  args: { id: v.id("time_polls"), optionId: v.string() },
  handler: async (ctx, { id, optionId }) => {
    const user = await requireUser(ctx);
    const { poll, home } = await requirePoll(ctx, id);
    if (poll.closed_at !== undefined) {
      return { eventId: poll.event_id ?? null, alreadyClosed: true };
    }
    const option = poll.options.find((o) => o.id === optionId);
    if (!option) throw invalid("No such option");
    // A time already gone is not a plan: the event would be born over.
    if (option.end <= Date.now()) throw invalid("That time has already passed");

    const members = new Set(home.members ?? []);
    const yes = [
      ...new Set(
        poll.votes
          .filter((x) => x.option_id === optionId && x.answer === "yes" && members.has(x.user_id))
          .map((x) => x.user_id),
      ),
    ];

    const eventId = await insertEvent(
      ctx,
      user,
      home,
      {
        title: poll.title,
        notes: poll.note,
        location: poll.location,
        kind: poll.kind,
        startsAt: option.start,
        endsAt: option.end,
        isAllDay: poll.is_all_day ?? false,
        tzOffset: poll.tz_offset ?? 0,
        attendees: yes,
      },
      { notify: false },
    );

    const now = Date.now();
    await ctx.db.patch(id, {
      closed_at: now,
      closed_by: user._id,
      chosen_option_id: optionId,
      event_id: eventId,
      updated: now,
    });

    await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
      homeId: home._id,
      actor: user._id,
      title: "It's set",
      body: `${poll.title}, ${shortDay(option.start, poll.tz_offset ?? 0)}`,
      category: "calendar",
      topic: "calendar.events",
      collapseId: `timepoll-${id}`,
      link: `event:${eventId}:${option.start}`,
    });
    return { eventId, alreadyClosed: false };
  },
});

/**
 * Deletes a poll, open or closed. The person who started it, or any member
 * once they have left the house. Never Plus. The event a closed poll made
 * stays. Idempotent.
 */
export const remove = mutation({
  args: { id: v.id("time_polls") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const poll = await ctx.db.get(id);
    if (!poll) return { ok: true };
    const home = await requireDocHome(ctx, poll, "Poll");
    const starterHere = (home.members ?? []).includes(poll.created_by);
    if (starterHere && poll.created_by !== user._id) {
      throw new ConvexError({ code: "FORBIDDEN", message: "Only who started it can delete it" });
    }
    await ctx.db.delete(id);
    return { ok: true };
  },
});

// MARK: - The sweep

/**
 * Daily (crons.ts): deletes polls closed more than 30 days ago, and polls
 * whose every option ended more than 30 days ago (an open poll nobody closed
 * is over by then too). Two hundred a half per run, chaining while there is
 * more. Idempotent.
 */
export const sweep = internalMutation({
  args: {},
  returns: v.object({ deleted: v.number() }),
  handler: async (ctx) => {
    const cutoff = Date.now() - KEEP_MS;
    const [closed, past] = await Promise.all([
      ctx.db
        .query("time_polls")
        .withIndex("by_closed", (q) => q.gte("closed_at", 0).lt("closed_at", cutoff))
        .take(SWEEP_BATCH),
      ctx.db
        .query("time_polls")
        .withIndex("by_ends", (q) => q.lt("ends_at", cutoff))
        .take(SWEEP_BATCH),
    ]);
    const ids = new Set([...closed, ...past].map((p) => p._id));
    await Promise.all([...ids].map((pollId) => ctx.db.delete(pollId)));
    if (closed.length === SWEEP_BATCH || past.length === SWEEP_BATCH) {
      await ctx.scheduler.runAfter(0, internal.timePolls.sweep, {});
    }
    if (ids.size > 0) console.log(`timePolls:sweep deleted ${ids.size}`);
    return { deleted: ids.size };
  },
});
