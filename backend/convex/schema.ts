// Nestzone — Convex schema migrated from PocketBase.
//
// Notes:
// - Relation fields were all v.optional(...) during the import, because the
//   two-pass importer inserted docs without relations first (the data has cycles:
//   users <-> homes, conversations <-> messages) and patched them afterwards.
//   That importer is retired, so as of 2026-09-03 every relation that the data
//   actually populates is REQUIRED. The ones still optional are deliberate:
//     users.home_id      — a brand-new signup belongs to no home yet
//     tasks.updated_by   — never-edited task
//     tasks.assigned_to  — unassigned task
//     shopping_items.created_by / updated_by — 3 migrated rows have no creator
//                          and the value cannot be reconstructed
//     messages.read_by   — nobody has read it yet
//     *.image / *.file / users.avatar — optional _storage attachments
// - `v.id()` is only a TYPE: Convex does not verify the target exists and has no
//   ON DELETE CASCADE. Integrity is enforced in code — see convex/lib/relations.ts.
// - `pbId` keeps the original PocketBase id so the importer can remap relations
//   and so you can cross-check after migration. You can drop it once you're happy.
// - Timestamps `created` / `updated` are epoch-ms numbers carried over from PB.
//   Convex also stamps its own `_creationTime` on every doc.
// - Relations point to proper Convex ids: v.id("table").
//
// Auth: uses @convex-dev/auth. The `users` table below overrides the default
// one from authTables and adds our profile fields. See README for the
// password-reset / account-linking caveat (PB bcrypt hashes are NOT migrated).

import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";
import { authTables } from "@convex-dev/auth/server";
import { pinnedValidator, reactionValidator, replyToValidator } from "./lib/chat";
import { houseRecordTables, liveActivityTables } from "./lib/recordTables";

// The categories a household's money goes into. One list, shared by expenses,
// bills and budgets — a budget that could name a category no expense can carry
// would silently never fill.
// What a household event *is*.
//
// Mostly a label — it picks the symbol and the colour — but it also decides
// which parts of the plan the composer opens with. A dinner party wants a menu;
// a concert wants a ticket link and a budget; a dentist appointment wants
// neither. The client owns that mapping (see `EventKind` in
// Core/Models/CalendarEvent.swift); the server only needs the vocabulary.
//
// Nineteen is a lot for a picker, which is why they are grouped rather than
// listed. The alternative — three kinds and a free-text label — throws away the
// only signal the app has about what an event needs prepared for it.
const eventKind = v.union(
  // At home
  v.literal("general"),
  v.literal("houseParty"),
  v.literal("dinnerParty"),
  v.literal("movieNight"),
  v.literal("gameNight"),
  v.literal("visit"),
  v.literal("chore"),
  // Going out
  v.literal("dining"),
  v.literal("concert"),
  v.literal("cinema"),
  v.literal("theatre"),
  v.literal("sports"),
  v.literal("picnic"),
  v.literal("trip"),
  // Occasions
  v.literal("birthday"),
  v.literal("anniversary"),
  v.literal("holiday"),
  // Admin
  v.literal("appointment"),
  v.literal("deadline"),
  // An online call: its `url` is the join link, not a ticket. Added in 1.14.0;
  // older builds decode an unknown kind leniently and draw a general event.
  v.literal("meeting"),
);

// Whether somebody is coming.
const rsvpStatus = v.union(
  v.literal("going"),
  v.literal("maybe"),
  v.literal("declined"),
);

/**
 * How an event repeats.
 *
 * Deliberately smaller than RRULE, and deliberately without `COUNT`. Every
 * other field can be answered by arithmetic — the nth occurrence is a closed
 * form — so expanding a window means jumping straight to the first occurrence
 * inside it. "The 30th time" cannot: it has to be counted from the series
 * start, which turns every read of next week into a walk over three years of
 * Tuesdays. "Until a date" and "forever" are what households actually mean, so
 * that is what this offers.
 */
const recurrence = v.object({
  freq: v.union(
    v.literal("daily"),
    v.literal("weekly"),
    v.literal("monthly"),
    v.literal("yearly"),
  ),
  /** Every `interval` days/weeks/months/years. At least 1. */
  interval: v.number(),
  /** 0=Sunday … 6=Saturday. Weekly only; empty means "the same weekday as the start". */
  weekdays: v.optional(v.array(v.number())),
  /** Last instant the series may produce an occurrence. Absent means forever. */
  until: v.optional(v.number()),
});

// --- House problems --------------------------------------------------------
//
// What is wrong with the house, as a vocabulary rather than free text. A
// household writes "tap drips" and "the tap in the kitchen drips again" for the
// same fault, so the only way the app can ever say "this is the fourth time the
// kitchen plumbing has gone" is if the *where* and the *what* are chosen from a
// list. Everything the Problems screen groups, charts or warns about is built
// on these three fields.

/** How far along a problem is. The order is the order it is drawn in. */
const issueStatus = v.union(
  /** Somebody has said it is broken. Nothing has happened yet. */
  v.literal("reported"),
  /** The household has seen it and agrees it is real. */
  v.literal("acknowledged"),
  /** Somebody is coming, or a date is set. */
  v.literal("scheduled"),
  /** Being worked on now. */
  v.literal("inProgress"),
  /** Stuck on something outside the house — a part, a landlord, a quote. */
  v.literal("blocked"),
  /** Fixed. */
  v.literal("fixed"),
  /** Decided against: the wobbly shelf everyone has made peace with. */
  v.literal("wontFix"),
);

/**
 * How badly it matters.
 *
 * Four steps, not five: the distinction people can actually hold is "annoying /
 * needs doing / needs doing soon / do not wait". A ten-point scale is a scale
 * nobody agrees on.
 */
const issueSeverity = v.union(
  v.literal("cosmetic"),
  v.literal("minor"),
  v.literal("major"),
  v.literal("urgent"),
);

/** Where in the house it is. */
const issueArea = v.union(
  v.literal("kitchen"),
  v.literal("bathroom"),
  v.literal("bedroom"),
  v.literal("living"),
  v.literal("hallway"),
  v.literal("laundry"),
  v.literal("garage"),
  v.literal("garden"),
  v.literal("balcony"),
  v.literal("basement"),
  v.literal("roof"),
  v.literal("exterior"),
  v.literal("whole"),
  v.literal("other"),
);

/** What kind of thing is broken — which decides who you call. */
const issueCategory = v.union(
  v.literal("plumbing"),
  v.literal("electrical"),
  v.literal("heating"),
  v.literal("appliance"),
  v.literal("furniture"),
  v.literal("structural"),
  v.literal("internet"),
  v.literal("pest"),
  v.literal("damp"),
  v.literal("safety"),
  v.literal("cosmetic"),
  v.literal("other"),
);

/** What an entry on a problem's timeline is. */
const issueEntryKind = v.union(
  /** Somebody wrote something. */
  v.literal("comment"),
  /** The status moved. Carries both ends of the move. */
  v.literal("status"),
  /** Something was attached — a chore, a visit, parts, a receipt. */
  v.literal("link"),
  /** The app said something on the household's behalf. */
  v.literal("system"),
);

const financeCategory = v.union(
  v.literal("groceries"),
  v.literal("utilities"),
  v.literal("rent"),
  v.literal("household"),
  v.literal("dining"),
  v.literal("transport"),
  v.literal("health"),
  v.literal("entertainment"),
  v.literal("subscriptions"),
  v.literal("other"),
);

// --- The changelog ---------------------------------------------------------

/**
 * What a release note *is*, which is the only thing that decides how it is
 * drawn — its symbol, its colour and the word on its chip.
 *
 * Four, not more. A changelog people read is one where every entry is obviously
 * one of "you can now do a thing", "a thing you do got better", "a thing that
 * was broken isn't" and "something we want to tell you". A longer vocabulary
 * only moves the argument from the reader to the author.
 */
const updateKind = v.union(
  v.literal("feature"),
  v.literal("improvement"),
  v.literal("fix"),
  v.literal("announcement"),
);

export default defineSchema({
  ...authTables,
  // Problems' records (assets, maintenance, contacts, landlord links) and
  // server-pushed Live Activities: lib/recordTables.ts.
  ...houseRecordTables,
  ...liveActivityTables,

  users: defineTable({
    // --- Convex Auth managed fields ---
    name: v.optional(v.string()),
    email: v.optional(v.string()),
    emailVerificationTime: v.optional(v.number()),
    phone: v.optional(v.string()),
    phoneVerificationTime: v.optional(v.number()),
    isAnonymous: v.optional(v.boolean()),
    image: v.optional(v.string()),
    // --- migrated profile fields ---
    pbId: v.optional(v.string()),
    avatar: v.optional(v.id("_storage")), // PB file field (empty in current data)
    home_id: v.optional(v.array(v.id("homes"))), // PB maxSelect=999 -> array
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
    /**
     * Set only on the made-up members of an App Store screenshot household
     * (convex/demo.ts), naming the seed that made them. They have no auth
     * account and no email, and `demo:purgeScreenshotHome` deletes only users
     * carrying this. Absent on every real person.
     */
    demo_seed: v.optional(v.string()),
    /**
     * When a moderator stopped this person writing in chat
     * (`moderation:suspendChat`). While set, `messages:send`/`edit`,
     * `conversations:create`/`rename` and a chat poll's `create`/`addItem`
     * refuse with `CHAT_SUSPENDED`. Reading is never taken away. Absent on
     * everybody in good standing.
     */
    chat_suspended_at: v.optional(v.number()),
    /**
     * The homes this person chose for their own Plus to cover, in their order
     * (`pro:moveCoverage`, or the home a purchase was made from). Read by
     * `coveredHomes` (lib/pro.ts): entries that are gone or no longer list the
     * person are skipped, and any slot left over is filled from `home_id` in
     * join order. Absent on everybody who never chose, which reads exactly as
     * join order did before it existed.
     */
    plus_homes: v.optional(v.array(v.id("homes"))),
    /** When this person last moved their Plus off a home, newest last; the
     *  move limit counts the ones inside its window. */
    plus_moves: v.optional(v.array(v.number())),
  })
    .index("email", ["email"])
    .index("by_pbId", ["pbId"]),

  // One row per device that has agreed to receive pushes. A user can have
  // several (phone, iPad), and a token can move between users if a device is
  // handed on — `by_token` exists so re-registration replaces rather than
  // duplicates.
  push_tokens: defineTable({
    user_id: v.id("users"),
    /// Hex device token from `didRegisterForRemoteNotificationsWithDeviceToken`.
    token: v.string(),
    /// Which APNs gateway this token is valid on. A sandbox token is rejected
    /// by the production gateway and vice versa, so it must be stored.
    environment: v.union(v.literal("sandbox"), v.literal("production")),
    /**
     * The app version this device was last seen running.
     *
     * Here rather than in a table of its own because registration already
     * happens once per launch, so recording it costs **no extra round trip** —
     * and a version report that cost a mutation of its own would be a network
     * call added to every launch to answer a question asked twice a year.
     *
     * It answers exactly one question, and it is the question that makes
     * `backend/DEPRECATIONS.md` more than a wish: *is anybody still running the
     * version that needs this?* Nothing is ever removed from this backend until
     * that answer is no.
     *
     * Optional, and biased. Optional because a client older than this field
     * does not send one — which is itself the signal that old clients exist.
     * Biased because a device that declined notifications never registers, so
     * this undercounts. It is a floor on who is out there, not a census, and a
     * floor is the safe direction for a question whose wrong answer breaks
     * somebody's app.
     */
    app_version: v.optional(v.string()),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_user", ["user_id"])
    .index("by_token", ["token"]),

  // What one person wants pushed to their phones (notificationPrefs.ts,
  // lib/notificationPrefs.ts). At most one row per person; no row is the
  // default, every push as it always was. It filters the APNs push only:
  // the household's feed (`inbox.record`) is never touched by it.
  notification_prefs: defineTable({
    user_id: v.id("users"),
    /**
     * Topic keys switched off (`TOPICS` in lib/notificationPrefs.ts). Kept as
     * strings, unknown ones included, so a newer build can switch off a topic
     * this backend does not know yet and an older one does not lose it.
     */
    off: v.array(v.string()),
    /**
     * Quiet hours in the person's own time zone: minutes after midnight,
     * `end` exclusive, and a window may wrap midnight (22:00–08:00). Inside
     * it a push still arrives, but passively: no sound, no lit screen.
     * Absent: no quiet hours.
     */
    quiet: v.optional(
      v.object({ start: v.number(), end: v.number(), time_zone: v.string() }),
    ),
    updated: v.number(),
  }).index("by_user", ["user_id"]),

  // The signed APNs provider JWT, cached. Apple rejects a provider that mints
  // tokens more than once every 20 minutes (`TooManyProviderTokenUpdates`), and
  // actions are stateless, so the token has to live somewhere.
  apns_credentials: defineTable({
    jwt: v.string(),
    issued: v.number(),
  }),

  homes: defineTable({
    pbId: v.optional(v.string()),
    name: v.optional(v.string()),
    address: v.optional(v.object({ lat: v.number(), lng: v.number() })), // PB geoPoint
    members: v.array(v.id("users")),
    invite_code: v.optional(v.string()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
    /**
     * Set only on an App Store screenshot household (convex/demo.ts): which
     * seed made it, e.g. `screenshots-tr`. `demo:purgeScreenshotHome` refuses
     * any home without it. Absent on every real household.
     */
    demo_seed: v.optional(v.string()),
  }).index("by_pbId", ["pbId"])
    .index("by_invite_code", ["invite_code"])
    // `demo:listScreenshotHomes`: every real home sits under `undefined`, so
    // a range over strings is exactly the demo ones.
    .index("by_demo_seed", ["demo_seed"]),

  tasks: defineTable({
    pbId: v.optional(v.string()),
    title: v.optional(v.string()),
    description: v.optional(v.string()),
    created_by: v.id("users"),
    updated_by: v.optional(v.id("users")),
    assigned_to: v.optional(v.id("users")),
    is_completed: v.optional(v.boolean()),
    // Who ticked the box. `updated_by` is only *approximately* this — an edit to
    // the title overwrites it — so completion is recorded separately, and the
    // stats attribute a chore to the person who actually finished it. Optional:
    // never-completed tasks have none, and every row migrated from PocketBase
    // predates the field (see `creditFor` in convex/stats.ts for the fallback).
    completed_by: v.optional(v.id("users")),
    /**
     * When the box was ticked.
     *
     * The record of *that* lives in `task_completions`; this is the display
     * copy, and it exists so the Done list can be an index range rather than a
     * scan. Without it the nearest thing was `updated`, which every incidental
     * edit bumps, and the only orderable field on the index was `_creationTime`
     * — the date the chore was *written down*, which for anything that sat on
     * the list for a fortnight is not the date it was done.
     *
     * It is also the whole of what "archived" means here. A chore is on the
     * Done list if it was finished inside the window and in the Archive if it
     * was not, which makes the two lists disjoint by construction — there is no
     * flag to set, nothing to sweep, and no way for a chore to appear in both.
     * An archive that also carried everything still on the working list would
     * not be an archive; it would be a second copy of it.
     *
     * Cleared when a task is reopened, alongside `completed_by`, so it never
     * outlives the completion it describes. Absent on rows finished before it
     * shipped until `backfillCompletions` fills it in.
     */
    completed_at: v.optional(v.number()),
    /**
     * When somebody put this finished chore away by hand.
     *
     * The Archive holds two kinds of chore and this is what separates them: one
     * fell below the window on its own, the other was pushed. They are the same
     * shelf and the same idea — *finished, and off the working list* — which is
     * why there is one screen and not two, and why `Done` and the Archive stay
     * disjoint whichever route a row took.
     *
     * "Archived OR old" is not one index range, but it is two, and merging two
     * index reads is how `openTasks` has always answered "false or absent" (see
     * lib/pending.ts). Two bounded reads beat the filter this would otherwise
     * become.
     *
     * Only ever set on a completed task, and cleared on reopen: an open chore is
     * work outstanding, and hiding it from the list of work outstanding is just
     * losing it.
     */
    archived_at: v.optional(v.number()),
    image: v.optional(v.id("_storage")),
    home_id: v.id("homes"),
    priority: v.optional(v.union(v.literal("low"), v.literal("medium"), v.literal("high"))),
    type: v.optional(
      v.union(
        v.literal("cleaning"),
        v.literal("shopping"),
        v.literal("maintenance"),
        v.literal("general"),
      ),
    ),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
    due_date: v.optional(v.number()),
    /**
     * Set when this chore exists because something in the house is broken.
     *
     * A link, not an owner, in both directions: deleting the problem leaves the
     * chore standing (somebody still has to do it) and deleting the chore leaves
     * the problem standing (it is still broken). What the link buys is the one
     * thing neither table could say alone — finishing the chore is news on the
     * problem's timeline, which is where `tasks:update` posts it.
     */
    issue_id: v.optional(v.id("issues")),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"])
    // "What is still to be done" — the Home tab's one task number, and the only
    // one anything displays. Counting it used to mean collecting every task the
    // household had ever finished as well, which is a set that only grows.
    // `is_completed` is optional, so an open task sits under `false` *or*
    // `undefined` — see `openTasks` in lib/pending.ts.
    //
    // The trailing fields are what make the *finished* half bounded too. Open
    // reads still use the `["home_id", "is_completed"]` prefix and are
    // unaffected. Everything else is a range on this one index:
    //
    //   Done      eq(archived_at, undefined), gte(completed_at, cutoff)
    //   aged out  eq(archived_at, undefined), lt(completed_at, cutoff)
    //   put away  gte(archived_at, 0)
    //
    // The Archive is the last two merged — `undefined` sorts before every
    // number in a Convex index, so "never archived" and "archived" are two
    // clean ranges rather than one range and a filter.
    .index("by_home_completed", ["home_id", "is_completed", "archived_at", "completed_at"]),

  /**
   * Every chore this household has ever finished. The record, not the work.
   *
   * A task row is *current state* — it can be edited, reopened, archived and
   * deleted. History derived from current state is history anybody can rewrite
   * by accident, and that is exactly what happened here: the contribution
   * split was tallied by walking the `tasks` table, so deleting a finished
   * chore silently took somebody's credit for it with them. One swipe on the
   * Tasks screen could change who the app said was doing the housework.
   *
   * So a completion is its own document, written when the box is ticked and
   * removed only when it is *unticked* — which is the one act that genuinely
   * means "this was not done after all", and which the person doing it can see
   * the effect of. Deleting a finished task cannot reach this table at all;
   * `tasks:remove` refuses completed rows outright and offers Archive instead.
   *
   * It is also the read `stats:contributions` wanted all along. That query used
   * to `.collect()` every task in the household to tally six numbers — the
   * unbounded scan the rest of this schema spends its comments fighting. Here
   * the window the screen actually asked for *is* an index range, and the rows
   * are a fraction of the size of the tasks they describe.
   */
  task_completions: defineTable({
    home_id: v.id("homes"),
    /**
     * The chore this was. Kept live: a completion is deleted with its task
     * (which can only happen once the task has been reopened, or with the whole
     * home), so this never dangles.
     */
    task_id: v.id("tasks"),
    /**
     * Who it counts for. Absent when the app cannot say — a chore imported from
     * PocketBase with no author, or finished by somebody who has since left.
     * Kept as a row rather than dropped, so the shares still add up to the
     * total.
     */
    user_id: v.optional(v.id("users")),
    /**
     * What the chore was called when it was finished, and what kind of work it
     * was. Snapshots, so both readers of this table — the contribution tally
     * and the History screen — can answer from it alone without fetching a task
     * per row. `tasks:update` keeps the title in step while the task lives, so
     * the copy is a performance decision rather than a second version of the
     * truth.
     */
    title: v.optional(v.string()),
    type: v.optional(
      v.union(
        v.literal("cleaning"),
        v.literal("shopping"),
        v.literal("maintenance"),
        v.literal("general"),
      ),
    ),
    completed_at: v.number(),
  })
    // For `cascadeDeleteHome`, which finds a household's rows by index rather
    // than walking the tasks it once had.
    .index("by_home", ["home_id"])
    // The read behind both the contribution tally and the History screen: one
    // household, newest first, bounded by the window that was asked for.
    .index("by_home_at", ["home_id", "completed_at"])
    // Retracting credit when a chore is reopened, and keeping the title snapshot
    // in step when it is renamed.
    .index("by_task", ["task_id"]),

  shopping_items: defineTable({
    pbId: v.optional(v.string()),
    name: v.optional(v.string()),
    description: v.optional(v.string()),
    quantity: v.optional(v.number()),
    is_purchased: v.optional(v.boolean()),
    category: v.optional(
      v.union(
        v.literal("groceries"),
        v.literal("household"),
        v.literal("cleaning"),
        v.literal("other"),
      ),
    ),
    created_by: v.optional(v.id("users")),
    updated_by: v.optional(v.id("users")),
    home_id: v.id("homes"),
    // Set when the item came from a recipe's ingredient list, so the shopping
    // list can group "everything for Sunday's lasagne" and point back at it.
    // The title is denormalised on purpose: the shopping screen subscribes to
    // items only, and a group heading must not cost it a second subscription
    // or break when the recipe is later deleted.
    recipe_id: v.optional(v.id("recipes")),
    recipe_title: v.optional(v.string()),
    // Set when the item is on the list *for* something in the calendar. Same
    // denormalised-title trick as the recipe link above, and for the same
    // reason: the shopping screen subscribes to items only, so a group heading
    // must not cost it a second subscription or break when the event is gone.
    event_id: v.optional(v.id("events")),
    event_title: v.optional(v.string()),
    // Set when the line is a *part* — the washer for the dripping tap, the bulb
    // for the dead hall light. The third of the three reasons a household adds
    // something to the list, and the same denormalised-title trick as the two
    // above, for the same reason: the shopping screen subscribes to items only,
    // so a group heading must not cost it a second subscription or break when
    // the problem is closed and tidied away.
    issue_id: v.optional(v.id("issues")),
    issue_title: v.optional(v.string()),
    // Set when the line came from a week's meal prep
    // (`meals:addPrepToShopping`): the planned days it is for, so the list can
    // group "for this week's meals". `amount_qty`/`amount_unit` are the amount
    // as numbers (lib/ingredients.ts units); `description` carries the same
    // amount as text for builds that know nothing of them.
    prep_from: v.optional(v.string()),
    prep_to: v.optional(v.string()),
    amount_qty: v.optional(v.number()),
    amount_unit: v.optional(v.string()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"])
    // "What is still on the list" — the question four different call sites ask
    // before adding to it (`events:detail`, `events:stockUp`, `events:addItems`,
    // `shopping:createFromRecipe`). They each used to answer it by collecting
    // the home's whole shopping history and filtering in JS, which grows without
    // bound and is what timed `events:detail` out at one second. `is_purchased`
    // is optional, so a bought item sits under `true` and an outstanding one
    // under `false` *or* `undefined` — see `outstandingNames` in lib/shopping.ts.
    .index("by_home_purchased", ["home_id", "is_purchased"])
    .index("by_event", ["event_id"])
    .index("by_issue", ["issue_id"]),

  notes: defineTable({
    pbId: v.optional(v.string()),
    description: v.optional(v.string()),
    created_by: v.id("users"),
    home_id: v.id("homes"),
    image: v.optional(v.id("_storage")),
    color: v.optional(v.string()),
    /**
     * Pinned to the top of the board and to Today. Absent means not pinned
     * (every note written before 1.13.0), so nothing needs backfilling.
     */
    pinned: v.optional(v.boolean()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"])
    .index("by_home_pinned", ["home_id", "pinned"]),

  conversations: defineTable({
    pbId: v.optional(v.string()),
    participants: v.array(v.id("users")),
    home_id: v.id("homes"),
    is_group_chat: v.optional(v.boolean()),
    title: v.optional(v.string()),
    last_message: v.optional(v.string()),
    last_message_at: v.optional(v.number()),
    // The one pinned message, as a snapshot (lib/chat.ts). Cleared when that
    // message is deleted.
    pinned: v.optional(pinnedValidator),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"]),

  messages: defineTable({
    pbId: v.optional(v.string()),
    // Required: 4 senderless test messages migrated from PocketBase rendered
    // with a blank name and no avatar; deleted 2026-09-03. messages:send always
    // takes the sender from the authenticated session.
    sender_id: v.id("users"),
    conversation_id: v.id("conversations"),
    content: v.optional(v.string()),
    message_type: v.optional(
      v.union(v.literal("text"), v.literal("image"), v.literal("system")),
    ),
    file: v.optional(v.id("_storage")),
    read_by: v.optional(v.array(v.id("users"))),
    // The chat MVP (lib/chat.ts). All optional and read with the message, so
    // a thread costs the reads it always did. A reaction never touches
    // `updated`, `read_by` or the conversation's preview.
    reactions: v.optional(v.array(reactionValidator)),
    reply_to: v.optional(replyToValidator),
    mentions: v.optional(v.array(v.id("users"))),
    /**
     * A payment request card (paymentRequests.ts, 2.1.0). The message itself
     * is plain text, so every build shows it; a build that knows this field
     * draws the card from the request instead.
     */
    payment_request_id: v.optional(v.id("payment_requests")),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_pbId", ["pbId"])
    .index("by_conversation", ["conversation_id"]),

  recipes: defineTable({
    pbId: v.optional(v.string()),
    title: v.optional(v.string()),
    description: v.optional(v.string()),
    ingredients: v.optional(v.any()), // PB json
    steps: v.optional(v.any()), // PB json
    prep_time: v.optional(v.number()),
    cook_time: v.optional(v.number()),
    servings: v.optional(v.number()),
    difficulty: v.optional(
      v.union(v.literal("easy"), v.literal("medium"), v.literal("hard")),
    ),
    image: v.optional(v.id("_storage")),
    home_id: v.id("homes"),
    created_by: v.id("users"),
    tags: v.optional(v.array(v.string())), // PB multi-select; kept loose for flexibility
    /**
     * The page a recipe was imported from (`recipeImport:fromUrl`, then
     * `recipes:create`'s `sourceUrl`), so the card can credit and open it.
     * Absent on every recipe written by hand.
     */
    source_url: v.optional(v.string()),
    /**
     * Where the recipe came from (`recipes:create`'s `origin`): written by
     * the house (`own`), adopted from the bundled Explore shelf (`explore`)
     * or saved from a web page (`web`, with `source_url` and `source_name`).
     * Absent on rows written before it existed; readers compute it
     * (`recipeOrigin`, recipes.ts): `source_url` present is `web`, else `own`.
     */
    origin: v.optional(v.union(v.literal("own"), v.literal("explore"), v.literal("web"))),
    /** The site a `web` recipe came from, by name ("BBC Good Food"). */
    source_name: v.optional(v.string()),
    /**
     * The ingredients as amounts (2.1.0, meal prep): `recipes:create` and
     * `recipes:update`'s `structuredIngredients`, written by a client that
     * edits them as such. Never required: a row without it (every older
     * one) is read through the server's parser (lib/ingredients.ts) from its
     * `ingredients` lines. `unit` is one of lib/ingredients.ts's
     * `CANONICAL_UNITS`; stored as a string so a later unit is not a schema
     * change. Dropped when `ingredients` is replaced without it.
     */
    ingredients_structured: v.optional(
      v.array(
        v.object({
          qty: v.optional(v.number()),
          unit: v.optional(v.string()),
          name: v.string(),
          note: v.optional(v.string()),
          raw: v.string(),
        }),
      ),
    ),
    /** One emoji the house picked for the recipe (2.1.0). Absent: none. */
    icon: v.optional(v.string()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"]),

  /**
   * The recipe sites a house added to its in-app recipe browser
   * (recipeSites.ts), each verified by the server to carry schema.org
   * recipes. `domain` is the exact host, lowercased, with only a leading `www.` dropped
   * (lib/recipeSites.ts); the browser allows it and its subdomains. At most
   * 30 per house. `added_by` may name somebody who has since left or deleted
   * their account; readers tolerate it.
   */
  recipe_sites: defineTable({
    home_id: v.id("homes"),
    domain: v.string(),
    name: v.string(),
    start_url: v.string(),
    added_by: v.id("users"),
    created: v.number(),
  })
    // A house's sites, and one domain in a house (the dedupe);
    // also `homes:purgeHomeData`.
    .index("by_home", ["home_id", "domain"]),

  /**
   * What the house already has in (pantry.ts, 2.1.0): one row per name,
   * keyed by `name_key` (lib/ingredients.ts `nameKey`), so "Tomatoes" and
   * "tomato" are one row. `qty`/`unit` absent means "we have some".
   * Subtracted from `meals:prepList`. Free to read; writes are Dinner Plus.
   * `updated_by` may name somebody who has since left; readers tolerate it.
   */
  pantry_items: defineTable({
    home_id: v.id("homes"),
    name: v.string(),
    name_key: v.string(),
    qty: v.optional(v.number()),
    unit: v.optional(v.string()),
    updated: v.number(),
    updated_by: v.id("users"),
  })
    // The list, and the upsert by name; also `homes:purgeHomeData`.
    .index("by_home", ["home_id", "name_key"]),

  /**
   * A saved meal-prep session (prep.ts, 2.1.0): which recipes are cooked
   * together, and the merged plan as it stood when it was saved (`steps`,
   * lib/prepPlan.ts). Dinner Plus to create; reading and removing never
   * refuse.
   */
  prep_sessions: defineTable({
    home_id: v.id("homes"),
    title: v.string(),
    recipe_ids: v.array(v.id("recipes")),
    /** The house's day it is planned for (`YYYY-MM-DD`). */
    planned_for: v.optional(v.string()),
    created_by: v.id("users"),
    created: v.number(),
    steps: v.optional(
      v.array(
        v.object({
          recipe_id: v.string(),
          step_index: v.number(),
          text: v.string(),
          minutes: v.optional(v.number()),
          duration_minutes: v.number(),
          passive: v.boolean(),
          start_at_minute: v.number(),
        }),
      ),
    ),
    total_minutes: v.optional(v.number()),
  })
    // A house's sessions, newest first; also `homes:purgeHomeData`.
    .index("by_home", ["home_id", "created"]),

  // What the household is eating, one row per home per day. The winner of a
  // "what should we cook" round writes one, and so does planning a recipe by
  // hand. `date` is a plain YYYY-MM-DD string in the home's own reckoning: the
  // question is "what are we eating tonight", which is a calendar day, not an
  // instant, and an epoch stamp would put half the household on yesterday.
  meal_plans: defineTable({
    home_id: v.id("homes"),
    // Dinner is a decision before it is a dish: cook something, order it in, or
    // go out. Only `cook` carries a recipe; the other two carry a cuisine and,
    // if anyone has decided, where from.
    kind: v.union(v.literal("cook"), v.literal("order"), v.literal("out")),
    recipe_id: v.optional(v.id("recipes")),
    // Cooking something that is not a recipe — leftovers, a family dish nobody
    // has written down. Carries the name so the card has something to show.
    title: v.optional(v.string()),
    cuisine: v.optional(v.string()),
    place: v.optional(v.string()),
    date: v.string(),
    /**
     * Set when the meal belongs to something in the calendar — Saturday's
     * dinner party rather than Saturday's dinner.
     *
     * The one link between the two, and deliberately only one. A meal plan
     * answers "what are we eating on day D"; an event answers "what is
     * happening at time T, and what has to be ready". A dinner party is both,
     * and this is the field that says so — so the Home tab's tonight card can
     * point at the event that owns the budget, the shopping and the menu
     * instead of a second copy of any of them.
     *
     * A link, not an owner: deleting the event leaves the household still
     * eating that night.
     */
    event_id: v.optional(v.id("events")),
    /**
     * How many to cook for that day (2.1.0, `meals:set`/`meals:setServings`).
     * Absent: the day's "Home for dinner?" count when anybody answered, else
     * the recipe's own servings (`meals:prepList`).
     */
    servings: v.optional(v.number()),
    planned_by: v.optional(v.id("users")),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    .index("by_home_date", ["home_id", "date"])
    // Which days an event is already the dinner on. Without it the only way to
    // ask was a filter over every meal plan in the *database* — see
    // `unlinkEvent`, which did exactly that on every event delete.
    .index("by_event", ["event_id"]),

  polls: defineTable({
    pbId: v.optional(v.string()),
    // Required: the legacy PocketBase polls that lacked these were purged
    // 2026-09-03, and polls:create always sets both. `requireDocHome` and
    // `requirePollOwner` can therefore never hit an unattached/unowned poll.
    home_id: v.id("homes"),
    owner_id: v.id("users"),
    title: v.optional(v.string()),
    type: v.optional(
      v.union(v.literal("movie"), v.literal("recipe"), v.literal("generic")),
    ),
    status: v.optional(
      v.union(v.literal("draft"), v.literal("active"), v.literal("closed")),
    ),
    genre: v.optional(v.string()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
    // A movie round's phases (lib/movieRound.ts), all optional so old rounds
    // and old builds are untouched. Who was in the house when it began (so a
    // later arrival never holds it up), who has answered every card, when
    // everyone had (`decided_at`, the round stays `active` for the evening
    // with its matches) and its top film; `closed_at` when it closed.
    started_with: v.optional(v.array(v.id("users"))),
    finished_ids: v.optional(v.array(v.id("users"))),
    decided_at: v.optional(v.number()),
    result: v.optional(
      v.object({
        external_id: v.string(),
        label: v.optional(v.string()),
        thumbnail_url: v.optional(v.string()),
        yes: v.number(),
        agreed: v.boolean(),
      }),
    ),
    closed_at: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"])
    // `polls:sweepMovieRounds`: the open movie rounds across the deployment.
    .index("by_type_status", ["type", "status"])
    // `polls:create` and departures: a house's open movie rounds.
    .index("by_home_type_status", ["home_id", "type", "status"]),

  poll_items: defineTable({
    pbId: v.optional(v.string()),
    poll_id: v.id("polls"),
    external_id: v.string(),
    label: v.optional(v.string()),
    thumbnail_url: v.optional(v.string()),
    payload: v.optional(v.any()), // PB json
    order: v.optional(v.number()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_pbId", ["pbId"])
    .index("by_poll", ["poll_id"]),

  poll_votes: defineTable({
    pbId: v.optional(v.string()),
    // Required: 60 migrated votes had a null user_id, so they counted toward
    // tallies while belonging to nobody. Purged 2026-09-03; polls:vote always
    // takes the voter from the authenticated session.
    poll_id: v.id("polls"),
    target_external_id: v.string(),
    vote: v.boolean(),
    user_id: v.id("users"),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_pbId", ["pbId"])
    .index("by_poll", ["poll_id"])
    .index("by_poll_user_target", ["poll_id", "user_id", "target_external_id"]),

  movies: defineTable({
    pbId: v.optional(v.string()),
    imdb_id: v.optional(v.string()),
    home_id: v.id("homes"),
    list_id: v.id("movie_lists"),
    title: v.optional(v.string()),
    year: v.optional(v.number()),
    poster: v.optional(v.string()),
    genres: v.optional(v.any()), // PB json
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"])
    .index("by_list", ["list_id"]),

  movie_lists: defineTable({
    pbId: v.optional(v.string()),
    home_id: v.id("homes"),
    name: v.optional(v.string()),
    description: v.optional(v.string()),
    type: v.optional(
      v.union(v.literal("wishlist"), v.literal("watched"), v.literal("custom")),
    ),
    is_preset: v.optional(v.boolean()),
    runtime: v.optional(v.string()),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_pbId", ["pbId"])
    .index("by_home", ["home_id"]),
  // --- Bills & Finance -------------------------------------------------------
  //
  // Money is stored in **minor units** (cents, kuruş) as integers, never as a
  // decimal amount. A three-way split of 10.00 is 334 + 333 + 333, which is
  // exact; the same split in floating-point euros is not, and a household
  // ledger that loses a cent per expense stops adding up after a month.
  // `v.number()` is float64, so these are integer-valued doubles.
  //
  // Currency travels on each document rather than living on the home: a
  // household that pays rent in one currency and a holiday in another still
  // gets both formatted correctly, and nothing has to be converted behind
  // anyone's back.

  expenses: defineTable({
    home_id: v.id("homes"),
    title: v.optional(v.string()),
    /** Total, in minor units. */
    amount: v.number(),
    /** ISO 4217, e.g. "EUR". */
    currency: v.string(),
    category: v.optional(financeCategory),
    /** Who actually put the money down. */
    paid_by: v.id("users"),
    /**
     * The resolved shares. Always sums to `amount` exactly — the remainder of an
     * uneven division is handed out a minor unit at a time — so a balance never
     * drifts from the sum of the expenses that produced it.
     */
    splits: v.array(v.object({ user_id: v.id("users"), amount: v.number() })),
    split_mode: v.union(v.literal("equal"), v.literal("shares"), v.literal("exact")),
    /**
     * What the split was *authored* as, so reopening the editor shows the two
     * shares the person typed rather than the amounts those happened to resolve
     * to. Absent for an equal split, where the participants are the whole story.
     */
    weights: v.optional(
      v.array(v.object({ user_id: v.id("users"), weight: v.number() })),
    ),
    note: v.optional(v.string()),
    /** When the money was spent, which is not always when it was entered. */
    spent_at: v.number(),
    /** Set when this expense was logged by paying a recurring bill. */
    bill_id: v.optional(v.id("bills")),
    /**
     * Set when the money was spent *on* something in the calendar — the
     * caterer for Saturday's party, the tickets for the gig.
     *
     * A link, not an owner: deleting the event unlinks these rather than
     * deleting them, because the money still moved and a household's balances
     * must not change because somebody tidied their calendar.
     */
    event_id: v.optional(v.id("events")),
    /**
     * Set when the money was spent *fixing* something — the plumber, the part,
     * the replacement kettle.
     *
     * The same shape of link as `event_id` above and it keeps the same promise:
     * closing the problem never touches the ledger, because the money moved
     * whatever the household later decided about the shelf. It is what lets a
     * problem say what it actually cost without keeping a second copy of the
     * figure, and what lets the ledger explain a line nobody remembers.
     */
    issue_id: v.optional(v.id("issues")),
    created_by: v.id("users"),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
    // --- Money wave 2 and 3 (2.1.0): every field optional, so a build that
    // knows none of them reads the expense exactly as before.
    /**
     * Several payers: each credited their own part, the parts summing to
     * `amount`. Absent when one person paid (`paid_by` paid it all). With
     * it, `paid_by` is the largest payer, so older builds draw a true name.
     */
    payers: v.optional(v.array(v.object({ user_id: v.id("users"), amount: v.number() }))),
    /**
     * The receipt's lines (read on the phone). When any line names people,
     * `splits` was derived from them (lib/money.ts `itemizedSplits`) and the
     * split is stored as `exact`, so older builds read it correctly.
     */
    items: v.optional(
      v.array(
        v.object({
          name: v.string(),
          amount: v.number(),
          assigned_to: v.optional(v.array(v.id("users"))),
        }),
      ),
    ),
    /**
     * Receipt photos, at most four: the full picture and a small copy,
     * parallel arrays like `issues.photos`/`photo_thumbs`, with who attached
     * each (`receipt_uploaders`, for a report). Claimed by the house, freed
     * through `discardFile` with the expense or the house.
     */
    receipts: v.optional(v.array(v.id("_storage"))),
    receipt_thumbs: v.optional(v.array(v.id("_storage"))),
    receipt_uploaders: v.optional(v.array(v.id("users"))),
    /**
     * Where an automatic split came from, so the screen can say so ("split by
     * dinners, 1-7 Dec"). The split itself is stored exactly as computed then
     * and never recomputed from this.
     */
    split_source: v.optional(
      v.object({
        kind: v.union(
          v.literal("presence"),
          v.literal("away"),
          v.literal("preset"),
          v.literal("items"),
        ),
        from: v.optional(v.string()),
        to: v.optional(v.string()),
        preset_id: v.optional(v.id("split_presets")),
      }),
    ),
    /** Written by a recurring rule (financeRecurring.ts): the rule, and the due instant. */
    recurrence_id: v.optional(v.id("expense_recurrences")),
    recurrence_at: v.optional(v.number()),
    /** Comments on it (`expense_comments`), kept in step by their writes. */
    comment_count: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    .index("by_home_spent", ["home_id", "spent_at"])
    .index("by_recurrence", ["recurrence_id", "recurrence_at"])
    .index("by_event", ["event_id"])
    .index("by_issue", ["issue_id"])
    // `finance:search`: the whole history, not one month. Two indexes because a
    // search index has one search field; the query reads both and merges.
    .searchIndex("search_title", { searchField: "title", filterFields: ["home_id", "currency"] })
    .searchIndex("search_note", { searchField: "note", filterFields: ["home_id", "currency"] }),

  // A payment from one member to another, squaring up what the expenses say
  // they owe. Kept as its own table rather than as a negative expense: it moves
  // money without anything being *spent*, so it must never reach a category
  // total, a budget or the month's spend.
  settlements: defineTable({
    home_id: v.id("homes"),
    from_user: v.id("users"),
    to_user: v.id("users"),
    amount: v.number(),
    currency: v.string(),
    note: v.optional(v.string()),
    settled_at: v.number(),
    created_by: v.id("users"),
    /**
     * The receiver's "got it" (`finance:confirmSettlement`, or recorded by the
     * receiver themselves). A record, not a gate: an unconfirmed payment
     * moves the balances exactly as a confirmed one does.
     */
    confirmed_at: v.optional(v.number()),
    confirmed_by: v.optional(v.id("users")),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    // Payment history, newest first (`finance:listSettlements`), all
    // currencies or one.
    .index("by_home_settled", ["home_id", "settled_at"])
    .index("by_home_currency_settled", ["home_id", "currency", "settled_at"]),

  // The bills that come round again — rent, power, the streaming service nobody
  // admits to. A bill is a *schedule*, not a spend: paying one writes an
  // expense and rolls `due_date` forward, so the ledger records what happened
  // and the timeline records what is next.
  bills: defineTable({
    home_id: v.id("homes"),
    title: v.optional(v.string()),
    amount: v.number(),
    currency: v.string(),
    category: v.optional(financeCategory),
    cycle: v.union(
      v.literal("once"),
      v.literal("weekly"),
      v.literal("biweekly"),
      v.literal("monthly"),
      v.literal("quarterly"),
      v.literal("yearly"),
    ),
    /** Next payment due, epoch-ms. */
    due_date: v.number(),
    /** Whose job it is to actually pay it. Nobody's, by default. */
    responsible: v.optional(v.id("users")),
    /** Whether paying it splits equally across the household. */
    auto_split: v.optional(v.boolean()),
    /** Retired rather than deleted, so the expenses it produced keep their source. */
    is_archived: v.optional(v.boolean()),
    /**
     * Whole days before `due_date` to nudge the household, e.g. `[3, 1, 0]`.
     * At most three: a bill that pings four times is a bill people mute.
     */
    reminders: v.optional(v.array(v.number())),
    /**
     * Which nudges have already gone out, as `"<due_date>:<daysBefore>"` (plus
     * `"<due_date>:overdue"` for the one late nudge).
     *
     * Keyed by the due date on purpose: the sweep runs daily and would
     * otherwise send the same reminder every morning, and paying the bill moves
     * `due_date`, which retires every key belonging to the cycle just closed.
     */
    reminded: v.optional(v.array(v.string())),
    last_paid_at: v.optional(v.number()),
    /**
     * The day of the month a monthly, quarterly or yearly bill belongs to,
     * 1-31. A bill on the 31st is paid on the last day of a shorter month and
     * comes back to the 31st after it, instead of staying on the 28th for
     * ever. Absent on bills from before 2.1.0: `payBill` derives it once from
     * the due date it is paying, so those stop drifting from then on.
     */
    anchor_day: v.optional(v.number()),
    /**
     * The house's offset from UTC when the bill was written, in minutes east
     * (Türkiye is 180), the same convention as `events.tz_offset` and every
     * `tzOffsetMinutes`. Day arithmetic happens on the house's own calendar.
     * Absent: UTC, which is how every bill before it was rolled.
     */
    tz_offset: v.optional(v.number()),
    /**
     * The house's IANA zone ("Europe/Istanbul"), when the phone sent one. Wins
     * over `tz_offset`, so a bill due at 09:00 stays at 09:00 across daylight
     * saving. Absent: the fixed offset.
     */
    time_zone: v.optional(v.string()),
    /**
     * Who shares a paid bill, and how (2.1.0). Absent: equally across every
     * member, as before. Used by `payBill` only while `auto_split` is not
     * false, through the same `resolveSplits` an expense uses; people who
     * have left are dropped at payment time.
     */
    split_mode: v.optional(v.union(v.literal("equal"), v.literal("shares"))),
    /** For `equal`: who is in it. */
    split_participants: v.optional(v.array(v.id("users"))),
    /** For `shares`: the weights, as typed. */
    split_weights: v.optional(
      v.array(v.object({ user_id: v.id("users"), weight: v.number() })),
    ),
    /**
     * The expense the last payment wrote, and when the server wrote it: what
     * `payBill` answers a repeated payment with (`alreadyPaid`).
     */
    last_expense_id: v.optional(v.id("expenses")),
    last_pay_written_at: v.optional(v.number()),
    /** The `due_date` the last payment settled: what `expectedDue` is checked against. */
    last_paid_due: v.optional(v.number()),
    /**
     * Share each payment by the days of its cycle each person was not away
     * (`away`), on top of the split above (2.1.0, Plus). Absent: as before.
     */
    split_by_away: v.optional(v.boolean()),
    created_by: v.id("users"),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  }).index("by_home", ["home_id"])
    // For `finance:sweepReminders`, the daily cron. It has to consider every
    // household, so it is the one bill read that is not home-scoped — which
    // made it a scan of every bill in the deployment, growing with the number
    // of people using the app rather than with the work actually due. A bill
    // can only be nudged from `MAX_REMINDER_DAYS` before its date until it goes
    // overdue, so a range on the date is the whole working set.
    .index("by_due_date", ["due_date"]),

  // A monthly ceiling for one category. One row per home per category *and
  // currency* (2.1.0; before it, setting groceries in euros replaced the lira
  // one) — a budget is a standing intention, not a per-month document, so
  // changing it does not rewrite history.
  budgets: defineTable({
    home_id: v.id("homes"),
    category: financeCategory,
    /** Monthly limit, in minor units. */
    limit: v.number(),
    currency: v.string(),
    created_by: v.id("users"),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    .index("by_home_category", ["home_id", "category"]),

  // Documents on money (2.2.0, moneyFiles.ts): the invoice or contract on a
  // bill, a PDF receipt on an expense. One row per file. An expense's receipt
  // photos are not here: they stay in `expenses.receipts`, which builds before
  // 2.2.0 draw as pictures. Rows are deleted only through lib/moneyFiles.ts,
  // which frees the file with them.
  money_files: defineTable({
    home_id: v.id("homes"),
    parent: v.union(v.literal("expense"), v.literal("bill")),
    /** The bill's or expense's id. A string, so one index serves both. */
    parent_id: v.string(),
    file: v.id("_storage"),
    /** A small picture of it: the photo at 320 px, or a PDF's first page. */
    thumb: v.optional(v.id("_storage")),
    /** Decided by the server from the uploaded content type. */
    type: v.union(v.literal("image"), v.literal("pdf")),
    /** The file's own name, when it had one ("Lease 2026.pdf"). */
    name: v.optional(v.string()),
    /** Bytes, as storage counted them. */
    size: v.number(),
    /** A PDF's page count, as the phone read it. */
    pages: v.optional(v.number()),
    uploaded_by: v.id("users"),
    created: v.number(),
  })
    .index("by_parent", ["parent_id", "created"])
    .index("by_home_parent", ["home_id", "parent"])
    .index("by_file", ["file"]),

  // --- Calendar & Events -----------------------------------------------------
  //
  // One row is a *series*, not an appointment. A one-off event is a series of
  // one; "every other Tuesday" is a single row that the server expands into
  // concrete occurrences for whatever window the client is looking at. The
  // client never does recurrence arithmetic and never holds an event it is not
  // showing — the same reasoning that put `finance:summary` and `stats:forHome`
  // on the server.
  //
  // Times are absolute epoch-ms, unlike `meal_plans.date`. An event happens at
  // an instant; dinner happens on a day. `tz_offset` rides along so "the 14th
  // at 9am, monthly" keeps meaning the 14th at 9am rather than drifting by the
  // reader's zone (see `expand` in convex/events.ts).
  events: defineTable({
    home_id: v.id("homes"),
    title: v.optional(v.string()),
    notes: v.optional(v.string()),
    location: v.optional(v.string()),
    kind: v.optional(eventKind),
    /** First occurrence, epoch-ms. */
    starts_at: v.number(),
    /** End of the first occurrence. Every later one carries the same duration. */
    ends_at: v.number(),
    /**
     * An all-day event. `starts_at` is local midnight and `ends_at` local
     * midnight on the day after the last — so a one-day event is a 24h span,
     * and the UI never has to show a time that was never chosen.
     */
    is_all_day: v.optional(v.boolean()),
    /** Minutes east of UTC where the series was written. */
    tz_offset: v.optional(v.number()),
    recurrence: v.optional(recurrence),
    /**
     * The last instant this row can still produce an occurrence: the end of a
     * one-off, the recurrence's `until`, or `FOREVER`.
     *
     * Denormalised so that "what is on this month" is one index range rather
     * than a scan of every event the household has ever held. Without it the
     * only way to find a weekly series that started two years ago is to read
     * two years of rows and throw nearly all of them away.
     */
    series_end: v.number(),
    /**
     * Occurrence start times lifted out of the series — a cancelled Tuesday, or
     * one moved and re-saved as its own event. Kept on the series rather than
     * as tombstone rows: the expansion already walks this row, and a `Set`
     * lookup costs nothing.
     */
    exdates: v.optional(v.array(v.number())),
    /**
     * Somewhere to go for the thing itself — the ticket, the booking, the
     * listing. One field rather than a "tickets" sub-object: what a household
     * actually keeps is the link somebody sent in the chat.
     */
    url: v.optional(v.string()),

    // --- The plan --------------------------------------------------------
    //
    // An event is rarely just a time. A house party is a menu, a shop and a
    // bill; a concert is a ticket and a night out that costs something. These
    // three links are what turn the calendar from a list of dates into the
    // place the rest of the app is organised from — and each one points at the
    // module that already owns that data rather than copying it:
    //
    //   money    -> `expenses.event_id`      (the ledger stays the ledger)
    //   shopping -> `shopping_items.event_id` (the list stays the list)
    //   food     -> `recipe_ids` here         (recipes are read through)
    //
    // Nothing is denormalised except a title, and only where a group heading
    // has to survive the thing it names being deleted.
    //
    // The plan belongs to the *series*. For a one-off — which is what parties,
    // concerts and dinners are — that is exactly right. For "movie night, every
    // Friday" it reads as a standing plan: the snacks you always buy, the
    // budget for the season.

    /** What the household means to spend on it, in minor units. */
    budget: v.optional(v.number()),
    /** ISO 4217 for `budget`. Per-document, like every other amount in the app. */
    currency: v.optional(v.string()),
    /** The menu. Read through on the way out so no screen subscribes to recipes. */
    recipe_ids: v.optional(v.array(v.id("recipes"))),

    /** Who is expected. Members of this home, checked on write. */
    attendees: v.optional(v.array(v.id("users"))),
    /** Who has answered, and how. Per series — an RSVP to "every Tuesday" is one answer. */
    rsvps: v.optional(v.array(v.object({ user_id: v.id("users"), status: rsvpStatus }))),
    /**
     * Whole minutes before an occurrence to nudge the household, e.g.
     * `[1440, 30]`. At most three, like a bill's.
     */
    reminders: v.optional(v.array(v.number())),
    /**
     * Nudges already sent, as `"<occurrence_start>:<minutesBefore>"`.
     *
     * Keyed by the occurrence rather than the row, because one row is many
     * appointments — and pruned as it goes (see `markReminded` in
     * convex/events.ts), or a standing Tuesday would grow this array forever.
     */
    reminded: v.optional(v.array(v.string())),
    created_by: v.id("users"),
    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    .index("by_home_series_end", ["home_id", "series_end"])
    .index("by_series_end", ["series_end"]),

  // --- House problems --------------------------------------------------------
  //
  // Everything in a shared home that is broken, and what the household is doing
  // about it. One row is one fault, from the moment somebody notices it to the
  // moment it is fixed — or to the moment everyone agrees to live with it.
  //
  // It is deliberately not a task list. A chore is a thing to *do* and it is
  // finished when somebody does it; a problem is a thing that is *wrong*, it can
  // outlive several attempts to fix it, it costs money, it needs parts, and the
  // same one comes back. So it keeps its own state machine, its own history, and
  // links out to the modules that already own the work:
  //
  //   the chore     -> `tasks.issue_id`          (the task list stays the task list)
  //   the visit     -> `issues.event_id`         (the calendar stays the calendar)
  //   the parts     -> `shopping_items.issue_id` (the list stays the list)
  //   what it cost  -> `expenses.issue_id`       (the ledger stays the ledger)
  //
  // Nothing is copied across those links except a title, and only where a group
  // heading has to survive the thing it names being deleted.
  issues: defineTable({
    home_id: v.id("homes"),
    title: v.optional(v.string()),
    details: v.optional(v.string()),
    area: issueArea,
    category: issueCategory,
    severity: issueSeverity,
    status: issueStatus,

    /**
     * Whether this problem is still outstanding — `status` is neither `fixed`
     * nor `wontFix`.
     *
     * Denormalised, and the two indexes below are why. "What is still wrong"
     * is the question every screen in this module asks, and an index cannot
     * range over "any of five statuses" in one pass. Without it, the list read
     * every problem the household had ever had — including the fixed ones,
     * which only accumulate — and the daily sweep read every problem in the
     * deployment. Kept in step by `setStatus` in convex/issues.ts, which — with the two plan
     * mutations that move a problem along as a side effect — is all that ever
     * writes `status`.
     */
    is_open: v.boolean(),

    reported_by: v.id("users"),
    /** Whose job it is. Nobody's, by default. */
    assigned_to: v.optional(v.id("users")),

    /**
     * Pictures of the fault. Nothing explains a leak like a photo of it, and a
     * plumber asked over the phone will ask for one.
     *
     * `_storage` ids, resolved to URLs on the way out (see `photoUrls` in
     * convex/issues.ts) so no client ever holds a storage id it has to know
     * what to do with. Capped — see `MAX_PHOTOS`.
     */
    photos: v.optional(v.array(v.id("_storage"))),
    /// Board-sized copies of `photos`, one per entry and in the same order.
    ///
    /// A parallel array rather than a field on a photo object, because `photos`
    /// is already `v.array(v.id("_storage"))` in every deployed household and
    /// changing its shape would strand all of them. Optional for the same
    /// reason: a problem photographed before this existed has no thumbnail, and
    /// `byHome` falls back to the full picture for it.
    ///
    /// The invariant — same length, same order — is held by `attachPhotos` and
    /// `removePhoto` being the only things that write either one.
    photo_thumbs: v.optional(v.array(v.id("_storage"))),
    /**
     * Who attached each photo, parallel to `photos`: written only by
     * `create`, `attachPhotos` and `detachPhoto`, so the three arrays move
     * together. `null` for a photo attached before this existed, and absent
     * on a problem that has none — a report of such a photo names nobody,
     * rather than guessing the problem's reporter.
     */
    photo_uploaders: v.optional(v.array(v.union(v.id("users"), v.null()))),

    /** When it has to be sorted by, if anything makes it urgent. */
    due_by: v.optional(v.number()),
    /** Why it is stuck. Only meaningful while `status` is `blocked`. */
    blocked_reason: v.optional(v.string()),

    resolved_at: v.optional(v.number()),
    resolved_by: v.optional(v.id("users")),
    /** What actually fixed it, for the next time it happens. */
    resolution: v.optional(v.string()),

    /** What the household expects it to cost, in minor units. */
    cost_estimate: v.optional(v.number()),
    /** ISO 4217 for `cost_estimate`. Per-document, like every other amount. */
    currency: v.optional(v.string()),

    /** Who to call. A name and a number beats a memory of a name. */
    vendor_name: v.optional(v.string()),
    vendor_phone: v.optional(v.string()),
    vendor_url: v.optional(v.string()),
    /** Covered until. A broken appliance is a different problem under warranty. */
    warranty_until: v.optional(v.number()),

    /**
     * Everyone else who has hit this too.
     *
     * The cheapest useful signal in a shared house: one person reporting a cold
     * radiator is a maintenance note, three people reporting it is the heating.
     * It sorts the list and it is the only thing anybody has to do to agree.
     */
    me_too: v.optional(v.array(v.id("users"))),

    /** The chore made of it, if somebody made one. */
    task_id: v.optional(v.id("tasks")),
    /** The visit booked for it, if somebody booked one. */
    event_id: v.optional(v.id("events")),
    /**
     * The appliance or fixture it is about (`home_assets`, 2.1.0), which
     * gives the asset its repair history. A link, not an owner: deleting the
     * asset detaches it.
     */
    asset_id: v.optional(v.id("home_assets")),
    /** Who is coming to fix it (`home_contacts`, 2.1.0). A link, like the asset. */
    contact_id: v.optional(v.id("home_contacts")),

    /**
     * When anything last happened here — a comment, a status move, a part
     * added. Not `updated`, which every incidental patch bumps.
     *
     * This is what "nobody has touched this in a fortnight" is measured
     * against, and it is half of the index the daily sweep reads.
     */
    last_activity_at: v.number(),
    /**
     * Nudges already sent, as `"<due_by>:overdue"` and
     * `"<last_activity_at>:stale"`.
     *
     * Keyed by the thing that caused them, exactly as a bill's are keyed by its
     * due date: any activity moves `last_activity_at`, which retires the stale
     * key and lets the next quiet stretch nudge once on its own account. A
     * reminder that repeats every morning is a reminder people turn off.
     */
    reminded: v.optional(v.array(v.string())),

    created: v.optional(v.number()),
    updated: v.optional(v.number()),
  })
    .index("by_home", ["home_id"])
    // "What is still wrong here" — the read behind the whole module. See
    // `is_open` above for why this is a boolean rather than a status range.
    .index("by_home_open", ["home_id", "is_open"])
    // For the daily sweep, which has to consider every household and so is the
    // one issue read that is not home-scoped. Bounded on both ends by the
    // activity range: a problem is only worth nudging about between a few days
    // and a few weeks of silence.
    .index("by_open_activity", ["is_open", "last_activity_at"])
    // An asset's repair history, and detaching on its delete.
    .index("by_asset", ["asset_id"])
    // Detaching a contact on its delete.
    .index("by_contact", ["contact_id"]),

  // A problem's history: what people said, and what the app watched happen.
  //
  // Its own table rather than an array on the issue, for the reason every
  // append-only list in this schema is: a comment is a write, and a write to an
  // array field rewrites — and re-publishes — the whole document, so a busy
  // problem would push its photos and its vendor details to every subscriber
  // every time somebody typed a line.
  issue_comments: defineTable({
    issue_id: v.id("issues"),
    /**
     * Carried as well as `issue_id`, so `cascadeDeleteHome` can find a
     * household's entries by index instead of walking every problem it ever
     * had to collect the children of each.
     */
    home_id: v.id("homes"),
    /** Absent for an entry the app wrote rather than a person. */
    author_id: v.optional(v.id("users")),
    kind: issueEntryKind,
    body: v.optional(v.string()),
    /** Both ends of a status move, so the timeline reads as a sentence. */
    from_status: v.optional(issueStatus),
    to_status: v.optional(issueStatus),
    /**
     * Pictures on a comment (2.1.0): the "after" photo, the plumber's note.
     * The same pair as `issues.photos` / `photo_thumbs`: parallel arrays,
     * claimed by the house, freed through `discardFile` when the comment,
     * the problem or the house goes. The author is the uploader.
     */
    photos: v.optional(v.array(v.id("_storage"))),
    photo_thumbs: v.optional(v.array(v.id("_storage"))),
    /**
     * On an "Assigned to …" system entry (2.1.0): who, so the landlord page
     * (issueShares.ts) can show a first name instead of the stored full one.
     */
    assignee_id: v.optional(v.id("users")),
    created: v.number(),
  })
    .index("by_issue", ["issue_id"])
    .index("by_home", ["home_id"]),

  // --- The inbox -------------------------------------------------------------
  //
  // Two feeds behind one bell, and they are deliberately not one table.
  //
  // `home_activity` is what the *household* did: somebody added milk, somebody
  // paid the internet bill, somebody said the radiator is cold again. It is
  // per-home, it is high volume, it is disposable, and every row of it already
  // existed as a push notification that vanished the moment it was swiped away.
  // `app_updates` is what the *app* did: a release, a fix, a note from whoever
  // builds this. It is global, it is low volume, it is written by hand, and it
  // is worth keeping forever.
  //
  // Same button, opposite lifecycles — which is why merging them would mean a
  // retention sweep that has to know not to delete half its own table, and a
  // per-home index over rows that belong to no home.

  /**
   * One row per thing that happened in a household.
   *
   * Written by `inbox.record`, which `push.notifyHome` and `push.notifyUsers`
   * call on the way past — so every one of the thirty-odd places in this
   * backend that already notifies a household lands in the feed without
   * knowing the feed exists, and a new one cannot forget to. The alternative
   * was a second call beside each of those, which is thirty chances to write
   * the notification and not the record.
   *
   * Recorded even when APNs is unconfigured or the push is dropped: the feed is
   * the durable half. A notification is a tap on the shoulder that may or may
   * not arrive; this is the thing you scroll back through on Sunday.
   */
  home_activity: defineTable({
    home_id: v.id("homes"),
    /**
     * Which part of the app it came from — `tasks`, `shopping`, `finance`…
     *
     * A free string rather than a union, and deliberately so. It is the same
     * value `push` routes a tap by, it is supplied by twelve modules, and a
     * validator here would mean that adding a thirteenth category to a push
     * call makes the *recording* throw — turning a cosmetic omission into a
     * failed notification. The client decodes it leniently and falls back to
     * `other`, which is what every other enum in this app does for the same
     * reason.
     */
    category: v.string(),
    title: v.string(),
    body: v.string(),
    /** Who did it. Absent for something the app noticed by itself — a sweep. */
    actor: v.optional(v.id("users")),
    /**
     * The actor's name as it stood when this happened.
     *
     * Denormalised for the reason `shopping_items.issue_title` is: the feed is
     * read a page at a time and resolving a name per row is a read per row.
     * The face is *not* stored alongside it — `Avatar(initials:seed:)` resolves
     * the photo from `AvatarDirectory` off the user id, so a row carrying an id
     * and a name draws a photograph without being told about one.
     */
    actor_name: v.optional(v.string()),
    /**
     * Exactly who may see it. Absent means the whole household.
     *
     * Present only for the handful of notifications that are already addressed
     * rather than broadcast — a direct message, a repair handed to one person.
     * Those go out through `push.notifyUsers`, and a household feed that
     * repeated them to everybody would leak the existence of a private chat to
     * the people not in it.
     */
    audience: v.optional(v.array(v.id("users"))),
    /**
     * Epoch-ms, and **unique within a home** — `inbox.record` nudges a
     * collision forward by a millisecond before inserting.
     *
     * That uniqueness is load-bearing. The feed pages by `created` with a
     * strict `<` cursor, which is the cheapest correct cursor there is *only*
     * while no two rows share a value: two rows on the same millisecond
     * straddling a page boundary would drop one of them silently, and a
     * notification you never see is the one failure this table exists to
     * prevent.
     */
    created: v.number(),
  })
    // For `cascadeDeleteHome`, which deletes by this name on every table.
    .index("by_home", ["home_id"])
    // The feed, and the unread count: one descending range per page.
    .index("by_home_created", ["home_id", "created"])
    // The category filter. A range, not a `filter` — the chips are read as
    // often as the unfiltered feed, and filtering would walk every row the
    // household has ever produced to show the four about money.
    .index("by_home_category_created", ["home_id", "category", "created"])
    // For the nightly retention sweep, which is the one activity read that is
    // not home-scoped.
    .index("by_created", ["created"]),

  /**
   * How far each person has read their household's feed.
   *
   * A watermark rather than a flag per row: a household of four that reads a
   * hundred notifications a week would otherwise write four hundred rows a week
   * to record that nothing happened. Anything newer than `read_at` is unread,
   * which is one number, one patch, and a count that is an index range.
   */
  activity_reads: defineTable({
    user_id: v.id("users"),
    home_id: v.id("homes"),
    /** Epoch-ms of the newest row this person has seen. */
    read_at: v.number(),
  })
    .index("by_user_home", ["user_id", "home_id"])
    .index("by_home", ["home_id"]),

  /**
   * The app's own changelog, written from the in-app admin panel.
   *
   * Global rather than per-home: a release happens to everybody. Not pushed,
   * ever — a household agreed to hear about the heating, not about a typo fix,
   * and an app that pushes its own release notes is an app people mute.
   */
  app_updates: defineTable({
    /**
     * The app version this ships in — "1.9.0" — and the **gate the client
     * reads**, not a decoration.
     *
     * Deploying the backend is not the same event as a build reaching a phone,
     * and it never will be: the entry for 1.9.0 is published the moment the
     * work lands, while the households reading it are on 1.8.1, 1.7 and
     * whatever Apple has not finished reviewing. So the note carries the
     * version it belongs to and every client decides for itself whether that
     * version is *here yet* — at or below its own, and the feature is
     * something it has; above, and the entry draws as "coming soon" instead of
     * promising a button that is not in this build.
     *
     * Absent means "always available": an announcement is not tied to a
     * release and a note about the service is true on every build.
     *
     * Compared semantically, not as text — see `AppVersion` in
     * Core/Models/AppVersion.swift. "1.10.0" is above "1.9.0" and a string
     * comparison says the opposite.
     */
    version: v.optional(v.string()),
    /**
     * A stable key for this entry, so publishing is idempotent.
     *
     * The changelog is written from a file in the repo and synced by
     * `syncChangelog`, which runs on every deploy. Without a key, a sync is an
     * insert and every deploy files the release notes again; with one it is an
     * upsert, and a typo fixed in a note six weeks old updates that note rather
     * than announcing it a second time.
     *
     * By convention `"<version>-<short-slug>"`, e.g. `"1.9.0-inbox"`. Absent
     * only for an entry written by hand in the admin panel, which has a human
     * deciding when to press save.
     */
    slug: v.optional(v.string()),
    kind: updateKind,
    title: v.string(),
    body: v.string(),
    /** Short bullets, drawn as a list under the body. */
    highlights: v.optional(v.array(v.string())),
    /**
     * The same note in the app's other languages.
     *
     * The fields above are the **base text and the fallback**, written in
     * English; this is what a reader sees instead when the app is in a language
     * that is present here. Written this way round rather than making every
     * field a map because the base has to exist — a release note with no
     * translations must still read correctly, and a note whose Turkish was
     * forgotten should fall back to English rather than to nothing.
     *
     * An array rather than a keyed object so the language is a field that can
     * be validated like any other, and so the order in the file is the order a
     * person wrote them in.
     */
    translations: v.optional(
      v.array(
        v.object({
          /** A language code matching `AppLanguage` in Swift: "tr". */
          language: v.string(),
          title: v.string(),
          body: v.string(),
          highlights: v.optional(v.array(v.string())),
        }),
      ),
    ),
    /** Floats to the top of the feed until it is unpinned. */
    pinned: v.optional(v.boolean()),
    /**
     * When it went live. **Absent while it is a draft**, which is what keeps a
     * half-written release note off everybody's phone.
     *
     * Also the sort key and the unread watermark, so a draft is invisible to
     * the feed by construction rather than by a `filter` somebody has to
     * remember: an absent value sorts before every number in a Convex index,
     * so a range from any real timestamp excludes every draft there is.
     */
    published_at: v.optional(v.number()),
    author: v.id("users"),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_published", ["published_at"])
    // The admin list, which shows drafts and published notes together in the
    // order they were written.
    .index("by_created", ["created"])
    // The upsert key `syncChangelog` reads.
    .index("by_slug", ["slug"]),

  /**
   * What the App Store is currently serving, as iTunes last reported it.
   *
   * A singleton, and cached, because the question "is there a newer version"
   * is asked by a person pressing a button and answered by somebody else's
   * public endpoint. Without a cache, a household of four tapping it out of
   * curiosity is four requests to Apple for a value that changes when a build
   * is approved — which is to say, rarely.
   *
   * Server-side rather than in the app for the reason every third-party call
   * in this backend is: the app talks to this deployment and this deployment
   * talks to the world. iTunes Lookup needs no key, so this one is about
   * having a single place to cache and a single place to change, not about
   * secrets.
   */
  release_checks: defineTable({
    /**
     * "ios" for the App Store, "testflight" for what testers have. One row
     * each, reached by index.
     */
    platform: v.string(),
    /** `nil` when the app is not on the store yet, which is not an error. */
    store_version: v.optional(v.string()),
    /** Where to send somebody who wants the update. */
    store_url: v.optional(v.string()),
    checked_at: v.number(),
  }).index("by_platform", ["platform"]),

  /** The same watermark as `activity_reads`, for the changelog. */
  update_reads: defineTable({
    user_id: v.id("users"),
    read_at: v.number(),
  }).index("by_user", ["user_id"]),

  // --- Nestie, the household companion --------------------------------------
  //
  // A plant or a pet the house grows from what it already does. Shared by the
  // house: one jar, one scene, one album, whoever's phone is looking. The rules
  // live in convex/lib/companion.ts and the catalog in lib/companionData.ts,
  // which is generated from the app's own Swift so the two cannot price a thing
  // differently. Docs/Companion/HANDOFF.md, step 2, is the design.

  /**
   * One per home: the jar, what it bought, the scene, the days it keeps.
   *
   * The jar's two balances are denormalised from `jar_ledger` and written in
   * the same transaction as every ledger row (`moveJar`), so the number on the
   * card and the list under it cannot disagree.
   */
  companion_homes: defineTable({
    home_id: v.id("homes"),
    /** Progress, earned by growing and never sold. Can be spent with Sparkles making up the rest. */
    leaves: v.number(),
    /** What people buy, plus a pinch earned at stages and graduations. Below zero only after a refund. */
    sparkles: v.number(),
    /** Whether the house has had its welcome gift. Once per house, ever. */
    welcomed: v.boolean(),
    /** Everyday decorations the jar bought (`DecorItem` ids), plus the watering can. Bounded by the catalog. */
    owned_decor: v.array(v.string()),
    /** Species bought, alone or in a pack. Bounded by the catalog. */
    owned_species: v.array(v.string()),
    /** What sits where. Spots are `SceneLayout`'s; the tree holds up to four. */
    layout: v.object({
      above: v.optional(v.string()),
      sky: v.optional(v.string()),
      weather: v.optional(v.string()),
      tree: v.array(v.string()),
      wearing: v.optional(v.string()),
      pot: v.optional(v.string()),
      left: v.optional(v.string()),
      right: v.optional(v.string()),
      ground: v.optional(v.string()),
    }),
    /** The holidays this house keeps. Absent means its region's defaults; empty means none. */
    holidays: v.optional(v.array(v.string())),
    /** Two-letter region: the default holidays, and which way round the seasons go. */
    region: v.optional(v.string()),
    /** Minutes east of UTC, as `events.tz_offset`: where the house's days begin. */
    tz_offset: v.optional(v.number()),
    /** The one growing now. Absent before the first and between a graduation and the next. */
    current_id: v.optional(v.id("companions")),
    /**
     * How many the house has grown all the way, and which species. Denormalised
     * from the album so a reward check ("grow two", "grow them all") is a field
     * read rather than an album read. The set is bounded by the catalog.
     */
    album_count: v.number(),
    grown_species: v.optional(v.array(v.string())),
    /**
     * The colourways grown all the way after the finale, `"<species>:<colour>"`
     * with the colour 1–3. Bounded by the catalog (species × 3). Absent means
     * none; the original colour of a species is `grown_species`.
     */
    grown_colours: v.optional(v.array(v.string())),
    /**
     * When the house first had every `freeToHave` species in `grown_species`:
     * written once, by the graduation that completed it. Absent for a house
     * that completed it before this field existed (or through an import) —
     * that house has still reached the finale (`grownAllFree`), it just has
     * no moment to replay.
     */
    finale_at: v.optional(v.number()),
    /**
     * The most Leaves any phone's MVP file has brought. An import is credited
     * only what it brings above this, so imports add up to the largest one
     * whatever their order and whatever was spent in between.
     */
    import_max_leaves: v.optional(v.number()),
    /**
     * Unused: imports bring no Sparkles. Reserved, should Sparkles ever be
     * imported under the same high-water rule; nothing writes or reads it.
     */
    import_max_sparkles: v.optional(v.number()),
    /** When `setPlace` last moved the offset: at most once a day. */
    place_set_at: v.optional(v.number()),
    /**
     * When `setPlace` last moved the region: at most once in 30 days, so the
     * hemisphere can't be flipped to bring a season's species round early.
     */
    region_set_at: v.optional(v.number()),
    /**
     * Nestie's pushes in the last 7 house days, one row each: what the cap
     * reads (`mayNudge`, lib/companionVote.ts). Written with the push, and
     * pruned to the week on every write.
     */
    notes_sent: v.optional(v.array(v.object({ day: v.string(), key: v.string() }))),
    created: v.number(),
    updated: v.number(),
  }).index("by_home", ["home_id"]),

  /**
   * Every companion a house has had: the one growing, and the album.
   *
   * `points` is denormalised from `companion_days` — moved by the difference
   * whenever a day is recounted — so the card's growth is a field, not a sum.
   */
  companions: defineTable({
    home_id: v.id("homes"),
    /** The album card's identity (`Graduate.id` is a UUID on the phone). Kept from an import. */
    uuid: v.string(),
    species: v.string(),
    /** Seeds the drawing: `<homeId>-<album count when it arrived>`, as the app has always made it. */
    seed: v.string(),
    started_at: v.number(),
    /** `released` is one swapped for another before it graduated: never in the album. */
    status: v.union(v.literal("growing"), v.literal("graduated"), v.literal("released")),
    graduated_at: v.optional(v.number()),
    points: v.number(),
    /** The highest stage already paid into the jar, so a stage pays once even if points dip. */
    paid_stage: v.number(),
    last_care_at: v.optional(v.number()),
    /**
     * The house's offset when this one arrived. Its days are counted in this
     * for its whole life, so moving the house's offset can't add days under
     * a companion that is growing.
     */
    tz_offset: v.optional(v.number()),
    /** `import` came from one phone's MVP file; only such a one may be swapped by a later import. */
    origin: v.union(v.literal("server"), v.literal("import")),
    created: v.number(),
    /**
     * Set by `companion:wake` when the six-day floor passes. Every companion
     * gets exactly one wake, scheduled at its start (`start`, or `importLocal`
     * when it creates one or moves its start; `scheduleMissingWakes` for those
     * growing before the wake existed). The rule is the clock (`readiness`);
     * this write only exists so every card's `forHome` read runs again at
     * that moment, since a query does not re-run on time passing alone.
     */
    of_age_at: v.optional(v.number()),
    /** The `requestId` of the `start` that made this one: a retry with it is answered, not repeated. */
    start_request: v.optional(v.string()),
    /** The one that `start` graduated just before making this one, so a retry can say so again. */
    follows: v.optional(v.id("companions")),
    /**
     * A seed: started by the server the moment its predecessor graduated in a
     * house of two or more, so nothing done while the house votes is lost.
     * `species` is the vote's first option until the house chooses; then this
     * is cleared and `chosen_at` set. A seed is never ready (`readiness`).
     */
    undecided: v.optional(v.boolean()),
    /** When a seed's species was chosen, by the vote or by somebody picking. */
    chosen_at: v.optional(v.number()),
    /** The vote this seed is waiting on (`companion_votes`). */
    vote_id: v.optional(v.id("companion_votes")),
    /**
     * Notifications already sent about this one, each once: `ready` (all grown
     * up), and on a seed `vote` (the vote opened) and `arrived` (it was
     * chosen). Written in the same mutation that schedules the push.
     */
    notified: v.optional(v.array(v.string())),
    /**
     * The colourway, an integer 1–3, chosen by whoever started it after the
     * house's finale (`start`'s `colour`). Absent is the original colour.
     */
    colour: v.optional(v.number()),
    /**
     * Who has not seen this one's graduation yet: the house's other members
     * at the moment it graduated (the one who graduated it saw it). Each is
     * taken off by `companion:celebrated` once their phone has played it.
     * Bounded by the house's size. Absent on graduations from before it
     * existed, which nobody is shown late.
     */
    uncelebrated: v.optional(v.array(v.id("users"))),
    /**
     * The last time each of the three acts was done, and by whom: how fresh a
     * wish looks. At most one entry per act. Never read by growth.
     */
    care_acts: v.optional(
      v.array(
        v.object({
          act: v.union(v.literal("nourish"), v.literal("delight"), v.literal("cuddle")),
          at: v.number(),
          user_id: v.id("users"),
        }),
      ),
    ),
    /** What the house calls this one (`companion:rename`), kept on its album card. Absent: no name. */
    name: v.optional(v.string()),
  })
    // The album: `eq(status, "graduated")`, newest first.
    .index("by_home_status_graduated", ["home_id", "status", "graduated_at"])
    // An import's album cards, so the same card never lands twice.
    .index("by_home_uuid", ["home_id", "uuid"])
    // Every house growing one, for the hourly event sweep.
    .index("by_status", ["status", "started_at"]),

  /**
   * Choosing the next one together: one row per vote, opened by the server in
   * the write that graduates a companion in a house of two or more.
   *
   * The ballot itself is an ordinary `generic` poll (`poll_id`, its
   * `poll_items` and `poll_votes`), so the swipe deck and `polls:vote` work on
   * it unchanged and every shipped build — which lists only `movie` and
   * `recipe` rounds — never shows it. This row is what makes that poll
   * Nestie's: the options the server chose, the seed waiting on it, the
   * deadline, and how it ended. `polls:create` can make a `generic` poll too,
   * but never one of these.
   */
  companion_votes: defineTable({
    home_id: v.id("homes"),
    poll_id: v.id("polls"),
    /** The seed growing while the house decides; the winner is applied to it. */
    companion_id: v.id("companions"),
    /** The one that graduated and opened this vote. */
    after_id: v.optional(v.id("companions")),
    /** Species ids, in the server's order: the tie-break after "not grown yet". */
    options: v.array(v.string()),
    status: v.union(v.literal("open"), v.literal("closed")),
    opened_at: v.number(),
    closes_at: v.number(),
    closed_at: v.optional(v.number()),
    /**
     * How it ended: `everyone` answered every option, the `deadline` came,
     * somebody `decided` on the votes so far, or somebody `picked` before
     * anybody else had voted. `moved` is a seed that stopped being the house's
     * (the house was deleted under it, say).
     */
    how: v.optional(
      v.union(
        v.literal("everyone"),
        v.literal("deadline"),
        v.literal("decided"),
        v.literal("picked"),
        v.literal("moved"),
      ),
    ),
    /** The species chosen. Absent on a vote that ended with no yes at all. */
    winner: v.optional(v.string()),
    closed_by: v.optional(v.id("users")),
  })
    .index("by_poll", ["poll_id"])
    .index("by_home_opened", ["home_id", "opened_at"]),

  /**
   * The growth ledger: one row per credited thing.
   *
   * Keyed per thing (`task:<id>`, `meal:<date>`, `fix:<id>`, `poll:<id>`,
   * `event:<id>:<start>`, `care:<companion>:<user>:<day>`; purchases
   * `shop:<id>:<at>`, one per trip) and unique per companion, so ticking a box
   * twice or a reconcile running twice can never count a thing twice. A row
   * belongs to the companion it was credited to for good: a graduate's rows
   * are its history, and nothing moves or recounts them.
   */
  companion_growth: defineTable({
    home_id: v.id("homes"),
    companion_id: v.id("companions"),
    key: v.string(),
    kind: v.union(
      v.literal("chore"),
      v.literal("purchase"),
      v.literal("dinner"),
      v.literal("event"),
      v.literal("fix"),
      v.literal("movie"),
      v.literal("care"),
    ),
    /** The house's day it counts on, `YYYY-MM-DD`. */
    day: v.string(),
    at: v.number(),
    /** Who did it. Absent when the app can't say. */
    user_id: v.optional(v.id("users")),
    /** Its weight before the day's rules (repeats, per-person halving, caps). */
    weight: v.number(),
    /** For chores: the title, normalised, to spot the same chore twice in a day. */
    title_key: v.optional(v.string()),
    /** Care rows only: which acts this person did that day, each once. Growth never reads it. */
    acts: v.optional(v.array(v.union(v.literal("nourish"), v.literal("delight"), v.literal("cuddle")))),
  })
    .index("by_companion_key", ["companion_id", "key"])
    // Recounting one day.
    .index("by_companion_day", ["companion_id", "day"])
    // The newest few, for the mood.
    .index("by_companion_at", ["companion_id", "at"])
    // One person's care days, for "cared today".
    .index("by_companion_kind_user", ["companion_id", "kind", "user_id", "day"])
    .index("by_home", ["home_id"]),

  /**
   * One row per day a companion had anything credited: the day's tally, the
   * rest bank across it, and what it grew. Recounted from the ledger when one
   * of its rows changes, then the bank is carried forward to the days after.
   */
  companion_days: defineTable({
    home_id: v.id("homes"),
    companion_id: v.id("companions"),
    day: v.string(),
    raw: v.number(),
    carers: v.number(),
    /** Banked rest paid into this day. */
    paid: v.number(),
    /** The bank carried out of it. */
    bank_out: v.number(),
    growth: v.number(),
    /** How many lived in the house when the day was first counted; recounts keep it. */
    members: v.optional(v.number()),
  })
    .index("by_companion_day", ["companion_id", "day"])
    .index("by_home", ["home_id"]),

  /**
   * Everything that ever went in or out of a house's jar, and who did it.
   *
   * `key` is unique within a home and is the idempotency of every move:
   * `welcome`, `stage:<album slot>:<stage>`, `graduation:<album slot>` (the
   * slot is `album_count` when paid, so swapping companions never pays twice),
   * `buy:<requestId>`, `import:<userId>`, `topup:<transactionId>` for a
   * verified App Store top-up and `refund:<transactionId>` for its refund
   * (non-Production environments carry their name: `topup:Sandbox:<id>`, see
   * lib/jar.ts). Amounts are signed deltas.
   */
  jar_ledger: defineTable({
    home_id: v.id("homes"),
    key: v.string(),
    kind: v.union(
      v.literal("welcome"),
      v.literal("stage"),
      v.literal("graduation"),
      v.literal("buy"),
      v.literal("import"),
      v.literal("topUp"),
      v.literal("refund"),
    ),
    leaves: v.number(),
    sparkles: v.number(),
    user_id: v.optional(v.id("users")),
    /** What was bought: `decor:<id>`, `species:<id>` or `pack:<id>`. */
    item: v.optional(v.string()),
    /** For a purchase: the Leaves its Sparkles made up, so a replay says so too. */
    made_up: v.optional(v.number()),
    companion_id: v.optional(v.id("companions")),
    created: v.number(),
  })
    .index("by_home_key", ["home_id", "key"])
    // The jar's feed: who added and who spent, newest first. Also the purge's.
    .index("by_home_created", ["home_id", "created"])
    // "This house's top-ups" and "its refunds". Nothing reads it yet: the
    // deployment-wide record of a purchase is `jar_purchases`.
    .index("by_home_kind", ["home_id", "kind"]),

  /**
   * Every App Store transaction the server has ruled on, once per transaction
   * across the whole deployment (`jar:topUp`, convex/jarStore.ts).
   *
   * This, not the ledger, is what makes a top-up idempotent: the ledger's key
   * is unique only within a home, and a transaction must credit one home,
   * once, whichever house a phone sends it to. So these rows outlive the house
   * they credited — `companion:purgeHome` never touches them — or a deleted
   * house's receipts could be spent again in another.
   *
   * A row with no `credited_at` is a tombstone: Apple said it was refunded or
   * revoked before any jar was credited, and it never will be.
   */
  jar_purchases: defineTable({
    transaction_id: v.string(),
    original_transaction_id: v.string(),
    product_id: v.string(),
    /** What the transaction is worth, from lib/jar.ts's table, at the time. */
    sparkles: v.number(),
    /** The house credited. Absent on a tombstone written from a notification. */
    home_id: v.optional(v.id("homes")),
    /** Whose phone sent it. Absent on a tombstone written from a notification. */
    user_id: v.optional(v.id("users")),
    environment: v.union(v.literal("Production"), v.literal("Sandbox"), v.literal("Xcode")),
    purchased_at: v.number(),
    credited_at: v.optional(v.number()),
    revoked_at: v.optional(v.number()),
    created: v.number(),
  })
    // Apple's ids are per environment (Xcode starts at 0 on every Mac), so the
    // identity is the pair.
    .index("by_transaction_environment", ["transaction_id", "environment"])
    // What one environment credited, newest first (`jarStore:credited`):
    // listing a Sandbox round after TestFlight or App Review.
    .index("by_environment_credited", ["environment", "credited_at"]),

  // --- Household Pro ---------------------------------------------------------
  //
  // One row per person, mirroring what RevenueCat says about their `pro`
  // entitlement. A house is Pro while ANY current member has a row that has
  // not expired (lib/pro.ts) — Apple sells to one Apple ID, the data belongs to
  // a house, and one subscription covering everyone is the point. No plan
  // field on the home: if the payer leaves, Pro leaves with them and there is
  // nothing stale to clean up.
  //
  // Written only by `pro:refresh` and `pro:sweep` (convex/pro.ts), from
  // RevenueCat's answer, never from anything a phone says. A person with no
  // entitlement at all has no row.
  // Reports, blocks and the moderation queue (convex/moderation.ts,
  // lib/moderation.ts). App Store guideline 1.2: anybody who can see a
  // message, a problem photo or a face can report it, and block a person.
  //
  // A report is a record of what was seen, not a pointer to it: `snapshot` is
  // copied at report time, so deleting the message does not delete the
  // evidence, and the file behind a reported photo is held (`report_holds`)
  // until the report is resolved.
  reports: defineTable({
    reporter_id: v.id("users"),
    home_id: v.id("homes"),
    kind: v.union(
      v.literal("message"),
      v.literal("issuePhoto"),
      v.literal("avatar"),
      v.literal("calendarItem"),
      // A photo on a problem's comment (2.1.0), keyed on its storage id.
      v.literal("issueCommentPhoto"),
      // A receipt photo on an expense (2.1.0), keyed on its storage id.
      v.literal("expenseReceipt"),
      v.literal("expenseComment"),
      // A photo of something the house owns (assets.ts, 2.1.0), by storage id.
      v.literal("assetPhoto"),
      // A document on a bill or an expense (moneyFiles.ts, 2.2.0), by storage id.
      v.literal("moneyFile"),
    ),
    /**
     * What the report is about: the message id, or the storage id of the
     * problem photo or of the face (the face's owner is `target_user_id`).
     */
    target_id: v.string(),
    /** Whose content it is, as far as the server knows. */
    target_user_id: v.optional(v.id("users")),
    reason: v.union(
      v.literal("abuse"),
      v.literal("harassment"),
      v.literal("sexual"),
      v.literal("spam"),
      v.literal("other"),
    ),
    note: v.optional(v.string()),
    snapshot: v.object({
      text: v.optional(v.string()),
      conversation_id: v.optional(v.id("conversations")),
      message_type: v.optional(v.string()),
      sent_at: v.optional(v.number()),
      /** A message's attachment, a problem photo, or the face itself. */
      storage_id: v.optional(v.id("_storage")),
      /** A problem photo's board-sized copy, when it is a different file. */
      thumb_id: v.optional(v.id("_storage")),
      issue_id: v.optional(v.id("issues")),
      issue_title: v.optional(v.string()),
      /** The comment an `issueCommentPhoto` is on. */
      comment_id: v.optional(v.id("issue_comments")),
      /** The expense an `expenseReceipt` is on, and its title then. */
      expense_id: v.optional(v.id("expenses")),
      expense_title: v.optional(v.string()),
      /** The asset an `assetPhoto` is on, and its name then. */
      asset_id: v.optional(v.id("home_assets")),
      asset_name: v.optional(v.string()),
      user_name: v.optional(v.string()),
      /**
       * A shared calendar item (`calendarItem`): what the reporter could see
       * of it. Its title, when the calendar shared details, is `text`.
       */
      location: v.optional(v.string()),
      calendar_key: v.optional(v.string()),
      calendar_name: v.optional(v.string()),
      starts_at: v.optional(v.number()),
      ends_at: v.optional(v.number()),
    }),
    status: v.union(v.literal("open"), v.literal("dismissed"), v.literal("actioned")),
    created: v.number(),
    resolved_by: v.optional(v.id("users")),
    resolved_at: v.optional(v.number()),
    action: v.optional(
      v.union(
        v.literal("deleted"),
        v.literal("removedFromHome"),
        v.literal("suspended"),
        v.literal("none"),
      ),
    ),
    /** When `moderation:nudgeStale` reminded the moderators, once. */
    nudged_at: v.optional(v.number()),
  })
    // The queue: open reports, newest first.
    .index("by_status_created", ["status", "created"])
    // The stale nudge: open, never nudged, older than twelve hours.
    .index("by_status_nudged_created", ["status", "nudged_at", "created"])
    // Dedupe: one open report per person per thing.
    .index("by_reporter_kind_target", ["reporter_id", "kind", "target_id"])
    // The daily cap.
    .index("by_reporter_created", ["reporter_id", "created"])
    // Deleting a thing settles every open report about it, whoever filed it.
    .index("by_kind_target_status", ["kind", "target_id", "status"])
    // Taking somebody out of a home answers every open report about them there.
    .index("by_target_user_home_status", ["target_user_id", "home_id", "status"])
    // Retention: settled reports go a year after `resolved_at`
    // (`moderation:sweepReports`). Open reports are never in its range.
    .index("by_status_resolved", ["status", "resolved_at"]),

  // A file a report still needs. Every path that deletes a stored file asks
  // first (`discardFile`, lib/moderation.ts); a held file is marked
  // `deferred_delete` instead, and goes when its last report is resolved.
  report_holds: defineTable({
    report_id: v.id("reports"),
    storage_id: v.id("_storage"),
    deferred_delete: v.optional(v.boolean()),
  })
    .index("by_storage", ["storage_id"])
    .index("by_report", ["report_id"]),

  // Who a stored file belongs to (lib/files.ts). Written on a file's first
  // attach — the house it was attached in, or for an avatar the person — and
  // every later attach must match, so a storage id read off a signed URL
  // cannot be attached, and then deleted, by another house. Not a reference:
  // `storage:reapReport` ignores it, and it goes with its file.
  file_claims: defineTable({
    storage_id: v.id("_storage"),
    home_id: v.optional(v.id("homes")),
    user_id: v.id("users"),
    kind: v.string(),
    created: v.number(),
  }).index("by_storage", ["storage_id"]),

  // What one person has reported and so no longer sees. Per person: the rest
  // of the house sees it until a moderator decides. `conversation_id` is set
  // for a message so a thread's read needs only that thread's hides.
  hidden_content: defineTable({
    user_id: v.id("users"),
    kind: v.union(
      v.literal("message"),
      v.literal("issuePhoto"),
      v.literal("avatar"),
      v.literal("calendarItem"),
      // A comment on an expense (2.1.0). Never listed by `hiddenByMe`, which old builds
      // decode strictly: `expenseComments:list` drops these on the server.
      v.literal("expenseComment"),
    ),
    target_id: v.string(),
    conversation_id: v.optional(v.id("conversations")),
    created: v.number(),
  })
    .index("by_user_kind_target", ["user_id", "kind", "target_id"])
    .index("by_user_conversation", ["user_id", "conversation_id"]),

  // One person blocking another. Read both ways: the blocker's reads drop the
  // blocked person's messages, and a push from the blocked person skips the
  // blocker.
  blocks: defineTable({
    blocker_id: v.id("users"),
    blocked_id: v.id("users"),
    created: v.number(),
  })
    .index("by_blocker_blocked", ["blocker_id", "blocked_id"])
    .index("by_blocked", ["blocked_id"]),

  // Calendars a person shares with one home (convex/calendarShare.ts).
  //
  // One row per person and home: which of their own calendars (an opaque key
  // the phone makes, the name they see, a colour) and how much of each,
  // `busy` (times only) or `details` (title and location too). Only its owner
  // reads it; housemates see it joined onto `shared_busy` rows.
  calendar_shares: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    calendars: v.array(
      v.object({
        key: v.string(),
        name: v.string(),
        color: v.optional(v.string()),
        level: v.union(v.literal("busy"), v.literal("details")),
      }),
    ),
    window_days: v.number(),
    /** The sharer lets housemates copy these calendars into their own phone
     *  calendars. Absent is off; only the sharer ever sets it. */
    allow_copy: v.optional(v.boolean()),
    /** Last `calendarShare:replace`. Absent until the first one. */
    synced_at: v.optional(v.number()),
    updated: v.number(),
  })
    .index("by_home_user", ["home_id", "user_id"])
    .index("by_user", ["user_id"])
    // The 30-day cleanup: shares synced long ago, and (with `synced_at`
    // absent) shares never synced, by when they were last touched.
    .index("by_synced_updated", ["synced_at", "updated"])
    .index("by_home", ["home_id"]),

  // The events of a shared calendar, a window ahead, replaced whole on every
  // sync (`calendarShare:replace`). Never a household event: nothing links to
  // these and nothing counts them. `title`/`location` only ever exist for a
  // calendar shared at `details`.
  shared_busy: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    calendar_key: v.string(),
    starts_at: v.number(),
    ends_at: v.number(),
    is_all_day: v.optional(v.boolean()),
    title: v.optional(v.string()),
    location: v.optional(v.string()),
  })
    // One person's calendar in one home, by when each item ends: the replace
    // window, `inRange` per housemate per calendar, and every delete by
    // person (the prefix) or by calendar.
    .index("by_user_home_calendar_ends", ["user_id", "home_id", "calendar_key", "ends_at"])
    // The daily sweep: rows that ended more than a day ago.
    .index("by_ends", ["ends_at"])
    // `homes:purgeHomeData`.
    .index("by_home", ["home_id"]),

  pro_entitlements: defineTable({
    user_id: v.id("users"),
    /** When access ends, ms. `null` is lifetime. Includes any billing grace. */
    expires_at: v.union(v.number(), v.null()),
    product_id: v.optional(v.string()),
    /** RevenueCat's `store` ("app_store", "promotional", …). */
    store: v.optional(v.string()),
    /** Counted only while `PRO_SANDBOX` is "on" (TestFlight and App Review). */
    is_sandbox: v.boolean(),
    /** False once a cancellation or a billing problem has been seen. */
    will_renew: v.boolean(),
    checked_at: v.number(),
  })
    .index("by_user", ["user_id"])
    // The sweep: rows about to expire, or just expired, re-asked of RevenueCat.
    .index("by_expires", ["expires_at"])
    // The sweep's second half: every row, lifetime included, re-asked once a
    // day, oldest answer first — a restore can move a purchase to another
    // user, and a refund can end a lifetime one, without any date nearing.
    .index("by_checked", ["checked_at"]),

  /**
   * Invites to a home by universal link or QR code (convex/invites.ts).
   * Beside `homes.invite_code`, never instead of it: old builds join by code.
   *
   * `token` is the SHA-256 (hex) of the token, never the token itself, which
   * is 128 random bits shown once by `invites:create`; a read of this table
   * lets nobody in. A revoke sets `revoked_at` and pulls `expires_at` down to
   * the moment of revoking, so a home's live range on `by_home` (expiring after now)
   * holds only invites still worth counting.
   */
  home_invites: defineTable({
    home_id: v.id("homes"),
    token: v.string(),
    created_by: v.id("users"),
    kind: v.union(v.literal("link"), v.literal("qr")),
    created: v.number(),
    expires_at: v.number(),
    /** Absent is unlimited. */
    max_uses: v.optional(v.number()),
    uses: v.number(),
    revoked_at: v.optional(v.number()),
  })
    .index("by_token", ["token"])
    // A home's live invites (expires_at above now), the cap and the revokes;
    // also `homes:purgeHomeData`, which reads it by `home_id` alone.
    .index("by_home", ["home_id", "expires_at"])
    // The daily sweep: invites expired more than a day ago.
    .index("by_expires", ["expires_at"]),

  /**
   * "When suits everyone?" (convex/timePolls.ts, Calendar Plus).
   *
   * A handful of candidate times, and who can make which. The options and
   * votes live on the row rather than in tables of their own: a poll is at
   * most eight options and a household's worth of people, so the whole
   * thing is one small document, one read and one push per change.
   * `options` never change once written (their `id`s are what votes point
   * at); `votes` hold one entry per person and option. Closing names the
   * chosen option and the house event it became (`event_id`); that event is
   * a link, not an owner, and deleting it leaves the poll's record alone.
   */
  time_polls: defineTable({
    home_id: v.id("homes"),
    title: v.string(),
    note: v.optional(v.string()),
    location: v.optional(v.string()),
    kind: v.optional(eventKind),
    created_by: v.id("users"),
    options: v.array(
      v.object({ id: v.string(), start: v.number(), end: v.number() }),
    ),
    votes: v.array(
      v.object({
        user_id: v.id("users"),
        option_id: v.string(),
        answer: v.union(v.literal("yes"), v.literal("maybe"), v.literal("no")),
      }),
    ),
    is_all_day: v.optional(v.boolean()),
    /** Minutes east of UTC where it was written; carried to the event. */
    tz_offset: v.optional(v.number()),
    /** The latest option's end: when the poll stops being about the future. */
    ends_at: v.number(),
    closed_at: v.optional(v.number()),
    closed_by: v.optional(v.id("users")),
    chosen_option_id: v.optional(v.string()),
    event_id: v.optional(v.id("events")),
    created: v.number(),
    updated: v.number(),
  })
    // A home's open polls (`closed_at` absent) and its recently closed ones;
    // also `homes:purgeHomeData`, which reads it by `home_id` alone.
    .index("by_home", ["home_id", "closed_at"])
    // The sweep: closed more than 30 days ago.
    .index("by_closed", ["closed_at"])
    // The sweep: every option more than 30 days past, closed or not.
    .index("by_ends", ["ends_at"]),

  /**
   * "Home for dinner?" (convex/presence.ts, Calendar Plus): one row per
   * person, home and day. `day` is the house's own calendar day as the
   * phone sends it (`YYYY-MM-DD`, like `meal_plans.date`): dinner is a day,
   * not an instant. No row is no answer; clearing an answer deletes the row.
   */
  dinner_presence: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    day: v.string(),
    status: v.union(v.literal("home"), v.literal("out"), v.literal("late")),
    /** People they are bringing, beyond themselves. */
    guests: v.optional(v.number()),
    note: v.optional(v.string()),
    updated: v.number(),
  })
    // A home's days (`presence:forRange`); also `homes:purgeHomeData`.
    .index("by_home", ["home_id", "day"])
    // The upsert, departing a home, and account deletion (by `user_id`).
    .index("by_user_home_day", ["user_id", "home_id", "day"])
    // The sweep: days more than 30 days past.
    .index("by_day", ["day"]),

  /**
   * How many recipe imports one person started on one UTC day
   * (`recipeImport:fromUrl`): the rate limit, 30 a day; and, in `site_adds`,
   * how many recipe sites (`recipeSites:add`, 20 a day). One counter row per
   * person per day, deleted by the daily sweep once the day is past and with
   * the account.
   */
  recipe_import_counts: defineTable({
    user_id: v.id("users"),
    day: v.string(),
    count: v.number(),
    /** Recipe sites this person started adding that day (`recipeSites:add`, 20 a day). */
    site_adds: v.optional(v.number()),
  })
    .index("by_user_day", ["user_id", "day"])
    .index("by_day", ["day"]),

  /**
   * "I'm away" (convex/away.ts, Calendar Plus): one person, one home, a run
   * of the house's own days, `from` to `to` inclusive (`YYYY-MM-DD`, like
   * `meal_plans.date`), at most 60 days. Read by `presence:forRange` (away
   * reads as out), `calendarShare:freeSlots` and `clashes` (busy all day),
   * and the Sunday digest. Rows may overlap; readers take the union.
   */
  away: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    from: v.string(),
    to: v.string(),
    note: v.optional(v.string()),
    created: v.number(),
    updated: v.number(),
  })
    // A home's away rows still running on or after a day (`to >= day`); also
    // `homes:purgeHomeData`.
    .index("by_home", ["home_id", "to"])
    // One person's rows in one home: the per-person cap, departing, and
    // account deletion (by `user_id` alone).
    .index("by_user_home", ["user_id", "home_id", "to"])
    // The sweep: ended more than 30 days ago.
    .index("by_to", ["to"]),

  /**
   * Which Sunday digests a house has been sent (convex/digest.ts): one row
   * per house per week, written before the push is scheduled, so a rerun of
   * the hourly sweep never sends a second. `week` is the house's local
   * Sunday. Dropped after eight weeks.
   */
  home_digests: defineTable({
    home_id: v.id("homes"),
    week: v.string(),
    sent_at: v.number(),
  })
    .index("by_home", ["home_id", "week"])
    .index("by_sent", ["sent_at"]),

  /**
   * "How to pay me" (convex/paymentProfiles.ts): one row per person, the
   * details a housemate needs to send them money in their own banking app.
   * Never card data, never a balance: NestZone holds and moves no money.
   * Personal data: read only by people who share a home with the owner
   * (`paymentProfiles:forHome`, current members only, never `publicUser`),
   * deleted with the account. Every field is optional; a row with none is
   * deleted rather than kept empty.
   */
  payment_profiles: defineTable({
    user_id: v.id("users"),
    /** Normalised: upper case, no spaces, checksum verified. */
    iban: v.optional(v.string()),
    account_holder: v.optional(v.string()),
    /** The revolut.me handle, without the @. */
    revolut: v.optional(v.string()),
    /** A Swedish Swish number, normalised to 07XXXXXXXX (or 123XXXXXXX). */
    swish: v.optional(v.string()),
    /** The paypal.me name. */
    paypal: v.optional(v.string()),
    updated: v.number(),
  }).index("by_user", ["user_id"]),

  /**
   * When one person last nudged another about a debt (`finance:nudge`), so
   * a pair hears it at most once a day per currency. One row per pair and
   * currency, overwritten; purged with the house.
   */
  finance_nudges: defineTable({
    home_id: v.id("homes"),
    from_user: v.id("users"),
    to_user: v.id("users"),
    currency: v.string(),
    sent_at: v.number(),
  }).index("by_home", ["home_id", "from_user", "to_user", "currency"]),
  // --- Money, waves 2 and 3 (2.1.0) -------------------------------------------
  // Every table here is the house's and goes with it (HOME_TABLES,
  // lib/relations.ts). None holds a file except `finance_exports`, whose file
  // is deleted a day after it is made.

  /** Comments on an expense (expenseComments.ts). Free; the house's record. */
  expense_comments: defineTable({
    home_id: v.id("homes"),
    expense_id: v.id("expenses"),
    author_id: v.id("users"),
    body: v.string(),
    created: v.number(),
    updated: v.optional(v.number()),
  })
    .index("by_expense", ["expense_id", "created"])
    .index("by_home", ["home_id"]),

  /**
   * A recurring expense (financeRecurring.ts, Plus): a template copied from
   * an expense, written again by the daily sweep at every `next_at`. One
   * expense per occurrence, keyed `recurrence_id` + `recurrence_at` on the
   * expense, so a rerun never writes it twice.
   */
  expense_recurrences: defineTable({
    home_id: v.id("homes"),
    title: v.string(),
    amount: v.number(),
    currency: v.string(),
    category: v.optional(financeCategory),
    paid_by: v.id("users"),
    payers: v.optional(v.array(v.object({ user_id: v.id("users"), amount: v.number() }))),
    split_mode: v.union(v.literal("equal"), v.literal("shares"), v.literal("exact")),
    splits: v.array(v.object({ user_id: v.id("users"), amount: v.number() })),
    weights: v.optional(v.array(v.object({ user_id: v.id("users"), weight: v.number() }))),
    note: v.optional(v.string()),
    event_id: v.optional(v.id("events")),
    issue_id: v.optional(v.id("issues")),
    cycle: v.union(v.literal("weekly"), v.literal("monthly"), v.literal("yearly")),
    anchor_day: v.optional(v.number()),
    time_zone: v.optional(v.string()),
    tz_offset: v.optional(v.number()),
    next_at: v.number(),
    /** False while paused; the sweep reads only active rules. */
    active: v.boolean(),
    paused_at: v.optional(v.number()),
    last_at: v.optional(v.number()),
    last_expense_id: v.optional(v.id("expenses")),
    source_expense_id: v.optional(v.id("expenses")),
    created_by: v.id("users"),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_home", ["home_id"])
    .index("by_active_next", ["active", "next_at"]),

  /** A house's saved splits ("Rent: 60/40", splitPresets.ts, Plus to write). */
  split_presets: defineTable({
    home_id: v.id("homes"),
    name: v.string(),
    mode: v.union(v.literal("equal"), v.literal("shares")),
    participants: v.optional(v.array(v.id("users"))),
    weights: v.optional(v.array(v.object({ user_id: v.id("users"), weight: v.number() }))),
    category: v.optional(financeCategory),
    created_by: v.id("users"),
    created: v.number(),
    updated: v.number(),
  }).index("by_home", ["home_id"]),

  /**
   * Shopping items bought with an expense ("Done shopping", Plus): a link,
   * never a copy. One row per item; an item is on one expense at most.
   * Readers tolerate an item or expense that has since gone.
   */
  expense_trip_items: defineTable({
    home_id: v.id("homes"),
    expense_id: v.id("expenses"),
    item_id: v.id("shopping_items"),
    created: v.number(),
  })
    .index("by_home", ["home_id"])
    .index("by_expense", ["expense_id"])
    .index("by_item", ["item_id"]),

  /**
   * A CSV export (financeExport.ts, Plus). The file lives a day: deleted by
   * the scheduled `discard` and, as a belt, by the daily sweep. Also the
   * per-person daily limit.
   */
  finance_exports: defineTable({
    home_id: v.id("homes"),
    user_id: v.id("users"),
    storage_id: v.optional(v.id("_storage")),
    expires_at: v.number(),
    created: v.number(),
  })
    .index("by_home", ["home_id"])
    .index("by_user_created", ["user_id", "created"])
    .index("by_expires", ["expires_at"]),

  /**
   * The ECB's euro reference rates, one row per working day (fx.ts), the
   * last 30 kept. Not any house's.
   */
  fx_rates: defineTable({
    date: v.string(),
    base: v.string(),
    rates: v.array(v.object({ currency: v.string(), rate: v.number() })),
    fetched_at: v.number(),
  }).index("by_date", ["date"]),

  /**
   * "Pay me back" in chat (paymentRequests.ts). `from_user` asks, `to_user`
   * owes. Paid through a settlement (`settlement_id`), like any payment.
   */
  payment_requests: defineTable({
    home_id: v.id("homes"),
    from_user: v.id("users"),
    to_user: v.id("users"),
    amount: v.number(),
    currency: v.string(),
    note: v.optional(v.string()),
    status: v.union(v.literal("open"), v.literal("paid"), v.literal("cancelled")),
    conversation_id: v.optional(v.id("conversations")),
    message_id: v.optional(v.id("messages")),
    /** The latest payment recorded against it (`settlement_ids` has them all). */
    settlement_id: v.optional(v.id("settlements")),
    /** Paid so far, minor units; a part payment keeps the request open with the rest. */
    paid_amount: v.optional(v.number()),
    settlement_ids: v.optional(v.array(v.id("settlements"))),
    resolved_by: v.optional(v.id("users")),
    resolved_at: v.optional(v.number()),
    created: v.number(),
    updated: v.number(),
  })
    .index("by_home", ["home_id", "created"])
    .index("by_to_status", ["to_user", "status"])
    .index("by_from_status", ["from_user", "status"]),

  /** Which monthly reports a house was sent (financeInsights.ts): one per month, written first. */
  finance_reports_sent: defineTable({
    home_id: v.id("homes"),
    month: v.string(),
    sent_at: v.number(),
  })
    .index("by_home", ["home_id", "month"])
    .index("by_sent", ["sent_at"]),
});
