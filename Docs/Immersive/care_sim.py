"""Days to graduation, today's server rules against proposed care models.

Reuses the household archetypes of Docs/Companion/tools/growth_sim.py, but
counts growth the way backend/convex/lib/companion.ts does now, which differs
from that script in three ways: bills count for nothing, only two fixes a day
count, and nothing graduates before six days.

  python3 -I care_sim.py <repo root>
"""
import importlib.util, math, random, statistics, sys

spec = importlib.util.spec_from_file_location("growth_sim", sys.argv[1] + "/Docs/Companion/tools/growth_sim.py")
sys.dont_write_bytecode = True
g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)

GOAL, FLOOR_DAYS, RUNS = 64.0, 6, 2000

def care_today(done):                      # done: acts per carer, one entry each
    return g.care_growth(len(done)) if done else 0.0

def care_each_act(done):                   # every act counts as a carer, same cap
    return min(2.0, g.care_growth(sum(done))) if done else 0.0

def care_each_act_cap4(done):              # every act counts, cap doubled
    n = sum(done)
    return min(4.0, 0.8 + 0.4 * (n - 1) + (0.5 if len(done) > 1 else 0)) if n else 0.0

def life(a, dow, busy, rng):
    raw, _, _ = g.day(dict(a, care=[], bills=0, fixes=0), dow, busy, rng)
    fixes = sorted((g.W_FIX[rng.choices(list(g.W_FIX), weights=[3, 4, 2, 1])[0]]
                    for _ in range(g.poisson(a["fixes"] / 7, rng))), reverse=True)[:2]
    return raw + sum(fixes)

def one(a, model, uptake, rng, limit=400):
    total = bank = care = 0.0
    busy = False
    for d in range(1, limit + 1):
        dow = (d - 1) % 7
        if dow == 0: busy = rng.random() < a["busy_week"]
        raw = life(a, dow, busy, rng)
        done = []
        for p in a["care"]:
            p = p + (1 - p) * uptake if p > 0 or uptake == 1 else 0
            if rng.random() < p * (0.6 if busy and uptake < 1 else 1): done.append(3)
        if model == "prototype":
            # Nest.dc.html: 4 a perfect act, no limit; one visit of three acts
            # per carer a day, and 2 a chore as its log shows. 50 to finish.
            total += (12 * len(done) + 2 * g.poisson(a["chores"] / 7, rng)) / 50 * GOAL
            if total >= GOAL: return d, 0
            continue
        paid = 0.0
        if raw < 1: bank = min(6.0, bank + 1.5)
        elif raw >= 2 and bank: paid, bank = bank, 0.0
        c = model(done); care += c
        total += g.life_growth(raw + paid, a["n"]) + c
        if total >= GOAL - 1e-9 and d >= FLOOR_DAYS: return d, care / total
    return limit, care / max(total, 1e-9)

def show(a, model, uptake):
    rng = random.Random(11)
    r = [one(a, model, uptake, rng) for _ in range(RUNS)]
    days = sorted(x[0] for x in r); q = lambda p: days[int(p * len(days))]
    return f"{q(.1):>3}/{int(statistics.median(days)):>3}/{q(.9):>3} {100*statistics.mean(x[1] for x in r):>3.0f}%"

A = g.ARCHETYPES
free = lambda a: dict(a, fixes=0)
houses = [
    ("quiet solo", dict(A["Solo (1 member)"], chores=2, items=4, trips=1, dinners=1, events=.3, movies=.1, fixes=.05, care=[.25], busy_week=.15)),
    ("quiet couple", A["Low-activity couple"]),
    ("normal solo", A["Solo (1 member)"]),
    ("normal couple", A["Couple"]),
    ("normal couple, free house", free(A["Couple"])),
    ("couple, one never cares", A["Couple, one never cares"]),
    ("4 flatmates", A["4 flatmates"]),
    ("6 flatmates", A["6 flatmates"]),
    ("very active family of 4", A["Family of 4 (2 kids)"]),
    ("everything, every day", A["Max-effort couple (all daily)"]),
    ("care only, couple", A["Care-only couple"]),
]
cols = [("today", care_today, 0), ("proposed +35%", care_today, .35), ("proposed, all daily", care_today, 1),
        ("alt: act=carer cap2", care_each_act, .35), ("alt: cap4", care_each_act_cap4, .35), ("prototype port", "prototype", 0)]
print("p10/median/p90 days, share of growth from care\n")
print(f"{'household':27}" + "".join(f"{c[0]:>21}" for c in cols))
for name, a in houses:
    print(f"{name:27}" + "".join(f"{show(a, m, u):>21}" for _, m, u in cols))
