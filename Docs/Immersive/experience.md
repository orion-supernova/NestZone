# Immersive NestZone: the experience plan

Scope: what people see, touch and feel, and why. Written 2026-12-25 from the four prototype sheets, their sources, the current app (screenshots `Docs/Launch/screenshots/raw/en_*.png`, `HomeView`, `CompanionCard`, `CompanionScene`, `AppView`, `NowDock`), `RULES.md`, `HANDOFF.md`, the navigation and readability docs and the growth rules in `backend/convex/lib/companion.ts`. Nothing was built or tried on a phone. Sizes marked "target" are layout arithmetic, to be confirmed on a device.

## The plan in one page

**Concept: a painted friend in a paper house.** Nestie's window stops being a card in a list and becomes the top half of Today, edge to edge, under the status bar. Every other place gets its own colour and a short strip of scenery that shows something true about the house. What people came to do still starts higher on the screen than it does now.

1. **Today:** Nestie's scene is 47% of the screen, with the day's list on a paper sheet under it. It scrolls away with the page and leaves Nestie's face in the bar.
2. **The Visit:** tap Nestie and its room fills the screen. Hands-on care lives here, along with Decorate, Album, Holidays and the jar.
3. **Navigation:** the five tabs and their segments do not change. Nobody relearns anything. The sense of place comes from colour and scenery.
4. **Art:** living things and everything already sold stay painted gouache. The rooms around them are cut paper. Both are lit from the same side.
5. **Care:** pour, light, feed, warm, stroke, play. A poor pour is only funny. Each has a one-tap version.
6. **The house shows up:** a ticked chore leaves the washing line, a paid bill is stamped, and a housemate's chore arrives while you watch.

**First release:** the Today scene, a Visit with two hands-on verbs, housemates arriving live, and colour, edge and a still scene on all ten places, with Tasks and Shopping showing live data.

---

## 1. Diagnosis

### Why it feels boring

The app is well organised and emotionally flat. Four causes, in order of damage:

- **Every screen is the same screen.** Near-black ground, violet accent, grey glass pills. Shown Tasks, Shopping and Problems with the titles covered, you could not say which is which.
- **The best thing in the app is in a box.** Nestie's painted scene is 236 pt tall inside a glass card, above a progress bar and three grey buttons. It reads as a widget.
- **Actions have no consequence you can see.** Ticking a chore removes a row. Something may happen to Nestie, on another tab.
- **Other people are text.** Four people live here, and the only evidence is a name in a caption or a row in the bell.

A fifth problem is practical. The card costs so much height that on an iPhone 17 only **one** "Needs you" row shows above the dock. So the half-screen scene does not have to push work down: removing the card's lower half pays for it.

### Screen by screen

| Screen | What is flat about it | What fixes it |
|---|---|---|
| Today | Sentence, card, list: three unrelated blocks. The scene is boxed, and three buttons compete with it | Full-bleed scene, wave edge, list on a sheet (Paper Today) |
| Tasks | Eight identical grey pills. Finishing the last one looks like finishing the first | Washing line with one garment per due chore (Paper Tasks) |
| Shopping | A 17% ring and "Let's get everything you need! ✨": decoration posing as information | A bowl that fills as things are bought (Paper Shopping) |
| Calendar | Four stacked control rows before the first event | Today's sky as a timeline. Colour separates place from controls |
| Meals | Tonight's dinner is a small row with a pan glyph | A laid table with tonight on the plate (Paper Dinner) |
| Movies | Lists until a round starts. The swipe deck itself is already immersive | Lamp lit while a round is open, one mug per person who has finished |
| Money | Brown and violet cards on black: heavy for a household | Warm yellow, a shelf with one envelope per bill due |
| Problems | A dense icon-only switch and grey tiles | A row of house windows, lit where something is open (Dollhouse) |
| Notes | Good sticky notes on a dark void | A corkboard ground |
| Messages | Plain chat. Correct inside a thread, cold at the list | Evening colour and mugs at the list. Threads stay plain |

### Inventory of prototype ideas

**Keep**

| Idea | From | Why |
|---|---|---|
| Scene about half of Today, full bleed, list under a wave | Paper, Dusk | The owner's core request, and the biggest single change |
| Window as the companion's home, with curtains, rug and lights in it | Nest | The app already has this: the windowsill is every house's from the start |
| One colour world per place | Paper | Cheapest way to make ten screens feel like ten places |
| Scenery made of household objects | Paper | Warm, specific, easy to draw in code |
| Hold to pour, with a green zone | Nest | Real touch, five seconds, a small laugh |
| Rub to stroke, drag the sun, warm an egg under a lamp, sing to a chick | Nest | Different verbs for different lives. Eggs and seeds finally have something to do |
| "Raised by the house" log | Nest | Turns growth into credit between people. `companion:forHome` already sends `recent` with who and when |
| A full-screen moment at each new stage | Nest | Only graduation has one today |
| Pale paper cards instead of murky glass | Paper | Better legibility, and calmer |
| Evening sky, stars, long hills | Dusk | Already how the scene behaves after dark. It becomes the night half of one design, not a second theme |

**Adapt**

| Idea | From | How |
|---|---|---|
| Seven-item bar with a raised Nestie | Paper | Five native tabs. Nestie is Today's scene, Add stays in the dock (section 3) |
| Kitchen, Home, Money, Together tabs | Paper | The colour worlds carry the places. The tabs stay |
| Needs bars at 45, 60 and 35% | Nest | Drop the numbers and the decay: a meter that empties is guilt. Mood in the drawing plus one line of words |
| +4 for a perfect pour, +2 for a poor one | Nest | Same result either way. Leaves come from stages and graduations, never from care |
| Care verbs all day | Nest | Endless as play. The first one each day counts, as it does now |
| Naming it "Ruby" | Paper, Nest | Yes, optional, one name for the house. Needs an additive backend field |
| "About 2 days to go" | Nest | We cannot promise dates. Keep "Next: Tree" and the real "Ready on" date |
| Butterfly that gives 10 Leaves | Nest | Keep the visitor, drop the coins. Random currency makes opening the app a slot machine |
| Row buttons "Done", "Mark paid", "I'll do it" | Paper Today | Chores and claims act in one tap. "Mark paid" opens the existing pay sheet, because it records who paid |
| Pet peeking over the content's edge | Peek | Nestie's face in the bar on Today, and a small still on the shelf in other places |
| Dollhouse with rooms | Main | Wrong as a home screen: five destinations behind a picture, with 13 pt labels. Right as Problems' Rooms face, where rooms are the data |
| Pet stands where the work is | Main | Lovely for a fox, odd for a potted tree. Nestie is on the shelf everywhere and reacts to what you finish there |
| Moon phases over Calendar | Paper | Use tonight's real phase or none |
| Young Serif | Paper | Display sizes only (section 4) |

**Drop**

| Idea | From | Why |
|---|---|---|
| Row cards tinted by position | Paper | Yellow and pink that mean nothing. Tint keeps its job of saying "this one matters" |
| Illustrated dishes instead of photos | Paper | The cookbook has real covers. Generic bowls would be a step back |
| Illustrated film posters | Paper | Real posters sell the choice |
| Whole-house search | Paper, Dusk | A good feature with nothing to do with immersion. It belongs in Up next on its own merits |
| Avatar and bell on every screen | Paper | Contradicts the settled bar rule and buys no atmosphere |
| The chunky, saturated Peek style | Peek | Would fight the painted catalog |
| New illustrated scan screen | Paper | Receipt scanning exists. A camera screen should show the camera |

---

## 2. The concept and Nestie's states

**Principle: the scene is the place, the list is the paper in front of it.** One window at the top of Today, always the same window, where the light is the real hour and what happens in the house happens to it.

### Today, top to bottom

1. **Sky** behind the status bar and the bar (avatar left, bell right, no "Today" title: the tab says it).
2. **Nestie** in its window, with every decoration the house put up.
3. **On the sill:** name and state at bottom left ("Magnolia · thirsty"), the one care button at bottom right ("Water"). Both are glass capsules, 44 pt targets. A holiday chip appears under the bar only while a holiday is on. "Celebrate" or "Vote" replaces the care button when that is the real next thing.
4. **The wave edge.**
5. **The sheet:** the sentence, then the urgent card if there is one, then the sections in the order the person chose.

The sentence goes **below** the edge, not in the sky as in Paper. The sky passes through every brightness in a day, so words over it need a scrim. On the sheet they always read, grow freely with Dynamic Type, and leave Nestie unobstructed.

**Moved off the card into the Visit, nothing removed:** stage bar, jar, Decorate, Album, Holidays.

### States

| State | When | What it looks like |
|---|---|---|
| **Expanded** | Today at the top | 47% of the screen. Live scene |
| **Small** | Something urgent or overdue, or the person chose Small | 28%. Same scene, cropped to the companion. The urgent card is directly under the edge |
| **Collapsed** | Scrolled past the scene | Nothing but the normal bar. The sky's colour stays behind it with the wave under it, and Nestie's face (36 pt still) takes the title's place. Tap: back to the top. The face shows mood, never a badge |
| **Quiet** | Nobody did anything for days (dozing), or late night | Same height, dimmed, nightcap or pot cosy as now. One line says how to wake it |
| **Covered** | A sheet over it | Keeps playing under a half-height sheet, pauses under a full one. This is today's rule |
| **Visit** | Tapped, or pulled down (phase 2) | Full screen, section 5 |
| **Off** | Chosen in Customize | No scene. The sentence is first, on the plain ground |

**Collapse is just scrolling.** The scene is the first thing in the scroll view and leaves at the speed of the finger. No sticky resizing, no snapping. It costs no layout per frame and never argues with somebody trying to reach their list.

Rejected: a pinned half-screen scene with the list scrolling beneath it. It is the literal reading of "always there", and it would leave about 300 pt for a list for ever. Always there means always there when you arrive, and never gone from the bar.

### Heights (targets)

| | iPhone 16e 390×844 | Pro Max 440×956 | SE-size 375×667 |
|---|---|---|---|
| Expanded | 400 | 450 | 268 (40%) |
| Small | 236 | 268 | 190 |
| Collapsed | bar only, about 100 | about 115 | about 64 |
| Rows visible above the dock under a two-line sentence | 3 | 4 | 2 to 3 |

- **The rule behind the numbers:** 47% of the height, 40% under 700 pt, and always reduced until at least **two** full rows and the sentence are visible above the dock at default text size.
- At 400 pt, the companion is drawn about 1.25× its size on today's card, and the picture is as wide as the phone. On the SE-size it is slightly smaller than now, but still full width.
- On an SE-size the scene would be about 655 units wide, and the backdrops were designed for about 560. They need more wall at the sides, and more sky at the top on every phone.
- **Large Dynamic Type:** unchanged up to xxxLarge. At accessibility sizes the scene is capped at 30%, nothing sits over it, and the name and care button move under the edge as full-width rows.

### Presence beyond Today

- **Place headers:** a short strip on top of every other place (section 7), with a small still of Nestie on the shelf. It hops when you finish something there.
- **Dock:** it keeps its job. When it has nothing live to show, Nestie's face replaces the empty emblem beside "Add anything…". The tap still opens Add anything. A live event or dinner always wins.
- **Tab bar:** native and untouched. The sun stays on Today.
- **Never:** an overlay floating on lists, a speech bubble that needs closing, or a notification beyond the three that exist.

---

## 3. Navigation

**Recommendation: no change to tabs or segments. Nestie is Today's scene plus a full-screen Visit. Add stays in the dock. Messages keeps its tab.**

### Where should Nestie live

| | Today's scene + Visit | A Nestie tab | The dock |
|---|---|---|---|
| Seen without looking for it | Every launch, half the screen | Only when chosen | Always, 44 pt tall |
| Room for care | Full screen | Full screen | None |
| Cost | Today's card goes | A tab must go: Messages or House | Pushes out tonight's dinner and live events |
| Relearning | None | Everyone | Some |
| Risk | The scene must earn its height | It becomes "the game tab" that half the house never opens | It becomes a mascot sticker |
| **Verdict** | **Yes** | No | Only as the face when the dock is empty |

### Should we adopt the prototype's tabs

Without Nestie and Add, Paper's bar is exactly five tabs: Today, Kitchen, Home, Money, Together. It would fit iOS, so it deserves a real answer.

- **For:** Dinner beside Shopping is a genuinely better pairing, and "Kitchen" is a place where "Lists" is a file type.
- **Against:** Shopping, Tasks, Calendar, Movies, Messages and Money would all move at once, a month after Notes moved. Calendar would hide behind Today. Messages would lose its own tab. A Money tab would be mostly locked for a free house, which the current default segment was built to avoid.
- **Verdict: not now.** Colour gives the sense of place at no relearning cost. Meals and Shopping both wear the kitchen's colour, so the kinship shows without a move. If people later ask for it, "Lists and Plans become Kitchen and Home" can be judged on its own.

### What people must relearn

- Decorate, Album, Holidays and the jar are one tap further away, inside the Visit. A one-time line on the sill points there.
- The bar on Today no longer says "Today".
- That is all. Links, the avatar and bell, bar tools, and back behaviour stay the same.

**The Visit opens as a full-screen cover with a visible X.** Not a pushed page and not a zoom that closes on a drag: stroking a cat is a drag, and the system's swipe back or swipe down would close the room under the person's finger.

---

## 4. Visual language

### Painted friend, paper house

**Recommendation: combine, with a hard border between the two.**

- **Gouache, unchanged:** all 39 species, colourways, decorations, things to wear, backdrops, shop pictures, stage art. People own these. Redrawing the catalog flat would take away what they chose, and the shipped art is better than the prototype's.
- **Cut paper, new:** the wave edge, place colours, header scenery, care tools (can, bag, lamp), envelopes, garments, stamps, empty-state pictures.
- **Dropped:** a full switch to paper (throws away the catalog), and painting everything in gouache (ten detailed scenes are heavy to draw, and noisy above a list).

What keeps them from clashing:

1. **One light.** Paper takes the same light direction as the scene (`RULES.md` section 1). Each piece has a lit tone, a shade tone and one soft contact shadow.
2. **Detail belongs to the living thing.** Paper has at most three tones per object, no texture, no outline, no gradient.
3. **Paper is quieter than Nestie.** Objects next to Nestie use the catalog's earthy ramps, not pure primaries.
4. **Different jobs.** In Nestie's own window everything is gouache. Paper starts at the edge.
5. **Gate:** an art sheet with six companions (cat, owl, magnolia, cactus, goldfish, an egg) on four place headers, day and night, reviewed before any screen is built.

### Colour per place

Contrast figures are computed WCAG ratios.

| World | Places | Field, light | Field, dark | Text on field | Ground, light |
|---|---|---|---|---|---|
| Sky | Today | follows the hour | follows the hour, capped | none on the sky | `#FBE9E3` |
| Garden blue | Tasks, Problems, Notes | `#2B4A9E` | `#1D3270` | white 8.2 / 12.1 | `#E4EBFA` |
| Kitchen red | Shopping, Meals | `#C2391F` | `#7A2A1E` | white 5.4 / 9.6 | `#FFEFD2` |
| Evening green | Calendar | `#1C5747` | `#123A30` | white 8.4 / 12.6 | `#FBE9E3` |
| Honey | Money | `#F2B632` | `#6E4A0C` | ink `#2A1730` 9.1 / white 7.9 | `#FFF0CC` |
| Plum | Movies, Messages | `#6B2852` | `#451A36` | white 10.2 / 14.4 | `#F8E3EC` |

- The kitchen red is a step deeper than the prototype's `#C93F29`, where a dimmed segment name fell to 3.3:1. Unselected names are 85% white, which gives 4.3:1 on the new red at large bold sizes. The other fields clear 6:1.
- **Dark appearance is the Dusk prototype's mood:** deep fields and a near-black ground tinted a little towards the place, not violet-black everywhere.
- **Bright sky in dark appearance:** half a screen of noon sky on a black app is glare. In dark appearance the day sky is toned down, as through half-drawn curtains. The hour still reads.
- **Red never means danger here.** Overdue stays the existing danger text with the word, on the pale ground, never on the red field.

### The five accent themes

**They stay, and they colour what you touch. Places colour where you are.**

- Accent: primary buttons, selection pill, switches, tab selection, links.
- On a field, controls are white or ink, never accent. Every theme's accent against the place fields computes to 1.1 to 3.7:1, so accent on a field is simply not allowed.
- The five theme inks already pass on all five grounds (4.65:1 or better), and so do the secondary and tertiary text roles. No new text colours are needed.
- The Backdrop's accent wash is replaced by the place's ground. **This changes an existing rule**, for a reason: it is the wash that makes all ten screens look the same.
- Add a sixth theme, **Paper** (aubergine `#2A1730` fills in light, warm cream in dark), as the default for new installs. Nobody's chosen theme is changed.
- **Places in colour** can be switched off in Appearance. Off gives the current Backdrop and theme wash, for anyone who loves their Neon Night.

### Type

- **Young Serif** (free, OFL, 107 KB) for four things only: segment names, section headings, Nestie's name, ceremony titles. I checked the file: every Turkish and Swedish letter is there, `₺` is not.
- **Everything else stays in the system font.** Numbers and money never use the serif.
- It takes over from rounded as the display voice, so the app still has one. Rounded stays for large figures. This changes the readability doc's type rule.
- One weight only, so with Bold Text on, headings use the system serif in bold instead.
- Today's sentence stays in the system font. It is information that changes every hour.

### Edge, cards and glass

- **One wave for the whole app,** still, about 12 pt deep. It moves a little sideways when the segment changes (0.3 s) and never by itself.
- **Cards become solid paper** (white in light, raised neutral in dark) wherever a list sits on a ground. **This changes "glass on cards".** Glass over a flat pale ground has nothing to refract and only turns grey. The readability audit already lists glass in the content layer as finding 9.
- **Glass stays where something is behind it:** the bar, tab bar, dock, the capsules on Nestie's sill, sheets' controls, the shop's controls and the purchase card.

---

## 5. Care, with your hands

### The Visit

The room fills the screen. Top: X on the left, jar on the right. Under Nestie: its name, a line in words, three care tools. Pull up a short sheet for growth, "Raised by the house", Decorate, Album and Holidays. Decorate puts things up in this same room at full size, which is also the best argument the shop has ever had.

### Verbs by life

| | First | Second | Third |
|---|---|---|---|
| Plant | Water | Light | Say hello, later Wipe leaves |
| Pet | Feed | Play | Stroke |
| Egg or sleeping baby | Warm | Sing | Stroke |

### Each verb

Gesture on the thing itself, not on a panel. One tool at a time. Around five seconds.

| Verb | Gesture | What you see | Haptics | Sound (phase 3) | Result |
|---|---|---|---|---|---|
| **Water** | Hold the can over the pot, let go to stop. A mark on the pot shows the sweet spot | Can tips, soil darkens from the top, leaves lift | Soft continuous texture while pouring, one tap on letting go | Pour | Drops shake off the leaves |
| **Light** | Drag the sun along its arc | Sky, shadows and leaf light follow the finger | A tick at the sweet spot, once | None | Leaves turn to it, then the real hour eases back |
| **Feed** | Hold to fill the bowl | Food piles up, the pet leans in, then eats | Grain-like ticks, one per few pieces | Kibble, crunch | Licks its nose, hearts |
| **Warm** | Hold the lamp's switch | Glow grows, the egg rocks | A slow double beat like a heart, strengthening | None | The egg wiggles |
| **Stroke** | Rub back and forth anywhere on it | Leans into the hand, eyes close, fur or leaves follow | Soft ticks with speed, then a purr for cats only | Purr, rustle | Settles, sighs |
| **Play, Sing** | Tap the toy or note, three times | Chases a feather, a dragonfly, a bubble | One tap per catch | Bell, notes | A hop, then a tired flop |

- **On Today itself** the sill button is one tap: today's quick pour, as now. Tapping Nestie opens the Visit, where a touch pets it. Today is for passing by, the Visit is for staying.
- **Failure never punishes.** Too little: "A little more next time". Too much: a puddle and "A bit soggy, but happy". Growth, Leaves and mood are the same as for a perfect one. Perfect gets a better animation and nothing else.
- **Growth is unchanged.** The first care of the day from each person counts, whichever verb. The rest is play and says so by having no counter. No server change is needed for this.
- **Accessible equivalent:** every tool has a plain button ("Just water it") that plays the good outcome. It is the default when VoiceOver, Switch Control or Voice Control is on. Reduce Motion replaces travel and tilt with fades, and the result still shows.
- **Interrupted?** Letting go early, a call, or leaving the room counts as "a little". Nothing is lost.
- **Sound:** only in the Visit, off by the silent switch, mixes with the person's music, with a switch in Settings. Sounds are generated by our own script, so no paid library.

---

## 6. The house, felt in the scene

Rules: one event, one reaction. Only your own action vibrates. Nothing blocks a tap. If the scene is offscreen, the reaction plays in the place header you are looking at, and Today shows the result later.

| What happens | On the screen you are on | At Nestie's window | Grows Nestie |
|---|---|---|---|
| You tick a chore | The garment drops off the line into a basket, and the small Nestie hops | A drop falls and lands (exists), leaves lift | Yes |
| The last chore of the day | The line empties, a bird lands on it | "All clear" draws its tick, Nestie stretches | Yes |
| You untick it | The garment is pegged back | Nothing | Reverses |
| You buy things | Fruit lands in the bowl, one per item | One basket on the sill per trip, not per item | Yes |
| A bill is paid | The envelope is stamped "Paid" and slides away. No bounce, no confetti | A stamped envelope on the sill until you next open | **No**, so no sparkle |
| Dinner is decided | A plate lands on the table | A warm window glow from late afternoon | Yes |
| A movie match | The existing match moment, then the lamp dims | Popcorn on the sill that evening | Yes |
| A problem is fixed | Its window goes from amber to calm | Nestie looks up, a bigger drop | Yes |
| Settling up | The existing stamp | Nothing | No |

The scene must only sparkle for what really grows it. Bills, notes and messages do not feed growth on the server, so the scene does not pretend they do.

**A housemate, live.** While Today is open and Maya ticks a chore, a small paper bird crosses the sky, drops the drop and leaves a line on the sill for four seconds: her face and "Maya finished: Take out the bins". No vibration, no sound. At most one every ten seconds, and a burst becomes "Maya finished 4 things".

**While you were out.** On opening, if others did something since your last visit, the sill says so once: "While you were out: 3 things done", with up to three faces. It fades by itself, and a tap opens the activity list. Quiet if there was nothing. Absence is never mentioned.

People who are blocked are left out of both, as they are elsewhere.

---

## 7. Every place

**The strip.** The field colour starts behind the status bar and runs down past the segment names. Scenery stands in the last 64 pt, then the wave. On a 16e the content starts about 40 pt lower than today at rest. Scroll, and the scenery slides away, leaving exactly today's chrome in the place's colour. On an SE-size the scenery is 40 pt. At accessibility text sizes there is colour and no scenery.

Everything drawn from data should use what the screen already loads, not a new read. That still has to be confirmed for Meals (who is home), Money (bills while on another face) and Messages (unread chats). Scenery is a still picture, redrawn only when its data changes.

| Place | Scenery | Live data in it | Only decoration | What stays fast |
|---|---|---|---|---|
| **Today** | Nestie's window | Hour, mood, stage, decorations, who did what | Hills | Tick a chore or claim a problem from the first rows |
| **Tasks** | A washing line | One garment per chore late or due today, up to 6. Late ones hang crooked | Hills | Tick with one tap, + at the edge |
| **Shopping** | A bowl on a checked cloth | The bowl fills with the share bought. This replaces the ring card | Bottle, onion | The composer stays at the bottom, always ready |
| **Calendar** | Today's sky as a line | The sun or tonight's real moon at the hour, a small flag at each of today's events | Hills | Month, Week, Agenda, + |
| **Meals** | A laid table | Tonight's dish on the plate, or an empty plate. One setting per person home for dinner, else per member | Cloth | Change tonight in two taps |
| **Movies** | A lamp and sofa | Lamp lit while a round is open, one mug per person who has finished | Popcorn | Start or continue the round |
| **Money** | A shelf | One envelope per bill due in 7 days, up to 4. Overdue stands forward, with a mark | Plant | Add expense, scan, settle up |
| **Problems** | House fronts at dusk | One window per room with something open. Amber is open, an urgent one has a mark | Roofs, tree | Report, "I'll do it" |
| **Notes** | A corkboard | Up to 3 pinned notes in their own colours, no readable text | Pins | Tap to edit, compose at the edge |
| **Messages** | A table in the evening | One steaming mug per chat with unread messages, up to 4 | Lamp | The list, compose. Inside a thread: no scenery at all |

- **No jar on Money.** Paper puts a coin jar there. The app already has a house jar holding Leaves and Sparkles, and two jars would suggest you can pay rent from one.
- **Numbers are always written too.** Scenery never carries something that is not also in the list.
- **Bounded:** at most six objects, then it simply stays full. No "+12" labels in a picture.
- **Pushed pages** (a recipe, an event, a problem) keep their minimal bar and take only the ground colour. Cooking mode and the swipe deck stay as they are.
- **Settings, sheets, the paywall and the bell** stay neutral.
- **Rooms** (Problems, phase 3): the dollhouse. Each room is lit by its open problems, with a proper list under it.

---

## 8. Every other state

| State | What happens |
|---|---|
| **First run, no companion** | The window is there with an empty sill, a seed packet and a small egg. "Something wants to grow here." One button: Pick one. "Not now" makes the scene Small, with the packet still on the sill. Never asked again as a popup |
| **Loading** | The window at the right hour, without Nestie, never an invitation until the house has answered (existing rule). Offline: the last known scene from the cache |
| **Couldn't load** | The window and the existing sentence, no blank half-screen |
| **Between two companions** | An undecided seed in a pot, and Vote or Pick one on the sill |
| **Empty places** | An empty line, bowl or table with the existing "Add the first …" action. Empty means calm, not failed |
| **Thirsty** | One droopy pose, one line ("The soil is getting dry"), the care button. No red, no badge, no countdown |
| **Neglected** | Dozing under its cosy. It never dies, shrinks or leaves. One care or one chore wakes it completely, with the biggest welcome in the app. We never say how long you were away |
| **One-person house** | No "the house" or "together" copy, no "While you were out". The log says "Raised by you". Direct pick instead of a vote (exists) |
| **Free house** | Nestie, the Visit, all care, all scenery: free. A locked place shows its colour and a still scene without data, then the usual preview. Nestie never advertises Plus |
| **Nestie off** | There is no switch today, so this adds one in Customize Today: Big, Small, Off. Per phone and house, so one person's choice never hides it from the others. Off: no scene, no face in the bar, dock or strips, and growth goes on. The Visit stays reachable from Customize |
| **Reduce Motion** | Wind, birds, hops and travel stop. Changes cross-fade. Gestures still work. Haptics stay |
| **Reduce Transparency, Increase Contrast** | Sill capsules become solid. Cards get an edge. Fields go one step darker (Money: lighter) |
| **VoiceOver** | Order: bar, Nestie, sentence, list. Nestie is one element: "Magnolia, thirsty, young tree", with actions Water, Visit, Decorate. Place scenery is hidden from it, because the list says it all. Arrivals are announced politely, once |
| **Low Power or hot phone** | Same picture at 20 fps (exists), no birds, plain transitions, no sound |
| **Landscape, iPad** | The app target is iPhone only. Nothing to design now |

---

## 9. Phases

Order matters more than size. Each phase ends with a build on the owner's phone and an explicit GO.

### Phase 1: the first release that feels like another app

1. Gate: the art sheet from section 4, and the Today scene in the Lab with the real house.
2. Today: Expanded, Small, Collapsed and Off, wave edge, sheet, face in the bar.
3. The Visit with everything moved into it, one hands-on verb per life (Water, Feed, Warm) and Stroke for all.
4. A housemate arriving live.
5. All ten places: colour, ground, edge, serif names, solid cards, a still scene with a small Nestie. **Tasks and Shopping with live data and reactions.**
6. Settings: Nestie's size, Places in colour, the Paper theme.

Colour on all ten from day one is deliberate. If only Today changed, the spell would break on the first tab tap.

**Check on a phone**

- [ ] On a 16e, open Today with four things due: the scene is about half the screen, and three full rows are visible without scrolling (the old build shows one at most).
- [ ] From a cold open, tick a due chore in one tap with no scroll.
- [ ] Scroll Today hard for ten seconds: it feels as smooth as Tasks. The frame meter shows no more late frames than the build before.
- [ ] Hand the phone to someone with titles covered: they can tell Tasks, Shopping, Money and Messages apart.
- [ ] Pour too little, too much and just right: all three make you smile, and none changes Leaves.
- [ ] Stroke a pet up, down and sideways for ten seconds: the room never closes.
- [ ] Two phones: tick a chore on one, and within a few seconds the other shows who did it, without vibrating.
- [ ] Mark a problem urgent: the scene shrinks and the problem is the first thing you read.
- [ ] Every decoration the house owns looks right in the big window at noon, dusk and midnight, in light and dark.
- [ ] Largest accessibility text, VoiceOver, and Reduce Motion: tick a chore and care for Nestie in each.
- [ ] Set Nestie to Off: Today is a clean list. The other phone still has Nestie.

### Phase 2: the house comes alive

All ten sceneries live, with the reactions in section 6. Light, Say hello, Wipe, Sing, Play. Naming. While you were out. Raised by the house. Stage moments. Nestie's face in the empty dock. Pull down on Today to open the Visit, with the tap still there.

**Check on a phone**

- [ ] In every place, do the main action: something in the strip answers within half a second.
- [ ] Each strip matches its list: count the envelopes, garments and mugs.
- [ ] A new name appears on the other phone at once. An older app version still shows the species.
- [ ] After a housemate did three things, opening the app says so once, and not again.
- [ ] A one-person house never reads "together" or "the house did".
- [ ] Pulling Today down slightly does nothing. Pulling it clearly opens the Visit with one tap felt.

### Phase 3: depth

Sound. The dollhouse as Problems' Rooms. The garden: grown companions standing together in one evening scene in the Album. A visitor at the window. Whether to regroup tabs, if people ask.

**Check on a phone**

- [ ] The silent switch silences everything, and music keeps playing under the sounds.
- [ ] A lit room opens the problems of that room.
- [ ] An album of twelve scrolls without a stutter.

### How we know it worked

Finishing a chore takes no longer than before. More people in a house care for Nestie, not one person more often. Few choose Off. The growth rows and the activity feed already hold the first two, so no tracking is added.

---

## 10. Copy

Swedish needs the same strings written natively, since the app ships in it. Turkish is in the `sen` form. Plurals need their catalog variants.

| Where | English | Turkish |
|---|---|---|
| Customize: size | Nestie on Today | Bugün'de Nestie |
| Options | Big · Small · Off | Büyük · Küçük · Kapalı |
| Footer | Only on this phone. It keeps growing with the house either way. | Sadece bu telefonda. O yine evle birlikte büyür. |
| Open the Visit (also VoiceOver) | Visit | Yanına git |
| One-time hint | Decorate, Album and the jar are in here now. | Süsle, Albüm ve Kumbara artık burada. |
| Empty sill | Something wants to grow here | Burada bir şey büyümek istiyor |
| Body, house | Pick a seed or an egg and raise it together. | Bir tohum ya da yumurta seç, birlikte büyütün. |
| Body, alone | Pick a seed or an egg. It grows as you look after your home. | Bir tohum ya da yumurta seç. Sen evinle ilgilendikçe büyür. |
| Buttons | Pick one · Not now | Seç bakalım · Şimdi değil |
| Care: plant | Water · Light · Say hello · Wipe leaves | Sula · Işık ver · Selam ver · Yaprağını sil |
| Care: pet | Feed · Play · Stroke | Mama ver · Oyna · Sev |
| Care: egg | Warm · Sing · Stroke | Isıt · Şarkı söyle · Sev |
| Hold, plant | Hold to pour | Sulamak için basılı tut |
| Hold, pet | Hold to fill the bowl | Kâseyi doldurmak için basılı tut |
| Hold, egg | Hold to warm it | Isıtmak için basılı tut |
| Light | Drag the sun | Güneşi sürükle |
| One tap | Just water it · Just feed it · Just warm it | Direkt sula · Direkt mama ver · Direkt ısıt |
| Good | Just right | Tam kararında |
| Too little | A little more next time | Bir dahakine biraz daha |
| Too much, plant | A bit soggy, but happy | Biraz fazla oldu ama keyfi yerinde |
| Too much, pet | That's a big bowl | Koca bir kâse oldu |
| Light, any | Cosy enough | Böyle de güzel |
| Stroke done | So content | Keyfine diyecek yok |
| Thirsty plant | The soil is getting dry | Toprağı kurumaya başlamış |
| Hungry pet | Someone's hungry | Birinin karnı acıkmış |
| Dozing | Having a nap. Say hello to wake it. | Şekerleme yapıyor. Uyandırmak için selam ver. |
| Waking | Look who's up! | Bak kim uyandı! |
| Housemate, chore | %@ finished: %@ | %@ bitirdi: %@ |
| Housemate, several | %@ finished %lld things | %@ %lld iş bitirdi |
| Housemate, care | %@ stopped by to say hello | %@ uğrayıp selam verdi |
| Catch-up | While you were out: %lld things done | Sen yokken %lld iş halledildi |
| Log | Raised by the house · Raised by you | Hep birlikte büyüttünüz · Sen büyüttün |
| Naming | Give it a name | Adını koy |
| Skip naming | Leave it as %@ | %@ olarak kalsın |
| Last chore done | The line's empty. Nice one! | İpte bir şey kalmadı, eline sağlık! |
| Bill stamp | Paid | Ödendi |
| Appearance | Places in colour | Renkli ekranlar |
| Its footer | Each place gets its own colour and a little scene. Off keeps it plain, in your theme. | Her ekranın kendi rengi ve küçük bir sahnesi olur. Kapatırsan temanla sade kalır. |
| Theme name | Paper | Kâğıt |
| Sound (phase 3) | Nestie's sounds | Nestie'nin sesleri |

Names are always the subject in the Turkish lines, so no suffix has to agree with a name.

---

## 11. Decisions only the owner can make

| # | Question | Recommendation |
|---|---|---|
| 1 | Painted Nestie in a paper house, or the whole app in cut paper? | **Combine.** Sold and earned art stays as it is |
| 2 | Keep the five tabs, or move to Kitchen, Home, Money, Together? | **Keep.** Revisit after phase 2 |
| 3 | Place colours replace the theme's background wash, and list cards become solid instead of glass? Both change your current rules | **Yes to both,** with a switch back to the plain look |
| 4 | Young Serif for headings? | **Yes,** headings only |
| 5 | Scene Big by default for everyone, including people updating? | **Yes.** Small and Off are in Customize |
| 6 | Is a perfect pour worth more than a clumsy one? | **No.** Same growth, no Leaves for care |

Phase 2 also needs a yes for naming, which adds one optional field on the server.

## 12. Notes for the technical plan

- The live canvas goes from 236 pt in a card to about 400 pt at full width, close to twice the area. Measure on a real iPhone before anything else is built on it. If it does not hold, lower the frame rate before touching the picture.
- One live scene at a time. Strips and faces are stills through the existing portrait path.
- Backdrops must extend upward and sideways past the 560×360 space they were designed for. `SkyKeepClear` must learn the new bar, chip and sill capsules.
- The bar's status text must follow the sky, not only the appearance, or it disappears at night in light mode.
- The strip must not undo the staged segment switch (`SegmentedRoot`, `onStage`). The art can arrive one beat after the colour.
- Verify on a device that no system gesture closes the Visit during a stroke.
- Older app versions are unaffected: phase 1 should need no server change. `companion:forHome` sends `recent` (kind, time, person), and a chore's title comes from the completions Today already holds.
- New store screenshots are needed in all three languages, since nearly every screen changes.
