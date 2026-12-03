// A prep session's plan: several recipes' steps merged into one order for one
// cook (prep:plan). Pure and deterministic, so scripts/test-ingredients.mjs
// runs it under node.
//
// The heuristics, all of them:
//
// * **Duration.** Every "<n> <unit>" in a step is summed: minutes (min, mins,
//   minute(s), dakika, dk, minut, minuter) and hours (h, hr(s), hour(s), saat,
//   tim, timme, timmar). A range takes its upper end ("10-15 minutes" is 15).
//   Words count too: "half an hour" / "yarım saat" / "halvtimme" 30, "an
//   hour" / "bir saat" / "en timme" 60, and overnight ("overnight", "bir
//   gece", "akşamdan", "över natten") 480. Capped at 24 h.
// * **Passive** (the cook is free while it runs): a step with a passive
//   keyword (oven, bake, roast, simmer, rest, marinate, chill, soak, rise,
//   braise, cool, freeze, set aside, let stand; fırın, demlen, dinlen, marine,
//   buzdolabı, ıslat, mayalan, kabar, kısık ateş, soğu, beklet; ugn, sjud,
//   vila, marinera, kylskåp, blötlägg, jäs, puttra, svalna, frys) *and* at
//   least 5 minutes. A boil (boil, haşla, koka) is passive from 8 minutes.
//   A step with no time is never passive ("add the rest of the flour").
// * **Preheat.** Heating the oven is passive, 10 minutes when no time is
//   given, and runs *beside* its recipe: the steps after it start at once,
//   and only a step that needs the oven (bake, roast, oven, gratin, fırın,
//   ugn, grädda) waits until it is hot.
// * **Length.** A step is read up to 1000 characters.
// * **Active** steps with no time are counted as 5 minutes (`estimated`).
// * **Order.** A recipe's own steps stay in order, each after the one before
//   it. A passive step starts the moment its recipe reaches it and holds no
//   hands. The cook does one active step at a time: the one that can start
//   soonest, and among those the recipe with the most time still ahead of it
//   (so the step that leads into the longest bake goes first). Ties go to
//   the order the recipes were given in, then to step order.

import { fold, normalizeNumbers } from "./ingredients";

export type PlanInput = { recipeId: string; steps: string[] };

export type PlanStep = {
  recipeId: string;
  stepIndex: number;
  text: string;
  /** The time the step says, in minutes; null when it says none. */
  minutes: number | null;
  /** What the schedule used: `minutes`, or the estimate. */
  durationMinutes: number;
  estimated: boolean;
  passive: boolean;
  startAtMinute: number;
};

export type Plan = {
  steps: PlanStep[];
  totalMinutes: number;
  activeMinutes: number;
};

/** The longest step text read; the rest is cut before any regex runs. */
export const MAX_STEP = 1000;
const ACTIVE_DEFAULT = 5;
const PREHEAT_DEFAULT = 10;
const OVERNIGHT = 480;
const DAY_CAP = 24 * 60;

const HOUR_UNITS = "hours|hour|hrs|hr|h|saat|timmar|timme|tim";
const MINUTE_UNITS = "minutes|minute|minuter|minut|mins|min|dakika|dk";
const DURATION = new RegExp(
  `(\\d+(?:\\.\\d+)?)(?:\\s*(?:-|to|ile|till|or|veya)\\s*(\\d+(?:\\.\\d+)?))?\\s*(${HOUR_UNITS}|${MINUTE_UNITS})(?![a-z])`,
  "g",
);
const HOURS = new Set(HOUR_UNITS.split("|"));

const WORD_DURATIONS: [RegExp, number][] = [
  [/\b(?:half an hour|half hour|halftimme|halvtimme|en halvtimme|yarim saat)\b/g, 30],
  [/\b(?:an hour|one hour|bir saat|en timme)\b/g, 60],
  [/\b(?:overnight|over night|bir gece|gece boyunca|aksamdan|over natten|overnatten)\b/g, OVERNIGHT],
];

/** Minutes a step says it takes, or null. Exported for tests. */
export function stepMinutes(text: string): number | null {
  let t = fold(normalizeNumbers((text ?? "").slice(0, MAX_STEP)));
  let total = 0;
  let found = false;
  for (const [re, minutes] of WORD_DURATIONS) {
    t = t.replace(re, () => {
      total += minutes;
      found = true;
      return " ";
    });
  }
  for (const m of t.matchAll(DURATION)) {
    const n = Number(m[2] ?? m[1]);
    if (!Number.isFinite(n)) continue;
    total += HOURS.has(m[3]) ? n * 60 : n;
    found = true;
  }
  if (!found) return null;
  return Math.min(DAY_CAP, Math.round(total));
}

const PASSIVE = new RegExp(
  "\\b(?:" +
    [
      "bake", "baking", "roast", "simmer", "rest", "resting", "marinat", "chill", "refrigerat",
      "fridge", "soak", "rise", "proof", "prove", "braise", "slow cook", "cool", "freez",
      "set aside", "let stand", "let sit", "steep", "oven",
      "firin", "demlen", "dinlen", "marine", "buzdolab", "islat", "mayalan", "kabar",
      "kisik ates", "sogu", "beklet",
      "ugn", "sjud", "vila", "marinera", "kylskap", "blotlagg", "jas", "puttra", "svalna", "frys",
    ].join("|") +
    ")",
);
const BOIL = /\b(?:boil|hasla|koka)/;
const PREHEAT = /\b(?:preheat|pre-heat|forvarm|satt (?:pa )?ugnen)|\bfirini? [^.]{0,40}isit|onceden isit/;
/** Steps that need a hot oven: they wait for their recipe's preheat. */
const OVEN = /\b(?:bake|baking|roast|oven|broil|gratin|firin|ugn|gradda|rosta)/;

/** Whether a step holds the cook's hands, and how long it runs. Exported for tests. */
export function classifyStep(text: string): {
  minutes: number | null;
  durationMinutes: number;
  estimated: boolean;
  passive: boolean;
  /** Heats the oven: runs beside the recipe's next steps, not before them. */
  preheat: boolean;
  /** Needs the hot oven: waits for the recipe's preheat to finish. */
  oven: boolean;
} {
  const minutes = stepMinutes(text);
  const t = fold((text ?? "").slice(0, MAX_STEP));
  if (PREHEAT.test(t)) {
    return {
      minutes, durationMinutes: minutes ?? PREHEAT_DEFAULT, estimated: minutes === null,
      passive: true, preheat: true, oven: false,
    };
  }
  const oven = OVEN.test(t);
  if (minutes !== null) {
    const passive =
      (PASSIVE.test(t) && minutes >= 5) || (BOIL.test(t) && minutes >= 8) || minutes >= OVERNIGHT;
    return { minutes, durationMinutes: Math.max(1, minutes), estimated: false, passive, preheat: false, oven };
  }
  return { minutes: null, durationMinutes: ACTIVE_DEFAULT, estimated: true, passive: false, preheat: false, oven };
}

/** Steps as text, whatever shape they were stored in. */
export function stepLines(stored: unknown, cap = 60): string[] {
  if (!Array.isArray(stored)) return [];
  const out: string[] = [];
  for (const entry of stored) {
    if (out.length >= cap) break;
    if (typeof entry === "string") {
      const text = entry.slice(0, MAX_STEP).trim();
      if (text) out.push(text);
    } else if (entry && typeof entry === "object") {
      const o = entry as Record<string, unknown>;
      const text = (
        typeof o.text === "string" ? o.text : typeof o.description === "string" ? o.description : ""
      ).slice(0, MAX_STEP).trim();
      if (text) out.push(text);
    }
  }
  return out;
}

/** The merged plan (see the header for every rule). */
export function planPrep(recipes: PlanInput[]): Plan {
  type Lane = {
    order: number;
    recipeId: string;
    steps: (ReturnType<typeof classifyStep> & { text: string; index: number })[];
    next: number;
    ready: number;
    /** When the recipe's oven is hot: its preheat's end, 0 without one. */
    ovenReady: number;
  };
  const lanes: Lane[] = recipes.map((r, order) => ({
    order,
    recipeId: r.recipeId,
    steps: r.steps.map((text, index) => ({ ...classifyStep(text), text, index })),
    next: 0,
    ready: 0,
    ovenReady: 0,
  }));
  /** When a lane's next step may start, ignoring the cook. */
  const earliest = (lane: Lane) => {
    const s = lane.steps[lane.next];
    return s.oven ? Math.max(lane.ready, lane.ovenReady) : lane.ready;
  };
  const remaining = (lane: Lane) =>
    lane.steps.slice(lane.next).reduce((sum, s) => sum + s.durationMinutes, 0);

  const out: PlanStep[] = [];
  let cook = 0;
  let activeMinutes = 0;
  const place = (lane: Lane, start: number) => {
    const s = lane.steps[lane.next];
    out.push({
      recipeId: lane.recipeId,
      stepIndex: s.index,
      text: s.text,
      minutes: s.minutes,
      durationMinutes: s.durationMinutes,
      estimated: s.estimated,
      passive: s.passive,
      startAtMinute: start,
    });
    // A preheat runs beside what comes next; only an oven step waits for it.
    if (s.preheat) lane.ovenReady = Math.max(lane.ovenReady, start + s.durationMinutes);
    else lane.ready = start + s.durationMinutes;
    lane.next++;
  };

  for (;;) {
    // Every passive step that is next in its recipe starts as soon as it can.
    for (const lane of lanes) {
      while (lane.next < lane.steps.length && lane.steps[lane.next].passive) place(lane, earliest(lane));
    }
    let best: Lane | null = null;
    let bestStart = Infinity;
    let bestLeft = -1;
    for (const lane of lanes) {
      if (lane.next >= lane.steps.length) continue;
      const start = Math.max(cook, earliest(lane));
      const left = remaining(lane);
      if (start < bestStart || (start === bestStart && left > bestLeft)) {
        best = lane;
        bestStart = start;
        bestLeft = left;
      }
    }
    if (!best) break;
    const duration = best.steps[best.next].durationMinutes;
    place(best, bestStart);
    cook = bestStart + duration;
    activeMinutes += duration;
  }

  const order = new Map(lanes.map((l) => [l.recipeId, l.order]));
  out.sort(
    (a, b) =>
      a.startAtMinute - b.startAtMinute ||
      Number(b.passive) - Number(a.passive) ||
      (order.get(a.recipeId) ?? 0) - (order.get(b.recipeId) ?? 0) ||
      a.stepIndex - b.stepIndex,
  );
  const totalMinutes = lanes.reduce((max, l) => Math.max(max, l.ready, l.ovenReady), 0);
  return { steps: out, totalMinutes, activeMinutes };
}
