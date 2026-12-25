# NestZone immersive: architecture plan

Planning only. Nothing in the repo was edited, built or run.

SDK checked: the installed Xcode is **27.3 (27C47), iPhoneOS27.3.sdk**, not 27.1. Floor stays 26.0.
Paths below are relative to `$SDK/System/Library/Frameworks`. "SwiftUI.if" =
`SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64e-apple-ios.swiftinterface`, "Core.if" = the same for SwiftUICore.

App facts that bound the design: iPhone only (`TARGETED_DEVICE_FAMILY = 1` on the app), portrait only, 2.1.0 is in
review or just shipped, so this is 2.2.0.

## 0. The short answer

1. Keep the system tab bar, five tabs, and the dock. No custom bar.
2. Today becomes Nestie's place: one live scene, about 46% of the screen, that scrolls away with parallax.
3. "Always there" = a Nestie portrait in the dock on every tab, which opens a full-screen Nestie room.
4. Other places get a short painted header (still picture, no animation) and a colour world.
5. Hands-on care is theatre over the existing `companion:care` write. No backend change.
6. Behind a flag, with the classic layout kept for a release.

## Corrections to the idea

| Idea | Why it does not work | Same feeling instead |
|---|---|---|
| 7 slots in the bar | `UITabBarController.h:57`: past five, only four show plus More. The app already has five | Dock carries Nestie and Add, on every tab |
| Raised Nestie in the middle | Tab items take a title and an image, not a live view; no public frame or minimise state to overlay one | Nestie portrait in the dock, opening a room |
| Half-screen Nestie everywhere | Buries Tasks and Shopping under art; a second live scene costs frames | Half screen on Today and in the room only; a peeking still elsewhere |
| Water / Light / Greet meters, "stop in the green" | A new needs economy on the server; grading a chore-app habit punishes people | One care a day, three ways to give it, all succeed |
| Drag the sun to relight the scene | A changing light redraws the tree and backdrop every frame, against RULES.md 16 and CompanionScene's cached layers | Sun and a wash move as overlays (transform, opacity); the scene's own light does not change while dragging |
| Avatar and bell on every header | Breaks the bar rule | They stay on Today |
| Young Serif, Figtree | Fonts to bundle, licence, scale | System serif (`.fontDesign(.serif)`) for place titles only |
| Receipt scan, new species art, regrouped tabs ("Kitchen", "Together") | Features and information architecture, not immersion | Out of scope |

## 1. Scene host

**Recommendation: exactly one live `CompanionScene` in the app at any moment. Today owns it; the room borrows it
(Today pauses). Everything else draws `ScenePortrait` stills.**

Why not one shared view moved between places: SwiftUI cannot reparent a view across `Tab`s and `NavigationStack`s;
`matchedGeometryEffect` across them does not work, and a UIKit-hosted layer was already tried and cost more per frame
than it saved (HANDOFF "Things learned the hard way"). Why not one per tab: `TabView` keeps visited tabs alive and
`SegmentedRoot` keeps segments alive, so up to eight scenes could exist.

A likely hole in today's code, to check first: `CompanionScene.isPaused` is `paused || !isVisible || scenePhase != .active`.
`isVisible` comes from `onScrollVisibilityChange` (scroll position only) and `paused` from `isCovered` (the companion's own
sheets). Selecting another tab, pushing on Today, or presenting Settings, Capture or the paywall changes neither.
SwiftUI may stop ticking an undisplayed `TimelineView` on its own, but nothing in the code guarantees it. Step 0 measures
it (`SceneTiming` keeps logging if it ticks). Fix: an explicit input.

```swift
// MainFeature.State, computed; MainView passes it down as an environment value.
var sceneOnStage: Bool {
    selectedTab == .today && today.path.isEmpty && !isSettingsPresented && capture == nil && !isRoomPresented
}
extension EnvironmentValues { @Entry var sceneOnStage = true }
// CompanionScene: isPaused also reads !sceneOnStage
```
Read it in a small wrapper around the scene, not in `HomeView.body` or `MainView`'s tab builders.

**What a second live scene would cost** (from the docs, Debug simulator):
- Recording: back 0.18 to 0.49 ms plus front 0.17 to 0.23 ms per frame at 30 fps (RULES.md 16 table).
- Main thread busy per 2 s for a fully decorated kitten after async canvases: 186 ms (RULES.md 16), so roughly 9% of the
  main thread, before GPU. A second scene is about that again. Before async rendering it was 418 ms and dropped frames.
- Estimate, not measured: each full-width 400 pt layer with `drawingGroup` is about 6 MB at 3x; a scene has two or three.
- Reactions (`careTick`, `choreTick`) would fire in both.

Wind stays a transform and `TreeLayer`/`SceneryLayer`/`PlantLayer` stay `Equatable`. The new rule that follows:
**nothing may animate the scene's frame.** A `Canvas` redraws when its size changes, so collapsing, zooming and parallax
are done with offset, scale and clipping around a fixed-size scene.

## 2. Today: a half-screen scene that collapses

Scene height: `min(width, 0.46 * containerHeight)`. On iPhone 17 about 400 pt; scene units are 360 tall, so width stays
about 360 units, which the backdrops' portrait composition already covers (RULES.md 16: designed for 560x360 and 360
square; sill and rooftop props need 440 and will be absent, check the art). On a 375x667 phone about 307 pt. At
accessibility text sizes: 220 pt. Scale goes from about 0.66 to 1.1, so tree layers are about 2.5 times the pixels of the
current 236 pt card: measure.

```
HomeView
  ScrollView .ignoresSafeArea(edges: .top)          // the sky runs under the bar
    VStack(spacing: 0)
      header()                                      // handed in by AppView, like `companion` is now
        CompanionStage            (Features/Companion/CompanionStage.swift)
          ZStack
            CardScene (fixed height)  -> CompanionScene
            name, stage, jar chip     (existing CardTitle / CardJar)
          .parallaxHeader(height:)    (Design/ParallaxHeader.swift)
          .onScrollVisibilityChange(threshold: 0.35)  -> one Bool, shows the bar title
      DaySheet                                      // opaque page colour, static wavy top edge, overlaps by 24 pt
        CareShelf (Water / Pet button, progress, decorate, album, holidays)
        sentence, alarm, sections, shelf            // HomeView as today
  .background(Backdrop) .scrollEdgeEffectStyle(.soft, for: .top)
```

```swift
struct ParallaxHeader: ViewModifier {
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let still = reduceMotion
        content.frame(height: height)
            .visualEffect { view, proxy in
                let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                return view
                    .scaleEffect(still || y <= 0 ? 1 : 1 + y / height, anchor: .bottom)   // pull: stretch
                    .offset(y: still || y >= 0 ? 0 : -y * 0.45)                            // scroll: lag
            }
    }
}
```
- `visualEffect` (Core.if:25394, iOS 17) runs on geometry without state writes or relayout.
- `onScrollGeometryChange` (SwiftUI.if:16043, iOS 18) only if a second threshold is needed, with a `Bool` transform so the
  action fires on change, never per tick. `onScrollVisibilityChange` is SwiftUI.if:16051.
- Pull to refresh: Today has none and should not gain one. Large title: Today is already inline. Search: Today has none.
- Toolbar: avatar and bell unchanged, the system's glass over the sky. Dark fields need
  `toolbarColorScheme(.dark, for: .navigationBar)` while expanded. If the soft edge effect hazes the sky at rest, use
  `scrollEdgeEffectHidden(true, for: .top)` while expanded (SwiftUI.if:20150, iOS 26). Spike.
- `backgroundExtensionEffect` (SwiftUI.if:2784, iOS 26) mirrors and blurs; not wanted here. A flat rectangle above the
  scene fills the overscroll.
- `safeAreaBar` (SwiftUI.if:19129) is not used for the header: it would pin half the screen.
- A busy day: scene height drops to 0.32 so the alarm is above the fold. Note `HomeView` passes `companion(false)` always
  today, so the "strip when something is wrong" rule in `CompanionCard`'s comment is not wired; decide it here.
- States: not loaded (sky only, same height, so nothing jumps), no companion (sill with an invitation), vote open,
  unreadable, ready (ceremony button on the sheet). All exist in `CompanionCard`; extract, do not rewrite.
- The classic path keeps calling `CompanionCard`.

## 3. Place headers

**One `PlaceHeader(place)` view: a still painting (~130 pt under the segment switch) with a static wavy `Shape`, placed
as the first item of the screen's own scroll content.**

| Screen | Container (from the code) | How |
|---|---|---|
| Tasks, Shopping, Recipes | `List` with swipe actions | first row: `listRowInsets(.init())`, clear background, no separator, no swipe, `accessibilityHidden` |
| Calendar, Money, Problems, Movies, Notes, Messages | `ScrollView` | first child |

- Reordering: there is no `onMove` or `reorderable` in these screens, so nothing to break. If one is added, the header row
  sits outside the `ForEach`.
- The row is content, not chrome, so keyboard, search and swipe behave as before; it scrolls away.
- Sticky `InnerSwitch` stays where each screen puts it today.
- Bar rule untouched: no new bar items. `SegmentSwitch` stays in its `safeAreaBar`; the group's field colour is painted
  behind it by `SegmentedRoot` (one colour per tab, so a segment switch does not recolour the bar).
- `ignoresSafeArea` for the colour field only. Pushed screens and sheets get no header.
- Picture: a `Canvas` drawn once, cached as a bitmap the way `ShopStill` does, keyed on (place, scheme, width).
  Empty and loading states include it so nothing jumps. Staged screens put it in beat 0 (it is a cached image).
- No `appear` animation and no continuous motion in headers. Segments that are not on stage cost nothing.
- Nestie peeking: at most one still portrait in a header, from the same cache, `StillCache` rules (let go on memory warning).
- Dynamic Type: the header has no text. At accessibility sizes it shrinks to the wavy edge alone.
- Landscape and iPad: not supported (portrait, iPhone only). On iPad in compatibility mode, size from the container, never
  from `UIScreen`.
- `MeshGradient` (Core.if:14464, iOS 18) is not needed. If a sky wants it, it is a static constant in `Palette`, never animated.

## 4. The tab bar

What the SDK offers:
- `TabRole.search` (SwiftUI.if:24748) and, on **27 only**, `TabRole.prominent` (SwiftUI.if:24751, `anyAppleOS 27.0`);
  UIKit's `prominentTabIdentifier` (`UITabBarController.h:96`, iOS 27). Both emphasise an existing tab; neither is a
  centre button, and either would be a sixth destination here. Whether a role tab counts toward five is not stated in the
  headers and was not tested.
- `tabBarMinimizeBehavior` (SwiftUI.if:24206): automatic, onScrollDown, onScrollUp, never.
- `tabViewBottomAccessory` 26.0 (SwiftUI.if:24934), `isEnabled:` 26.1 (24941); `tabViewBottomAccessoryPlacement`
  `.inline`/`.expanded` (24823, 24863). The placement is only meaningful inside the accessory, so an overlay elsewhere
  cannot know the bar has minimised.
- `tabViewSearchActivation` (25056). Using the search role for Add would fight the per-segment `searchable`s.
- Custom tab images: a `Tab` label can hold an `Image` from a `UIImage` with `.alwaysOriginal`. Static only. Size and
  selection tinting behaviour is UIKit's and was not verified.

A custom bar would lose: Liquid Glass morphing and minimise, the bottom accessory, system badges, tap-to-pop and
scroll-to-top, search activation, VoiceOver "tab 1 of 5", Large Content Viewer, and safe-area handling under the keyboard.

**Choice: system bar. Extend the dock** (`NowDock`): a 30 pt Nestie portrait button at the leading edge, the live thing,
Join, `+`. A dot when today's care is not given. Inline: portrait and `+`. It opens `NestieRoom` as a full-screen cover with
`matchedTransitionSource` (SwiftUI.if:13880) and `navigationTransition(.zoom)` (15556, iOS 18). The room has a close
button and `interactiveDismissDisabled` while a finger is caring: a zoom sheet that closes under a scroll was already
rejected for the shop (`CompanionCard` comment). Dock switched Off: Nestie is reached from Today.
The dock is capped at `.xLarge` type and is a fixed height; four elements must fit at 375 pt in Turkish.
On 26.0 the dock is always drawn, which only helps.
Optional experiment, not in the plan's path: a Nestie face as the Today tab's icon.

## 5. Care by hand

All three end in the **same** `careTapped`. The server key is `care:<companion>:<user>:<day>` (`companion.ts` `care`), so a
repeat is harmless; `writes.care` blocks a second in flight; `careAnswered` removes the entry on failure, which is the
rollback. No new mutation, no new argument.

| Gesture | API | Local only | Write |
|---|---|---|---|
| Hold to pour / fill the bowl (button on the care shelf) | `onLongPressGesture(minimumDuration: 1.1, maximumDistance: 30, perform:, onPressingChanged:)` (SwiftUI.if:13722) | fill level, stream | on completion |
| Stroke (pets), on the scene | `UIGestureRecognizerRepresentable` (SwiftUI.if:29528, iOS 18) pan that begins only when horizontal | strokes counted, hearts | on the third stroke |
| Drag the sun (plants) | same horizontal pan | sun position, wash | on release near the mark |

- Inside a scroll view: a scroll cancels the long press (`onPressingChanged(false)`); the horizontal-only pan lets vertical
  drags through. Tap on the scene stays the wiggle.
- Frame path: no TCA and no `@State` writes per tick. The fill meter is one `scaleEffect(x:)` with a linear animation of
  the hold's duration. The stream is drawn from a start date, like `pours`. Stroke position lives in a plain reference the
  `TimelineView` reads each tick; one `@State isHandling` raises the scene to 60 fps while touched.
- Haptics: `sensoryFeedback(.press(.slider))` / `.release` (SwiftUI.if:21774) and one success on completion, keyed on a
  local counter. A rising pour or a purr uses Core Haptics (`CHHapticEngine`, advanced player,
  `CoreHaptics.framework/Headers/CHHapticEngine.h:299`) behind one small `CareHaptics` type: capability check,
  `autoShutdownEnabled`, `stoppedHandler` and `resetHandler`. Ship `sensoryFeedback` first.
- Interruption: release, scroll, `scenePhase != .active`, `onDisappear`, a sheet: cancel, drain the meter, stop haptics,
  **write nothing**. A completed hold already wrote; the request is idempotent if the app dies after.
- Already cared today: the gesture still plays (more water, hearts) and sends at most one write a minute, as now.
- Failure: the check disappears and the button asks again, silently, as now.
- Accessibility: the button's `accessibilityAction` does the whole care at once; VoiceOver, Switch Control and Voice Control
  never need to hold. Reduce Motion: meter and haptic stay, no stream or travel.
- Strings through `L10n`, Turkish written as Turkish.

## 6. Household events reaching the scene

Features stay apart: **the server already is the bus.** Every chore, shopping trip, dinner, event, fix, movie and care
writes a `companion_growth` row, and `companion:forHome` delivers the newest as `recent: [{kind, at, userId}]`. It covers
other phones with no new cross-feature wiring. Today the client uses it only for `activity`, and fires `choreTick` from the
Done list (`MainFeature` `.home(.tasksUpdated)` -> `.completionsUpdated`, 180 s window).

```swift
struct HouseEvent: Equatable, Hashable { var kind: GrowthKind; var at: Date; var by: UserID? }  // identity = the triple

// inside CompanionFeature, pure and tested
struct HouseEventLog: Equatable {
    var seen: Set<HouseEvent> = []
    var baseline = false                          // first delivery only fills `seen`
    var expected: [GrowthKind: Date] = [:]        // this phone's own optimistic reactions
    mutating func take(_ rows: [HouseEvent], now: Date, me: UserID?, onStage: Bool) -> [Reaction]
}
```
- First delivery per feature lifetime: absorb, react to nothing. Launch replays nothing.
- Reconnect and return: the same stream delivers again; only unseen rows younger than 180 s react, at most one reaction
  per kind, and nothing if the scene is not on stage (the rows are marked seen). No queue.
- Own optimistic action on screen (a chore ticked on Today): `MainFeature` maps the Home delegate to
  `.companion(.localEvent(.chore))`, which reacts now and records `expected`; the matching row with `by == me` within 30 s
  is swallowed. If the write fails nothing more happens; a drop that already flew is not taken back.
- One source for the chore tick: move it from the Done list to this log so it cannot double.
- Money, notes and messages make no growth row. If they should react later, `MainFeature` sends `.localEvent`; nothing else.
- The dock portrait bounces once per reaction id, so other tabs see it. Haptics never for someone else's event.
- No backend change. An optional `key` on `recent` rows would be an additive improvement; not needed.
  Verify that `recent`'s `at` is stable for a given row across recounts before relying on the triple.

## 7. Colour

Two layers, never mixed: the **user's theme** owns controls (accent, `accentFill`, `ink`); the **place** owns the field
behind the bar, the header art and the page tint (it replaces `Backdrop(tint: theme.accent)` in immersive mode).

`enum Place { today, lists, plans, house, messages }` in `Design/PlaceTheme.swift`, colours as `Palette` constants built
with the existing `adaptive(light, dark, lightHigh, darkHigh)`.

Computed contrast for the prototype's fields (title ink, then ink at 72% for unselected names):

| Place | Field / ink | Selected | Dimmed |
|---|---|---|---|
| today | #1C5747 / white | 8.4 | 5.2 |
| lists | #2B4A9E / white | 8.2 | 5.1 |
| plans | #C93F29 / white | 5.0 | 3.3 (large text only; raise to 80% or darken) |
| house | #F2B632 / #2A1730 | 9.1 | 4.8 |
| messages | #6B2852 / white | 10.2 | 6.1 |

- Dark mode needs its own darker fields (not in the prototype); the mustard one especially. Page tints are dark washes, not
  the pastel paper.
- Buttons never sit on a field in the accent: magenta or emerald on tomato fails. On fields: the field's ink, or system glass.
- Cards on the page stay glass or solid as now; re-run the check in `Docs/Design/readability.html` against each page tint.
- Increase Contrast: the high pair. Reduce Transparency: flat fields are already opaque.
- Classic look keeps `Backdrop` exactly.

## 8. Performance budget

Baselines that exist: Today at rest 120/120 frames per 2 s window; Today flick 118 to 120 with at most 2 late (HANDOFF, sim
Debug); phone Release segment switches: first 25 to 86 ms (one 261), warm 30 to 50; launch first Today frame about 570 ms
(sim Release), companion under 10% of it. **No memory or battery baseline exists**; take them in step 0.

| Measure | How | Threshold (proposed) |
|---|---|---|
| Today at rest, on stage | `-frameMeter 1` | 0 late per window |
| Today scroll | `-todayScroll 1 -frameMeter 1` | sim: at most 2 late per window; phone MEASURE: 0, no frame over 33 ms |
| Scene recording | `SceneTiming` log | back at most 0.8 ms, front at most 0.4 ms |
| Off stage (other tab, pushed, sheet, room behind) | `SceneTiming` silent | zero ticks |
| Segment switch | `-openTab lists -segmentCycle 4 -frameMeter 2` | phone: first at most 90 ms, warm at most 55 ms |
| First tab build | `-appTabSegments ...` same | baseline + 10 ms |
| Launch | `-frameMeter 2` "Today first frame", 5 runs interleaved | baseline + 50 ms |
| Memory footprint | `footprint` / Instruments | Today settled: baseline + 40 MB; all tabs visited: + 60 MB |
| Low Power or hot | `EffectsBudget` | 20 fps scene, haptics unchanged, no extra work in headers |
| Battery | Instruments Power on the phone, 3 min Today at rest | no worse than classic + 10% |

Rules for reading them: phone numbers decide, compare interleaved A/B runs on a quiet Mac (HANDOFF), check a waiting GPU
with the frame meter, not a CPU profile.

**Stop rule:** a phase that misses gets one focused fix pass. Still missing: cut the cost (in order: parallax, then scene
height 46% to 38%, then 20 fps at rest, then a still header with the live scene only in the room) and re-measure. If it
still misses, the phase stays behind the flag and nothing is stacked on it.

## 9. Rollout

- `ImmersiveFlag` (build constant, like `CompanionFlag`) plus `@Shared(.immersiveLook)` per device: Settings "Classic look".
  `-immersive 0|1` overrides for measurement (read with `UserDefaults`, as other launch args are).
- Ship order: off in Release while built, on for TestFlight, then default on with the toggle. Remove classic only after a
  release with no one needing it; write the condition into the plan doc's Up next.
- Old app versions: nothing changes on the server, so nothing to break. If anything server-side appears later: additive,
  optional, backend first.
- Changelog: one `draft: true` 2.2.0 feature entry; turn on at release. Retake App Store screenshots. Update CLAUDE.md
  (Navigation, dock, Nestie, Motion) in the commits that change them.
- Tests to write (TestStore, pure): `HouseEventLog` (baseline, stale, duplicate, own echo, off stage, coalesce);
  `sceneOnStage`; care by gesture sends once, cancel sends nothing, failure removes the entry; flag chooses layout.
  UI: the existing tab walk under both looks. Compile them (`build-for-testing`); do not run `xcodebuild test` on this Mac.

| Rank | Risk | Mitigation |
|---|---|---|
| 1 | Bigger scene drops frames or drains battery | off-stage pause, step 0 baselines, stop rule |
| 2 | Art composed for a card looks wrong tall (backdrops, pets small or cropped) | art sheets at the new aspect before wiring, every species and backdrop |
| 3 | Today gets worse at its job (chores pushed down) | alarm and first row above the fold; reduced height on busy days; classic toggle |
| 4 | Gestures fight scroll or zoom dismiss | horizontal-only pan, spike on a phone, button fallback |
| 5 | Colour worlds clash with themes or fail contrast | field and accent never share a surface; computed table |
| 6 | Headers make `List` first builds slower | cached bitmaps, measure per screen |
| 7 | Two layouts to maintain | share every subview; only the containers differ; removal condition |
| 8 | Paywall, ceremonies and `momentReady` timing break when the card moves | keep the presentation modifiers on one always-present host view; replay `-companionDemo` flows |

Risk 8 in detail: `CompanionCard` owns the companion's `.sheet`, `.fullScreenCover`, alert, finale warm-up and demo task.
Move those into a `CompanionPresentations` modifier attached to whichever view is on Today (and, for care and ceremony, the
room), with only one attached at a time, or sheets will be presented twice or not at all.

## 10. Commits, in order

Each is shippable (dark behind the flag where noted). `L10n.swift`, `Localizable.xcstrings`, `AppView.swift` and
`MainFeature.swift` are shared hotspots: one writer at a time. No estimates.

| # | Commit | Files | Proof | Parallel |
|---|---|---|---|---|
| 0 | Baselines and spikes (no product change): off-stage ticking, scene at 400 pt, `visualEffect` header under the bar, pan vs scroll on a phone | notes into the plan doc | numbers recorded | with art |
| 1 | Pause Nestie when it is not on stage | `MainFeature`, `AppView`, `CompanionScene`, `CompanionCard` | `SceneTiming` silent off stage; battery win even in classic | first |
| 2 | Move the card's presentations into a modifier, no visual change | `CompanionCard`, new `CompanionPresentations` | every `-companionDemo` flow as before | with 3 |
| 3 | Flag, Classic look setting, `Place` colours | `AppSettings`, `Theme`, new `PlaceTheme`, Settings, strings | classic identical in screenshots; contrast check | with 2 |
| 4 | Today's immersive header, static | new `CompanionStage`, `CareShelf`, `WaveEdge`; `HomeView`, `AppView` | screenshots en/tr, light/dark, AX sizes, all states; frame table | |
| 5 | Parallax, stretch, bar title on collapse | new `ParallaxHeader`; `HomeView` | `-todayScroll` within budget; Reduce Motion | |
| 6 | Nestie in the dock and the room | `NowDock`, `NowFeature`, `MainFeature`, new `Features/Companion/NestieRoom` | open, close, zoom, one live scene; 26.0 and 26.1 dock | |
| 7 | House events react | new `HouseEventLog`; `CompanionFeature`, `CompanionServed`, `MainFeature` | reducer tests; two simulators, one ticks, one reacts, none on relaunch | with 4 to 6 (logic) |
| 8 | Hold to pour | new `CareHold`, `CareHaptics`; `CareShelf`, `CompanionScene` | phone: hold, cancel by scroll, offline rollback, VoiceOver one action | after 4 |
| 9 | Stroke a pet, drag the sun | new `ScenePan`; `CompanionStage`, scene overlay | scroll still wins vertically; no tree redraw while dragging (`TreeTiming` log) | after 8 |
| 10 | Headers on scroll places (Money, Calendar, Problems, Movies, Notes, Messages) | new `Design/PlaceHeader` + painters; those views; `SegmentedRoot` field | segment switch table | art with 4 to 9 |
| 11 | Headers on list places (Tasks, Shopping, Recipes) | three views | swipe actions, search, empty states, first build table | after 10 |
| 12 | Default on: changelog, CLAUDE.md, screenshots | `changelog.json`, docs | the full budget table on the phone | last |

Commits 1 and 2 are worth shipping even if everything after is dropped.

## Not verified

- Whether an undisplayed tab's `TimelineView` keeps ticking today.
- How `.prominent`/search role tabs count against five, and how custom tab images render.
- `visualEffect` offset with the scene's tap hit testing, and soft edge effect over a scene under the bar.
- Stability of `recent[].at`.
- All memory figures.
