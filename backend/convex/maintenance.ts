// Recurring maintenance: the boiler service every year, the extractor filter
// every three months, the smoke alarm batteries every six.
//
// Part of House problems, so Plus (`issues`) to add, edit, mark done or make
// a chore of; reading and removing stay free.
//
// The schedule is counted from one anchor in the house's IANA time zone
// (lib/recurrence.ts): occurrence k of "every month from 31 January" is the
// last day of each month, at the anchor's wall-clock time, never drifting.
// `cycle` is the k that `next_due` is; done moves it on (`rollOnDone`): to the
// next occurrence when done early, to the first one after now when done late.
//
// A daily sweep (crons.ts) says when one is due, once per occurrence
// (`reminded`, `<next_due>:due`), to its assignee or else the house; with
// `auto_chore` it also puts a maintenance chore on the list for it (through
// the same `insertChore` that `issues:makeChore` uses). A chore made for an
// occurrence that has been ticked counts as done on the next sweep, so the
// task list and the schedule never need to be told twice.

import { v } from "convex/values";
import { internalMutation, mutation, query, MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { proAllows, requirePro } from "./lib/pro";
import { requireMembers } from "./lib/relations";
import { everyUnit } from "./lib/recordTables";
import { clean, insertChore, invalid, requireHouseRow } from "./lib/houseRecords";
import { requireEvery, rollOnDone } from "./lib/recurrence";
import { isValidTimeZone } from "./lib/notificationPrefs";

const DAY_MS = 24 * 60 * 60 * 1000;
const LIST_CAP = 300;
const MAX_JOBS = 200;
/** The sweep looks this far back for anything still due. */
const SWEEP_BACK_DAYS = 60;
/** And this far ahead, so "due today" is said in the morning. */
const SWEEP_AHEAD_MS = 12 * 60 * 60 * 1000;
/** Jobs per sweep page; the sweep chains itself page after page. */
const SWEEP_PAGE = 50;

const every = v.object({ unit: everyUnit, n: v.number() });

type Job = Doc<"maintenance_tasks">;

function requireZone(timeZone: string): string {
  const tz = timeZone.trim();
  if (!isValidTimeZone(tz)) throw invalid("Not a time zone");
  return tz;
}

/** The house's jobs, soonest due first, each with its asset's name. Live. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("maintenance_tasks")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(LIST_CAP);
    const assets = new Map<string, string | null>();
    for (const r of rows) {
      if (r.asset_id && !assets.has(r.asset_id)) {
        const a = await ctx.db.get(r.asset_id);
        assets.set(r.asset_id, a && a.home_id === homeId ? a.name : null);
      }
    }
    const now = Date.now();
    return rows
      .map((r) => ({
        ...r,
        asset_name: r.asset_id ? (assets.get(r.asset_id) ?? null) : null,
        overdue: r.next_due < now,
      }))
      .sort((a, b) => a.next_due - b.next_due);
  },
});

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    title: v.string(),
    every,
    /** The first time it is due; the schedule counts from here. */
    firstDue: v.number(),
    /** The house's IANA zone, e.g. Europe/Istanbul. */
    timeZone: v.string(),
    assetId: v.optional(v.id("home_assets")),
    assigneeId: v.optional(v.id("users")),
    notes: v.optional(v.string()),
    autoChore: v.optional(v.boolean()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "issues");
    const title = clean(args.title, 200);
    if (!title) throw invalid("Say what needs doing");
    if (!Number.isFinite(args.firstDue)) throw invalid("When is it first due?");
    if (args.assetId) await requireHouseRow(ctx, "home_assets", args.assetId, home._id);
    if (args.assigneeId) await requireMembers(ctx, home, [args.assigneeId], "Maintenance");
    const count = await ctx.db
      .query("maintenance_tasks")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(MAX_JOBS);
    if (count.length >= MAX_JOBS) throw invalid(`At most ${MAX_JOBS} jobs`);
    const now = Date.now();
    return await ctx.db.insert("maintenance_tasks", {
      home_id: home._id,
      title,
      asset_id: args.assetId,
      every: requireEvery(args.every),
      anchor: args.firstDue,
      time_zone: requireZone(args.timeZone),
      cycle: 0,
      next_due: args.firstDue,
      assignee: args.assigneeId,
      notes: clean(args.notes),
      auto_chore: args.autoChore || undefined,
      reminded: [],
      created_by: user._id,
      created: now,
      updated: now,
    });
  },
});

/**
 * Edits a job. A new `every`, `nextDue` or `timeZone` starts the schedule
 * again from `nextDue` (or the current due time). `null` clears the asset,
 * the assignee or the notes.
 */
export const update = mutation({
  args: {
    id: v.id("maintenance_tasks"),
    title: v.optional(v.string()),
    every: v.optional(every),
    nextDue: v.optional(v.number()),
    timeZone: v.optional(v.string()),
    assetId: v.optional(v.union(v.id("home_assets"), v.null())),
    assigneeId: v.optional(v.union(v.id("users"), v.null())),
    notes: v.optional(v.union(v.string(), v.null())),
    autoChore: v.optional(v.boolean()),
  },
  handler: async (ctx, { id, ...f }) => {
    const job = await ctx.db.get(id);
    if (!job) throw invalid("Job not found");
    const home = await requireDocHome(ctx, job, "Maintenance");
    await requirePro(ctx, home, "issues");
    const title = f.title === undefined ? job.title : clean(f.title, 200);
    if (!title) throw invalid("Say what needs doing");
    if (f.assetId) await requireHouseRow(ctx, "home_assets", f.assetId, home._id);
    if (f.assigneeId) await requireMembers(ctx, home, [f.assigneeId], "Maintenance");
    const reschedule = f.every !== undefined || f.nextDue !== undefined || f.timeZone !== undefined;
    const nextDue = f.nextDue ?? job.next_due;
    if (!Number.isFinite(nextDue)) throw invalid("When is it due?");
    await ctx.db.patch(id, {
      title,
      ...(reschedule
        ? {
            every: f.every ? requireEvery(f.every) : job.every,
            time_zone: f.timeZone !== undefined ? requireZone(f.timeZone) : job.time_zone,
            anchor: nextDue,
            cycle: 0,
            next_due: nextDue,
            reminded: [],
          }
        : {}),
      asset_id: f.assetId === undefined ? job.asset_id : (f.assetId ?? undefined),
      assignee: f.assigneeId === undefined ? job.assignee : (f.assigneeId ?? undefined),
      notes: f.notes === undefined ? job.notes : clean(f.notes),
      auto_chore: f.autoChore === undefined ? job.auto_chore : f.autoChore || undefined,
      updated: Date.now(),
    });
    return await ctx.db.get(id);
  },
});

/** Moves a job on to its next occurrence, as done by `userId` at `at`. */
async function roll(ctx: MutationCtx, job: Job, userId: Id<"users"> | undefined, at: number) {
  const next = rollOnDone(job, at);
  await ctx.db.patch(job._id, {
    cycle: next.cycle,
    next_due: next.next_due,
    last_done_at: at,
    ...(userId ? { last_done_by: userId } : {}),
    // The chore was for the occurrence just done.
    task_id: undefined,
    reminded: [],
    updated: Date.now(),
  });
  return next;
}

/** Done: rolls `next_due` on. `at` (default now) may be in the past, never ahead. */
export const markDone = mutation({
  args: { id: v.id("maintenance_tasks"), at: v.optional(v.number()) },
  handler: async (ctx, { id, at }) => {
    const user = await requireUser(ctx);
    const job = await ctx.db.get(id);
    if (!job) throw invalid("Job not found");
    const home = await requireDocHome(ctx, job, "Maintenance");
    await requirePro(ctx, home, "issues");
    const now = Date.now();
    const when = at === undefined ? now : Math.min(at, now);
    const next = await roll(ctx, job, user._id, when);
    return { next_due: next.next_due };
  },
});

/** Puts the current occurrence on the task list (once; an open one is kept). */
export const makeChore = mutation({
  args: { id: v.id("maintenance_tasks"), assignedTo: v.optional(v.id("users")) },
  handler: async (ctx, { id, assignedTo }) => {
    const user = await requireUser(ctx);
    const job = await ctx.db.get(id);
    if (!job) throw invalid("Job not found");
    const home = await requireDocHome(ctx, job, "Maintenance");
    await requirePro(ctx, home, "issues");
    if (job.task_id) {
      const existing = await ctx.db.get(job.task_id);
      if (existing && !existing.is_completed) return { taskId: existing._id, created: false };
    }
    const assignee = assignedTo ?? job.assignee;
    if (assignee) await requireMembers(ctx, home, [assignee], "Chore");
    const taskId = await insertChore(ctx, {
      homeId: job.home_id,
      title: job.title,
      description: job.notes,
      createdBy: user._id,
      assignee,
      priority: "medium",
      dueDate: job.next_due,
    });
    await ctx.db.patch(id, { task_id: taskId, updated: Date.now() });
    return { taskId, created: true };
  },
});

/** Deletes a job. Free. A chore made of it stays on the list. */
export const remove = mutation({
  args: { id: v.id("maintenance_tasks") },
  handler: async (ctx, { id }) => {
    const job = await ctx.db.get(id);
    if (!job) return { ok: true };
    await requireDocHome(ctx, job, "Maintenance");
    await ctx.db.delete(id);
    return { ok: true };
  },
});

/** The key of an occurrence's nudge. */
export function dueKey(nextDue: number): string {
  return `${nextDue}:due`;
}

/**
 * Daily (crons.ts). For each job due by the next 12 hours (and not more than
 * 60 days late): a ticked chore made for it rolls it on, done by whoever
 * ticked it; otherwise, once per occurrence, a chore when `auto_chore` asks
 * for one and a push to the assignee (or the house). The key is written in the
 * transaction that schedules the push. Category `issues`, so a free house
 * hears nothing (push.ts).
 */
export const sweep = internalMutation({
  // The cron calls it with nothing; each page schedules the next with its
  // cursor and the same `now`, so the range is fixed for the whole pass and
  // rows that are skipped (handled, or a lapsed-Plus house) never hold back
  // the ones after them.
  args: { cursor: v.optional(v.union(v.string(), v.null())), now: v.optional(v.number()) },
  returns: v.object({ nudged: v.number(), rolled: v.number() }),
  handler: async (ctx, args) => {
    const now = args.now ?? Date.now();
    const page = await ctx.db
      .query("maintenance_tasks")
      .withIndex("by_next_due", (q) =>
        q.gte("next_due", now - SWEEP_BACK_DAYS * DAY_MS).lte("next_due", now + SWEEP_AHEAD_MS),
      )
      .paginate({ cursor: args.cursor ?? null, numItems: SWEEP_PAGE });
    if (!page.isDone) {
      await ctx.scheduler.runAfter(0, internal.maintenance.sweep, { cursor: page.continueCursor, now });
    }
    const rows = page.page;
    let nudged = 0;
    let rolled = 0;
    for (const job of rows) {
      const home = await ctx.db.get(job.home_id);
      if (!home) continue;
      const task = job.task_id ? await ctx.db.get(job.task_id) : null;
      if (task && task.is_completed) {
        await roll(ctx, job, task.completed_by, Math.min(task.completed_at ?? now, now));
        rolled += 1;
        continue;
      }
      const key = dueKey(job.next_due);
      if ((job.reminded ?? []).includes(key)) continue;
      // A house whose Plus lapsed keeps its jobs, but nothing is made or said
      // for them (no-op while PRO_ENFORCE is off). Its key is not written, so
      // Plus coming back picks the occurrence up.
      if (!(await proAllows(ctx, home))) continue;
      const assignee =
        job.assignee && (home.members ?? []).includes(job.assignee) ? job.assignee : undefined;
      let taskId = task?._id;
      if (job.auto_chore && !task) {
        taskId = await insertChore(ctx, {
          homeId: job.home_id,
          title: job.title,
          description: job.notes,
          createdBy: job.created_by,
          assignee,
          priority: "medium",
          dueDate: job.next_due,
        });
      }
      await ctx.db.patch(job._id, {
        reminded: [...(job.reminded ?? []), key].slice(-10),
        ...(taskId ? { task_id: taskId } : {}),
      });
      const late = job.next_due < now - DAY_MS;
      const alert = {
        title: late ? "Maintenance is overdue" : "Maintenance is due",
        body: job.title,
        category: "issues",
        topic: "issues.reminders",
        link: `maintenance:${job._id}`,
      };
      if (assignee) {
        await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
          userIds: [assignee],
          homeId: job.home_id,
          ...alert,
        });
      } else {
        await ctx.scheduler.runAfter(0, internal.push.notifyHome, { homeId: job.home_id, ...alert });
      }
      nudged += 1;
    }
    return { nudged, rolled };
  },
});
