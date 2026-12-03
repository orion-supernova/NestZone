// Scheduled work.
//
// The bill, event and house-problem reminder sweeps, the one that throws old
// household activity away, Nestie's look over events that ended, Pro's
// re-check, the moderation nudge, and the retention and storage sweeps at the
// bottom.
//
// Daily rather than hourly, and at a fixed UTC hour, because a `bills` row has
// no timezone on it — the household that owns it does, and the server does not
// know it. Whole days are the unit the reminders are expressed in ("two days
// before"), so the hour it lands at is the one thing that is genuinely
// approximate. 08:00 UTC puts it in the morning across Europe and the Middle
// East, which is where this household is.
//
// The sweep itself is idempotent (see `finance.sweepReminders`), so running it
// twice on a bad day costs nothing.

import { cronJobs } from "convex/server";
import { internal } from "./_generated/api";

const crons = cronJobs();

crons.daily(
  "bill reminders",
  { hourUTC: 8, minuteUTC: 0 },
  internal.finance.sweepReminders,
);

// Events keep a different clock.
//
// A bill is due on a *day*, so a daily sweep is as exact as the data. An event
// is at 18:30, and "half an hour before" has to land near half an hour before
// or it is not a reminder — so this runs on a quarter-hour and the offsets the
// UI offers stop at ten minutes. Anything finer would promise a precision the
// sweep cannot keep.
//
// Idempotent in the same way `finance.sweepReminders` is: each nudge is
// recorded against `<occurrence_start>:<minutesBefore>` before it goes out, so
// a rerun sends nothing twice.
crons.interval(
  "event reminders",
  { minutes: 15 },
  internal.events.sweepReminders,
);

// House problems keep the bills' clock, not the calendar's.
//
// Nothing here happens at a time. A repair is overdue by *days* and a problem
// has been ignored for *days*, so a daily pass is as exact as the data — and an
// hourly one would only mean the same household hearing about the same leak
// twenty-four times in the window where it is still true. An hour after the
// bills, so a morning cannot open with two notifications at once.
//
// Idempotent in the same way both sweeps above are: each nudge is recorded
// against the thing that caused it — `<due_by>:overdue`, `<last_activity>:stale`
// — before it goes out, and any activity at all retires the stale key. See
// `sweepStale` in convex/issues.ts.
crons.daily(
  "house problem nudges",
  { hourUTC: 9, minuteUTC: 0 },
  internal.issues.sweepStale,
);

// The household's own notification log, pruned.
//
// The odd one out here: every other sweep exists to *send* something, and this
// one exists to forget. A feed row is the only thing in this schema that is
// meant to expire — "somebody added bread" stopped being useful the week it was
// written, and the cost of keeping it forever is not storage but the bell: the
// badge, the filter chips and the first page all read ranges that grow with how
// long the household has been running.
//
// At 03:00, when nothing else is scheduled and no household is looking. It
// deletes in batches and reschedules itself while there is more, so a
// deployment that arrives at this with a year of backlog drains over a few
// minutes rather than timing out on its first pass and never getting further.
crons.daily(
  "activity retention",
  { hourUTC: 3, minuteUTC: 0 },
  internal.inbox.sweep,
);

// Nestie grows from the household's events too, once they have happened.
//
// An event ends at an instant nobody writes down — nothing is saved when the
// party is over — so this is the one growth source that has to be looked for
// rather than reported. Hourly is enough: growth is counted per day, and an
// hour late changes no day's tally but the last one before midnight, which the
// overlapping window still catches. Idempotent by `event:<id>:<start>` in the
// growth ledger, so the three-hour window can overlap the last run freely.
// The same pass counts a dinner planned ahead once its evening comes, so no
// write ever schedules a job of its own. See `sweepEvents` in
// convex/companion.ts.
crons.interval(
  "companion event growth",
  { hours: 1 },
  internal.companion.sweepEvents,
);

// Nestie asks for a visit once a house has been quiet for three of its days,
// in the house's evening (18:00-22:00 local), once per quiet stretch: the
// stretch's key goes on the companion in the write that schedules the push.
// Hourly so every time zone's evening is seen. Growing companions only, a page
// at a time. See `sweepThirsty` in convex/companion.ts.
crons.interval(
  "companion thirsty",
  { hours: 1 },
  internal.companion.sweepThirsty,
  {},
);

// Movie rounds (polls.ts `sweepMovieRounds`): every open round's phase is
// brought up to date, a decided one closes once its evening is over (six
// hours after the last vote) and an untouched one after a day, its Live
// Activities ended with it. Hourly so "the evening is over" is never more
// than an hour late; an index range over open movie rounds only.
crons.interval(
  "movie rounds",
  { hours: 1 },
  internal.polls.sweepMovieRounds,
  {},
);

// Household Pro, re-asked of RevenueCat near its end.
//
// The app refreshes its own entitlement after a purchase and on every launch,
// so this is for the house where nobody opens the app: a cancelled
// subscription has to end on time, and a renewed one must not lapse for a
// night because nobody looked. Rows expiring within a day or expired within
// the last three (Apple's billing grace), and every other row — lifetime
// included — once a day, a hundred a round, chaining rounds while there is
// more. Quiet until REVENUECAT_SECRET_KEY is set.
crons.interval(
  "pro sweep",
  { hours: 6 },
  internal.pro.sweep,
  {},
);

// Reports nobody has looked at. Every three hours the moderators hear once
// about each report open for more than twelve (`moderation:nudgeStale`);
// `nudged_at` on the report is what keeps it once.
crons.interval(
  "moderation nudge",
  { hours: 3 },
  internal.moderation.nudgeStale,
  {},
);

// Reports, kept a year after they are settled.
//
// The privacy policy promises it: a dismissed or actioned report is deleted
// twelve months after `resolved_at`, its held files released (and so deleted,
// when their deletion was waiting on it). Open reports are never touched.
// A hundred a run, chaining while there is more (`moderation:sweepReports`).
// At 03:30, after the activity sweep.
crons.daily(
  "report retention",
  { hourUTC: 3, minuteUTC: 30 },
  internal.moderation.sweepReports,
  {},
);

// Shared calendars (calendarShare.ts): rows that ended more than a day ago,
// and every share not synced for 30 days — a phone that is gone should not
// keep telling the house its owner is busy. Also what clears a house that
// stopped paying for Plus: nothing syncs, and this takes it from there.
// At 03:45, after the report retention sweep.
crons.daily(
  "shared calendar cleanup",
  { hourUTC: 3, minuteUTC: 45 },
  internal.calendarShare.sweep,
  {},
);

// What people hid, once the thing hidden is gone: a deleted message, a photo
// or face whose file was freed. Paged a hundred at a time by cursor
// (`moderation:sweepHidden`); weekly is plenty for a table this small.
crons.weekly(
  "hidden content cleanup",
  { dayOfWeek: "sunday", hourUTC: 4, minuteUTC: 0 },
  internal.moderation.sweepHidden,
  {},
);

// Stored files nothing points at (`storage:reapReport`): logs how many and
// how many bytes, and deletes them only once STORAGE_REAP=on.
crons.weekly(
  "storage reap report",
  { dayOfWeek: "sunday", hourUTC: 4, minuteUTC: 30 },
  internal.storage.reapReport,
  {},
);

// House invites (invites.ts) that ended more than a day ago, expired or
// revoked, two hundred a batch, chaining while there is more. At 04:15,
// after the shared calendar cleanup and clear of Sunday's 04:00 sweep.
crons.daily(
  "invite cleanup",
  { hourUTC: 4, minuteUTC: 15 },
  internal.invites.sweep,
  {},
);

// Calendar and Dinner Plus (timePolls.ts, presence.ts, recipeImportStore.ts):
// date polls closed or past for 30 days, "home for dinner?" answers for days
// more than 30 days back, and yesterday's recipe import counters. Each is a
// bounded batch that chains while there is more. At 04:45, after the invite
// cleanup.
crons.daily(
  "date poll cleanup",
  { hourUTC: 4, minuteUTC: 45 },
  internal.timePolls.sweep,
  {},
);
crons.daily(
  "dinner presence cleanup",
  { hourUTC: 4, minuteUTC: 50 },
  internal.presence.sweep,
  {},
);
crons.daily(
  "recipe import counter cleanup",
  { hourUTC: 4, minuteUTC: 55 },
  internal.recipeImportStore.sweep,
  {},
);

// "I'm away" runs ended more than 30 days ago (away.ts), and Sunday digest
// sent-keys older than eight weeks (digest.ts). After the 04:45–04:55 group.
crons.daily(
  "away cleanup",
  { hourUTC: 5, minuteUTC: 0 },
  internal.away.sweep,
  {},
);
crons.daily(
  "digest key cleanup",
  { hourUTC: 5, minuteUTC: 5 },
  internal.digest.sweep,
  {},
);

// The Sunday digest (digest.ts): hourly, so each Plus house hears it at
// Sunday from 18:00 in its own time (a missed hour is caught by the next).
// Every run outside UTC Sunday 04:00 to Monday 11:59 returns at once.
crons.hourly(
  "sunday digest",
  { minuteUTC: 0 },
  internal.digest.run,
  {},
);

// House problems' records (2.1.0): a warranty ending within 30 days, told to
// its house once (`assets:sweepWarranties`, keyed per end date), and
// maintenance that is due (`maintenance:sweep`, once per occurrence; also
// rolls on a job whose chore was ticked). After the problem nudges at 09:00.
crons.daily(
  "warranty notices",
  { hourUTC: 9, minuteUTC: 10 },
  internal.assets.sweepWarranties,
  {},
);
crons.daily(
  "maintenance due",
  { hourUTC: 9, minuteUTC: 20 },
  internal.maintenance.sweep,
  {},
);

// Landlord links (issueShares.ts) that ended more than a day ago.
crons.daily(
  "landlord link cleanup",
  { hourUTC: 5, minuteUTC: 10 },
  internal.issueShares.sweep,
  {},
);

// Live Activities (liveActivity.ts): every 15 minutes, end what is due
// (Tonight at 23:00 house time, anything past an activity's lifetime), end
// trips nobody ended, clean up; on the first run of each hour, Tonight's
// push-to-start for houses where it is 16:00.
crons.interval(
  "live activities",
  { minutes: 15 },
  internal.liveActivity.tick,
  {},
);

// --- Money, waves 2 and 3 (2.1.0) ------------------------------------------

// Recurring expenses (financeRecurring.ts): hourly, so an occurrence lands
// within the hour of its time. Idempotent per occurrence.
crons.hourly(
  "recurring expenses",
  { minuteUTC: 20 },
  internal.financeRecurring.sweep,
  {},
);

// The ECB's euro reference rates (fx.ts), published around 16:00 CET on
// working days. Twice, so a slow publication or a failed fetch is caught the
// same evening; storing a day twice is a no-op.
crons.daily("fx rates", { hourUTC: 16, minuteUTC: 30 }, internal.fx.refresh, {});
crons.daily("fx rates retry", { hourUTC: 21, minuteUTC: 30 }, internal.fx.refresh, {});

// The month in the house (financeInsights.ts): hourly, sending to each Plus
// house on the 1st between 09:00 and 11:59 in its own time. Every run outside
// the hours that can be the 1st's morning somewhere returns at once.
crons.hourly(
  "month report",
  { minuteUTC: 10 },
  internal.financeInsights.runMonthReports,
  {},
);
crons.daily(
  "month report key cleanup",
  { hourUTC: 5, minuteUTC: 15 },
  internal.financeInsights.sweepReportKeys,
  {},
);

// CSV exports live a day (financeExport.ts); this catches any whose scheduled
// delete did not run.
crons.daily("finance export cleanup", { hourUTC: 4, minuteUTC: 45 }, internal.financeExport.sweep, {});

export default crons;
