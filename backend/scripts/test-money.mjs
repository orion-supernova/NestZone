// Unit tests for convex/lib/money.ts: splits, several payers, itemized
// receipts, presence and away weights, the bill calendar, conversion, CSV and
// the monthly report's clock.
// Run: node scripts/test-money.mjs  (bundles it with esbuild first)
import { build } from "esbuild";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const here = dirname(fileURLToPath(import.meta.url));
const out = join(mkdtempSync(join(tmpdir(), "nz-money-")), "bundle.mjs");
await build({
  stdin: {
    contents: `export * from "./convex/lib/money.ts";`,
    resolveDir: join(here, ".."),
    loader: "ts",
  },
  bundle: true, format: "esm", platform: "node", outfile: out, logLevel: "error",
});
const M = await import(pathToFileURL(out).href);
// occurrenceMoney lives beside its mutations; bundled the same way (the
// Convex server module loads in node, nothing runs).
const outR = join(dirname(out), "recurring.mjs");
await build({
  stdin: {
    contents: `export { occurrenceMoney } from "./convex/financeRecurring.ts";`,
    resolveDir: join(here, ".."),
    loader: "ts",
  },
  bundle: true, format: "esm", platform: "node", outfile: outR, logLevel: "error",
});
const R = await import(pathToFileURL(outR).href);

let passed = 0, failed = 0;
function check(name, fn) {
  try { fn(); passed++; } catch (e) { failed++; console.log(`FAIL ${name}\n  ${e.message.split("\n").join("\n  ")}`); }
}
const sum = (rows) => rows.reduce((a, r) => a + r.amount, 0);
const by = (rows) => Object.fromEntries(rows.map((r) => [r.user_id, r.amount]));
const A = "userA", B = "userB", C = "userC";

// --- Splits -----------------------------------------------------------------
check("splitEvenly 1000/3", () => assert.deepEqual(by(M.splitEvenly(1000, [A, B, C])), { userA: 334, userB: 333, userC: 333 }));
check("splitByWeight 60/40", () => assert.deepEqual(by(M.splitByWeight(1001, [{ user_id: A, weight: 60 }, { user_id: B, weight: 40 }])), { userA: 601, userB: 400 }));
check("resolveSplits exact refuses a wrong sum", () => assert.throws(() => M.resolveSplits(100, "exact", [], undefined, [{ userId: A, amount: 60 }, { userId: B, amount: 30 }])));
check("requireAmount refuses cents with fractions", () => assert.throws(() => M.requireAmount(10.5)));

// --- Several payers ---------------------------------------------------------
check("normalizePayers keeps several, largest is paid_by", () => {
  const r = M.normalizePayers(1000, [{ userId: A, amount: 400 }, { userId: B, amount: 600 }]);
  assert.equal(r.paidBy, B);
  assert.equal(sum(r.payers), 1000);
});
check("normalizePayers merges duplicates into one payer", () => {
  const r = M.normalizePayers(1000, [{ userId: A, amount: 400 }, { userId: A, amount: 600 }]);
  assert.equal(r.paidBy, A);
  assert.equal(r.payers, undefined);
});
check("normalizePayers refuses parts that do not add up", () => assert.throws(() => M.normalizePayers(1000, [{ userId: A, amount: 400 }])));
check("normalizePayers ties go to the first", () => assert.equal(M.normalizePayers(1000, [{ userId: A, amount: 500 }, { userId: B, amount: 500 }]).paidBy, A));
check("scalePayers keeps the proportion and the sum", () => {
  const r = M.scalePayers([{ user_id: A, amount: 400 }, { user_id: B, amount: 600 }], 1001);
  assert.equal(sum(r), 1001);
  assert.deepEqual(by(r), { userA: 400, userB: 601 });
});
check("netBalances credits each payer", () => {
  const { net, paid } = M.netBalances(
    [{ amount: 900, paid_by: B, payers: [{ user_id: A, amount: 300 }, { user_id: B, amount: 600 }], splits: M.splitEvenly(900, [A, B, C]) }],
    [{ from_user: C, to_user: B, amount: 100 }],
  );
  assert.equal(paid.get(A), 300);
  assert.equal(net.get(A), 0);
  assert.equal(net.get(B), 300 - 100);
  assert.equal(net.get(C), -300 + 100);
  assert.equal([...net.values()].reduce((a, b) => a + b, 0), 0);
});
check("netBalances without payers is paid_by for all", () => {
  const { net } = M.netBalances([{ amount: 100, paid_by: A, splits: [{ user_id: B, amount: 100 }] }], []);
  assert.equal(net.get(A), 100);
  assert.equal(net.get(B), -100);
});

// --- Itemized receipts ------------------------------------------------------
check("itemized: tax shared in proportion, sums to the total", () => {
  const items = M.cleanItems([
    { name: "Pizza", amount: 1200, assignedTo: [A] },
    { name: "Salad", amount: 800, assignedTo: [B] },
  ]);
  const r = M.itemizedSplits(2200, items, [A, B]);
  assert.equal(sum(r), 2200);
  assert.deepEqual(by(r), { userA: 1320, userB: 880 });
});
check("itemized: unassigned line shared by everyone", () => {
  const items = M.cleanItems([
    { name: "Wine", amount: 900 },
    { name: "Steak", amount: 1000, assignedTo: [C] },
  ]);
  const r = M.itemizedSplits(1900, items, [A, B, C]);
  assert.deepEqual(by(r), { userA: 300, userB: 300, userC: 1300 });
});
check("itemized: shared line split to the cent", () => {
  const r = M.itemizedSplits(1000, M.cleanItems([{ name: "x", amount: 1000, assignedTo: [A, B, C] }]), [A]);
  assert.equal(sum(r), 1000);
  assert.deepEqual(by(r), { userA: 334, userB: 333, userC: 333 });
});
check("itemized: a discount line lowers the total fairly", () => {
  const items = M.cleanItems([
    { name: "a", amount: 1000, assignedTo: [A] },
    { name: "b", amount: 1000, assignedTo: [B] },
    { name: "discount", amount: -200 },
  ]);
  const r = M.itemizedSplits(1800, items, [A, B]);
  assert.deepEqual(by(r), { userA: 900, userB: 900 });
});
check("itemized: total below the lines (receipt discount) still sums", () => {
  const r = M.itemizedSplits(999, M.cleanItems([{ name: "a", amount: 700, assignedTo: [A] }, { name: "b", amount: 500, assignedTo: [B] }]), [A, B]);
  assert.equal(sum(r), 999);
});
check("itemsAssigned", () => {
  assert.equal(M.itemsAssigned(M.cleanItems([{ name: "a", amount: 1 }])), false);
  assert.equal(M.itemsAssigned(M.cleanItems([{ name: "a", amount: 1, assignedTo: [A] }])), true);
  assert.equal(M.itemsAssigned(undefined), false);
});
check("cleanItems refuses an empty name and fractional cents", () => {
  assert.throws(() => M.cleanItems([{ name: "  ", amount: 1 }]));
  assert.throws(() => M.cleanItems([{ name: "a", amount: 1.5 }]));
});
check("itemized refuses lines that come to nothing", () => assert.throws(() => M.itemizedSplits(100, M.cleanItems([{ name: "a", amount: 0 }]), [A])));

// --- Presence and away ------------------------------------------------------
const week = M.daysBetween("2026-12-01", "2026-12-07", 31);
check("daysBetween", () => {
  assert.equal(week.length, 7);
  assert.equal(week[6], "2026-12-07");
  assert.deepEqual(M.daysBetween("2026-12-05", "2026-12-01", 31), []);
});
check("presence: weights are dinners home, guests count, away does not", () => {
  const answers = [
    { user_id: A, day: "2026-12-01", status: "home" },
    { user_id: A, day: "2026-12-02", status: "late", guests: 1 },
    { user_id: B, day: "2026-12-01", status: "home" },
    { user_id: B, day: "2026-12-03", status: "home" },
    { user_id: B, day: "2026-12-04", status: "out" },
    { user_id: C, day: "2026-12-09", status: "home" },
  ];
  const away = [{ user_id: B, from: "2026-12-03", to: "2026-12-05" }];
  const { weights, equal } = M.presenceWeights([A, B, C], week, answers, away);
  assert.equal(equal, false);
  assert.deepEqual(Object.fromEntries(weights.map((w) => [w.user_id, w.weight])), { userA: 3, userB: 1 });
});
check("presence: nobody answered means equal", () => {
  const { weights, equal } = M.presenceWeights([A, B], week, [], []);
  assert.equal(equal, true);
  assert.equal(weights.length, 2);
});
check("away: 30-day cycle, 10 days away", () => {
  const days = M.daysBetween("2026-11-01", "2026-11-30", 400);
  const { weights, awayDays } = M.awayWeights(
    [{ user_id: A, weight: 1 }, { user_id: B, weight: 1 }],
    days,
    [{ user_id: B, from: "2026-11-05", to: "2026-11-14" }],
  );
  assert.equal(awayDays.get(B), 10);
  const split = M.splitByWeight(5000, weights);
  assert.deepEqual(by(split), { userA: 3000, userB: 2000 });
});
check("away: everyone away all cycle keeps the base", () => {
  const days = M.daysBetween("2026-11-01", "2026-11-02", 400);
  const { weights } = M.awayWeights([{ user_id: A, weight: 2 }], days, [{ user_id: A, from: "2026-10-01", to: "2026-12-01" }]);
  assert.deepEqual(weights, [{ user_id: A, weight: 2 }]);
});

// --- The bill calendar ------------------------------------------------------
check("previousDue undoes nextDue monthly on the 31st", () => {
  const jan31 = Date.UTC(2026, 0, 31, 9);
  const feb = M.nextDue(jan31, "monthly", 31);
  assert.equal(new Date(feb).toISOString().slice(0, 10), "2026-02-28");
  const back = M.previousDue(feb, "monthly", 31);
  assert.equal(new Date(back).toISOString().slice(0, 10), "2026-01-31");
});
check("previousDue weekly", () => {
  const at = Date.UTC(2026, 11, 10);
  assert.equal(M.previousDue(at, "weekly"), at - 7 * M.DAY_MS);
});
check("nextDue in Istanbul keeps the local day", () => {
  const zone = M.zoneFor("Europe/Istanbul", undefined);
  const due = Date.UTC(2026, 0, 30, 21); // 31 Jan 00:00 local
  const next = M.nextDue(due, "monthly", 31, zone);
  assert.equal(M.localDay(next, zone), 28);
});

// --- Conversion -------------------------------------------------------------
const xml = `<?xml version="1.0"?><gesmes:Envelope><Cube><Cube time='2026-12-02'>
<Cube currency='USD' rate='1.0500'/><Cube currency='JPY' rate='160.10'/><Cube currency='TRY' rate='36.50'/><Cube currency='SEK' rate='11.40'/></Cube></Cube></gesmes:Envelope>`;
const ecb = M.parseEcbDaily(xml);
check("parseEcbDaily", () => {
  assert.equal(ecb.date, "2026-12-02");
  assert.equal(ecb.rates.length, 4);
  assert.equal(M.parseEcbDaily("<html>nope</html>"), null);
});
const rates = new Map(ecb.rates.map((r) => [r.currency, r.rate]));
check("convert EUR to USD", () => assert.equal(M.convertMinor(1000, "EUR", "USD", rates), 1050));
check("convert USD to JPY (zero decimals)", () => assert.equal(M.convertMinor(1050, "USD", "JPY", rates), 1601));
check("convert TRY to SEK", () => assert.equal(M.convertMinor(36500, "TRY", "SEK", rates), 11400));
check("convert to an unknown currency is null", () => assert.equal(M.convertMinor(100, "EUR", "XYZ", rates), null));
check("convert same currency is itself", () => assert.equal(M.convertMinor(123, "XYZ", "xyz", rates), 123));

// --- Files ------------------------------------------------------------------
check("decimalString", () => {
  assert.equal(M.decimalString(1250, "EUR"), "12.50");
  assert.equal(M.decimalString(-5, "EUR"), "-0.05");
  assert.equal(M.decimalString(1200, "JPY"), "1200");
  assert.equal(M.decimalString(1250, "KWD"), "1.250");
});
check("csvField quotes and defuses formulas", () => {
  assert.equal(M.csvField('a,"b"'), '"a,""b"""');
  assert.equal(M.csvField("=SUM(A1)"), "'=SUM(A1)");
  assert.equal(M.csvField(-12), "-12");
  assert.equal(M.csvField(null), "");
  assert.equal(M.csvLine(["x", 1, "y\nz"]), 'x,1,"y\nz"');
});

// --- The 1st's report -------------------------------------------------------
check("maybeFirstMorning", () => {
  assert.equal(M.maybeFirstMorning(Date.UTC(2026, 11, 1, 3)), true);
  assert.equal(M.maybeFirstMorning(Date.UTC(2026, 10, 30, 19)), true); // Kiribati's 1st, 09:00
  assert.equal(M.maybeFirstMorning(Date.UTC(2026, 10, 30, 12)), false);
  assert.equal(M.maybeFirstMorning(Date.UTC(2026, 11, 15, 9)), false);
});
check("firstMorning in Istanbul (UTC+3)", () => {
  assert.equal(M.firstMorning(Date.UTC(2026, 11, 1, 6), 180), true); // 09:00
  assert.equal(M.firstMorning(Date.UTC(2026, 11, 1, 9), 180), false); // 12:00
  assert.equal(M.firstMorning(Date.UTC(2026, 11, 1, 5), 180), false); // 08:00
});
check("previousMonth", () => {
  assert.deepEqual(M.previousMonth(Date.UTC(2026, 11, 1, 8), 0), { year: 2026, month: 11 });
  assert.deepEqual(M.previousMonth(Date.UTC(2027, 0, 1, 8), 0), { year: 2026, month: 12 });
  assert.deepEqual(M.previousMonth(Date.UTC(2026, 11, 31, 22), 180), { year: 2026, month: 12 }); // already Jan 1 locally
});
check("percentChange", () => {
  assert.equal(M.percentChange(110, 100), 10);
  assert.equal(M.percentChange(92, 100), -8);
  assert.equal(M.percentChange(5, 0), null);
});
check("settleTransfers clears every balance", () => {
  const t = M.settleTransfers([{ userId: A, net: 500 }, { userId: B, net: -300 }, { userId: C, net: -200 }]);
  assert.equal(t.length, 2);
  assert.equal(t.reduce((a, x) => a + x.amount, 0), 500);
});
check("formatMoney", () => {
  assert.equal(M.formatMoney(1250, "EUR"), "€12.50");
  assert.equal(M.formatMoney(12000, "EUR"), "€120");
});


// --- Review fixes -----------------------------------------------------------
check("rescalePayers drops a part that rounds to zero and collapses to one", () => {
  const r = M.rescalePayers([{ user_id: A, amount: 999 }, { user_id: B, amount: 1 }], 100);
  assert.equal(r.paidBy, A);
  assert.equal(r.payers, undefined);
});
check("rescalePayers keeps several when both survive", () => {
  const r = M.rescalePayers([{ user_id: A, amount: 400 }, { user_id: B, amount: 600 }], 2000);
  assert.equal(r.paidBy, B);
  assert.deepEqual(by(r.payers), { userA: 800, userB: 1200 });
});
const assignedLines = M.cleanItems([{ name: "a", amount: 100, assignedTo: [A] }]);
const plainLines = M.cleanItems([{ name: "a", amount: 100 }]);
check("edit: stored assigned lines decide when no split is sent", () => assert.equal(M.itemsAfterEdit(assignedLines, undefined, false), assignedLines));
check("edit: a split sent without lines drops assigned lines", () => assert.equal(M.itemsAfterEdit(assignedLines, undefined, true), undefined));
check("edit: unassigned lines stay for display", () => assert.equal(M.itemsAfterEdit(plainLines, undefined, true), plainLines));
check("edit: null removes, new lines replace", () => {
  assert.equal(M.itemsAfterEdit(assignedLines, null, false), undefined);
  assert.equal(M.itemsAfterEdit(undefined, [{ name: "b", amount: 5 }], true)[0].name, "b");
});
check("request: a part keeps it open, the rest closes it", () => {
  const first = M.applyRequestPayment(1000, 0, 400);
  assert.deepEqual(first, { paid: 400, remaining: 600, closes: false });
  assert.deepEqual(M.applyRequestPayment(1000, 400, 600), { paid: 1000, remaining: 0, closes: true });
});
check("request: zero, negative or more than owed is refused", () => {
  assert.throws(() => M.applyRequestPayment(1000, 0, 0));
  assert.throws(() => M.applyRequestPayment(1000, 0, -5));
  assert.throws(() => M.applyRequestPayment(1000, 400, 601));
});
check("request card text", () => {
  const row = { amount: 1250, currency: "EUR", status: "open" };
  assert.equal(M.paymentCardText(row), "Payment request: €12.50");
  assert.equal(M.paymentCardText({ ...row, paid_amount: 500, note: "shop" }), "Paid €5 of €12.50 · €7.50 left · shop");
  assert.equal(M.paymentCardText({ ...row, status: "paid", paid_amount: 1250 }), "Paid: €12.50");
  assert.equal(M.paymentCardText({ ...row, status: "cancelled" }), "Payment request cancelled: €12.50");
  assert.equal(M.paymentCardText({ ...row, status: "cancelled", paid_amount: 500 }), "Payment request closed: €5 of €12.50 paid");
});
check("recurring: shares narrowed to who is left, weights stored narrowed", () => {
  const rule = {
    amount: 900, paid_by: A, split_mode: "shares",
    splits: [{ user_id: A, amount: 300 }, { user_id: B, amount: 300 }, { user_id: C, amount: 300 }],
    weights: [{ user_id: A, weight: 1 }, { user_id: B, weight: 2 }, { user_id: C, weight: 1 }],
  };
  const m = R.occurrenceMoney(rule, [A, B]);
  assert.deepEqual(by(m.splits), { userA: 300, userB: 600 });
  assert.deepEqual(m.weights.map((w) => w.user_id), [A, B]);
});
check("recurring: everyone still here keeps the split and weights", () => {
  const rule = { amount: 100, paid_by: A, split_mode: "shares", splits: [{ user_id: A, amount: 50 }, { user_id: B, amount: 50 }], weights: [{ user_id: A, weight: 1 }, { user_id: B, weight: 1 }] };
  const m = R.occurrenceMoney(rule, [A, B]);
  assert.equal(m.splits, rule.splits);
  assert.equal(m.weights.length, 2);
});
check("recurring: equal and exact store no weights", () => {
  const eq = R.occurrenceMoney({ amount: 100, paid_by: A, split_mode: "equal", splits: [{ user_id: A, amount: 50 }, { user_id: C, amount: 50 }] }, [A]);
  assert.equal(eq.weights, undefined);
  assert.deepEqual(by(eq.splits), { userA: 100 });
  const ex = R.occurrenceMoney({ amount: 100, paid_by: A, split_mode: "exact", splits: [{ user_id: A, amount: 70 }, { user_id: C, amount: 30 }] }, [A, B]);
  assert.equal(ex.weights, undefined);
});
check("recurring: payer gone and no payers pauses", () => {
  assert.equal(R.occurrenceMoney({ amount: 100, paid_by: C, split_mode: "equal", splits: [{ user_id: A, amount: 100 }] }, [A]), null);
});

console.log(`${passed} passed, ${failed} failed`);
if (failed) process.exit(1);
