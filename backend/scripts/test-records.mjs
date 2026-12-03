// Unit tests for the pure parts of Problems' records and Live Activities:
// convex/lib/recurrence.ts (anchor-safe maintenance schedules),
// convex/lib/liveActivity.ts (content-state builders, APNs payload, 4 KB fit)
// and convex/lib/landlordPage.ts (the landlord page's HTML).
// Run: node scripts/test-records.mjs  (bundles them with esbuild first)
import { build } from "esbuild";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const here = dirname(fileURLToPath(import.meta.url));
const out = join(mkdtempSync(join(tmpdir(), "nz-records-")), "bundle.mjs");
await build({
  stdin: {
    contents: `export * from "./convex/lib/recurrence.ts"; export * from "./convex/lib/liveActivity.ts"; export * from "./convex/lib/landlordPage.ts";`,
    resolveDir: join(here, ".."),
    loader: "ts",
  },
  bundle: true, format: "esm", platform: "node", outfile: out, logLevel: "error",
});
const L = await import(pathToFileURL(out).href);

let passed = 0, failed = 0;
function check(name, fn) {
  try { fn(); passed++; } catch (e) { failed++; console.log(`FAIL ${name}\n  ${e.message.split("\n").join("\n  ")}`); }
}
const iso = (ms, tz) => {
  const w = L.wallAt(ms, tz);
  const p = (n) => String(n).padStart(2, "0");
  return `${w.y}-${p(w.m)}-${p(w.d)} ${p(w.h)}:${p(w.mi)}`;
};
const at = (y, m, d, h, mi, tz) => L.wallToInstant({ y, m, d, h, mi, s: 0 }, tz);

// --- Recurrence --------------------------------------------------------------

const IST = "Europe/Istanbul";
const STO = "Europe/Stockholm";
const NY = "America/New_York";

check("wallToInstant round-trips (Istanbul, no DST)", () => {
  const t = at(2026, 3, 15, 9, 30, IST);
  assert.equal(iso(t, IST), "2026-03-15 09:30");
  assert.equal(new Date(t).toISOString(), "2026-03-15T06:30:00.000Z");
});

check("wallToInstant across DST (Stockholm summer / winter)", () => {
  assert.equal(new Date(at(2026, 7, 1, 9, 0, STO)).toISOString(), "2026-07-01T07:00:00.000Z");
  assert.equal(new Date(at(2026, 1, 1, 9, 0, STO)).toISOString(), "2026-01-01T08:00:00.000Z");
});

check("monthly from 31 Jan is anchor-safe (28 Feb, 31 Mar, 30 Apr)", () => {
  const anchor = at(2026, 1, 31, 9, 0, IST);
  const every = { unit: "month", n: 1 };
  assert.equal(iso(L.occurrence(anchor, every, 1, IST), IST), "2026-02-28 09:00");
  assert.equal(iso(L.occurrence(anchor, every, 2, IST), IST), "2026-03-31 09:00");
  assert.equal(iso(L.occurrence(anchor, every, 3, IST), IST), "2026-04-30 09:00");
  assert.equal(iso(L.occurrence(anchor, every, 13, IST), IST), "2027-02-28 09:00");
});

check("monthly keeps local time across DST (Stockholm 09:00)", () => {
  const anchor = at(2026, 1, 15, 9, 0, STO);
  const every = { unit: "month", n: 1 };
  for (let k = 0; k < 14; k++) assert.equal(iso(L.occurrence(anchor, every, k, STO), STO).slice(11), "09:00");
});

check("leap day yearly: 29 Feb 2028 -> 28 Feb 2029 -> 29 Feb 2032", () => {
  const anchor = at(2028, 2, 29, 10, 0, NY);
  const every = { unit: "year", n: 1 };
  assert.equal(iso(L.occurrence(anchor, every, 1, NY), NY), "2029-02-28 10:00");
  assert.equal(iso(L.occurrence(anchor, every, 4, NY), NY), "2032-02-29 10:00");
});

check("every 3 months and every 2 weeks", () => {
  const anchor = at(2026, 11, 30, 8, 0, IST);
  assert.equal(iso(L.occurrence(anchor, { unit: "month", n: 3 }, 1, IST), IST), "2027-02-28 08:00");
  assert.equal(iso(L.occurrence(anchor, { unit: "month", n: 3 }, 2, IST), IST), "2027-05-30 08:00");
  assert.equal(iso(L.occurrence(anchor, { unit: "week", n: 2 }, 1, IST), IST), "2026-12-14 08:00");
  assert.equal(iso(L.occurrence(anchor, { unit: "day", n: 10 }, 3, IST), IST), "2026-12-30 08:00");
});

check("nextAfter finds the first occurrence strictly after, far in the future", () => {
  const anchor = at(2020, 1, 31, 9, 0, IST);
  const every = { unit: "month", n: 1 };
  const after = at(2026, 6, 15, 0, 0, IST);
  const next = L.nextAfter(anchor, every, IST, after);
  assert.equal(iso(next.at, IST), "2026-06-30 09:00");
  assert.equal(next.k, 6 * 12 + 5);
  // Exactly on an occurrence: strictly after means the next one.
  const on = L.occurrence(anchor, every, 10, IST);
  assert.equal(L.nextAfter(anchor, every, IST, on).k, 11);
});

check("nextAfter for daily and yearly across years", () => {
  const anchor = at(2024, 3, 1, 7, 0, STO);
  const n1 = L.nextAfter(anchor, { unit: "day", n: 1 }, STO, at(2026, 10, 25, 12, 0, STO));
  assert.equal(iso(n1.at, STO), "2026-10-26 07:00");
  const n2 = L.nextAfter(anchor, { unit: "year", n: 2 }, STO, at(2026, 3, 2, 0, 0, STO));
  assert.equal(iso(n2.at, STO), "2028-03-01 07:00");
});

check("rollOnDone: early goes to the one after the due one", () => {
  const anchor = at(2026, 1, 31, 9, 0, IST);
  const task = { anchor, every: { unit: "month", n: 1 }, time_zone: IST, cycle: 1, next_due: L.occurrence(anchor, { unit: "month", n: 1 }, 1, IST) };
  const early = task.next_due - 3 * 86400000;
  const r = L.rollOnDone(task, early);
  assert.equal(r.cycle, 2);
  assert.equal(iso(r.next_due, IST), "2026-03-31 09:00");
});

check("rollOnDone: late skips to the first after now, never backwards", () => {
  const anchor = at(2026, 1, 31, 9, 0, IST);
  const every = { unit: "month", n: 1 };
  const task = { anchor, every, time_zone: IST, cycle: 1, next_due: L.occurrence(anchor, every, 1, IST) };
  const late = at(2026, 5, 2, 12, 0, IST);
  const r = L.rollOnDone(task, late);
  assert.equal(iso(r.next_due, IST), "2026-05-31 09:00");
  assert.equal(r.cycle, 4);
  assert.ok(r.next_due > late);
});

check("requireEvery bounds", () => {
  assert.doesNotThrow(() => L.requireEvery({ unit: "month", n: 3 }));
  assert.throws(() => L.requireEvery({ unit: "month", n: 0 }));
  assert.throws(() => L.requireEvery({ unit: "week", n: 1.5 }));
  assert.throws(() => L.requireEvery({ unit: "year", n: 11 }));
});

// --- Live Activity states ----------------------------------------------------

const NOW = Date.UTC(2026, 11, 3, 16, 0, 0);

check("shoppingState: left, oldest three names, trimmed", () => {
  const s = L.shoppingState({
    outstanding: [
      { name: "  eggs ", created: 3 },
      { name: "milk", created: 1 },
      { name: "", created: 0 },
      { name: "bread", created: 2 },
      { name: "a".repeat(80), created: 4 },
    ],
    bought: 2,
    now: NOW,
  });
  assert.deepEqual(s.next, ["milk", "bread", "eggs"]);
  assert.equal(s.left, 5);
  assert.equal(s.bought, 2);
  assert.equal(s.updatedAt, NOW / 1000);
  assert.equal(s.ended, false);
});

const items = [
  { external_id: "a", label: "Alien", order: 0, thumbnail_url: "https://image.tmdb.org/a.jpg" },
  { external_id: "b", label: "Brazil", order: 1 },
];

check("movieState: leader, voted and finished, no winner yet", () => {
  const s = L.movieState({
    title: "Friday",
    members: ["u1", "u2"],
    items,
    votes: [
      { target_external_id: "a", user_id: "u1", vote: true },
      { target_external_id: "b", user_id: "u1", vote: false },
      { target_external_id: "a", user_id: "u2", vote: false },
    ],
    now: NOW,
  });
  assert.equal(s.voted, 2);
  assert.equal(s.finished, 1);
  assert.deepEqual(s.leader, { title: "Alien", yes: 1 });
  assert.equal(s.winner, null);
});

check("movieState: matches the app's rule (distinct yes voters >= house size)", () => {
  const s = L.movieState({
    title: "Friday",
    members: ["u1", "u2"],
    items,
    votes: [
      { target_external_id: "a", user_id: "u1", vote: true },
      { target_external_id: "a", user_id: "u1", vote: true },
    ],
    now: NOW,
  });
  assert.equal(s.winner, null, "one person twice is not two");
  const t = L.movieState({
    title: "Friday",
    members: ["u1", "u2"],
    items,
    votes: [
      { target_external_id: "a", user_id: "u1", vote: true },
      { target_external_id: "a", user_id: "left", vote: true },
    ],
    now: NOW,
  });
  assert.equal(t.winner?.title, "Alien");
  assert.equal(t.voted, 1, "progress counts current members only");
});

check("movieState: a match is every member saying yes; poster only if https", () => {
  const s = L.movieState({
    title: "Friday",
    members: ["u1", "u2"],
    items,
    votes: [
      { target_external_id: "b", user_id: "u1", vote: true },
      { target_external_id: "b", user_id: "u2", vote: true },
      { target_external_id: "a", user_id: "u1", vote: true },
      { target_external_id: "a", user_id: "u2", vote: true },
    ],
    now: NOW,
  });
  assert.deepEqual(s.winner, { title: "Alien", poster: "https://image.tmdb.org/a.jpg" });
  const t = L.movieState({ title: "x", members: ["u1"], items: [{ external_id: "b", label: "Brazil", thumbnail_url: "http://x" }], votes: [{ target_external_id: "b", user_id: "u1", vote: true }], now: NOW });
  assert.deepEqual(t.winner, { title: "Brazil", poster: null });
});

check("tonightState: counts, away counts as out, first names only", () => {
  const s = L.tonightState({
    dinner: { kind: "cook", title: "Mercimek çorbası" },
    event: null,
    members: [
      { id: "u1", name: "Ayşe Yılmaz" },
      { id: "u2", name: "Mike" },
      { id: "u3", name: "Zeynep" },
      { id: "u4", name: "Ali" },
    ],
    answers: [
      { user_id: "u1", status: "home", guests: 2 },
      { user_id: "u2", status: "late" },
      { user_id: "u5", status: "home" },
    ],
    away: ["u3"],
    now: NOW,
  });
  assert.equal(s.home, 1);
  assert.equal(s.late, 1);
  assert.equal(s.out, 1);
  assert.equal(s.waiting, 1);
  assert.equal(s.guests, 2);
  assert.equal(s.eating, 4);
  assert.deepEqual(s.names, ["Ayşe", "Mike"]);
  assert.ok(L.tonightWorthStarting(s));
  assert.equal(L.tonightAlert(s).body, "Mercimek çorbası at home");
});

check("tonightWorthStarting needs a plan or an event", () => {
  const s = L.tonightState({ dinner: null, event: null, members: [], answers: [], away: [], now: NOW });
  assert.equal(L.tonightWorthStarting(s), false);
});

// --- Payload -----------------------------------------------------------------

check("update payload: aps keys, seconds, no attributes", () => {
  const state = L.shoppingState({ outstanding: [], bought: 0, now: NOW });
  const p = L.livePayload({ event: "update", contentState: state, now: NOW, staleAt: NOW + 3600_000 });
  assert.equal(p.aps.event, "update");
  assert.equal(p.aps.timestamp, NOW / 1000);
  assert.equal(p.aps["stale-date"], NOW / 1000 + 3600);
  assert.equal(p.aps["attributes-type"], undefined);
  assert.equal(p.aps["dismissal-date"], undefined);
});

check("start payload carries attributes and a required alert", () => {
  const state = L.tonightState({ dinner: { kind: "order", title: "Pizza" }, event: null, members: [], answers: [], away: [], now: NOW });
  const p = L.livePayload({
    event: "start", contentState: state, now: NOW, attributesType: "TonightAttributes",
    attributes: { homeId: "h", homeName: "Ev", day: "2026-12-03" }, alert: L.tonightAlert(state),
  });
  assert.equal(p.aps["attributes-type"], "TonightAttributes");
  assert.deepEqual(p.aps.attributes, { homeId: "h", homeName: "Ev", day: "2026-12-03" });
  assert.deepEqual(p.aps.alert, { title: "Tonight", body: "Ordering Pizza" });
});

check("a push-to-start asks for the update token; an update does not", () => {
  const state = L.tonightState({ dinner: null, event: null, members: [], answers: [], away: [], now: NOW });
  const start = L.livePayload({ event: "start", contentState: state, now: NOW, attributesType: "T", attributes: {} });
  assert.equal(start.aps["input-push-token"], 1);
  const update = L.livePayload({ event: "update", contentState: state, now: NOW });
  assert.equal(update.aps["input-push-token"], undefined);
});

// --- Tonight's clock ----------------------------------------------------------

check("tonightClock: device zone gives local hour, day and 23:00 there", () => {
  const now = Date.UTC(2026, 11, 3, 13, 30); // 16:30 in Istanbul
  const c = L.tonightClock(now, { timeZone: IST });
  assert.equal(c.hour, 16);
  assert.equal(c.day, "2026-12-03");
  assert.equal(new Date(c.endsAt).toISOString(), "2026-12-03T20:00:00.000Z");
  assert.equal(c.offset, 180);
  assert.ok(L.inTonightWindow(c));
});

check("tonightClock: DST is exact by zone (New York, summer and winter)", () => {
  const summer = L.tonightClock(Date.UTC(2026, 6, 1, 20, 15), { timeZone: NY });
  assert.equal(summer.hour, 16);
  assert.equal(new Date(summer.endsAt).toISOString(), "2026-07-02T03:00:00.000Z");
  const winter = L.tonightClock(Date.UTC(2026, 0, 15, 20, 15), { timeZone: NY });
  assert.equal(winter.hour, 15);
  assert.ok(!L.inTonightWindow(winter));
});

check("tonightClock: falls back to the house offset; unknown is null, never UTC", () => {
  const now = Date.UTC(2026, 11, 3, 15, 0);
  const c = L.tonightClock(now, { offset: 60 });
  assert.equal(c.hour, 16);
  assert.equal(c.day, "2026-12-03");
  assert.equal(new Date(c.endsAt).toISOString(), "2026-12-03T22:00:00.000Z");
  assert.equal(L.tonightClock(now, {}), null);
  assert.equal(L.tonightClock(now, { timeZone: null, offset: null }), null);
  assert.ok(!L.inTonightWindow(null));
  const bad = L.tonightClock(now, { timeZone: "Not/AZone", offset: 60 });
  assert.equal(bad.hour, 16, "an unknown zone falls through to the offset");
});

check("tonightClock: the day rolls at local midnight (Auckland)", () => {
  const c = L.tonightClock(Date.UTC(2026, 11, 3, 13, 0), { timeZone: "Pacific/Auckland" });
  assert.equal(c.day, "2026-12-04");
  assert.equal(c.hour, 2);
});

check("tonightEndFor: 23:00 local on a DST change day; null when unknown", () => {
  assert.equal(new Date(L.tonightEndFor("2026-03-29", { timeZone: STO })).toISOString(), "2026-03-29T21:00:00.000Z");
  assert.equal(new Date(L.tonightEndFor("2026-12-03", { offset: 180 })).toISOString(), "2026-12-03T20:00:00.000Z");
  assert.equal(L.tonightEndFor("2026-12-03", {}), null);
  assert.equal(L.tonightEndFor("nope", { offset: 0 }), null);
});

check("end payload has a dismissal date", () => {
  const state = L.shoppingState({ outstanding: [], bought: 3, now: NOW, ended: true });
  const p = L.livePayload({ event: "end", contentState: state, now: NOW, dismissAt: NOW });
  assert.equal(p.aps["dismissal-date"], NOW / 1000);
  assert.equal(p.aps["content-state"].ended, true);
});

check("fitPayload keeps a normal payload whole and under 4 KB", () => {
  const state = L.tonightState({ dinner: { kind: "cook", title: "x".repeat(200) }, event: { title: "Game night", start: NOW, end: NOW + 7200_000 }, members: [{ id: "u", name: "Ada" }], answers: [{ user_id: "u", status: "home" }], away: [], now: NOW });
  const p = L.fitPayload({ event: "update", contentState: state, now: NOW });
  assert.ok(L.byteLength(p) < 4096);
  assert.equal(p.aps["content-state"].dinner.title.length, 60);
});

check("fitPayload trims an oversized state below 4 KB", () => {
  const huge = { left: 1, bought: 0, next: Array.from({ length: 200 }, () => "ğ".repeat(40)), updatedAt: 1, ended: false, extra: "https://example.com/" + "y".repeat(5000) };
  const p = L.fitPayload({ event: "update", contentState: huge, now: NOW });
  assert.ok(L.byteLength(p) <= 4096, `size ${L.byteLength(p)}`);
  assert.equal(p.aps["content-state"].extra, null);
});

// --- Landlord page -----------------------------------------------------------

const page = {
  home: "Flat <3>",
  note: "Bathroom & kitchen",
  expires_at: NOW + 30 * 86400000,
  generated_at: NOW,
  tz: 180,
  issues: [
    {
      title: "Leak under <sink>",
      details: "Drips \"all\" night",
      area: "kitchen", category: "plumbing", severity: "urgent", status: "scheduled",
      reported_at: NOW - 86400000, due_by: null, resolved_at: null,
      visit: { starts_at: NOW + 86400000, ends_at: NOW + 90000000 },
      photos: [{ thumb: "https://s.example/t?a=1&b=2", full: "https://s.example/f" }],
      timeline: [
        { kind: "comment", author: "Ayşe", body: "<script>alert(1)</script>", from: null, to: null, at: NOW - 3600000, photos: [] },
        { kind: "status", author: "Mike", body: null, from: "reported", to: "scheduled", at: NOW - 1800000, photos: [] },
      ],
      costs: { estimate: { amount: 12345, currency: "TRY" }, spent: [{ amount: 5000, currency: "EUR" }] },
    },
  ],
};

check("landlord page escapes everything a person typed", () => {
  const html = L.renderSharePage(page);
  assert.ok(!html.includes("<script>"));
  assert.ok(html.includes("&lt;script&gt;"));
  assert.ok(html.includes("Flat &lt;3&gt;"));
  assert.ok(html.includes("Leak under &lt;sink&gt;"));
  assert.ok(html.includes("a=1&amp;b=2"));
});

check("landlord page shows status labels, the visit and costs", () => {
  const html = L.renderSharePage(page);
  assert.ok(html.includes("Visit booked"));
  assert.ok(html.includes("Mike moved it to <b>Visit booked</b>"));
  assert.ok(html.includes("Visit: "));
  assert.ok(/TRY|₺/.test(html) && html.includes("123.45"));
  assert.ok(html.includes("Urgent") && html.includes("Kitchen") && html.includes("Plumbing"));
});

check("landlord page without costs says nothing about money", () => {
  const html = L.renderSharePage({ ...page, issues: [{ ...page.issues[0], costs: null }] });
  assert.ok(!html.includes("Estimate") && !html.includes("Spent"));
});

check("formatAmount knows zero-decimal currencies", () => {
  assert.ok(L.formatAmount(1500, "JPY").includes("1,500"));
  assert.ok(L.formatAmount(1050, "EUR").includes("10.50"));
});

check("landlord page escapes a currency code (no injection through money)", () => {
  const evil = '<img src=x onerror=alert(1)>';
  const html = L.renderSharePage({
    ...page,
    issues: [{ ...page.issues[0], costs: { estimate: { amount: 100, currency: evil }, spent: [{ amount: 5, currency: evil }] } }],
  });
  assert.ok(!html.includes("<img src=x"));
  assert.ok(html.includes("&lt;img src=x"));
});

check("pageSystemBody: first names only on the landlord page", () => {
  assert.equal(L.pageSystemBody("Assigned to Mike Johnson", "Mike"), "Assigned to Mike");
  assert.equal(L.pageSystemBody("Assigned to Ayşe Yılmaz", null), "Assigned to Ayşe");
  assert.equal(L.pageSystemBody("Assigned to a member of the household", null), "Assigned to a member of the household");
  assert.equal(L.pageSystemBody("Raised to urgent", null), "Raised to urgent");
  assert.equal(L.pageSystemBody("Unassigned", null), "Unassigned");
});

check("gone page is a plain refusal", () => {
  assert.ok(L.renderGonePage().includes("doesn't work any more"));
});

console.log(`${passed} passed, ${failed} failed`);
if (failed > 0) process.exit(1);
