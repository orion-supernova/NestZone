// Live Activities the server pushes (convex/liveActivity.ts, push.ts
// `sendLiveActivity`): the content-state shapes, the pure builders that fill
// them, and the APNs payload around them.
//
// THE CONTRACT WITH THE APP. The Swift `ActivityAttributes` mirror these
// exactly: same keys, same types. Rules for every shape:
//   - Keys are camelCase; every key is always present (null, never absent), so
//     a Swift `Codable` struct with optionals decodes it without custom code.
//   - Times are Unix SECONDS as a number (Swift `TimeInterval` / `Double`),
//     never `Date`: ActivityKit decodes `Date` as seconds since 2001, and a
//     mismatch would put every time 31 years off.
//   - Small: the whole APNs payload stays under 4 KB (`fitPayload` trims the
//     lists until it does). No email, phone, surname or id of a person: first
//     names only.
//   - Add, never rename or remove a key (an installed build decodes the old
//     shape; an unknown key is ignored by `Codable`).
//
// ---------------------------------------------------------------------------
// 1. Shopping trip. Started on the phone by the shopper (`Activity.request`),
//    its update token registered with `liveActivity:registerActivity`
//    (kind "shoppingTrip", ref = the trip id from `shopping:startTrip`).
//
//    struct ShoppingTripAttributes: ActivityAttributes {
//      var homeId: String; var homeName: String          // set by the phone
//      struct ContentState: Codable, Hashable {
//        var left: Int        // items still on the list
//        var bought: Int      // ticked since the trip started
//        var next: [String]   // up to 3 outstanding names, ≤ 40 chars each
//        var updatedAt: Double
//        var ended: Bool      // true only on the final (end) push
//      }
//    }
//
// 2. Movie night. Started on each participant's phone when they open the
//    round (kind "movieNight", ref = the poll id).
//
//    struct MovieNightAttributes: ActivityAttributes {
//      var pollId: String; var title: String              // set by the phone
//      struct ContentState: Codable, Hashable {
//        var title: String          // the round's title, ≤ 60
//        var members: Int           // people in the house
//        var voted: Int             // people who have swiped at least once
//        var finished: Int          // people through the whole deck
//        var leader: Leader?        // most yeses so far (≥ 1), or null
//        var winner: Winner?        // set on the match; the push is `end`
//        var updatedAt: Double
//        struct Leader: Codable, Hashable { var title: String; var yes: Int }
//        struct Winner: Codable, Hashable { var title: String; var poster: String? }
//      }
//    }
//
// 3. Tonight. Push-to-start at 16:00 house time (attributes below come from
//    the server), updated on "Home for dinner?" answers and dinner plan
//    changes, ended at 23:00 (kind "tonight", ref = "<homeId>:<YYYY-MM-DD>").
//
//    struct TonightAttributes: ActivityAttributes {
//      var homeId: String
//      var homeName: String       // ≤ 40
//      var day: String            // YYYY-MM-DD, the house's day
//      struct ContentState: Codable, Hashable {
//        var dinner: Dinner?      // tonight's meal plan, or null
//        var event: Event?        // the next thing on tonight, or null
//        var home: Int; var late: Int; var out: Int
//        var guests: Int          // extra people the answers bring
//        var eating: Int          // home + late + guests
//        var waiting: Int         // members who have not answered
//        var names: [String]      // first names of who is in, ≤ 4
//        var updatedAt: Double
//        struct Dinner: Codable, Hashable {
//          var kind: String       // "cook" | "order" | "out"
//          var title: String?     // recipe, dish, place or cuisine, ≤ 60
//        }
//        struct Event: Codable, Hashable {
//          var title: String; var start: Double; var end: Double
//        }
//      }
//    }

import { offsetMinutes, wallAt, wallToInstant } from "./recurrence";

export type LiveKind = "shoppingTrip" | "movieNight" | "tonight";
export const LIVE_KINDS: readonly LiveKind[] = ["shoppingTrip", "movieNight", "tonight"];

/** The attributes type names APNs needs for a push-to-start (`attributes-type`). */
export const ATTRIBUTES_TYPE: Record<LiveKind, string> = {
  shoppingTrip: "ShoppingTripAttributes",
  movieNight: "MovieNightAttributes",
  tonight: "TonightAttributes",
};

export type ShoppingTripState = {
  left: number;
  bought: number;
  next: string[];
  updatedAt: number;
  ended: boolean;
};

export type MovieNightState = {
  title: string;
  members: number;
  voted: number;
  finished: number;
  leader: { title: string; yes: number } | null;
  winner: { title: string; poster: string | null } | null;
  updatedAt: number;
};

export type TonightState = {
  dinner: { kind: "cook" | "order" | "out"; title: string | null } | null;
  event: { title: string; start: number; end: number } | null;
  home: number;
  late: number;
  out: number;
  guests: number;
  eating: number;
  waiting: number;
  names: string[];
  updatedAt: number;
};

export type TonightAttributes = { homeId: string; homeName: string; day: string };

export type ContentState = ShoppingTripState | MovieNightState | TonightState;

/** Least gap between two pushes to one activity, and the debounce before the first. */
export const MIN_GAP_MS = 5_000;
export const DEBOUNCE_MS = 1_500;
/** An activity iOS keeps at most 8 h live and 4 h more on the Lock Screen. */
export const ACTIVITY_LIFETIME_MS = 12 * 60 * 60 * 1000;
/** A shopping trip nobody ended is over after this. */
export const TRIP_MAX_MS = 8 * 60 * 60 * 1000;
/** House-time hours: Tonight starts at 16:00 (or the hour after, catching up) and ends at 23:00. */
export const TONIGHT_START_HOUR = 16;
export const TONIGHT_END_HOUR = 23;

export const MAX_PAYLOAD_BYTES = 4096;

export function seconds(ms: number): number {
  return Math.floor(ms / 1000);
}

/** Trimmed and cut to `limit` characters (by code point), or "". */
export function short(text: string | undefined | null, limit: number): string {
  const t = (text ?? "").trim().replace(/\s+/g, " ");
  const chars = Array.from(t);
  return chars.length <= limit ? t : `${chars.slice(0, limit - 1).join("")}…`;
}

/** The first word of a display name: what a Live Activity may show of a person. */
export function firstName(name: string | undefined | null): string {
  const first = (name ?? "").trim().split(/\s+/)[0] ?? "";
  return short(first, 24);
}

// MARK: - Builders

export function shoppingState(input: {
  outstanding: { name?: string; created?: number }[];
  bought: number;
  now: number;
  ended?: boolean;
}): ShoppingTripState {
  const names = input.outstanding
    .slice()
    .sort((a, b) => (a.created ?? 0) - (b.created ?? 0))
    .map((i) => short(i.name, 40))
    .filter((n) => n.length > 0);
  return {
    left: input.outstanding.length,
    bought: input.bought,
    next: names.slice(0, 3),
    updatedAt: seconds(input.now),
    ended: input.ended ?? false,
  };
}

export type RoundItem = { external_id: string; label?: string; thumbnail_url?: string; order?: number };
export type RoundVote = { target_external_id: string; user_id: string; vote: boolean };

/**
 * A movie round as the activity shows it. A match is what the app calls one
 * (`PollDetail.matches`): a title every member said yes to; the earliest such
 * title (by `order`) is the winner.
 */
export function movieState(input: {
  title: string | undefined;
  members: string[];
  items: RoundItem[];
  votes: RoundVote[];
  now: number;
}): MovieNightState {
  const members = new Set(input.members);
  const targets = new Set(input.items.map((i) => i.external_id));
  const yes = new Map<string, Set<string>>();
  const answered = new Map<string, Set<string>>();
  for (const v of input.votes) {
    if (!targets.has(v.target_external_id)) continue;
    // Yes is counted the way the app's `PollDetail.matches` counts it: distinct
    // people who said yes, whoever they are, against the house's size, so the
    // Lock Screen and the round agree on what is a match.
    if (v.vote) {
      const s = yes.get(v.target_external_id) ?? new Set<string>();
      s.add(v.user_id);
      yes.set(v.target_external_id, s);
    }
    // Progress is about the people in the house now.
    if (!members.has(v.user_id)) continue;
    const a = answered.get(v.user_id) ?? new Set<string>();
    a.add(v.target_external_id);
    answered.set(v.user_id, a);
  }
  const ordered = input.items.slice().sort((a, b) => (a.order ?? 0) - (b.order ?? 0));
  const memberCount = members.size;
  const match =
    memberCount > 0 ? ordered.find((i) => (yes.get(i.external_id)?.size ?? 0) >= memberCount) : undefined;
  let leader: { title: string; yes: number } | null = null;
  for (const item of ordered) {
    const n = yes.get(item.external_id)?.size ?? 0;
    if (n > 0 && (leader === null || n > leader.yes)) leader = { title: short(item.label, 60), yes: n };
  }
  const finished = targets.size === 0
    ? 0
    : [...answered.values()].filter((s) => s.size >= targets.size).length;
  return {
    title: short(input.title, 60),
    members: memberCount,
    voted: answered.size,
    finished,
    leader,
    winner: match
      ? { title: short(match.label, 60), poster: posterUrl(match.thumbnail_url) }
      : null,
    updatedAt: seconds(input.now),
  };
}

/** Only an https URL of a sane length goes to the Lock Screen. */
function posterUrl(url: string | undefined): string | null {
  if (!url || url.length > 300 || !/^https:\/\//i.test(url)) return null;
  return url;
}

export type PresenceAnswer = { user_id: string; status: "home" | "out" | "late"; guests?: number };

export function tonightState(input: {
  dinner: { kind: "cook" | "order" | "out"; title?: string | null } | null;
  event: { title: string; start: number; end: number } | null;
  members: { id: string; name?: string | null }[];
  answers: PresenceAnswer[];
  /** Members away tonight with no answer: they count as out, not waiting. */
  away: string[];
  now: number;
}): TonightState {
  const memberIds = new Set(input.members.map((m) => m.id));
  const byUser = new Map<string, PresenceAnswer>();
  for (const a of input.answers) if (memberIds.has(a.user_id)) byUser.set(a.user_id, a);
  let home = 0;
  let late = 0;
  let out = 0;
  let guests = 0;
  let waiting = 0;
  const names: string[] = [];
  const away = new Set(input.away);
  for (const m of input.members) {
    const a = byUser.get(m.id);
    if (!a) {
      if (away.has(m.id)) out += 1;
      else waiting += 1;
      continue;
    }
    if (a.status === "out") {
      out += 1;
      continue;
    }
    if (a.status === "home") home += 1;
    else late += 1;
    guests += Math.max(0, Math.round(a.guests ?? 0));
    const n = firstName(m.name);
    if (n && names.length < 4) names.push(n);
  }
  return {
    dinner: input.dinner
      ? { kind: input.dinner.kind, title: input.dinner.title ? short(input.dinner.title, 60) : null }
      : null,
    event: input.event
      ? { title: short(input.event.title, 60), start: seconds(input.event.start), end: seconds(input.event.end) }
      : null,
    home,
    late,
    out,
    guests,
    eating: home + late + guests,
    waiting,
    names,
    updatedAt: seconds(input.now),
  };
}

/** Whether a Tonight is worth starting: a dinner plan or something on tonight. */
export function tonightWorthStarting(state: TonightState): boolean {
  return state.dinner !== null || state.event !== null;
}

/** The one-line alert of a Tonight push-to-start. English, like every push. */
export function tonightAlert(state: TonightState): { title: string; body: string } {
  const parts: string[] = [];
  if (state.dinner) {
    const what = state.dinner.title;
    parts.push(
      state.dinner.kind === "cook"
        ? what ? `${what} at home` : "Cooking at home"
        : state.dinner.kind === "order"
          ? what ? `Ordering ${what}` : "Ordering in"
          : what ? `Out at ${what}` : "Eating out",
    );
  }
  if (state.event) parts.push(state.event.title);
  return { title: "Tonight", body: parts.join(" · ") || "Tonight at home" };
}

// MARK: - The APNs payload

export type LiveEvent = "start" | "update" | "end";

export type LivePayloadInput = {
  event: LiveEvent;
  contentState: ContentState;
  now: number;
  /** When the system should draw the activity as out of date. */
  staleAt?: number;
  /** For `end`: when it leaves the Lock Screen (now for at once). */
  dismissAt?: number;
  /** Required for `start`; optional on an update (lights the screen). */
  alert?: { title: string; body: string };
  /** For `start`: the attributes type name and the attributes. */
  attributesType?: string;
  attributes?: Record<string, unknown>;
  /** 0–100; which of several activities the Dynamic Island shows. */
  relevance?: number;
};

export function livePayload(input: LivePayloadInput): { aps: Record<string, unknown> } {
  const aps: Record<string, unknown> = {
    timestamp: seconds(input.now),
    event: input.event,
    "content-state": input.contentState,
  };
  if (input.staleAt !== undefined) aps["stale-date"] = seconds(input.staleAt);
  if (input.event === "end" && input.dismissAt !== undefined) aps["dismissal-date"] = seconds(input.dismissAt);
  if (input.relevance !== undefined) aps["relevance-score"] = input.relevance;
  if (input.alert) aps.alert = { title: input.alert.title, body: input.alert.body };
  if (input.event === "start") {
    aps["attributes-type"] = input.attributesType;
    aps.attributes = input.attributes ?? {};
    // APNs requires an alert on a push-to-start.
    if (!aps.alert) aps.alert = { title: "NestZone", body: "" };
    // Ask iOS for the new activity's update token straight away
    // (`Activity.pushTokenUpdates`), so the app can register it.
    aps["input-push-token"] = 1;
  }
  return { aps };
}

// MARK: - Tonight's clock

/**
 * Where a device or house stands for Tonight: its local hour, its day and
 * when its Tonight ends (23:00 there). From an IANA zone when the device sent
 * one (exact across daylight saving), else from the house's fixed offset in
 * minutes; null when neither is known, so nothing is judged in UTC by
 * accident.
 */
export type TonightClock = { hour: number; day: string; endsAt: number; offset: number };

const pad = (n: number) => String(n).padStart(2, "0");

export function tonightClock(
  now: number,
  zone: { timeZone?: string | null; offset?: number | null },
): TonightClock | null {
  if (zone.timeZone) {
    try {
      const w = wallAt(now, zone.timeZone);
      return {
        hour: w.h,
        day: `${w.y}-${pad(w.m)}-${pad(w.d)}`,
        endsAt: wallToInstant({ y: w.y, m: w.m, d: w.d, h: TONIGHT_END_HOUR, mi: 0, s: 0 }, zone.timeZone),
        offset: offsetMinutes(now, zone.timeZone),
      };
    } catch {
      // An unknown zone falls through to the offset.
    }
  }
  if (zone.offset === undefined || zone.offset === null) return null;
  const local = new Date(now + zone.offset * 60_000);
  const day = `${local.getUTCFullYear()}-${pad(local.getUTCMonth() + 1)}-${pad(local.getUTCDate())}`;
  const midnight = Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), local.getUTCDate()) - zone.offset * 60_000;
  return { hour: local.getUTCHours(), day, endsAt: midnight + TONIGHT_END_HOUR * 3_600_000, offset: zone.offset };
}

/** When Tonight for `day` ends in a zone (23:00 there), or null when unknown. */
export function tonightEndFor(
  day: string,
  zone: { timeZone?: string | null; offset?: number | null },
): number | null {
  const [y, m, d] = day.split("-").map(Number);
  if (!y || !m || !d) return null;
  if (zone.timeZone) {
    try {
      return wallToInstant({ y, m, d, h: TONIGHT_END_HOUR, mi: 0, s: 0 }, zone.timeZone);
    } catch {
      // fall through
    }
  }
  if (zone.offset === undefined || zone.offset === null) return null;
  return Date.UTC(y, m - 1, d, TONIGHT_END_HOUR) - zone.offset * 60_000;
}

/** Whether `clock` is inside Tonight's start window (16:00 to 17:59). */
export function inTonightWindow(clock: TonightClock | null): clock is TonightClock {
  return clock !== null && clock.hour >= TONIGHT_START_HOUR && clock.hour < TONIGHT_START_HOUR + 2;
}

export function byteLength(value: unknown): number {
  return new TextEncoder().encode(JSON.stringify(value)).length;
}

/**
 * The payload, trimmed until it fits APNs' 4 KB: the lists first (names,
 * next), then every string to 20 characters. Never fails: a shape this small
 * fits long before it runs out of things to trim.
 */
export function fitPayload(input: LivePayloadInput): { aps: Record<string, unknown> } {
  let payload = livePayload(input);
  if (byteLength(payload) <= MAX_PAYLOAD_BYTES) return payload;
  const state = JSON.parse(JSON.stringify(input.contentState)) as Record<string, unknown>;
  for (const key of ["names", "next"]) {
    if (Array.isArray(state[key])) state[key] = (state[key] as string[]).slice(0, 1);
  }
  // A URL cut short is a broken URL: it goes instead.
  const cut = (v: unknown): unknown =>
    typeof v === "string"
      ? /^https?:\/\//i.test(v) ? null : short(v, 20)
      : Array.isArray(v) ? v.map(cut) : v && typeof v === "object"
      ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, cut(x)]))
      : v;
  payload = livePayload({
    ...input,
    contentState: cut(state) as ContentState,
    alert: input.alert ? { title: short(input.alert.title, 40), body: short(input.alert.body, 80) } : undefined,
  });
  return payload;
}
