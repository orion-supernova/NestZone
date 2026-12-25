# NestZone

A shared-household iOS app: tasks, shopping, notes, messages, recipes, movie
lists, house problems, and a "what should we watch" swipe game. SwiftUI + The
Composable Architecture on the client, self-hosted Convex on the server.

## Layout

```
NestZone/                 the app target — one module, four layers
  App/                    AppFeature (root), MainFeature (tabs), Route (every
                          pushable screen, one stack per tab), Modules (which
                          module lives in which tab group), AppView
  Core/
    Models/               domain types, typed ids, Timestamp, AppError
    Network/              ConvexConnection + one @DependencyClient per domain
    Localization/         L10n accessors for the String Catalog
  Design/                 Liquid Glass surfaces, theme, motion, components
  Features/               one folder per feature: <Name>Feature.swift + <Name>View.swift
    Inbox/                the bell: household activity + the app's changelog
    Customize/            Today's sections: Automatic, Always or Off, and their order
    Now/                  the dock over the tab bar, and tonight's dinner
    Capture/              Add anything: one field that files a line in the right module
    Scan/                 a receipt or bill photographed, read on the phone, filed in Money
    Companion/            Nestie: the house's plant or pet, half of Today, and its room
  Resources/              Localizable.xcstrings, bundled sample recipes
backend/convex/           Convex functions (queries, mutations, actions)
backend/changelog.json    the app's release notes — see "Shipping a change"
backend/DEPRECATIONS.md   what may be removed from the backend, and when
Docs/Companion/           Nestie's plan, prototypes, holiday sources — start at HANDOFF.md
Docs/index.html           every doc in one place (local, never published); rebuild with python3 Docs/build-hub.py
Docs/Launch/              the App Store launch plan: NestZone Plus, Nestie on, review readiness
deploy.sh                 the release: backend, changelog, version, merge to stage
XCODE_CLOUD.md            what builds the app once stage is pushed, and its setup
ci_scripts/               Xcode Cloud's post-clone hook: trusts this app's macros
```

Features never reach into each other. They meet in `MainFeature`, which is the
only place that knows the shape of the whole app.

## Navigation

Five tabs: **Today**, **Lists** (Tasks, Shopping), **Plans** (Calendar,
Meals, Movies), **House** (Notes, Money, Problems) and **Messages**. Every module lives
in exactly one group (`HubModule.group`), behind a segment switch at the top of
its tab, so it is never on two tabs and never on none. There are no pinned
single-module tabs and no Household list any more — testers called a tab for
the shopping list alone overkill. Notes is in House because it is the house's
reference board (the Wi-Fi, the landlord, the bin day), not a list to tick off.
House opens on Money for a Plus house and on Notes for a free one (the first
`pro:status` answer moves a free house off Money and Problems,
`MainFeature`, and `TabGroup.defaultModule` is Money on the assumption of Plus,
as `ProStatus.isPro` is until it is known); once a person picks a segment, the
remembered one wins (`TabSegments`, per device). A name stored under a group
it no longer belongs to is read for the group it belongs to now, so a
remembered "notes" simply becomes House's. The Lists tab's glyph is
`list.bullet.rectangle` so the tab and its Tasks segment (`checklist`) do not
read as one symbol.

**One name per place.** Meals (the tab segment, the screen, and the inner
switch "Ours · Explore"); Movies, with built-in and own *Watchlists*; "Movie
night" for the game everywhere; "Who's doing what" for the chore split
(shelf and screen title); the bell's halves are Activity · Updates; problems
are "Problems" on screen whatever the code calls them.

**The bar rule.** The avatar (Settings) and the bell are on Today alone, one
each side (`sessionToolbar`); the bell's count rides on the Today tab's system
badge, so new activity shows from every tab. Every other tab root keeps its
bar for its own screen: at most **one** item on the left — the screen's one
secondary tool (`.topBarLeading`: Tasks' Who's doing what, Calendar's history,
House's At a glance) — and on the right the screen's search and its add or
compose, the add at the edge (`.topBarTrailing`, two items at most). A screen
with more secondary tools than one puts the rest in its content, or in one "⋯"
menu that *replaces* the left tool; never a third item in a group. Search is
the system's, minimised into the bar (`segmentSearchable`, which also places
the search item itself, so declare it *after* the screen's `segmentToolbar`:
the bar lists outer modifiers first) wherever the whole screen is searchable:
Notes, Meals, Movies (watchlists), Calendar, Tasks, and Money (it searches
the whole ledger, `finance:search`, and opens on the Ledger face); in-content
search stays only where it searches one face (Problems' List). Glyphs:
`square.and.pencil` where you write (Notes, a new chat), `plus` where you add
a thing. The add is the one accent item; every other bar icon is neutral
(`.tint(.primary)`). House → At a glance is an ordinary left item on each House
screen (`HouseStatsButton`), not a control in the switch. Pushed screens keep
a minimal bar: Back and at most one menu or action. With the dock Off, Add
anything is the `+` on Today's bar. Empty states offer the same action as the
bar's add, worded "Add the first …".

**One inner switch.** Every switch between the faces of one screen — Tasks'
To do/Done/All, Meals' Ours/Explore, Calendar's Month/Week/Agenda, Money and
Problems — is `InnerSwitch` (`Design/Components`): the sliding accent pill on
glass, a button per face with the selected trait, a tick on the person's own
tap, no stretch under Reduce Motion. Not a system segmented control: two of
those stacked under the type-set segment switch read as one control with a
second row. (The bell's Activity · Updates carries unread counts in each half
and keeps its own switcher.)

**A specific thing opens as its own page.** An event or occurrence opened from
outside Calendar (Today, the dock, a bill, a problem's visit) pushes
`Route.eventDetail` (`EventPageFeature`: the detail sheet's content as a
screen, with the roster, the plan, edit and delete); inside Calendar it is
still a sheet over the grid. A problem opened from outside Problems pushes
`Route.issueDetail` (`IssuePageFeature`), the detail only, never a second whole
Problems screen. A recipe has one route, `Route.recipeDetail`, used by Meals
and Today alike. Back always lands on the screen that asked.

A segment is built the first time it is shown and kept after that
(`SegmentedRoot`): the screens that are not on show stay in the `ZStack` at no
opacity, untouchable and hidden from VoiceOver, so going back costs nothing and
each keeps its scroll position and its live reads. A switch is staged: the
fade (scoped to the opacity alone, `.animation(Motion.fade) { $0.opacity }`,
because an `animation(value:)` on the container animated every row and the
bar too) and the underline land in the tap's frame, and the bar items, search
and entrances follow 50 ms later (`onStage`). Warm switches went from about
55–98 ms to about 55–80 ms. The first switch to a module is view construction,
which keeping alive cannot remove, so Calendar, Issues and Finance build in
beats (`stagedBuild` and `Staged`, `Design/Staged.swift`): the bar and the
container in the tap's frame, each piece a frame after the one before, fading
up as it lands. That took their first build from 245–280 ms to 130–155. A
`List` screen cannot be staged (a list that is nothing has no toolbar), and
Tasks, Shopping, Recipes, Notes and Movies are still 115–200 ms
on the simulator (on an iPhone 16e in Release: first builds 42–86 ms, returns 31–45,
warm 30–50, so a phone does not need this work; HANDOFF.md, step 1). About 40% of
that is the simulator, not the app: SwiftUI asks the runtime once per field
type whether it is a `DynamicProperty`, and a cold answer costs a millisecond
there because the simulator reads every framework's conformance records off
disk, where a device has a table the system built. Warming those answers in
Debug was tried and dropped — it flattered the simulator and changed nothing
a person feels. The real number was a Release build on a phone, now taken (above). There is no
slow *return*: the one that was measured was a first build, because
`-segmentCycle` used to end on the last segment, which is remembered, so the
next launch opened there. It now ends where it began. See
`Docs/Companion/HANDOFF.md`, step 0, for the numbers and what is open.
`SegmentedRoot` tells each screen where it stands through
`\.segmentPhase` (`onScreen`, `leaving`, `away`; `segmentChosen` is the same
without the 50 ms lag), and what only makes sense in front of a person waits
for it: a module's bar items and search go through `segmentToolbar` and
`segmentSearchable`, never a bare `.toolbar` or `.searchable` at a module's
root (the bar is the stack's, so every kept segment's items would stand in it
at once); `appear`, `drawIn` and `bounces` rewind once the screen has faded out
and play again when it returns; `pulse` and the loading shimmers stop; and work
a live push could start, a haptic or a celebration, goes through `segmentTask`
(Finance's square-up does), which is cancelled the moment the segment is left.
**Never read `\.segmentPhase` in a screen's own `body`**: it changes three times
in a switch. Read it through `LivePhase` in a modifier of a few lines, which
also answers `onScreen` for anything presented, because a sheet declared
inside a segment inherits the environment. A new module screen, or a new
continuous animation, follows the same rules. Measure a switch with
`-frameMeter 1 -openTab lists -segmentCycle 4` (Debug): it opens on that tab
and, after five seconds, walks its segments every four, so each switch lands in
a log window of its own (`-segmentCycle 1` walks every 1.5 s, straight from
launch). `-autoScroll 1` scrolls the page on show up and down and logs where it is, and any
measuring run keeps the phone awake. `-frameMeter 2` also logs every late frame with its time, to see how a
switch splits across frames; `-appTabSegments "calendar,tasks,finance"` opens
each tab on the segment you name, to measure a first build of any of them.

- **Launch, measured on the simulator (Release, MEASURE).** The first screen
  is the launch view; Today replaces it once the session has been restored
  (about 500 ms of network, nothing to optimise on the device) and then draws
  in one frame of about 570 ms, which is what `-frameMeter 2` calls the first
  late frame. Most of that is SwiftUI building a `TabView` and a
  `NavigationStack` for the first time; the app's own code in it (store, reducer
  state, `HomeView.body`) is about 60 ms. Two things in the measurement are
  the simulator and not the app: about 700 ms before `main` (dyld loads every
  framework off disk, notifying the debugger of each) and the accessibility
  bundles loading. The first `Text(LocalizedStringResource)` used to cost
  about 200 ms of the frame, inside the tab bar's labels (Markdown parsing
  scans every attribute scope the runtime knows); `LaunchWarmup` does one off
  the main thread at launch, so the frame finds it done. Measure launch with
  `sample <pid> 5 1` started right after `simctl launch`, not with Time
  Profiler: it is wall-clock, symbolicated for the app and for SwiftUI, and
  shows time spent blocked, which Time Profiler on the simulator leaves out
  and cannot symbolicate. Staging the first Today build the way Calendar is
  staged was not done: the dock and Nestie each cost under 10% of the frame
  when removed outright, and the dock cannot be built a beat late without it
  sliding in.
- **Optimistic launch.** With a stored session and a cached home, the tabs are
  drawn from the cache while the session restores (`isProvisional`).
  convex-swift sends a read or write immediately with whatever identity it has,
  so `ConvexConnection` waits on `AuthGate` first: reads wait, writes wait and
  fail `.offline` if the restore cannot reach the server, and a refused session
  ends both quietly. A new network path must go through `subscribe`, `mutate`
  or `act`, never `client` directly. Every way out of a closed gate leaves it
  open or rejected (restore answered, refused, cancelled, signed out, signed
  in). A write waits at most 8 s, then fails `.offline` so its rollback runs;
  writes that waited are released in the order they were made and then run in
  parallel like any others (nothing else orders writes, and a chain let one
  stalled write hold every other). Signing out before the restore has answered
  stays on a spinner until the restore ends or 10 s pass, then signs out with
  whatever push token exists; the sign-out ends the session itself (the
  delegate `signedOut` -> `endSession`), not by waiting for the SDK's
  `.unauthenticated`, which the root ignores while the launch is provisional.
  A Keychain that cannot be read is never "no session": only a Keychain that
  answered "nothing" is, and the launch decision reads it off the main thread
  (`LaunchWarmup`).
  `-optimisticLaunch 0` (Debug, MEASURE) launches the old way. See
  `Docs/Companion/HANDOFF.md`, step 0b.
- **The connection heals itself** (`ConnectionSupervisor`, `Deadline`; log
  category `Reconnect`). The SDK's Rust client reconnects its own socket, which
  is not enough: after a long background the socket is half-open (its 30 s
  silence check runs on a clock that stops while iOS has the app suspended),
  the JWT has expired, and the refresh exchange goes over a second socket (the
  auth provider's `actionClient`) that went stale in the same nap. So
  `ConvexConnection.client` is *not stored*: the supervisor owns it and
  replaces it with a fresh `ConvexClientWithAuth` that has already done
  `loginFromCache`; only a client that authenticated is swapped in, and a
  failed attempt changes nothing and is retried with backoff (2 s doubling to
  60 s, jittered; a replacement that never connects counts as failed; one at a
  time). The old client is retired through its own `ClientAuthAdapter`, which
  breaks the SDK's retain cycle without touching the Keychain. Every live
  `subscribe` is told (`observe`) and re-opens the same query on the new client
  with its `last` kept, so features' effects are untouched.
  - **Triggers:** more than 10 s in the background, or the network path
    returning or changing (while away too) → replace at once. A shorter absence
    or a stretch inactive (Control Center, a system sheet), a write or action
    with no answer → **probe first**, replace only if nothing answers. The
    socket "connecting" for 15 s, or a read with no first answer in 12 s →
    replace. Never while inactive, signed out or restoring.
  - **A probe must be a round trip.** It subscribes `health:ping` with a fresh
    nonce, because the Rust client hands a second subscriber to a live query its
    cached value without asking the server. Any server answer counts, "no such
    function" included. For the same reason a delivery never means
    "connected": only the socket's own events do.
  - **Tokens:** the JWT is refreshed 3 min before it runs out (counted from
    when it arrived, `exp - iat`, so a wrong phone clock is harmless) and pushed
    to the current client only. A read or write refused with "Not
    authenticated" triggers one recovery, at most one exchange per 15 s. One
    exchange at a time, and the gate is held until the exchange itself ends,
    never released by a caller giving up. A late or stale answer writes nothing
    over a sign-out or a newer session, and a refusal about an already-replaced
    token signs nobody out. A refusal of the *current* token ends the session
    (`authState` → `.unauthenticated`): nothing else would announce it.
  - `restoreSession` on an already-authenticated client only tops the token up;
    logging a live client in again would publish `.unauthenticated` on failure.
  - **Never let a client go without `ConvexClientKeeper`.** The SDK's Rust
    object owns the runtime its callbacks run on, and the auth bridge holds it
    too, so a signed-in client dropped the plain way is freed from inside that
    runtime, Rust panics and the app crashes (2.0.4 and 2.0.5, on the way back
    from the background). Every `ConvexClient` made anywhere is `hold`-ed at
    birth and freed on the keeper's queue once nothing else refers to it.
    `ConvexClientReleaseTests` reproduces the crash with
    `TEST_RUNNER_REPRO_UNPROTECTED=1`; run it after any SDK update.
  - Auth state is the supervisor's forwarded `authState`, not a client's.
    Deadlines, all through `Deadline.run` (an unstructured race, because the
    Rust futures ignore cancellation and a task group would wait for them):
    `first` 15 s (throws, so the screen can offer a retry), mutation 30 s and
    action 60 s (`.offline`, so the rollback runs), the refresh exchange 8 s
    (under the library's 10 s refresh-token reuse window; never cancelled, a
    late answer still stores its rotated token, and a timeout is retried at once
    on a new action socket). A write waits for a replacement in progress (up to
    8 s) so it is not sent down a client about to be dropped.
  - A live read that has delivered keeps retrying server errors with backoff;
    a refusal that cannot change ("not found", not a member, bad arguments)
    still ends it. A new subscription path goes through `subscribe`; a screen
    that shows a skeleton while it waits shows an offer to try again after a
    while (Inbox's `feedStalled`).
- **A tap switches tab or opens a screen in place — never both.** A whole
  module goes to its tab, switched to its segment and popped to root. A
  specific thing (an event, a problem, the chore split) is opened on the stack
  the request came from. The old Home → Hub tab-jump left the back button
  leading somewhere the person had never been.
- Screens ask; they do not navigate. A feature raises a delegate, `RouteStack`
  turns it into a `Target`, and `MainFeature.open` decides. A new cross-link is
  a new `Target` case, not a push from inside a feature.
- **The dock** (`NowFeature`, drawn by `NowDock` as the tab bar's bottom
  accessory) pages sideways through the live things, most urgent first: an
  event under way or within three hours, tonight's dinner after 16:00, an open
  movie round. Each has a paper emblem that moves for a few seconds when it
  arrives and then rests, and its own button (Join, Cook, Vote). The `+` is
  always there; held, it picks a kind for Add anything. Nestie is not in the
  dock (owner, 2026-12-25): Today has her. It lives for the whole tab bar, so
  its subscriptions do too. `tabViewBottomAccessory(isEnabled:)` is 26.1, behind `#available`: the
  app's floor stays 26.0.
- **Invites are links and QR codes; the typed code still works**
  (`Features/Invite/`, `InviteClient`, backend `invites.ts`). Settings →
  "Invite someone" opens `InviteSheet`: a QR code (`qr`, ten minutes, created
  on open, replaced 8 s before it runs out, when its `invites:status` says it
  is used up, and on a tap when it was revoked, never automatically, or two
  phones would revoke each other for ever; nothing runs while the app is not
  active, and closing the sheet revokes the code) with a system-drawn
  countdown, "how many people" (1, 3, 5, anyone) and a share-sheet link
  (`link`, a week, five uses). A link is `https://nestzone.walhallaa.com/j/<token>`
  (12 characters; Associated Domains entitlement, which also keeps the older
  `nestzone-convex-api` host) or `nestzone://join/<token>`; the root's
  `onOpenURL` and web-browsing activity send `inviteLinkOpened`, and any other
  URL (the calendar copies' `nestzone://event/...`) only opens the app. The
  link is held in `@Shared(.pendingInviteRaw)` (token and open time, a day) and
  presented by `AppFeature` as `InviteJoinSheet` once the person is signed in,
  named and on a screen that can hold a sheet. Join redeems, then the root
  switches to the house when it reaches the live list (`joiningHome`: a
  selection made earlier would be dropped as stale). A first run that joins by
  invite skips the rest of the tour and still gets Plus and the first win. A
  second house without Plus hands the refusal to the root for the paywall
  (`redeem` never opens it itself). The join sheet accepts a link, a token or
  the old code, and scans QR codes with VisionKit (`QRScannerScreen`).
- **Tonight's dinner has one owner.** `NowFeature` holds the meal plan and
  presents the dinner sheet; Today, Meals and the dock all ask it, and
  `MainFeature.propagateNow` hands tonight down to the screens that draw it.
- **Today draws nothing to say "nothing".** Every section is Automatic (drawn
  only when it has something), Always (one quiet line when empty) or Off, set in
  Customize. A quiet day is the sentence "All clear" and the links at the foot.
  **Pinned note** is a section, Automatic by default: any note the house has
  pinned (long-press a note in House → Notes: Pin / Unpin, anybody in the
  house) is drawn as sticky cards, two at most, with "N more in Notes". It
  reads `notes:pinned`, bounded to a handful of rows on the server, so Today
  never reads the board; `notes.pinned` (optional) is the flag and
  `notes:setPinned` the write. A section a person's stored layout predates is
  inserted where the default puts it, after its predecessor.
- **Nothing is removed to simplify navigation — it is moved or made
  optional.** A section Off on Today is still in its tab (the counters under
  House → At a glance, the movie game at the top of Movies).
- Segments and Today's layout are per-device `@Shared` app storage, not server
  state, so no backend or older app version is involved.

## Nestie (the companion)

A plant or pet the house grows from what it already does, at the top of
Today. The plan,
the decisions and what's next are in `Docs/Companion/HANDOFF.md` — read it
before changing anything here.

- **A window and a room (2.3.0).** Today opens on `NestieStage`, the live
  scene full bleed under the status bar (`NestieSize`: Big, Small or Off per
  phone and house, `appNestieSizes`, set in Customize Today; Big is 55% of the
  screen, Small 34%), with one care button; its height never moves per frame.
  Every touch on the picture is answered (`ScenePlay`), and a sideways rub
  strokes her while the page keeps its own scroll. Her name opens
  `NestieRoom`, a full-screen cover that is one scroll (the picture collapses,
  it never pins a small list under itself), with the hand care, growth, what the house
  did, Decorate, Album, Holidays and the jar. There is exactly one live scene:
  the stage holds still under the room, under covering sheets and off stage
  (`rootOnStage`), and draws nothing then. Everything Nestie presents is in
  `CompanionPresentations`, attached to the tab bar and to the room, and only
  the top one presents. Care has three acts (`CareAct`); one write per act,
  and every hand gesture has a one-tap twin. Housemates' doings become moments
  through `HouseEventLog` (baseline first, others only, under three minutes,
  one line per burst, one per ten seconds); only this person's own completions
  and the log move the drop, so nothing plays twice.
- **Ships from 1.12.0, free** (`CompanionFlag` is on in every build). The Lab,
  the bench and every launch-argument hook stay Debug-only, reached from
  Settings → Developer. A release build offers only what is drawn
  (`Species.onShelf`, `DecorItem.onShelf`), never the emoji stand-ins. At the
  release set the backend env: `APPLE_APP_ID=6749852085`,
  `JAR_ENVIRONMENTS=Production,Sandbox` (Sandbox stays on: the owner tests from
  TestFlight, 2026-12-25), and `COMPANION_NOTIFY=on`.
- **The Lab (Debug only, `Features/Companion/Lab/`) has a master switch,
  "Pretend house", off by default.** Off, the card is the real house and the
  Lab only changes how it looks (`LabLook`: mood, hour and day, birthday,
  hemisphere, colourway), never written; while a pretend day or hemisphere is
  on, the writes drawn from the scene (decorate, holidays) are refused. On,
  `CompanionHost` reduces the feature inside a dependency scope whose
  `CompanionClient` and `SparkleStoreClient` are the stand-in server's
  (`FakeNestieServer`, the same one `NestieBench` runs, kept in
  `pretendHouse.json`), so every flow, ceremony and purchase card is the real
  one and no code path reaches `ConvexConnection`; the live client also
  refuses and logs any call made while the switch is on (`PretendRoute`), and
  turning the switch resets the card. The Lab's labels are plain English
  (`Text(verbatim:)`) on purpose, so a hundred developer strings stay out of
  the shipped catalog; what it shows of the app (card, ceremonies) stays
  localized. Release builds carry none of it (`LabSlot` is an empty stand-in).
- **The companion is the house's, on the server** (`CompanionClient`: live
  `companion:forHome`, `companion:album` while its sheet is open, writes and
  `shop:buy`; all through `ConvexConnection`). Growth and "ready" are the
  server's; the client counts nothing. `State.house` is computed: `served` plus
  the writes in flight (`writes`). **An entry shows only while
  `served` does not already show it**, and on the answer its result is folded
  into `served` before it goes (a start's and a graduation's wait for the
  push), so the answer and the push can come in either order; a write is
  raced against 15 s and a timeout is a failure. A buy debits locally, sends a
  request id per tap and the card's price, and handles `bought`, `owned`,
  `short`, `unavailable` and `priceChanged`; the server's prices win. The Lab
  never writes the real house (`serverShop` is built from `served` and `now`
  only, and a pretend day blocks the writes drawn from the scene). What the card draws is stored and assigned
  only on change (`refresh`), and the card is small views that read their own
  part. The MVP's one-phone file is offered once per person and home to
  `importLocal` and kept. `-nestieBench 1` runs it signed out against a
  stand-in server (`-nestieOrder pushFirst|answerFirst`).
- **Three acts, one care.** `companion:care` takes an optional `act`
  (`nourish`, `delight`, `cuddle`; absent is what the old button drew,
  `defaultAct`). An act is only a record (`acts` on the day's care row,
  `care_acts` on the companion, ten minutes apart): growth, `counted` and the
  ledger keys never read it. A companion's `name` (`companion:rename`, 24
  characters as a person counts them) goes with it to the album and never into
  a push.
- **Visitors are computed, never stored** (`visitsFor`, lib/visitors.ts): the
  house's id and day alone, six a fortnight, no reward. Its table is in dated
  editions: add one, never edit one.
- **Nestie's ordinary pushes are capped** (`mayNudge`, `notes_sent`): one a
  house day, two in seven days, giving way to ready, vote and arrived. A care
  is pushed only when it woke Nestie up. `node backend/scripts/test-companion.mjs`
  runs the real handlers in memory, without the deployment.
- **A graduation is never lost.** When `start` graduates a ready companion in
  the same write (`graduated`), the moment is held in `State.moment` (memory
  only: after a relaunch the album card is the record) and plays once, 450 ms
  after no sheet is open and none is about to open (`momentReady`, a delayed
  action: a sheet presented in the action that dismisses another is dropped;
  `pendingSheet` and `placeOnOpen` say what is about to open). Closing the
  ceremony ends the moment; closing anything else lets it play.
- All art and motion are code (SwiftUI `Canvas`), by decision: no paid tools. `CompanionScene` draws from a `Snapshot` read in
  `body` — state read only inside the canvas closure is not tracked, and the
  scene drew without its tree.
- **The tree is drawn only when what it shows changes; the wind is a
  transform.** `TreeLayer` is its own `Equatable` view, redrawn when the mood or
  growth eases or the light moves, and the wind shears that picture about the
  root (`SceneSnapshot.Wind.bend`). Do not put the tree back into the per-frame
  canvas: at 30 fps its shapes took the main thread's whole budget and Today
  stuttered while it scrolled. Do not put SwiftUI shader effects
  (`layerEffect`, `distortionEffect`) over the scene either: two of them held
  Today to ~25 fps on the simulator, the main thread waiting on the GPU every
  frame — a wait no CPU profile shows. The two per-frame canvases (`back`,
  `front`) render asynchronously (`Canvas(rendersAsynchronously: true)`): drawn
  into the parent layer, every scene frame re-encoded the whole screen on the
  main thread, and a full set of decorations dropped a frame every few seconds
  (RULES.md §16). While Today scrolls the scene keeps moving at half its
  frame rate, never below 15 fps (`isScrolling` feeds `frameInterval`; every
  frame is drawn from the clock, so it is fewer frames, not slower motion). In
  Low Power Mode or on a hot phone it runs at 20 (`EffectsBudget.saver`), and
  every rate divides 60 with the interval a touch under the beat
  (`EffectsBudget.interval`), so frames never slip to the next vsync; it
  holds still when it is scrolled offscreen (`isVisible`) and when a sheet covers it (`paused`; not at half height), and a grid of portraits uses
  `ScenePortrait` — one still canvas each, never a live `CompanionScene`. The
  tree is keyed on seed *and* species: a new companion keeps the old seed until
  something graduates. Measure before and after any change to the scene:
  `-frameMeter 1` logs late frames (what a person sees as stutter), and
  `-todayScroll 1` / `-companionScroll 1` scroll Today or Choose by themselves.
- **The finale opens colourways.** Once a house has grown every free species
  (`finaleAt`, or `grownSpecies` covering `freeToHave` for a house that
  finished before it existed) it may grow one again in colour 1–3
  (`companion:start`'s `colour`, refused by message, never by status). Every
  painter, layer key and still-cache key carries the `colourway` (0 is the
  original and must stay pixel-identical); a palette is a table, never built
  per frame, and a pattern is polygons cut from the leaf's own edge points:
  a boolean `Path.intersection` cost up to ten times the leaf. The names and
  palettes are RULES.md §17.
- Holiday dates are computed or come from verified tables, never guessed; the
  sources and disagreements are in `Docs/Companion/HOLIDAYS.md`.
- **Two currencies, one price per item.** Leaves are progress — earned, never
  sold. Sparkles are what people buy, plus a few earned at stages and
  graduations. A thing is priced in exactly one of them (its `Access` holds a
  `Price`, not two numbers): "100 Leaves or 5 Sparkles" for the same item is
  paying to skip progress. A house short of Leaves can make up the rest with
  its own Sparkles, one for one (`Exchange`) — the same price, paid partly in
  the other coin, never a cheaper one — and Sparkles are never made up with
  Leaves. Both live in the house's jar.
- **Nothing is bought without asking, and never with a system alert.** Every
  purchase opens the purchase card (`State.card`, `PurchaseCardLayer`): the
  thing, what it costs, the jar before and after; the Leaves made up with
  Sparkles; or "not enough" with the sum done and a way to the Sparkles store,
  a full-screen cover that returns to the card once there is enough. The card
  is glass snapped to the bottom edge, running on past the home indicator —
  not a native half-sheet, whose float leaves a strip of screen under it,
  which the owner rejected. Real money goes through the store's own sheet with
  nothing of ours in front of it. The store is StoreKit 2
  (`SparkleStoreKit`, behind `SparkleStoreClient`): a purchase is sent to
  `jar:topUp` as its signed transaction and **finished only after the server
  answers** `credited`, `already` or `revoked` (`SparkleSettlement`), so a
  crash or a dead network costs a delay, never the Sparkles. A listener over
  `Transaction.unfinished` and `.updates` (`watchPurchases`, started by the
  screen's task, ended with it) lands Ask to Buy approvals and interrupted
  purchases. Debug builds can still use the old test store with
  `-sparkleStore test`; `NestZone.storekit` is the Debug run scheme's
  StoreKit configuration and is not in the app target.
  A pack the store gave no price is never shelved, and never reads as free or
  test: only the explicit `-sparkleStore test` argument (read from the launch
  arguments, not the defaults) shows test wording.
- **Screenshot launch arguments (`StoreDemo`, Debug and MEASURE only).**
  `-storeDemo 1` draws the Plus paywall with two demo packages (yearly $19.99
  with a 1-week trial, monthly $2.99, formatted for the phone's locale) and the
  Sparkles store with the catalog's shelf prices as ordinary buy buttons; buying
  does nothing. `-openPaywall <feature>` (`calendar`, `finance`, `issues`, ...)
  opens the paywall 3 s after launch. `-openSparkleStore 1` opens the shop and
  then the Sparkles store. `-forceFreeHouse 1` treats the house as without Plus
  (locks drawn, paywall reachable) whatever the server says.
  `-screenshotPersona <Name>` shows the signed-in account as that name with
  the initials avatar (no photo), so a real name and face stay out of store
  screenshots: it rewrites the `User` where `users:me`, `homes:members` and
  `users:byIds` are decoded, so every screen and `AvatarDirectory` follow, and
  it holds back the notifications pre-prompt (the only prompt that opens by
  itself on a first launch). Nothing is written to the server. The persona
  also covers the rows that carry a server-side name and email and never pass
  through a `User` (contributions, the ledger, the archive, the bell's actor),
  by id; the signed-in id is kept in the defaults, so the very first launch can
  show the real handle in the household list until `users:me` has answered:
  launch once, then shoot.
  `-shoppingGroupedDemo 1` draws the shopping list in aisles (Plus house;
  `-appShoppingGrouped 1` does not work, launch arguments reach a Bool
  `@AppStorage` as a string). `StoreDemoLaunch` opens screens ~3 s after
  launch, waiting for their data: `-openConversation first` (first group chat,
  else first chat), `-openMovieNight 1`, `-openRecipe first`, `-openIssue first`
  (first open problem), `-calendarMode agenda|week|month`. `-switchHome "Our Place"` opens a house by name (remembered on the device; it is how a recording gets into a screenshot house), and `-todayGlide 1` drifts Today to its foot once over five seconds, for App Store preview video (`Docs/Launch/marketing.html`). `-nestieLookGrowth 0.86` and `-nestieLookDate 2026-12-16T10:30` (Debug) draw Nestie more grown, or on another day, and write nothing. The 2.3 store pictures are `Docs/Launch/screenshots/places/` (`capture.sh`, then `compose3.py`).
- **The shop is an ordinary NestZone screen that happens to sell things.**
  Glass cards on the Backdrop, the theme's accent, the app's type, SF Symbols.
  Money is `Amount` (`leaf.fill` and `sparkle`, colour on the glyph only via
  `Palette.leaf` / `.sparkle`, the number in the text's colour); the one button
  that spends Leaves, Sparkles or real money is `.depth` (pressed in, not
  lifted), everything else `PrimaryButton` / `SecondaryButton`. The only colour
  of its own is the window each thing stands in, which is the companion's sky
  at the hour (`ShopStage`, `StageWell`). No shop palette, no drawn coins, no
  heavy weights, no glass control inside a toolbar item (iOS already wraps it),
  no countdowns, exactly one computed "Best value". The first redesign — a
  solid plum room with a gold-and-violet game-shop look — was rejected as not
  this app.
- **Shelves are pages.** Decor, Plants and Pets are a paging `TabView`, each
  with its own scroll, under a switch in a `safeAreaBar`. One list with its
  content swapped flashed empty and opened short shelves past their end.
- **The catalog is one list** (`CompanionCatalog.swift`): every species and
  decoration, each had exactly one way (`Access`: free, bought, a pack, in
  season, with a holiday, or earned). A holiday of a faith brings free things
  only and never sells. What isn't drawn yet is sketched as its emoji
  (`Species.art`, `DecorItem.isDrawn`) until the art pass.

## Widgets and Live Activities

`NestZoneWidgets/` is the widget extension (`com.walhallaa.NestZone.Widgets`,
embedded in the app, same team and automatic signing). `NestZoneShared/` is
compiled into **both** targets and must stay free of TCA and of anything from
the app's design system: the activity's attributes, its intents, the channel
the buttons use, `CookingAccent` (the six themes' accent by value, copied from
`Palette`; change both together) and `CookingActivity.xcstrings`. The extension
cannot see `L10n`, so its words are `CookingActivityText` over that catalog
(same rules: no literals, Turkish written as Turkish), each built for the
locale the activity carries (`CookingActivityAttributes.localeID`), because
the in-app language picker is invisible to it. No App Group yet: the
home-screen widgets will need `group.com.walhallaa.NestZone`, registered in
the Developer portal and enabled on both App IDs *before* the entitlement is
added back (a profile without it fails the build, locally and on Xcode Cloud).

- **The cooking Live Activity** (free) mirrors cooking mode
  (`CookingActivityClient`, `RecipeDetailFeature`): it starts when cooking
  opens, updates when a step or timer changes (never per tick: clocks are
  `Text(timerInterval:)` and `ProgressView(timerInterval:)`, drawn by the
  system), finishes with "Enjoy your meal!" and goes after five minutes, and
  ends at once when the cook leaves unfinished. One at a time; any left by a
  killed run end at launch. The nearest timer's `endsAt` is the `staleDate`,
  so it redraws as "Time's up" while the app sleeps.
- **Its buttons** (`LiveActivityIntent`: next step, +1 min, stop) run in the
  app process and only post a `CookingCommand` to `CookingActivityChannel`;
  the feature turns it into the action the screen already has, so the screen
  and the activity cannot disagree. With nobody listening (the app was killed)
  the intent ends the activity instead.
- Never add a new target's membership by hand-editing the group lists: both
  folders are file-system synchronized, so a new file in them is in the build.

## Shipping a change

```bash
./deploy.sh              # backend, changelog, version, merge dev -> stage, push
./deploy.sh --backend    # backend + changelog only, no release
./deploy.sh --bump patch # 1.9.0 -> 1.9.1 first
./deploy.sh --stack      # another TestFlight build of the version being built up
./deploy.sh --dry-run    # say what would happen, touch nothing
./deploy.sh --local      # archive and upload from this Mac instead
```

**Versions stack until there is something to send to Apple (owner's decision,
2026-12-01, replacing "every build is its own version").** Eight tiny
versions in a fortnight filled the update sheet, and the App Store takes
a release every week at best. So work collects under the next minor (2.1.0,
`MARKETING_VERSION` on `dev`), with one changelog entry for it that stays
`draft: true` until it ships. Another TestFlight build of the same version is
`./deploy.sh --stack` (same version, next build number, a draft entry is
enough, never submitted for review as it is). When the owner says GO, the
release is the plain `./deploy.sh`, with the draft turned on in the same
commit. A fix that cannot wait (a crash, as 2.0.6) is still its own patch
version, and its notes fold into the version that follows it. The script still
refuses to release a version `stage` already carries unless `--stack` is used.
Keep what App Store people will see in one group: an update sheet group is a
version, so fold the notes of every version they skipped into the one they
install.

**What each part means (from 2.0.0, owner's decision 2026-11-28).** Major
(`--bump major`) only when the app changes what it is or how people start
with it, about once a year (2.0: the first-run tour, invites by link and QR,
the new paywall). Minor for a release people would notice, a feature or a
screen. Patch for fixes, including every extra TestFlight build of the same
work. Versions compare part by part as numbers: 1.5 is *below* 1.14, and the
App Store refuses a lower one.

**Two branches, and `stage` is not a copy of the code.** `dev` is where work
happens; `stage` is a pointer at the commit being released, moved only by this
script, one push per release. **Xcode Cloud watches `stage`** and does the
build, the signing and the TestFlight upload — see `XCODE_CLOUD.md` for the
workflow setup and how to tell whether it fired.

**Backend first, then the app.** A new app build needs backend functions that
only a new backend has; an old app build must keep working against that same
backend. Deploy the backend first and both hold at every moment in between.
Ship the app first and there is a window — minutes if it goes well, a week if
review is slow — where the newest build calls functions that do not exist.

The script refuses to release a version with no changelog entry, refuses to
release with a dirty tree (the cloud builds what was *pushed*, so uncommitted
work is simply not in the binary), bumps and commits the build number before
pushing (Apple rejects a repeat, and tells you *after* the upload), and prints
the version census afterwards so the question "can I remove this yet" is in
front of you at the moment it matters.

## One deployment, every app version

**A backend change must not break any app version still in use.** Add, never
remove. Widen, never narrow. Default, never require.

There is one deployment and it serves every build that exists — including the
one from March on the phone of somebody with automatic updates off, and the one
still in review. None of them can be asked to update first. Convex makes the
failure mode sharp: argument validation is **strict**, so an unexpected or
missing argument rejects the whole request, and the screen that called it stops
working on a build you cannot patch.

A rename or a signature change therefore takes three deploys, never one: add
the new thing beside the old, ship an app build that uses it, wait until nobody
needs the old one, then remove it.

**`backend/DEPRECATIONS.md` is where that waiting is recorded** — what is
deprecated, what replaced it, the condition for removing it, and the steps. A
row without a removal condition is a wish, not a deprecation. Write the row in
the same commit that deprecates the thing.

Whether it is safe yet is a question with an answer:

```bash
cd backend && npx convex run inbox:versionCensus '{}'
```

Every device reports its version when it registers for notifications — which
already happens once per launch, so it costs nothing extra. Two things to hold
in mind: **`unknown` is the important row** (a build too old to report at all),
and every number is a **floor**, because a device that declined notifications
never registers.


**A change a household would actually notice gets a changelog entry, in the
same commit as the change.** The entry goes at the top of
`backend/changelog.json`, and it reaches people through the bell on every
tab — the Updates half of it. A feature nobody is told about is a feature
nobody finds.

**Most commits do not earn one.** This is a changelog, not a commit log: it is
read by the people living in the house, and its only job is to tell them
something they can act on. The bar is *would somebody notice this without being
told, and be glad they were?*

- **Worth an entry:** a new screen or capability; a change to how something
  already works that people have to relearn; something that was broken and is
  now fixed, where people knew it was broken; anything that changes what the
  app costs, asks for or keeps.
- **Not worth an entry:** refactors, renames, comments, tests, dependency
  bumps, schema or index work, a padding tweak, a colour, a log line, a
  performance win nobody could feel, a bug fixed before anybody hit it. None of
  these are secrets — they are simply not news, and a changelog padded with
  them is one people stop opening, which costs the entries that mattered.
- **Writing it is part of the change, not a step somebody asks for.** When a
  commit clears the bar above, it adds to the notes for the next version in
  the same commit, unprompted. When it does not, it adds nothing. Nobody
  should have to remember to ask "and the changelog?".
- **Two tiers, and a version has at most one of the second.**
  - *A feature* gets its own entry: a headline, a short paragraph, a few
    highlights. Only for something people would open the app to try.
  - *Everything smaller* goes in one running entry per version, slug
    `<version>-fixes`, kind `fix` (or `improvement` if nothing in it was
    broken), titled "Fixes and improvements" / "Düzeltmeler ve iyileştirmeler".
    The body is one sentence; each highlight is one short line that starts
    with what happened: "Fixed …", "Improved …", "Added …" / "… düzeldi",
    "… artık daha hızlı", "… eklendi". The next small fix in that version is a
    new highlight on that entry, never a new entry.
  - A fix gets promoted to its own entry only when people were actually
    bitten by it and need to hear it is over: a crash, lost data, a screen
    that would not open.
- **Six bullet points under one headline beat six headlines.** That is what
  `highlights` is for.
- Write it for the household, not for the repository: "Notifications and
  updates, in one place", never "Add inbox module". If the entry cannot be
  written without naming a file, it probably should not exist.
- **Write it the way people talk, in both languages.** Everyday, casual
  voice: "No more crash when you close a note", "Hallettik", "sağ ol" — not
  a translated press release. Correct grammar is the floor, not the goal; a
  sentence can be grammatical and still read like nobody would say it. Say
  the thing plainly: "çöküyordu", not "uygulama komple kapanıyordu"; "could
  crash the app", not "take the whole app down with it". The
  Turkish is written as Turkish, not translated off the English. A suffix on
  a handle or name goes the way the person says it out loud, which is not
  always what vowel harmony on the spelling gives:
  `Mike'a`, not `Mike'ye`. When a tester reports what got fixed,
  thank them by handle in the entry.

```bash
cd backend && npx convex run inbox:syncChangelog "$(cat changelog.json)"
```

Idempotent by `slug`, so this runs on every deploy. Re-syncing does not
re-announce: an entry that already has a `published_at` keeps it, which is what
makes fixing a typo in an old note free.

- **`version` is a gate, not a label.** Put the app version the change ships
  in. Deploying the backend is not the same event as a build reaching a phone
  and never will be — the notes go live the moment the work lands, while the
  households reading them are on the last version, or two back, or waiting on
  review. A client compares its own `CFBundleShortVersionString` against the
  entry (`AppVersion` in `Core/Models/AppVersion.swift`, compared numerically —
  "1.10.0" is above "1.9.0" and a string comparison says the opposite) and
  draws anything above its own as **Coming soon** rather than promising a
  button that is not in this build. Omit it only for an announcement that is
  true on every version.
- **Bump `MARKETING_VERSION` when you write an entry for a new version.** The
  entry and the build have to agree or your own device shows your own work as
  "coming soon".
- **Never change a `slug` after it has shipped.** The slug is the upsert key;
  changing one files a second copy of the same note.
- `draft: true` keeps an entry out of the feed entirely — for a note written
  ahead of the release it describes.
- The in-app admin panel (the bell → ⋯ → Manage updates, for the accounts in
  `backend/convex/lib/admin.ts`) writes the same table and is for one-offs and
  emergencies. The file is what the repository can be read back from, so
  anything meant to last belongs in it.

## Conventions

- **Every read is a live subscription.** `ConvexConnection.subscribe` returns an
  `AsyncThrowingStream` that yields on every server-side change. Do not add a
  fetch-once-and-refresh path; Convex pushes. `ConvexConnection.first` exists for
  genuinely one-shot reads only.
- **Mutations go through `ConvexConnection.mutate`**, never
  `client.mutation(_:with:)` — the SDK's no-result overload decodes the response
  as a `String` and fails on anything that returns a document.
- **Writes are optimistic, and every one of them owns its rollback.** Mutate
  state, fire the effect, and let the live subscription confirm it. It cannot
  *correct* it: a write that failed changed nothing on the server, so there is
  no push coming. The failure handler has to put the old value back itself,
  which means the failure action carries whatever it needs to do that — the
  previous value, the removed element and its index, the text that was cleared.
  This rule used to read "no manual rollback", which held only by accident:
  Convex re-publishes every query in its set on every query-set change, so an
  unrelated screen swapping a subscription would eventually re-deliver the true
  value and quietly undo the wrong one. `ConvexConnection.subscribe` now drops
  duplicate payloads, so that accident is gone and the rollback has to be real.
- **Strings** live in `Resources/Localizable.xcstrings`, reached through `L10n`.
  Nothing user-visible is a literal. **Turkish is written in Turkish**, not
  translated off the English: friendly, casual, everyday street language, the
  `sen` form ("Eve hediye geldi!", "Bugün bedava", "Seç bakalım"). A literal
  rendering that is grammatical but nobody would say ("Güzel bir şeye yeter,
  biraz da artar") is wrong. Labels fit on one line in both languages. The catalog is **hand-maintained**: add a
  case to `L10n.swift` and the matching entry in Xcode's String Catalog editor.
  Automatic extraction is off (`SWIFT_EMIT_LOC_STRINGS = NO`) on purpose —
  `L10n.r(_:_:)` hides the key behind a parameter, so the extractor cannot see it
  and re-adds every English default as its own key on each build. Turning it back
  on re-pollutes the catalog with hundreds of duplicates.
- **Avatars are looked up, not passed.** `Avatar(initials:seed:size:)` resolves
  the photo itself from `AvatarDirectory`, keyed on the `seed` — which is
  already the user's id at every call site, because the tint has to match their
  slice of the contributions ring. So a screen holding a member *row* rather
  than a `User` draws photographs without being edited. The directory is a
  mirror of the server, filled inside the clients for the three reads a `User`
  arrives through (`users:me`, `homes:members`, `users:byIds`), so there is no
  path by which one arrives and the directory misses it. It holds no optimistic
  state and is cleared on sign-out.
  Anybody else's user reaches a phone as `publicUser` (lib/users.ts), an
  allow-list of `_id`, `_creationTime`, `name`, `avatar` and `avatar_url`; only
  `users:me` (`ownUser`) carries the person's own email and phone, and a row that
  names somebody (contributions, the ledger, the archive) sends `email` only on
  the caller's own row (`emailFor`), so a housemate with no name reads "Someone". Faces load through `RemoteImage` with
  `persistence: .disk`, and `AvatarPhoto.renderSize` rounds the app's eight
  drawn sizes onto two so a member is one decoded bitmap, not eight.
  Tapping one opens it full screen, everywhere, off the same lookup — the
  directory carries the name so the photo has a title. That is `viewable`, and
  it defaults **on**: turn it off (and only off) where the avatar sits inside a
  control whose tap means something else — a member-selection row, a settle-up
  suggestion, a `Menu` label, `AvatarStack`. It works by `allowsHitTesting`, so
  a non-viewable avatar is transparent to touches rather than merely inert; an
  inert tap gesture would still swallow the row's tap.
  Uploads are capped by a **byte budget**, not a quality setting — quality is a
  knob on an encoder, not a size, and the same 0.85 that gives 90 KB for a plain
  background gives half a megabyte for a face in front of foliage. `compress`
  walks quality down and then resolution down until it fits `byteBudget`, trying
  HEIC *and* JPEG at each step and keeping the smaller: HEIC is about half the
  bytes on a photograph but hits a floor on detail it cannot model, where JPEG
  walks past it. The content type travels with the bytes (`PhotoUpload`) because
  Convex serves back whatever it was told. Real numbers: 137–212 KB before,
  23–73 KB after, at the same 1024px.
- **Every upload goes through `PhotoCompressor` and a `PhotoCompressionPlan`.**
  One ladder, two plans. `AvatarPhoto.plan` allows HEIC because a face is drawn
  by this app and nothing else ever sees it; `IssuePhoto.plan` does not, because
  a picture of a leak is the kind of thing somebody forwards to a plumber, and a
  storage URL opened in a browser that cannot decode HEIC is a broken image at
  the worst moment. Adding a third upload means adding a plan, not a ladder.
- **A house-problem photo is stored twice, and the pair is the point.**
  `issues.photos` holds the full picture and `issues.photo_thumbs` a 320-pixel
  copy — parallel arrays, written only by `attachPhotos` and `removePhoto` so
  they cannot drift, and `byHome` serves `photo_thumbs[0] ?? photos[0]`. The
  board used to draw its 44-point square by downloading the 2000-pixel original,
  once per device per problem: three photographed problems cost 532 KB to fill
  three postage stamps, and now cost 51 KB. `photo_thumbs` is optional and falls
  back, so problems photographed before it existed still draw.
- **`NSCameraUsageDescription` is required and localized; the photo-library one
  is deliberately absent.** Presenting a camera without the key is an instant
  crash, not a denial. The copy lives in `Resources/InfoPlist.xcstrings` (a
  second catalog — the Swift one cannot reach Info.plist), with the value in
  `Info.plist` as the base for an unlisted language. A system permission prompt
  follows the *device* language, not the in-app picker, so it has to be
  localized there or a Turkish phone gets English. No
  `NSPhotoLibraryUsageDescription`: every library read goes through
  `PhotosPicker`, which runs out of process, asks for nothing, and hands back
  only what was picked — declaring the key would claim access never requested.
- **Faces and problem photos load with `persistence: .disk`.** `.session` leaves
  survival across a relaunch to the `Cache-Control` header on a signed storage
  URL. Anything drawn on every screen, or on every row of one, gets `.disk`; a
  browsing surface with thousands of images (posters) stays on `.session`, which
  is what `URLCache` and its byte budget are for.
- **Motion: playful everywhere, like Telegram and Duolingo, and never
  removed.** The owner's rules, decided on the shop's redesign:
  - One tap, one reaction — reactions stack, they never restart (key each to
    its own id, not a shared timestamp; the Water button's drops once
    restarted on every tap while every tap queued its own sparkle).
  - Haptics only for the person's own action: key them on a local tap
    counter, never on a model value a live subscription can also change.
  - No bounce on money or data (`Motion.dataDraw`); bounce is for
    characters, badges and presses (`Motion.pop`, `.release`). Confetti is for
    what a house achieves, never for money moving (settling up gets a stamp).
  - Segment switches replay their entrances — the owner likes it; "don't
    animate what's repeated" is for desktop-style tools, not this app.
  - Every motion has a Reduce Motion fallback (no travel, scale or spin; the
    glyph change and the haptic stay). Nothing new runs continuously on a
    screen at rest — a loading shimmer runs only while it is loading, and
    `pulse` stays at one per screen.
  - A tap is felt once. A control that gives its own haptic when the tap
    lands uses `.pressableQuiet`, not `.pressable`, and `Chip` already ticks
    on its own taps, so a screen never adds a tick around one.
- **No `try!`, no `as!`, and no `!` on anything that comes from data.** A
  crash is the worst answer to a surprise. Only a literal that cannot be wrong
  (`URL(string: "https://…")!`) may be forced, and a dictionary lookup, an
  `index(of:)` or an optional field never. The crash in 2.0.4 and 2.0.5 was a
  `try!` in the Convex SDK's generated code, which is why
  `ConvexClientKeeper` exists: for code we cannot edit, keep it from running in
  the one place it fails. (The Nestie art code still force-unwraps pose
  lookups; those are listed in Up next.)
- **Colours** are `static let` constants in `Palette`. Never build a `Color` or
  gradient inside a `body`.
- **The theme colours what you touch; the place colours where you are**
  (2.3.0, `Design/Place/`). Each module is a `HousePlace` with a field (behind
  the bar and the segment names) and a flat ground; `\.place` is set by
  `SegmentedRoot`, `PlaceField` and Today, and is `nil` when "Places in colour"
  (`appPlacesInColour`) is off, which is the plain look: wash and glass cards.
  Read it through `@LivePlace`, which is also `nil` in anything presented. In a
  place, cards are paper (`GlassCardSurface` switches by itself), headings are
  Young Serif (`displayFont`, headings only, never body text or numbers), the
  bar's add uses `barAddInk()` and loading blocks are `SkeletonBlock`. Groups are
  coloured sheets, not white pills: `PaperTone.turn(index)` with `.paperTone`
  outside a card, or `.paperRow` for `List` rows that share one sheet.
- **Scenery is a pure painter** (`SceneryPainter`, `Design/Place/Scenery/`):
  model, previous model and time in, shapes out, no state and no store. It is
  the exception to "nothing runs continuously at rest", because
  `PlaceScenery` stops it when the segment, tab, a sheet, scrolling, the
  background or Reduce Motion hides it, and runs at 15 fps on a phone saving
  power. What changes while unseen plays when it is seen.
  A painter names its `spots`, so every object answers a finger (`wobble`,
  `played`, `isOn`, `finger`); the host owns the haptic, the hit sizes and the
  horizontal sweep. Anything new that
  covers the tab bar goes into `MainFeature.State.isInFront`, or the scenery
  and Nestie keep moving under it. The scenery says nothing the list does not,
  so it is hidden from VoiceOver.
- **No `DragGesture` on anything that lives in a scrolling page.** Even as a
  `simultaneousGesture` it takes the finger whichever way it goes, and the page
  under it does not scroll (recipe cards and the scenes moved the page by 0 pt).
  A sideways drag is `SidewaysPan`, a press that must start at once is
  `TouchHold` (both `Design/SidewaysPan.swift`, UIKit recognisers): each always
  says when it ended, taken away or not. `SidewaysPan`
  measures from where the finger landed: the pan's own translation is still zero
  when UIKit asks whether it should begin, which once refused every swipe to
  delete and to reply. A moment keyed on a counter remembers
  the last one it played, or it plays again each time the screen returns.
- **Plus marks say how much is Plus.** `PlusTag` full: the whole screen is Plus.
  `PlusExtrasMark` half full: free, with Plus extras. A lock: this house has no
  Plus. On a coloured bar they are solid in `\.fieldInk` with the word cut out
  in `\.fieldTone` (tints there could not be told apart). Tapping the chosen
  name again, or holding any name, opens `PlusExtrasSheet`, which carries the
  key. A new Plus area is a case in `PlusArea`.
- **A dish without a photo is drawn, never an emoji**: `PlateArt(recipe:)`, on a
  cloth where it fills a picture (`RecipeCover`). `recipe.icon` on the server
  stays one emoji, because older builds draw it; `Dish.of(icon:)` maps it to a
  plate and the picker stores `Dish.icon`. `-plainCovers 1` hides every photo.
- **Sticky notes are post-its**: cut square, strong colours, a curled foot, on
  every ground. Not pastel and not rounded (owner, 2026-12-25).
- **Nestie's water comes out of one can**: the one on the sill, picked up
  (`SceneLayout.lifting`, `CareOverlay.can`), never a second can or drops from
  the sky.
- **A scan is read on the phone** (Vision, `ScanParser`, plain rules with tests)
  and nothing is filed or ticked before the person has seen it. Shopping ticks
  need the whole word, and a bare "$" or "kr" is the house's own currency.
- **On an accent fill write `theme.onAccent`, never white.** Paper, the default
  theme, has a cream fill in the dark. A prominent glass button needs both
  `.tint(theme.accentFill)` and `.foregroundStyle(.onAccent)`.
- **Glass goes on things that float** — cards, controls, bars. Never on a
  full-screen background. Sibling glass belongs in a `GlassGroup`.
- **Shared settings** are `@Shared` app-storage keys in `Design/AppSettings.swift`.
  Keys are camelCase with no dots (a `.` defeats key-value observation). Mutate
  through `withLock`.
- Errors surface as `AppError`, which maps to copy a person can act on. Raw
  server strings never reach the UI — but `ConvexConnection.mapped` keeps the
  server's message on the error and logs it, so failures stay diagnosable.
- **Enums decode leniently** (`decodeLenient`). A list is decoded as one array,
  so an unrecognised value must degrade its own field rather than throw and blank
  the screen.
- **Convex Auth rotates the refresh token on every exchange.** A successful
  restore consumes the stored token and returns a replacement, so two concurrent
  restores destroy the session — `ConvexAppleAuthProvider` serialises them behind
  a semaphore. Clear the stored token **only** when the server explicitly rejects
  it; a network failure must leave it in place and retry, or a two-second blip
  signs the user out permanently.
- **A refused refresh token is answered with null tokens, not an error**
  (`@convex-dev/auth` 0.0.87), so `persist` clearing the stored token on
  `noTokens` is right and a rejection cannot cause an endless retry. Known
  risk, and library behaviour: the library accepts a just-used refresh token
  again for only `REFRESH_TOKEN_REUSE_WINDOW_MS` (10 s), so a launch killed
  mid-exchange and reopened more than 10 s later loses the session.
- **Sign-out unregisters the push token first**, while there is still an identity
  to authorise the mutation with.
- **Mutation arguments are camelCase (`homeId`); document fields are snake_case
  (`home_id`).** Check the handler in `backend/convex/` before adding a call —
  Convex validates strictly and rejects the whole request on a name mismatch.

## Commands

```bash
# build + run
xcodebuild -scheme NestZone -destination 'platform=iOS Simulator,name=iPhone 17' build

# measure on a phone: Release optimisation with the launch-argument hooks
# (-frameMeter, -segmentCycle, -openTab, -todayScroll, -companionScroll,
# -companionDemo) and Nestie compiled in. MEASURE is a command-line condition,
# never in the project, so the App Store build cannot carry it. `$(inherited)`
# matters: a bare MEASURE replaces the packages' own conditions and TCA stops
# compiling. Read the frame meter with xctrace, see HANDOFF.md step 1.
xcodebuild -scheme NestZone -configuration Release -destination 'id=<udid>' \
  -allowProvisioningUpdates 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) MEASURE' build

# tests (reducer tests via TestStore, plus a UI walk of every tab)
xcodebuild test -scheme NestZone -destination 'platform=iOS Simulator,name=iPhone 17'

# backend
cd backend && npx tsc --noEmit -p tsconfig.json   # typecheck
cd backend && npx convex deploy                   # deploy
cd backend && npx convex env set TMDB_API_KEY <k> # secrets live here, never in the app

# How long a finished chore stays on the Done list before it falls into the
# Archive. Unset means 30. NOT a way to look at the Archive — there is one
# deployment and it moves the boundary for every real household on it. Archive
# a chore by hand instead; that is what the swipe is for.
cd backend && npx convex env set DONE_WINDOW_DAYS 14

# Release notes. Idempotent by slug — run it on every deploy.
cd backend && npx convex run inbox:syncChangelog "$(cat changelog.json)"

# Who may write the changelog from inside the app. The built-in admin is
# hardcoded in convex/lib/admin.ts; these add to it and never remove it.
#   npx convex env set ADMIN_EMAILS   "someone@example.com"
#   npx convex env set ADMIN_USER_IDS "jh7abc..."
# Prefer the id when Sign in with Apple is involved: Apple sends an email only
# on the FIRST authorization and sends a private-relay alias when "Hide My
# Email" was used, so the address on a users row is not reliably the one its
# owner would tell you. `npx convex run inbox:whoAmI '{}'` prints the id, and
# the Admin panel shows it too.

# APNs. The auth key is team-wide, not per-app: one .p8 signs for every app
# under the same Team ID, and the bundle id travels per-request in `apns-topic`.
#   npx convex env set APNS_KEY_ID    <10-char id, from the .p8 filename>
#   npx convex env set APNS_TEAM_ID   <10-char Apple Developer team id>
#   npx convex env set APNS_BUNDLE_ID com.walhallaa.NestZone
#   npx convex env set -- APNS_KEY_P8 "$(cat AuthKey_XXXXXXXXXX.p8)"
# Push is a quiet no-op until all four are set. To check a key without sending
# a real push, sign a JWT and POST to a fake device: `BadDeviceToken` means the
# credentials are good, `InvalidProviderToken` means they are not.

# Sparkle top-ups (StoreKit 2, `jar:topUp`). Production fails closed until the
# app's numeric Apple ID is set (App Store Connect -> App Information -> Apple
# ID); Apple signs it into every Production transaction.
#   npx convex env set APPLE_APP_ID <digits>
# Which environments may credit a jar. Production is always in. Sandbox is
# free to the buyer, so on this one deployment it mints Sparkles for anyone
# with a sandbox account. **While a
# build is in App Review, JAR_ENVIRONMENTS must include Sandbox, or the
# reviewer's purchase won't deliver.** It stays on after too (owner, 2026-12-25:
# they test from TestFlight). "Xcode" (the
# StoreKit configuration file, signed by your own Mac, unverifiable) is
# accepted only for the admins and JAR_TEST_USER_IDS, and is for development.
#   npx convex env set JAR_ENVIRONMENTS "Production"
#   npx convex env set JAR_ENVIRONMENTS "Production,Sandbox,Xcode"   # dev only
#   npx convex env set JAR_TEST_USER_IDS "jh7abc..."
# Refunds: App Store Connect -> the app -> App Information -> App Store Server
# Notifications, Version 2, Production and Sandbox URL both:
#   https://nestzone-convex-api.walhallaa.com/appstore/notifications
# That hostname is the API origin (:3210); HTTP actions live on the site
# origin (:3211), and the tunnel forwards only /.well-known/* there today, so
# the route answers 404 until a second ingress rule sends /appstore/.* to
# :3211 too (Docs/Convex-Migration/Backend-Deploy-Runbook.md, the tunnel
# section). App Store Connect's "Request a Test Notification" then lands as a
# TEST, which the server answers 200 and ignores (`npx convex logs`).
# What a Sandbox round credited, and to which jars (bounded, newest first):
#   npx convex run jarStore:credited '{"environment":"Sandbox"}'

# Who hears Nestie's three notifications (ready, the vote, the new one).
# Unset or off: nobody, no push and no feed row. sandbox: push only to
# development-signed Xcode installs (the APNs sandbox gateway), no feed row.
# on: everyone, like any notification. Turn it on in the same release as
# CompanionFlag; until then only Debug builds draw Nestie. The "sent" mark is
# written either way, so switching it on never announces anything stale.
#   npx convex env set COMPANION_NOTIFY sandbox

# Household Pro (convex/pro.ts, lib/pro.ts).
#   REVENUECAT_SECRET_KEY  RevenueCat's secret v1 key; pro:refresh and the
#                          sweep ask RevenueCat with it. Unset: refresh throws
#                          a clear error, the sweep does nothing.
#   PRO_ENFORCE=on         the server refuses Pro writes (PRO_REQUIRED) and
#                          drops finance/calendar/issues/messages
#                          notifications for a house without Pro. Unset: every gate is a no-op. Turn it
#                          on only per DEPRECATIONS.md ("Switches that narrow").
#   PRO_SANDBOX=on         sandbox purchases count (TestFlight, App Review);
#                          stays on, like Sandbox in JAR_ENVIRONMENTS, by
#                          the owner's decision (2026-12-25).
#   PRO_COMP_USER_IDS      comma-separated user ids that are always Pro (the
#                          owner's testing; never a sales channel).
#   npx convex env set REVENUECAT_SECRET_KEY sk_...
#   npx convex env set PRO_SANDBOX on

# The update sheet on TestFlight (convex/lib/testflight.ts). The App Store
# lookup knows nothing about TestFlight, so a TestFlight install sends
# `testFlight: true` to inbox:latestRelease and the server asks App Store
# Connect for the newest build internal testers have (there are no external
# testers), capped at any version that is waiting for, in or rejected by Review
# (a reviewer's sandbox receipt looks like TestFlight). Cached 15 minutes.
# The key is a **Developer**-role team key (nothing writes with it); never put
# an Admin or App Manager key on the server. Unset: no TestFlight version is
# reported.
#   npx convex env set ASC_API_KEY_ID    <10-char key id>
#   npx convex env set ASC_API_ISSUER_ID <issuer uuid>
#   npx convex env set -- ASC_API_KEY_P8 "$(cat AuthKey_XXXXXXXXXX.p8)"
#   npx convex env set APPLE_APP_ID 6749852085   # also needed (see Sparkles)

# Sign in with Apple revocation on account deletion (users:deleteAccount).
# A Sign in with Apple key (.p8) from the Developer portal. Unset: accounts
# are still deleted, Apple's token is just not revoked.
#   npx convex env set SIWA_KEY_ID  <10-char key id>
#   npx convex env set SIWA_TEAM_ID <10-char team id>
#   npx convex env set -- SIWA_PRIVATE_KEY "$(cat AuthKey_XXXXXXXXXX.p8)"
```

## Backend notes

- `stats:forHome` computes the Home tab's counters server-side. The client must
  not go back to downloading whole collections to count them.
- **A finished chore is a document, not a flag.** Ticking a box writes a
  `task_completions` row; unticking it is the only thing that deletes one.
  `stats:contributions` and `tasks:archive` read that table and nothing else,
  which is what makes the split unrewritable by accident — it used to be tallied
  by collecting the whole `tasks` table, so deleting a finished chore quietly
  took somebody's credit with it, and the read grew with the household's age.
- **Erasing a completion is a different function from deleting a task.**
  `tasks:remove` takes open chores only and needs no confirming — nothing was
  ever done. `tasks:removeFinished` takes the completion with the task, and the
  client never calls it except behind a dialog that names the chore, names whose
  credit goes, and says the split will change. The point was never to make the
  record unreachable; it was to stop reaching it being silent. The gentler route
  is still there — reopen the chore, which retracts the credit visibly, then
  delete it as an open task.
- **Done and Archive are two halves of one boundary, not two lists.**
  `doneWindowDays()` splits `completed_at`: above it is `tasks:listByHome`'s
  finished half, below it is `tasks:archive`. Disjoint by construction — no
  flag to sweep, and no way for a chore to show up in both. A chore reaches the
  Archive by falling below the window or by being put there (`archived_at`, set
  by `tasks:setArchived`) — one shelf, two routes, and Done excludes both. The
  version to *not* go back to is the one where a History screen returned every
  completion ever, so a chore finished yesterday sat in Done and in History at
  once: that is not an archive, it is a second copy of the same list.
- **"Old or put away" is two index ranges, not a filter.** `tasks:archive`
  reads both off `by_home_completed` and merges them in JS, exactly as
  `openTasks` has always answered "false or absent" (lib/pending.ts). Reach for
  that pattern before concluding an index cannot express something — a filter
  over every chore the household ever finished is the scan this module exists
  to avoid.
  Both queries send the window back with the rows so each screen can state the
  rule it obeyed rather than hardcoding a number that can drift from it.
  `completed_at` is denormalised onto the task because it is the last field of
  `by_home_completed`; reopening clears it with `completed_by`.
- New deployments must run `npx convex run tasks:backfillCompletions '{}'` once.
  It is idempotent and self-scheduling, and until it has run, chores finished
  before the ledger shipped are missing from both the contribution tally and the
  Done list's date range.
- **A finished event is a record, not a plan.** `requireNotOver` in
  `events.ts` refuses `update`, `rsvp`, `stockUp` and `addItems` once the
  thing written to has ended — the whole series (`series_end`), or one
  occurrence's own end for an occurrence-scope edit. A series with dates still
  to come stays editable from a past date, as the series. Two writes still
  belong after the fact: logging an expense (`finance`, not here — receipts
  arrive late) and deleting ("that never happened" is a correction). The client
  hides the same controls (`EventOccurrence.isEditable`), and the detail sheet
  becomes a recap. `events:history` is the look back: one row per series with
  its latest finished occurrence, money per currency, a year by default.
- **A series edit never sends the occurrence's date as the series start.**
  `EventComposerFeature.times` sends no times when the time was not touched and
  shifts the series by the same amount when it was. Sending the date the sheet
  was opened from moved the series there, which dropped every earlier date and
  cleared `exdates`.
- `catalog:discover` / `catalog:details` proxy TMDb so the API key stays on the
  server. Nothing in the app may call api.themoviedb.org directly.
- `finance:summary` computes the whole Finance screen server-side — balances,
  the settle-up plan, the category split, six months of history, budget
  progress. Balances are all-time and the spend figures are month-scoped; that
  asymmetry is deliberate. Money is stored in **minor units** as integers and
  the *server* owns every split (`resolveSplits`), so no client version can
  write a ledger whose shares do not add up to its total. `SplitMath` on the
  client is the same arithmetic, for the composer's preview only.
- **Money is per-document, not per-home.** Every expense, bill and budget
  carries its own `currency`, and `finance:summary` is scoped to one of them —
  adding 500 lira to 20 dollars is not a number, and no rate is ever invented on
  a household's behalf. The client filters the ledger to match. Sums are scoped;
  counts (overdue bills, say) are not, and are derived client-side so a badge
  can never contradict the list under it.
- **House problems are not a second task list.** A chore is finished when
  somebody does it; a problem is a thing that is *wrong*, it outlives attempts
  to fix it, it costs money, it needs parts, and the same one comes back. So
  `issues` keeps its own state machine and links *out* rather than copying:
  `tasks.issue_id`, `issues.event_id`, `shopping_items.issue_id`,
  `expenses.issue_id`. Deleting a problem detaches all of them and deletes only
  its own timeline — the washer is still needed and the plumber's invoice is
  still money that moved.
- `issues:byHome` returns the rows **and** the aggregates in one payload, so a
  badge reading "2 urgent" can never sit over three urgent rows. It is bounded
  by `is_open` — a denormalised boolean, because an index cannot range over
  "any of five statuses" and fixed problems only accumulate. `issues:setStatus`
  is the only thing that writes `status`, so the two cannot drift.
- Photos go up through `issues:uploadUrl`: the phone POSTs the bytes straight to
  a signed URL and only the storage id reaches a mutation. `issues:detail`
  returns `photo_refs` — ids *and* URLs — because the screen has to draw a photo
  and delete it, and a signed URL is not an identity.
- **A row that owns a file frees it when it goes, through `discardFile`**
  (a file a report holds is deferred, not deleted): `issues:remove` and the
  house purge free a problem's photos and thumbnails, the purge and
  `messages:remove` a message's attachment, account deletion the face.
  **A file belongs to the house (or, for a face, the person) that first
  attached it** (`file_claims`, lib/files.ts): every writer that takes a
  storage id calls `claimFile` and a foreign or unknown id is `NOT_FOUND`, so
  an id read off a signed URL cannot be attached and then deleted elsewhere.
  `tasks`/`notes`/`recipes.image` are freed only when their claim is the
  house's (`discardHomeFile`). `storage:reapReport` (weekly, Sun 04:30
  UTC) finds files over a week old that no `v.id("_storage")` field or hold
  names and logs count and bytes, deleting them only with `STORAGE_REAP=on`.
  A new file field goes into its `REF_TABLES`, or its files read as orphans.
  Settled reports are deleted a year after `resolved_at`
  (`moderation:sweepReports`, daily 03:30, holds released first; open
  reports never), and `moderation:sweepHidden` (weekly) drops hides whose
  message or file is gone.
- **Documents on money are rows, not arrays** (2.2.0, `moneyFiles.ts`,
  lib/moneyFiles.ts; client `MoneyFilesFeature`, `MoneyFilesStrip`). The
  invoice on a bill and a PDF receipt on an expense are `money_files` rows
  (`parent` "bill" or "expense", `parent_id`, the file, a small copy, `image`
  or `pdf`), six at most per parent. An expense's receipt *photos* stay in
  `expenses.receipts`: builds before 2.2.0 draw that array as pictures, and a
  PDF in it would be a broken image there. What a file is comes from the
  content type storage recorded (pictures and PDFs only, 20 MB a PDF), never
  from the phone. Attaching to a bill is a Plus write like every bill write;
  to an expense it is free like a receipt photo; `remove` and `forParent`
  never refuse. Rows go only through `detachMoneyFile` / `discardMoneyFiles`
  (bill and expense deletes, the house purge, a moderator's delete), which
  free the files through `discardFile`. One report kind, `moneyFile`, keyed on
  the file's storage id and hidden as `issuePhoto` like the other photos.
  `listBills` adds `file_count` for the row's paperclip. Budgets carry none on
  purpose: a budget is a number, deleted without asking. A third parent is a
  literal in `parent`, a case in `loadParent`, and its delete calling
  `discardMoneyFiles`.
- `convex/crons.ts` runs `finance:sweepReminders` daily at 08:00 UTC. It is
  idempotent by design — every nudge is recorded against
  `<due_date>:<daysBefore>` before it is sent, because a duplicate reminder is
  worse than a missed one. Paying a bill moves `due_date`, which retires the
  keys for the cycle just closed. `issues:sweepStale` runs at 09:00 on the same
  terms, keyed by `<due_by>:overdue` and `<last_activity_at>:stale` — any
  activity at all retires the stale key, so a quiet stretch nudges exactly once.
- **The notification feed is written by `push`, not by its callers.**
  `push.notifyHome` and `push.notifyUsers` call `inbox.record` on the way past,
  so all thirty-odd places that already tell a household something land in the
  in-app panel without knowing it exists — and a module that starts notifying
  tomorrow cannot ship having remembered the push and forgotten the record. It
  runs *before* the APNs configuration check, because the feed is the durable
  half: a push may never arrive, and the panel has to be there either way.
  `notifyUsers` takes a `homeId` so an addressed notification can be filed with
  an `audience`, which is what keeps a private conversation out of everybody
  else's feed.
- **A push says where a tap goes** (1.14.0). The payload carries `category`,
  `home` and, when it is about one thing, `link` (`event:<id>:<startMs>`,
  `event:<id>`, `issue:<id>`, `conversation:<id>`, `recipe:<id>`); a caller
  passes `link` to `notifyHome`/`notifyUsers`. The app (`PushTap`,
  `AppFeature`/`MainFeature` `.pushTapped`) switches to that house, opens the
  link, or routes the category the way the bell does. A new sender about one
  thing sets `link`; a new link kind needs a case on both sides.
- **`inbox:badge` is the one query that is open all the time, so it is
  floored.** It never counts further back than a fortnight whatever the read
  watermark says, which is what stops the cost of the bell growing with the
  household's age. It returns both counts, both watermarks, both floors and the
  admin flag in one payload — a count and the list under it have to come from
  one read, the same rule `issues:byHome` follows. The floors travel with the
  counts so the "new" marks on the rows cannot disagree with the number on the
  bell.
- **The feed's newest page is live; its history is not.** An activity row is
  immutable — it records something that already happened — so there is no later
  state a subscription could deliver, and paging back through a household's
  year costs one query per page instead of one live query per page held open.
  This is the one place in the app where `ConvexConnection.first` is the right
  answer for a list.
- **Read state is a watermark, not a flag per row.** A household of four
  reading a hundred notifications a week would otherwise write four hundred rows
  a week to record that nothing happened.
- `home_activity.created` is **unique within a home** — `inbox.record` nudges a
  collision forward a millisecond. The feed pages on a strict `<` cursor, which
  is the cheapest correct cursor there is and is correct only while no two rows
  share a value.
- `convex/crons.ts` runs `inbox:sweep` daily at 03:00 UTC, which drops household
  activity older than 90 days in self-rescheduling batches. The feed is the one
  table here that is *meant* to be forgotten; kept forever it is not a storage
  bill but a slow bell.
- **A Sparkle top-up is credited by the server, from Apple's signature, once
  per transaction across the deployment.** The phone sends StoreKit 2's
  `jwsRepresentation` to `jar:topUp` (a Node action, convex/jar.ts: Apple's
  `SignedDataVerifier`, the chain to a pinned Apple Root CA - G3, OCSP, bundle
  id, environment, consumable, a product in lib/jar.ts's table, which is the
  catalog the Swift exports) and convex/jarStore.ts writes the purchase row,
  the ledger row and the balance in one transaction. `jar_purchases` is the
  idempotency, not the ledger, because a ledger key is unique only within a
  home and a receipt must credit one home: the same house asking again hears
  `already` with its Sparkles, another house `already` with 0. A purchase
  credits only its buyer: the app signs `appAccountToken` (a UUID derived
  from the user id, `accountToken` in lib/jar.ts, the same bytes as
  `SparkleAccount.token`, with a test vector both sides keep) and a mismatch,
  or no token outside Xcode, is `invalid`. Those rows
  outlive the house (`purgeHome` leaves them) or a deleted house's receipts
  could be spent again. `invalid` is only for data that is not Apple's or
  not ours to credit (offline verification fails, Sandbox off, Xcode from a
  non-test account, not a consumable, another buyer). A genuine Apple
  transaction we can't settle yet — the online check fails but the offline
  one passes, `APPLE_APP_ID` unset, a Production product the table doesn't
  know — is thrown, so the phone keeps it and asks again. Refunds arrive at
  `POST /appstore/notifications`: `REFUND` and `REVOKE` debit the jar once
  (`refund:<transactionId>`), the jar may go below zero and nothing bought is
  taken back; a refund for a transaction never credited leaves a tombstone so
  its pre-refund JWS can't be credited later. Every other type and every
  unknown transaction is a 200. The phone's test store (`SparkleStoreClient`
  while `isTestStore`) never reaches the server: its Sparkles are credited
  nowhere in the real house, and the pretend house's store credits its own jar.
- **Household Pro is the house's, carried by a person.** A house is Pro while
  any current member has an unexpired `pro_entitlements` row (lib/pro.ts);
  there is no plan field on the home, so a payer who leaves takes Pro with
  them. **One person's Plus covers at most two homes** (`PLUS_HOMES_PER_PERSON`):
  the ones they chose (`users.plus_homes`), then join order (their `home_id`
  mirror) for any slot left; leaving a home frees its slot. A third home is
  allowed and gets nothing from them (it is Plus only if another member there
  has room), so one subscription cannot carry every house its owner walks
  into; comped people follow the same cap. `pro:status` says which homes the
  caller's own Plus covers (`coverage`) and everyone whose Plus covers the
  house (`carriers`). **Plus is never sold to someone who already carries
  it**: in a house their Plus does not reach, the app offers "Add your Plus
  here" (a free slot) or "Move Plus here" (`pro:moveCoverage`, which home it
  comes off, `pro:coverage` saying whether that house stays Plus through
  someone else; 3 moves per 30 days). A purchase is a success only when the
  *house* is Plus (`pro:refresh`'s `homePro`), and a buyer who never chose
  gets their Plus on the house they bought from (`placeHere`). A future
  "more homes" product is offered only on the move sheet.
  Rows are written only from RevenueCat's answer (`pro:refresh`, the
  6-hourly `pro:sweep`), never from what a phone says; the RevenueCat app
  user id is the Convex user id. `pro:status` is the app's live read.
  Every gate goes through `requirePro` (a `ConvexError` with
  `{ code: "PRO_REQUIRED", feature }`) or `proAllows` (for coercions), and
  all of it is a no-op until `PRO_ENFORCE=on`. **Pro gates features, never
  the household's data:** queries never refuse, removes stay open, and
  `tasks:setArchived(false)` always works. Shopping categories are coerced to
  the default, never refused, because old builds send one with every item.
  `push.notifyHome` and `notifyUsers` drop `finance`, `calendar`, `issues`
  and `messages` for a free house, push and feed row both, which is what silences the reminder sweeps
  (`finance:sweepReminders`, `issues:sweepStale`). A new Pro gate is one
  `requirePro` call after the membership check, plus a `ProFeature`.
  The `feature` strings a refusal carries: `calendar`, `finance`,
  `shoppingCategories`, `customMovieLists`, `archiveNow`,
  `eventFromElsewhere`, `expenseFromElsewhere`, `issues`, `multipleHomes`,
  `houseSize`, `matureContent`, `messages`, `calendarPlus`, `mealPlanning`,
  `recipeImport` (`calendar` and `eventFromElsewhere` still decode, nothing
  refuses with them any more).
  **The basic calendar is free** (owner, 2026-12-03: Apple gives a shared
  calendar away): events, repeats, RSVP, reminders, copies of the house's
  events in your own calendar, sharing your own calendars with the house and
  copying a housemate's (`calendarShare` writes never refuse: two people can
  already do all of it with an iPhone's shared calendar). **Calendar Plus**
  (`calendarPlus`) is what no other calendar does: money, recipes and shopping on an event
  (`events:create/update` refuse only with a budget or recipes; `stockUp`,
  `addItems`), "Find a time" (`calendarShare:freeSlots`, a read), date polls
  (`timePolls`: create is Plus; voting, closing and removing never are, and
  closing makes the event through `insertEvent`, the same path as
  `events:create`) and "Home for dinner?" (`presence:set`, Plus; clearing and
  `presence:forRange` never refuse). **Dinner Plus** is planning past
  tomorrow (`meals:set`, `mealPlanning`, judged against the UTC day + 2 so no
  time zone is refused tomorrow), the week's shopping in one go
  (`meals:shopRange`) and importing a recipe from a link
  (`recipeImport:fromUrl`, a Node action that only fetches public http(s)
  pages, checked on every connection and redirect, 30 a day; it returns a
  draft and saves nothing). Deciding tonight, the vote, recipes, cooking mode
  and Movie night stay free. **House problems are Plus** (`issues`): every write
  refuses for a free house (create, update, setStatus, assign, toggleMeToo,
  comment, uploadUrl, attachPhotos, makeChore, scheduleVisit, addParts);
  `remove`, `removeComment`, `removePhoto` and every read stay open, and
  `noteChoreDone` never refuses, because ticking a chore is free.
  `issues:uploadUrl` takes an optional `homeId`; without one the caller needs
  any Plus home. **A second home is Plus, and the person's**
  (`multipleHomes`): `homes:create` and `homes:join` refuse a caller already
  in a home unless `userHasPro` (their own entitlement or the comp list) or,
  for a join, the house joined is Plus already. Nobody is taken out of a home
  they are in, and leaving is free. **A free house is for two people**
  (`houseSize`, `FREE_HOUSE_MEMBERS`): `joinHome` (typed code and invite
  alike) refuses a third person unless the house is Plus or the joiner's own
  Plus has a free slot, which then covers it. A bigger house, or one whose
  Plus lapses, keeps everyone and only stops taking people.
  `invites:preview`'s optional `needsPlus` says it ahead, whatever
  `PRO_ENFORCE` says, so the join card shows "this house is full" instead of
  a Join button. Inviting stays open (the next person may bring their own
  Plus); in a free house that already has two, the invite sheet says so and
  offers the `houseSize` paywall. **Mature titles are Plus**
  (`matureContent`): `catalog:discover` turns `includeAdult` off for a free
  caller (judged by its optional `homeId`, or by any of the caller's homes and
  their own Plus), never refused, because old builds send it on every browse.
  **Messages is Plus** (`messages`): `messages:send`, `messages:edit`,
  `conversations:create` (a 1:1 or a group, a reopened 1:1 included) and
  `conversations:rename` refuse for a free house; so do a chat poll's
  `polls:create` (`type: "generic"`), `addItem`, `vote` and `unvote`. A chat
  poll is a `generic` poll that is not Nestie's vote (`companionVoteFor`):
  movie rounds, recipe rounds and Nestie's vote never refuse. Every read,
  `messages:remove`, `messages:markRead`, `polls:remove` and
  `polls:setStatus` stay open. There is no add-member or leave function for a
  conversation today; one added later follows the same rule (adding refuses,
  leaving never does).
- **Leaving, being removed and deleting an account are one code path**
  (`departHome`, lib/membership.ts). `users:deleteAccount` runs in bounded,
  self-rescheduling steps (`deleteAccountStep`): sign-in rows and devices,
  then one home per step, then the person's own rows, then the user. What the
  person wrote into a shared home stays and points at an id that no longer
  resolves; every reader must tolerate that, as it already does for a
  member who left (`finance:summary` keeps a nameless, non-member row for
  such an id while it carries a balance, and `settle` accepts it on one
  side). A home whose last member goes loses its document and its members'
  mirrors at once; its rows then drain in bounded batches
  (`homes:purgeHomeData`, logged per batch, an error past 200 batches).
  Removing a member rotates the invite code.
- **Invites by link or QR code sit beside the invite code, never instead of
  it** (`invites.ts`, lib/invites.ts; `homes:join` and `invite_code` stay for
  old builds). `invites:create` returns a 72-bit base64url token once; only
  its SHA-256 is stored (`home_invites.token`). A `link` lasts 7 days, a `qr`
  10 minutes, and a new `qr` revokes the same person's earlier ones for that
  home, which is how the code changes while the sheet is open; `maxUses` is
  1–20 or unlimited, and a home keeps at most 20 live invites (the oldest are
  revoked). `invites:redeem` joins through `joinHome` (lib/membership.ts),
  the same path, Plus rule and arrival notice as `homes:join`, and counts the
  use in the same transaction; an existing member spends no use. `preview`
  names the house only for `ok` or `alreadyMember`. Removing a member (by a
  housemate or a moderator) revokes every live invite with the code; the
  house purge deletes them; a daily sweep (04:15) drops those ended a day
  ago. A revoke also pulls `expires_at` down to now, so a home's live range
  on `by_home` is only invites still counted. The link is
  `https://nestzone.walhallaa.com/j/<token>` (`INVITE_LINK_BASE`), so the
  shared link does not carry the server's address: a second hostname on the
  same Cloudflare tunnel, whose ingress sends only `/j/` and the
  app-site-association file to the HTTP-actions origin
  (Docs/Convex-Migration/Backend-Deploy-Runbook.md). `http.ts` serves the
  static page (no house name: nobody is signed in there) and
  `/.well-known/apple-app-site-association` (team id from `APNS_TEAM_ID`).
  Links made before 2.0.5 are `/.well-known/join/<token>` on the API host,
  which still answers.
- **Reports, blocking and moderation** (`moderation.ts`, `lib/moderation.ts`,
  App Store guideline 1.2). Anybody who can see a message, a problem photo or
  a face can report it (`moderation:report`, twenty a day, `REPORT_LIMIT`); it
  is hidden from them at once (`hidden_content`) and the report keeps a
  `snapshot` of what was seen, so deleting the thing never deletes the
  evidence. A face's report is keyed on the photo, not the person, and a
  problem photo's names who attached it (`issues.photo_uploaders`, parallel
  to `photos` like `photo_thumbs`) or nobody, never the problem's reporter. **Every stored file is deleted through `discardFile`**, which
  defers the delete while a report holds the file (`report_holds`) and lets it
  go when the report is settled — a new path that deletes a file goes through
  it too. Moderators are `MODERATOR_USER_IDS`, by id, deliberately not the
  admins (admins write release notes; moderators read private chat); unset is
  nobody, and everyone else gets `FORBIDDEN`, never data. They hear of a report
  by push with no `homeId`, so it lands in no household's feed, and once more
  after twelve hours (`moderation:nudgeStale`, every three). What they can do
  — dismiss, delete through the member's own code path, remove from the home
  through `departHome` with a new invite code, suspend chat
  (`users.chat_suspended_at`, `CHAT_SUSPENDED` on every chat write) — is the
  only power here that crosses homes, and it lives in those functions alone.
  A block is one person's: their message reads drop the other's messages,
  `push` skips them (feed row included for addressed notifications), and a
  1:1 either way is refused (`BLOCKED`); in a group it only hides.
- `convex/lib/auth.ts` has the permission helpers. Prefer `requireDocHome` over
  a conditional `home_id` check — every `home_id` is optional in the schema, so
  the conditional form silently skips both the membership check and auth.
- **Chat is a house's chat, not a chat app** (lib/chat.ts): reactions, replies,
  one pin and mentions, and never read receipts, typing or last seen. All four
  are optional fields on documents that already exist (`messages.reactions`,
  `reply_to`, `mentions`; `conversations.pinned`), so a thread costs the reads
  it always did. Quotes and pins are snapshots copied at write time; a deleted
  message's pin is cleared by `refreshPreview(ctx, id, removed)`, which every
  delete must pass. `messages:react` touches nothing but `reactions` (not
  `updated`, `read_by` or the preview) and sends no push; a mention swaps the
  person's push for "mentioned you" through `notifyUsers`' `variant`, never a
  second push, and the feed keeps one row. React and pin are Plus writes;
  unpin and every read stay open.
- **A share outlives the phone's memory of it.** The choices are app storage,
  cleared when a session ends (an Off not yet sent is kept,
  `keptAtSignOut`), while `calendar_shares` stays. A phone with no record for
  a house reads `calendarShare:mine` once and takes the share up again, only
  when it has every calendar listed (another phone's keys differ). The share
  pass asks iOS to refresh remote calendars first: Google and Exchange are
  fetched, not pushed.
- **A person's own calendars reach the house as times, not events**
  (`calendarShare.ts`, lib/calendarShare.ts; plan in Docs/Calendar/sharing.html).
  `calendar_shares` is one row per person and home (which calendars, by an
  opaque key the phone hashes, each `busy` or `details`); `shared_busy` holds
  the uploaded window. `replace` swaps one calendar's window in one
  transaction (an item that ended earlier today is kept, one that ended more
  than a day ago is not) and the server strips title and location for `busy`,
  whatever the phone sent. Uploads are Plus (`calendar`); `stop`, `mine` and `inRange`
  never refuse. `inRange` joins on the owner's live share row, so turning a
  calendar off or to busy hides it at once while the scheduled cleanup
  catches up. Departure, account deletion and the house purge delete them; a
  daily sweep (03:45) drops ended rows and every share not synced for 30
  days. A report keys the item by `<user>:<calendar>:<start>:<end>`, not the
  row id, because every sync gives the rows new ids.
- **Copies of house events in a person's calendars are the phone's alone**
  (EventKit, `CalendarMirrorFeature`, `MirrorEngine`): no server state, an id
  map in Application Support and a `nestzone://event/...` marker on each copy.
  The house is the source of truth; a copy edited elsewhere is put back on
  the next sync. Nothing a NestZone copy produced is ever uploaded as busy
  time.
- **A housemate's shared calendar can be copied, with the sharer's yes**
  (1.13.0; `allow_copy` on `calendar_shares`, off by default, set by
  `setCalendars`' optional `allowCopy`, absent keeps the stored value;
  `inRange` returns it per item and `calendarShare:housemates` lists who
  shares and whether they allow it). The server is the source of truth: a
  copier's phone (`SharedCopyFeature`, `SharedCopyEngine`) copies only items
  whose owner says `allow_copy`, into one dedicated calendar per housemate,
  "NestZone · Name", and takes everything out at its next sync when the answer
  says no. Copies are keyed by the item's fingerprint
  (`<home>/<owner>/<calendarKey>/<startMs>-<endMs>`, marker
  `nestzone://shared/...`, same scheme so uploads skip them); a calendar the
  person deletes by hand is the switch going off, never recreated.

## graphify

This project has a knowledge graph at `graphify-out/`.

- For codebase questions, run `graphify query "<question>"` first when
  `graphify-out/graph.json` exists. Use `graphify path "<A>" "<B>"` for
  relationships and `graphify explain "<concept>"` for focused concepts.
- If `graphify-out/wiki/index.md` exists, use it for broad navigation.
- Read `graphify-out/GRAPH_REPORT.md` only for broad architecture review.
- After modifying code, run `graphify update .` to keep the graph current.
