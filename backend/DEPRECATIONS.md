# Deprecations

**One deployment serves every version of the app that exists.**

There is one backend. The phone in your hand is on the newest build; somebody
else's is on the one from March, because they have automatic updates off, or
they are in a country the release has not reached, or the build is still in
review. All of them talk to this deployment, and none of them can be asked to
update first.

So the rule is simple and it has no exceptions:

> **A backend change must not break any app version that is still in use.**
> Add, never remove. Widen, never narrow. Default, never require.

Convex makes the failure mode sharp: argument validation is **strict**, and an
unexpected or missing argument rejects the *whole request*. There is no partial
success and no warning — the screen that called it simply stops working, on a
build you cannot patch.

## What that means in practice

| Change | Safe? | Why |
|---|---|---|
| New table, new index | ✅ | Nothing old queries it. |
| New function | ✅ | Nothing old calls it. |
| New **optional** argument | ✅ | Old clients omit it; the handler defaults. |
| New **required** argument | ❌ | Every existing build is rejected outright. |
| New **optional** schema field | ✅ | Old rows have none; old clients ignore it. |
| New **required** schema field | ❌ | Every existing row fails validation. |
| New field in a **response** | ✅ | Swift decoders ignore unknown keys. |
| Removing a response field | ❌ | Unless every live client decodes it with `decodeIfPresent`. |
| Renaming anything | ❌ | A rename is a removal and an addition. Add the new one, keep the old, retire it here. |
| Adding an enum case | ⚠️ | Safe **because** the client decodes leniently (`decodeLenient`). It degrades one field instead of blanking a screen. Never rely on this without checking the field is decoded that way. |
| Changing what a function *means* | ❌ | Old clients keep calling it expecting the old meaning. Write a new function. |

A rename or a signature change is done in three deploys, never one:

1. **Add** the new thing beside the old one. Both work. Ship an app build that
   uses the new one.
2. **Wait.** Until the census below says nobody needs the old one.
3. **Remove** the old one, and strike its row from the register.

## Is it safe to remove yet?

```bash
cd backend && npx convex run inbox:versionCensus '{}'
```

Every device reports its app version when it registers for notifications — which
already happens once per launch, so it costs nothing extra. The census groups
those by version.

Two things to hold in mind while reading it:

- **`unknown` is the important row.** It counts devices whose build is too old
  to report a version at all. If it is not zero, old clients exist and you do
  not know which.
- **Every number is a floor, not a census.** A device that declined
  notifications never registers, so real usage is higher than this says. A floor
  is the safe direction for a question whose wrong answer breaks somebody's app.

Only remove when the version needing the old surface shows zero devices *and*
`unknown` is zero *and* the newest build has been out long enough that
stragglers have had a chance — a month is a reasonable default.

## The register

Every deliberate deprecation gets a row here, in the same commit that
deprecates it. A row without a removal condition is not a deprecation, it is a
wish.

| What | Deprecated in | Replaced by | Remove when | Steps |
|---|---|---|---|---|
| `inbox:activity` accepting `category: null` | 1.9.1 | the key being absent | `versionCensus` shows no devices on 1.9.0, and `unknown` is 0 | Change the validator back to `v.optional(v.string())` and drop the `?? undefined` in the handler. |
| `inbox:whoAmI` | 1.12.0 | `inbox:accounts` (CLI) and the Admin panel's own id | Already true: no build ever called it, so the next backend deploy may remove it | Delete the `whoAmI` export in convex/inbox.ts and the line in CLAUDE.md's Commands that names it. |
| `companion:care` without `act` | the version that ships the three acts (planned 2.3.0) | `act` | `versionCensus` shows no device below that version, and `unknown` is 0 | Make `act` required and delete `defaultAct` in convex/lib/companion.ts. Keeping both for good is also fine. |

## Switches that narrow

Some narrowing is not a removal but a switch, flipped on the deployment once
the census allows it. It is recorded here on the same terms as a row: what it
narrows, and the condition.

| Switch | What turning it on narrows | Turn on when |
|---|---|---|
| `PRO_ENFORCE=on` | Household Pro (lib/pro.ts). Money and Calendar writes, every House problems write except removes (`issues`), custom movie lists and `tasks:setArchived(true)` refuse with `PRO_REQUIRED` for a house without Pro; `homes:create` and `homes:join` refuse (`multipleHomes`) for a person already in a home unless they carry Plus themselves or, for a join, the house does; shopping categories are filed under the default and `catalog:discover`'s `includeAdult` is turned off (`matureContent`) instead of refused; Messages writes refuse (`messages`: `messages:send`, `messages:edit`, `conversations:create`, `conversations:rename`, and a chat poll's — `generic`, not Nestie's vote — `polls:create`, `addItem`, `vote`, `unvote`), while reading, `messages:remove`, `messages:markRead` and movie, recipe and Nestie polls stay free; finance, calendar, issues and messages notifications stop for those houses. Nobody loses a home they are already in. Reads never change. Builds before 1.12.0 have no paywall and show such a refusal as a generic error. | `versionCensus` shows the TestFlight households on 1.12.0 or later, and `unknown` is 0. Turning it off again is always safe. |
| `PRO_ENFORCE=on` (2.1.0 additions) | The same switch now also refuses: `meals:set` for a day beyond tomorrow (`mealPlanning`, tolerant of the phone's zone, see meals.ts) and `meals:shopRange`; Calendar Plus writes (`calendarPlus`: `events:stockUp`, `events:addItems`, a budget or recipes on `events:create`/`events:update`, `timePolls:create`, `presence:set` with a status, `away:set`); `recipeImport:fromUrl` and `recipes:create` with a `sourceUrl` or `origin: "web"` (saving a recipe from the web, `recipeImport`; adopting from Explore and writing your own stay free, and `recipeSites:add` and browsing are free); and a third person joining a house without Plus (`houseSize`, `joinHome` in lib/membership.ts, both `homes:join` and `invites:redeem`). Builds before 2.1.0 do not know these feature names and show a generic paywall. At the same time the basic calendar was *widened*, which needs no waiting: `events:create`/`update` without budget or recipes and `events:rsvp` no longer refuse, `calendar` notifications are no longer dropped for a free house, and sharing and copying calendars (`calendarShare` writes) is free. Money was widened the same way: `finance:settle` no longer refuses (a debt is data), the new `finance:confirmSettlement`, `finance:nudge` and `paymentProfiles:set` never refuse, and their notifications (payment recorded, got it, nudge) reach a free house (`planExempt` on `push.notifyHome`/`notifyUsers`). | `versionCensus` shows builds below 2.1.0 are a negligible share (and `unknown` is 0), and the owner decides. Turning it off again is always safe. |

## Narrowed without a switch (2.1.0, Money wave 1)

Behaviour that got narrower on the deploy itself. None removes an argument or
a field, so no build is rejected; each changes what an existing call does, and
is recorded here with what an older build sees. Nothing to remove later.

| What | What changed | What older builds see |
|---|---|---|
| `finance:removeSettlement` | Only who paid, who was paid, or who recorded the payment may delete it (`FORBIDDEN` otherwise); any member could before. | Nothing: no build before 2.1.0 calls it. |
| `finance:payBill` without `expectedDue` | A second payment of the same bill within 15 s of the last is answered `{ alreadyPaid: true }` and writes nothing (the same tap arriving twice). | A genuine second payment inside 15 s is not recorded; they can pay again after. The answer was never decoded, so nothing breaks. |
| `finance:setBudget` | Keyed by category **and currency**: a budget in another currency is added beside the existing one instead of replacing it. | Nothing changes on screen: `listBudgets` (without `allCurrencies`) and `summary.budgets` still give one row per category, the one written last, which is what replacing used to leave. The rows in other currencies are in `listBudgets({allCurrencies:true})` and `summary.budgetsAll`. Removing the shown one brings the next one forward. |
| `finance:createExpense`, `updateExpense`, `removeExpense` notifications | Sent to the payer and the people in the split (`notifyUsers`, feed row filed for them), not the whole house; edits and deletes now notify too. | Housemates not in an expense no longer hear of it or see it in Activity. |
| `issues:setStatus` reopening | `resolution` is kept when a fixed problem is reopened (`resolved_at`/`resolved_by` still clear); fixing it again replaces it with the new note, or clears it when there is none (it used to keep the old one). | Every build draws the resolution only while the status is `fixed`, so a reopened problem looks as before; a re-fix without a note shows no note instead of the old one. |
| `moderation` queue (`reports.kind`) | New kind `issueCommentPhoto`. The reporter's hide is filed as `issuePhoto` by storage id, so `hiddenByMe` never returns the new kind. | Moderators on a build before 2.1.0 decode `ReportKind` strictly: a queue holding a comment-photo report fails to load there. Moderators must be on 2.1.0. |
| `recipes:create` (2.1.0, meal prep) | Fields are coerced before they are stored (lib/recipeFields.ts, shared with the new `recipes:update`): `servings` whole, 1–100; `prep_time`/`cook_time` whole, 0–10080; title trimmed and cut to 200; description to 5000; at most 100 ingredient lines of 300 characters and 100 steps of 2000; at most 20 tags of 40 characters, duplicates dropped; an object-shaped line over 1000 characters as JSON is dropped. Never refused. | A recipe past those limits is stored shorter; a fractional count is rounded (which is what Swift's `Int` decoder needs anyway). Nothing a person types in the app reaches the limits. |
| `meals:set` (2.1.0, meal prep) | Re-deciding a day with a different dish (another recipe or kind) and no `servings` clears that day's servings override. | Nothing: no build before 2.1.0 sets an override. |
| `finance:payBill` rolling a legacy bill | A monthly, quarterly or yearly bill without `anchor_day` gets one on its next payment, from the day it is paying, so the 31st comes back after February. | The bill that used to stay on the 28th returns to the 31st. A bill that already drifted keeps the day it drifted to. |
| `moderation` queue (2.1.0, Money waves 2 and 3) | New kind `expenseReceipt` (a receipt photo on an expense), with `snapshot.expense_id`/`expense_title`; `moderation:report` takes an optional `expenseId`. The reporter's hide is filed as `issuePhoto` by storage id, like a comment photo. Also `expenseComment` (`targetId` is the comment id; snapshot `text`, `expense_id`, `expense_title`): its hide is filed as `hidden_content.kind = "expenseComment"`, which `hiddenByMe` never lists, and `expenseComments:list` drops it on the server. | Same as `issueCommentPhoto`: moderators must be on 2.1.0 or a queue holding one fails to load. `hiddenByMe` never returns the new kind. |
| `finance:updateExpense` on an expense with several payers (2.1.0) | An edit from a build that sends `paidBy` different from the stored `paid_by` makes the expense single-payer again (that person paid it all); an edit that changes only the amount scales the parts. | A build before 2.1.0 shows such an expense as paid by its largest payer (`paid_by`), and changing the payer there drops the split payment. Balances (`finance:summary`) are always the server's and count every part. |
| `finance:updateExpense` on an itemized expense (2.1.0) | Receipt lines whose people decide the split decide it only while an edit sends no split of its own. An edit that sends `mode`, `participants`, `weights`, `exact`, `presence` or `presetId` without `items` (every build sends mode and participants on an edit) drops those lines and their `split_source`, and the asked split is used; lines assigned to nobody stay, for display. An edit that sends no split arguments re-derives the split from the lines for a new amount. | A build before 2.1.0 editing an itemized expense keeps the split it shows, and the expense stops being itemized. Nothing is refused. |
| `companion:care` push (living Nestie, planned 2.3.0) | The house hears of a care only when it woke Nestie from thirsty or dozing (three quiet days), not of each day's first; never for a seed still being voted on or a house of one. The words changed with it ("Maya woke Nestie up"). | Fewer pushes and fewer rows in Activity. The `companion.care` switch in Settings still works. |
| Nestie's ordinary pushes, `companion.care` and `companion.thirsty` (same) | At most one a house day and two in seven days, and none on a day `ready`, `vote` or `arrived` went out (`companion_homes.notes_sent`). A thirsty nudge held back may still go on a later evening of the same quiet stretch. | Fewer pushes and feed rows. |

### Row format

- **What** — the exact function, argument or field. Name it so somebody can
  grep for it.
- **Deprecated in** — the app version whose build stopped needing it.
- **Replaced by** — what to use instead, or "nothing" if it is simply gone.
- **Remove when** — the condition, checkable against the census. Not a date.
- **Steps** — what removing it actually involves, written now while it is
  fresh, not in eight months by somebody reconstructing it.

## Notes on what is already here

The row above is what this rule looks like when it is actually load-bearing.
1.9.0 shipped a client that sends `category: null` to `inbox:activity` — a
Swift dictionary written as `["category": value?.rawValue]` puts the key in
with a nil value rather than leaving it out — and Convex rejects null against
`v.optional`. Every unfiltered read of the feed was refused and the panel
showed an error the instant it opened.

The client is fixed in 1.9.1. The tempting response is to leave the validator
strict, since the bug is on the client — but the fix only reaches a phone when
a *build* does, and this deployment serves the build that is on people's phones
right now. So the validator was widened to accept both spellings, which fixed
every installed copy without anybody updating anything, and the narrowing is
recorded above as work to do once nobody needs it.

Two more things are worth knowing about because they are instances of the rule
rather than exceptions to it:

- **`push:registerDevice` takes `appVersion` as optional, and it must stay
  optional.** Every build already on a phone calls this mutation without it.
  Making it required would break notification registration for every device
  that has not updated — which is precisely the class of failure this document
  exists to prevent.
- **`home_activity.category` is a free string, not a union.** Twelve modules
  supply it, and a validator would mean that adding a thirteenth makes the
  *recording* throw. The client decodes it leniently and falls back to `other`.
