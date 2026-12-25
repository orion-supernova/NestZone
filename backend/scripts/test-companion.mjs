// Unit tests for living Nestie: the visitors' calendar (convex/lib/visitors.ts),
// the three acts, names and the push cap (lib/companion.ts, lib/companionVote.ts),
// and `companion:care`, `rename`, `forHome`, `album` and `sweepThirsty` run
// whole against a small in-memory database, so what is checked is the real
// handler. Never contacts the deployment.
// Run: node scripts/test-companion.mjs  (bundles them with esbuild first)
import { build } from "esbuild";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const here = dirname(fileURLToPath(import.meta.url));
const out = join(mkdtempSync(join(tmpdir(), "nz-companion-")), "bundle.mjs");
await build({
  stdin: {
    contents: `
      export * from "./convex/lib/visitors.ts";
      export * from "./convex/lib/companion.ts";
      export * from "./convex/lib/companionVote.ts";
      export { CATALOG } from "./convex/lib/companionData.ts";
      export * as C from "./convex/companion.ts";
      export { default as schema } from "./convex/schema.ts";
      export { getFunctionName } from "convex/server";`,
    resolveDir: join(here, ".."),
    loader: "ts",
  },
  bundle: true, format: "esm", platform: "node", outfile: out, logLevel: "error",
});
const L = await import(pathToFileURL(out).href);
const { C } = L;

let passed = 0, failed = 0;
async function check(name, fn) {
  try { await fn(); passed++; } catch (e) { failed++; console.log(`FAIL ${name}\n  ${(e.stack ?? String(e)).split("\n").slice(0, 12).join("\n  ")}`); }
}

const MIN = 60_000, HOUR = 60 * MIN, DAY = 24 * HOUR;
const HOMES = Array.from({ length: 60 }, (_, i) => `jh7${(i * 7919).toString(36)}home${i}`);
const daysFrom = (day, n) => Array.from({ length: n }, (_, i) => L.addDays(day, i));
const gap = (a, b) => L.daysBetween(a.day, b.day);

// --- Visitors ----------------------------------------------------------------

// 2026-01-01 is mid-cycle: the first edition starts at the next one.
const FIRST = (() => { let d = "2026-01-01"; while ((Date.parse(d) / DAY) % 14) d = L.addDays(d, 1); return d; })();

await check("visits: the same house and day always give the same answer", () => {
  for (const h of HOMES.slice(0, 5)) for (const d of daysFrom("2026-12-20", 30)) assert.deepEqual(L.visitsFor(h, d), L.visitsFor(h, d));
});
await check("visits: six a cycle, at most one a day, one to four days apart over every edge", () => {
  for (const h of HOMES) {
    const all = daysFrom(FIRST, 14 * 60).map((d) => L.visitsFor(h, d));
    assert.ok(all.every((v) => v.length <= 1));
    for (let c = 0; c < 60; c++) assert.equal(all.slice(c * 14, c * 14 + 14).flat().length, 6);
    const visits = all.flat();
    for (let i = 1; i < visits.length; i++) {
      const g = gap(visits[i - 1], visits[i]);
      assert.ok(g >= 1 && g <= 4, `${h}: ${g} days`);
    }
  }
});
await check("visits: nobody comes back until all have been, nor twice running", () => {
  for (const h of HOMES) {
    const who = daysFrom(FIRST, 14 * 60).flatMap((d) => L.visitsFor(h, d)).map((v) => v.visitor);
    for (let i = 0; i < who.length; i += 6) assert.equal(new Set(who.slice(i, i + 6)).size, 6);
    for (let i = 1; i < who.length; i++) assert.notEqual(who[i], who[i - 1]);
  }
});
await check("visits: houses differ, and seeds are whole numbers a phone can hold", () => {
  const plans = new Set(HOMES.map((h) => JSON.stringify(daysFrom("2026-12-25", 28).flatMap((d) => L.visitsFor(h, d).map((v) => v.visitor + d)))));
  assert.equal(plans.size, HOMES.length);
  for (const d of daysFrom("2026-12-25", 60)) for (const v of L.visitsFor(HOMES[0], d)) assert.ok(Number.isInteger(v.seed) && v.seed >= 0 && v.seed < 2 ** 32);
});
await check("visits: a new edition leaves the past alone and starts on a cycle", () => {
  const from = "2027-03-03";
  const editions = [...L.EDITIONS, { from, visitors: ["moth", "wren", "frog", "beetle"] }];
  const old = new Set(L.EDITIONS[0].visitors);
  for (const h of HOMES.slice(0, 10)) {
    let switched = false;
    for (const d of daysFrom("2026-12-01", 300)) {
      const v = L.visitsFor(h, d, editions);
      if (d < from) assert.deepEqual(v, L.visitsFor(h, d));
      assert.equal(v.length, L.visitsFor(h, d).length);
      if (v[0] && !old.has(v[0].visitor)) switched = true;
      else if (v[0]) assert.ok(!switched && L.daysBetween(from, d) < 14);
    }
    assert.ok(switched);
  }
});
await check("visits: none before the first edition, none for a bad day", () => {
  assert.deepEqual(daysFrom("2025-06-01", 60).flatMap((d) => L.visitsFor(HOMES[0], d)), []);
  assert.deepEqual(L.visitsFor(HOMES[0], "someday"), []);
});
await check("visits: no offset, no visits", () => assert.deepEqual(L.visitsAround(HOMES[0], Date.now(), undefined), []));
await check("visits: whole house days, yesterday to a week ahead, at the far offsets", () => {
  const edge = Date.parse("2026-12-25T10:00:00Z"); // midnight at +14, 22:00 the day before at -12
  for (const tz of [-720, -210, 0, 345, 840]) {
    for (const now of [edge - 1, edge, edge + 12 * HOUR]) {
      const today = L.dayOf(now, tz);
      for (const h of HOMES) {
        const got = L.visitsAround(h, now, tz);
        const want = daysFrom(L.addDays(today, -1), 9).flatMap((d) => L.visitsFor(h, d));
        assert.deepEqual(got.map((v) => [v.id, L.dayOf(v.from, tz), v.seed]), want.map((v) => [v.visitor, v.day, v.seed]));
        for (const v of got) {
          assert.equal(v.until - v.from, DAY);
          assert.equal(new Date(v.from + tz * MIN).getUTCHours(), 0);
        }
      }
    }
  }
});
await check("visits: never an animal the shop has", () => {
  const sold = new Set([...L.CATALOG.species, ...L.CATALOG.decor].map((s) => s.id));
  for (const e of L.EDITIONS) {
    assert.ok(e.visitors.length >= 3);
    for (const id of e.visitors) assert.ok(!sold.has(id), id);
  }
});

// --- Acts --------------------------------------------------------------------

await check("default act: a pat for every pet, water for every plant and any undecided seed", () => {
  for (const s of L.CATALOG.species) {
    assert.equal(L.defaultAct(s.id, false), s.isPet ? "cuddle" : "nourish");
    assert.equal(L.defaultAct(s.id, true), "nourish");
  }
});
await check("freshenActs: ten minutes, unless new to this person today", () => {
  const one = L.freshenActs(undefined, { act: "nourish", at: 0, user_id: "m" }, true);
  assert.deepEqual(one, [{ act: "nourish", at: 0, user_id: "m" }]);
  assert.equal(L.freshenActs(one, { act: "nourish", at: 10 * MIN, user_id: "m" }, false), null);
  assert.equal(L.freshenActs(one, { act: "nourish", at: 10 * MIN + 1, user_id: "m" }, false)[0].at, 10 * MIN + 1);
  assert.deepEqual(L.freshenActs(one, { act: "nourish", at: 5, user_id: "z" }, true), [{ act: "nourish", at: 5, user_id: "z" }]);
  assert.equal(L.freshenActs(one, { act: "cuddle", at: 5, user_id: "m" }, true).length, 2);
});
await check("growth: acts change no tally, and care never passes 2 a day", () => {
  const row = (user, acts) => ({ kind: "care", at: 1, user_id: user, weight: 1, ...(acts ? { acts } : {}) });
  const chore = { kind: "chore", at: 2, user_id: "m", weight: 1 };
  assert.deepEqual(
    L.dayTally([row("m", ["nourish", "delight", "cuddle"]), row("z", ["cuddle"]), chore]),
    L.dayTally([row("m"), row("z"), chore]),
  );
  for (let n = 0; n <= 20; n++) assert.ok(L.careGrowth(n) <= 2);
});

// --- Names -------------------------------------------------------------------

const refused = (raw) => assert.throws(() => L.cleanName(raw), (e) => e.data?.code === "INVALID", JSON.stringify(raw));
await check("names: trimmed, empty clears", () => {
  assert.equal(L.cleanName("  Limon \n"), "Limon");
  assert.equal(L.cleanName(""), undefined);
  assert.equal(L.cleanName("  \n "), undefined);
  assert.equal(L.cleanName("Şı\u0307ğ Öküz"), "Şı\u0307ğ Öküz".normalize("NFC"));
});
await check("names: 24 as a person counts them", () => {
  const family = "👨‍👩‍👧‍👦", flag = "🇹🇷", england = "🏴󠁧󠁢󠁥󠁮󠁧󠁿";
  for (const one of ["a", "é", "e\u0301\u0302", family, flag, england, "👍🏽", "ğ"]) {
    assert.equal(L.characters(one), 1, one);
    assert.ok(L.cleanName(one.repeat(24)), one);
    refused(one.repeat(25));
  }
  refused("a" + "\u0301".repeat(2000));
});
await check("names: control characters, line breaks, direction overrides and nothing to see are refused", () => {
  for (const bad of ["a\nb", "a\tb", "a\u0000b", "a\u2028b", "a\u0085b", "\u202Eabc", "a\u2066b", "\u200B", "\u200D\u200D", "\u3164", "\u0301"]) refused(bad);
  assert.equal(L.cleanName("می\u200Cخواهم"), "می\u200Cخواهم");
});
await check("names: the count by hand agrees with the segmenter", () => {
  for (const s of ["Limon", "Çiçek Şıkır", "e\u0301a\u0302", "👨‍👩‍👧‍👦🇹🇷🇸🇪x", "👍🏽👍", "🏴󠁧󠁢󠁥󠁮󠁧󠁿!", "❤️‍🔥 1️⃣", "می\u200Cخواهم", ""]) {
    assert.equal(L.charactersByHand(s), L.characters(s), s);
  }
});

// --- The push cap ------------------------------------------------------------

await check("cap: one a day, two ordinary in seven days, the eighth day free again", () => {
  const d = (n) => L.addDays("2026-12-01", n);
  let sent = L.withNote(undefined, d(0), "thirsty");
  assert.equal(L.mayNudge(undefined, d(0)), true);
  assert.equal(L.mayNudge(sent, d(0)), false);
  assert.equal(L.mayNudge(sent, d(1)), true);
  sent = L.withNote(sent, d(1), "care");
  for (let n = 2; n < 7; n++) assert.equal(L.mayNudge(sent, d(n)), false, `day ${n}`);
  assert.equal(L.mayNudge(sent, d(7)), true);
  assert.deepEqual(L.withNote(sent, d(7), "care"), [{ day: d(1), key: "care" }, { day: d(7), key: "care" }]);
});
await check("cap: milestones hold back that day only and are not counted", () => {
  const d = (n) => L.addDays("2026-12-01", n);
  let sent = L.withNote(L.withNote(undefined, d(0), "ready"), d(0), "vote");
  sent = L.withNote(sent, d(1), "arrived");
  assert.equal(L.mayNudge(sent, d(1)), false);
  assert.equal(L.mayNudge(sent, d(2)), true);
  assert.equal(L.mayNudge(L.withNote(sent, d(2), "care"), d(3)), true);
});
await check("cap over a year of trying daily: never three in any seven days", () => {
  let sent, days = [];
  for (const day of daysFrom("2026-01-01", 365)) if (L.mayNudge(sent, day)) { sent = L.withNote(sent, day, "care"); days.push(day); }
  for (let i = 2; i < days.length; i++) assert.ok(L.daysBetween(days[i - 2], days[i]) >= 7);
  assert.ok(sent.length <= 2);
});

// --- The handlers, whole, in memory ------------------------------------------

/** Just enough of Convex's database for these handlers: index ranges, order, first/take/unique/paginate. */
function world({ members = ["m", "z"], species = "magnolia", now, startedAt = now, companion = {}, house = {} } = {}) {
  const tables = new Map();
  const table = (t) => tables.get(t) ?? tables.set(t, []).get(t);
  const clone = (x) => (x === undefined ? undefined : structuredClone(x));
  const indexes = JSON.parse(L.schema.export()).tables;
  const fieldsOf = (t, name) => {
    const found = indexes.find((x) => x.tableName === t)?.indexes.find((i) => i.indexDescriptor === name);
    assert.ok(found, `no index ${t}.${name}`);
    return found.fields;
  };
  const w = { now, writes: 0, scheduled: [], user: "m" };
  const all = () => [...tables.values()].flat();
  const db = {
    get: async (id) => clone(all().find((d) => d._id === id)) ?? null,
    insert: async (t, doc) => { w.writes++; const _id = `${t}:${table(t).length}`; table(t).push(clone({ _id, _creationTime: w.now, ...doc })); return _id; },
    patch: async (id, p) => {
      w.writes++;
      const doc = all().find((d) => d._id === id);
      for (const [k, x] of Object.entries(clone(p))) x === undefined ? delete doc[k] : (doc[k] = x);
    },
    delete: async (id) => { w.writes++; for (const rows of tables.values()) { const i = rows.findIndex((d) => d._id === id); if (i >= 0) rows.splice(i, 1); } },
    query: (t) => {
      let rows = [...table(t)], fields = [], sign = 1;
      const result = () => clone([...rows].sort((a, b) => {
        for (const f of [...fields, "_creationTime"]) if (a[f] !== b[f]) return sign * (a[f] === undefined || a[f] < b[f] ? -1 : 1);
        return 0;
      }));
      const q = {
        withIndex: (name, range) => {
          fields = fieldsOf(t, name);
          const keep = (test) => (f, x) => { assert.ok(fields.includes(f)); rows = rows.filter((d) => test(d[f], x)); return r; };
          const r = { eq: keep((a, b) => a === b), gte: keep((a, b) => a >= b), gt: keep((a, b) => a > b), lte: keep((a, b) => a <= b), lt: keep((a, b) => a < b) };
          range?.(r);
          return q;
        },
        order: (o) => { sign = o === "desc" ? -1 : 1; return q; },
        first: async () => result()[0] ?? null,
        unique: async () => { assert.ok(rows.length <= 1); return result()[0] ?? null; },
        take: async (n) => result().slice(0, n),
        paginate: async () => ({ page: result(), isDone: true, continueCursor: "" }),
      };
      return q;
    },
  };
  const ctx = {
    db,
    auth: { getUserIdentity: async () => ({ subject: `${w.user}|session` }) },
    scheduler: {
      runAfter: async (_, fn, args) => w.scheduled.push({ fn: L.getFunctionName(fn), args }),
      runAt: async (_, fn, args) => w.scheduled.push({ fn: L.getFunctionName(fn), args }),
    },
  };
  for (const [id, name] of [["m", "Maya"], ["z", "Leo"], ["x", "Kim"]]) table("users").push({ _id: id, _creationTime: 0, name });
  table("homes").push({ _id: "home", _creationTime: 0, members });
  table("companions").push({
    _id: "c", _creationTime: 0, home_id: "home", uuid: "U", species, seed: "home-0", started_at: startedAt, status: "growing",
    points: 0, paid_stage: 0, tz_offset: 180, origin: "server", created: startedAt, ...companion,
  });
  table("companion_homes").push({
    _id: "h", _creationTime: 0, home_id: "home", leaves: 0, sparkles: 0, welcomed: true, owned_decor: [], owned_species: [],
    layout: { tree: [] }, album_count: 0, current_id: "c", tz_offset: 180, created: 0, updated: 0, ...house,
  });
  const run = async (fn, args, user = "m") => {
    w.user = user;
    const real = Date.now;
    Date.now = () => w.now;
    try { return await fn._handler(ctx, args); } finally { Date.now = real; }
  };
  return Object.assign(w, {
    table, run,
    care: (user, act) => run(C.care, { homeId: "home", ...(act !== undefined ? { act } : {}) }, user),
    forHome: (user) => run(C.forHome, { homeId: "home" }, user),
    sweep: () => run(C.sweepThirsty, { now: w.now }),
    pushes: () => w.scheduled.filter((s) => s.fn === "push:notifyHome").map((s) => s.args),
    companion: () => table("companions")[0],
    house: () => table("companion_homes")[0],
  });
}
const NOON = Date.parse("2026-12-10T09:00:00Z"); // 12:00 at +3
process.env.COMPANION_NOTIFY = "on";

await check("care: `act` is optional, so a build that never heard of it is accepted", () => {
  const args = JSON.parse(C.care.exportArgs()).value;
  assert.equal(args.homeId.optional, false);
  assert.equal(args.act.optional, true);
  assert.deepEqual(Object.keys(args).sort(), ["act", "homeId"]);
});
await check("care: no act records the old button's, per family", async () => {
  for (const [species, extra, act] of [["magnolia", {}, "nourish"], ["kitten", {}, "cuddle"], ["kitten", { undecided: true }, "nourish"]]) {
    assert.ok(L.SPECIES.has(species));
    const w = world({ now: NOON, species, companion: extra });
    assert.deepEqual(await w.care("m"), { counted: true });
    assert.deepEqual(w.table("companion_growth")[0].acts, [act]);
    assert.deepEqual(w.companion().care_acts, [{ act, at: NOON, user_id: "m" }]);
  }
});
await check("care: growth, keys, counted and the jar are the same with and without acts", async () => {
  const live = async (acts) => {
    const w = world({ now: NOON });
    const counted = [];
    for (let day = 0; day < 20; day++) {
      w.now = NOON + day * DAY;
      for (const user of ["m", "z"]) {
        for (const act of acts) { counted.push((await w.care(user, act)).counted); w.now += MIN; }
        for (let i = acts.length; i < 3; i++) { counted.push((await w.care(user)).counted); w.now += MIN; }
      }
    }
    const bare = (rows, ...drop) => rows.map((r) => { const c = { ...r }; for (const k of drop) delete c[k]; return c; });
    return {
      counted, points: w.companion().points, stage: w.companion().paid_stage, last: w.companion().last_care_at,
      growth: bare(w.table("companion_growth"), "acts"), days: w.table("companion_days"), jar: w.table("jar_ledger"), leaves: w.house().leaves,
    };
  };
  const plain = await live([]), rich = await live(["nourish", "delight", "cuddle"]);
  assert.deepEqual(rich, plain);
  assert.ok(plain.points > 0 && plain.jar.length > 0);
  assert.equal(plain.growth[0].key, "care:c:m:2026-12-10");
  assert.equal(plain.counted.filter(Boolean).length, 40);
});
await check("care: each act once on the row, and the ten-minute rule", async () => {
  const w = world({ now: NOON });
  await w.care("m", "nourish");
  w.now += 2 * MIN;
  assert.deepEqual(await w.care("m", "delight"), { counted: false });
  assert.deepEqual(w.table("companion_growth")[0].acts, ["nourish", "delight"]);
  w.now += 1000;
  let before = w.writes;
  await w.care("m", "delight");
  assert.equal(w.writes, before, "a repeat inside a minute writes nothing");
  w.now = NOON + 13 * MIN;
  await w.care("m", "delight");
  assert.equal(w.companion().care_acts.find((a) => a.act === "delight").at, NOON + 13 * MIN);
  assert.equal(w.table("companion_growth").length, 1);
});
await check("care: two people, the same act at once: both count, the later shows", async () => {
  const w = world({ now: NOON });
  assert.equal((await w.care("m", "cuddle")).counted, true);
  assert.equal((await w.care("z", "cuddle")).counted, true);
  assert.deepEqual(w.companion().care_acts, [{ act: "cuddle", at: NOON, user_id: "z" }]);
  assert.equal(w.table("companion_days")[0].carers, 2);
  w.now += MIN;
  await w.care("m", "cuddle");
  assert.equal(w.companion().care_acts[0].user_id, "z", "not new for m today, not ten minutes old");
});
await check("care push: silent on an ordinary day, sent when it woke Nestie, once", async () => {
  const w = world({ now: NOON });
  for (let d = 0; d < 5; d++) { w.now = NOON + d * DAY; await w.care("m"); }
  assert.deepEqual(w.pushes(), []);
  w.now += 2 * DAY; await w.care("m");
  assert.deepEqual(w.pushes(), [], "two quiet days is not thirsty");
  w.now += 3 * DAY; await w.care("m", "delight"); await w.care("z"); await w.care("m");
  assert.equal(w.pushes().length, 1);
  const push = w.pushes()[0];
  assert.equal(push.title, "Maya woke Nestie up");
  assert.equal(push.topic, "companion.care");
  assert.equal(push.homeId, "home");
  assert.deepEqual(w.house().notes_sent, [{ day: L.dayOf(w.now, 180), key: "care" }]);
});
await check("care push: something the house did keeps it awake; dozing wakes too; a seed and a house of one stay quiet", async () => {
  const chore = (at) => ({ _id: "g", _creationTime: 0, home_id: "home", companion_id: "c", key: "task:1", kind: "chore", day: L.dayOf(at, 180), at, weight: 1 });
  const awake = world({ now: NOON, startedAt: NOON - 9 * DAY });
  awake.table("companion_growth").push(chore(NOON - DAY));
  await awake.care("m");
  assert.equal(awake.pushes().length, 0);
  const dozing = world({ now: NOON, startedAt: NOON - 9 * DAY });
  await dozing.care("m");
  assert.equal(dozing.pushes().length, 1);
  const seed = world({ now: NOON, startedAt: NOON - 9 * DAY, companion: { undecided: true } });
  await seed.care("m");
  assert.equal(seed.pushes().length, 0);
  const alone = world({ now: NOON, startedAt: NOON - 9 * DAY, members: ["m"] });
  await alone.care("m");
  assert.equal(alone.pushes().length, 0);
  assert.equal(alone.house().notes_sent, undefined);
});
await check("care push: gives way to `ready` going out in the same write", async () => {
  const w = world({ now: NOON, startedAt: NOON - 9 * DAY, companion: { points: 64 } });
  await w.care("m");
  assert.deepEqual(w.pushes().map((p) => p.topic), ["companion.ready"]);
  assert.deepEqual(w.house().notes_sent.map((n) => n.key), ["ready"]);
});
await check("thirsty: once a stretch in the evening, and one held back by the cap asks later", async () => {
  const evening = Date.parse("2026-12-10T16:00:00Z"); // 19:00 at +3
  const w = world({ now: evening, startedAt: evening - 3 * DAY });
  await w.sweep(); w.now += HOUR; await w.sweep();
  assert.deepEqual(w.pushes().map((p) => p.topic), ["companion.thirsty"]);
  const capped = world({ now: evening, startedAt: evening - 3 * DAY, house: { notes_sent: [{ day: "2026-12-04", key: "care" }, { day: "2026-12-07", key: "care" }] } });
  await capped.sweep();
  assert.equal(capped.pushes().length, 0);
  assert.equal(capped.companion().notified, undefined);
  capped.now += DAY; await capped.sweep(); await capped.sweep();
  assert.equal(capped.pushes().length, 1);
  assert.equal(capped.companion().notified.length, 1);
});
await check("COMPANION_NOTIFY off: no push, nothing counted, the thirsty stretch still marked", async () => {
  process.env.COMPANION_NOTIFY = "off";
  try {
    const evening = Date.parse("2026-12-10T16:00:00Z");
    const w = world({ now: evening, startedAt: evening - 3 * DAY });
    await w.sweep(); await w.care("m");
    assert.equal(w.pushes().length, 0);
    assert.equal(w.house().notes_sent, undefined);
    assert.equal(w.companion().notified.length, 1);
  } finally { process.env.COMPANION_NOTIFY = "on"; }
});
await check("forHome: acts, name and visits, and an old care row without acts", async () => {
  const w = world({ now: NOON });
  await w.care("m", "delight");
  w.table("companion_growth").push({ _id: "old", _creationTime: 0, home_id: "home", companion_id: "c", key: "care:c:z:x", kind: "care", day: "2026-12-10", at: NOON - 1, user_id: "z", weight: 1 });
  const r = await w.forHome("z");
  assert.deepEqual(r.current.acts, [{ act: "delight", at: NOON, userId: "m" }]);
  assert.equal(r.current.name, null);
  assert.deepEqual(r.recent, [{ kind: "care", at: NOON, userId: "m", acts: ["delight"] }, { kind: "care", at: NOON - 1, userId: "z" }]);
  assert.deepEqual(r.visits, L.visitsAround("home", NOON, 180));
  assert.ok(r.visits.length >= 2);
  delete w.house().tz_offset;
  assert.deepEqual((await w.forHome("m")).visits, []);
  w.table("companion_homes").length = 0;
  const none = await w.forHome("m");
  assert.equal(none.house, null);
  assert.deepEqual(none.visits, []);
});
await check("rename: anybody in the house, cleared by empty, kept in the album, never pushed", async () => {
  const w = world({ now: NOON, startedAt: NOON - 7 * DAY, companion: { points: 64 } });
  const rename = (name, user) => w.run(C.rename, { homeId: "home", name }, user);
  assert.deepEqual(await rename("  Limon ", "z"), { name: "Limon" });
  assert.equal((await w.forHome("m")).current.name, "Limon");
  assert.deepEqual(await rename("", "m"), { name: null });
  assert.equal(w.companion().name, undefined);
  await assert.rejects(rename("a\nb", "m"), (e) => e.data?.code === "INVALID");
  await assert.rejects(rename("Limon", "x"), /Not a member/);
  await rename("Limon", "m");
  await w.run(C.graduate, { homeId: "home", companionId: "c" }, "m");
  const album = await w.run(C.album, { homeId: "home" }, "z");
  assert.deepEqual(album.map((g) => g.name), ["Limon"]);
  const after = await w.forHome("z");
  assert.equal(after.missed.name, "Limon");
  assert.equal(after.current.name, null, "the next one starts without");
  assert.ok(!JSON.stringify(w.scheduled).includes("Limon"));
  w.house().current_id = undefined;
  await assert.rejects(rename("Limon", "m"), /Nothing is growing/);
});

console.log(`${passed} passed, ${failed} failed`);
if (failed) process.exit(1);
