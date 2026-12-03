// Unit tests for a movie round's phases: convex/lib/movieRound.ts.
// Run: node scripts/test-movie-round.mjs  (bundles it with esbuild first)
import { build } from "esbuild";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const here = dirname(fileURLToPath(import.meta.url));
const out = join(mkdtempSync(join(tmpdir(), "nz-round-")), "bundle.mjs");
await build({
  entryPoints: [join(here, "..", "convex/lib/movieRound.ts")],
  bundle: true, format: "esm", platform: "node", outfile: out, logLevel: "error",
});
const L = await import(pathToFileURL(out).href);

let passed = 0, failed = 0;
function check(name, fn) {
  try { fn(); passed++; } catch (e) { failed++; console.log(`FAIL ${name}\n  ${e.message.split("\n").join("\n  ")}`); }
}

const items = [
  { external_id: "a", label: "Alien", order: 0 },
  { external_id: "b", label: "Brazil", order: 1, thumbnail_url: "https://x/b.jpg" },
  { external_id: "c", label: "Clue", order: 2 },
];
const answer = (user, yesTo, at = 1000) =>
  items.map((i) => ({ user_id: user, target_external_id: i.external_id, vote: yesTo.includes(i.external_id), created: at, updated: at }));

check("nobody voted: voting, no result", () => {
  const p = L.roundProgress({ items, votes: [], members: ["m", "z"] });
  assert.equal(p.complete, false);
  assert.deepEqual(p.finished, []);
  assert.equal(p.result, null);
});

check("one finished, other not: waiting on the other", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), answer("z", [])[0]], members: ["m", "z"] });
  assert.deepEqual(p.finished, ["m"]);
  assert.equal(p.complete, false);
});

check("both finished, yeses on different films: decided, closest", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a", "b"]), ...answer("z", ["b", "c"], 2000)], members: ["m", "z"] });
  assert.equal(p.complete, true);
  assert.equal(p.result.external_id, "b");
  assert.equal(p.result.agreed, true);
  assert.equal(p.result.yes, 2);
  assert.equal(p.result.thumbnail_url, "https://x/b.jpg");
  assert.equal(p.lastVoteAt, 2000);
});

check("tie on count goes to the earlier card", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["c"]), ...answer("z", ["a"])], members: ["m", "z"] });
  assert.equal(p.result.external_id, "a");
  assert.equal(p.result.agreed, false);
});

check("nobody said yes: decided with no result", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", []), ...answer("z", [])], members: ["m", "z"] });
  assert.equal(p.complete, true);
  assert.equal(p.result, null);
});

check("a member who left doesn't count", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), ...answer("gone", ["b", "c"])], members: ["m"] });
  assert.equal(p.complete, true);
  assert.equal(p.result.external_id, "a");
});

check("someone who joined after the start doesn't hold it up", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), ...answer("z", ["a"])], members: ["m", "z", "new"], startedWith: ["m", "z"] });
  assert.deepEqual(p.required, ["m", "z"]);
  assert.equal(p.complete, true);
});

check("old round without startedWith waits for the whole house", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), ...answer("z", ["a"])], members: ["m", "z", "new"] });
  assert.equal(p.complete, false);
});

check("an empty round is never complete", () => {
  const p = L.roundProgress({ items: [], votes: [], members: ["m"] });
  assert.equal(p.complete, false);
});

check("phasePatch: nothing moved writes nothing", () => {
  const p = L.roundProgress({ items, votes: [answer("m", [])[0]], members: ["m", "z"] });
  assert.equal(L.phasePatch({ finished_ids: [] }, p, 5000), null);
  assert.equal(L.phasePatch({}, p, 5000), null);
});

check("phasePatch: decided_at is the last vote, kept once set", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), ...answer("z", ["a"], 3000)], members: ["m", "z"] });
  const patch = L.phasePatch({}, p, 9999);
  assert.equal(patch.decided_at, 3000);
  assert.equal(patch.result.external_id, "a");
  assert.equal(L.phasePatch({ finished_ids: ["z", "m"], decided_at: 3000, result: patch.result }, p, 9999), null);
});

check("phasePatch: decided by somebody leaving is stamped now", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"], 3000)], members: ["m"] });
  assert.equal(L.phasePatch({ finished_ids: ["m"] }, p, 9999, "now").decided_at, 9999);
  // Once stamped, it keeps its stamp.
  assert.equal(L.phasePatch({ finished_ids: ["m"], decided_at: 5000 }, p, 9999, "now").decided_at, 5000);
});

check("phasePatch: an undo un-decides", () => {
  const p = L.roundProgress({ items, votes: [...answer("m", ["a"]), ...answer("z", ["a"]).slice(1)], members: ["m", "z"] });
  const patch = L.phasePatch({ finished_ids: ["m", "z"], decided_at: 3000, result: { external_id: "a", yes: 2, agreed: true } }, p, 9999);
  assert.deepEqual(patch.finished_ids, ["m"]);
  assert.equal(patch.decided_at, undefined);
  assert.equal(patch.result, undefined);
});

const H = 3600_000;
check("sweep keeps a fresh round", () => {
  assert.equal(L.sweepVerdict({ now: 10 * H, created: 9 * H, lastVoteAt: 0 }), "keep");
});
check("sweep closes a decided round after the evening", () => {
  assert.equal(L.sweepVerdict({ now: 10 * H, created: 1 * H, decidedAt: 4 * H, lastVoteAt: 4 * H }), "closeDecided");
  assert.equal(L.sweepVerdict({ now: 10 * H, created: 1 * H, decidedAt: 5 * H, lastVoteAt: 5 * H }), "keep");
});
check("sweep closes a round untouched for a day", () => {
  assert.equal(L.sweepVerdict({ now: 30 * H, created: 1 * H, updated: 2 * H, lastVoteAt: 5 * H }), "closeIdle");
  assert.equal(L.sweepVerdict({ now: 28 * H, created: 1 * H, updated: 2 * H, lastVoteAt: 5 * H }), "keep");
});

console.log(`${passed} passed, ${failed} failed`);
if (failed) process.exit(1);
