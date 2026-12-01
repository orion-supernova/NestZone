<div align="center">

<img src="NestZone/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="NestZone icon" width="112">

# NestZone

**Everything your household needs, in one calm place.**

Chores, shopping, plans, meals, money and the things that break, live on every phone at home.

[App Store](https://apps.apple.com/app/id6749852085) · [Website](https://walhallaa.com/nestzone) · [Privacy & Terms](https://walhallaa.com/nestzone-privacy-terms)

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-0A84FF?logo=swift&logoColor=white)
![TCA](https://img.shields.io/badge/The_Composable_Architecture-1F6FEB)
![Convex](https://img.shields.io/badge/backend-Convex-EE342F)

<img src="Docs/Launch/screenshots/en_01.png" alt="Today" width="200"> <img src="Docs/Launch/screenshots/en_02.png" alt="Chores" width="200"> <img src="Docs/Launch/screenshots/en_04.png" alt="Shared calendar" width="200"> <img src="Docs/Launch/screenshots/en_05.png" alt="Shared expenses" width="200">

</div>

---

## What it does

| | |
|---|---|
| **Today** | One screen for the day, with sections you choose, and a dock for what is happening now. |
| **Add anything** | One field that files a line into shopping, chores, notes, problems, plans or expenses. |
| **Lists** | Shared chores and shopping, with a fair record of who did what. |
| **Plans** | Meals and recipes, movie lists and a swipe game, and a shared calendar (Plus). |
| **House** | Notes, shared money (Plus) and house problems followed until they are fixed (Plus). |
| **Messages** | A household chat with replies, reactions, pins and polls (Plus). |
| **Invites** | A link or a rotating QR code. |
| **Nestie** | A plant or pet that grows as the house gets things done, drawn entirely in code. |

Free to use, with an optional NestZone Plus subscription. English, Türkçe and Svenska.

## Under the hood

**Client:** Swift 6 language mode, SwiftUI, [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture), structured concurrency, actors, `Mutex`, Combine, Foundation Models, StoreKit 2, EventKit, VisionKit.
**Server:** self-hosted [Convex](https://convex.dev) in TypeScript, Sign in with Apple, APNs, behind a Cloudflare tunnel.

A few places worth reading:

- **Combine at the edge, async sequences everywhere else.** The Convex client speaks Combine; each query is bridged into an `AsyncThrowingStream`, so a reducer reads live data with `for try await`. [ConvexConnection.swift](NestZone/Core/Network/ConvexConnection.swift)
- **A connection that heals itself.** After a locked phone or a network change, a socket can look open and be dead. A supervisor probes it, swaps in a signed-in client and re-attaches every live read. [ConnectionSupervisor.swift](NestZone/Core/Network/ConnectionSupervisor.swift)
- **Deadlines that really give up.** Not a task group: the underlying Rust futures ignore cancellation, so a group would wait for the loser. [Deadline.swift](NestZone/Core/Network/Deadline.swift)
- **On-device intelligence on a short lead.** When the parsing rules are unsure, Apple's on-device model picks one of six kinds through guided generation, and nothing else. [CaptureClassifier.swift](NestZone/Features/Capture/CaptureClassifier.swift)
- **Optimistic writes that own their rollback**, since a failed write produces no server push to correct the screen.
- **Rendering on a budget.** Nestie is SwiftUI `Canvas`: the tree is redrawn only when it changes, and the wind is a transform on that picture. [Features/Companion](NestZone/Features/Companion)
- **One backend, every app version.** Server changes only add; removals wait until the version census says nobody needs the old shape. [DEPRECATIONS.md](backend/DEPRECATIONS.md)

## Architecture

```
App        root and tabs: the only place that knows the whole app
Features   one folder per feature: <Name>Feature + <Name>View
Design     Liquid Glass surfaces, theme, motion, components
Core       models, localization, and one dependency client per domain
              └─ ConvexConnection ── live queries, writes, auth ──► Convex
```

Features never reach into each other. They raise a delegate and one place decides where to go.

```
NestZone/          the app (App, Core, Design, Features, Resources)
NestZoneTests/     reducer tests with TestStore
backend/convex/    queries, mutations, actions, HTTP routes, crons
Docs/              plans, prototypes and handoff notes
deploy.sh          the release: backend, changelog, version, stage
ci_scripts/        Xcode Cloud's post-clone hook
```

## Running your own copy

You need Xcode 27 (the app runs on iOS 26 and later), an Apple developer account and a Convex deployment of your own.

> The checked-in app talks to the production NestZone server. Point it at your own deployment before you run it.

**Backend**

```bash
cd backend
npm install
# backend/.env.local (gitignored):
#   CONVEX_SELF_HOSTED_URL=https://your-convex.example.com
#   CONVEX_SELF_HOSTED_ADMIN_KEY=...
node scripts/setup-auth-keys.mjs     # signing keys for Convex Auth
npx convex deploy
npx convex run inbox:syncChangelog "$(cat changelog.json)"
```

Optional features switch on with environment variables (movies, push, purchases, moderation). They are listed under "Commands" in [CLAUDE.md](CLAUDE.md).

**App**

1. Set your deployment in `ConvexConnection.deploymentURL`.
2. Set your own bundle id and team, and use the same bundle id for `APPLE_AUDIENCE` in `backend/convex/lib/apple.ts`.
3. Update Associated Domains for your invite links, or remove them.
4. Open `NestZone.xcodeproj`, trust the package macros when asked, and run.

## Checks

```bash
xcodebuild test -scheme NestZone -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:NestZoneTests
cd backend && npx tsc --noEmit -p tsconfig.json
```

## Shipping

`./deploy.sh --bump patch` deploys the backend, publishes the release notes, bumps the version and merges `dev` into `stage`, which [Xcode Cloud](XCODE_CLOUD.md) builds and sends to TestFlight. Work happens on `dev`.

## More

- [CLAUDE.md](CLAUDE.md): architecture, conventions and the reasons behind them
- [Docs/index.html](Docs/index.html): every doc in one place (open it locally)

---

<div align="center">Made by <a href="https://github.com/orion-supernova">Murat Can Koç</a></div>
