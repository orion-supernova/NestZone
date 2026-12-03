// Tables for the house's records (Problems, Plus) and for server-pushed Live
// Activities (free), spread into convex/schema.ts. Kept here so the schema file
// itself only gains one line per group.

import { defineTable } from "convex/server";
import { v } from "convex/values";

export const assetKind = v.union(
  v.literal("appliance"),
  v.literal("fixture"),
  v.literal("system"),
  v.literal("other"),
);

export const contactRole = v.union(
  v.literal("plumber"),
  v.literal("electrician"),
  v.literal("landlord"),
  v.literal("handyman"),
  v.literal("cleaner"),
  v.literal("other"),
);

export const everyUnit = v.union(
  v.literal("day"),
  v.literal("week"),
  v.literal("month"),
  v.literal("year"),
);

export const liveKind = v.union(
  v.literal("shoppingTrip"),
  v.literal("movieNight"),
  v.literal("tonight"),
);

export const apnsEnvironment = v.union(v.literal("sandbox"), v.literal("production"));

export const houseRecordTables = {
  /**
   * Appliances, fixtures and systems the house keeps a record of
   * (convex/assets.ts): what it is, where, when bought and what for, the
   * warranty and the manual. A problem can name one (`issues.asset_id`), which
   * is what gives an asset its repair history and what it has cost (the
   * problems' `expenses.issue_id`). Photos are the same pair as a problem's:
   * parallel `photos` / `photo_thumbs`, claimed as new by the house, freed
   * through `discardFile`. `reminded` holds the warranty nudge keys
   * (`<warranty_until>:30d`), so moving the date re-arms it.
   */
  home_assets: defineTable({
    home_id: v.id("homes"),
    name: v.string(),
    kind: assetKind,
    brand: v.optional(v.string()),
    model: v.optional(v.string()),
    serial: v.optional(v.string()),
    room: v.optional(v.string()),
    bought_at: v.optional(v.number()),
    warranty_until: v.optional(v.number()),
    /** Minor units, in `currency` (ISO 4217). */
    price: v.optional(v.number()),
    currency: v.optional(v.string()),
    manual_url: v.optional(v.string()),
    photos: v.optional(v.array(v.id("_storage"))),
    photo_thumbs: v.optional(v.array(v.id("_storage"))),
    /** Who attached each photo, parallel to `photos`; a report names them. */
    photo_uploaders: v.optional(v.array(v.id("users"))),
    notes: v.optional(v.string()),
    reminded: v.optional(v.array(v.string())),
    created_by: v.id("users"),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_home", ["home_id"])
    // The daily warranty sweep: warranties ending in the next 30 days, across
    // the deployment, bounded on both ends.
    .index("by_warranty", ["warranty_until"]),

  /**
   * Recurring maintenance (convex/maintenance.ts): "boiler service every
   * year", "change the filter every 3 months". Occurrence k is computed from
   * `anchor` in `time_zone` (lib/recurrence.ts), never from the last one, and
   * `cycle` is the k that `next_due` is. `task_id` is the chore made of the
   * current occurrence, if any; a ticked one counts as done on the next sweep.
   */
  maintenance_tasks: defineTable({
    home_id: v.id("homes"),
    title: v.string(),
    asset_id: v.optional(v.id("home_assets")),
    every: v.object({ unit: everyUnit, n: v.number() }),
    anchor: v.number(),
    time_zone: v.string(),
    cycle: v.number(),
    next_due: v.number(),
    last_done_at: v.optional(v.number()),
    last_done_by: v.optional(v.id("users")),
    assignee: v.optional(v.id("users")),
    notes: v.optional(v.string()),
    /** Make a chore of each occurrence on the day it is due. */
    auto_chore: v.optional(v.boolean()),
    task_id: v.optional(v.id("tasks")),
    /** Nudges sent, as `<next_due>:due`. */
    reminded: v.optional(v.array(v.string())),
    created_by: v.id("users"),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_home", ["home_id"])
    .index("by_asset", ["asset_id"])
    .index("by_next_due", ["next_due"]),

  /**
   * The house's contacts book (convex/contacts.ts): the plumber, the
   * electrician, the landlord. Not members: nobody here signs in. A problem's
   * visit can name one (`issues.contact_id`), which stamps `last_used_at`.
   */
  home_contacts: defineTable({
    home_id: v.id("homes"),
    name: v.string(),
    role: contactRole,
    phone: v.optional(v.string()),
    email: v.optional(v.string()),
    notes: v.optional(v.string()),
    /** 1–5. */
    rating: v.optional(v.number()),
    last_used_at: v.optional(v.number()),
    created_by: v.id("users"),
    created: v.number(),
    updated: v.number(),
  }).index("by_home", ["home_id"]),

  /**
   * A read-only landlord link (convex/issueShares.ts, http.ts `/p/<token>`):
   * chosen problems, their photos and timeline, money only when
   * `include_costs`. Like an invite, only the SHA-256 of the token is stored
   * (`token`), it expires, and a revoke pulls `expires_at` down to now.
   */
  issue_shares: defineTable({
    home_id: v.id("homes"),
    token: v.string(),
    created_by: v.id("users"),
    issue_ids: v.array(v.id("issues")),
    include_costs: v.boolean(),
    /** A line for the reader ("Flat 3, the bathroom leak"). */
    note: v.optional(v.string()),
    created: v.number(),
    expires_at: v.number(),
    revoked_at: v.optional(v.number()),
  })
    .index("by_token", ["token"])
    .index("by_home", ["home_id", "expires_at"])
    .index("by_expires", ["expires_at"]),
};

export const liveActivityTables = {
  /**
   * Push-to-start tokens (`Activity<T>.pushToStartTokenUpdates`), one per
   * device and activity type, re-registered by the app on every launch.
   * `device_token` is the device's ordinary APNs token when the app sends it,
   * so `push:unregisterDevice` (sign-out) takes these with it.
   */
  live_start_tokens: defineTable({
    user_id: v.id("users"),
    kind: liveKind,
    token: v.string(),
    environment: apnsEnvironment,
    device_token: v.optional(v.string()),
    app_version: v.optional(v.string()),
    /** The device's IANA zone (`TimeZone.current.identifier`), for Tonight's 16:00. */
    time_zone: v.optional(v.string()),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_token", ["token"])
    .index("by_kind_user", ["kind", "user_id"])
    .index("by_user", ["user_id"])
    .index("by_device", ["device_token"])
    .index("by_updated", ["updated"]),

  /**
   * One running Live Activity's update token (`Activity.pushTokenUpdates`).
   * `ref` names what it shows: a trip id, a poll id, or `<homeId>:<day>`.
   * `ends_at` is when the server ends it (Tonight at 23:00, anything else
   * after an activity's lifetime), so no row outlives what iOS keeps.
   */
  live_activities: defineTable({
    user_id: v.id("users"),
    home_id: v.id("homes"),
    kind: liveKind,
    ref: v.string(),
    token: v.string(),
    environment: apnsEnvironment,
    device_token: v.optional(v.string()),
    /** The device's IANA zone, when sent: Tonight ends at 23:00 there. */
    time_zone: v.optional(v.string()),
    ends_at: v.number(),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_token", ["token"])
    .index("by_ref", ["kind", "ref"])
    .index("by_home", ["home_id"])
    .index("by_user", ["user_id", "home_id"])
    .index("by_device", ["device_token"])
    .index("by_ends", ["ends_at"]),

  /**
   * The coalescer for one activity ref: at most one push scheduled at a time
   * and at most one every `MIN_GAP_MS` (lib/liveActivity.ts).
   */
  live_channels: defineTable({
    home_id: v.id("homes"),
    kind: liveKind,
    ref: v.string(),
    scheduled: v.boolean(),
    /** When the pending push was scheduled: one stuck past a minute is retried. */
    scheduled_at: v.optional(v.number()),
    last_push_at: v.number(),
    /** Set when its final (end) push was sent: nothing more goes out. */
    ended: v.optional(v.boolean()),
  })
    .index("by_ref", ["kind", "ref"])
    .index("by_home", ["home_id"])
    .index("by_last_push", ["last_push_at"]),

  /**
   * A shopping trip (shopping.ts `startTrip` / `endTrip`): who is at the
   * shops, from when. Open while `ended_at` is absent; one left open ends
   * itself after `TRIP_MAX_MS`.
   */
  shopping_trips: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    started_at: v.number(),
    ended_at: v.optional(v.number()),
    /** Whether "<name> is shopping" went to the house for this trip. */
    announced: v.boolean(),
    /** Items ticked during this trip (the activity's "bought"), newest last. */
    bought_ids: v.optional(v.array(v.id("shopping_items"))),
  })
    .index("by_home", ["home_id", "ended_at"])
    .index("by_open_started", ["ended_at", "started_at"]),

  /**
   * Tonight push-to-starts already sent, one per person, house and house day,
   * so the hourly run never starts it twice. Kept three days.
   */
  tonight_starts: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    day: v.string(),
    /** The push-to-start token it went to: one start per device. */
    token: v.optional(v.string()),
    sent_at: v.number(),
  })
    .index("by_home", ["home_id", "day", "user_id"])
    .index("by_sent", ["sent_at"]),
};
