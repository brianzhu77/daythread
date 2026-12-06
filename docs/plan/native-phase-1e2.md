# Native app, phase 1e.2 (the Calendar, and a later day without a page): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Calendar tab shows the web's ten days: each day's header, its page's card when the page has written
lines, and for today and later days the to-dos planned or due that day, each with the web's tag; `Earlier`, `Later` and
`Today` move by ten days. A tap on a day's header or card opens that day on the Today tab. A later day with no page is
drawn quiet and asks, in the system's alert, before making its page. On the day screen, a later day with no page (its
page in Trash included) shows under "… hasn't happened yet" and its `Create page` the to-dos due that day and the day's
events, as the web's does. First, the Tasks screen's reading pipeline leaves it for `OffMainReader`, so both screens
read the same way.

**Architecture:** The web moves the Calendar's pure words and rules out of `calendar-screen.tsx` into a new
`src/components/calendar-days.ts` with a composer `calendarDays`, and the day screen's branch choice into
`src/components/day-state.ts`; the fixture script writes the shared cases (`calendar/`, `day-page/states.json`, one new
case of `events/rows.json`) (Task 1, its own pull request). The Tasks screen's reading pipeline becomes
`OffMainReader<Asked, Lists>` and its large-title top `LargeTitleTop.swift`, behaviour unchanged (Task 2). The Core
reads the ten days, a page's preview, the to-dos of a day, the day screen's state and the events rows with no page
(Task 3). The Calendar's row and list are built with no screen (Task 4), their cost is measured against §16.7's bars
(Task 5), then the screen takes the third tab and opens a day on the Today tab (Task 6). The day screen's later day takes
the web's order and its lists (Task 7). The Calendar's prompt and `Create page` join the two (Task 8). The slice is seen
on the simulator by real touches against a seeded server of its own and recorded (Task 9), and he checks it on his data
(Task 10).

**Tech Stack:** As 1e.1: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest. SwiftUI for the strip (as
now), the Calendar row (`CalendarTaskRowView`) and the three controls, each inside a UIKit list cell through
`UIHostingConfiguration` (1e.1's Task 6 form). TypeScript only in Task 1's files and Task 9's seed.

**Spec:** `docs/design/native-phase-1.md` §16 (16.1 to 16.15; D26 to D35, delegated by the user to the controller and
standing as designed), with §15 (slice 1e.1, built; §16 reuses and lifts parts of it), §6 (other days, the tab bar) and
§12 (the strip) behind it. `docs/plan/native-phase-1e1.md`'s Global Constraints, Corrections, "Cost, measured" and
"Decisions made while building" bind here too. Where any of these disagrees with the code, the code wins, and this plan
says so under Corrections.

**Branch:** this plan was written on `claude/native-1e2-plan`, cut from `15907ce8` (main after slice 1e.1, `fee236f8`,
plus the design of slice 1e.2). The slice is built on a branch cut from main once this plan is merged.

**Status (2026-12-06):** Tasks 1 to 9 built; Task 9 saw the slice on the simulator by real touches against a seeded server of its own (3748) and recorded it (`tests/evidence/native-phase-1e2/`); the whole-branch review and its fix wave are done; Task 10 (his data, the hand checks) to come.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its files are the expectations later tasks fail against; it holds no
  red commit; its one Swift edit is a test that would otherwise fail on the new case it cannot read yet); Task 2's proof
  that the lift changes nothing (code moved: the four suites §16.9 names, their sources byte for byte, and their counts
  before and after, stand for the red; `OffMainReader`'s own tests and the top rule's ARE red first, since they name a
  type and a file that do not exist); Task 5 (a measurement); Task 7's first step (a check on the simulator, recorded;
  nothing committed but its record); Task 10 (his checks); and within Task 9 the looks (screenshots a person looks at,
  recorded) and the UI tests (green at once, since Tasks 1 to 8 built what they read: each is seen to fail once against
  the rule it pins turned the other way, a change not committed, as 1e.1's Task 11). **A red commit that does not
  compile is the accepted form of red in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load (Task 7's
  change of day and Task 8's opening of a day go through the day screen's existing `open` and `showDay`, which save his
  words on the day he leaves: nothing of that path changes).
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names are
  the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never imports
  UIKit. **`CalendarTasks`, `CalendarDays`, `PagePreview` and `DayState` hold strings, dates, ids and pages only:
  nothing of UIKit or SwiftUI**, as `DayFacts` and `TaskLists`. `CalendarTaskRowLook` and `CalendarDayLook` (Task 4)
  import no UIKit.
- The server stays the authority. **The only change under `src/` is Task 1's**, and it changes nothing the web shows.
  Task 9's seed is a script in `native/scripts/ui-test.sh` that talks to a local server.
- Nothing predicted is stored as the server's. **The Calendar predicts nothing and starts no action**; `ensure-day` is
  sent by the day screen's `act`, waited for, not through the outbox, as built.
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under, and is not sent under another. The Calendar's prompt checks at the tap the owner it was made under.
- **One action at a time, for the whole app (§15.6, D8)** binds the row actions; the day screen's empty-state buttons
  were never gated by it and stay so (§16.6, Corrections).
- **Nothing on a keystroke's path, and nothing per row or per day when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first; a new reading goes through `TodoIndex`, built once per state, off the main actor.
  The main actor never compares workspaces** (1e.1's ruling, Task 9 there): an ask is keyed by `ReadAt` (two `Int`
  values and an `[Int]`), today, the screen's `Asked` and the owner.
- **`DayGuests.place` parses the shown page at most once per state, and not at all when there is nothing to place (no
  draft, no event of the day). A new guest look must not add a parse.** (A later day's events rows are placed on `[]`.)
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`): UIKit keeps a cell it
  moved off screen, hidden, and `cellForItem` still answers with it.**
- **A jump a third of the way down is made without animation; its keep ends with any scroll that is not its own, a line
  holding the keyboard, its row leaving the list, or another page. Anything new that moves the list's offset goes
  through `setContentOffset(clamped:)`.** (The day page's list: 1e.2 moves no offset of it beyond `showDay`'s existing
  change of day. The Calendar list is not the editor's and has no keep; its offset is moved only by its own top rule.)
- **The Calendar screen works its days out off the main actor, only while it is on screen, and only when the workspace
  drawn, today, the first day shown or the account changed**; a state that changes only the phase, the offline flag or
  the counts brings no reading. **The day screen's indexes are built as today**: no ancestry; `TodoIndex.due(on:)` is
  one append per to-do with a Due date in a loop the index already makes.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test,
  `ui-test.sh`) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`, the lock being the
  directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (ten minutes for a suite, forty for the whole `ui-test.sh`; this Mac has no `timeout`
  command): a failed async XCTest can hang holding the lock. A typing measurement counts only from a run during which
  no other build ran.** The lock's command is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths. **A UI test puts no
  wait, scroll or screenshot before a step that must happen while an alert or a notice shows.**
- **CI's compiler (Xcode 26.6) rejects a constant named after a function its own initialiser calls inside `#require`
  or `XCTUnwrap` (`let fold = try #require(fold(x))`): name the constant differently.** No local constant in a test is
  named after a helper function the same test or its fixtures call, however it is made (`day`, `days`, `row`, `look`,
  `item`, `page`, `copy`, `header`, `card` are fixtures' names in this slice). **It also refuses a detached task that
  takes a value bound by a loop's tuple pattern (`for (name, value) in … { Task.detached { use(value) } }`): bind
  through a function's parameter.**
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`) or the editor's `Screen.wait`, which
  count the main actor's time; never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to
  be on screen with a bounded predicate expectation; it never reads a frame once right after `waitForExistence`. An
  animation runs only in an app-hosted test (`native/Tests`), not in the editor package's hosted window.** **The one
  exception, the suites' existing idiom: `turns()` (`DayScreenFixtures.swift`, a 300 ms sleep) asserts an ABSENCE only,
  and only after a positive wait (`soon` / `eventually` on something that did happen) in the same test; it never waits
  for something to happen.**
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives.** A test that queues
  a command (a tick, a save on leaving the Today tab) and then scripts an answer for something else first scripts and
  waits for the queued call. **Fake sleeps are never numbered by arrival: a test waits for one to be asked before
  causing the next.**
- **A hosted window on CI does not always grow a large title back after a programmatic scroll: a hosted test of the top
  waits for the list to be at or past its top (`contentOffset.y <= -adjustedContentInset.top + 0.5`), never for an inset
  or a bar height to match; the bar's height, expanded again, is read only by a UI test on the simulator.**
- **What UIKit does on screen is MEASURED on the simulator before it is fixed** (an open swipe slides the row's layout
  attributes, not only the cell: an anchor takes its x from the list). A cause read off a screenshot is a guess.
- **A UI test's restore uses the throwing forms (`SeededServer.require`, `requireSoon`) and the seed-changed mark, so a
  restore that does not land stops its class even across a test-runner restart**; Task 9 moves them into
  `native/UITests/Launch.swift`.
- **A test that flips process-wide or device-wide state runs only on request and puts back what it found.**
- **Whatever a task sets on the shared simulator for the whole device (the text size by `xcrun simctl ui <udid>
  content_size`, the appearance, the orientation) is put back (`content_size large`, `appearance light`, portrait) as its
  last step, inside the lock, pass or fail.** A UI test prefers the app's own launch arguments
  (`-UIPreferredContentSizeCategoryName …`) and sets an appearance it needs and puts it back.
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`endTheAppFirstWhenDone`'s pattern). A UI test that
  writes anything leaves the server as it found it and waits for the server to hold it so.**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence, never for "the day
  looks made".**
- **A cost task measures base and head in one sitting, the old fixture on the new code before any fixture change, each
  fixture change alone, and states every variant it measured, not the one that reads best. A cost task that misses a bar
  finds the cause by measurement; the controller decides what follows, and a bar still missed is recorded as missed and
  accepted or not, in the write-up itself.**
- **The Native CI job takes 30 to 55 minutes (limit 70) and stops at its first failing step: a head's later steps are
  unseen until the earlier ones pass. A new push cancels the run in progress.** Push a head only when its own suites
  pass locally; do not push twice in a row to see a later step.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **`Create page` WRITES on the server (`ensure-day`): everything in this plan runs against the
  tests' fake server (`TestServer`) and the seeded local servers only (3748 is the Calendar's); nothing runs against
  production. The writes on his real workspace are his to make (Task 10).**
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name** (Order and independence).
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …` (Task 1's too), English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN (pixels with a clip on and off, or ink present), not only frames the code
  computed (1d.3b's cut title passed every frame assertion).**
- "Today" is the app's today (`AppModel.today`, the workspace's zone), never the device's clock. "Now" is the model's
  clock (`AppModel.now()`), which tests set. The Calendar never moves `model.today` itself: the day screen's timer and
  `RootViewController.sceneBecameActive` call `checkToday`, and the day screen exists from launch.
- Anything that waits and may be cancelled uses `SyncEngine.sleep` (`Task.sleep(nanoseconds:)`), in code and tests. The
  Calendar's reader (`read`) is injected, so tests hold it.
- Every on-screen string is one of §16.13's, verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows; each task adds only its own
  paragraph under the bullet or table row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented. Anything
  at the largest text size, a menu, an alert, and anything translucent is judged on the simulator's real screen, by the
  builder AND described plainly**, not on an offscreen render.
- `SchemaV2` of the local store does not change. Nothing of a list, a day shown or a reading is stored.
- The typing budget: 1e.1's last whole verification read 7.853 and 8.004 ms (300 lines) and 3.438 and 3.456 ms (10
  lines), limits 10.56 and 4.01. The Calendar is a separate screen; the day screen's keystroke path is not touched, but
  its header and strip are (Task 7), so the budget is run once after Task 7, and Task 5 measures the day screen against
  the base after the Core's change.
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed**, and Task 1
  makes the one test-only Swift edit that keeps `EventRowsTests` green with the new case (Corrections).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints):

- **Web:** `npm test`, `npm run typecheck`, `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`.
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]`.
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites passed after …` (Swift
Testing's own line) with no `failed`; for `npm test`, `# fail 0`; for `--check`, exit 0 with no file listed as changed; for the budget,
every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`.

### The strings this slice shows

Each once, with its source (§16.13). The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Where | Words | Source |
|---|---|---|
| The tab (exists) and the screen's large title | `Calendar` | `navigation.tsx:21`, `calendar-screen.tsx:26` |
| The whole screen with no copy | `Loading calendar…` | `calendar-days.ts` (Task 1), `CalendarDays.loading` |
| The three controls (`arrow.left` before, `arrow.right` after) | `Earlier`, `Later`, `Today` | `calendar-screen.tsx:29-39` |
| A day's header | `Dec 5`, ` · Today`, ` · Tomorrow`, ` · Yesterday`, ` · Saturday` | `calendar-days.ts` (`monthDay`, `relativeWord`, `fullWeekday`) |
| A day's header for VoiceOver | `Dec 5, Today, Saturday` | my words (§16.10), from the section's `Dec 5, Saturday` |
| A card's title | `Today`, `Tomorrow`, `Yesterday`, `Mon` … `Sun` | `calendar-days.ts` (`cardTitle`) |
| A card's preview | `Wrote the plan · Called Lu`, cut at 160 with `…` | `pagePreview`, `page-tree.ts:193-197` |
| A card for VoiceOver | `Today, Wrote the plan · Called Lu` | its title, then its preview |
| A past day | `Task history not shown yet.`, `No page for this day · task history not shown yet.` | `calendar-days.ts` (`historyWords`) |
| A row's tag, red when passed | `Due today`, `Due Fri`, `Was due Mon`, `Start tomorrow · Due Sun 12/6`, … (never `Unscheduled`) | `DateTag`, held by `dates/tags.json` |
| A row for VoiceOver | `Buy paint, Due Fri` | the words, then the tag |
| The prompt's title | `Tuesday, Dec 1 hasn't happened yet` | the day screen's sentence (§6), `DayTitle.text` (D29) |
| The prompt's buttons | `Cancel`, `Create page` | `future-day.tsx:63-68` |
| The strip's part on a later day without a page | `Planned or due this day` | `future-day.tsx:113` (copied with its source; no case) |
| The label row before a later day's events rows (exists) | `Events` | the web's section heading, `future-day.tsx:130` |
| The day screen's later day (exist) | `<day> hasn't happened yet`, `Create page`, `Couldn't create a page · try again` | §6 |
| Kept | every string of 1c's, 1d's, 1d.3a's, 1d.3b's and 1e.1's tables, unchanged | |

## Corrections to the spec made by this plan

- **The first native task is Task 2** (§16.11 numbers the lift "(1)"): Task 1 is the web's pull request, as the brief
  orders. §16.11's nine native tasks are ten here: the Calendar's prompt and `Create page` (Task 8) are a task apart from
  the screen (Task 6), because the prompt's `Create page` calls the day screen's `createPage(on:)`, which Task 7 builds.
- **`DayContent` is in `DaythreadUI`, not the Core** (`native/Packages/DaythreadUI/Sources/DaythreadUI/DayContent.swift`;
  the brief lists it with the Core's files). The hosted test target (`native/Tests`) reads no fixture file (no test
  there opens `fixtures/core/`; they restate cases), so §16.6's `DayContentTests.the_days_state_is_the_webs` against
  `day-page/states.json` cannot be written there as designed. **The web's `dayScreenState` becomes the Core's
  `DayState.of(_:today:in:)`** (`page`, `future`, `trash`, `make`, Task 3), pinned by the Core's
  `DayStateTests.the_days_state_is_the_webs` against the file, and `DayContent.content` maps it (Task 7: `make` is
  `.askingForToday` for today and `.noPage` for an earlier day, §6's recorded difference). The hosted
  `DayContentTests` gains `a_later_day_whose_page_is_in_trash_has_not_happened` as designed.
- **`EventRowsTests.rows_are_the_webs` requires every case's `pageId` to be a string**
  (`EventRowsTests.swift:14`, `#require(entry["pageId"]?.stringValue …)`), so the web pull request's new case
  `a-later-day-without-a-page` (its `pageId` `null`) would break the Core's `swift test` and CI. Task 1 makes one
  test-only edit: a case whose `pageId` is null is skipped there with a comment naming Task 3's test, which reads it
  (`EventRowsTests.rows_of_a_later_day_without_a_page_are_the_webs`). Task 3 replaces the skip with a call to that test's
  reading, so no case is left unread.
- **`events/rows.json` is `{ times, cases }`** (`export-core-fixtures.ts:1300`), not an array of cases: the new case
  goes into `cases`.
- **`DayWords.monthDay` exists, private** (`DayWords.swift:41`): made public, unchanged; `fullWeekday` is new.
- **`CalendarTasks.rows` takes no workspace** (§16.7: `rows(on:in:index:today:)`): every value it reads (`task(_:)`,
  `plannedOn`, `dayPageId(on:)`, `planRows(onPage:)`, `due(on:)`) is the index's, and a parameter it never reads would
  invite a search. `CalendarDays.of` keeps its workspace: it takes the page for the preview by `dayPagePosition(on:)`.
- **The tab bar hands the Calendar its two closures as settable properties** (`onOpenDay`, `onCreatePage`), set after
  `super.init` (§16.5: "two closures"): they name the tab bar (`[weak self]`), which `init` cannot capture before
  `super.init`, and the Calendar screen is made before it, as `tasksScreen` is.
- **Task 9's seed writes today's page through the server's `save-editor`** (the 3747 seed's `save`), not "set
  directly, as the script's `setDocument` does" (§16.11): `setDocument` is `scripts/export-core-fixtures.ts`'s, which
  writes `h.ws` in memory; the seed talks to a running server only. The to-dos are made by `add-task` first, then one
  `save` writes the page's blocks in the stated order around their rows.
- **§16.11's order of today's blocks on 3748** (`Plan`, the plan row, then the `Dentist` chip line) would put the
  event under `Plan`, so its place would read `· Plan`, not the `· Notes` its test expects (`event-words.ts:59-63`, the
  nearest top-level heading above the line). The coordinator's ruling: the `Dentist` paragraph goes under `Notes`, after
  `Wrote the plan` and `Called Lu` (the card still reads those two), then `Plan` and its row (Task 9).
- **`ui-test.sh` runs five servers and two proxies on seven ports, 3741 to 3747** (`:130-134`, `:148-149`): 3748 is the
  eighth port and the sixth server; Task 9 updates the header's counts by one server and one port.
- **The day screen's events rows lead with an all-day event** (`TodoIndex.events(on:)`, `DayEvent.swift:39-44`: no
  time sorts first; the web's `dayEvents` the same): every expectation of a later day's rows lists `All day` first.
- **The web's `dayPage` is not exported** (`workspace.ts:86`): `dayScreenState` reads `getDayView(workspace,
  date).page`, the same rule, rather than exporting it.
- **`TasksUITests`' restore helpers include `taskId(_:)` and `state(of:)`** (`TasksUITests.swift:690-741`): these stay
  in the Tasks file (they read Tasks' to-dos); only `require`, `requireSoon`, `markSeedChanged`, `seedChangedMark`,
  `RestoreFailed` and `SeedChanged` move (§16.11). The class's static `seedChangedBy` stays in each class (one per
  class, so a Calendar failure does not stop Tasks).
- **The Calendar screen's `Asked` is the first day shown (`from ?? model.today`), a `LocalDate`**; today is in the
  reader's key besides, so a midnight with `from` nil asks once, by both.
- **After the pre-flight scan of `7cd8a561` (the coordinator, 2026-12-05)**, each checked in the code before the text
  changed:
  - `TasksAsked` is internal, not private: the internal `ReadAt` typealias and `reader` name it (Task 2).
  - `CalendarDays.none` is the Core's public empty value: the UI cannot call a Core type's memberwise init, and `of` on
    an empty workspace still gives ten days (Tasks 3, 6).
  - Without ancestry `CalendarTasks.rows` gives every open, non-blank to-do due that day, a to-do planned there too
    included; Task 3's test states the exact words per day.
  - The script's `para` takes content items (`tests/v2-helpers.ts:34`); a bare string reads as no words
    (`editor-document.ts:47-48`). Every `para(` here is `para(id, text(…))`.
  - `taskRow` and `idOf` are local to the `tasks/` block (`export-core-fixtures.ts:1544-1547`): lifted to the top,
    unchanged. `setAside`, `datesOf` and `errands` are top-level already (`:984-988`).
  - Task 7's sizing check runs as a scratch UI test through `ui-test.sh` against 3743 and a scratch hosted test with the
    fake server refusing (the coordinator's ruling), never `--serve`.
  - `Planned or due this day` carries the header trait (§16.10), pinned by a test that runs only on request, as
    `TasksVoiceOverTests` (a hosted SwiftUI view hands the default suite no element).
  - §16.11's "compared as drawn pixels" at the accessibility sizes is a hosted test of Task 4, not screenshots alone.
  - The Calendar's count of tomorrow's rows on the cost fixture is measured, then pinned: `Upcoming`'s 2,910 holds
    to-dos that only start there.
  - `Words.monthDay` adds a year across New Year (`Launch.swift:447-450`): Task 9 adds year-free helpers.
- A correction found while building is written here with its reason before the code that follows it.

## Questions the plan raised (decided; the controller may overrule any)

Each names the option taken, the other, and what it costs if wrong.

1. **`DayState` in the Core** (Corrections). The other: the hosted `DayContentTests` reads `day-page/states.json` from
   the host's checkout by `#filePath` (the simulator can read the Mac's files; no test in `native/Tests` does it yet, and
   CI's layout would have to hold). If wrong: one small enum more; `DayContent.content` is a switch over it.
2. **Ten tasks** (the brief expects 8 to 11): the prompt and `Create page` (Task 8) apart from the screen (Task 6), so
   the list, reading and tab can be approved while the prompt is rejected, and the reverse; and after Task 7, whose
   `createPage(on:)` it calls. If wrong: one more task boundary.
3. **`OffMainReader`'s own tests are red first** (a new type; the brief's "behaviour unchanged" is proved by the four
   suites, unchanged). The other: write them after the lift and see each fail against its rule turned. If wrong: none;
   the red is the stronger form.
4. **`CalendarTasks.rows` takes no workspace** (Corrections). If wrong: one parameter.
5. **The tab bar's closures are settable properties** (Corrections). The other: an init taking closures that call a
   weak box. If wrong: two properties.
6. **The three controls are one SwiftUI view (`CalendarControlsView`) in a hosted cell**, read by tests through a value
   (`CalendarList.Controls`: `showsToday`, `canGoEarlier`, `canGoLater`) and the screen's `earlier()`, `later()`,
   `backToToday()`, since a hosted SwiftUI view hands a unit test no element (1e.1, Task 7); the buttons themselves are
   tapped by Task 9's UI tests. The other: UIKit `UIButton`s in a stack. If wrong: a UIKit view of three buttons; the
   tests read the same value.
7. **A header's look is a value (`CalendarDayLook.header(of:)`: its parts, each with its words, ink and weight)**, so
   the attributed text's runs are pinned without a window; the cell builds the attributed string from it. If wrong: a
   value more.
8. **`CalendarList.apply` redraws every item of a day whose `Day` changed, and every header on another today** (§16.9's
   rule, kept although a `Day` read for another today already differs wherever its words do). If wrong: ten headers
   reconfigured more at midnight.
9. **The alert is the Calendar screen's** (`presentPrompt(for:)`), made under the owner shown; `Create page` checks it
   at the tap; an account change dismisses a shown alert (the screen's `accountChanged`). If wrong: one guard.
10. **Opening a day is not an action**: a header or card opens its day while a row action is out elsewhere (the day
    screen's own chevrons and picker are not gated either). If wrong: one guard on `model.actionIsOut`.
11. **`createPage(on:)` decides from `DayContent.content` computed at the call and `running == nil`** (§16.6); for
    anything else the day is only opened, nothing said. If wrong: a word said where nothing is now.
12. **The prompt in the header is a second `UIContentUnavailableView` (`promptView`), configured from `emptyState`**;
    `emptyView` stays the background's, so every test reading `emptyView` for `.noPage` and `.inTrash` is unchanged. If
    wrong: one view.
13. **`DayFactsModel.show(laterDay:)`**, taking `[CalendarTasks.Row]` when it differs, as `show(_ facts:)`. If wrong:
    one setter.
14. **Task 7's first step is the sizing check on the simulator, on a scratch commit not merged**; its outcome selects
    the header form or §16.8's fallback for every later step, and Task 7's tests are written against
    `DayViewController.laterDayPromptView` (whichever form holds it), so they hold for both (Task 7).
15. **The Calendar's hosted fixtures are a world of their own** (`CalendarFixtures`, Thursday 2026-11-26, written as
    JSON), not `TasksFixtures`' (whose pages hold no written lines). If wrong: a second world.
16. **Task 9's later-day screen is reached by the day picker** (the title's calendar on the Today tab, T+3), so no page
    is made to see it; `Create page` is tested on T+5 alone. If wrong: one more restore.
17. **The surrogate pair split at unit 159: the app drops the half** (§16.7's recorded difference). If wrong: one unit
    more in a preview no one reads at that length.
18. **The Calendar's measurement lives in `TypingFeelTests.swift`** beside Tasks' (its builders are `private static`).
    If wrong: a longer file.
19. **`endTheAppFirstWhenDone` and `restoreWhenDone` are copied into `CalendarUITests`, not moved** (the coordinator
    preferred moving): `restoreWhenDone` writes its class's own `seedChangedBy` (`TasksUITests.swift:625`), and an
    `XCTestCase` extension of that name would collide with Morning's and Draft's private copies (`MorningUITests.swift:
    608`, `DraftUITests.swift:1260`). If wrong: about twenty lines held twice; moving them would mean renaming three
    classes' copies.
20. **`CalendarDays.none`** (a static value) rather than a public init. If wrong: one initialiser.

**Of §16.15's decisions, those a person would notice** (D30, D32, D29, D33, D31, D28, D27, D26, D34, D35) stand as
designed; Task 10 lists them as rulings he may overrule, with Questions 9, 10, 11 and 16 above.

**Where §16 and the code as built cannot both be satisfied, flagged:**

- §16.6 `DayContentTests.the_days_state_is_the_webs` against a shared file: the hosted target reads none (Corrections;
  Question 1).
- §16.7 "`events/rows.json` gains … the Swift test reads a null `pageId` as nil": the existing test `#require`s a string
  and fails on the new case the moment the web pull request lands (Corrections; Task 1's test-only edit).
- §16.11 "its document set directly (as the script's `setDocument` does)" for the 3748 seed: no such path to a running
  server (Corrections).
- §16.5 "the tab bar hands the Calendar two closures" at its making: the closures cannot name the tab bar before its
  `super.init` (Corrections).

## Review Focus

1. **The lift is behaviour unchanged**: the four suites' sources and `TasksFixtures.swift` byte for byte, their counts
   before and after; the reader's single flight, owner check and window gate. Task 2 (`git diff --stat` of those five
   files empty; `OffMainReaderTests`).
2. **The readings against the web**: plan rows in document order, once, open, not blank, set aside listed; then due ones
   in workspace order; the preview's depth-first walk, `[[` link as nothing, the 160-unit cut; the empty trash stamp; a
   later day whose page is in Trash. Task 3 (`the_calendar_days_are_the_webs`, `the_preview_is_the_webs`,
   `the_days_state_is_the_webs`, `due_is_the_webs_second_part`).
3. **What he sees before the first reading and across an account change**: the title alone; no day of another account's.
   Task 6 (`before_the_first_reading_the_title_shows_alone`, `an_account_change_holds_no_day_of_the_last_account`).
4. **Opening a day and `Create page`**: the Today tab selected, the day drawn as the tab appears; `ensure-day` sent once
   and only for a later day still without a page. Tasks 6, 7, 8 (`a_header_opens_its_day_on_the_today_tab`,
   `create_page_on_decides_from_the_content_then`, `create_page_shows_the_day_and_sends_ensure_day_once`).
5. **The day screen's later day**: the prompt in the header above the strip, `Planned or due this day`, the events rows
   with no page; nothing of these on any other content; the web's order for a later page in Trash. Task 7.

---

### Task 1: The web: the Calendar's words and rules in `calendar-days.ts`, the day's state in `day-state.ts`, as shared cases

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Create: `src/components/calendar-days.ts`, `src/components/day-state.ts`, `tests/calendar-days.test.ts`,
  `tests/day-state.test.ts`
- Modify: `src/components/calendar-screen.tsx` (imports the pieces; `DAYS_SHOWN`, the header's words, the card's title,
  `preview`, the history sentences and the loading words move out), `src/components/day-screen.tsx` (its branch choice
  calls `dayScreenState`), `scripts/export-core-fixtures.ts` (a `calendar/` area after `tasks/`; `day-page/states.json`
  in the day page's area; one case in `events/rows.json`'s; README lines)
- Create (generated): `fixtures/core/calendar/{days,preview,words}.json`, `fixtures/core/day-page/states.json`;
  regenerated: `fixtures/core/events/rows.json`, `fixtures/core/README.md`
- Modify (test only, Swift): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/EventRowsTests.swift` (Corrections)

**Interfaces** (no React; imports carry their `.ts` extension, as every pure module the script and `node --test` reach
does: `./dates.ts`, `../domain/workspace.ts`, `../domain/page-tree.ts`, `import type` for `../domain/types.ts`; no
`.tsx` file is imported):

```ts
// src/components/calendar-days.ts
export const DAYS_SHOWN = 10
export const loadingWords = 'Loading calendar…'
/** `Dec 5`: toLocaleDateString('en-US', { month: 'short', day: 'numeric' }) of the date, as calendar-screen.tsx:53. */
export function monthDay(date: LocalDate): string
/** `Saturday`: toLocaleDateString('en-US', { weekday: 'long' }), as :54. */
export function fullWeekday(date: LocalDate): string
/** 'Today' | 'Tomorrow' | 'Yesterday' | null against today, as :52. */
export function relativeWord(date: LocalDate, today: LocalDate): 'Today' | 'Tomorrow' | 'Yesterday' | null
/** The card's title: the relative word, else `weekday(date)` (`Mon`), as :77. */
export function cardTitle(date: LocalDate, today: LocalDate): string
/** pagePreview(page, 2, 160), as :100-102. */
export function cardPreview(page: Page): string
/** A past day's sentence by whether it has a live page, as :83. */
export function historyWords(hasPage: boolean): string
export interface CalendarRow { taskId: string; words: string; tag: string | null; passed: boolean }
export interface CalendarDay {
  date: LocalDate; monthDay: string; relative: 'Today' | 'Tomorrow' | 'Yesterday' | null; weekday: string
  unopened: boolean; card: { title: string; preview: string } | null; history: string | null; rows: CalendarRow[]
}
/** The ten days from `from` as the screen draws them: the live page by :42's rule; `unopened` date > today && !page;
 *  the card when the page is live and its preview not empty; `history` for a past day; for today and later days
 *  `getCalendarTasks`, each row's tag `taskDateTag(task, today, today, plannedOn(workspace, task.id)) || null` and
 *  `passed` `deadlinePassed(task, today)` (DateTag's own reading, date-tag.tsx:9-11). */
export function calendarDays(workspace: Workspace, from: LocalDate, today: LocalDate): CalendarDay[]

// src/components/day-state.ts
export type DayScreenState = 'page' | 'future' | 'trash' | 'make'
/** DayScreen's branch choice (day-screen.tsx:51-86), in its order: a live page (`getDayView(workspace, date).page`, which is
 *  the non-exported `dayPage`'s rule, `workspace.ts:86`, 1952-1953; `dayPage` is not exported), else a day after today
 *  (future), else a page of the date in Trash (trash), else make. */
export function dayScreenState(workspace: Workspace, date: LocalDate, today: LocalDate): DayScreenState
```

  `calendar-screen.tsx` then reads `DAYS_SHOWN`, `loadingWords`, `monthDay`, `fullWeekday`, `relativeWord`,
  `cardTitle`, `cardPreview` and `historyWords`; its JSX is otherwise unchanged (the `is-today` class still tests
  `date === today`). `day-screen.tsx` computes `const state = workspace ? dayScreenState(workspace, date, today) :
  null` after its hooks and branches on it where it tested `isFuture && !page` and `trashed`; the loading line, the
  effect that asks for today's page and every element drawn stay exactly as they are.

**The cases** (each value computed by the web's functions; the script asserts each case's chosen values against a
literal, as the other areas do; today `TODAY`, Thursday 2026-11-26; worlds built with `harness()` and the server's own
commands, except where no command reaches a state, written into `h.ws` directly by `setDocument` (`:593`), `aTask`
(`:486`) and `h.ws.pages` as the `tasks/` area does):

- **`calendar/days.json`**: `[{ name, workspace, from, today, days }]` from `calendarDays`, each `days` entry as
  `CalendarDay` above. The world `calendarWorld()`, made in this order:
  (1) `h.day('2026-11-25')`, its document set to `[para('y1', text('Wrote the notes'))]`;
  (2) `h.day(TODAY)`, then a save of today's page holding plan rows (`todo`) of `Pack the bag` with `Buy sunscreen`
  nested, `Call the bank`, `Finish the report`, a row with no words and a row of two spaces; `set-task-dates` due today
  on `Call the bank`; `task-status` done on `Finish the report`; `Water the ferns` made as `tasksWorld()` makes it
  (`export-core-fixtures.ts:1569-1572`: `add-task` planned today, the top-level `setAside`, then a plan row of it saved
  onto today's page by `taskRow`); `taskRow` and `idOf` are local to the `tasks/` block (`:1544-1547`), so the builder
  lifts both to the script's top level, unchanged, and `--check` proves no existing file's bytes move (`setAside`,
  `datesOf`, `errands` are top-level already, `:984-988`); a second plan row of
  `Pack the bag` saved at the page's end; then today's document rewritten by `setDocument` so it reads, in order: the
  heading `Notes`, the paragraphs `Wrote the plan` and `Called Lu`, the heading `Plan`, then every to-do row it held, in
  the order it held them;
  (3) by hand (`aTask`, `createdOn` `2026-11-01`, in this order after the saved ones): `Pay the rent` (due TODAY),
  `File the taxes` (status `done`, due TODAY), `Pay the gas` (due 2026-11-27), `Water the plants` (due 2026-11-30);
  (4) `h.day('2026-11-27')`, a save of plan rows `Book the flights` and `Renew the passport`; `set-task-dates` due
  2026-11-25 on `Renew the passport`;
  (5) `h.day('2026-11-28')`, a save of a plan row of `File the form`, made with `set-task-dates` due 2026-11-27 on it
  (it is due on 11-27 and planned on 11-28);
  (6) `h.day('2026-11-29')`, its document set to `[heading('h9', 'Ideas')]`;
  (7) `h.day('2026-12-01')`, then `delete-page` of it;
  (8) a page of 2026-12-02 pushed by hand: `{ id: 'day:2026-12-02', type: 'daily', date: '2026-12-02', title: '',
  trashedAt: '', document: JSON.stringify([para('e1', text('Empty stamp'))]) }`. Every `para(` in this
  task takes content items, `text(…)` and `chip(…)`, as every existing call does (`export-core-fixtures.ts:74,92`): a bare
  string is read as no words by `inlineText` (`editor-document.ts:47-48`; `InlineText.swift:10` alike).
  Cases:
  - `from-today` (from TODAY): ten days 11-26 to 12-05.
    11-26: `Nov 26`, `Today`, `Thursday`, not unopened, card `{ Today, Wrote the plan · Called Lu }`, history null,
    rows `Pack the bag` (tag null), `Buy sunscreen` (null), `Call the bank` (`Due today`), `Water the ferns` (null),
    `Pay the rent` (`Due today`); `Finish the report`, `File the taxes`, the blank rows and the second row of `Pack the
    bag` absent; `Call the bank` once.
    11-27: `Nov 27`, `Tomorrow`, `Friday`, card `{ Tomorrow, Book the flights · Renew the passport }`, rows `Book the
    flights` (null), `Renew the passport` (`Was due Wed`, passed true), `Pay the gas` (`Due tomorrow`), `File the form`
    (`Due tomorrow`) in that order (the due part in workspace order: `Pay the gas` was made before `File the form`; the
    script asserts the order it finds and the builder writes the literal the web gives).
    11-28: `Saturday`, card `{ Sat, File the form }`, rows `File the form` (`Due tomorrow`).
    11-29: card null (headings only), not unopened, rows [].
    11-30: unopened, card null, rows `Water the plants` (`Due Mon`).
    12-01: unopened (its page in Trash), rows [].
    12-02: not unopened (an empty stamp is live), card `{ Wed, Empty stamp }`.
    12-03 to 12-05: unopened, rows [].
  - `from-yesterday` (from 11-25): the first day `Nov 25`, `Yesterday`, `Wednesday`, card `{ Yesterday, Wrote the
    notes }`, history `Task history not shown yet.`, rows [].
  - `from-ten-days-back` (from 11-16): 11-16 to 11-24 history `No page for this day · task history not shown yet.`,
    11-25 as above; no day unopened.
  - `from-ten-days-on` (from 12-06): every day unopened, card null, history null, rows [].
  - `a-year-boundary` (from 2026-12-28): `Dec 31` `Thursday`, then `Jan 1` `Friday` (2027-01-01) … `Jan 6`.
  `expect('calendar/days: the cases', cases.length, 5)`.
- **`calendar/preview.json`**: `[{ name, page, lines, max, preview, app? }]` from `pagePreview`, each page a `daily` page
  of TODAY (unless said) whose document is written by hand: `headings-and-a-card-left-out` (heading, page card,
  paragraph `One`: `One`); `a-to-do-rows-words-count` (a plan row `Buy paint`, a paragraph `Two`: `Buy paint · Two`);
  `depth-first` (paragraph `A` with bullet `B` nested, paragraph `C`: `A · B`); `a-link-reads-as-nothing` (a paragraph
  holding only a `[[` page reference, then `After`: `After`); `a-chip-of-the-pages-year-and-of-another` (a paragraph with
  a chip of 2026-11-20 15:00 and one of 2027-01-02: the web's words, asserted to contain `@Nov 20 3pm`); `a-links-words`
  (a paragraph whose content is a link with text `Read this`: `Read this`); `runs-of-space` (`a  b\tc d` written
  with the characters themselves: `a b c d`); `empty-and-whitespace-lines` (an empty paragraph, one of three spaces,
  then `X`: `X`); `three-written-lines` (`1`, `2`, `3`: `1 · 2`); `exactly-160` (one paragraph of 160 `a`: not cut);
  `161` (161 `a`: 159 `a` and `…`); `a-surrogate-pair-at-159` (158 `a` then `😀` then `b`: the web's string as computed,
  and `app` the same less its lone high surrogate: 158 `a` and `…`); `a-document-that-does-not-parse` (document
  `not json`: `""`); `lines-1-max-120` (`pagePreview(p)` with its defaults: `lines` 2 and `max` 120 written into the
  case). `lines` and `max` are 2 and 160 unless said. `expect('calendar/preview: the cases', cases.length, 14)`.
- **`calendar/words.json`**: `{ daysShown, loading, history: { withPage, withoutPage }, cards: [[date, today, title]],
  headers: [[date, monthDay, fullWeekday]] }`: `cards` for every date 2026-11-23 to 2026-11-29 against TODAY (`Mon`,
  `Tue`, `Yesterday`, `Today`, `Tomorrow`, `Sat`, `Sun`); `headers` for the same seven dates and 2026-12-31, 2027-01-01,
  2028-02-29.
- **`day-page/states.json`**: `[{ name, workspace, date, today, state }]` from `dayScreenState`: `a-live-page` (page);
  `none-later` (future); `none-earlier` (make); `none-today` (make); `in-trash-earlier` (trash); `in-trash-today`
  (trash); `in-trash-later` (future); `a-later-page-in-trash-with-a-new-live-one` (page). Built as `cases.json`'s are
  (`ensure-day`, `delete-page` with `at`). The script throws if any case's workspace holds a page whose `trashedAt` is
  `""` (the recorded divergence of the two live-page rules, §16.14). `expect('day-page/states: the cases', cases.length,
  8)`.
- **`events/rows.json`** gains, in `cases`, `a-later-day-without-a-page`: `rowsWorld()`, a chip `@2026-11-29 10:00`
  with the words `Dentist` on today's page under a heading `Notes`, and one `@2026-11-29` (all day) on a document page
  `Trip notes`; `pageId` `null`, `day` `2026-11-29`; `rows` every event of the day (`dayEvents(ws, day)`, none
  filtered, in `dayEvents`' order: no time first, so the all-day `Trip notes` event leads, as the existing case "all-day
  and timed, in the day's order" has it, `:1255`; `TodoIndex.events(on:)`, `DayEvent.swift:39-44`, the same) with
  `place` `backLabel(ws, null, line)`: first `All day` / `Trip notes` (tap null), then `10:00 AM` / `Dentist` / `Thu,
  Nov 26 · Notes` (a tap on today's line), `here` false; `anchor` `{ afterId: null, labelled: true }`. The script asserts
  the two places and that no place reads `in …` or `on this page`.
- The README gains the `calendar/` lines and `day-page/states.json`'s shape.

- [ ] **Step 1:** `tests/calendar-days.test.ts`: `monthDay('2026-12-05')` `Dec 5`; `fullWeekday('2026-12-05')`
  `Saturday`; `relativeWord` for yesterday, today, tomorrow and two days on (null); `cardTitle('2026-11-23', TODAY)`
  `Mon`; `historyWords(true)` and `(false)` the two sentences; `calendarDays` on a small world: ten days; a later day
  with no page unopened; a past day with history and no rows; today's plan rows then due rows, a done one absent.
  `tests/day-state.test.ts`: the eight states on small worlds. Each `calendarDays` day agrees with what
  `CalendarScreen` computes inline (`getCalendarTasks`, `pagePreview(page, 2, 160)`).
- [ ] **Step 2:** Move the pieces; `calendar-screen.tsx` and `day-screen.tsx` call them. `npm test`, `npm run
  typecheck`. Expected: all pass, every existing test unchanged.
- [ ] **Step 3:** The fixture areas. `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`, `npm test`, `npm
  run typecheck`. Expected: all pass; `git status --short -uall fixtures/` prints exactly six lines: `??
  fixtures/core/calendar/days.json`, `?? fixtures/core/calendar/preview.json`, `?? fixtures/core/calendar/words.json`,
  `?? fixtures/core/day-page/states.json`, ` M fixtures/core/events/rows.json`, ` M fixtures/core/README.md` (without
  `-uall` the new `calendar/` directory is one line); every other fixture file unchanged, which `--check` also proves
  after `taskRow` and `idOf` are lifted.
- [ ] **Step 4:** The Core's `swift test`. Expected first: `EventRowsTests.rows_are_the_webs` fails on
  `a-later-day-without-a-page` (`pageId`). Then the edit: in that loop, before line 14, `guard entry["pageId"]?
  .stringValue != nil else { continue }` with the comment `// A later day without a page (pageId null): read by
  rows_of_a_later_day_without_a_page_are_the_webs (slice 1e.2, Task 3).` Expected: `Test run with N tests in M suites passed
  after …`, none failed, N the count before (no test added).
- [ ] **Step 5: Look**: the web's phone layout, a dev server from this checkout started as `ui-test.sh`'s `start` does
  (`env -u DAYTHREAD_AUTH -u OPENROUTER_API_KEY -u OPENROUTER_MODEL -u OPENROUTER_BASE_URL DAYTHREAD_AUTH=off
  DAYTHREAD_STORAGE=sqlite DAYTHREAD_SQLITE_PATH=<scratchpad>/look/workspace.sqlite
  DAYTHREAD_LOCAL_DATA_PATH=<scratchpad>/look/empty.json node node_modules/vite/bin/vite.js --host 127.0.0.1 --port 3761
  --strictPort`, never 3000), at a phone's width: `/calendar` (headers, a card, a quiet later day, its prompt, `Earlier`,
  `Later`, `Today`), `Loading calendar…` on a cold load, a later day's `/day/$date`, as before. Report it in the pull
  request.
- [ ] **Step 6: Commit** `feat(native): the Calendar's words and rules in calendar-days.ts and the day's state, with
  their shared cases`.

### Task 2: UI: `OffMainReader` lifted from the Tasks screen, and the large title's top moved (behaviour unchanged)

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/OffMainReader.swift`,
  `…/DaythreadUI/LargeTitleTop.swift`, `native/Tests/OffMainReaderTests.swift`, `native/Tests/LargeTitleTopTests.swift`
- Modify: `…/DaythreadUI/TasksViewController.swift` (the pipeline out; forwards in)
- Not modified (byte for byte): `native/Tests/TasksScreenTests.swift`, `TasksActionTests.swift`, `TasksListTests.swift`,
  `DraftAskTests.swift`, `TasksFixtures.swift`; `TasksViewController+Actions.swift` (it reads `shown`, `appliedOwner`,
  `readAtNow` and `inWindow` through the forwards)

**Interfaces:**
- Consumes: `AppModel.state` (`published`, `owner`, `workspace`), `AppModel.workspace`, `AppModel.replayedRecords`,
  `AppModel.today`; `TodoIndex`.
- Produces: `OffMainReader<Asked, Lists>` exactly as §16.9 gives it (its full interface is there and is not repeated:
  `ReadAt`, `ReadFrom`, `Shown`, `Read`, `init(model:read:applied:needsUpdate:)`, `inWindow`, `shown`, `appliedOwner`,
  `readingsStarted`, `readingsApplied`, `updatesOffWindow`, `readAtNow`, `appeared()`, `disappeared()`,
  `admitsUpdate()`, `ask(_:)`, `accountChanged()`), with the bodies `TasksViewController.swift:27-68, 117-137,
  199-301, 402-414` hold today, moved: the private `AskKey` (`readAt`, `today`, `asked`, `owner`), `Reading`
  (`unchanged`, `read`), the `@concurrent private nonisolated static func work(_:previous:shown:read:)`, `lastAsked`,
  `readingOut`, `askWaiting`, `lastIndex` (index, owner), `returned(_:of:at:owner:)`. `ask(_:)` builds the key with
  `readAtNow`, `model.today`, `asked` and the owner (`model.state.workspace == nil ? nil : model.state.owner`) and
  returns when it equals the last asked; `returned` for `.read` records `shown`, `appliedOwner`, `readingsApplied += 1`,
  then calls `applied(lists, owner)`; for `.unchanged` it moves `shown` to the new `from` and `readAt` and reports
  nothing; a result under an owner the state no longer shows forgets the last ask and calls `needsUpdate()`.

```swift
// LargeTitleTop.swift (internal)
extension UIViewController {
  /// The scroll view's top with the large title expanded, read now and remembered nowhere: the inset as it is plus what
  /// the navigation bar would grow by (exactly `TasksViewController.topInset`'s body today).
  func largeTitleTop(of scrollView: UIScrollView) -> CGFloat
  func scrollToLargeTitleTop(_ scrollView: UIScrollView, animated: Bool)
}

// TasksViewController keeps, with the same names and types:
//   struct TasksAsked: Equatable, Sendable { let view: TaskLists.View; let held: Set<String> }   (internal: the
//     internal `ReadAt` and `reader` name it, and `TasksActionTests.swift:518,543` read `shown?.readAt`, `readAtNow`)
//   typealias ReadAt = OffMainReader<TasksAsked, TaskLists>.ReadAt
//   struct ReadFrom: Equatable, Sendable { workspace; view; today; held }          (unchanged fields)
//   typealias Read (five arguments) and readOffMain(_:_:_:_:_:)                      (unchanged, :16-25)
//   private(set) lazy var reader: OffMainReader<TasksAsked, TaskLists>
//   var inWindow: Bool { reader.inWindow }, readingsStarted, readingsApplied, updatesOffWindow, readAtNow,
//   appliedOwner, and `shown: (from: ReadFrom, readAt: ReadAt, index: TodoIndex)?` made from `reader.shown`
//   private var topInset: CGFloat { largeTitleTop(of: list.collectionView) }
//   private func toTop(animated: Bool) { scrollToLargeTitleTop(list.collectionView, animated: animated) }
```

  `TasksViewController`'s `reader` adapts its five-argument `read` inside: `{ from, previous in await read(
  from.workspace, previous, from.asked.view, from.today, from.asked.held) }`; its `applied` does what `returned` does
  after its checks today (the kept `Blocked by` lines, `list.apply`, `drawState`, the list unhidden); `needsUpdate` is
  `setNeedsUpdateProperties()`. `updateProperties` starts with `guard reader.admitsUpdate() else { return }` and ends
  with `reader.ask(TasksAsked(view: selectedView, held: Set(held.keys)))`; `viewIsAppearing` calls `reader.appeared()`,
  `viewDidDisappear` `reader.disappeared()`; `accountChanged()` keeps its own part (holds, `keptBlocked`,
  `selectedView`, the empty list, the notice, the top) and calls `reader.accountChanged()`. The hiding rule reads
  `reader.appliedOwner`.

- [ ] **Step 1: Counts before.** Run `TasksScreenTests`, `TasksActionTests`, `TasksListTests`, `DraftAskTests` and the
  app's unit tests in full; write the counts (21, 34, 27 and 30 `@Test` at `15907ce8`, and 655 in 49 suites at
  `33e20819`; the builder writes what runs) under "Decisions made while building", "Task 2".
- [ ] **Step 2: Write the failing tests.**
  - `OffMainReaderTests` (hosted, `@MainActor`; a `Harness` over `TasksFixtures.workspace()`, clock at Thursday noon; a
    reader of `Asked = LocalDate`, `Lists = Int`, whose `read` is an actor of this suite, `CountedGate`, modelled on
    `TasksScreenTests`' `actor ReadGate` (`TasksScreenTests.swift:25-49`): each call waits on its `Waits` and is let go
    by the test (`waits.release(index)` once `waits.requested.count` shows it was asked, or `releaseAll()`); it counts
    its calls, records `previous != nil` per call, and answers `(TodoIndex(from.workspace), calls so far)`; `applied`
    appends `Applied(lists:owner:)`, a small `Equatable` struct of the suite (tuples are not `Equatable`); `needsUpdate`
    counts):
    - `nothing_is_read_before_it_appears`: `ask(today)`: `readingsStarted == 0`; `appeared()`, `ask(today)`: 1.
    - `an_older_reading_is_never_applied_over_a_newer`: appeared; `ask(d1)`, `ask(d2)` while the first is out:
      `readingsStarted == 1`; the first released: `readingsStarted == 2`, nothing applied; the second released: soon
      `applied == [Applied(lists: 2, owner: "one")]`, `readingsApplied == 1`.
    - `the_same_ask_reads_nothing`: applied once; `ask(d1)` again at the same state: `readingsStarted` unchanged.
    - `a_state_with_the_same_workspace_reports_nothing`: applied; a state that changes only `offline`, made as
      `TasksScreenTests.a_state_with_the_same_workspace_applies_no_lists` (`:148`) makes it (`await h.model.refresh()`
      with no answer scripted, then `soon { h.model.state.offline }`), `ask(d1)`: soon
      `readingsStarted` one more (the key holds the published number), the test reader not called (the step off the
      main actor found `from == shown.from`), `applied.count` unchanged, `shown?.readAt == readAtNow`.
    - `off_its_window_it_admits_no_update`: `disappeared()`: `admitsUpdate()` false and `updatesOffWindow` one more;
      `ask(d1)` reads nothing; `appeared()`, `ask(d1)`: one reading.
    - `a_reading_back_under_another_owner_asks_again`: a reading out; the state's owner changed to `two` before it is
      released (as `TasksScreenTests`' account round trip does): released: nothing applied, `needsUpdate` called once.
    - `the_index_is_lent_only_within_an_owner`: the test reader records `previous != nil` per call: the second reading
      under `one` is lent the first's index; after `accountChanged()` and the owner `two`, the next is lent none.
    - `account_changed_forgets_shown_and_the_applied_owner`: applied; `accountChanged()`: `shown == nil`,
      `appliedOwner == nil`; `ask(d1)` reads again.
  - `LargeTitleTopTests` (hosted, a `UIViewController` with a `UICollectionView` in a `UINavigationController` with
    `prefersLargeTitles`, in `testWindow(width: 402)`): `the_top_is_the_inset_plus_what_the_bar_would_grow_by`: scrolled
    300 points (title collapsed): `largeTitleTop(of:)` equals `adjustedContentInset.top + max(0, bar.sizeThatFits(…)
    .height - bar.frame.height)`; `scrollToLargeTitleTop(_:animated: false)`: soon `contentOffset.y <=
    -adjustedContentInset.top + 0.5` (the CI rule: never the bar's height).
  App unit test command with the two suites. Expected: fails to compile (the accepted red). Commit `test(native):
  OffMainReader's rules and the large title's top (red)`.
- [ ] **Step 3:** Lift as above. `git diff --stat <this task's start commit> -- native/Tests/TasksScreenTests.swift
  native/Tests/TasksActionTests.swift native/Tests/TasksListTests.swift native/Tests/DraftAskTests.swift
  native/Tests/TasksFixtures.swift` prints nothing.
  `<this task's start commit>` is the commit ID the builder was told to start from (Order and independence), not
  `15907ce8`, which is older than Task 1's merge.
- [ ] **Step 4:** The four suites, the two new ones, then the app's unit tests in full; the Mac Catalyst build. Expected:
  pass; the four suites' counts as in Step 1; the whole suite's count is Step 1's plus the new tests (9). Write the
  counts after under "Decisions made while building", "Task 2".
- [ ] **Step 5: Commit** `feat(native): OffMainReader, the Tasks screen's reading lifted out, and the large title's top
  moved, unchanged`.

### Task 3: Core: the ten days, a page's preview, a day's to-dos, the day's state, and the events rows with no page

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/PagePreview.swift`, `…/CalendarTasks.swift`,
  `…/CalendarDays.swift`, `…/DayState.swift`; `…/Tests/DaythreadCoreTests/CalendarDaysTests.swift`,
  `…/PagePreviewTests.swift`, `…/CalendarWordsTests.swift`, `…/DayStateTests.swift`, `…/TodoIndexDueTests.swift`
- Modify: `…/Sources/DaythreadCore/DayWords.swift` (`monthDay` public, `fullWeekday`), `…/TodoIndex.swift` (`due`,
  `dayPagePosition`), `…/EventRows.swift` (`pageId: String?`), `…/Tests/DaythreadCoreTests/EventRowsTests.swift` (the
  skip replaced; the new test). `DayGuests.swift` is not edited here: its call `EventRows.of(…, pageId: source.pageId,
  …)` passes a `String` as `String?` (Task 7 makes `EventSource.pageId` optional).

**Interfaces:**
- Consumes: Task 1's files; `TodoIndex` (`task(_:)`, `plannedOn`, `dayPageId(on:)`, `planRows(onPage:)`,
  `hasAncestry`); `DateTag.text`, `TodoTask.deadlinePassed`; `Document.blocks`, `Block.flattened`, `InlineText.plain`,
  `InlineText.collapsingJavaScriptSpace`; `Workspace.dayPage`, `trashedDayPage`, `isBlankInJavaScript`.
- Produces:

```swift
extension DayWords {
  public static func monthDay(_ date: LocalDate) -> String      // "Dec 5" (was private)
  public static func fullWeekday(_ date: LocalDate) -> String   // "Saturday", en-US written out
}

/// `pagePreview` (`page-tree.ts:193-197`).
public enum PagePreview {
  /// The page's blocks depth first (`Block.flattened`), headings and page cards (`pageLink`) left out; each block's
  /// words as `InlineText.plain(content, pageDate: page's date when daily)`, `collapsingJavaScriptSpace`d; empty ones
  /// left out; the first `lines` joined by " · "; longer than `max` UTF-16 code units: the first `max - 1` units and
  /// "…", a lone high surrogate at the cut dropped. A document that does not parse: "".
  public static func of(_ page: Page, lines: Int = 2, max: Int = 120) -> String
}

extension TodoIndex {
  /// The ids of the to-dos whose Due date is `day`: the first to-do of each id, in the workspace's order, whatever
  /// their status; recorded in `init`'s loop over `workspace.tasks`, with or without `ancestry`.
  public func due(on day: LocalDate) -> [String]
  /// The place in `workspace.pages` of `dayPageId(on:)`'s page; nil without `ancestry` or with no such page.
  public func dayPagePosition(on day: LocalDate) -> Int?
}

/// `getCalendarTasks` (`workspace.ts:1985-1990`) with each row's tag, from the index alone.
public enum CalendarTasks {
  public struct Row: Hashable, Sendable {
    public let taskId: String
    public let words: String            // the title as stored
    public let tag: String?             // DateTag.text(…, pageDate: today, planned: index.plannedOn(id)); nil for ""
    public let tagPassed: Bool          // task.deadlinePassed(today:)
    public var spoken: String { get }   // "Buy paint, Due Fri"; the words alone with no tag
  }
  /// First, when `index.hasAncestry` and the day has a live page (`dayPageId(on:)`): its plan rows' to-dos in document
  /// order (`planRows(onPage:)`), each once by code units, `index.task(id)` open and not blank (`paused` not read);
  /// then `due(on: day)`'s to-dos, open, not blank, not among the first part. Without ancestry, the second part only.
  public static func rows(on day: LocalDate, index: TodoIndex, today: LocalDate) -> [Row]
}

public struct CalendarDays: Hashable, Sendable {
  public static let daysShown = 10
  public static let loading = "Loading calendar…"
  public static let historyWithPage = "Task history not shown yet."
  public static let historyWithoutPage = "No page for this day · task history not shown yet."
  public enum Relative: Hashable, Sendable { case today, tomorrow, yesterday; public var word: String { get } }
  public struct Card: Hashable, Sendable { public let title: String; public let preview: String }
  public struct Day: Hashable, Sendable {
    public let date: LocalDate
    public let monthDay: String         // "Dec 5"
    public let relative: Relative?
    public let weekday: String          // "Saturday"
    public let unopened: Bool           // after today, no live page
    public let card: Card?              // live page, preview not empty: title the relative word else "Sat"
    public let history: String?         // past days only
    public let rows: [CalendarTasks.Row]  // today and later days only
    public var spokenHeader: String { get }   // "Dec 5, Today, Saturday"; "Dec 6, Sunday" with no relative word
  }
  public let from: LocalDate
  public let today: LocalDate
  public let days: [Day]                // from, then the next nine (fewer only where LocalDate.adding gives none)
  /// No day at all: what the Calendar list holds between two accounts' days (`of` on an empty workspace still gives
  /// ten days). `from` and `today` are `1970-01-01`; `days` is empty.
  public static let none: CalendarDays
  /// `index` built with `ancestry` (asserted). The live page is `index.dayPageId(on:)`'s, taken from
  /// `workspace.pages[index.dayPagePosition(on:)]`; its preview `PagePreview.of(page, lines: 2, max: 160)`.
  public static func of(from: LocalDate, today: LocalDate, in workspace: Workspace, index: TodoIndex) -> CalendarDays
}

/// `dayScreenState` (`src/components/day-state.ts`): what the day screen shows for a date, in the web's order.
public enum DayState: Hashable, Sendable {
  case page(Page), future, trash(Page), make
  /// `workspace.dayPage(date)` → page; a day after today → future; `trashedDayPage(date)` → trash; else make.
  public static func of(_ date: LocalDate, today: LocalDate, in workspace: Workspace) -> DayState
}

extension EventRows {
  /// `pageId` nil is the web's `page={null}`: no event is "here", no section is the page's own, and the anchor is the
  /// web's `eventsAnchor([], …)` for empty `blocks` (`afterId` nil, `labelled`).
  public static func of(blocks: [Block], pageId: String?, day: LocalDate, index: TodoIndex) -> EventRows?
}
```

  The walk changes only by `AncestryNotes.beginPage` taking the page's place and recording `dayPositions[day]` beside
  `dayPages[day]`, and by the tasks loop's `if let due = task.deadlineOn { dueByDay[due, default: []].append(task.id) }`
  inside its first-of-id branch. `CalendarTasks.rows` dedups by `CodeUnitKey`; it reads no page.

- [ ] **Step 1: Write the failing tests:**
  - `CalendarDaysTests.the_calendar_days_are_the_webs`: `Fixtures.cases("calendar/days.json")`, `#expect(cases.count ==
    5)`; for each, `CalendarDays.of(from:today:in: w, index: TodoIndex(w, ancestry: true))` day by day: `date`,
    `monthDay`, `relative?.word` against `relative`, `weekday`, `unopened`, `card` (title, preview), `history`, and
    `rows` (`taskId`, `words`, `tag`, `tagPassed` against `passed`), each named in the failure with the case and date.
  - `CalendarDaysTests.the_spoken_header`: `Dec 5, Today, Saturday`; with no relative word `Dec 6, Sunday`.
  - `CalendarDaysTests.ten_days_from_any_first_day`: `days.count == 10` and consecutive dates from 2026-12-28.
  - `PagePreviewTests.the_preview_is_the_webs`: `calendar/preview.json`, 14 cases: `PagePreview.of(page, lines:, max:)`
    equals `app` when the case has one, else `preview`; the surrogate case also `#expect(preview != app)` (the stated
    difference).
  - `CalendarWordsTests.the_words_are_the_webs`: `calendar/words.json`: `daysShown == CalendarDays.daysShown`,
    `loading`, the two history sentences; every `cards` entry (the relative word, else `DayWords.weekday`); every
    `headers` entry (`DayWords.monthDay`, `DayWords.fullWeekday`).
  - `DayStateTests.the_days_state_is_the_webs`: `day-page/states.json`, `#expect(cases.count == 8)`; `DayState.of`
    named as the case's `state` (`page`, `future`, `trash`, `make`).
  - `TodoIndexDueTests.without_ancestry_the_rows_are_the_open_to_dos_due_that_day`: on `calendar/days.json`'s
    `from-today` workspace, `CalendarTasks.rows(on:index: TodoIndex(w), today: 2026-11-26)` (no ancestry: no first
    part) gives the open, non-blank to-dos due that day, in workspace order, by words: 11-26 `["Call the bank", "Pay the
    rent"]` (`Call the bank` is planned there too: without ancestry it is in the due part; `File the taxes`, done,
    absent); 11-27 `["Pay the gas", "File the form"]`; 11-30 `["Water the plants"]`; 11-28, 11-29 and 12-01 to 12-05
    `[]`. And `TodoIndex(w).due(on:)` equals `TodoIndex(w, ancestry: true).due(on:)` for every day 2026-11-16 to
    2027-01-06.
  - `CalendarDaysTests.none_has_no_day`: `CalendarDays.none.days.isEmpty`.
  - `TodoIndexDueTests.the_first_to_do_of_an_id_whatever_its_status`: a workspace of to-dos `a` (due 11-27, done), `b`
    (due 11-27), a second `b` (due 11-28), `c` (no due): `due(on: 11-27) == ["a", "b"]`, `due(on: 11-28) == []`.
  - `TodoIndexDueTests.the_day_pages_place`: `calendarWorld`'s workspace (`from-today`): `dayPagePosition(on:
    2026-12-02)` is the place of `day:2026-12-02` (empty stamp); `on: 2026-12-01` nil; without ancestry nil.
  - `EventRowsTests.rows_of_a_later_day_without_a_page_are_the_webs`: `events/rows.json`'s cases whose `pageId` is null
    (one): `EventRows.of(blocks: [], pageId: nil, day:, index: TodoIndex(w))`: anchor `afterId` nil, `labelled` true;
    rows' `eventId`, `time`, `title`, `place`, ink `.label` (or `.tertiary` untitled), tap as `rows_are_the_webs` reads
    them. `rows_are_the_webs`' skip is replaced by a call of this test's checking for those cases (so the loop reads
    every case).
  - `TodoIndexTests`, `TodoIndexAncestryTests`, `IndexReuseTests`, `TodoIndexLookupTests`, `EventRowsTests`' other
    tests, `DateWordsTests` whole unchanged.
  The Core's `swift test`. Expected: fails to compile (the accepted red). Commit `test(native): the Calendar's days, a
  page's preview, the day's state and the events rows with no page, against the web's cases (red)`.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** The Core's `swift test`; the app's unit tests in full (the day screen's index gains `due`; its guests
  pass a `String`); the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Commit** `feat(native): the Core reads the ten days, a page's preview, a day's to-dos and the day's
  state`.

### Task 4: UI: the Calendar row and the Calendar list (no screen)

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/CalendarLook.swift` (`CalendarTaskRowLook`,
  `CalendarDayLook`), `…/CalendarTaskRowView.swift`, `…/CalendarControlsView.swift`, `…/CalendarList.swift`,
  `native/Tests/CalendarFixtures.swift`, `native/Tests/CalendarLookTests.swift`, `native/Tests/CalendarListTests.swift`
- Modify: `docs/design/native-system.md` (the Calendar row, the list, its header, card, history row and controls among
  the views built)

**Interfaces:**
- Consumes: Task 3 (`CalendarDays`, `CalendarTasks.Row`).
- Produces:

```swift
/// How a Calendar row is drawn (§16.4): no UIKit.
struct CalendarTaskRowLook: Equatable, Sendable {
  enum Ink: Equatable, Sendable { case label, secondary, tertiary, quaternary }
  let row: CalendarTasks.Row
  /// The rows of an unopened day on the Calendar; false everywhere else (the day screen's later-day rows included).
  let quiet: Bool
  let accessibilitySize: Bool
  var wordsInk: Ink { get }        // quiet ? .secondary : .label
  var squareInk: Ink { get }       // quiet ? .quaternary : .tertiary
  var tag: String? { get }         // row.tag
  var tagIsRed: Bool { get }       // row.tag != nil && row.tagPassed
  var tagUnderWords: Bool { get }  // accessibilitySize
  var spoken: String { get }       // row.spoken
}

/// How a day's header and card are drawn (§16.3): no UIKit.
enum CalendarDayLook {
  enum Ink: Equatable, Sendable { case label, tint, secondary }
  struct Part: Equatable, Sendable { let text: String; let ink: Ink; let semibold: Bool }
  /// `Dec 5` (label, the header's own weight: semibold false), then ` · Today` (tint, semibold) or ` · Tomorrow` /
  /// ` · Yesterday` (secondary, semibold), then ` · Saturday` (secondary, not semibold). Unopened: every part secondary.
  static func header(of day: CalendarDays.Day) -> [Part]
  /// "Today, Wrote the plan · Called Lu".
  static func spokenCard(_ card: CalendarDays.Card) -> String
}

/// One line: the `square` symbol (body), the words (body, wrapping by word and inside a long word, never cut), the tag
/// at the line's end (footnote, `fixedSize`, never cut; the system's red when passed, else secondary). The square and
/// the tag level with the words' first line (D35); from the accessibility sizes the tag under the words at their
/// leading edge (D6). At least 44 points tall. One accessibility element: `look.spoken`, static text; the square hidden.
struct CalendarTaskRowView: View { let look: CalendarTaskRowLook }

/// `Earlier` (`arrow.left` before), `Later` (`arrow.right` after), `Today`: `.bordered`, default shape and size, tinted
/// the secondary label colour; `Today` with `opacity(0)`, no hit testing and hidden from VoiceOver when `!showsToday`;
/// `ViewThatFits`: the row, else a column at the leading edge.
struct CalendarControlsView: View {
  let controls: CalendarList.Controls
  let earlier: @MainActor () -> Void
  let later: @MainActor () -> Void
  let today: @MainActor () -> Void
}

/// The Calendar list (§16.3, §16.9): a plain list, no separators, nothing pinned.
@MainActor
final class CalendarList: NSObject, UICollectionViewDelegate {
  enum Section: Hashable { case controls, day(LocalDate) }
  /// A row's identity: its day and its to-do; `==` and `hash` read the task id's code units.
  struct RowID: Hashable { let date: LocalDate; let taskId: String }
  enum Item: Hashable { case controls, header(LocalDate), card(LocalDate), history(LocalDate), row(RowID) }
  struct Controls: Equatable { var showsToday: Bool; var canGoEarlier: Bool; var canGoLater: Bool }
  let collectionView: UICollectionView
  private(set) var days: CalendarDays?
  /// A change reconfigures the controls' item alone.
  var controls = Controls(showsToday: false, canGoEarlier: true, canGoLater: true)
  /// The items the last `apply` reconfigured in place (tests).
  private(set) var reconfigured: [Item]
  /// How many times `apply` built and applied a new snapshot (tests).
  private(set) var snapshotsApplied: Int
  var onEarlier: (() -> Void)?
  var onLater: (() -> Void)?
  var onToday: (() -> Void)?
  /// A header or a card tapped: its item.
  var onSelect: ((Item) -> Void)?
  init()
  /// The controls' section, then a section per day: its header, its card, its history row, its rows. The same items in
  /// the same places: the shown snapshot reconfigures each item whose day's part changed (every header on another
  /// today) and builds no snapshot; otherwise one new snapshot.
  func apply(_ days: CalendarDays)
  func day(of date: LocalDate) -> CalendarDays.Day?
  func look(of row: RowID) -> CalendarTaskRowLook?
  /// Whether an item highlights and selects: headers and cards only.
  func selects(_ item: Item) -> Bool
}
```

  **The look** (§16.3, §16.4; the builder reads them there and in the web's phone CSS lines they cite): each section's
  layout `NSCollectionLayoutSection.list(using:)` of a `.plain` configuration with `showsSeparators = false` and no
  supplementary header; `allowsSelection = true`, `shouldHighlightItemAt` and `shouldSelectItemAt` answer `selects`;
  `didSelectItemAt` calls `onSelect(item)` then deselects it animated (1d.3a's rule). The controls' cell:
  `UIHostingConfiguration { CalendarControlsView(…) }` at the list's leading margin. A header's cell:
  `UIListContentConfiguration.header()` with its `attributedText` built from `CalendarDayLook.header(of:)` (label,
  `tintColor`, `secondaryLabel`; semibold by the header font's descriptor), wrapping, never cut; its
  `accessibilityLabel` `day.spokenHeader`, traits `.header` and `.button`; no accessory. A card's cell:
  `UIListContentConfiguration.subtitleCell()`, text the card's title in body semibold, secondary text the preview in
  subheadline `secondaryLabel`, `numberOfLines = 0` for both; background `UIBackgroundConfiguration.listCell()` with
  `backgroundColor = .secondarySystemBackground`, `cornerRadius = 12`, `backgroundInsets` the list's horizontal margins;
  `accessibilityLabel` `spokenCard`, traits `.button`. A history row: `UIListContentConfiguration.cell()`, secondary
  colour, not selectable. A row: `UIHostingConfiguration { CalendarTaskRowView(look:) }`, `quiet` the day's `unopened`,
  `accessibilitySize` `preferredContentSizeCategory.isAccessibilityCategory` (as `TasksList.swift:188`).

  **`CalendarFixtures`** (Thursday 2026-11-26, written as JSON with `DayScreenFixtures`' `page`, `line`, `row`, `task`
  and `copy`, and `EventFixtures.heading` and `EventFixtures.trashed` (`EventFixtures.swift:7,16`): `DayScreenFixtures`
  has no heading helper and its `page` sets no trash stamp). It Produces:

```swift
@MainActor
enum CalendarFixtures {
  /// The world below; `titles` replaces a to-do's title by its id (`["pack": "Pack the bags"]`; `["bank": sixtyWords]`).
  static func workspace(titles: [String: String] = [:]) throws -> Workspace
  /// Sixty words, `"word1 word2 … word60"`, for the rows that must grow and wrap.
  static let sixtyWords: String
  /// `CalendarDays.of(from:today:in: workspace(titles:), index: TodoIndex(…, ancestry: true))`.
  static func days(from: LocalDate, today: LocalDate, titles: [String: String] = [:]) throws -> CalendarDays
}
```

  The world: `day:2026-11-25` with `line("y1", "Wrote the notes")`; `day:2026-11-26` with `EventFixtures.heading("h1",
  "Notes")`, `line("l1",
  "Wrote the plan")`, `line("l2", "Called Lu")`, `row("r1", "pack", "Pack the bag")`, `row("r2", "bank", "Call the
  bank")`; `day:2026-11-27` with `row("r3", "flights", "Book the flights", on: 2026-11-27)` and `row("r4", "passport",
  "Renew the passport", on: 2026-11-27)`; `day:2026-11-30` in Trash (`EventFixtures.trashed(page(11-30, []))`); tasks in the order `pack`, `bank`
  (due 11-26), `flights`, `passport` (due 11-25), `rent` "Pay the rent" (due 11-27), `ferns` "Water the ferns" (due
  11-29). From 11-26: 11-26 card `Today` / `Wrote
  the plan · Called Lu`, rows `pack` (no tag), `bank` (`Due today`); 11-27 card `Tomorrow` / `Book the flights · Renew
  the passport`, rows `flights`, `passport` (`Was due Wed`, passed), `rent` (`Due tomorrow`); 11-28 unopened, no rows;
  11-29 unopened, `ferns` (`Due Sun`); 11-30 unopened (in Trash); 12-01 to 12-05 unopened. From 11-16: 11-24 `No page
  for this day · task history not shown yet.`, 11-25 card `Yesterday` / `Wrote the notes` and `Task history not shown
  yet.`

- [ ] **Step 1: Write the failing tests.**
  - `CalendarLookTests` (no window): `the_quiet_inks`: quiet: words `.secondary`, square `.quaternary`; not: `.label`,
    `.tertiary`. `a_passed_tag_is_red`: passed and a tag: red; passed with no tag: not. `the_tag_goes_under_the_words_
    only_at_the_accessibility_sizes`. `the_spoken_row`: `Buy paint, Due Fri`; no tag `Buy paint`.
    `the_header_parts`: 11-26 from `CalendarFixtures`: `[("Nov 26", .label, false), (" · Today", .tint, true), (" ·
    Thursday", .secondary, false)]`; 11-27: `(" · Tomorrow", .secondary, true)`; 11-28 (unopened): every part
    `.secondary`, `[("Nov 28", .secondary, false), (" · Saturday", .secondary, false)]`. `the_spoken_card`: `Today,
    Wrote the plan · Called Lu`.
  - `CalendarListTests` (hosted, `CalendarList` in `testWindow(width: 402)`, applied with `CalendarFixtures.days(from:
    11-26, today: 11-26)`):
    - `the_controls_are_the_first_section_alone`: sections `[.controls, .day(11-26), …, .day(12-05)]` (11 sections),
      `.controls` holding `[.controls]`.
    - `each_day_holds_its_header_card_history_and_rows_in_order`: `.day(11-26)` `[.header, .card, .row(pack), .row(bank)]`;
      `.day(11-27)` `[.header, .card, .row(flights), .row(passport), .row(rent)]`; `.day(11-28)` `[.header]`; from
      11-16: `.day(11-24)` `[.header, .history]`, `.day(11-25)` `[.header, .card, .history]`.
    - `a_header_is_the_systems_header_with_its_words`: the 11-26 header cell's configuration a
      `UIListContentConfiguration` whose `attributedText?.string == "Nov 26 · Today · Thursday"`, the range of ` ·
      Today` in `tintColor`; its `accessibilityLabel` `Nov 26, Today, Thursday`, traits contain `.header` and `.button`.
    - `a_card_is_a_subtitle_cell_on_a_grey_rounded_background`: text `Today`, secondary text `Wrote the plan · Called
      Lu`, background colour `.secondarySystemBackground`, corner radius 12.
    - `only_headers_and_cards_highlight`: `selects` true for headers and cards, false for the controls, history and
      rows; the delegate's `shouldHighlightItemAt` agrees for one of each.
    - `a_tap_on_a_header_reports_it_and_leaves_nothing_selected`: 11-27's header first selected
      (`selectItem(at:animated: false, scrollPosition: [])`, then `indexPathsForSelectedItems` holds it), then
      `collectionView(_:didSelectItemAt:)` for it: `onSelect(.header(11-27))` once; soon `indexPathsForSelectedItems` empty.
    - `an_unopened_days_rows_are_quiet`: `look(of: RowID(11-29, "ferns"))?.quiet == true`; 11-26's rows not.
    - `the_same_days_apply_in_place`: the same days applied again: `snapshotsApplied` unchanged, `reconfigured` empty;
      `CalendarFixtures.days(from: 11-26, today: 11-26, titles: ["pack": "Pack the bags"])`: `reconfigured == [.row(RowID(11-26,
      "pack"))]`, `snapshotsApplied` unchanged.
    - `another_today_redraws_every_header`: from 12-06 read with today 11-26, then from 12-06 read with today 11-27
      (every day unopened on both, so the items and every `Day` are equal): `snapshotsApplied` unchanged and
      `reconfigured` holds the ten headers and nothing else.
    - `a_new_first_day_applies_one_snapshot`: from 11-16 after 11-26: `snapshotsApplied` one more.
    - `the_row_is_at_least_44_points_and_grows_at_the_largest_size`: the days of `titles: ["bank": sixtyWords]`, `bank`'s row: ≥ 44 at `.large`, taller at
      `.accessibilityExtraExtraExtraLarge`.
    - `the_controls_change_alone`: `controls.showsToday = true`: the controls' item reconfigured, no other.
    - `at_the_largest_size_what_is_drawn_is_whole` (§16.11's drawn-pixel check, as `TasksListTests`' AX5 tests draw
      it: `ListDrawing` of `TasksFixtures.swift`, the list a screen at a time, each cell rendered with its clip on and
      off and every pixel compared; at `.accessibilityExtraExtraExtraLarge` by trait override, the days of `titles:
      ["bank": sixtyWords]`): every cell draws the same with the clip on and off; `bank`'s row's words have ink on their
      last line (the words' column read from the row's frame less the square's target); its tag `Due today` is inked
      below the words' last line and starts at their leading edge (within 1); at least 6 points with no ink between the
      square's ink and the words' first letter; and the controls' cell draws `Earlier`, `Later` and `Today` as three
      bands of ink one under another (no two overlapping vertically), `Today`'s band blank while `showsToday` is false.
      Red first: it does not compile before `CalendarList` exists; once green it is seen to fail once with the row's
      words given `.lineLimit(2)` and with the `ViewThatFits` column removed, changes not committed.
  App unit test command with the two suites. Expected: fails to compile (the accepted red). Commit `test(native): the
  Calendar row and the Calendar list (red)`.
- [ ] **Step 2:** Implement. In `native-system.md`: the Calendar row (its square, inks, tag, the accessibility sizes,
  VoiceOver), the list (no separators, nothing pinned, the header as an item, the card's background, the history row,
  the controls and their column), each among the views built.
- [ ] **Step 3:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Look**: a screenshot test (as `GuestRowScreenshots.swift`, not committed as an assertion) of the list
  from 11-26 at `.large` and `.accessibilityExtraExtraExtraLarge`, light and dark, rendered with the clip on and off,
  a screen at a time (`ListDrawing`'s way): the builder looks at each and describes it; at the largest size every
  header's last word, the card's last line, `bank`'s sixty-word row's last word (`titles: ["bank": sixtyWords]`) and the tag under it are drawn whole (ink
  present in both renders); the controls in a column; `Was due Wed` red; 11-28's header and 11-29's row quiet. Report.
- [ ] **Step 5: Commit** `feat(native): the Calendar row, its controls and the Calendar list`.

### Task 5: The cost, measured

A measurement; no red commit. **If a bar is missed, stop here, record the figures and the cause found by measurement,
and report; Task 6 is not started. The controller decides what follows; a bar still missed is recorded as missed and
accepted or not, here.** §16.7's remedies, in order: keep the previews between readings by document text (as the index
keeps drafts, `sameText`); keep each page's part of the index between states. The figures §16.7 estimates against
(1e.1's "Cost, measured", Debug, this Mac): the index reusing the one before with ancestry 72 to 82 ms off the main
actor, `Open` 46 ms, `Upcoming` 81 to 94 ms; a list's `apply` in place 8 ms; a membership change 34 to 40 ms (missed
and accepted). Each figure here is written beside the one it is compared with.

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (two measurements), `native/README.md` (the two tests),
  `docs/plan/native-phase-1e2.md` ("Cost, measured")

- [ ] **Step 1: Base and head, the old fixture, one sitting.** Each alone (inside the lock, no other build meanwhile,
  bounded to ten minutes), budgeted, back to back: main at the commit this slice branched from, then this slice's head
  (Task 4), each `placed` and `off` (events `few`), twice; and `test_the_strips_facts_on_a_large_workspace`' index time
  and `test_the_tasks_reading_on_a_large_workspace` on both. Expected: every run holds its budget; the head's state
  drawn, index time and Tasks reading read as the base's within the runs' spread (`due(on:)` is the one addition).
- [ ] **Step 2: The off-main reading** (`test_the_calendar_reading_on_a_large_workspace`, not budgeted, median of
  `Self.runs`, on a detached task bound through a function's parameter): on `largeWorkspace(tasks: true)` and on
  `spreadingDueDates(of:)`, each stated: `TodoIndex(w, reusing: TodoIndex(w, ancestry: true), ancestry: true)`, then
  `CalendarDays.of(from: the fixture's today, today:, in:, index:)`, and their sum. The test prints the rows of
  the fixture's tomorrow and the days with a card, on each fixture, and asserts the counts it measured on its first
  run (measured, then pinned, and written into "Cost, measured"): not 2,910, which is `Upcoming`'s count for tomorrow
  and holds to-dos that only start or are planned there; a to-do that only starts tomorrow is no Calendar row. **Bar: the sum's median at
  most 150 ms.**
- [ ] **Step 3: The main actor** (`test_the_calendar_list_on_a_large_workspace`, hosted, `CalendarList` in
  `testWindow(width: 402)`, each run a new list): the first `apply` and `layoutIfNeeded` (**bar: median at most 100
  ms**); then days with one row's tag changed (one to-do of tomorrow given another Due date that keeps it listed):
  `apply` and `layoutIfNeeded` (**bar: median at most 16 ms**, asserting `snapshotsApplied` unchanged: the in-place
  path); then days with one to-do due tomorrow ticked (it leaves): `apply` and layout, stated (asserting
  `snapshotsApplied` one more), with 1e.1's accepted 34 to 40 ms beside it.
- [ ] **Step 4:** Write every figure, the machine, the date, the trees and every run made, counted or not, with its
  variants, under "Cost, measured"; say which bar each meets and by how much. Commit `test(native): the Calendar's
  reading and list measured on a year's workspace` (the test file and README), then `docs(native): the cost of the
  Calendar, measured`.

### Task 6: UI: the Calendar screen and its tab, and opening a day

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/CalendarViewController.swift`,
  `native/Tests/CalendarScreenTests.swift`
- Modify: `…/DaythreadUI/AppTabBarController.swift` (the Calendar tab, eager; its reselect rule; `openDay`),
  `native/Tests/CalendarFixtures.swift` (the `CalendarScreen` fixture), `native/Tests/AppTabBarTests.swift`
  (`a_place_not_built_yet_says_so` skips Calendar; three tests added), `native/UITests/DayUITests.swift`
  (`test_a_place_not_in_the_app_yet_says_so` taps `Pages`), `docs/design/native-system.md` (the Calendar screen's
  strings, each where it shows)

**Interfaces:**
- Consumes: Tasks 2, 3, 4; `AppModel.today`, `state`, `workspace`, `refresh()`; `DayViewController.open(_:)`.
- Produces:

```swift
@MainActor
final class CalendarViewController: UIViewController {
  typealias Reader = OffMainReader<LocalDate, CalendarDays>
  /// `TodoIndex(from.workspace, reusing:, ancestry: true)`, then `CalendarDays.of(from: from.asked, today: from.today,
  /// in: from.workspace, index:)`.
  @concurrent nonisolated static func readOffMain(_ from: Reader.ReadFrom, _ previous: TodoIndex?) async
    -> (TodoIndex, CalendarDays)
  init(model: AppModel, read: @escaping Reader.Read = CalendarViewController.readOffMain)
  let list: CalendarList
  private(set) lazy var reader: Reader            // tests read its counters, `shown`, `appliedOwner`
  /// The first day shown; nil follows today.
  private(set) var from: LocalDate?
  var firstDay: LocalDate { from ?? model.today }
  /// A header or card of a day tapped: the tab bar's `openDay`. Set by the tab bar.
  var onOpenDay: ((LocalDate) -> Void)?
  func earlier()      // from = firstDay.adding(days: -10); the top, unanimated
  func later()        // from = firstDay.adding(days: 10); the top, unanimated
  func backToToday()  // from = nil; the top, unanimated
  /// The tab tapped again while shown: to the large title's top; at that top, `backToToday()`.
  func reselected()
}

// AppTabBarController: `let calendarScreen: CalendarViewController`, made in `init`; the Calendar tab's provider returns
// one `UINavigationController(rootViewController: calendarScreen)` with `prefersLargeTitles`; the loop that makes the
// stand-ins starts after Calendar (`places.dropFirst(3)`). After `super.init`: `calendarScreen.onOpenDay = { [weak self]
// in self?.openDay($0) }`. `shouldSelectTab`: the Calendar tab while selected calls `calendarScreen.reselected()`.
//   func openDay(_ day: LocalDate)   // selectedTab = todayTab; dayScreen.open(day == model.today ? nil : day)
```

  **The rules** (§16.3, §16.5, §16.9): `updateProperties` starts `guard reader.admitsUpdate() else { return }`, then
  reads the owner; another owner than the last drawn is `accountChanged()`. No workspace: `contentUnavailable
  Configuration` `.empty()` with text `Loading calendar…`, `navigationItem.title` empty, the list hidden. With one:
  `navigationItem.title = "Calendar"`, `largeTitleDisplayMode = .always`, `contentUnavailableConfiguration = nil`, the
  list hidden while `reader.appliedOwner == nil || reader.appliedOwner != owner`; `list.controls = Controls(showsToday:
  firstDay != model.today, canGoEarlier: firstDay.adding(days: -10) != nil, canGoLater: firstDay.adding(days: 10) !=
  nil)`; `reader.ask(firstDay)`. `applied(days, owner)`: `list.apply(days)`, the list unhidden. A selection
  (`list.onSelect`): the item's date; a header of an unopened day does nothing in this task (Task 8 presents the
  prompt); any other header or a card: `onOpenDay?(date)`. `accountChanged()`: `from = nil`, the list hidden and
  `CalendarDays.none` applied (Task 3), the top, `reader.accountChanged()`. Pull to refresh: `model.refresh()`.
  `viewIsAppearing`: `reader.appeared()`, `setNeedsUpdateProperties()`; `viewDidDisappear`: `reader.disappeared()`.

- [ ] **Step 1: The fixture** (committed with Step 2's tests in the red commit), in `CalendarFixtures.swift`:

```swift
@MainActor
struct CalendarScreen {
  let harness: Harness              // over CalendarFixtures' world, clock at Thursday noon (1_795_694_400)
  let window: UIWindow              // testWindow(width:), 402 by default
  let navigation: UINavigationController   // prefersLargeTitles
  let screen: CalendarViewController
  init(_ harness: Harness, width: CGFloat = 402, size: UIContentSizeCategory? = nil,
       read: CalendarViewController.Reader.Read? = nil)
  func drawn()                                   // updatePropertiesIfNeeded, layoutIfNeeded
  /// The dates of the days the list holds, in order; [] while hidden or before the first reading.
  func dates() -> [LocalDate]
  func away(); func back()     // synchronous, as `TasksScreen`'s (`TasksFixtures.swift:267,273`): a push, a pop
  /// `world` nil: `CalendarFixtures.workspace()` (Task 4).
  static func harness(world: Workspace? = nil, clock: Clock = TasksScreen.thursdayNoon(), relay: StateRelay? = nil,
                      starts: Bool = true) async throws -> Harness
}
```

- [ ] **Step 2: Write the failing tests** (`CalendarScreenTests`, hosted, each through `CalendarScreen`, the default
  reader unless named):
  - `with_no_copy_it_says_loading_calendar_alone`: a model not started: `Loading calendar…`, the title empty, the list
    hidden; started: soon the title `Calendar`, the list shown, `dates()` 11-26 to 12-05.
  - `before_the_first_reading_the_title_shows_alone`: a reader that waits for the test: started, the first reading
    held: title `Calendar`, the list hidden, no content-unavailable configuration; released: soon shown.
  - `it_opens_on_today_with_a_large_title`: `largeTitleDisplayMode == .always`, `prefersLargeTitles`, `from == nil`,
    `list.controls.showsToday == false`.
  - `earlier_later_and_today_move_by_ten_days_from_the_top`: scrolled 300; `later()`: `from == 12-06`, soon at the top
    (the CI rule) and `dates()` 12-06 to 12-15, `showsToday`; `earlier()`, `earlier()`: from 11-16, dates 11-16 to
    11-25; `backToToday()`: `from == nil`, dates from 11-26, not `showsToday`.
  - `a_state_with_the_same_workspace_brings_no_reading`: soon applied; a state that changes only `offline`: soon
    `model.state.offline`, then `turns()`: `reader.readingsApplied` unchanged.
  - `an_older_reading_is_never_applied_over_a_newer`: a held reader; `later()` while the first is out; released in
    reverse: the days applied are from 12-06, `readingsApplied == 1`.
  - `off_screen_it_works_nothing_out_and_catches_up_on_return`: `away()`; a new state: `reader.readingsStarted` unchanged;
    `back()`: one more.
  - `the_tab_left_and_back_keeps_the_first_day_and_the_scroll`: through an `AppTabBarController` in a window: Calendar
    selected, `later()`, scrolled 200; Today selected, then Calendar: `from == 12-06`, `contentOffset.y` as left (within
    0.5).
  - `midnight_moves_the_days_that_follow_today_and_not_a_first_day_set`: the clock to 2026-11-27 00:00:01 UTC
    (`1_795_737_601`), `model.checkToday()`: soon `dates().first == 11-27` and 11-27's header relative `today`; with
    `later()` first: `dates().first` stays 12-06 and the days are read again (`readingsApplied` one more).
  - `an_account_change_holds_no_day_of_the_last_account`: later, scrolled; the engine's state under owner `two` (as
    `TasksScreenTests`' account test makes it, its load scripted after the earlier calls were sent and answered): in the
    same turn as the change is drawn the list is hidden and holds no item but the controls; `from == nil`; soon the new
    account's days applied and shown.
  - `a_header_and_a_card_open_their_day`: `onOpenDay` recorded; 11-27's header selected: `[11-27]`; 11-26's card:
    `[11-27, 11-26]`; an unopened header (11-28): nothing recorded.
  - `pull_to_refresh_asks_the_server`: the refresh control's action: the server's loads answered rise by one.
  - `AppTabBarTests.the_calendar_tab_holds_the_calendar_screen`: the third tab's controller a `UINavigationController`
    whose root is `tabs.calendarScreen`, `prefersLargeTitles`.
  - `AppTabBarTests.the_calendar_tab_tapped_again_goes_to_the_top_then_today`: Calendar selected, `later()`, scrolled
    300: the delegate's `shouldSelectTab` for it: soon at the top (the CI rule), `from` still 12-06; again: `from ==
    nil`.
  - `AppTabBarTests.a_header_opens_its_day_on_the_today_tab`: Calendar selected, the list applied; 11-27's header
    selected: `selectedTab` the Today tab; soon `dayScreen.date == 11-27` and its `content` drawn (`.page`); the Today
    tab then tapped (`shouldSelectTab`): `dayScreen.shownDate == nil`. With today's header: `dayScreen.shownDate == nil`.
  - `AppTabBarTests.a_place_not_built_yet_says_so`: loops over Pages only (changed in this commit).
  - `DayUITests.test_a_place_not_in_the_app_yet_says_so`: taps `Pages` (changed in this commit; run in Step 4).
  App unit test command with `CalendarScreenTests` and `AppTabBarTests`. Expected: fails to compile (the accepted red).
  Commit `test(native): the Calendar screen, its tab and opening a day (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Calendar`, `Loading calendar…`, `Earlier`, `Later`, `Today`, the
  header's parts, the card's title and preview, the two history sentences, each where it shows; the tab's reselect rule
  (D31) and opening a day in the Today tab (D30).
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build;
  `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/DayUITests`. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the Calendar screen in its tab, its ten days, and a day opened on the Today tab`.

### Task 7: UI: the day screen's later day

**Files:**
- Modify: `…/DaythreadUI/DayContent.swift` (`content` maps `DayState`), `…/DaythreadUI/DayViewController.swift`
  (`promptView` and its showing; `composeLaterDayGuests`; `showDay`'s `.notYet` branch; `createPage(on:)`; the later
  day's rows to the strip), `…/DaythreadUI/DayHeaderView.swift` (`hold(prompt:)`), `…/DaythreadUI/DayFactsView.swift`
  (`laterDay`, `show(laterDay:)`, `isEmpty`, the group), `…/DaythreadUI/DayGuests.swift` (`EventSource.pageId:
  String?`, its `==`), `native/Tests/DayContentTests.swift` (one test added), `docs/design/native-system.md`
  (`Planned or due this day`; the later day's lines: `:44`'s and `:64`'s "a day whose page is in Trash" read "today or
  an earlier day"), `docs/plan/native-parity.md` (`:27`), `docs/plan/native-phase-1e2.md` ("Cost, measured": the
  budget's run; "Decisions made while building": Step 1's record)
- Create: `native/Tests/LaterDayTests.swift`, `native/Tests/LaterDayVoiceOverTests.swift`,
  `native/Tests/AppAccessibility.swift` (`TasksVoiceOverTests`' private `AppAccessibility`, `:84-105`, moved unchanged
  and made internal; `TasksVoiceOverTests.swift` loses only that struct)

**Interfaces:**
- Consumes: Task 3 (`DayState`, `CalendarTasks.rows`, `EventRows.of(…, pageId: nil, …)`), Task 4
  (`CalendarTaskRowView`, `CalendarTaskRowLook`).
- Produces:

```swift
// DayContent.content(for:today:in:): `DayState.of(date, today:, in:)` mapped: page → .page; future → .notYet;
// trash → .inTrash; make → date == today ? .askingForToday : .noPage.

// In `DayHeaderView.swift`, beside `hold(facts:)` (it reads the private `outer`, `DayHeaderView.swift:12`):
extension DayHeaderView {
  /// Puts `view` directly after the title's stack (`outer.insertArrangedSubview(view, at: 1)`), before the strip;
  /// hidden, it takes no room.
  func hold(prompt view: UIView)
}

// DayFactsModel:
//   private(set) var laterDay: [CalendarTasks.Row] = []
//   @discardableResult func show(laterDay rows: [CalendarTasks.Row]) -> Bool   // when they differ
//   var isEmpty: Bool { facts.isEmpty && line == nil && laterDay.isEmpty }
// DayFactsView: after the events line and before `Due soon`'s group, when `!laterDay.isEmpty`, a `GroupBox` labelled
// `Planned or due this day` as `Due soon` is labelled, plus `.accessibilityAddTraits(.isHeader)` (§16.10: a header for
// VoiceOver; `Due soon`'s drawing is not changed here, and its label reads as a header already, the system GroupBox's
// doing: see "Decisions made while building", the trait tests), its rows `CalendarTaskRowView(look: CalendarTaskRowLook(row:,
// quiet: false, accessibilitySize: dynamicTypeSize.isAccessibilitySize))`.

// DayViewController:
//   /// The later day's prompt in the header (§16.8), configured from `emptyState`; hidden on every other content.
//   let laterDayPromptView: UIContentUnavailableView      // tests read it
//   /// The Calendar's `Create page`: decides from `DayContent.content(for: day, today: model.today, in: model.workspace)`
//   /// computed now; for `.notYet` and `running == nil` it is `act(.create, on: day)`; else nothing.
//   func createPage(on day: LocalDate)
//   private func composeLaterDayGuests(on day: LocalDate, in workspace: Workspace) -> DayGuests.Handed
```

  **The rules** (§16.8): `showDay`'s branch for no live page: for `.notYet`, `composed = composeLaterDayGuests(on:
  date, in: workspace)` (`EventSource(workspace:, index: todoIndex(of: workspace), pageId: nil, day: date)`,
  `eventsIndex` set to its index, `dayGuests.place(on: "[]", view: nil, events:, today: model.today)` composed with
  `view: nil, preparing: false, answer: .everything`), `document.show(page: emptyPage, in:, index:, guests:
  composed.guests)`, `handed = composed`, and `eventsIndex` not cleared; for `.noPage`, `.inTrash` and
  `.askingForToday`, as now. `factsModel.show(laterDay:)` with `CalendarTasks.rows(on: date, index: todoIndex(of:
  workspace), today: model.today)` for `.notYet`, `[]` for every other content and with no copy. After `emptyState` is
  worked out: for `.notYet`, `laterDayPromptView.configuration = emptyState`, shown, `list.backgroundView = nil`; else
  hidden, the background as now; a change of its visibility or configuration calls `stripHeightChanged()`. In
  `viewDidLoad`, `headerView.hold(prompt: laterDayPromptView)` after `hold(facts:)`. `EventSource.==` compares
  `pageId`s with nil equal to nil and a nil different from an id.

- [ ] **Step 1: The sizing check, on the simulator, first** (no red; a scratch branch of its own, not merged, its record
  written here; the coordinator's ruling). A Debug-only scratch change: `laterDayPromptView` inserted into the header by
  `DayHeaderView.hold(prompt:)` (in `DayHeaderView.swift`), shown on `.notYet`, nothing else of this task; and a
  scratch UI test, not committed, run as `"$ROOT/native/scripts/ui-test.sh"
  -only-testing:DaythreadUITests/<ScratchClass>` against the existing seeded morning server
  (`TEST_RUNNER_DAYTHREAD_MORNING_SERVER_URL`, 3743, whose seed makes pages for T-1, T and T+2 only, `ui-test.sh:310-355`):
  the Today tab's title picker to T+4 (`Words.calendarLabel(today, adding: 4)`; the builder checks the seed holds no
  page of it), then real-screen screenshots (`XCUIScreen.main.screenshot()`, kept as attachments) and the prompt's
  frame read from the app's accessibility tree, at the default size and at `accessibilityExtraExtraExtraLarge` (the
  app's launch argument), light and dark (set and put back as Global Constraints say). Never `--serve`, which stops
  every server at once. Seen there: (a) at the default size the sentence and `Create page` whole, the header's height
  following them, the page's first guest row below the header; (c) at the largest size the sentence wrapping whole,
  nothing cut or overlapping. Then a scratch hosted test (not committed), the fake server refusing `ensure-day` (or
  offline, as `create_page_on_a_future_day_says_it_could_not_create_when_offline` makes it): (b) `Create page` tapped:
  `Couldn't create a page · try again` appears and `headerLayouts` rises, `laterDayPromptView`'s height grows by its
  line, the first guest row's top stays at or below the header's bottom; (d) the configuration changed (the activity
  indicator on, then off) re-lays the header (`headerLayouts` rises each time). Each **measured** (frames and heights
  read), not read off a screenshot alone; the builder looks at each screenshot and describes it.
  **All of (a) to (d) hold: the header form** (§16.8 1.), and Steps 2 to 5 are as written. **Any fails: the fallback**
  (§16.8's last paragraph): `laterDayPromptView` is not used; the prompt stays the list's `emptyBackground`, whose top
  is placed under the strip's last part (`spaceUnderHeader`'s top inset becomes the header's height including the
  strip), and the later day's events rows are anchored after it; then in Step 2 the tests
  `the_prompt_sits_in_the_header_above_the_strip` and `the_headers_height_follows_the_prompts_failure_line` read
  `emptyView` inside the background, its top at or below the strip's bottom (within 0.5), instead of
  `laterDayPromptView`, and every other test is unchanged. Write which form, with the four readings, under "Decisions
  made while building", "Task 7", and set this task's Step 2 accordingly before writing it.
- [ ] **Step 2: Write the failing tests** (`LaterDayTests`, hosted, a `DayViewController` in its navigation in
  `testWindow(width: 402)`, as `DayNavigationTests`' screens; a world on Thursday 2026-11-26 whose to-dos `ferns`
  "Water the ferns" is due 11-29 and `plants` "Water the plants" is due 11-30 (done), and whose today's page holds a
  line `Dentist ` with `chip("e1", on: 11-29, at: "10:00")` under a heading `Notes`, and a document page `Trip notes`
  with `chip("e2", on: 11-29)`):
  - `the_prompt_sits_in_the_header_above_the_strip`: `open(11-29)`: `laterDayPromptView` not hidden, its configuration
    `== screen.emptyState` (text `Sunday, Nov 29 hasn't happened yet` by `DayTitle.text`, button `Create page`), and
    `(laterDayPromptView.superview as? UIStackView)?.arrangedSubviews` holds it at index 1, the strip's view
    (`factsView`) after it (`DayHeaderView.outer` is private, `DayHeaderView.swift:12`); `list.backgroundView == nil`.
  - `planned_or_due_this_day_lists_the_to_dos_due`: `factsModel.laterDay.map(\.taskId) == ["ferns"]` (the done `plants`
    absent on 11-30: `open(11-30)` gives `[]` and the strip hidden when nothing else shows).
  - `the_events_rows_have_no_page`: on 11-29, `handedGuests` are the `Events` label then two rows, `10:00 AM` /
    `All day` / … / `Trip notes` first (no time leads, `DayEvent.swift:39-44`), then `10:00 AM` / `Dentist` / `Thu, Nov
    26 · Notes`; no place reads `in …` or `on this page`.
  - `an_events_rows_tap_opens_the_line_on_another_day`: on 11-29, `openEvent("e1")` (the row's tap, through
    `eventsIndex`, kept for `.notYet`): soon `date == 11-26` and the jump taken on today's `Dentist` line (as
    `EventJumpTests` reads it). The `Trip notes` row (a document page) has no tap: its guest's `EventRows.Row.target`
    is nil.
  - `nothing_of_these_on_any_other_content`: today (`.page`), yesterday with no page (`.noPage`), a past page in Trash
    (`.inTrash`): `laterDayPromptView.isHidden`, `factsModel.laterDay.isEmpty`, no `Events` label handed for `.noPage`
    and `.inTrash`.
  - `a_later_page_in_trash_shows_the_later_day_and_create_page_makes_a_new_one`: a world where 11-29's page
    `day:2026-11-29` is in Trash: `content == .notYet`, the prompt shown (not "The page for … is in Trash."); the
    prompt's `Create page` (its configuration's primary action) with the server scripted to answer `ensure-day` with a
    page `day:2026-11-29:2` (`applied(changes(…))`): `server.sent == [Command.ensureDay(11-29)]`; soon `content` is
    `.page` of `day:2026-11-29:2`.
  - `the_headers_height_follows_the_prompts_failure_line`: offline (no answer scripted: the existing test's way):
    `Create page`: soon `emptyState?.secondaryText == "Couldn't create a page · try again"`; soon `headerLayouts` one
    more and `laterDayPromptView`'s height greater than before; the first guest row's top at or below the header's
    bottom.
  - `create_page_on_decides_from_the_content_then`: the screen showing today; `createPage(on: 11-29)` with
    `open(11-29)` in the same turn: one `ensure-day` of 11-29 sent; a world where 11-29 has a live page:
    `createPage(on: 11-29)` sends nothing; `running` set (a first `createPage` held by `server.holdCommands()`): a
    second sends nothing; a day that became today by the clock (the model's today moved to 11-29 with `checkToday`):
    nothing sent by `createPage` (the screen's own ask for today's page is the engine's, not this).
  - `create_page_with_the_screen_off_its_window_draws_the_day_as_it_appears`: an `AppTabBarController` with the Tasks
    tab selected (the day screen's view not in the window): `dayScreen.open(11-29)`, `dayScreen.createPage(on: 11-29)`
    with commands held: `ensure-day` sent; then the Today tab selected: soon the prompt drawn with its button's
    `showsActivityIndicator` and `isEnabled == false`; released with the page: soon `.page`.
  - `LaterDayVoiceOverTests.planned_or_due_this_day_is_a_header` (runs only when asked, with the same switch as
    `TasksVoiceOverTests`, `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`, and its way of turning the app's accessibility on and
    putting it back, `TasksVoiceOverTests.swift:84-105`, moved into a small shared helper in `native/Tests` unchanged):
    on 11-29, walking the strip's host view as VoiceOver walks a container, the element labelled `Planned or due this
    day` has `.header` in its traits, and the row after it is `Water the ferns, Due Sun`. A hosted SwiftUI view hands a
    unit test no element otherwise (1e.1, Task 7), so the default suite does not pin it; Task 10's VoiceOver check does.
  - `DayContentTests.a_later_day_whose_page_is_in_trash_has_not_happened`: a page of tomorrow with a trash stamp:
    `.notYet`; `a_day_whose_page_is_in_trash_says_so` and the today case unchanged.
  - `DayNavigationTests.create_page_on_a_future_day_says_it_could_not_create_when_offline` passes unchanged.
  App unit test command with `LaterDayTests` and `DayContentTests`. Expected: fails to compile (the accepted red).
  Commit `test(native): the day screen's later day: the prompt in the header, its to-dos and events (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Planned or due this day` where it shows; `:44` and `:64` read
  "today or an earlier day" for the Trash state; the later day's events rows under the quiet `Events` label.
  `native-parity.md:27`: the later day's lists are built (D33), and "a page in Trash with Restore and Add a new page"
  holds for today and earlier days.
- [ ] **Step 4:** Before running: `grep -n "notYet\|tomorrow" native/Tests/DayNavigationTests.swift
  native/Tests/DayFactsViewTests.swift native/Tests/DayHeaderViewTests.swift native/Tests/EventRowsScreenTests.swift`;
  any assertion that read the later day's prompt in the background (`emptyView` in `backgroundView`) on `.notYet` is
  this task's expected change: updated, named with its reason under "Decisions made while building"; any other failure
  is a regression, fixed in the code. Then the app's unit tests in full; the Mac Catalyst build; then, alone, inside
  the lock, the typing budget once. Expected: pass; every median under its limit. Write the medians, the date and the
  commit under "Cost, measured", "### Task 7, the typing budget".
- [ ] **Step 5: Commit** `feat(native): a later day without a page shows its prompt, its to-dos and its events`.

### Task 8: UI: the Calendar's prompt and `Create page`

**Files:**
- Modify: `…/DaythreadUI/CalendarViewController.swift` (the prompt; `onCreatePage`; the alert dismissed on an account
  change), `…/DaythreadUI/AppTabBarController.swift` (`createPage`), `native/Tests/CalendarScreenTests.swift` and
  `native/Tests/AppTabBarTests.swift` (tests added), `docs/design/native-system.md` (the prompt, its buttons, D29, D32)

**Interfaces:**
- Consumes: Tasks 6, 7 (`DayViewController.createPage(on:)`); `DayTitle.text`.
- Produces:

```swift
extension CalendarViewController {
  /// The prompt of an unopened day (§16.6): `UIAlertController(title: "\(DayTitle.text(for: day)) hasn't happened yet",
  /// message: nil, preferredStyle: .alert)`, `Cancel` (`.cancel`, writes nothing) and `Create page` (`.default`, the
  /// `preferredAction`), made under the owner shown; `Create page` calls `onCreatePage?(day)` only while
  /// `model.state.owner` is that owner. Presented by the screen.
  func presentPrompt(for day: LocalDate)
}
// CalendarViewController: `var onCreatePage: ((LocalDate) -> Void)?`; a selection of an unopened day's header calls
// `presentPrompt(for:)`; `accountChanged()` also dismisses a presented `UIAlertController`.
// AppTabBarController: `calendarScreen.onCreatePage = { [weak self] in self?.createPage($0) }`;
//   func createPage(_ day: LocalDate)   // openDay(day), then dayScreen.createPage(on: day)
```

- [ ] **Step 1: Write the failing tests:**
  - `CalendarScreenTests.an_unopened_header_presents_the_prompt`: 11-28's header selected: soon `presentedViewController`
    a `UIAlertController`, style `.alert`, title `\(DayTitle.text(for: 11-28)) hasn't happened yet`, message nil,
    actions `["Cancel", "Create page"]` with styles `.cancel` and `.default`, `preferredAction` titled `Create page`.
  - `cancel_sends_nothing`: the `Cancel` action's handler run (as 1e.1's `More` tests run an alert's action, after the
    alert has gone): soon no alert presented, then `turns()`: `server.sent` unchanged, `onCreatePage` never called.
  - `another_account_by_the_tap_sends_nothing_and_says_nothing`: the prompt shown; the state under owner `two` (its
    load scripted after the earlier calls were answered): the alert dismissed; a `Create page` handler kept from before
    and run: `onCreatePage` never called, nothing sent, no notice.
  - `AppTabBarTests.create_page_shows_the_day_and_sends_ensure_day_once`: through the tab bar, Calendar selected;
    every earlier call sent and answered (the save on leaving Today included: the test waits for `server.sent` to hold
    it before scripting); `ensure-day` scripted with the page `day:2026-11-28` (`applied(changes(…))`) and commands held;
    11-28's header, then `Create page`: `selectedTab` the Today tab; soon `dayScreen.date == 11-28` and the prompt's
    button `showsActivityIndicator`; `server.sent` holds exactly one `{"type":"ensure-day","date":"2026-11-28"}`;
    released: soon `dayScreen.content` is `.page` of `day:2026-11-28`.
  - `AppTabBarTests.a_failed_create_page_says_so_on_the_day_screen`: offline: `Create page`: soon the day screen's
    `emptyState?.secondaryText == "Couldn't create a page · try again"`, its button enabled.
  - `AppTabBarTests.a_page_made_meanwhile_sends_nothing`: the prompt shown for 11-28; a state with 11-28's page (made
    elsewhere) applied; `Create page`: the day opened, then `turns()`: no `ensure-day` sent.
  App unit test command with `CalendarScreenTests` and `AppTabBarTests`. Expected: fails to compile (the accepted red).
  Commit `test(native): the Calendar's prompt and Create page (red)`.
- [ ] **Step 2:** Implement. In `native-system.md`: the prompt's title (D29: the reader's language; the web's `Tue, Dec
  1 …` in `en-US`), `Cancel`, `Create page`, and that a tap outside does not dismiss it; `Create page` opens the day and
  makes the page there (D32).
- [ ] **Step 3:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Commit** `feat(native): a later day's prompt on the Calendar, and Create page on the day screen`.

### Task 9: On the simulator, and the record

**Files:**
- Modify: `native/UITests/Launch.swift` (first, alone: `require`, `requireSoon`, `markSeedChanged(_:page:)`,
  `seedChangedMark(page:)`, `RestoreFailed` and `SeedChanged` moved in, internal, unchanged but for the mark's page id
  as a parameter), `native/UITests/TasksUITests.swift` (the moved members deleted; its calls pass
  `page: "tasks-seed-changed"`; nothing else), `native/scripts/ui-test.sh` (the header's comment and its list, `:2-35`;
  `calendar_port=3748` beside the others, `:43-49`; the port-in-use loop; `start calendar $calendar_port
  DAYTHREAD_AUTH=off` and `wait_for $calendar_port 200`; the seed's heredoc `CALENDAR` after `TASKS`, writing its today
  to `$work/calendar-today` and checked equal to `$today` as the Tasks seed's is, echoing `ui-test: seeded the calendar
  on $calendar_port`; the `--serve` banner; `TEST_RUNNER_DAYTHREAD_CALENDAR_SERVER_URL`), `native/README.md`,
  `docs/plan/native-parity.md`, `docs/design/native-system.md`, `PRODUCT.md`, `docs/plan/native-phase-1e2.md` (Status)
- Create: `native/UITests/CalendarUITests.swift`, `tests/evidence/native-phase-1e2/*.png`
- Modify also: `native/UITests/Launch.swift`'s `Words`: two helpers, year-free, as the Calendar's header never shows a
  year: `fullWeekday(_ today: Date, adding: Int) -> String` (`"EEEE"`) and `calendarMonthDay(_ today: Date, adding:
  Int) -> String` (`"MMM d"`, never the year: `Words.monthDay` adds one across New Year, `Launch.swift:447-450`, which
  would break these tests from December 22). Nothing else of `Words` changes.
- `endTheAppFirstWhenDone` and `restoreWhenDone` (`TasksUITests.swift:612,617`, private) are COPIED into
  `CalendarUITests`, not moved: `restoreWhenDone` writes the class's own `seedChangedBy` (`:625`), which stays one per
  class (Corrections), and an `XCTestCase` extension method of that name would collide with the private copies Morning
  and Draft keep (`MorningUITests.swift:608`, `DraftUITests.swift:1260`), as 1e.1's Task 11 copied it.

**The seed** (3748, sign-in off, a heredoc of the server's own commands following the 3747 seed's helpers exactly:
`read`, `post`, `send`, `taskId`, `save`; `today` from the workspace's zone; dates `T±n` as that seed computes them).
`ensure-day` for T-1, T and T+1; `create-document` `Errands` (`pageId` `calendar-errands`); `add-task` for: `Pack the
bag` (today's page, `plannedOn` T), `Book the flights` and `Renew the passport` (T+1's page, `plannedOn` T+1; the second
`deadlineOn` T-1), `Pay the rent` (`Errands`, `deadlineOn` T+1), `Water the ferns` (`Errands`, `deadlineOn` T+3). Then
one `save` of today's page whose blocks are, in order: a heading `Notes`; paragraphs `Wrote the plan` and `Called Lu`;
a paragraph with the words `Dentist ` and a `dateMention` chip of T+3 at `10:00` (as the 3743 seed's `morning-events`
save writes one), so its place reads `· Notes` (an event's section is the nearest top-level heading above its line,
`event-words.ts:59-63`) and the card still reads the first two lines; then a heading `Plan` and `Pack the bag`'s row as
the page held it (the coordinator's ruling; Corrections). Every paragraph's `content` is a list of items (`{ type:
'text', text, styles: {} }`, the chip's object), never a bare string, which reads as no words. One `save` of T-1's page holding a
paragraph `Read the news`. Nothing on T+3 or T+5 and no page before T-1.
What the Calendar shows from T: T's card `Wrote the plan · Called Lu` and `Pack the bag`; T+1's card `Book the flights ·
Renew the passport`, rows `Book the flights`, `Renew the passport` (`Was due <weekday of T-1>`, red), `Pay the rent`
(`Due tomorrow`); T+2 quiet; T+3 quiet with `Water the ferns`; the rest quiet. After `Earlier`: T-1 card `Yesterday` /
`Read the news` and `Task history not shown yet.`; T-2 `No page for this day · task history not shown yet.`

- [ ] **Step 1: The restore helpers moved** (first, alone): `TasksUITests` passes unchanged
  (`"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/TasksUITests`; the count as before). Commit
  `test(native): the seeded servers' throwing restores, shared from Launch.swift`.
- [ ] **Step 2: Write the UI tests** (`CalendarUITests`, its own `seedChangedBy` and `setUp` as Tasks', the mark's
  page `calendar-seed-changed`; each ending the app with `endTheAppFirstWhenDone`'s pattern; expected words from
  `Wrapper.today()` and `Words`):
  - **Every query for the Calendar's three controls is scoped to the list** (`app.collectionViews.firstMatch.buttons
    ["Today"]`): `app.buttons["Today"]` also matches the tab bar's `Today`, which is always hittable.
  - `test_the_ten_days_show`: the Calendar tab: `Calendar`; T's header (`Words.calendarMonthDay(today, adding: 0)`,
    ` · Today`, `Words.fullWeekday(today, adding: 0)`), its card, `Pack the bag`; T+1's three rows and their tags; T+3's `Water the ferns`; `Today` not
    hittable, `Earlier` and `Later` are.
  - `test_earlier_later_and_today`: `Later`: T+10's header first, `Today` hittable; `Today`: T's again; `Earlier`: T-1's
    card and both history sentences.
  - `test_a_header_and_a_card_open_their_day`: T+1's header: the Today tab selected and the day's title
    (`dayHeader(today, adding: 1)`); back on Calendar (the first day kept); T's card: today's title.
  - `test_a_later_days_prompt_and_cancel`: T+3's header: the alert's title `"<DayTitle of T+3> hasn't happened yet"`
    (`Words.fullWeekday(today, adding: 3) + ", " + Words.calendarMonthDay(today, adding: 3)`, the
    simulator's language English, as `DayTitle.text` words it there), `Cancel`, `Create page`; `Cancel`: no alert; the server holds no page of
    T+3.
  - `test_create_page_makes_the_page`: T+5's header, `Create page`: the Today tab shows T+5's day; the server holds a
    live page of T+5 (`requireSoon`); its restore, in the teardown from a nonisolated block: `require(["type":
    "delete-page", "pageId": <the page made>, "at": <now, ISO>])`, then `requireSoon` that no live page of T+5 is held.
    A page `day:<T+5>:2` from an earlier run is accepted (any `day:<T+5>` id).
  - `test_the_later_days_screen`: the Today tab's title picker, T+3 (`Words.calendarLabel`): `<DayTitle of T+3> hasn't
    happened yet`, `Create page`, `Planned or due this day`, `Water the ferns` with its tag, `Events`, the row `10:00 AM`
    `Dentist` `<today's longLabel> · Notes`; the row tapped: today's page, the `Dentist` line on screen.
  - `test_the_tab_tapped_again_goes_to_the_top_then_today`: `Later`, scrolled down; the tab tapped: the navigation bar's
    height back to its expanded height (read here, the CI rule), still from T+10; again: T's header first.
  - `test_the_calendar_as_it_looks`: screenshots (light: from T, from T after `Earlier`, the alert, the later day's
    screen; dark: from T; `accessibilityExtraExtraExtraLarge`, light, through the app's launch argument: from T, the
    controls in a column, a tag under its words; landscape, or the note that the simulator does not turn the app). A
    test that sets the appearance or orientation puts it back in a synchronous teardown block of its own; the task's
    last step, inside the lock, sets the simulator's `content_size large` and `appearance light`.
  - The existing `DayUITests` (one changed in Task 6) and `TasksUITests` pass.
- [ ] **Step 3:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/CalendarUITests`. Expected: pass at
  once; each test is then seen to fail once against the rule it pins turned the other way, a change not committed (an
  unopened day not quiet; the prompt's `Create page` not opening the day; `Earlier` moving by nine; the reselect rule
  off; the later day's rows absent; a card's preview of one line), each failure recorded under "Decisions made while
  building". Then `ui-test.sh` in full: every earlier UI test passes; `TypingFeelTests` within its budget. Commit
  `test(native): the Calendar tab on the simulator, by real touches`.
- [ ] **Step 4:** A defect found here in an earlier task's code is fixed with its own failing unit test first, in
  commits of its own.
- [ ] **Step 5:** The screenshots into `tests/evidence/native-phase-1e2/`; look at each and describe it plainly; say
  whether the Calendar matches the web's phone layout in arrangement (the pills as bordered buttons, D26; the header a
  list row, D27; the card on a grey rounded background with no line, D28; tags as words, D34; the square and tag level
  with the first line, D35), the alert (D29), the later day (D33), anything that cannot be told apart, and what the
  largest size draws.
- [ ] **Step 6:** The documents: every string of the table above in `native-system.md` (checked against §16.13);
  `native-parity.md` (the Calendar row built, with D26 to D35; the future day's row; the commands list: `ensure-day`
  from the Calendar's prompt, by the day screen); `native/README.md` (the server on 3748, `CalendarUITests`, the
  Calendar measurements); `PRODUCT.md`; this plan's Status. Commit `docs(native): what phase 1e.2 holds, with
  screenshots`.

### Task 10: On his data

Nothing here is code, and Brian does the tapping: `Create page` writes to his real workspace, and those writes are his
to make. Nothing in Tasks 1 to 9 runs against production.

- [ ] A Debug build against production, signed in by him, beside the web's phone layout (`/calendar`): the ten days hold
  the same headers, cards, rows and tags in the same order; `Earlier`, `Later`, `Today`; `Loading calendar…` on a cold
  start with no copy.
- [ ] A scroll of the Calendar on his device with no hitch he can see; a header and a card opening their day; a later
  day's prompt, `Cancel`, and (his to make) `Create page`; the later day's screen from the picker; VoiceOver on a
  header, a card and a row; the largest text size. The cost line the Debug build logs against "Cost, measured".
- [ ] **Rulings he may overrule** (§16.15 and this plan's Questions): D30 (a day opens in the Today tab; no Back), D32
  (`Create page` opens the day at once and makes the page there), D29 (the system's centred alert, the day in his
  language, only `Cancel` closes it), D33 (the later day's prompt in the header, `Planned or due this day` as a strip
  group, the events under the quiet `Events` label), D31 (the tab keeps its first day; tapped again, the top, then
  today's ten), D28 (the card with no line around it), D27 (the header a list row, no chevron), D26 (bordered buttons;
  a column at the accessibility sizes), D34 (tags as words), D35 (the square and tag level with the first line); and
  Questions 9 (the alert's owner check), 10 (a day opens while an action is out elsewhere), 11 (`Create page` on a day
  that changed meanwhile opens it and says nothing), 16 (the later day reached by the picker). Record the results here
  and set the Status line.

## Order and independence

- **Task 1 first, alone, as its own pull request** (it touches `src/` and deploys). Task 3 needs its fixture files;
  nothing else does. A builder of Task 3 is given the COMMIT ID of Task 1 as merged on main.
- **Task 2 is the Tasks screen only** and can be built beside Task 1 (on `15907ce8`'s successor on main, given by commit
  ID).
- **Task 3 is the Core only**: after Task 1, beside Task 2.
- **Task 4** needs Task 3. **Task 5** needs Tasks 2 and 4 (the head it measures holds both), and stops the plan if a bar
  is missed. **Task 6** needs Task 5's bars met (or the controller's ruling) and Task 2. **Task 7** needs Tasks 3 and 4
  and can be built beside Tasks 5 and 6 (it edits the day screen, the header, the strip and `DayGuests`; Task 6 the tab
  bar and the Calendar's files); its Step 1 runs on the simulator, inside the lock, like any `xcodebuild`. **Task 8**
  needs Tasks 6 and 7. **Task 9** needs all. **Task 10** is his.
- **Every merge between tasks is named by commit ID**, never by branch name: a builder starting Task 6 is told "start
  from `<sha>`", and one merging Task 7's work into it "merge `<sha>`".
- **"Cost, measured" has one sub-heading per task** (`### Task 5, …`, `### Task 7, …`): Tasks 5 and 7 may be built side
  by side, each writes only under its own, and a merge keeps both.
- **This plan itself** is edited by Task 2 ("Decisions made while building": the counts), Task 5 ("Cost, measured"),
  Task 7 ("Cost, measured": the budget; "Decisions made while building": Step 1's form), Tasks 6, 8 and 9 ("Decisions
  made while building", each its own entry) and Task 9 (Status): each in its own section, in task order.
- **`docs/design/native-system.md`** is edited by Tasks 4, 6, 7, 8 and 9: each adds only its own paragraph under the
  entry it names, so tasks built side by side merge without a conflict. **`CalendarFixtures.swift`** by Tasks 4 and 6
  (the `CalendarScreen` fixture), 8 (members added, Task 6's tests kept passing). **`AppTabBarController.swift`** by
  Tasks 6 then 8. **`native/README.md`** by Tasks 5 then 9.
- **"Beside" means editing.** Every verification step runs `xcodebuild` on the one shared simulator inside the lock, so
  the steps of tasks built side by side run one after another; tasks built side by side are in worktrees of their own
  (they share `native/DerivedData/{app,catalyst}` otherwise).
- **Two pull requests**: Task 1 alone, then Tasks 2 to 9.

## Not in 1e.2 (§16.12), one line each

- **A past day's to-do history**: the web does not have the query and says so in words.
- **Acting on a Calendar row** (a tick, a menu): the web's row is read-only.
- **Events on the Calendar**: the web's Calendar shows none; the day screen does.
- **A Back from a day to the Calendar** (D30), and the web's desktop popover form of the prompt.
- **The tab's dot for a page with words not saved** (B40): the Today tab's status line and held button say it (D17).
- **`Reminders are off · Turn on here`** under a later day's events rows: the app has no reminders (1g).
- **One index shared by the screens**: Tasks and the Calendar each build their own while shown; only one is shown at a
  time.
- **1e.1's four leftovers** (its plan's "Left after the fix wave"): not touched; §16 takes none up.
- **1e.3** (`Repeat…`, `Blocked by…`): stays as §15.13 outlines it.
- **A month grid** (D14): not the web's phone layout.

## Cost, measured

### Task 5, the Calendar at a year's size

**Conditions (2026-12-05, 23:16 to 23:46 MST).** Apple M4, 10 cores, 24 GB; Xcode 27.2; the iPhone 17 simulator on iOS
26.5; Debug builds; every run in the lock, each sampled every 20 seconds for another running `xcodebuild` (by process
name): none was seen during any counted run; the other builders' shells waited for the lock meanwhile. Load average
21 at the sitting's start, falling to 5 to 9; 7 to 9 for Steps 2 and 3. Trees: base `fee236f8` (main after 1e.1, the
commit this slice branched from), head `bc5d111c` (Task 4's head `f895c8be` plus this task's test commit; no code of
the app differs). Each tree built once (`build-for-testing`, its own derived data), then run with
`test-without-building`. Medians of five runs, ms. Every run made is below, counted or not.

**What was found, what fixed it, the bars now.** The first measurement (below, kept as it was) met two bars and
**missed the third by about 2.4 seconds**: a row's tag changed in place took 2,404 to 2,516 ms on the brief's fixture
against 16 (met on the spread variant, 9.8 to 10.8). The cause, measured by stages: `CalendarList.apply`'s
`changedItems` searched the old day's rows from the first, once per row, quadratic in a day's rows (2,371 of 2,373 ms).
**Fixed by Task 4's fix round, `3a18fdb5`** (red `a3029d01`), merged here by id as `9f5b242b`: a day's rows are compared
pairwise by place when the same to-dos sit in the same places, otherwise through one dictionary a day keyed by `RowID`,
one lookup a row. **The bars after the fix** (Debug, simulator; "After the fix" at the end): off-main reading, 150 ms:
**met** (98.3 to 99.7); first `apply` and layout, 100 ms: **met** (29.1 to 30.3); a row's tag changed in place, 16 ms:
**met** (7.5 to 8.0 on the brief's fixture, about half the bar; 2.35 to 2.38 spread); a to-do ticked leaves (no bar):
34.9 to 37.0 ms, beside 1e.1's accepted 34 to 40.

*Step 1, the day screen, old fixture, budgeted* (`TypingFeelTests`: the two typing tests,
`test_the_strips_facts_on_a_large_workspace` and `test_the_tasks_reading_on_a_large_workspace`; events `few`, moves
`none`; one hold of the lock, 23:23:58 to 23:34:07, base then head, back to back; typing ms per keystroke, then the
state drawn, the first state drawn, and the strip's index, not budgeted):

| Run | 300 lines | 10 lines | state drawn, 300 / 10 | first state drawn, 300 / 10 | strip's index |
|---|---|---|---|---|---|
| base 1 placed | 8.737 | 3.973 | 175.5 / 98.7 | 812.1 / 341.0 | 62.5 |
| base 2 off | 8.685 | 3.779 | 143.8 / 76.7 | 344.5 / 184.7 | 58.5 |
| base 3 placed | 8.689 | 3.990 | 176.0 / 98.9 | 530.5 / 345.6 | 60.1 |
| base 4 off | 8.728 | 3.837 | 145.5 / 77.1 | 353.2 / 182.1 | 61.5 |
| head 1 placed | 8.690 | 3.963 | 170.4 / 99.2 | 831.1 / 351.3 | 59.1 |
| head 2 off | 8.748 | 3.994 | 145.1 / 78.0 | 575.8 / 187.6 | 61.0 |
| head 3 placed | 8.679 | 3.981 | 170.3 / 99.0 | 536.0 / 342.5 | 60.8 |
| head 4 off | 8.808 | 3.873 | 145.3 / 77.2 | 390.4 / 186.6 | 61.2 |

All eight passed the budget (10.56 / 4.01). Head against base, by variant: placed 8.690 and 8.679 against 8.737 and
8.689, 3.963 and 3.981 against 3.973 and 3.990; off 8.748 and 8.808 against 8.685 and 8.728, 3.994 and 3.873 against
3.779 and 3.837. No difference beyond the runs' own spread (within a run, 0.1 to 0.8 ms at 300 lines and 0.5 to 0.85 at
10). **The 10-line medians read 3.96 to 3.99 with the draft placed, on both trees: within 1 percent of the limit**
(1e.1's last verification read 3.44 and 3.46, its Task 8 3.75 to 3.93); the cause is not measured, and base and head
read alike. The state drawn reads the same on both trees, as do the strip's index (58.5 to 62.5) and the first state
drawn, which is one sample per run (head 2 off's 575.8 against 344.5 to 390.4 for the other three `off` runs is a single
reading, not repeated). The tasks reading, index reusing / `Open` / `Upcoming` / the two state sums, brief's fixture:
base 78.1 / 47.6 / 88.2 / 125.8, 167.2; 77.0 / 46.6 / 86.4 / 123.9, 163.4; 78.7 / 47.3 / 87.0 / 128.2, 167.3; 78.7 /
47.1 / 87.2 / 125.9, 165.3; head 79.0 / 47.9 / 88.7 / 126.9, 167.4; 78.2 / 46.5 / 87.9 / 124.7, 166.1; 78.1 / 47.0 /
88.7 / 124.9, 165.2; 78.1 / 47.2 / 88.4 / 125.9, 166.4; the index whole 197.3 to 201.9 (base), 198.2 to 203.1 (head).
Spread, state sums `Open`, `Upcoming`: base 127.5, 165.8; 127.2, 162.5; 130.4, 167.0; 128.6, 165.7; head 131.2,
167.5; 129.3, 168.7; 130.6, 167.8; 137.3, 185.5 (the last run high in every stage). So `due(on:)`'s append is not seen
in any of these within the runs' spread; that it is one dictionary append per to-do with a Due date is read from the
code, not timed alone.

*The fixture's days* (`largeWorkspace(tasks: true)`, ten days from 2026-11-25; measured on the first run, then pinned
in the test): rows by day 10, **2,910**, 5, 5, 5, 5, 5, 5, 5, 5; a card on all ten days. **Tomorrow's count is
`Upcoming`'s 2,910**, not another number as the brief expected: every to-do but the 100 due yesterday is due tomorrow
(`todo(…)`'s default), so the to-dos that only start tomorrow are due tomorrow too. A throwaway check (below) read the
two sets of ids as the same: none of the Calendar's 2,910 missing from `Upcoming`'s first date and none the other way;
the 100 set aside are among them (the Calendar does not read `paused`); tomorrow's page plans 5 of them. The spread
variant (`spreadingDueDates`): 10, 54, 54, 53, 54, 54, 54, 54, 54, 54; a card on all ten.

*Step 2, the off-main reading* (`test_the_calendar_reading_on_a_large_workspace`, on a detached task; four
invocations, 23:43:35 to 23:45:50, each its own hold of the lock, the other builders waiting; medians of five, ms):

| Invocation | index whole | index reusing | days (`CalendarDays.of`) | **state (reusing + days)** (runs) | spread: reusing / days / **state** |
|---|---|---|---|---|---|
| 1 | 196.1 | 77.7 | 21.4 | **99.1** (99.9 99.1 99.6 97.6 96.8) | 77.5 / 4.8 / **82.2** |
| 2 | 214.3 | 84.4 | 22.7 | **107.0** (110.8 105.4 106.7 108.8 107.0) | 85.1 / 4.8 / **90.1** |
| 3 | 215.1 | 84.7 | 22.1 | **106.7** (107.4 104.7 105.4 110.9 106.7) | 84.7 / 5.2 / **89.9** |
| 4 | 226.9 | 92.4 | 23.0 | **115.4** (116.5 110.4 131.6 113.6 115.4) | 86.1 / 5.4 / **91.5** |

Two earlier runs, not counted (the first, at 23:16, failed its row assertion before the counts were pinned; the second
ran beside the throwaway test below): states 100.0 and 98.5, spread 83.7 and 82.6. **Bar 150 ms: met**, 99.1 to 115.4
(23 to 34 percent under; within 30 percent of it, hence four invocations). Beside 1e.1: the index reusing 77.7 to 92.4
against 72 to 82 then (invocations 2 to 4 read about 7 to 15 ms higher than the first in every stage, the index whole
too, on the spread variant as well: the machine, not the Calendar; not measured further). The days cost 21 to 23 ms
with tomorrow's 2,910 rows (a tag and `deadlinePassed` per row), 4.8 to 5.4 with 54 a day.

*Step 3, the main actor* (`test_the_calendar_list_on_a_large_workspace`, `CalendarList` in `testWindow(width: 402)`,
each run a new list; the same four invocations; medians of five, ms). The brief's fixture: 2,981 items, tomorrow 2,910
rows. The tag: tomorrow's first planned to-do given the Due date 2026-12-20, after the ten days (it stays listed by
tomorrow's plan, with another tag); the test asserts no new snapshot and that its row alone is reconfigured. The tick:
the last past to-do due tomorrow and not planned there, ticked; one new snapshot.

| Invocation | first apply and layout | **a tag changed: apply + layout** (runs) | a to-do ticked leaves | spread: first / **tag** / tick |
|---|---|---|---|---|
| 1 | 30.4 | **2,404.0** (2,404.0 2,412.8 2,363.3 2,486.2 2,364.4) | 2,422.3 | 19.1 / **9.8** / 12.3 |
| 2 | 35.8 | **2,442.8** (2,401.5 2,442.8 2,394.3 2,536.7 2,491.9) | 2,423.0 | 23.8 / **10.7** / 12.9 |
| 3 | 37.6 | **2,515.0** (2,518.9 2,515.0 2,484.2 2,735.7 2,509.3) | 2,495.4 | 24.7 / **10.7** / 12.9 |
| 4 | 38.1 | **2,515.9** (2,552.0 2,515.9 2,513.2 2,506.4 2,516.9) | 2,503.8 | 25.7 / **10.8** / 13.1 |

The layout after the tag's `apply` is 0.04 to 0.07 ms; the tag's cost is `apply`. The run at 23:16 (not counted, above):
first 29.8, tag 2,394.9, tick 2,423.8; spread 18.3, 9.9, 12.1. The first run of each process's first list reads 59 to
217 ms (the first cells of the process), as in 1e.1. **Bar 100 ms, the first layout: met** (30.4 to 38.1; spread 19.1
to 25.7). **Bar 16 ms, a tag changed in place: MISSED on the brief's fixture** (2,404 to 2,516 ms); **met on the spread
variant** (9.8 to 10.8, 32 to 39 percent under: four invocations). **A to-do ticked leaves** (stated, no bar): 2,422 to
2,504 ms on the brief's fixture, 12.3 to 13.1 spread; 1e.1's accepted membership change was 34 to 40 ms.

*The cause, measured by a throwaway test* (not committed, kept out of the repository: `CalendarList.items(of:)` and
`changedItems(from:to:)` copied from `f895c8be`, the row loop timed alone, then the data source's calls made on a list
applied as the test does; one invocation at 23:20, five runs, the same fixtures, medians ms):

| Stage of `apply` | brief's fixture, tag (in place) | brief's fixture, tick (snapshot) | spread, tag | spread, tick |
|---|---|---|---|---|
| the items of the new days | 0.38 | 0.37 | 0.07 | 0.07 |
| `changedItems` | **2,371.5** | **2,374.7** | **7.9** | **7.7** |
| of it, the rows' loop | 2,371.4 | (not split) | 7.8 | (not split) |
| the shown snapshot taken, compared with the items | 2.5 | | 0.4 | |
| reconfigure and the data source's apply | 1.8 | | 1.4 | |
| a new snapshot built / the kept set / the data source's apply | | 9.2 / 3.4 / 10.8 | | 1.4 / 0.3 / 2.7 |
| the whole `apply` (the real one, same runs) | 2,373.2 | 2,393.9 | 10.1 | 13.0 |

For each row of a day, `changedItems` finds the old day's row of the same id with `was.rows.first { … }`, a linear search
from the first, comparing `RowID`s by their code units: with the rows in the same order, row *i* is found after *i*
comparisons, so a day of *n* rows costs about *n*²/2 of them. 2,910 rows: about 4.2 million, 2,371 ms (0.56 µs each);
the spread's ten days of 54: about 14,600, 7.8 ms (0.53 µs each); the same cost per comparison, as a quadratic gives.
Both paths pay it (the snapshot path computes the changed items too). Without it the tag's `apply` would be the
items, the compare and the reconfigure, about 4.7 ms, plus whatever replaces the search. As a diagnostic only, the same
answer with the old day's rows put in a dictionary by `RowID` first read 11.8 ms (spread 1.8): `RowID`'s hash combines
every code unit of the id, one `Hasher` call each, in Debug. The tick's snapshot path without the search is about 24 ms
(build, kept set, data source), under 1e.1's 34 to 40. Neither remedy is built: one is what 1e.1's Task 8 part B built for
`TasksList` (when the new days hold the same items in the same places, compare each day's rows pairwise, no
lookup), the other a dictionary for days whose rows changed; their figures are estimates from these stages, not
measured as a whole.

*The app's unit suite* (`test-without-building -only-testing:DaythreadTests`, each alone in the lock): Task 4's head
`f895c8be`, 23:49 to 23:57: `Test run with 685 tests in 53 suites passed` (with `SoonTests`' one known issue) and 26
XCTest tests, 5 skipped; this head `bc5d111c`, 23:57 to 00:06: 685 in 53 and 28 XCTest tests, 5 skipped (the two new
measurements). The two new tests fail only on counts of work: a day's rows or the days with a card other than pinned,
a tag that did not change, the tick not leaving, or another `apply` path (`snapshotsApplied`) or another set of items
redrawn than the retagged row; never on a time.

**After the fix (2026-12-06, 01:37 to 01:50; head `9f5b242b`, this branch with `3a18fdb5` merged by id; same machine;
one build, then each run its own hold of the lock, no other `xcodebuild` running in any; load average 19 falling to 7,
the first three invocations right after the build; VS Code's plugin helper seen at 100% of one core at 01:41).** Three
invocations of the two Calendar measurements, medians of five, ms:

| Invocation | reading: state (reusing + days), spread | first apply and layout, spread | **a tag changed in place: apply + layout** (runs) | spread: **tag** | a to-do ticked leaves, spread |
|---|---|---|---|---|---|
| 1 | 99.7, 83.2 | 30.3, 19.6 | **7.96** (8.26 8.00 7.96 7.36 7.61) | **2.38** | 37.0, 5.0 |
| 2 | 98.7, 83.9 | 29.2, 18.2 | **7.70** (7.88 7.70 7.72 7.62 7.42) | **2.35** | 35.2, 5.0 |
| 3 | 98.3, 83.8 | 29.1, 18.6 | **7.53** (7.99 7.96 7.40 7.28 7.53) | **2.38** | 34.9, 4.9 |

The reading's parts: index reusing 77.7 to 78.9, days 20.6 to 21.2 (spread 4.7 to 5.0), as before the fix (the fix
touched only the list). **A tag changed in place: met**, 7.5 to 8.0 ms against 16 (from 2,404 to 2,516 before), about
half the bar, so three invocations; spread 2.35 to 2.38 (from 9.8 to 10.8). **A to-do ticked leaves**: 34.9 to 37.0 ms
(from 2,422 to 2,504), the snapshot path; 1e.1's accepted 34 to 40 for a change of the listed rows, and about what the
stages above put it at without the search (24) plus the dictionary path's lookups, which were not timed alone here
(the day's rows are 2,910 then 2,909, so not in the same places). Spread 4.9 to 5.0 (from 12.3 to 13.1). The tests'
path assertions held in every run (no snapshot for the tag, the retagged row alone redrawn; one snapshot for the tick).

*The typing budget on the merged head* (budgeted, `placed`, events `few`; ms per keystroke 300 / 10 lines, limits 10.56
/ 4.0065): **merged run 1 (01:38, right after the three Calendar invocations, load 14 falling to 8): 8.727 / 4.008,
the 10-line median OVER its limit by 0.0012 ms, the test failed**; merged run 2 (01:40): 8.639 / 4.002, passed. Then,
to tell the tree from the machine, base `fee236f8` and the merged head interleaved, each alone: base 8.816 / 3.989,
merged 8.655 / 3.720, base 8.023 / 3.620, merged 8.069 / 3.718; all passed. Base and head read alike pair by pair; the
10-line medians move by 0.3 ms between runs of the same tree as the load falls. The merged code changes nothing on the
day screen's keystroke path (`CalendarList` only), read from the diff. So the one failed run is put down to the
machine's state, not the change; but the 10-line budget has little headroom on this Mac today (3.6 to 4.0 against
4.0065 on both trees), and that is not explained by measurement.

*Not proven:* Release builds; a device; the Calendar on the screen's own reader (a detached task here); a real year's
spread of due dates (the brief's fixture puts 2,910 rows on one day, the spread variant 54 a day); why the 10-line
typing medians read within 1 percent of their limit on both trees today.

### Task 7, the typing budget

2026-12-06, on `a966f8bd` (Task 7's `feat`), `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, two runs back to back inside one
taking of the simulator's lock (01:41 to 01:45), no other `ui-test.sh` or test run of another builder in it; the
machine's other processes were not stopped (6 to 8 command lines naming `xcodebuild` were counted during the runs, my
own run's processes among them, so "alone" is the lock's, not proven idle). Both `** TEST SUCCEEDED **`:

| Medians, ms per keystroke to the list laid out | Run 1 | Run 2 | Limit | 1e.1's last |
|---|---|---|---|---|
| 300 lines | 8.599 | 8.419 | 10.56 | 7.853, 8.004 |
| 10 lines | 3.917 | 3.776 | 4.01 | 3.438, 3.456 |

Under both limits; the 10-line figure is 0.09 and 0.23 under, about 0.3 to 0.5 above 1e.1's. Read from the code, not
measured: this task adds nothing on a keystroke's path (the prompt, `Planned or due this day` and the later day's events
rows are set when a state is drawn; `document.onTyped` and the list's own path are unchanged, and the measured page is
today's, where `laterDay` is empty and the prompt hidden), so the rise is taken as the machine's, not this task's; a
base run in the same sitting was not made.

### The typing budget on the whole branch

- Task 9's whole `ui-test.sh` run on `a09b2743` read the 10-line median at 4.014 ms against 4.0065 (`TEST FAILED` for
  that one test), inside the run, with the unit suite's build load beside it.
- Task 5's builder read base (main, `fee236f8`) against the merged head interleaved, each alone: base 8.816 / 3.989,
  head 8.655 / 3.720, base 8.023 / 3.620, head 8.069 / 3.718 (300 lines / 10 lines, ms): alike pair by pair.
- The coordinator's reading on the integration head `48c51a28`, 2026-12-06 04:50 to 04:54, alone inside the lock,
  budgeted, twice, with a standing load average of 4.6 to 8.8 from other applications on the Mac: 300 lines 8.268 and
  8.071 ms (limit 10.56); 10 lines 3.629 and 3.709 ms (limit 4.0065); both runs `TEST SUCCEEDED`.
- The reading of it: no regression; the 10-line figure has less room on this Mac than in 1e.1 (3.44 and 3.46 then)
  under the standing load, and a run with another build beside it can read over the limit. Nothing new is on a
  keystroke's path: on a day with a page the day screen's new per-state work is an empty-array compare and hiding a
  hidden view.

## Decisions made while building

Each with its reason and what it costs if it is wrong.

(Written by the builders, each task its own entry, in task order.)

### Task 2

**Counts.** Before any edit (`00c1d248`, the app unit suite in full, one run): `TasksScreenTests` 21,
`TasksActionTests` 34, `TasksListTests` 27, `DraftAskTests` 30 (`AppTabBarTests` 9); Swift Testing's line `Test run
with 655 tests in 49 suites passed`. After the lift (the same command): the four 21, 34, 27, 30 (`AppTabBarTests` 9),
`OffMainReaderTests` 8, `LargeTitleTopTests` 1; `Test run with 664 tests in 51 suites passed` (655 + 9). `git diff
--stat 00c1d248 --` the four suites and `TasksFixtures.swift` prints nothing; `TasksViewController+Actions.swift` and
`AppTabBarTests.swift` are not touched either.

**Where the code and §16.9 / the brief differ, the code kept** (line numbers of `TasksViewController.swift` at
`00c1d248`):

- **The order of a read result's record and the screen's work.** §16.9 says the reader records (`shown`,
  `appliedOwner`, `readingsApplied += 1`) and then reports through `applied`. The code applied the lists first (the kept
  `Blocked by` lines, `list.apply`, `drawState`, `:286-296`) and recorded after (`:297-299`). The reader keeps the
  code's order: `applied(lists, owner)`, then the record. The one move left: the screen unhides its list inside
  `applied`, so before the three counters rather than after them (`:300`); nothing between reads either.
- **The account reset's order.** The code forgot `lastIndex`, `shown` and `lastAsked` at `:407-409` and `appliedOwner`
  at `:414`, after `selectedView`, `list.selectedView` and `drawState()`. `reader.accountChanged()` forgets the four at
  `:407`'s place, so `appliedOwner` goes three statements earlier; none of those three reads it.
- **What a reset leaves.** Neither the code nor the reader clears a reading in flight or a waiting ask (`readingOut`,
  `askWaiting`): a reading out across a reset still returns, is dropped by the owner check or overtaken, and records its
  index under the owner it was made for, never lent to another.
- **No workspace.** The screen still returns before asking while the state has no workspace (`:213-220`); the reader's
  own guard on `model.workspace` (forget the ask, `:244-247`) is kept as it was, and is also what an ask off the window
  meets.
- **Found by the review, each unobservable**: the ask key's owner now comes from a second read of `model.state` inside
  `reader.ask` (the screen's `updateProperties` reads it once for its own owner; both in the same turn, so the same
  value); the reader is created lazily, at its first use (an update, the appearance or a forward read; its state was the
  screen's own stored properties before); and
  `needsUpdate` reaches `setNeedsUpdateProperties()` through a closure that holds the screen weakly.

**Decisions the brief left open:**

- **`OffMainReaderTests`' index test goes beyond the brief's case.** As the brief words it (`accountChanged()`, then the
  owner `two`), the test passed with the owner rule removed (the index always lent: seen on the simulator), because
  `accountChanged()` drops the index anyway. The test now first reads under `two` with no `accountChanged()` (lent
  none: the owner rule), then again under `two` (lent: within an owner), then after `accountChanged()` (lent none).
  Each half was seen to fail against its rule turned (the index always lent; `accountChanged()` keeping it); the
  change is in the `feat` commit, after the red one: its new parts were seen failing against their rules (uncommitted)
  but were never committed red. If wrong: two readings more in one test.
- **The review's round (tests and comments only).** `LargeTitleTopTests` now checks that the 300-point scroll really
  collapsed the title (the expanded top exceeds the inset as it is, in the hosted window) and, in the scroll's own turn,
  that the offset was sent past `-expected`: with the growth term dropped from `scrollToLargeTitleTop` it fails.
  `of_several_asks_while_one_is_out_only_the_latest_is_read` (the waiting slot reads the latest ask, one reading more)
  fails when a second waiting ask is dropped; `a_reading_back_after_it_disappeared_is_applied` pins the rule as it is
  (the window gates a start, not an apply) and fails with a window guard before `applied`. Each is green on the code
  as built, so they were committed green, with these runs (uncommitted mutations) standing for the red. The seam's
  contract is written on the type (`accountChanged()` on every owner change, `appeared()` asking no update, a cheap
  `Asked` with no workspace, `shown` and `appliedOwner` still the previous ones inside `applied`).
- **Every other reader rule was seen to fail against its rule turned**, uncommitted, in one run: `work` never finding
  `.unchanged` failed `a_state_with_the_same_workspace_reports_nothing`; the owner check removed failed
  `a_reading_back_under_another_owner_asks_again`; `accountChanged()` keeping `shown` and `appliedOwner` failed
  `account_changed_forgets_shown_and_the_applied_owner`.
- **`TasksViewController.shown` is a computed forward** that builds the old tuple from `reader.shown` on each read
  (`still` reads it once per send). If wrong: a small value made per read; no workspace is compared or copied (it is a
  value with its own storage).
- **The reader holds the model strongly**, as the screen did; the screen holds the reader (`private(set) lazy var`,
  so its closures can name `self` weakly). The reader's `applied` drops the owner for Tasks: the hiding rule reads
  `reader.appliedOwner`. If wrong: nothing a person sees.
- **`OffMainReaderTests`' harness is `TasksScreen.harness()`** (the Tasks world signed in as `one`, Thursday noon), and
  its gate and recorder are private to the file (`ReadGate` is taken by `TasksScreenTests`). If wrong: a harness of
  its own.

### Task 3

- **The shared cases over the brief's literals.** `DayStateTests` pins `cases.count == 13` (the brief said 8; Task 1's
  review added `in-trash-later` and `a-later-page-in-trash-with-a-new-live-one`, its follow-up the three empty-stamp
  cases); `days.json` holds 6 cases, `preview.json` 15. Without ancestry Monday 11-30 is
  `["Water the plants", "Mend the fence"]` (the brief said `["Water the plants"]`; `Mend the fence`, set aside and due
  Monday, was added by the review and `paused` is not read). If wrong: two literals.
- **`CalendarDays.Relative.init?(_:today:)` is internal**, not in the brief's interface: `of` and
  `CalendarWordsTests` (every `cards` entry, through `@testable`) both need the relative word of a date. If wrong: it is
  made public when a UI task needs it.
- **`CalendarDays.of` takes the card's page by `dayPagePosition(on:)`, in range and of `dayPageId(on:)`'s id**: an
  index built from another workspace reads as no page rather than trapping or drawing another page's card (the `assert`
  on `hasAncestry` stays a debug check). If wrong: nothing; two comparisons a day.
- **`PagePreview.of` stops walking once it has `lines` lines** (same answer as the web's filter-then-slice, which reads
  every block); the cut walks scalars, so a surrogate pair split by the web's unit `max - 1` is dropped whole
  (`a-surrogate-pair-at-159`'s `app`). If wrong: none known; the case pins the cut.
- **A day page's trash stamp is read as the web reads it, everywhere in the Core (the coordinator's ruling after
  review).** The web's `isTrashed` is `Boolean(trashedAt)`, so a page stamped `""` is live: `dayPage` finds it, the
  server's `ensureDay` makes no second page, and the day screen shows it. `Page.isInTrash` (`Days.swift`) is now the one
  predicate behind `Workspace.dayPage`, `trashedDayPage`, `writtenDays` and its subpage check; `DayFacts.of` reads
  `workspace.dayPage` instead of its own copy of the rule. `TodoIndex`, `TaskLists`, `SkippedDays`, `DayDraft` and
  `LineTarget` already read `""` as live. Pinned by `day-page/cases.json`'s `an-empty-trash-stamp-is-live` and
  `an-older-page-in-trash-and-an-empty-stamp` (`DaysTests`, its skip removed) and `states.json`'s three
  `an-empty-trash-stamp-…` cases (`DayStateTests`). Nothing changes for a stamp that is absent or a real date. If
  wrong: one predicate in `Days.swift`. `writtenDays` and its subpage check follow the rule too, but no
  `written-days/cases.json` case holds a `""` page, so that part is unpinned (a later web case would pin it).
- **The sync engine follows the same rule (the coordinator's second ruling).** `Page.isInTrash` is public, and
  `SyncEngine.standing(of:)` reads it instead of `trashedAt != nil`: once the day screen showed a `""` page as live,
  a draft typed there would otherwise have been held as "in Trash" forever while the web saves to that page. No
  server command writes `""` (Restore deletes the field), so this reaches only imported or hand-made data, which the
  server itself treats as live. Pinned by `SyncEngineDraftTests`' `a_draft_on_a_page_with_an_empty_trash_stamp_is_saved_like_any_live_page`
  and `a_draft_on_a_page_in_trash_is_kept_and_not_sent`. No other source in `DaythreadSync` or `DaythreadUI` reads
  a stamp itself: they decide through the Core's `dayPage` / `trashedDayPage`. If wrong: one predicate.
- **The card's cut at 160 and a page card's own words left out (its children read) are now pinned**, by
  `days.json`'s `a-card-is-cut-at-160` and `preview.json`'s `a-page-cards-words-left-out-its-children-read`: a cut at
  120 or none, a card's words read and its children skipped each fail the suite (run once each, not committed).
- **Differences from the web that remain unpinned:** `due(on:)` keeps the first to-do of each id, as `task(_:)` does,
  where `getCalendarTasks` filters `state.tasks` and would list a later to-do of a duplicated id; `planRows(onPage:)`
  gives the first of two pages sharing an id, where the web reads the day page itself; a document with a node the Core
  cannot read previews as "" where the web previews the nodes it reads; and the surrogate half at the cut, which the
  app drops (recorded as `app` in `preview.json`, so pinned as a stated difference). If wrong: each a workspace no
  command makes, or one unit of a preview.
- **Costs.** `due(on:)`: one dictionary append per to-do with a Due date, in the `tasks` loop `init` already makes, for
  every index (the day screen's and Tasks' pay it; nothing else changes for them). `dayPagePosition(on:)`: one `Int`
  stored beside each `dayPages` entry, only with `ancestry` (Tasks pays one dictionary insert per day page; the day
  screen, built without ancestry, nothing). `CalendarTasks.rows`: the day's plan rows and due ids, each an index lookup;
  no search. `CalendarDays.of`: per shown day with a live page, one parse of that page's document for the preview (the
  index does not keep blocks), so at most ten parses a reading, off the main actor.

### Task 4

**Counts.** Before any edit (`c225799e`, Task 3 merged): the app unit suite `Test run with 666 tests in 51 suites
passed` (Swift Testing) and 25 XCTest tests (4 skipped); the Core's `swift test` 493 tests in 61 suites. After the `feat` commit: `685 tests in 53 suites` (19 new:
`CalendarLookTests` 6, `CalendarListTests` 13) and 26 XCTest tests (5 skipped: `CalendarListRenders` is the new one);
the Core's unchanged, 493 in 61; the Mac Catalyst build succeeds.

**Decisions the brief left open:**

- **The square's place: the glyph at the row's leading edge, then the web's 10-point gap** (`.calendar-task`'s
  `gap: 10px`), named `CalendarTaskRowLook.squareGap`, which the view draws and the drawn test adds to the glyph's
  width (a `squareTarget(glyph:)` that only the test called was removed in review); not Tasks' 44-point target with the circle centred. The square is no control, so it needs
  no target, and the web's square stands where its header starts. The words start about 32 points in at the default
  size (Tasks' 44). If wrong: one constant and one function.
- **The header's font is `header()`'s own text style resolved at the list's text size** (measured: the emphasized body,
  drawn `.SFUI-Semibold`, 17 points at the default size, 53 at AX5); a semibold part takes that font's descriptor with
  the semibold weight. As first built the weekday was drawn at that semibold font too, where the web's `.weekday` is
  regular (`styles.css:842`), since `Part`'s `semibold: Bool` could not say "lighter than the header".
- **Review round (the coordinator's rulings):**
  - **A. The weekday at the regular weight.** `CalendarDayLook.Part` has a `weight` of three values (`Weight.header`,
    the header's own; `.semibold`; `.regular`) in place of `semibold`: the date `.header`, the relative word
    `.semibold`, the weekday `.regular`, drawn from the body style's own font for the list's traits (not a weight trait
    added to the emphasized header font, which its text style may override). If wrong: one font.
  - **B. The history sentence at the subheadline** (the web's `.day-empty`, 15 pixels) in the secondary colour. If
    wrong: one font.
  - **C. In the controls' column a hidden `Today` takes no room**; in the row it keeps its place (so `ViewThatFits`
    measures the row as before). The drawn test reads the controls' cell shorter with `Today` hidden than shown at
    AX5. If wrong: one condition.
  - **The controls' buttons are about 33 points tall at the default size**, the bordered style's own (D26: "default
    shape and size"), under the 44-point guidance; left as the design has it, listed for his eye.
  - A text size change is recorded in `reconfiguredForTraits`, apart from `reconfigured` (as `TasksList`), so a list's
    first layout in a window no longer reads as an apply's redraw; a header or card cell whose day is gone clears its
    accessibility label and traits; `CalendarFixtures` takes `due:` (a to-do planned today and due on a later shown
    day is a row on each, pinning `RowID`'s date); the drawn test reads its side-bearing letters from the strings it
    draws and says what its height estimate assumes.
- **The card is a list cell subclass of its own, `CalendarCardCell`**, which sets its subtitle content and its
  background in `updateConfiguration(using:)` from its own layout margins (and again when they change). Measured: a
  plain list's cell has 16-point horizontal margins on the 402-point phone while the collection view's own
  `directionalLayoutMargins` read 8, so "the list's horizontal margins" are read from the cell. With the background
  inset by them and the content at its default margins, the words lay on the grey's very edge (x 16); the content's
  margins are now the cell's plus the web's padding (`.note-card`'s 14 and 16), the words at x 32. Pressed, the
  system's list highlight replaces the grey. If wrong: one padding; the card's words at the grey's edge.
- **A text size or Bold Text change reconfigures every item** (not in the brief): a header's and a card's fonts and a
  row's `accessibilitySize` are read when an item is configured. If wrong: the items reconfigured at a text size
  change only.
- **`apply`'s in-place rule** compares the shown snapshot's sections and items with the new days' (no new snapshot when
  equal), and redraws the items whose day's part changed, found by date (a dictionary of the old ten): the header on
  any change of its words or of `unopened`, or on another today; the card or history row when theirs changed; a row
  when its `Row` or its day's `unopened` changed. `reconfigured` is in the list's order. If wrong: an item redrawn
  more or less often; the tests pin the brief's three cases.
- **Test changes after the red commit** (in the `feat` commit): the tag's start under the words is compared as laid
  out, each ink start less its glyph's left side bearing (the tag's and the words' first letters, by Core Text): the
  ink alone read the tag at 90 and the words at 88 at AX5, 2 points apart from the bearings only; and the tag's rows
  are clamped so that a row shorter than its words fails the check instead of trapping (seen under the `lineLimit`
  mutation). `Ink`, first a copy of `TasksListTests`' private reader, was moved in review, unchanged but for its
  neutral message (`a cell draws outside itself`), beside `ListDrawing` in `TasksFixtures.swift`; both copies went.
- **A defect, found by Task 5's builder and fixed here.** Measured by Task 5 (Debug, simulator, the year-sized fixture
  with 2,910 rows on one day): one row's tag changed in place cost 2,404 to 2,516 ms on the main actor (bar 16 ms), a
  to-do ticked away the same; `changedItems(from:to:)` took 2,371.5 of the apply's 2,373.2 ms, its row loop alone
  2,371.4, because each row found its old row by `was.rows.first { … }`, a search from the first (about n²/2
  comparisons). The fix, in `changedItems` and what it calls (`comparedRows(from:to:rowsCompared:)`): when the two
  days hold the same to-dos in the same places the rows are compared pairwise by place, with no lookup; otherwise the
  old rows go into one dictionary per day, then one lookup a row. The answers are unchanged (every earlier
  `CalendarListTests` expectation stands). `CalendarList.rowsCompared` counts each pair compared, each row put in
  the dictionary and each lookup; `the_work_of_an_apply_is_linear_in_the_rows` (400 rows due one day) asks at most
  three a row for one row changed in place and for one row leaving. On the code before the fix it read 80,200 and
  79,999 (red, the counter alone added, uncommitted); after, the counter's rules give 400 (pairwise) and 799 (400
  put in the dictionary, 399 lookups), which the test bounds at 1,200. No time was measured here; Task 5 re-measures.
- **`CalendarLookTests` builds its `CalendarTasks.Row` values directly** (`@testable import DaythreadCore`): the world
  has no `Buy paint`, and the brief's `Due Fri` would need another today. The header and card cases read the world.
- **`CalendarListRenders`** (a render class like `TasksListRenders`, skipped unless
  `TEST_RUNNER_CALENDAR_LIST_RENDERS=<folder>`) is committed so a reviewer and Task 9 can draw the list again. If wrong:
  one file to delete.
- **Mutation-checked, not committed**: the row's words given `.lineLimit(2)` failed the drawn test ("the row is 198.0
  tall, its words need 3473"); the controls' `ViewThatFits` column removed failed it too (the row alone at AX5 wraps
  each title: six bands of ink with `Today` drawn, not three).

### Task 6

**Counts.** Before any edit (`f895c8be`, the app unit suite in full): `Test run with 685 tests in 53 suites passed`
and 26 XCTest tests (5 skipped). After the `feat` commit: `700 tests in 54 suites` (15 new: `CalendarScreenTests` 12,
`AppTabBarTests` 3 more, 12 in all) and 26 XCTest tests (5 skipped); the Mac Catalyst build succeeds.

**Decisions the brief left open:**

- **`an_account_change_holds_no_day_of_the_last_account` holds its readings** (`HeldReadings`, the test's own reader),
  where the brief names the default reader. With the default reader the new account's days can be read and applied in
  the turns `soon` waits for the owner `two`, so "hidden in the turn the change is drawn" would pass or fail by timing;
  `TasksScreenTests`' account test holds its readings for the same reason. If wrong: none; the default reader is the
  same code past the gate.
- **`HeldReadings` releases by number, before or after the reading is asked**, so `an_older_reading_is_never_applied_
  over_a_newer` releases "in reverse" as the brief says (the newer, `12-06`, first; it is not asked until the one out
  returns, which the reader's single flight forces). If wrong: a gate of `Waits`, released in order.
- **`CalendarScreen.init` throws** (the brief's signature does not): `testWindow(width:)` throws, as `TasksScreen`'s
  init does. The fixture also has `close()`, as `TasksScreen`. If wrong: a `try!`.
- **`largeTitleDisplayMode = .always` is set once in `viewDidLoad`**, as Tasks does, not in each update with a
  workspace. If wrong: nothing seen; the title is empty while loading.
- **A header's kind is read from the days shown** (`list.day(of:)`, ten days, once per tap): a day not shown, or a
  later day without a page, opens nothing; the prompt for the latter is Task 8's, at the `guard` in `selected(_:)`.
  If wrong: one guard.
- **`earlier()` and `later()` do nothing where `LocalDate.adding` gives no day** (the controls are disabled there),
  rather than setting `from` to nil. If wrong: none reachable.
- **`openDay` passes `nil` for today**, as the brief writes, though `DayViewController.open` maps today to nil itself.
- **The controls are of the days applied (the review's ruling)**, set in `applied(_:)` from `days.from` and
  `days.today`, and cleared with the days on an account change; `Earlier` and `Later` still step from `firstDay` (the
  day asked), so quick taps are unaffected, and the list goes to its top at the tap. Before, they were set from the
  day asked in `updateProperties`, so for one reading's time `Today` showed over today's ten after `Later`, and went
  before the other ten were replaced after `Today` (`the_controls_change_with_the_days_applied_not_at_the_tap`, red
  first). If wrong: the pill follows a tap by one reading's time.
- **An account changed while another tab shows** (`AppTabBarTests.an_account_changed_while_another_tab_shows_holds_no_
  day_of_the_last_on_return`, the review's ruling): the test only waits, turn by turn, and asserts the first turn the
  screen is in its window (hidden, `[.controls]`, no first day, no applied owner); that no frame comes before it rests on
  UIKit's order (`viewIsAppearing` asks the update, run before that pass's layout and commit). With the reset turned off
  it fails on the snapshot, the first day and the owner (uncommitted). If wrong: one frame of the last account's days.
- **The account test's first draw (the review's 2c)** is not checked through a `StateRelay`: every reading is held
  across the change, so nothing differs between UIKit's first draw after it and the test's `drawn()`.
- **Mutation-checked, not committed**: `accountChanged()` without `list.apply(CalendarDays.none)` failed
  `an_account_change_holds_no_day_of_the_last_account` (the last account's items held while hidden); the hiding rule
  turned to "always shown" failed it and `before_the_first_reading_the_title_shows_alone`.

### Task 7

**Step 1, the sizing check: the header form is built** (§16.8 1.; all four readings hold). The scratch change
(`laterDayPromptView` inserted by `DayHeaderView.hold(prompt:)`, shown on `.notYet`, nothing else) and two scratch tests,
none committed:

- **(a) and (c), on the simulator's real screen**, a scratch UI test through `ui-test.sh` against 3743, the Today tab's
  title picker to T+4 (`Wed, Dec 9` on 2026-12-05; the seed makes pages for T-1, T and T+2 only, and dates no chip or Due
  date T+4), screenshots by `XCUIScreen.main.screenshot()`, frames from the app's accessibility tree. Default size,
  light and dark alike: the title 124 to 164.7, the sentence `Wednesday, Dec 9 hasn't happened yet` 188.7 to 243 (two
  lines, 262.7 wide, centred), `Create page` 258 to 286, nothing below them; seen: the sentence and the button whole under
  the title, the page empty below. Largest size (`accessibilityExtraExtraExtraLarge`), light and dark alike: the title
  124 to 186.3 (its own cap), the sentence 210.3 to 475.3 (four lines, 333.3 wide, inside the 402-point window), `Create
  page` 490.3 to 559; seen: every word whole, wrapped at word breaks, nothing cut or overlapping, the tab bar clear. The
  day has no guest row in the scratch (no events code yet), so the first row's place was read in (b).
- **(b) and (d), hosted** (the scratch hosted test, offline as
  `create_page_on_a_future_day_says_it_could_not_create_when_offline` makes it): before the tap the prompt is 124.3 tall
  and the list's header slot (`layoutAttributesForSupplementaryElement`) ends at 217.0, where the header view does; after
  the failure line, the prompt is 145.3 (grown by its line) and the slot and the header both end at 257.7 (the status
  line `Offline · …` also came), `headerLayouts` 1 → 3. The activity indicator on: `headerLayouts` 1 → 2; off (with the
  failure line): 2 → 3. So the list lays its rows from the header's real bottom at every change. The first guest row's
  place under the header is pinned by `the_headers_height_follows_the_prompts_failure_line` with the events rows built.

**Decisions the brief left open:**

- **The prompt is laid out again only when what it draws changes.** Each draw makes its buttons' actions anew (a new
  `UIAction`), so `showPrompt` takes the configuration at every draw and calls `stripHeightChanged()` only when it was
  hidden or shown, or its text, failure line, button title, activity indicator or enabled state changed
  (`PromptLook`). If wrong: a header layout per state drawn on a later day.
- **`createPage(on:)` checks `running == nil` itself** before `act`, which checks it again; it reads `model.workspace`
  and sends nothing with no copy. If wrong: none (the same guard twice).
- **`Due soon`'s label and `Planned or due this day`'s are one helper** (`DayFactsView.groupLabel`), the same four
  modifiers as before; only the new one adds `.isHeader`. If wrong: the label written out twice.
- **`EventRowsScreenTests.none_on_a_day_without_a_page_on_a_page_in_trash_or_on_todays_page_being_made` changed its
  day in Trash** from Monday 11-30 (after its Thursday) to Monday 11-23: a later day whose page is in Trash is now a later
  day without a page and draws its events rows (this task's change), so the test's "none on a page in Trash" reads an
  earlier day's, which keeps the Trash state. No other existing assertion changed; none read the later day's prompt in
  the background (Step 4's grep: `DayNavigationTests`, `DayFactsViewTests`, `DayHeaderViewTests`,
  `EventRowsScreenTests` hold no `.notYet` reading of `emptyView`).
- **`LaterDayTests`' world adds** filler lines around `Notes` on today's page (so the jump to `Dentist` can stand a third
  of the way down) and, for `nothing_of_these_on_any_other_content` only, two chips dated Wednesday and Tuesday and a
  page of Tuesday in Trash (so "no `Events` label" on `.noPage` and `.inTrash` is read on days that have events). The
  `Trip notes` line is `Flight to Lisbon`. If wrong: a world with fewer lines.
- **The trait tests pin what VoiceOver hears, not where the trait comes from (the coordinator's ruling).**
  `LaterDayVoiceOverTests` (on request) reads the strip: on the later day `[("Planned or due this day", header: true),
  ("Water the ferns, Due Sun", header: false)]`, on today `[("Due soon", header: true), ("File the taxes, Due today",
  header: false)]`. The label is matched case-blind (drawn in capitals by `.textCase`; handed in its own case). With
  `.accessibilityAddTraits(.isHeader)` removed (uncommitted) the label still read `header: true`: the system's
  `GroupBox` hands its label as a header with or without our modifier, so no test can see the modifier. It stays, with a
  line saying it states the intent. `Due soon`'s label is a header too, against §16.10's "no such trait":
  `native-system.md` now says so; `Due soon`'s drawing is unchanged. If wrong: one redundant line.
- **The strip's walker is held once** (`accessibilityElements(in:)`, beside `AppAccessibility` in
  `native/Tests/AppAccessibility.swift`), called by `TasksVoiceOverTests` and `LaterDayVoiceOverTests` (the review's
  round; a move).
- **With no copy shown the prompt is hidden** (the review's round): the draw's no-copy branch returned before the
  prompt was worked out, so after a sign-out on a later day the header kept the last account's sentence with
  `Create page` enabled. `with_no_copy_shown_the_prompt_is_hidden` was seen to fail (`laterDayPromptView.isHidden`
  false), then `showPrompt(nil)` in that branch.
- **`DayContent.content`'s callers**: `showDay` (the one whose drawing changes, for a later day whose page is in Trash
  only); `TasksViewController.pageNamed` takes `.page` only, and `.notYet` and `.inTrash` name no page: unchanged; the
  day screen's other four calls ask about today, never after today: unchanged; `createPage(on:)` is new. The strip's
  `DayFacts.of` does not call it; `updateStripEnabled` compares with `.askingForToday` only.
- **`Create page` is not gated by the app's one action at a time** (`model.beginAction`), as the day screen's
  empty-state buttons never were (§16.6, Corrections): `createPage(on:)` and the prompt's button go through `act`, which
  checks only `running`.

**Counts.** Before any edit (`f895c8be` with this task's red test of `DayContentTests` and no `LaterDay*` file): the app
unit suite `Test run with 686 tests in 53 suites` with the one expected failure (`a_later_day_whose_page_is_in_trash_has_not_happened`)
and one known issue, so 685 at the base as Task 4 recorded; 26 XCTest tests, 5 skipped. The Core's `swift test` 493
tests in 61 suites. After (`a966f8bd`): `Test run with 696 tests in 55 suites passed` with the same known issue (686 +
`LaterDayTests` 9 + `LaterDayVoiceOverTests` 1, skipped unless asked); 26 XCTest tests, 5 skipped; the Core unchanged,
493 in 61; the Mac Catalyst build succeeds; `DayUITests` and `MorningUITests` through `ui-test.sh`: 23 tests, 1
skipped, 0 failures. On request (`TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`): `LaterDayVoiceOverTests` and
`TasksVoiceOverTests` pass, the app's accessibility read `false` before and put back to `false`.

### Task 8

**Counts.** At the base (`0c8eee6b`) the app unit suite was not run alone; after the `feat` commit: `Test run with 728
tests in 56 suites passed` with the one known issue (`SoonTests`' own), so 722 before this task's 6 (`CalendarScreenTests`
3, `AppTabBarTests` 3); 28 XCTest tests, 5 skipped; the Mac Catalyst build succeeds. After the review's round (tests
only): `Test run with 730 tests in 56 suites passed` with the same known issue (`AppTabBarTests` 2 more); 28 XCTest
tests, 5 skipped.

**Decisions the brief left open:**

- **The day screen's prompt is read where Task 7 put it.** The brief's "the prompt's button `showsActivityIndicator`"
  reads `laterDayPromptView.configuration` (as `LaterDayTests` does); `dayScreen.emptyState?.secondaryText` still
  exists and is read as the brief writes. If wrong: none; both are the same configuration.
- **Only a cancel action may have no handler in the tests' helper** (`alertAction(_:on:)` beside `select` in
  `CalendarScreenTests.swift`, used by the tab bar's tests too; the review's round): `Cancel` is made with no handler,
  so it writes nothing by construction, and the helper runs nothing for it; any other action without one fails the test
  (`"\(title) has no handler"`), so the account test cannot pass by running nothing. If wrong: `Cancel` given an empty
  handler only so a test can read one.
- **The prompt is held weakly (`prompt`) and only it is dismissed on an account change**, and only while it is
  presented (`presentingViewController != nil`), animated, as the system dismisses an alert; another screen's alert is
  never touched. If wrong: the brief's wording, "a presented `UIAlertController`", would also dismiss one this screen did
  not present, which cannot be over the Calendar while it is in its window.
- **The owner check at the tap also refuses no account** (`owner != nil`): a prompt made with no copy shown cannot
  happen (no days are drawn then), so this is belt and braces. If wrong: none.
- **One prompt at a time is `presentedViewController == nil`**, and none from a screen off its window
  (`viewIfLoaded?.window`): the coordinator's rulings. If wrong: a second tap during the alert's presentation does
  nothing, which the system's dimming already makes unreachable.
- **`createPage` in the tab bar is `openDay` then `dayScreen.createPage(on:)`**, the second running while the day
  screen may still be off its window (Task 7's `create_page_with_the_screen_off_its_window_draws_the_day_as_it_appears`
  covers it). No second guard in the Calendar for a page made meanwhile (the coordinator's ruling).
- **"Every earlier call sent and answered" is `engine.settled()` then `server.sent` empty** in every test that scripts
  after leaving Today with nothing written (no save is sent then: `saveNow` passes with an empty outbox), and in the
  account test before its load; a save added there later fails them loudly instead of taking the scripted answer.
  The brief's save on leaving Today is its own test (the review's round): `create_page_after_a_save_on_leaving_today_
  sends_the_save_and_ensure_day_once` types on today's page, holds the save, answers it with the document it carried,
  waits for revision 2 and the engine to settle, then scripts `ensure-day`: `["save-editor", "ensure-day"]`. It passed
  at once (coverage).
- **§16.6's "anything else only opens the day"** with an empty-state action out (the review's round):
  `create_page_while_another_empty_state_action_is_out_only_opens_the_day` holds Tuesday's `Add page` (the harness's
  `holdCommands`, no new machinery), then the Calendar's `Create page` for Saturday: the Today tab shows Saturday, its
  prompt's button disabled, no `ensure-day` for Saturday; once Tuesday's is answered the button is enabled. It passed at
  once (coverage).
- **Mutation-checked, not committed** (each run against `another_account_by_the_tap_sends_nothing_and_says_nothing`
  alone): the owner guard removed, it failed on `created.isEmpty`; `Create page` built without a handler, it failed in
  the helper (`CalendarScreenTests.swift:40`, `action.style == .cancel`); the dismissal in `accountChanged()` removed, it
  failed at `:486` (the `soon` for `presentedViewController == nil`, timed out) and `:496`.
- **No UIKit presentation warning** ("while a presentation or dismiss is in progress", "Attempt to present", "Unbalanced
  calls") in the focused runs of `CalendarScreenTests` and `AppTabBarTests`; the whole suite's "Unbalanced calls to
  begin/end appearance transitions" lines come from other suites. `CalendarScreen.close()`'s `dismiss(animated: false)`
  is left as it is.

**On the simulator's real screen** (scratch UI test through `ui-test.sh` on 3743, not committed; the day four on,
Thursday Dec 10 on 2026-12-06): the alert centred over the Calendar, its title `Thursday, Dec 10 hasn't happened yet` on
two lines, `Cancel` (grey capsule) and `Create page` (filled, tint) side by side, light and dark alike (320 by 148
points). At `accessibilityExtraExtraExtraLarge` the alert is 366 by 724 inside the 402 by 874 window, the title on five
lines, `Create page` above `Cancel`, each 125 points tall, nothing cut. After `Create page` the Today tab is selected and
Thursday, Dec 10 shows; the local server answered before the first screenshot, so the spinner was not caught on screen
(the hosted test reads it).

### Task 9

**Step 1, the restores moved.** `require`, `requireSoon`, `markSeedChanged(_:page:)`, `seedChangedMark(page:)`,
`RestoreFailed` and `SeedChanged` are in `native/UITests/Launch.swift`, internal; `TasksUITests` keeps its own
`seedChangedBy`, `state(of:)` and `taskId(_:)` and passes `page: "tasks-seed-changed"`. `TasksUITests` through
`ui-test.sh`, alone (03:27 to 03:34): 12 tests, 0 failures, as before the move (12 test methods, unchanged).
`DraftUITests` keeps a private nested `SeedChanged` of its own, which shadows the shared one inside that class: left as
it is.

**The seed on 3748** is the brief's, with one choice the brief left open: today's page is saved WHOLE as the six blocks
listed (the template's own headings and empty rows are not kept), and yesterday's page is saved as the one paragraph
`Read the news`, so each card reads exactly the lines the tests name. Its today is written to `$work/calendar-today` and
checked equal to 3741's.

**What the code reads, where the brief's words differ** (the code kept):

- A header is one accessibility element whose label joins its parts with commas (`Dec 6, Today, Sunday`,
  `CalendarDays.Day.spokenHeader`); the drawn ` · ` words are not in the tree, so the tests match the spoken label.
- The hidden `Today` control is still listed by UI automation while today's ten are shown (opacity 0, no hit testing,
  `accessibilityHidden`): `waitForNonExistence` on it failed in the first run. The tests assert it is not
  (exists and hittable), waited for.
- A Calendar row is one element (`accessibilityElement(children: .ignore)`), so the tag's frame under the words at the
  largest size cannot be read by UI automation: the screenshot shows it, and Task 4's hosted drawn test pins it.
- The tab-tapped-again test runs at `accessibilityMedium` (the app's launch argument): at the default size ten quiet
  days from ten days on fit above the tab bar, so a swipe bounces back and the title never collapses. The navigation
  bar measured 112.0 points expanded, collapsed under 92 by the scroll, and 112.0 again after the tab tap.
- `reveal` reads the element's place at once after each drag: an `XCTNSPredicateExpectation` bounded at one second was
  never evaluated again within it, so the first run spent 214 s dragging in `test_the_ten_days_show` (it passed).

**Seen to fail against its rule turned** (each a change not committed, applied, run alone through `ui-test.sh`, put back
by `git checkout` before the next; diffs and logs in the scratch folder):

| Rule turned | Test | Failed at |
|---|---|---|
| An unopened day not unopened (`CalendarDays.of`: `unopened: false`) | `test_a_later_days_prompt_and_cancel` | `:117` "the prompt" (the header opened the day) |
| The prompt's `Create page` not opening the day (`AppTabBarController.createPage` without `openDay`) | `test_create_page_makes_the_page` | `:155` "the Today tab" (its restore landed) |
| `Earlier` moving by nine | `test_earlier_later_and_today` | `:77` "ten days back, first" |
| The reselect rule off (the Calendar tab's `reselected()` not called) | `test_the_tab_tapped_again_goes_to_the_top_then_today` | `:224` "at the very top, the title expanded again" |
| The later day's rows absent (`factsModel.show(laterDay: [])`) | `test_the_later_days_screen` | `:178` "the strip's part" |
| A card's preview of one line (`PagePreview.of(_, lines: 1, …)`) | `test_the_ten_days_show` | `:33` "today's card, two lines" |

**No defect found in an earlier task's code** (Step 4): nothing fixed.

**The looks, on the real screen** (`tests/evidence/native-phase-1e2/`, all from 3748): see the README and
`native-system.md`; the simulator did not turn the app to landscape (the window stayed 402 wide; noted by the test).

**Counts.** `CalendarUITests` alone through `ui-test.sh` (03:44 to 03:48, on `e7f3d860` with the tests uncommitted): 8
tests, 0 failures (a first run, 03:35, failed two on the test's own queries, fixed above; it was not counted). The whole
`ui-test.sh` with `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, on the merged head (`a09b2743`, Task 8's review `115a3129`
merged by id, the tests uncommitted; 04:05 to 04:43, one hold of the lock): every UI test class passed, 93 UI tests,
3 skipped, 0 failures (`CalendarUITests` 8, `DayUITests` 5, `DraftUITests` 29 with 1 skipped, `MorningUITests` 18 with
1 skipped, `RowUITests` 11 with 1 skipped, `SignInUITests` 1, `TasksUITests` 12, `TickUITests` 2, `WritingUITests` 7);
the app's unit suite `Test run with 730 tests in 56 suites passed` with its one known issue, and 28 XCTest tests, 5
skipped, **1 failure: `TypingFeelTests.test_typing_into_the_5th_line_of_10`, the 10-line median 4.014 ms against
4.0065** (runs 4.030 3.817 4.014 4.083 3.963), so the run reads `** TEST FAILED **`. The 300-line median 8.855 ms (limit
10.56) passed. Load average over the minute 8 to 14 while the unit suite ran (04:05 to 04:11; one `xcodebuild`, this
run's), falling to 4 to 6 for the UI tests. By the coordinator's ruling the 10-line reading, which the base tree reads
alike on this Mac (3.6 to 4.0, Task 5), is reported and not fixed here; base against head is read at the branch's
verification. The Calendar's measurements in the same run (not budgeted, a loaded machine): the reading's state 149.0
ms (93.5 spread), the first apply and layout 30.0, a tag changed in place 7.39, a to-do ticked leaves 35.5.

**Put back.** Inside the lock after the run: `xcrun simctl ui … content_size` read `large` and `appearance` `light`
before, and were set to `large` and `light` again and read back so. The tests' own appearance and orientation are put
back in their synchronous teardown blocks.

### The fix wave after the whole-branch review

**What the review found.** No Critical. Important: the typing reading left open by Task 9, settled by "The typing
budget on the whole branch" under "Cost, measured". Minor, fixed here: `CalendarList.look(of:)` searched its day's rows
from the first for every cell configured; `a_reading_of_the_last_account_back_after_the_change_is_not_applied` did not
say which branch it proves; `native-system.md` said another account "empties the list at once". Smaller points of
tests and words, fixed with them.

**What this wave did** (branch `claude/native-1e2-fix`, from `48c51a28`):

- **A1, a row's look in one lookup.** `1de1ffe2` (red: the counter `rowsExaminedForLooks` missing; with the counter
  alone added to the old search, uncommitted, five looks on a 400-row day examined 1,401 rows, the last row 400),
  `946abc3b`: `apply` builds `[RowID: (row, quiet)]` in the pass it already makes over the days (the first row of a
  to-do, as the search found it) and replaces it on every `apply`, the account reset's `CalendarDays.none` included.
  After: one row examined a look. `CalendarListTests` and `CalendarScreenTests` unchanged and passing.
- **B1 to B3, tests.** `a7656618`: `create_page_while_another_empty_state_action_is_out_only_opens_the_day` turns before
  its last "nothing more is sent"; the overtaken reading's test says it proves a reading overtaken by the new account's
  ask, the owner check pinned by `OffMainReaderTests.a_reading_back_under_another_owner_asks_again`;
  `test_a_header_and_a_card_open_their_day` keeps its header tap on today's ten (the seed has no page from ten days on,
  so no header there opens a day) and adds a leg: `Later`, ten days on first, the Today tab by the tab bar, back,
  ten days on still first.
- **C1 to C6, words.** This commit: `TasksViewController`'s class comment as `CalendarViewController`'s; Task 7's
  step text on `Due soon`'s label; `native-system.md` on the account reset; the README on `day:<date>:2`; the typing
  record; this entry and the Status line.

**Left after the fix wave:**

- The account reset runs when a screen is next in its window (Tasks and the Calendar). Nothing of the last account is
  visible, read or actable meanwhile; its workspace, index and days stay in memory until then. Follow-up: an observed
  `shownOwner` on the model that changes only with the account, and the tab bar calling `accountChanged()` on both
  screens from its own update, leaving the per-state window gate alone.
- Done after the merge (`c006b05f`): the UI tests' match of the system calendar's day button. Read on the simulator
  on 2026-12-06 with the picker turned to January 2027, a day button reads "Friday, January 1" ("Thursday, December
  31" before it; "Today, Sunday, December 6" for the system's today): no year in the next year either, and only the
  shown month's days are in the tree. One helper, `calendarDay(_:adding:in:)` in `UITests/Launch.swift`, matches the
  whole label (`Words.calendarDayLabel`, `EEEE, MMMM d`, with or without ", <year>"), so "January 1" never takes
  "January 10"; it turns the month forward and throws when the day never shows. The Calendar, Day, Draft, Morning,
  Row and Tasks classes pick a day through it (the Day class had a sixth copy). A scratch run picked January 1, 5
  and 10 of 2027 through it and reached each day's screen.
- Seven inline copies of the trash-stamp rule in the Core (`LineTarget`, `SkippedDays`, `DayDraft`, `TaskLists`,
  `TodoIndex` three times): each is the same non-empty rule as `Page.isInTrash` today; fold them into it when those
  files are next touched.
- `CalendarDays.livePage`'s guard has no test of its own; `DayStateTests.shownPages` tolerates a stale key;
  `servedWithNotes`' parameter shadows a helper in `SyncEngineDraftTests`; the counted apply test does not exercise a
  late break followed by the dictionary path (3n-1, inside its bound); no test covers the later day's prompt coming
  back when the copy returns; the create-page restore reads at once after the app ends (a late `ensure-day` could only
  change T+5, which nothing else reads); the hidden `Today` control drawn visible with touches off is a screenshot
  matter.
- The web side: `CalendarScreen` composing from `calendarDays` itself, and shared cases for `writtenDays` /
  `hasSubpage` with an empty trash stamp.
- Not judged, as the design has them: `Create page` is not held by the app-wide action gate (a later command withdraws
  a showing Undo; the server serialises writes); a first day set by `Earlier` then `Later` to today's date does not
  follow the next midnight (D31); the alert's title goes stale if midnight passes with it up (`Create page` then only
  opens today).

**Counts.** The app's unit suite on `a7656618`'s tree (05:05 to 05:13, alone in the lock): `Test run with 731 tests in
56 suites passed` with 1 known issue; 28 XCTest, 5 skipped, 0 failures. `CalendarUITests` through `ui-test.sh` (05:00 to
05:04): 8 tests, 0 failures. The Mac Catalyst build succeeded. The simulator read `light` and `large` after, and was
set so again.

**The merged branch, verified.** On `8dad4294` (the head merged as `cb9b35ba`), 2026-12-06, in one sitting: Core 493
tests in 61 suites, Sync 279 in 23, Editor 32 in 4 and 321 on screen in 20 suites; the app's unit tests 731 in 56
suites with one known issue; UI tests 93 with 3 landscape skips and no failure; the Mac Catalyst build succeeded; the
budgeted typing test alone, twice: 300 lines 8.097 and 8.364 ms (limit 10.56), 10 lines 3.621 and 3.597 ms (limit
4.0065). CI green on the same commit.
