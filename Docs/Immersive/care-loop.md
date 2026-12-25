# The living Nestie: care, moments, visitors

Scope: what Nestie does and what the server keeps. Where it stands on screen (half height, on every tab) is the other half of the plan. Paths are relative to `the repo root`; `C` is `backend/convex/companion.ts`, `L` is `backend/convex/lib/companion.ts`. Nothing was run against the deployment and nothing in the repo was changed.

## Recommendation in short

1. **Keep the growth engine exactly as it is.** It already does what the prototype fakes, and better. Copying the prototype's points would let a normal couple finish in 3 days instead of 14.
2. **Turn the one Water / Pet button into three things you do with your hands** (nourish, delight, cuddle). All three count as the same single daily care the server already credits per person. They change what you see, who is thanked and which wish looks fresh, never the speed.
3. **Show the house's day inside the scene** from rows every phone already receives. The first version needs no server change.
4. **Visitors come on a schedule the server computes from the house and the date.** They are seen, not collected or paid for.
5. **Send fewer Nestie pushes than today.**

---

## 0. What exists today

### Growth

| Topic | How it works now | Where |
|---|---|---|
| Goal | 64 points, and never under six days (`MIN_GROW_MS`) | C:155, C:565 `readiness`; `CompanionModels.swift` `graduateAt` |
| Daily life growth | `9 × (1 − e^(−raw / R))`, where R grows with the size of the house: the first things done in a day count most | L:602 |
| Daily care growth | First carer 0.8, each further one 0.4, together bonus 0.5, at most 2.0 for the house | L:528–531, L:607 |
| Weights | Chore 1 (upkeep 1.5), shopping trip 1.5 + 0.25 an item, dinner 2, event 3 or 1, fix 2 to 6, movie match 3 | L:490–531 |
| Daily limits | A person's 5th chore onward halves each time, a repeated title counts a quarter, 2 trips, 1 dinner, 2 events, 2 fixes, 1 movie round | L:548 `dayTally` |
| Rest bank | Quiet days save 1.5 each, up to 6, paid into the next busy day | L:614–623 |
| Who writes growth | Never a client. `tasks`, `shopping`, `meals`, `issues` and `polls` call `noteGrowth`; `reconcile` reads the thing back from its own table | L:802, C:2050 |
| Events and dinner | Credited by an hourly sweep, not at the moment they happen (dinner from 17:00) | C:2314, C:2096 |
| Money | Never grows it. The plan says so ("Never: … expenses, settling debts, and money"), and there is no bill kind | `Docs/Companion/plan/index.html:755`, L:533 |

### Care, moods, stages, coins

- **Care:** one mutation, `companion:care({homeId})`, returning `{counted}`. One row per person per house day, keyed `care:<companion>:<user>:<day>`. Later taps refresh `last_care_at` at most once a minute (C:1428). Extra taps are only animation (`CompanionFeature.swift:1083`).
- **Moods** are worked out on the phone from the last two days: bright, content, thirsty after 3 quiet days, dozing after 7. It never dies and never loses points (`CompanionMath.mood`, `CompanionModels.swift:178`). One care wakes it fully.
- **Stages:** 6 for plants, 7 for pets (`CompanionModels.swift:152`). Each new stage pays 10 Leaves and 5 Sparkles, a graduation 100 and 25, a welcome 150 and 180. Each is paid once per album slot (`payStages` C:724, `graduateNow` C:593).
- **Ceremony, album, vote:** `graduate`, `missed` and `celebrated` (C:509) play the ceremony once per person. A 24-hour vote opens in houses of two or more (C:879) while a seed already grows.
- **Decorations:** 51 items in nine spots, cleaned on the server (`setLayout`, C:1526).
- **Pushes:** `ready`, `vote`, `arrived` once per companion (C:799). Also the day's first care, to everyone else, **every day**, and one thirsty nudge per quiet stretch (C:829, C:2392).
- **Who did what:** `companion_growth` has kind, time and person. `forHome.recent` already sends the newest 120 to every phone (C:107), but the app keeps only times for the mood and drops care rows (`CompanionServed.swift:73`).
- **The live read is already permanent:** `AppView.swift:323` holds `forHome` for the life of the tab bar. A scene that is always visible adds no subscription.

### The prototype, item by item

| Prototype | Already here as | Missing |
|---|---|---|
| Points and five stages | Points, 6 or 7 stages, server-owned | Nothing |
| "Raised by the house" log | `forHome.recent` | A view, and which act a care was |
| Watering | Water button, falling drops, a splash (`CompanionScene.swift:676`) | Holding, a can that tips |
| Stroke | Tap for hearts and a sway (`:291`) | Dragging |
| Feeding | A drawn bowl, always empty, shown only when thirsty (`CritterPainter.swift:162`) | Filling it, eating |
| Move the sun | The sky follows the real hour | A light you can move |
| Play | Nothing | Toys |
| Butterfly | Two of them when the mood is bright by day (`ScenePainter.swift:903`) | A visitor with a schedule |
| Garden | The album | A garden view of it (display only) |
| Leaves, decorations | Jar, shop, Decorate | Nothing |
| "All grown up" | The ceremony and the vote | Nothing |
| A name (Ruby, Olive) | Nothing: every one is "Nestie" | Owner's call, section 8 |
| Hunger meters that fall as you care for something else | Deliberately absent | Do not build |

---

## 1. The care model

### Three wishes that rest, not needs that fall

Each companion has three wishes: **nourish, delight, cuddle**. The names on screen change by family (section 2).

- After somebody does one, its vessel is full for about four hours, then eases down over the rest of a day to **half, and stays there**. Half means "whenever you like". There is no empty, no red, no number and no percentage.
- The level is worked out on the phone from the time of the last act. No job runs, nothing is written, and every phone shows the same thing.
- Being away costs nothing. Three quiet days still bring the existing thirsty look, a week the dozing one, and any single act by anyone wakes it completely.
- Copy says what it would enjoy ("It would love some light"), never what was missed.

### The sweet spot is only a flourish

Stopping in the green gives a bigger reaction and a stronger haptic. Missing it gives a smaller, still happy one ("A little sip"). Both are one care. The result is never sent, so nobody can see a housemate "get it wrong", and nobody can gain by getting it right. Every hold or drag has a plain tap, which VoiceOver, Switch Control and Reduce Motion use.

### One to six people

| House | What happens |
|---|---|
| 1 | May do all three. The first one counts, as today |
| 2 | One waters, one plays: the existing together bonus lands |
| 3 to 6 | Three wishes, more people. **A full wish is still open to everybody**, and that person's care still counts. The scene offers the least fresh wish first |

Nobody waits for anybody, nothing is "taken", nobody is listed as not having helped, and there are no totals per person.

### Pace

`care_sim.py` (in this folder) reuses the household archetypes in `Docs/Companion/tools/growth_sim.py`, corrected to what the server really does: no bill points, two fixes a day, six-day floor. 2,000 runs each. Cells are 10th percentile / **median** / 90th percentile, in days.

| House | Today | Proposed, a third of missed care days now happen | Proposed, everybody cares daily | Prototype's points copied |
|---|---|---|---|---|
| Quiet, one person | 31 / **38** / 49 | 28 / **35** / 44 | 24 / **28** / 35 | 9 / **15** / 25 |
| Quiet couple | 28 / **34** / 42 | 23 / **28** / 34 | 18 / **20** / 23 | 6 / **10** / 16 |
| Normal, one person | 16 / **19** / 22 | 15 / **18** / 22 | 15 / **17** / 20 | 4 / **6** / 9 |
| Normal couple | 13 / **14** / 18 | 12 / **14** / 17 | 11 / **13** / 15 | 2 / **3** / 5 |
| 4 flatmates | 13 / **15** / 19 | 12 / **14** / 17 | 12 / **13** / 15 | 2 / **3** / 4 |
| 6 flatmates | 12 / **14** / 17 | 12 / **13** / 15 | 11 / **13** / 15 | 1 / **2** / 3 |
| Very active family of 4 | 11 / **12** / 15 | 11 / **12** / 15 | 10 / **12** / 14 | 2 / **2** / 3 |
| Everything, every day | **7** | **7** | **7** | **2** |

What it says:

- The rule does not change. Only behaviour can move the pace, and at most by a day or two for active houses. Two weeks holds.
- Quiet houses gain most, which is the right place for it.
- Two gentler alternatives were also run. Counting every act as another carer under the same cap takes a normal couple to 12 days, and rewards one person for doing all three alone. Doubling the cap takes them to 11, and 4 flatmates to 10. Neither is worth it.
- The prototype column has no six-day floor; with it, those houses would sit finished and waiting.
- Limits: the uptake figures (a third, everybody) are assumptions, and the archetypes are invented households, not measured ones.

Nothing sold touches this. Tools (can, bowl, toy, lamp) are free with every companion, no act costs coins, and the finale still counts only `freeToHave`.

---

## 2. Hand-done actions for every family

39 species: 6 trees, 19 potted plants on 12 growth rules, 14 pets on 5 body plans. Design per family, not per species. A species adds at most one row (which food, which toy).

### Plants

All 25 stand in the same pot, so one set of tools serves them all.

| Act | Gesture | Exists | Needed |
|---|---|---|---|
| **Water** | Hold; the can tips; let go | Drops, splash, soil that is dark when cared for (`ScenePainter.pot`) | A can that tips, a steady stream |
| **Light** | Drag a sunbeam across; the plant leans to it. After dark, a lamp | The wind lean (`Wind.bend`, a cheap transform) | A beam and a lamp |
| **Greet** (seed, sprout) / **Wipe** (leafy) | Stroke | Hearts, sway, glints | A shine that follows the finger |

| Plant family | Species | Its own touch |
|---|---|---|
| Trees | magnolia, cherry, pomegranate, azalea, lemon, olive | Stroking shakes loose one petal or leaf |
| Bush, sprig | basil, mint, rosemary | A puff of scent |
| Tuft, stalk, cane | daisy, tulip, peony, lavender, snowdrop, sunflower, rose | Heads nod; the sunflower turns further to the light |
| Column, blades | cactus, snake plant | Cactus: a soft brush, and a small sip is its perfect pour |
| Vine, frond, spray | monstera, fern, orchid | Mist instead of a can, same act |
| Sculpt, trail | bonsai, maple, pine, pumpkin | Brush the pads; pat the pumpkin |

Two rules to respect:
- **Do not move the scene's sun.** The sky follows the real clock and lights every painter, so dragging it would redraw the whole tree each frame (CLAUDE.md, RULES.md §16). The beam is a separate overlay, and the plant answers with the existing transform.
- Nothing new may run while the scene is at rest.

### Pets

| Body plan | Species | Nourish | Delight | Cuddle |
|---|---|---|---|---|
| Egg (stages 0–1) | owl, duckling, penguin, turtle, goldfish | Hold to warm with the lamp | Hum: tap three notes, it wobbles | Stroke the shell |
| Blanket bundle (stages 0–1) | the 9 mammals | Tuck in and warm | Hum | Rock it |
| Sitting mammal | kitten, puppy, hamster, bunny, hedgehog, fox, deer, snow fox, polar cub | Fill the bowl (milk while a baby) | Feather, ball, seed, clover, pine cone, snowball | Stroke; ears and lids answer |
| Perched bird | owl | Bowl | A moth to follow | Stroke the chest |
| Waddlers | duckling, penguin | Peas; a fish | Paddle ring; pebble | Pat, a wiggle |
| Turtle | turtle | A leaf | A slow rolling ball; the neck stretches | Stroke the shell |
| Fish | goldfish | A pinch of flakes that sink | Bubbles to pop | A finger on the glass; it follows |

Exists for all pets: the hop, wiggle, stretch, blink, mood poses and the empty bowl (`PetMotion.swift`, `CritterPainter.swift`). Needed, in order of value:
1. The bowl filling. This is one number on a drawing that exists, but the fish has no floor bowl.
2. **Following**: eyes and head turning to a point. Five head functions need it, and it carries both play and stroking.
3. An eating pose per body plan (5).
4. Toys: 6 shapes cover the 14 pets.
5. Lamp, notes, flakes and bubbles.

A pet is redrawn whole every frame, so each addition must fit the art rules: about 0.6 ms for the kitten, five idle motions at most, no clips. Food and toys are drawn only during an act.

---

## 3. The server

Everything is additive. Deploy it before the app.

### Fields

```ts
// lib/companion.ts
export const careAct = v.union(v.literal("nourish"), v.literal("delight"), v.literal("cuddle"));

// schema: companions. The last time each act was done, by whom. At most 3 entries.
care_acts: v.optional(v.array(v.object({ act: careAct, at: v.number(), user_id: v.id("users") }))),

// schema: companion_growth, care rows only. What this person did that day. At most 3.
acts: v.optional(v.array(careAct)),

// schema: companion_homes. Ordinary Nestie pushes in the last 7 house days.
notes_sent: v.optional(v.array(v.object({ day: v.string(), key: v.string() }))),
```

No new table is needed. `purgeHome` and account deletion need no change, and readers already tolerate an id that no longer resolves.

### `companion:care`, widened

```ts
args:    { homeId: v.id("homes"), act: v.optional(careAct) }
returns: v.object({ counted: v.boolean() })   // unchanged
```

1. No `act` (1.12 to 2.1): `cuddle` for a pet, `nourish` for a plant or an undecided seed. That is what those builds' button draws. Everything else about the call stays as it is.
2. `putEntry` with today's key and weight. Same row, same growth, same `counted`.
3. If this act is new to this person's row today, add it to `acts`.
4. Update `care_acts` if the act is new for this person today, or its last time is more than 10 minutes old. Otherwise write nothing.
5. `recount` only when the row itself is new, as now. The second and third acts of a day cost two small patches.

**Idempotency:** the day key makes a retry harmless, and an act is a set member, not a counter. No request id is needed.

**Limits:** at most one growth credit per person per day, three act additions, and one freshness write per act per 10 minutes. Holding or tapping for an hour costs a handful of writes.

**Two people at once:** both calls read and patch the same companion, so Convex runs one and retries the other. Both people count, both acts land, stage payments stay keyed per album slot, and the second call sees `last_care_at` already set, so no second push goes out. If both do the same act, the later one shows as last; the log names both.

### `companion:forHome`, widened response

```ts
current.acts: v.array(v.object({ act: careAct, at: v.number(), userId: v.id("users") }))
recent[].acts: v.optional(v.array(careAct))        // care rows only
visits: v.array(v.object({ id: v.string(), from: v.number(), until: v.number(), seed: v.number() }))
```

The app decodes this payload by hand and ignores unknown keys (`CompanionPayload.swift`), so old builds are unaffected.

### Read cost of a scene that is always there

- One run reads about 160 to 180 small documents: the user, home, house, newest graduate, current one, up to 120 recent rows, 30 jar rows, and this person's care days.
- The answer is about 16 KB at its fullest. `recent` is 10 KB and the jar feed 5 KB (computed from full-length rows, not measured live).
- It runs again on each credited thing, care, layout, jar or vote change. A normal couple causes roughly 5 to 10 a day, a busy family 10 to 20, more on shopping days because each item is a row. The new act fields add at most a few.
- Even 30 pushes is about half a megabyte a day for a phone open all day. Acceptable. Do not add a second live query, and do not subscribe per screen.
- If it ever matters, move the jar feed to its own read that opens with the shop. Old builds still need it here, so that would only be a new optional argument.

### What must not change

- The growth constants, 64 points, the six-day floor, stage thresholds and stage pay.
- Ledger keys (`care:…`, `stage:…`, `graduation:…`), `moveJar`, `shop:buy`.
- The meaning of `care` without `act`, and of `counted`.
- `recent` keeping 120 rows and its existing kinds: old builds work out the mood from it.
- No new growth kind. Old builds would read it as "something the house did" and brighten the mood.
- `RULES_VERSION` stays 2, since no price or curve moves. (The app's constant still says `-r1`, `CompanionCatalog.swift:503`; the mismatch is only logged. Fix it in passing.)

---

## 4. The house's day as moments

| Household action | Feeds growth? | Arrives | In the scene | Named? |
|---|---|---|---|---|
| Chore done | Yes | Live | A drop arcs in (exists, `choreTick`) | Yes, who finished it |
| Shopping | Yes | Live, one row per item | One basket per run, never one per item | Yes |
| Dinner decided | Yes | From 17:00 | Steam and a lit window | "The house": the row holds the planner, not the cook |
| Event over | Yes | Hourly, up to an hour late | A paper garland for a moment | "The house": the row holds the creator |
| Movie match | Yes | Live | A ticket flutters down | "The house": the row holds the round's owner |
| Problem fixed | Yes | Live | A small toolbox; Nestie perks up | Yes |
| Care by a housemate | Yes, capped | Live | That act plays, gently | Yes |
| Bill paid | **No, and it stays so** | Only on the payer's phone | One coin into the jar art, no amount | No one else sees it |
| Messages, notes, recipes, expenses, settling up | No | Never | Nothing | |

**How others see it without storing anything.** A phone compares two deliveries of `recent`. A row that is new, by somebody else and under three minutes old plays as a moment. Anything older since this phone last looked is told once on return, three things at most ("Since last night: Leo did two chores, dinner happened"). "Last looked" is a date kept on the device per house.

Rules for the queue:
- One at a time, combined by kind and person, dropped after 3 minutes.
- Never over a sheet, a ceremony or an open composer. No haptic for somebody else's action.
- The existing chore reaction and the matching `recent` row are the same event. Match them on time and person so one chore never plays twice.
- Credit rows can arrive late from an import or a backfill. The three-minute rule keeps those from playing as live.

**Privacy.** The payload carries kind, time and person only: no titles, amounts or text. Keep it that way. There is no "Leo is here now" and no last seen, the same rule chat follows (`lib/chat.ts`).

**Against the bell.** The bell is the record: titles, links, unread counts, 90 days. Moments are weather: no count, no badge, no tap target to a screen, nothing to catch up on. A moment never writes a feed row.

**Raised by the house** is a short list drawn from the same rows, in words and without points: "Maya watered it and said hello", "Leo fixed something". It names who helped today and never who did not.

---

## 5. Visitors and small surprises

A pure function, `visitsFor(homeId, day)`, in a new `lib/visitors.ts`. `forHome` returns yesterday through seven days ahead, with no extra reads.

- **Schedule:** 14-day cycles split into six short windows, with one visit in each. That gives six visits a fortnight, never more than four days apart. Which visitor comes is a shuffled bag, so there are no repeats until all have been.
- **Same for everybody:** it depends on the house id and house date only. Not on who opened the app, how much was done, or what was bought.
- **Stays all day** in the house's own time. No countdown, nothing to rush for. It arrives with an animation the first time each phone sees it.
- **What it does:** lands, looks around, reacts to a tap. Decorations change where it lands (feeder, chime, windowsill), never whether it comes.
- **What it gives:** nothing. The prototype's 10 Leaves, six times a fortnight, would add about 60 to the 150 or so a companion earns, and would reward opening the app.
- **First set:** butterfly (drawn), ladybird, bumblebee, snail, robin, firefly after dark. Never an animal the shop sells, or it reads as an advert.
- **Guest book (later):** who has visited can be worked out from the same function, including days nobody looked. Nothing can be missed.
- **Changing the list:** the table is in dated editions, so history never rewrites. A build that does not know an id draws nothing.
- **No place set:** no visits until the house has an offset, so the day never shifts under it.

There is no purchase, chance to pay for, streak, countdown or reward here, so there is nothing for App Review's loot-box rule or a parent to object to.

---

## 6. Notifications

Today a house can hear about Nestie every day, because the first care of each day is pushed. With three acts and Nestie always on screen that becomes noise, and the scene now shows the same thing.

| Push | Proposed |
|---|---|
| Ready, vote, arrived | Keep. Once per companion, outside the cap |
| Thirsty | Keep. Once per quiet stretch, evening only |
| First care of the day | Send only when it woke Nestie from thirsty or dozing ("Maya woke Nestie up") |
| Wishes, visitors, moments, a missed day | Never |

**Cap:** one Nestie push per house day and at most two ordinary ones in seven days. If a milestone went out that day, ordinary ones give way. "Woke" is judged on the server by `sweepThirsty`'s own rule (three quiet days since the latest start, care or credited thing), read before the new care row is written. The check and the write to `notes_sent` sit in the mutation that schedules the push. The existing topics and their switches stay as they are. Push copy stays English, like every push today.

---

## 7. Phases

Each ships on its own. Server parts go first, with `./deploy.sh --backend`.

### A. Moments (app only)
The moment queue, the "since you were here" line, and Raised by the house, all from `recent`.
- **Tests (TestStore):** a fresh row by someone else plays once; mine does not replay; a chore from both sources plays once; ten purchases make one basket; the first delivery plays nothing; old rows do not play as live; a sheet holds the queue.
- **Risks:** noise in a busy house (limits above); extra work on Today (measure with `-frameMeter 1`).

### B. Three acts, and the push change
`act` on `care`, `current.acts`, `recent[].acts`, the push cap. Simple versions of all three acts for every species using motion that exists: can, bowl, beam, stroke.
- **App note:** `Writes.care` holds one care at a time (`CompanionFeature.swift:408`). It must become one per act, each with its rollback.
- **Backend tests:** a new `scripts/test-companion.mjs`, in the style of `test-movie-round.mjs`. Growth is identical with and without acts; the default act per family; the 10-minute rule; the cap; `careGrowth` never above 2.
- **App tests:** two acts in flight; a failed act rolls back only itself; a wish never shows under half; an old payload without `acts` decodes; a missed sweet spot still sends the care.
- **Also update:** `FakeNestieServer` and the Lab, so the owner can try it in the pretend house.
- **Risks:** dragging inside a scrolling Today. Only sideways drags stroke there; free dragging belongs to the large scene.

### C. The rich version, family by family
Order: bowl and following, sitting mammals, plants' can and beam, birds, turtle, fish, eggs and bundles. Each family lands with its art sheet and timing.
- **Tests:** every species resolves to three acts at every stage; every act has a tap and a VoiceOver action; Reduce Motion shows the result without travel.
- **Risks:** frame time. A pet over its budget does not ship.

### D. Visitors
- **Backend tests:** the same input gives the same answer; six per cycle; gaps of one to four days across cycle edges; day edges at offsets −12 and +14 hours; a new edition leaves the past alone.
- **App tests:** unknown id draws nothing; two phones agree; a tap writes nothing.
- **Risks:** a visitor over a pet's face. Reuse the butterflies' keep-clear point (`CompanionScene.swift:617`).

### E. Later, if wanted
Names, the guest book, the album as a garden.

Tests should be compiled but not run on the owner's Mac: a standing note says `xcodebuild test` crashes it.

### Rows for `backend/DEPRECATIONS.md`

Register, with phase B:

| What | Deprecated in | Replaced by | Remove when | Steps |
|---|---|---|---|---|
| `companion:care` without `act` | the version that ships B | `act` | `versionCensus` shows no device below that version and `unknown` is 0 | Make `act` required and delete the default by family. Keeping it for good is also fine |

Narrowed without a switch, with phase B:

| What | What changed | What older builds see |
|---|---|---|
| `companion.care` push | Sent only when a care wakes Nestie from thirsty or dozing, and under a weekly cap | Fewer pushes and feed rows. The switch in Settings still works |

---

## 8. For the owner to decide

1. **Does hands-on care speed up growth?** Recommended: no. Two weeks stays two weeks, and care stays about a quarter of it.
2. **Drop the daily "Maya watered Nestie" push?** Recommended: yes, keep it only for waking Nestie up.
3. **Do visitors leave Leaves?** Recommended: no. A pleasant surprise, not a daily reward.
4. **Do paid bills grow Nestie or show to others?** Recommended: neither. The earlier "never money" decision stands; the payer alone sees a coin.
5. **Can each companion have its own name?** Recommended: yes, in phase E: one short name per companion, changed by anyone in the house, kept on its album card, never in a push.
