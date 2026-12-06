# Native app, phase 1e.1 (Tasks): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Tasks tab shows the web's four lists of his to-dos (`Today`, `Upcoming`, `Open`, `Not today`), each with
the web's rule, order, outline and words. He ticks a to-do from any list, and a ticked to-do stays in place, drawn done,
for a second. From a row's `⋯` (and its swipe, its context menu and VoiceOver) he plans it for today, sets it aside,
brings it back, or plans it for another day, and the notice says what happened with `Undo` while the server can still
undo it. First, the notice's machinery leaves the day screen so two screens share it, and one action at a time becomes
the app's rule, not the day screen's.

**Architecture:** The web moves the Tasks screen's pure words and rules out of `tasks-screen.tsx` into a new
`src/components/task-lists.ts` with a composer that gives one list per call, and the fixture script writes the shared
cases under `fixtures/core/tasks/` (Task 1, its own pull request). The day screen's notice, its `Undo` and its hold of
the server's slot become `ScreenNotice`, and the model holds the one action out (Task 2); leaving the Today tab commits
and saves, and `AppModel.act` takes no page (Task 3). The Core reads each to-do's ancestry in the walk the index already
makes, only when asked, and works the outline out (Task 4), then the four lists, their menus and their words (Task 5).
The cell is checked on the simulator first (Task 6, a spike on a branch of its own), the row and the list are built
(Task 7), and the reading and the list are measured against §15.5's bars before the screen is built on them (Task 8).
The Tasks screen takes the second tab (Task 9) and its actions (Task 10). The slice is seen on the simulator by real
touches against a seeded server and recorded (Task 11), and he checks it on his data (Task 12).

**Tech Stack:** As 1d.3b: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest. SwiftUI for `DayFactsView`
and, from this slice, for a Tasks row's content inside a UIKit list cell (`UIHostingConfiguration`, `native-app.md` §4:
SwiftUI inside a cell that holds no editable text), unless Task 6 finds otherwise. TypeScript only in Task 1's files and
Task 11's seed.

**Spec:** `docs/design/native-phase-1.md` §15, the part §15.1 calls 1e.1: §15.2 to §15.12, with §15.14's corrections and
§15.15's decisions (D1 to D24; the user delegated them to the controller and they stand as designed). Behind them §11
(the to-do row, its actions, the notice and Undo), §12 (the strip above the page), §6 (the tab bar). The builder's check
of the first §15, whose evidence is where the code resists, is
`/Users/dogrod/Developer/daythread/.claude/worktrees/zealous-jones-f129d4/.superpowers/sdd/native-phase-1e/builder-check.md`
(outside the checkout). The plans of 1d.3a and 1d.3b (`docs/plan/native-phase-1d3a.md`, `…-1d3b.md`) record what
exists: their Global Constraints, Corrections, "Cost, measured" and "Decisions made while building" bind here too.
Where any of these disagrees with the code, the code wins, and this plan says so under Corrections.

**Branch:** this plan was written on `claude/native-1e1-plan`, cut from `b0e19285` (main after slice 1d.3b, `e064bf09`,
plus the design of slice 1e). The slice is built on a branch cut from main once this plan is merged.

**Status (2026-12-05):** Tasks 1 to 11 built; Task 11 saw the slice on the simulator by real touches against a seeded
server (`native/UITests/TasksUITests.swift`, screenshots in `tests/evidence/native-phase-1e1/`). Task 12, his check on his
own data, is to come.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its files are the expectations later tasks fail against; it holds no
  red commit); Task 2's first step (code moved unchanged: every existing hosted suite §15.6 names, unchanged, stands for
  the red) and its second (tests of what the moved code already does: each is seen to fail once against the rule it
  pins turned the other way, a change not committed, as 1d.3a's Tasks 2 and 3); Task 6 (a spike on a throwaway branch,
  recorded, nothing merged); Task 8 (a measurement); Task 12 (his checks); and within Task 11 the looks (screenshots a
  person looks at, recorded) and the UI tests (green at once, since Tasks 1 to 10 built what they read: each is seen to
  fail once against the rule it pins turned the other way, a change not committed, as 1d.3b's Task 9). **A red commit
  that does not compile is the accepted form of red in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load (Task 3).
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names are
  the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never imports
  UIKit. **`TaskLists`, `TaskTree` and `TaskAncestry` hold strings, dates and ids only: nothing of UIKit or SwiftUI**, as
  `DayFacts`. `TaskRowLook` (Task 7) imports no UIKit but `CGFloat` from Foundation.
- The server stays the authority. **The only change under `src/` is Task 1's**, and it changes nothing the web shows.
  Task 11's seed is a script in `native/scripts/ui-test.sh` that talks to a local server.
- Nothing predicted is stored as the server's. **Only a tick is predicted**, as everywhere; a Tasks row's action
  (`Plan today`, `Bring back to today`, `Not today`, a day) and its `Undo` are sent and waited for, and a row leaves or
  comes back with the state that holds the answer.
- **An Undo is never shown that the app already knows the server would refuse** (§11.5).
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under, and is not sent under another.
- **One action at a time, for the whole app (§15.6, D8)**: a screen starts an action or an `Undo` only when
  `AppModel.beginAction(for:)` answers true, and ends it when its answer is said; a screen gone ends its own.
- **Nothing on a keystroke's path, and nothing per row when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first; a new reading goes through `TodoIndex`.**
- **`DayGuests.place` parses the shown page at most once per state, and not at all when there is nothing to place (no
  draft, no event of the day). A new guest look must not add a parse.**
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`): UIKit keeps a cell it
  moved off screen, hidden, and `cellForItem` still answers with it.**
- **A jump a third of the way down is made without animation; its keep ends with any scroll that is not its own, a line
  holding the keyboard, its row leaving the list, or another page. Anything new that moves the list's offset goes
  through `setContentOffset(clamped:)`.** (The day page's list: 1e.1 moves no offset of it. The Tasks list is not the
  editor's and has no keep; its offset is moved only by the screen's own top rule, Task 9.)
- **The Tasks screen works its lists out off the main actor, only while it is on screen, and only when the workspace
  drawn, today, a hold, the segment or the account changed (§15.5)**; a state that changes only the phase, the offline
  flag or the counts brings no reading. **The day screen's indexes are built as today**: `TodoIndex`'s new `ancestry`
  is off unless the Tasks screen asks for it.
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
  wait, scroll or screenshot before a step that must happen while a notice shows.**
- **CI's compiler (Xcode 26.6) rejects a constant named after a function its own initialiser calls inside `#require`
  or `XCTUnwrap` (`let fold = try #require(fold(x))`): name the constant differently.** Widened as 1d.3b widened it: no
  local constant in a test is named after a helper function the same test or its fixtures call, however it is made
  (`row`, `task`, `page`, `copy`, `lists`, `look`, `item`, `menu` are fixtures' names in this slice).
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`) or the editor's `Screen.wait`, which
  count the main actor's time; never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to
  be on screen with a bounded predicate expectation; it never reads a frame once right after `waitForExistence`. An
  animation runs only in an app-hosted test (`native/Tests`), not in the editor package's hosted window.** **The one
  exception, the suites' existing idiom: `turns()` (`DayScreenFixtures.swift`, a 300 ms sleep) asserts an ABSENCE only,
  and only after a positive wait (`soon` / `eventually` on something that did happen) in the same test; it never waits
  for something to happen.** (`until`, `TestModel.swift`, stays the `Harness`'s own start-up wait.)
- **Whatever a task sets on the shared simulator for the whole device (the text size by `xcrun simctl ui <udid>
  content_size`, the appearance, the orientation) is put back (`content_size large`, `appearance light`, portrait) as its
  last step, inside the lock, pass or fail.** A UI test prefers the app's own launch arguments
  (`-UIPreferredContentSizeCategoryName …`) and sets an appearance it needs and puts it back, as 1d.3b's did.
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`DraftUITests`' `endTheAppFirstWhenDone`). A UI test
  that types or moves anything leaves the server's page as it found it and waits for the server to hold it so.**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence, never for "the
  to-do looks moved".**
- **A cost task measures base and head in one sitting, the old fixture on the new code before any fixture change, each
  fixture change alone, and states every variant it measured (`placed`, `held`, `off`; `few`, `twenty`), not the one
  that reads best.**
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **These actions WRITE on the server (`plan-task`, `not-today`, `undo`, a tick): everything in
  this plan runs against the tests' fake server (`TestServer`) and the seeded local servers only; nothing runs against
  production. The writes on his real workspace are his to make (Task 12).**
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …` (Task 1's too, as 1d.3b's web task), English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN (pixels with a clip on and off, or ink present), not only frames the code
  computed (1d.3b's cut title passed every frame assertion).**
- "Today" is the app's today (`AppModel.today`, the workspace's zone), never the device's clock. "Now" is the model's
  clock (`AppModel.now()`), which tests set. The Tasks screen never moves `model.today` itself: the day screen's timer
  (`DayViewController.scheduleDayChange`, `dayTimer`) and `RootViewController.sceneBecameActive` call `checkToday`, and
  the day screen exists from launch (§15.5).
- Anything that waits and may be cancelled uses `SyncEngine.sleep` (`Task.sleep(nanoseconds:)`), in code and tests. The
  Tasks screen's hold (`holdSleep`) and notice (`noticeSleep`) are injected, and so is its reader (`read`), so tests
  drive all three.
- Every on-screen string is one of §15.10's, verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows; each task adds only its own
  paragraph under the bullet or table row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented. Anything
  at the largest text size, a menu, and anything translucent is judged on the simulator's real screen**, not on an
  offscreen render.
- `SchemaV2` of the local store does not change. Nothing of a list, a hold, a menu or a reading is stored.
- The typing budget: after 1d.3b the budgeted medians on this Mac read about 7.8 to 8.4 ms (300 lines) and 3.3 to 3.6 ms
  (10 lines), limits 10.56 and 4.01. Tasks is a separate screen, and the day screen's keystroke path is not touched;
  Task 3 runs the budget once after the lift and the save on leaving, Task 8 measures the day screen against the base.
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed.** Task 1 adds a
  directory of its own (`fixtures/core/tasks/`), which no existing Swift pin reads (Corrections).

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

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests passed`
with no `failed`; for `npm test`, `# fail 0`; for `--check`, exit 0 with no file listed as changed; for the budget,
every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`.

### The strings this slice shows

Each once, with its source (§15.10). The middle dot is U+00B7, the ellipsis U+2026, the em dash U+2014, the arrow U+21B3,
and `won’t` keeps the web's typographic apostrophe (U+2019); every other apostrophe is ASCII.

| Where | Words | Source |
|---|---|---|
| The tab (exists) and the screen's large title | `Tasks` | `navigation.tsx:20`, `tasks-screen.tsx:44` |
| The segmented control; the list button and its menu at the accessibility sizes | `Today`, `Upcoming`, `Open`, `Not today` | `viewLabels` (Task 1: `task-lists.ts`) |
| The empty row of each list | `Nothing planned for today.`, `Nothing planned, starting or due after today.`, `No open tasks.`, `Nothing set aside.` | `emptySentences` (Task 1) |
| The whole screen with no copy yet | `Loading tasks…` | `loadingWords` (Task 1) |
| An Upcoming date's header | `Tue, Dec 1` | `longLabel`, `DayWords.longLabel` |
| An Upcoming row's label | `Do`, `Start`, `Due`, joined by ` · ` | `upcomingLabel` (Task 1) |
| After an Upcoming row's label, for a to-do set aside | ` · Not today` | `tasks-screen.tsx:119` (an outlined pill there, D7) |
| A row's tag | `Due today`, `Due Fri`, `Start tomorrow · Due Sun 12/6`, `Was due Mon`, `Unscheduled`, … | `taskDateTag` via `DateTag.text`, held by `dates/tags.json` |
| A row's parent line | `↳ Clean the garage` | `parentLine` (Task 1; `ParentLine`) |
| A row's line under its words | `Blocked by Buy paint`, `Blocked by 2` | `blockedByWords` via `Blockers.words` |
| A row's repeat mark and its spoken name | the `repeat` symbol; `Repeats every week` | `repeatMarkName` via `RepeatRule.markName` |
| The circle's VoiceOver label and value | `Mark Buy paint done`; `not done`, `done` | `markDoneLabel` (Task 1); the day page's values |
| `⋯`'s VoiceOver label | `Actions for Buy paint` | `actionsLabel` (Task 1) |
| Before a row's words for VoiceOver, with a parent line | `under Clean the garage` | my words (D12) |
| The menu's first group | `Plan today`, `Bring back to today`, `Not today` | `listRowMenu` (Task 1) |
| The swipe's first action | `Plan today`, `Bring back`, `Not today` | the menu's words; `Bring back` the strip's |
| The menu's second group; `More`'s sheet | `Another day`, `Tomorrow · Fri 11/27`, `This weekend · Sat 11/28`, `Next week · Mon 11/30`, `Pick date…` | `listRowMenu` (Task 1), `anotherDayItems` |
| The swipe's second action; the system's sheet | `More`, `Cancel` | 1c (§11.3) |
| After `Plan today`, `Bring back to today`, today picked | `On today` | `planOnNotice` via `DayFacts.planNotice` |
| After a day of `Another day`, a later day picked | `Moved to Sat 11/28` | `planOnNotice` via `DayFacts.planNotice` |
| After `Not today` | `Not today — won’t carry over`, then ` · due Fri still tracked`; or `Removed from Thu · still planned for Fri` | `RowNotice.text(after: .notToday, …)` |
| The notice, as on the day page | `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | `RowNotice` |
| Kept | every string of 1c's, 1d's, 1d.3a's and 1d.3b's tables, unchanged | |

## Corrections to the spec made by this plan

- **The first native task is Task 2** (§15.6 says "Task one of the plan"): Task 1 is the web's pull request, as the
  brief orders.
- **`ScreenNotice.take` checks the offer it keeps, not `notice.shown`** (§15.6: "true when that offer is the shown
  one"): `NoticeView`'s `Undo` button withdraws its `Undo` before it reports the tap (`NoticeView.undo(_:of:)`,
  `NoticeView.swift:383-388`: `withdrawUndo()` then `onUndo`), so the shown notice never offers it by then. And `take`
  takes a `committing` closure, run after the offer is forgotten and before the slot is checked, so the day screen's
  order (the notice's record forgotten, his composition committed, then `model.offersUndo` read:
  `DayViewController.swift:1219-1233`) is kept exactly; `RowActionTests.undo_tapped_while_he_composes_sends_nothing_and_keeps_his_words`
  pins it.
- **`ScreenNotice.show(_:offering:)` follows an offer that uses the slot by itself**: no screen calls `followUndo`.
  And `ScreenNotice` owns what both screens would otherwise copy: the notice's `onChange` (its slot note), and its place
  (`place(in:)`, the body of the day screen's `viewIsAppearing` at `DayViewController.swift:400-410`).
- **`ScreenNotice` holds the server's slot under its own identity**: the day screen's `holdsUndoSlot` and the line of
  its `deinit` that lets go (`:247`, `:302`) move into `ScreenNotice` and its `isolated deinit`. No test reads the
  holder's identity (`AppModel.holdUndoSlot` keeps a set of identities and publishes one Boolean).
- **The day screen's `screenNotice` is `lazy`** (its two closures name the screen, `[weak self]`), made from two stored
  properties that today are consumed in `init` (`noticeSleep`, `voiceOverRunning`, `DayViewController.swift:283-292`),
  and `notice` stays a read-only alias, `var notice: NoticeView { screenNotice.notice }`: 26 test lines read
  `screen.notice` (and more read `day.notice`), all through the alias, and none changes.
- **Every notice the day screen shows goes through `ScreenNotice`**, with or without an offer, and
  `show(_:offering: nil)` clears any offer kept: `lineNotFound` (`:784`) and a draft's refusal (`:1184`) and `sayFailed`
  (`:1579`) through `show(_, offering: nil)`; `say(_: RowActed…)` (`:1161-1173`) through `screenNotice.say`; the `Undo`'s
  answer (`:1278`) through `said`; `showSkipped` (`:1463`) through `show(_, offering: Offer(skippedBy, usesSlot:
  false))`; the move's answer (`:1552`) through `show(_, offering: offers ? Offer(op, usesSlot: true) : nil)`. At each
  of these the day screen's `noticeOf` is already nil or set right after, as today, so clearing the offer changes nothing
  it shows.
- **The notice is placed at two moments, both moved**: `viewDidLoad` adds it over the screen's own view
  (`:378-382`) and `viewIsAppearing` moves it over the navigation controller's view (`:400-410`); `ScreenNotice` takes
  both as `attach(to:)` and `place(in:)`. No existing test pins either (only `NoticeViewTests`' own host), so Task 2 adds
  two.
- **`AppModel.actionIsOut` is stored in the class body** beside `holdsUndoSlot` (`AppModel.swift:129-132`; an
  `@Observable` class takes no stored property in an extension), with `@ObservationIgnored private var actionHolder:
  ObjectIdentifier?`; `beginAction` and `endAction` may sit in an extension.
- **The day screen keeps `actionOut`** (its origin: what it dims and what its Undo dims again). Its `didSet` calls
  `model.beginAction(for: self)` when it goes from nil to an origin (asserted true: every site that sets it checked the
  gate in the same turn) and `model.endAction(for: self)` when it goes back to nil; its `deinit` ends it. **The eleven
  start guards that read `actionOut == nil` read `!model.actionIsOut`** (`openEvent` `:752`, `addOpen` `:792`,
  `rowRequested` `:1024`, `run` `:1129`, `undo` `:1220`, `presentStripDatePicker` `:1303`, `plan` `:1340`, `decide`
  `:1414`, `chose` `:1486`, `snooze` `:1531`, `whyNotMove` `:1605`); the drawing read in `updateStripEnabled` (`:635`)
  stays `actionOut == nil` (D8: the day screen's controls are drawn as they are while Tasks has one out).
- **`still` on Tasks is a rule for one to-do, not the lists worked out on the main actor** (§15.6: "`TaskLists.lists(taskId)`
  … worked out on the main actor"): `TaskLists.holds(_:in:workspace:index:today:holding:)` answers whether one to-do is
  in a view by the same rule `TaskLists.of` lists it, at the cost of a few dictionary reads, where `of` for `Open`
  builds every row of a year's to-dos. Task 5 proves the two agree on every case of `tasks/lists.json` and every to-do.
- **The index with `ancestry` walks no draft page** (§15.5: "and drafts, which add nothing"): a draft's document is an
  object, which `pageNodes` and `Document.blocks` read as no blocks, so nothing it could add exists. It walks every page
  not in Trash that is live or of type `template`, in the workspace's order, in the one loop it already makes.
- **The index also answers the web's `dayPage`** (`TodoIndex.dayPageId(on:)`, with `ancestry` only): `Today` reads
  today's page by the web's rule (the first page of type `daily` dated that day whose stamp is empty or absent), and
  reading it from the walk spares a search of `workspace.pages`. `planRows(onPage:)` (§15.5) gives that page's plan rows.
- **Pages that share an id** (not reachable from the server, which makes every id): the web's `taskAncestry` keys its
  pages by id (`perPage`, `task-tree.ts:31`), so the later of two pages of one id replaces the earlier's rows; the index
  keys them by place. Recorded; no case holds two pages of one id.
- **`localeCompare`'s order is pinned by a file of its own, `tasks/collation.json`**: the 95 printable ASCII characters
  in `localeCompare(…, 'en-US')` order and the signs of pairs of id forms, so the Core's table is written from the web's
  answer, not from a guess at ICU's. `getUpcomingByDate` calls `localeCompare` with no locale (`upcoming.ts:31-33`), so
  the fixture script fails at its start when the default collation orders those characters otherwise than `en-US`
  (which pins the locale §15.5 asks to be fixed without changing the web's call).
- **`listRowMenu`'s items carry an intent, not a callback** (`{ kind: 'plan', date } | { kind: 'not-today' } |
  { kind: 'pick' }`), which `ListTaskRow` maps to `planOn`, `notToday` and `pickDate` as it does today; the third group
  (`Blocked by…`, `Repeat…`) stays in `tasks-screen.tsx` after `listRowMenu`'s two (1e.3's, D16).
- **The composer `taskListSections` is for the shared cases and a web test, not for the component**: `TasksScreen`
  keeps its hooks and calls `task-lists.ts`'s pieces (labels, sentences, `upcomingLabel`, `listRowMenu`, the VoiceOver
  words, `parentLine`), so what the web draws does not change; a web test checks the composer against the pieces.
- **The cost is measured after the row and the list are built and before the screen** (§15.5: "before the Tasks screen
  is built"): two of its four bars (the main actor's work, the first layout of `Open`) need a list and a cell. So the
  cell is checked (Task 6), the row and the list are built alone (Task 7, no screen), the cost is measured (Task 8), and
  only then the screen (Task 9). If a bar is missed, the plan stops at Task 8 and reports.
- **A Tasks menu's choice is sent only while its lists are of today** (§15.6 says the strip's `plan` reads today again):
  a SwiftUI `Menu` left open keeps its items through a redraw, and a menu made on Thursday holds `Tomorrow · Fri 11/27`,
  which after midnight is today. `TasksList` reports each choice with the today of the lists it was drawn from, and the
  screen says `Not done · your text is kept` when that is not `model.today`.
- **`Pick date…`'s popover and `More`'s sheet are anchored on the row's trailing 44-point square level with its first
  line** (§15.6: "a popover from the row's `⋯`"), where `⋯` is drawn: a SwiftUI view's frame in a hosted cell is not
  read back. A popover only on a wide screen; the phone shows a sheet, where the anchor is unused.
- **`TaskLists.ItemID` compares its task id by code units**: Swift's `String` equality is canonical equivalence, and two
  ids equal that way would be one item twice in a diffable snapshot, which crashes. Each list holds a to-do once by code
  units too.
- **The hold records the status read at the tap** (§15.6: "each drawn with the status read once from
  `model.workspace`"): `held: [String: TodoTask.Status]`, read once per tap, so a cell drawn later never searches the
  workspace for it.
- **`navigationItem.title`, not `title`**: with `UITab`, a view controller's `title` can reach its tab's item; the Tasks
  screen sets its navigation item's title only (empty while `Loading tasks…` shows).
- **The control's section is reconfigured, never diffed** (§15.3: "takes no part in a list's diff"): its one item is
  reconfigured when the text size crosses the accessibility threshold or the segment changes.
- **The page not to overtake** (§15.6's table) is read with `DayContent.content(for:today:in:)` (`.page(p)` → `p.id`,
  any other → nil), the day screen's own reading, once per action.
- **`AppModel.act`'s `pageId: String?` changes no caller** (a `String` passes as `String?`), and `RowNotice.text` already
  words `Removed from …` from the receipt.
- **Task 11's seed: `Pay the rent` is planned, starting and due on the day after tomorrow**, so its one Upcoming row
  reads `Do · Due · Start` (§15.11 says "starting tomorrow, due the day after (`Do, Due, Start` order)": two facts on two
  days make two rows of one kind each, which no label orders). Its Open tag is not shown (planned after today).
- **The Tasks UI tests have a server of their own, 3747** (§15.9), seeded by a heredoc in `ui-test.sh` as 3743's is,
  reached through `TEST_RUNNER_DAYTHREAD_TASKS_SERVER_URL`.
- **`Another day` from Tasks keeps a to-do planned today in `Today` (D25, the web's behaviour, mirrored).** Tasks sends
  `plan-task` with no `from` (`planOnAction`, `src/components/plan-on.ts:7-9`), and the server's `planOn` takes a plan row
  off an earlier day page only when that page's date is the command's `from` (and not past) or after the new day
  (`src/domain/workspace.ts:579-587`): today's row stays, as history, and the web's `Today` is `getDayView().planned`,
  the plan rows of today's page whatever the planned day (`tasksOnDay`, `:126-137`; `:1973`). So after `Next week` from
  Tasks the to-do is in `Today` (its menu `Plan today`, no tag), out of `Open`, and in `Upcoming` under its new day; the
  day page draws its row `Moved to Mon 11/30` at regular width. The Core's `Today` is the web's rule (Task 5), the shared
  case shows it (Task 1), and Tasks 5 and 10 test it.
- **Two live day pages of one date** (not reachable from the server, which makes one page a day): which one a to-do's
  ancestry is read from is the web's answer in `tasks/tree.json`'s case `two-day-pages-of-one-date`, not a guess. The
  web sorts the holders with `(a, b) => (a.date! < b.date! ? 1 : -1)` (`src/domain/task-tree.ts:34`), which never
  answers 0, so the order of equal dates is whatever V8's sort leaves; "ties: the first" (§15.5) is not assumed. Task 4
  implements what the file says (the first or the last of the two in page order) and writes which under "Decisions made
  while building". `dayPageId(on:)` is the web's `dayPage` (`find`: the first), which is certain.
- **The template-only to-do and the to-dos with no live row are made by hand in the script**: no command makes them
  (`add-task` refuses a template, `workspace.ts:75-78`; a template's save rewrites every to-do row to its own
  `editor-task:<row id>` and makes no task, `day-template.ts:59-66`, `workspace.ts:1014`). Precedents in
  `scripts/export-core-fixtures.ts`: `aTask` (`:476`) and `handMade` (`:1163`) add a task to `h.ws` directly;
  `setDocument` (`:584`) writes a page's document directly (the events area writes a template page this way, `:1000`);
  `h.ws.pages.push` (`:309`) adds a page. Task 1 names each use.
- **The Xcode project is not edited for a new file**: `Tests`, `UITests` and `App` are file-system-synchronized groups;
  `DaythreadUI` and `DaythreadCore` are packages.
- A correction found while building is written here with its reason before the code that follows it.

## Questions the plan raised (decided; the controller may overrule any)

Each names the option taken, the other, and what it costs if wrong.

1. **The cell check is a spike on a branch of its own** (`spike/native-1e1-cell`, a scratch screen behind a Debug launch
   argument, never merged), whose result Task 7 consumes. The other: build the real row and check it in place. If
   wrong: one throwaway branch; the other would put a row the check may reject on the slice's branch.
2. **The row and the list (`TaskRowView`, `TaskRowLook`, `TasksList`) are a task apart from the screen** (Task 7), so
   the main-actor bars are measured before the screen. The other: one screen task with the cost after it, against
   §15.5's order. If wrong: one more task boundary.
3. **The outline's step is the circle's target width, with no gap after it**: `max(44, the circle symbol's width at the
   body style for the text size)`, `TodoBlockCell`'s rule (`TodoBlockCell.swift:410-412`); the words start at the
   target's trailing edge. The other: the target plus a spacing. If wrong: a sub-task's circle sits a few points left or
   right of its parent's words; one constant.
4. **`Pick date…` and `More` are anchored on the row's trailing 44-point square** (Corrections). The other: the `⋯`
   frame read back from SwiftUI through a preference. If wrong: a popover's arrow a few points off on iPad and the Mac.
5. **A menu made for another today says `Not done · your text is kept`** (Corrections). The other: send it as made. If
   wrong: a choice left open across midnight is refused with words; the other plans the wrong day.
6. **`still` is `TaskLists.holds`, a rule for one to-do** (Corrections). If wrong: two functions to keep in step; Task 5
   pins them against each other.
7. **The hold records the tapped status** (Corrections). The other: read `model.workspace?.task(id)` per cell. If
   wrong: none seen; the other searches the workspace per drawn row.
8. **A segment change keeps the old rows until the new view's lists arrive** (a frame or a few: the kept index is
   reused, only `TaskLists.of` runs off the main actor). The other: work the new view out on the main actor. If wrong:
   the old rows under the new segment for a moment; the other costs up to a frame or more on `Open` at a year's size.
9. **`ScreenNotice.take(_:committing:)`** (Corrections). The other: the day screen commits before calling `take`. If
   wrong: none; the other changes the order `undo_tapped_while_he_composes_sends_nothing_and_keeps_his_words` pins.
10. **`beginAction` is strict**: false whenever any action is out, the same holder's included. The other: a holder may
    begin again. If wrong: none; no site begins twice.
11. **The order's table comes from `tasks/collation.json`** (Corrections). The other: hand-write ICU's root order. If
    wrong: none; the file is the web's own answer.
12. **`Row.spoken` is computed, not stored**, and the repeat's name is left out of it when the row is drawn done. If
    wrong: none; nothing reads it per state.
13. **A `Blocked by` line that goes keeps its height until he drags the list** (`scrollViewWillBeginDragging`), a
    segment change, an account change or the tab's top rule; a scroll the app makes itself otherwise does not end it
    (D23). The other: any change of offset. If wrong: a kept empty line a moment longer.
14. **The control at the accessibility sizes is a `UIButton` with `changesSelectionAsPrimaryAction`** (its title follows
    the chosen `UIAction`, each `.on` when selected) and `showsMenuAsPrimaryAction`, the pop-up indicator. The other: a
    title set by hand. If wrong: one property.
15. **The empty row is a list cell whose content configuration is `UIContentUnavailableConfiguration.empty()`** with the
    sentence as its text (§15.3). If wrong: none.
16. **A ticked row reads done through the circle (`checkmark.circle.fill`) and the words struck in the tertiary
    colour**, the day page's look; the repeat mark goes in the tap's turn. If wrong: none; the web's `.is-done`.
17. **`TaskRowLook` is a value of its own** (inks, struck, where the tag goes, the step, the spoken words, the custom
    actions), tested without a window, because SwiftUI's views in a hosted cell are not read back by unit tests. The
    other: test frames through UIKit. If wrong: a value more.
18. **The reading is a `@concurrent nonisolated static func`** (`AppModel`'s audit's form), injected as `read` so tests
    hold it. If wrong: none.
19. **The Tasks UI tests are a class of their own, `TasksUITests`, on 3747**, each test that changes a to-do with a to-do
    of its own. If wrong: a longer seed.
20. **Twelve tasks** (the brief expects 9 to 12): the row and the list apart from the screen (2), the screen apart from
    its actions, so the outline and hold can be approved while the actions are rejected, and the reverse.
21. **`TasksFixtures`, a world of its own for the hosted tests**, on Thursday 2026-11-26 (Task 7): not `DayScreenFixtures`'
    `task(…)`, which writes no `createdOn`, `links` or `todoRepeats`. If wrong: a second fixtures file.
22. **The Tasks measurement lives in `TypingFeelTests.swift`** (its large workspace and drafts builders are `private
    static`), behind a defaulted `tasks: Bool = false` of `workspace(…)` that leaves the old fixture byte for byte. The
    other: a file of its own with the builders copied. If wrong: a longer file.
23. **`TaskLists.of` asserts its index was built with `ancestry`** (`assert(index.hasAncestry)`), so a caller who forgot
    gets a test failure, not a flat list. If wrong: none.
24. **The typing budget is run once in Task 3** (after the lift and the save on leaving, §15.11), and the day screen is
    measured against the base again in Task 8 after the Core's change. If wrong: one budgeted run more than needed.
25. **One entry point runs a row's item** (`TasksList.perform(_:on:)`): the menu, the swipe, the context menu and
    VoiceOver's custom actions all call it, and it is tested directly; the custom actions' names and order are a value
    (`TaskRowLook.customActions`). That the view wires them is the simulator's to see (ruling 2). The other: each path
    reports on its own. If wrong: one function.
26. **Any of the spike's (a) to (e) failing selects the UIKit fallback whole**, (c) alone included (no "context menu
    dropped" middle way): the fallback's cell is a UIKit view, where the list's context menu is the system's own path.
    The other: keep SwiftUI and drop the context menu. If wrong: a UIKit row where SwiftUI might have done; D5 kept.
27. **The spike's (d) is proved by the three elements alone** (an XCUITest snapshot); the custom actions are a value
    (Question 25) and his eyes (Task 12), since no shell tool reads them. If wrong: a custom action not wired, found by
    him.
28. **The reading's key compares workspaces with `==`** (the day screen's `readingIndexes` rule), and Task 8 measures that
    compare with a tick pending (two equal workspaces of distinct storage) inside the 16 ms bar. The other: key on
    `state.published` and the model's predictions. If wrong: a few milliseconds of `updateProperties` with a tick out;
    the remedy is the other key.
29. **Every row in the worlds is a plan row dated its page's day unless said** (the `Errands` rows have no plan day), and
    `tasksWorld()` creates its to-dos in a stated order (Task 1). If wrong: none; the cases say what the web gives.
30. **The context-menu path of the fallback and the UI tests are written against `TasksList` and accessibility labels
    only**, so Tasks 9 to 11 build unchanged on either form of the row. If wrong: a test that reads a form's internals.
31. **The spike's (f) figure is reported beside Task 8's own first layout**, which keeps its bar; a flagged (f) adds no
    variant. If wrong: one figure compared by eye.
32. **`TasksList` marks an Upcoming header with the `.header` trait itself**, so a hosted test pins it rather than
    relying on what `UIListContentConfiguration.header()` gives. If wrong: none.

**D25 (new, a behaviour of the web the app mirrors, for Brian):** moved to another day from Tasks, a to-do planned today
stays on today's page (as history) and in `Today`, with `Plan today` in its menu (Corrections). Changing it would take a
`from` in the command on both sides (the web's `planOnAction` and the app's `plan`) and new shared cases.

**Of §15.15's decisions, those a person would notice** (D4, D13, D21, D1/D19, D5, D2, D18, D6, D15) and D25 stand as designed;
Task 12 lists them as rulings he may overrule, with Questions 3, 4, 5, 8, 13 and 16 above.

**Where §15 and the code as built cannot both be satisfied, flagged:**

- §15.6's `take` "true when that offer is the shown one": the notice withdraws its `Undo` before reporting the tap
  (Corrections).
- §15.5 "before the Tasks screen is built" for all four bars: two need a list and a cell (Corrections; Tasks 7 and 8).
- §15.6's `still` "worked out on the main actor" as `TaskLists.lists`: for `Open` at a year's size that is the whole
  reading on the main actor at a tap; the plan answers it with a per-to-do rule (Corrections).
- §15.5's index "also walks … drafts": a draft reads as no blocks; not walked (Corrections).
- §15.6 "a popover from the row's `⋯`": anchored on the row's trailing square (Corrections).
- §15.11's seed `Pay the rent` cannot show `Do, Due, Start` as written (Corrections).
- §15.3 "Until the first lists arrive the screen shows the last it had" with §15.3 "A changed segment shows that list
  from the list's top": for a moment the old view's rows show under the new segment (Question 8).

## Review Focus

1. **The lift is behaviour unchanged**: the eleven guards, `noticeOf`'s sites, the order in `undo`, the slot held while
   an action is out and released in `deinit`. Task 2 (the nine named suites' counts before and after;
   `ScreenNoticeTests`; `ActionGateTests.the_day_screen_starts_nothing_while_another_holder_has_one_out`).
2. **The readings against the web**: document order, workspace order, the template-only to-do, the held done to-do, the
   empty trash stamp, the `createdOn`-then-id order with `-`, `.`, `:`, capitals and `editor-task:`, the outline's
   grandparent rule and loop. Task 4 (`the_outline_is_the_webs`), Task 5 (`the_lists_are_the_webs`,
   `holds_agrees_with_the_lists`, `the_order_is_the_webs`).
3. **The hold**: every row of the to-do drawn done in the tap's turn, one second by an injected sleep, the second tap,
   the segment and tab changes, a held row offering nothing. Task 9
   (`a_tick_draws_every_row_of_its_to_do_in_the_taps_turn_and_holds_them_one_second`,
   `a_second_tap_in_the_second_reopens_and_ends_the_hold`, `the_hold_survives_a_segment_change_and_a_tab_change`).
4. **The reading off the main actor**: numbered, owner-checked, only when something it reads changed, nothing while off
   screen. Task 9 (`an_older_reading_is_never_applied_over_a_newer`,
   `a_state_with_the_same_workspace_brings_no_reading`, `off_screen_it_works_nothing_out_and_catches_up_on_return`).
5. **Each action and its Undo**: the command's bytes, the page not overtaken in each of today's three states, `still`,
   the stale menu, offline, one action at a time across the two screens. Task 10 (`not_today_sends_the_day_rows_form`,
   `plan_today_is_sent_in_each_of_todays_page_states`, `a_choice_after_the_to_do_left_the_list_sends_nothing`,
   `one_action_at_a_time_across_tasks_and_the_day_screen`).

---

### Task 1: The web: the Tasks screen's words and rules in `task-lists.ts`, as shared cases

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Create: `src/components/task-lists.ts`, `tests/task-lists.test.ts`
- Modify: `src/components/tasks-screen.tsx` (imports the pieces; `taskViews`, `TaskView`, `viewLabels`,
  `upcomingLabel` move out and are re-exported where `src/routes/tasks.tsx` imports them), `src/components/task-tree.tsx`
  (`ParentLine` uses `parentLine`'s blank check), `scripts/export-core-fixtures.ts` (a `tasks/` area after
  `facts-actions/`, and its README lines)
- Create (generated): `fixtures/core/tasks/{lists,tree,menus,words,collation}.json`,
  `fixtures/core/tasks/actions/{plan-today-from-tasks,another-day-for-a-to-do-planned-today}.json`; regenerated:
  `fixtures/core/README.md`
- Not modified: any Swift file (the new directory is read by no existing pin: `Fixtures.actionNames()` lists
  `actions/` only, `factsActionNames()` `facts-actions/` only).

**Interfaces** (in `task-lists.ts`, no React; bodies the expressions `tasks-screen.tsx` holds today, moved unchanged).
**Imports carry their `.ts` extension**, as every pure module the script and `node --test` reach does
(`plan-on.ts:3-4`, `row-menu-model.ts:4-5`, `blockers-view.ts:3-5`): `./dates.ts`, `./task-ticks.ts`,
`./todo-repeat-view.ts`, `./blockers-view.ts`, `../domain/workspace.ts`, `../domain/upcoming.ts`,
`../domain/task-tree.ts`, and `import type` for `../domain/types.ts`; never a line copied from `tasks-screen.tsx`, whose
imports have none. No `.tsx` file is imported.

```ts
export const taskViews = ['today', 'upcoming', 'open', 'paused'] as const
export type TaskView = (typeof taskViews)[number]
export const viewLabels: Record<TaskView, string>            // Today, Upcoming, Open, Not today
export const emptySentences: Record<TaskView, string>        // the four sentences of tasks-screen.tsx:53-67
export const loadingWords = 'Loading tasks…'
/** 01 §76 order: Do, then Start · Due, except Due leads once the deadline is within 2 days (past included). */
export function upcomingLabel(task: Pick<Task, 'deadlineOn'>, kinds: readonly UpcomingKind[], today: LocalDate): string
export const markDoneLabel = (title: string): string => `Mark ${title} done`
export const actionsLabel = (title: string): string => `Actions for ${title}`
/** `↳ <title>` above a sub-task's words; null when the title is blank after `trim()` (ParentLine's rule). */
export function parentLine(title: string | undefined): string | null
export type TaskMenuIntent = { kind: 'plan'; date: LocalDate } | { kind: 'not-today' } | { kind: 'pick' }
export interface TaskMenuGroup { title?: string; items: { label: string; intent: TaskMenuIntent }[] }
/** A list row's ⋯ (tasks-screen.tsx:121-130), less its third group: first `Plan today` / `Bring back to today` (plan on
 *  today) or `Not today` when planned today; then `Another day`: every `anotherDayOptions(today)` as
 *  `<label> · <shortLabel>` (plan on that day), then `Pick date…` (pick). */
export function listRowMenu(o: { paused: boolean; plannedToday: boolean; today: LocalDate }): TaskMenuGroup[]
export interface TaskListRow {
  taskId: string; words: string; depth: number; parent: string | null; tag: string | null; passed: boolean
  setAside: boolean; repeat: string | null; blockedBy: string | null
}
export interface TaskListSection { date: LocalDate | null; title: string | null; rows: TaskListRow[] }
/** One list as the screen draws it, `held` the to-dos whose tick is held: `getDayView` / `getUpcomingByDate` over
 *  `heldWorkspace`, the outline by `asTaskTree` over `taskAncestry(workspace)`, each row's tag (`taskDateTag` with the
 *  planned day, or the Upcoming label), `deadlinePassed`, the list's `paused` prop, `repeatMarkName` of `repeatsIn` when
 *  not drawn done, `blockedByWords` of `blockedIn`; `parent` the outside parent's title, null when `parentLine` is. */
export function taskListSections(workspace: Workspace, today: LocalDate, view: TaskView, held: readonly string[]):
  { sections: TaskListSection[]; empty: string }
```

  `parent` is the title alone (the app draws `↳ `); `tag` is null where the web draws none (`''`); `held` becomes a
  `Ticks` map of `{ to: 'done', phase: 'holding', token: 0 }` for `heldWorkspace`; "drawn done" is `held.includes(id) &&
  task.status === 'done'` in the unheld workspace. For `Today`, `Open` and `Not today` one section `{ date: null, title:
  null, rows }`, none when the list is empty; for `Upcoming` one per date, `title` `longLabel(date)`. `empty` is the
  view's sentence always.

  `tasks-screen.tsx` then reads `viewLabels`, the empty sentences, `loadingWords`, `upcomingLabel`, `markDoneLabel`,
  `actionsLabel` and the first two groups of `listRowMenu` (each intent mapped: `plan` → `planOn(task, date)`,
  `not-today` → `notToday(task, today)`, `pick` → `pickDate(today, date => planOn(task, date))`), and keeps its third
  group as it is.

**The cases** (each value computed by the web's functions, never written by hand; the script asserts each case's chosen
values against a literal, as the other areas do; today `TODAY`, Thursday 2026-11-26; worlds built with `harness()` and
the server's own commands, as `facts-actions/`' are, except where no command can reach a state, which is written into
`h.ws` directly as the script's other areas do (Corrections: `aTask`/`handMade` `:476`/`:1163`, `setDocument` `:584`,
`h.ws.pages.push` `:309`); `taskOf(id)` the editor's `editor-task:<id>` form; **every to-do row is a plan row dated its
page's day unless said**; the `Errands` rows are plan rows with `planDate` `''`, so they plan nothing):

- **`tasks/lists.json`**: `[{ name, workspace, today, view, held, sections, empty }]` from `taskListSections`, 10 cases.
  The world `tasksWorld()`, made in this order (so `workspace.tasks` holds the to-dos in this order, which `Open`
  and `Not today` show): (1) yesterday's page (`ensure-day`) saved with `Read a chapter`, then `Clean the garage` with
  `Sort the boxes` nested under it (one `save-editor` of the page, as `ui-test.sh`'s 3743 seed nests), then
  `task-status` done of `Clean the garage`; (2) today's page saved with, in order, `Pack the bag` with `Buy sunscreen`
  nested, `Call the bank`, `Take out the bins`, a row with no words and a row of two spaces; `set-task-dates` due today
  on `Call the bank`; `set-todo-repeat` weekly from the schedule on `Take out the bins`; (3) tomorrow's page saved with
  `Book the flights` and `Choose seats` nested; (4) `Errands` (`create-document`, `errands`) saved with `Fix the bike`,
  `Paint the fence`, `Buy paint`; `link-tasks` with `Paint the fence` blocked by `Buy paint` (the script asserts
  `blockedIn` reads it so); (5) `Water the ferns` added to today's page (`add-task`, `plannedOn` today), set aside
  (`not-today`), then a plan row of it saved onto today's page again, then a second plan row of `Pack the bag` saved at
  the page's end; (6) by hand (`aTask` with the title, as `handMade` does): `Tidy the desk`, with one to-do row of it
  written into the day template's document by `setDocument`; `Water the plants` (`paused` true, due 2026-11-30) and
  `Renew the passport` (start 2026-11-29, due 2026-12-01), with no row anywhere; (7) by commands: `Pay the rent` and
  `Book the hotel` (`ensure-day`, then `add-task` on that day's page with `plannedOn`, `attentionOn`, `deadlineOn`
  2026-11-28 and 2026-11-29), `File the taxes` (`add-task` on tomorrow's page, `plannedOn` 2026-11-27, `deadlineOn`
  2026-11-24). Every `aTask`'s `createdOn` is `2026-11-01`.
  - `today-in-document-order` (today): `Pack the bag` 0, `Buy sunscreen` 1, `Call the bank` 0 tag `Due today`, `Take
    out the bins` 0 repeat `Repeats every week`, `Water the ferns` 0 `setAside` false; the blank rows and the second row
    of `Pack the bag` absent.
  - `open-in-workspace-order` (open): in this order `Read a chapter` (tag null), `Sort the boxes` (depth 0, parent
    `Clean the garage`, tag null), `Pack the bag`, `Buy sunscreen` (depth 1), `Call the bank` (`Due today`), `Take out
    the bins`, `Fix the bike` (`Unscheduled`), `Paint the fence` (`Unscheduled`, blockedBy `Blocked by Buy paint`), `Buy
    paint` (`Unscheduled`), `Tidy the desk` (`Unscheduled`), `Renew the passport` (`Start Sun · Due Tue`); `Book the flights`,
    `Choose seats`, `Pay the rent`, `Book the hotel`, `File the taxes`, `Water the plants`, `Water the ferns` and `Clean
    the garage` absent.
  - `not-today` (paused): `Water the ferns`, then `Water the plants` (`Due Mon`), both `setAside` true.
  - `upcoming` (upcoming): titles `Fri, Nov 27`, `Sat, Nov 28`, `Sun, Nov 29`, `Mon, Nov 30`, `Tue, Dec 1`; under Nov 27
    `Book the flights` (`Do`), `Choose seats` (`Do`, depth 1), `File the taxes` (`Do`, passed true), in the order the web
    gives; under Nov 28 `Pay the rent` `Do · Due · Start`; under Nov 29 `Book the hotel` `Do · Start · Due` and `Renew
    the passport` `Start`; under Nov 30 `Water the plants` `Due`, `setAside` true; under Dec 1 `Renew the passport`
    `Due`.
  - `upcoming-order-by-created-on-then-id` (upcoming): a workspace written as JSON (no server: its ids and `createdOn`
    are chosen), no pages, to-dos all open and due 2026-11-30, `createdOn` `2026-11-01` with ids `a-1`, `a.1`, `a:1`,
    `A-1`, `a1`, `editor-task:n1`, `editor-task:n10`, `editor-task:n2`, and one `createdOn` `someday` with id `b`: one
    section, rows in the web's order (whatever `localeCompare` gives; the script asserts only that it is not the code
    unit order, so the case can tell the two apart).
  - `today-page-with-an-empty-trash-stamp` (today): `tasksWorld()` with today's page's `trashedAt` set to `""` in the
    JSON: the same rows as the first case.
  - `today-page-in-trash` (today): today's page deleted (`delete-page`): no section, `empty` `Nothing planned for today.`
  - `a-held-done-to-do-is-still-listed` (open, held `[Read a chapter]`, after `task-status` done of it): `Read a chapter`
    listed, repeat null.
  - `nothing-upcoming` (upcoming), `nothing-set-aside` (paused): a world of today's page alone; no section, their
    sentences.
- **`tasks/tree.json`**: `[{ name, workspace, ids, rows: [{ id, depth, outsideParent }] }]` from `asTaskTree(ids,
  id => id, taskAncestry(workspace))`, 11 cases, each world with nesting written by a save:
  `parent-and-child-listed` (P over C, ids [P, C]: `[(P,0,null),(C,1,null)]`); `grandparent-listed-parent-not` (G over P
  over C, ids [G, C]: `[(G,0,null),(C,1,null)]`); `no-listed-ancestor` (G over P over C, ids [C]: `[(C,0,P)]`);
  `a-loop-across-two-pages` (the shape of `tests/evidence/ratchet-b28/cycle.ts`, not its code, whose `add-task` with
  `sectionId` and `plan-task` with `section` the schema no longer takes: built on `harness()`, A over B yesterday, B
  over A today, A planned today, B planned yesterday; the rows the web gives); `rows-on-two-pages-
  the-planned-days-page-wins`, `…-the-newest-day-page-wins`, `…-the-first-page-wins` (a to-do nested differently on two
  pages; the parent the chosen page gives); `under-a-row-on-the-day-template` and `under-a-row-on-a-rows-template` (a
  page of type `template` with an id `rows-of:<database id>`, made as the web makes one, or added to the JSON by hand
  when no command makes one: `taskAncestry` reads only its type, stamp and document); `under-a-line-that-is-no-to-do` (C
  nested under a paragraph nested under P: `[(P,0,null),(C,1,null)]`); `two-day-pages-of-one-date` (two live day pages
  dated 2026-11-24, the second pushed into `h.ws.pages` by hand with the first's date and an id of its own, C nested
  under P on the first and under Q on the second, C not planned on that day; ids [P, Q, C]: whatever the web gives,
  written as it is; the script records in the case a field `chosen`, the id of the page `taskAncestry` read C from).
- **`tasks/menus.json`**: `[{ paused, plannedToday, today, groups }]`, `groups` `listRowMenu`'s, for both `paused`, both
  `plannedToday`, and each `today` of 2026-11-23 (Mon) to 2026-11-29 (Sun): 28 cases. Asserted on Thursday: not paused,
  not planned today: `[{ items: [['Plan today', plan 11-26]] }, { title: 'Another day', items: [['Tomorrow · Fri 11/27',
  plan 11-27], ['This weekend · Sat 11/28', plan 11-28], ['Next week · Mon 11/30', plan 11-30], ['Pick date…', pick]] }]`;
  paused: `Bring back to today`; planned today, either: `Not today` (`not-today`). And on every day the Another day labels
  equal `anotherDayItems`' (`task-row.tsx:41-50`).
- **`tasks/words.json`**: `{ views: [[view, label]], empty: [[view, sentence]], loading, upcoming: [[kinds, deadlineOn,
  today, text]], markDone: [[title, text]], actions: [[title, text]], parentLine: [[title, text]] }`, with `upcoming`
  `[['do'], null, T, 'Do']`, `[['do', 'start', 'due'], '2026-11-28', T, 'Do · Due · Start']`, `[['do', 'start', 'due'],
  '2026-11-29', T, 'Do · Start · Due']`, `[['start', 'due'], '2026-11-24', T, 'Due · Start']`, `[['start'], null, T,
  'Start']`; `parentLine` `['Clean the garage', '↳ Clean the garage']`, `['  ', null]`, `['', null]`.
- **`tasks/collation.json`**: `{ order, pairs }`: `order` the 95 characters U+0020 to U+007E sorted by `(a, b) =>
  a.localeCompare(b, 'en-US')`; `pairs` `[a, b, sign]` for every ordered pair of `['a-1', 'a.1', 'a:1', 'A-1', 'a1',
  'A1', 'aa', 'Ab', 'b', 'editor-task:n1', 'editor-task:n10', 'editor-task:n2', '2026-11-01', 'someday', '']`, `sign`
  `Math.sign(a.localeCompare(b, 'en-US'))`. At the script's start: the same `order` sorted with no locale must equal it,
  or the script throws `the default collation is not en-US's for ASCII`.
- **`tasks/actions/<name>.json`**: `{ before, taskId, today, action, receipt, after, notice }`, `action`
  `planOnAction(id, date, TODAY)` (no `from`) applied by the server's own code, `after` holding the Undo marker
  `{ operationId: "cmd-<name>", revision }`, `notice` `planOnNotice`'s:
  - `plan-today-from-tasks`: `Read a chapter` (planned yesterday) planned today: `plannedOn(after)` today; notice `On
    today`.
  - `another-day-for-a-to-do-planned-today`: `Pack the bag` (planned today) to 2026-11-30: `plannedOn(after)`
    2026-11-30; today's page still holds its plan row (history: no `from` is sent, `workspace.ts:579-587`), so
    `taskListSections(after, TODAY, 'today', [])` still lists it (D25), it is out of `Open`, and under Nov 30 in
    `Upcoming` with `Do`; notice `Moved to Mon 11/30`. The script asserts all four.
- The README gains the `tasks/` lines (each file's shape as above).

- [ ] **Step 1:** `tests/task-lists.test.ts`: `listRowMenu` on Thursday for each of the four combinations (labels and
  intents as above); `upcomingLabel` for the five `words.json` cases; `parentLine('  ')` null; `markDoneLabel('Buy
  paint')` `Mark Buy paint done`; `actionsLabel('Buy paint')` `Actions for Buy paint`; `taskListSections` on a small
  world: Today in document order, a to-do planned tomorrow absent from Open, a set-aside to-do with `setAside` true in
  Upcoming and false in Today, a held done to-do listed in Open, and (D25) a to-do planned today moved by `plan-task`
  with no `from` to a later day still listed in Today.
- [ ] **Step 2:** Move the pieces; `tasks-screen.tsx`, `task-tree.tsx` and `routes/tasks.tsx` call them. `npm test`, `npm
  run typecheck`. Expected: all pass, every existing test unchanged.
- [ ] **Step 3:** The fixture area. `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`, `npm test`, `npm
  run typecheck`. Expected: all pass; `git status --short fixtures/` lists the seven new files (`??`) and the README
  (` M`), no other file.
- [ ] **Step 4:** The Core's `swift test` (no Swift file changed). Expected: `Test run with N tests passed`, none failed.
- [ ] **Step 5: Look**: the web's phone layout, a dev server from this checkout started as `ui-test.sh`'s `start` does
  (`env -u DAYTHREAD_AUTH -u OPENROUTER_API_KEY -u OPENROUTER_MODEL -u OPENROUTER_BASE_URL DAYTHREAD_AUTH=off
  DAYTHREAD_STORAGE=sqlite DAYTHREAD_SQLITE_PATH=<scratchpad>/look/workspace.sqlite
  DAYTHREAD_LOCAL_DATA_PATH=<scratchpad>/look/empty.json node node_modules/vite/bin/vite.js --host 127.0.0.1 --port 3761
  --strictPort`, never 3000), at a phone's width: the four pills, a row's `⋯` with its three groups, `Loading tasks…` on a cold
  load, an Upcoming row with ` Not today`, as before. Report it in the pull request.
- [ ] **Step 6: Commit** `feat(native): the Tasks screen's words and rules in task-lists.ts, with their shared cases`.

### Task 2: UI: `ScreenNotice`, and one action at a time for the whole app

The notice's machinery leaves `DayViewController` for `ScreenNotice`, behaviour unchanged, then the model holds the
action out. Steps 1 and 2 are exempt from red (Global Constraints); Step 3 is red first.

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/ScreenNotice.swift`, `native/Tests/ScreenNoticeTests.swift`,
  `native/Tests/ActionGateTests.swift`
- Modify: `…/DaythreadUI/DayViewController.swift` (the notice's machinery out; `actionOut`'s `didSet` and `deinit`; the
  eleven guards), `…/DaythreadUI/AppModel.swift` (the gate, beside `holdUndoSlot`)

**Interfaces:**
- Consumes: `NoticeView`, `Notice`, `RowActed`, `AppModel.offersUndo`, `AppModel.holdUndoSlot`.
- Produces:

```swift
/// A screen's notice and its `Undo` (§15.6): what every screen shows the same way. One per screen.
@MainActor
final class ScreenNotice {
  /// The operation the shown `Undo` names, and whether that `Undo` is the server's slot (`.server`, `.snooze`) or not
  /// (a skip's `.reopen`).
  struct Offer: Equatable { let operationId: String; let usesSlot: Bool }

  let notice: NoticeView
  /// Set by `show`, cleared by `forget` (and by a withdrawal).
  private(set) var offer: Offer?
  /// What it last told the model of its hold of the slot (tests read it).
  private(set) var holdsSlot: Bool

  init(
    model: AppModel, sleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
    voiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning },
    announce: @escaping @MainActor (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) },
    actionIsOut: @escaping @MainActor () -> Bool, onWithdrawn: @escaping @MainActor (String) -> Void)
  // `sleep`, `voiceOverRunning` and `announce` are handed to the `NoticeView` it makes, as `NoticeView.init` takes them
  // today (`NoticeView.swift:82-94`); `actionIsOut` and `onWithdrawn` are the screen's, captured `[weak self]`.

  /// Shows `notice` and keeps `offer` (nil clears any offer kept); an offer that uses the slot is followed (`followUndo`, moved from
  /// `DayViewController.swift:1192-1204`): once `model.offersUndo` is false, the offer is forgotten, `onWithdrawn(op)`
  /// called and the notice's `Undo` withdrawn, in that order.
  func show(_ notice: Notice, offering offer: Offer?)
  func forget()
  /// `noteUndoSlot` (`:1210-1216`), moved: holds the slot while `actionIsOut()` or the shown notice offers an offer that
  /// uses it. Called by the notice's `onChange` (set here) and by the screen when its action starts or ends.
  func noteSlot()
  /// `say(_: RowActed, …)` (`:1161-1173`) less its record: `.done` shows the words with `Undo` when
  /// `model.offersUndo`, offering `Offer(op, usesSlot: true)`, and returns that offer; `.notDone` shows `Not done · your
  /// text is kept` (6 s) and returns nil.
  @discardableResult func say(_ acted: RowActed) -> Offer?
  /// An `Undo` tapped: false unless `operationId` is the kept offer's. The offer is forgotten, `committing` runs, and for
  /// an offer that uses the slot `model.offersUndo` is read: false withdraws the notice's `Undo` and answers false.
  func take(_ operationId: String, committing: () -> Void = {}) -> Bool
  /// An `Undo`'s answer, shown with no offer.
  func said(_ answer: Notice)
  /// The notice over `view`, pinned to its edges: the body of the day screen's `viewDidLoad` lines (`:378-382`); called
  /// from the screen's `viewDidLoad` with its own view.
  func attach(to view: UIView)
  /// The notice over the controller's navigation controller's view (or its own), `barGuide` the controller's safe area
  /// when it is the navigation's, brought to the front when already there, as `viewIsAppearing` places it today
  /// (`:400-410`); called from the screen's `viewIsAppearing`.
  func place(in controller: UIViewController)
  func dismiss()
}

// In `AppModel`'s class body, beside `holdsUndoSlot` (`AppModel.swift:129-134`; an `@Observable` class takes no stored
// property in an extension):
//   /// True while some holder has an action (or an `Undo`) out. Observed.
//   public private(set) var actionIsOut = false
//   @ObservationIgnored private var actionHolder: ObjectIdentifier?
extension AppModel {
  /// True and held for `holder` when no action is out; false otherwise (the same holder's included).
  public func beginAction(for holder: AnyObject) -> Bool
  /// Ends `holder`'s action; nothing when another holds it, or none is out.
  public func endAction(for holder: AnyObject)
}
```

  **The day screen's `ScreenNotice`** is `lazy var screenNotice = ScreenNotice(model: model, sleep: noticeSleep,
  voiceOverRunning: voiceOverRunning, actionIsOut: { [weak self] in self?.actionOut != nil }, onWithdrawn: { [weak self]
  _ in self?.noticeOf = nil })`, its two values now stored properties set in `init`. Its `actionIsOut` is the screen's
  OWN action (`actionOut != nil`, today's `noteUndoSlot` at `:1212`), not `model.actionIsOut`: a Tasks action holds the
  slot through the Tasks screen's own `ScreenNotice`. `viewDidLoad` calls `screenNotice.attach(to: view)` and
  `viewIsAppearing` `screenNotice.place(in: self)`. Every `notice.show` site goes through `ScreenNotice`, as Corrections
  lists them by line.

  **The day screen keeps** `ActionOrigin`, `Acted`, `UndoOf`, `Skip`, `noticeOf`, `skipShown`, `showSkipped`,
  `showSkippedAgain`, `stillShows`, its dimming, and every `say` that words a draft's answer. `noticeOf` is set only
  right after `screenNotice.show(_, offering:)` with an offer of the same `operationId` (`.server`/`.snooze`: `usesSlot`
  true; `.reopen`: false); its `didSet` calls `screenNotice.forget()` when it becomes nil; every one of its nil sites
  stays. `onWithdrawn` sets `noticeOf = nil`. `undo(_:)` reads: guard `!model.actionIsOut`, `noticeOf` of that
  operation; `let taken = screenNotice.take(operationId, committing: document.commitComposition)` (a `.reopen`'s offer
  does not use the slot, so it is taken unread); `noticeOf = nil`; guard `taken`; then as now. `notice.onUndo` and
  `notice.onChoose` stay the screen's.

- [ ] **Step 1: Moved, behaviour unchanged.** Record the counts of `RowActionTests`, `DayFactsActionTests`,
  `DraftDecisionTests`, `DraftAskTests`, `DraftMoreOpenTests`, `DraftMoveToTests`, `DraftAnotherDayTests`,
  `NoticeViewTests`, `EventJumpTests` (39, 25, 31, 26, 15, 20, 17, 42, 18 `@Test` at `e064bf09`; the builder counts what
  runs). Move as above. Run those nine suites, then the app's unit tests in full and the Mac Catalyst build. Expected:
  pass, the same counts, no assertion changed (`git diff --stat native/Tests` empty). Commit `feat(native):
  ScreenNotice, the notice's machinery lifted out of the day screen, unchanged`.
- [ ] **Step 2: ScreenNotice's own tests** (`ScreenNoticeTests`, hosted: a `UIViewController` in `testWindow(width:
  402)` inside a `UINavigationController`, `ScreenNotice` placed in it, a `Harness` whose copy's undo marker is `op1`;
  `neverEnding` notice sleep), each seen to fail once against its rule turned the other way, not committed:
  - `an_offer_that_uses_the_slot_is_withdrawn_when_the_slot_moves`: `show(Notice(text: "On today", kind: .done,
    undoing: "op1"), offering: Offer(operationId: "op1", usesSlot: true))`: `holdsSlot`, `model.holdsUndoSlot`; a state
    whose marker is `op2` (the server's next workspace, `refresh()`): soon `notice.shown?.undoing == nil`, `offer ==
    nil`, `onWithdrawn` called once with `op1`, `model.holdsUndoSlot` false, the words still `On today`.
  - `an_offer_that_does_not_use_the_slot_stays_when_the_slot_moves`: the same with `usesSlot: false`: soon the state whose marker is `op2` is the model's (a positive wait), then `turns()`;
    `notice.shown?.undoing == "op1"`, `onWithdrawn` never called, `holdsSlot` false throughout.
  - `the_slot_is_held_while_an_action_is_out`: `actionIsOut` reads a test variable; set true, `noteSlot()`:
    `model.holdsUndoSlot`; false, `noteSlot()`: not.
  - `a_screen_notice_gone_lets_go_of_the_slot`: held, then the `ScreenNotice` released (no reference left): soon
    `model.holdsUndoSlot` false.
  - `take_is_false_for_another_operation_and_after_a_withdrawal`: `take("op9")` false; after the slot moved, `take("op1")`
    false.
  - `take_commits_before_it_reads_the_slot`: `committing` makes a word ahead of the state (`model.wrote(…)`): `take`
    false and the notice's `Undo` withdrawn.
  - `say_a_failure_shows_not_done_with_no_offer`: `say(.notDone)`: `Not done · your text is kept`, kind `.failed`, nil.
  - `show_with_no_offer_clears_the_offer_kept`: an offer shown, then `show(Notice(text: "Couldn't find that line", kind:
    .notFound, undoing: nil), offering: nil)`: `offer == nil`, `holdsSlot` false.
  - `placed_over_the_navigation_view_under_its_bar`: the host in a `UINavigationController` in a window;
    `attach(to: host.view)`: `notice.superview === host.view`; then `place(in: host)` (as at `viewIsAppearing`):
    `notice.superview === navigation.view`, `notice.frame == navigation.view.bounds`, `notice.barGuide ===
    host.view.safeAreaLayoutGuide`, it is `navigation.view.subviews.last`; another subview added to `navigation.view`,
    `place(in: host)` again: the notice is the last subview again. Without a navigation controller: over `host.view`,
    `barGuide` nil.
  - `the_day_screens_notice_sits_over_its_navigation_view` (a `RowScreen`): `screen.notice.superview ===
    screen.navigationController?.view` once drawn.
  Commit `test(native): ScreenNotice's own rules`.
- [ ] **Step 3: Write the failing tests** (`ActionGateTests`, `@MainActor`, `Harness`):
  - `one_begun_on_one_holder_refuses_another`: holders `a`, `b` (plain objects): `beginAction(for: a)` true,
    `actionIsOut`; `beginAction(for: b)` false; `beginAction(for: a)` false; `endAction(for: b)`: still out;
    `endAction(for: a)`: not out; `beginAction(for: b)` true.
  - `the_day_screen_starts_nothing_while_another_holder_has_one_out`: a `RowScreen` with today's page holding a to-do
    `r1`; `model.beginAction(for: other)`; the row's swipe `Tomorrow`: soon `model.actionIsOut` (true, the positive wait), then `turns()`: `server.sent` unchanged, no
    notice; `endAction(for: other)`, the swipe again: one `plan-task` sent.
  - `the_day_screens_action_is_the_models`: commands held (`server.holdCommands()`), the row's swipe `Tomorrow`:
    `model.actionIsOut`; released: soon not.
  - `the_day_screen_gone_lets_go_of_its_action`: commands held, the swipe, the `RowScreen` closed and released: soon
    `!model.actionIsOut`.
  App unit test command with `-only-testing:DaythreadTests/ActionGateTests`. Expected: fails to compile (the accepted
  red). Commit `test(native): one action at a time for the whole app (red)`.
- [ ] **Step 4:** Implement the gate and the day screen's use of it (Corrections). The app's unit tests in full; the Mac
  Catalyst build. Expected: pass, the nine suites' counts as in Step 1.
- [ ] **Step 5: Commit** `feat(native): one action at a time for the whole app, held by the model`.

### Task 3: UI: leaving the Today tab saves, and `act` with no page

**Files:**
- Create: `native/Tests/LeavingTodayTests.swift`, `native/Tests/ActWithoutAPageTests.swift`
- Modify: `…/DaythreadUI/DayViewController.swift` (`viewWillDisappear`), `…/DaythreadUI/AppModel.swift` (`act`'s
  `pageId: String?`), `docs/plan/native-phase-1e1.md` ("Cost, measured": the budget's run)

**Interfaces:**
- Produces: `DayViewController.viewWillDisappear(_:)`: `document.commitComposition()`, then `model.saveNow()` (§15.7, D9).
  `AppModel.act(_:taskId:pageId: String?, pageDate:owner:still:)`: nil is no page to wait for (`performWaited`'s
  `notOvertaking: nil`).

- [ ] **Step 1: Write the failing tests:**
  - `LeavingTodayTests.leaving_the_today_tab_sends_his_words_at_once`: a `Harness` with `sleep: neverEnding` (the
    engine sends nothing by itself), `AppTabBarController` in `testWindow(width: 402)`, today's page with a line `l1`;
    ` and more` typed at its end; `tabs.selectedTab = tabs.tabs[1]`: eventually `server.sent` holds a `save-editor` of
    `day:2026-11-25` whose document holds `and more`.
  - `leaving_the_today_tab_commits_his_composition_first`: marked text `今` set in `l1`'s text view
    (`setMarkedText("今", selectedRange:)`), the tab changed: the text view's `markedTextRange` nil and the saved document
    holds `今`.
  - `ActWithoutAPageTests.not_today_with_no_page_to_wait_for_is_sent_and_worded`: a `Harness` with its clock at
    Thursday noon (`Date(timeIntervalSince1970: 1_795_694_400)`, as `RowActionTests`' `thursdayNoon`) whose copy has a
    to-do `t1` planned today (2026-11-26) and due Friday 2026-11-27; `model.act(.notToday, taskId: "t1", pageId: nil, pageDate: today, owner: "one")
    { true }` with the server answering `applied` (`receipt` message `Set aside`): `.done(text: "Not today — won’t carry
    over · due Fri still tracked", operationId:)`; `server.sent.last` is `{"type":"not-today","taskId":"t1","date":"2026-11-26","onlyThisDay":true}`
    (`JSON.write`).
  App unit test command with the two suites. Expected: the second fails to compile (`pageId: nil`); the first fails (no
  save sent: the engine's own wait never runs out). Commit `test(native): leaving Today saves, and Not today with no page
  (red)`.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** Before running: `grep -n "close()\|selectedTab\|isHidden = true" native/Tests/*.swift` and, for each
  test that closes a day screen or changes tab and then reads `server.sent` (or counts saves, `savesAnswered`, the
  engine's drafts), note it: hiding a window or changing a tab now sends `viewWillDisappear`, so a `save-editor` may
  appear where none did. A failure of such an assertion caused only by that save is this task's expected change: the
  assertion is updated, named with its reason under "Decisions made while building"; any other failure is a regression
  and is fixed in the code. Then the app's unit tests in full; the Mac Catalyst build; then, alone, inside the lock, the
  typing budget once (`TypingFeelTests`, budgeted). Expected: pass; every median under its limit. Write the two medians, the date and
  the commit under "Cost, measured", "Task 3".
- [ ] **Step 4: Commit** `feat(native): leaving the Today tab commits and saves at once; act takes no page`.

### Task 4: Core: each to-do's ancestry, when asked, and the outline

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskTree.swift`,
  `…/Tests/DaythreadCoreTests/TaskTreeTests.swift`, `…/Tests/DaythreadCoreTests/TodoIndexAncestryTests.swift`
- Modify: `…/Sources/DaythreadCore/TodoIndex.swift`

**Interfaces:**
- Consumes: Task 1's `tasks/tree.json`; `TodoIndex` as built: its private walk `private static func rows(in:of:at:day:
  chips:sources:heading:topLevel:)` (`TodoIndex.swift:104`), which this task extends (it stays private), the internal
  `static func isLive(_:)` (`:98`), the loop over `workspace.pages` in `init` (`:73-84`), and the public `rows(of:)`
  (`:223`) and `plannedOn(_:)` (`:217`).
- Produces:

```swift
/// The web's `Ancestry` (`task-tree.ts:11`): the to-do rows above a to-do's row on its chosen page, nearest first, never
/// itself; `fromDay` that page's date when it is a day page (the web's `from`, `''` otherwise).
public struct TaskAncestry: Hashable, Sendable {
  public let parents: [String]
  public let fromDay: LocalDate?
}

extension TodoIndex {
  /// `ancestry`: also records, in the same walk, each page's first row of each to-do with the to-do rows above it, each
  /// page's plan rows in document order, and each day's first `daily` page; and walks the pages of type `template` not in
  /// Trash for the ancestors only (never for `rows(of:)`, `plannedOn` or anything else). Without it nothing more is
  /// recorded or walked: the index is built as today.
  public init(_ workspace: Workspace, reusing previous: TodoIndex? = nil, ancestry: Bool = false)
  public var hasAncestry: Bool { get }
  /// `taskAncestry`'s entry: the chosen page is the first holder (in the workspace's page order) of type `daily` dated
  /// `plannedOn(taskId)`, else the holder of type `daily` with the latest date (two of one date: as `tasks/tree.json`'s
  /// `two-day-pages-of-one-date` says the web chooses), else the first holder.
  /// Nil without `ancestry`, for a to-do with no row on a page not in Trash, or with no to-do row above its row there.
  public func ancestry(of taskId: String) -> TaskAncestry?
  /// The web's `dayPage`: the first page of type `daily` dated `day` whose `trashedAt` is absent or empty. Nil without
  /// `ancestry`.
  public func dayPageId(on day: LocalDate) -> String?
  /// The to-do ids of the page's plan rows (`role` exactly `plan`), in document order, every row; empty without
  /// `ancestry` or for a page that is not live.
  public func planRows(onPage pageId: String) -> [String]
}

/// `asTaskTree` (`task-tree.ts:46-80`).
public enum TaskTree {
  public struct Row: Hashable, Sendable {
    public let id: String
    public let depth: Int
    /// The nearest ancestor, only for a row with no listed ancestor at all (`parents[0]`).
    public let outsideParent: String?
  }
  /// `ids` in outline order: a row's parent is its nearest ancestor that is listed; a loop of parents is broken at the
  /// row whose ancestry's `fromDay` is oldest (nil oldest; ties: the later in `ids`), as often as loops remain; then each
  /// row with no parent in `ids`' order, its children after it in `ids`' order, depth one more each level; then any row
  /// not yet placed at depth 0. A second occurrence of an id is left out. `index` was built with `ancestry`.
  public static func rows(of ids: [String], index: TodoIndex) -> [Row]
}
```

  The rules, with no per-to-do search of `workspace.pages`: holders and their pages' records are read from what the
  walk kept; `TaskTree` places children from a map built once (parent id → children in `ids`' order) and places them
  with a stack of its own (no recursion on depth); the loop-breaking pass is the web's (`task-tree.ts:49-63`), with each
  id's place in `ids` read from a dictionary rather than `findIndex`. Ids compare by code units throughout.

- [ ] **Step 1: Write the failing tests:**
  - `TaskTreeTests.the_outline_is_the_webs`: `Fixtures.cases("tasks/tree.json")`, `#expect(cases.count == 11)`; for
    each, `TaskTree.rows(of: ids, index: TodoIndex(workspace, ancestry: true))` equals `rows` (id, depth,
    outsideParent), named in the failure.
  - `TaskTreeTests.of_two_day_pages_of_one_date_the_ancestry_is_the_webs`: that case: `ancestry(of: C)`'s `parents[0]` is
    the parent C has on the page the case's `chosen` names.
  - `TaskTreeTests.a_second_occurrence_of_an_id_is_left_out`: `parent-and-child-listed`'s world, ids `[P, C, P]`:
    `[(P,0,nil),(C,1,nil)]`.
  - `TodoIndexAncestryTests.without_ancestry_nothing_is_recorded_and_the_answers_are_the_same`: for every workspace of
    `tasks/tree.json` and `tasks/lists.json`: `TodoIndex(w)`'s `hasAncestry` false, `ancestry(of:)` nil and
    `planRows(onPage:)` empty for every to-do and page; `rows(of:)`, `plannedOn`, `repeatRule(of:)` and `blockers(of:)`
    equal those of `TodoIndex(w, ancestry: true)` for every to-do of `w`.
  - `a_template_row_is_an_ancestor_but_no_place`: `under-a-row-on-the-day-template`: the child's `ancestry(of:)` names
    the template's to-do; that to-do's `rows(of:)` is empty and its `plannedOn` nil.
  - `plan_rows_are_in_document_order_every_row`: `tasks/lists.json`' `today-in-document-order` world:
    `planRows(onPage: dayPageId(on: 2026-11-26)!)` lists `Pack the bag`, `Buy sunscreen`, `Call the bank`, `Take out the
    bins`, `Water the ferns`, the two blank rows' to-dos and `Pack the bag` again, by their ids, in that order.
  - `the_day_page_is_the_webs`: `today-page-with-an-empty-trash-stamp`: `dayPageId(on: today)` is that page;
    `today-page-in-trash`: nil.
  - `an_index_reused_lends_its_drafts_with_ancestry_too`: a workspace with a stored draft page:
    `TodoIndex(w, reusing: TodoIndex(w), ancestry: true).draftsParsed == 0`.
  - `TodoIndexTests`, `IndexReuseTests` and `TodoIndexLookupTests` whole unchanged.
  The Core's `swift test`. Expected: fails to compile (the accepted red). Commit `test(native): a to-do's ancestry and the
  outline, against the web's cases (red)`.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** The Core's `swift test`; the app's unit tests in full (the day screen builds its indexes as before);
  the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Commit** `feat(native): the index reads each to-do's ancestry when asked, and the outline`.

### Task 5: Core: the four lists, their menus and their words

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskLists.swift`, `…/JavaScriptCollation.swift`,
  `…/Tests/DaythreadCoreTests/TaskListsTests.swift`, `…/TaskMenuTests.swift`, `…/TaskWordsTests.swift`,
  `…/CollationTests.swift`, `…/TaskActionTests.swift`
- Modify: `…/Sources/DaythreadCore/RowMenu.swift` (`anotherDayGroup`, `tasks`), `…/Sources/DaythreadCore/DayFacts.swift`
  (`anotherDayMenu` removed; `RowMenu.anotherDayGroup` called), `…/Tests/DaythreadCoreTests/Fixtures.swift`
  (`TaskActionCase`, `Fixtures.taskActionNames()` reading `tasks/actions/`)

**Interfaces:**
- Consumes: Task 4; `DateTag.text`, `TodoTask.deadlinePassed`, `Blockers.words`, `RepeatRule.markName`, `DayWords`,
  `Workspace.isBlankInJavaScript`.
- Produces:

```swift
/// `String.prototype.localeCompare` with `en-US`, for the printable ASCII characters (`tasks/collation.json`); a string
/// holding any other character falls back to code units after the ASCII rule. Internal; tests read it.
enum JavaScriptCollation {
  static func compare(_ a: String, _ b: String) -> ComparisonResult
}

/// The Tasks screen's four lists (§15.3, §15.5), as strings, dates and ids.
public struct TaskLists: Hashable, Sendable {
  public enum View: CaseIterable, Hashable, Sendable { case today, upcoming, open, notToday }
  public enum UpcomingKind: Hashable, Sendable { case `do`, start, due }
  /// A row's item: the view, the date in `Upcoming`, the task id; never parsed from a string. `==` and `hash` read the
  /// task id's code units.
  public struct ItemID: Hashable, Sendable { public let view: View; public let date: LocalDate?; public let taskId: String }
  /// Which of the four menus a row has: the list's set aside (§15.5), and whether the to-do is planned today.
  public struct MenuKey: Hashable, Sendable { public let setAside: Bool; public let plannedToday: Bool }
  public struct Row: Hashable, Sendable {
    public let id: ItemID
    public let taskId: String
    /// The title as stored.
    public let words: String
    public let depth: Int
    /// The outside parent's title, nil when none or blank after JavaScript's `trim()`.
    public let parentWords: String?
    /// The date tag (`DateTag.text`, `pageDate` today), or in `Upcoming` the label; nil when the web draws none.
    public let tag: String?
    public let tagPassed: Bool
    /// The list's, not the to-do's: false in `Today` and `Open`, `paused` in `Upcoming`, true in `Not today`.
    public let setAside: Bool
    /// `RepeatRule.markName`; nil when the to-do is no repeat's current one or is not open.
    public let repeatName: String?
    public let blockedBy: String?
    public let menuKey: MenuKey
    /// `under <parent>, ` when it has one, then the words, the tag, `Not today` (an Upcoming row set aside), the repeat's
    /// name when `showingRepeat`, `Blocked by …`, comma-joined.
    public func spoken(showingRepeat: Bool) -> String
    public var circleLabel: String { get }   // "Mark <words> done"
    public var menuLabel: String { get }     // "Actions for <words>"
  }
  public struct Section: Hashable, Sendable {
    /// `Upcoming`'s date and its title (`DayWords.longLabel`); nil in the other views.
    public let date: LocalDate?
    public let title: String?
    public let rows: [Row]
  }
  public let view: View
  /// The today the lists, their tags and their menus were made for.
  public let today: LocalDate
  /// Empty when the list is: the screen shows `empty`.
  public let sections: [Section]
  public let empty: String
  /// At most four, one per key a row has.
  public let menus: [MenuKey: RowMenu]

  /// The list `view` of `workspace` (§15.5): `index` is of `workspace`, built with `ancestry`; `held` the to-dos whose
  /// tick is held, each counting as open for which list it is in. Every row's facts are read from the index; nothing
  /// searches the workspace per row. Each to-do once, its first by code units.
  public static func of(_ view: View, in workspace: Workspace, index: TodoIndex, today: LocalDate, holding held: Set<String>) -> TaskLists
  /// Whether `of` would list `taskId` in `view` (in `Upcoming`, under any date), read for that to-do alone; any index
  /// of `workspace`.
  public static func holds(_ taskId: String, in view: View, workspace: Workspace, index: TodoIndex, today: LocalDate, holding held: Set<String>) -> Bool
  /// Every item of a to-do, in the lists' order.
  public func rows(of taskId: String) -> [ItemID]
  public func lists(_ taskId: String) -> Bool
  public func row(_ id: ItemID) -> Row?

  public static func label(_ view: View) -> String          // Today, Upcoming, Open, Not today
  public static func emptySentence(_ view: View) -> String
  public static let loading = "Loading tasks…"
  /// `upcomingLabel`: the kinds named `Do`, `Start`, `Due`, in the order `Do, Start, Due`, or `Do, Due, Start` when `due`
  /// is two days or less after `today` (past included), joined by ` · `.
  public static func upcomingLabel(kinds: [UpcomingKind], due: LocalDate?, today: LocalDate) -> String
}

extension RowMenu {
  /// `anotherDayItems`: every option of the weekday, none left out, then `Pick date…` (moved from `DayFacts`, unchanged).
  public static func anotherDayGroup(today: LocalDate) -> Group
  /// A Tasks row's menu (`listRowMenu`): first `Plan today` (`.bringToToday`) when neither, `Bring back to today`
  /// (`.bringToToday`) when `setAside`, `Not today` (`.notToday`) when `plannedToday`; then `anotherDayGroup`. `swipe`
  /// the first item titled `Plan today`, `Bring back` or `Not today`; `more` the second group's items.
  public static func tasks(setAside: Bool, plannedToday: Bool, today: LocalDate) -> RowMenu
}
```

  **The rules** (§15.5), from `index` and one pass over `workspace.tasks` (no other search): a to-do is **open for the
  lists** when its status is `open`, or `done` and in `held`; **listed at all** when also not blank. `Today`:
  `index.planRows(onPage: index.dayPageId(on: today))`, each id once, `index.task(id)`, listed. `Open`: in the
  workspace's order, listed, not `paused`, `plannedOn` nil or not after today. `Not today`: listed and `paused`.
  `Upcoming`: listed; `do` `plannedOn`, `start` `attentionOn`, `due` `deadlineOn`, each from tomorrow on puts the to-do
  under that date once with its kinds in the order met; dates ascending; under a date by `raw["createdOn"]`'s string
  (`""` when absent), then the id, both with `JavaScriptCollation`. The outline by `TaskTree.rows` per list (per date in
  `Upcoming`). Every value read from the workspace as it is, not as held.

- [ ] **Step 1: Write the failing tests:**
  - `CollationTests.the_order_is_the_webs`: `Fixtures.object("tasks/collation.json")`: `order` sorted by `compare` is
    `order`; each pair's `compare` is its `sign` (`.orderedAscending` -1, `.orderedSame` 0, `.orderedDescending` 1),
    named by the pair.
  - `TaskListsTests.the_lists_are_the_webs`: `Fixtures.cases("tasks/lists.json")`, `#expect(cases.count == 10)`; for
    each, `TaskLists.of(view, in: workspace, index: TodoIndex(workspace, ancestry: true), today:, holding: Set(held))`
    (the fixture's `paused` is `.notToday`): sections' `date`, `title`, and per row `taskId`, `words`, `depth`,
    `parentWords == parent`, `tag`, `tagPassed == passed`, `setAside`, `repeatName == repeat`, `blockedBy`; and `empty`.
  - `holds_agrees_with_the_lists`: for each case and every to-do id of its workspace, `holds(…) == of(…).lists(id)`,
    with an index built without ancestry for `holds`.
  - `rows_of_a_to_do_are_each_of_its_items`: `upcoming`: `rows(of:)` of `Renew the passport` is two items dated
    2026-11-29 and 2026-12-01, in that order; of `Pack the bag` in `today-in-document-order`, one.
  - `a_list_holds_a_to_do_once_by_code_units`: a workspace written in the test with two open to-dos of id `t1` and one
    of id `é` composed (U+00E9) beside one of `é` decomposed (`e` then U+0301), none planned: `Open`
    lists `t1` once and both `é`s, as two items that are not equal.
  - `the_menu_key_is_the_lists`: `today-in-document-order`: `Water the ferns`' row `setAside` false, `menuKey`
    `(false, true)`; `not-today`: `Water the plants`' `(true, false)`, `Water the ferns`' `(true, true)`.
  - `four_menus_at_most_and_every_row_has_its_own`: for each case `menus.count <= 4` and every row's `menuKey` is a key of
    `menus`, whose value is `RowMenu.tasks(setAside:plannedToday:today:)`.
  - `spoken_words`: `Paint the fence`' row in `open-in-workspace-order`: `spoken(showingRepeat: true)` `Paint the fence,
    Unscheduled, Blocked by Buy paint`; `Sort the boxes`' `under Clean the garage, Sort the boxes`; `Take out the bins`'
    in `today-in-document-order` `Take out the bins, Repeats every week` and, not showing the repeat, `Take out the bins`;
    `Water the plants` in `upcoming` `Water the plants, Due, Not today`; `circleLabel` `Mark Paint the fence done`,
    `menuLabel` `Actions for Paint the fence`.
  - `TaskMenuTests.the_menus_are_the_webs`: `Fixtures.cases("tasks/menus.json")`, `#expect(cases.count == 28)`; for each,
    `RowMenu.tasks(setAside: paused, plannedToday:, today:)`'s group titles and item titles equal the fixture's, each
    item's action the intent's (`plan` today → `.bringToToday`, `plan` a later day → `.move(d)`, `not-today` →
    `.notToday`, `pick` → `.pickDate`); `swipe` one item titled `Plan today`, `Bring back` or `Not today` with the first
    group's action; `more` the second group's items.
  - (No test compares `anotherDayGroup` with `DayFacts`, which calls it after Step 2: `tasks/menus.json` pins the group
    to the web, and `DayFactsTests` and `FactsActionTests` whole unchanged prove the move.)
  - `TaskWordsTests.the_words_are_the_webs`: `Fixtures.object("tasks/words.json")`: each view's `label` and
    `emptySentence`, `loading`, every `upcoming` case through `upcomingLabel`, `markDone` and `actions` through a `Row`'s
    `circleLabel` and `menuLabel`, and `parentLine`: a title whose line is null gives `parentWords` nil (through `of` on
    a two-row world built in the test).
  - `TaskActionTests.the_commands_are_written_as_the_web_writes_them`: `Fixtures.taskActionNames()`, `== 2`: `Command.planTask(taskId:date:from: nil, today:)` writes `action`; `DayFacts.planNotice(date:today:)` is `notice`; the
    marker is `cmd-<name>` at `after`'s revision.
  - `the_answer_moves_the_to_do_between_the_lists`: `plan-today-from-tasks`: before, `Open` lists it with `menuKey`
    `(false, false)`; after, with `(false, true)`. `another-day-for-a-to-do-planned-today` (D25): before, `Today` lists it
    with `menuKey` `(false, true)`; after, `Today` STILL lists it (its plan row stays: no `from`), with tag nil and
    `menuKey` `(false, false)` (`Plan today`); `Open` does not; `Upcoming` lists it under 2026-11-30 with tag `Do`; and
    `RowFacts.of` its row on today's page (in `after`) holds the mark `.movedTo("Moved to Mon 11/30")`.
  The Core's `swift test`. Expected: fails to compile (the accepted red). Commit `test(native): the four lists, their
  menus and words, against the web's cases (red)`.
- [ ] **Step 2:** Implement. `DayFacts` calls `RowMenu.anotherDayGroup`.
- [ ] **Step 3:** The Core's `swift test`; the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Commit** `feat(native): the Tasks lists, their menus and words in the Core`.

### Task 6: The cell, checked first (a spike, §15.4)

SwiftUI content in a UIKit list cell (`UIHostingConfiguration`) has no precedent in `native/`. This task answers
whether it holds before anything is built on it. Exempt from red: a spike, recorded, nothing merged.

**Where:** a branch `spike/native-1e1-cell` cut from the slice's branch after Task 2 (it needs nothing of the Core),
local, never pushed or merged. A scratch screen, compiled in Debug only, shown in place of the tab bar when the app is
launched with `-DaythreadCellSpike YES`: a `UINavigationController` holding a plain list
(`UICollectionLayoutListConfiguration(appearance: .plain)`, `showsSeparators = false`, headers off) of 1,000 rows,
each a `UICollectionViewListCell` whose `contentConfiguration` is `UIHostingConfiguration { SpikeRow(n) }`. `SpikeRow` is
the arrangement of §15.3 with fixed words: a circle `Button` (`circle` / `checkmark.circle.fill`, 44 points square, its
label `Mark Row <n> done`), a column of an optional parent line (`↳ Row <n-1>`, footnote, tertiary, one line), the
words (`Row <n>` and, on every fifth row, sixty more words; body, no line limit) and on every seventh row `Blocked by
Row 1` (footnote, secondary, one line), the tag `Due Fri` (footnote, secondary, `fixedSize`) at the line's end, the
`repeat` symbol on every third row, and a `Menu` labelled with `ellipsis` (`Actions for Row <n>`) holding `Plan today`
and an `Another day` section; the words carry `.accessibilityActions` with the same items. The list has a trailing swipe
provider (`Plan today`, `More`), a context menu (`collectionView(_:contextMenuConfigurationForItemsAt:point:)`) with
the same groups, and `allowsSelection = false`. Every fourth row is indented by its depth times 44 points.

**What it must show** (a UI test class `CellSpikeUITests` on the spike branch, real touches, the simulator of the Global
Constraints; plus the builder's eyes on screenshots; everything a builder with a shell can produce):

| | Shown by | Holds when |
|---|---|---|
| (a) `⋯` tapped opens its menu and nothing else | a tap on `Actions for Row 3`: the menu's `Plan today` exists within 5 s; no swipe action button exists; the row's circle unchanged | all three |
| (b) the trailing swipe opens; a tap on the circle neither selects the cell nor starts the swipe | a swipe left on row 4's words: `Plan today` and `More` buttons; a tap on `Mark Row 5 done`: its value `done`, no swipe button, no cell selected | both |
| (c) a touch and hold on the row opens the list's context menu; on `⋯`, its own menu | a press of 1 s on row 6's words: the context menu's `Another day` exists; a press on `Actions for Row 6`: its `Menu`'s items, not the context menu's preview | both |
| (d) VoiceOver meets three elements per row, and the custom actions run | the accessibility snapshot of row 7: a button `Mark Row 7 done`, a text element `Row 7` (with the parent line's words in its label), a button `Actions for Row 7`, in that order (an XCUITest snapshot of the cell's children) | the three elements, in that order. The custom actions are not readable by any shell tool (XCUITest has no API for them): their names are a value tested in Task 7 (`TaskRowLook.customActions`) and their running is his to see in Task 12; (d) is not failed for want of that reading |
| (e) at `accessibilityExtraExtraExtraLarge` the row grows to its content, and the list lays out again on a change of size | launched with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`: a long row taller than at the default size by its lines, its last word on screen (a screenshot looked at: the ink of the last line present, not cut); the size changed while running (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`): the rows' heights change without a relaunch; then, pass or fail, `xcrun simctl ui <udid> content_size large` inside the lock (Global Constraints) | both |
| (f) the cost | the time from the snapshot's first apply to `layoutIfNeeded` done for the first screen of cells (printed by the scratch screen, median of five launches); the hitch ratio of scrolling the whole list (`XCTOSSignpostMetric.scrollingAndDecelerationMetric`, `measure(metrics:)` over five swipe-ups) | recorded, not a gate; Task 8 reports it beside its own first layout of `Open`, whose bar decides |

**What each outcome changes** (written into Task 7, which names both forms): (a) to (e) all hold → Task 7 builds the
SwiftUI form (`TaskRowView` in `UIHostingConfiguration`). Any one of (a) to (e) fails, (c) alone included → Task 7
builds the UIKit form (`TaskRowContentView` with `TaskRowContentConfiguration`) and no SwiftUI file; no middle way, no
ruling left to make (Question 26). (f) selects nothing. Tasks 8 to 11 are written against `TasksList`, `TaskRowLook` and
accessibility labels only, so they build unchanged on either. The report names which row failed and how.

- [ ] **Step 1:** Build the scratch screen and `CellSpikeUITests` on the spike branch; run it inside the lock.
- [ ] **Step 2:** Look at each screenshot; describe each plainly (Global Constraints).
- [ ] **Step 3:** Put the simulator's text size back (`content_size large`) and anything else set for the device,
  inside the lock. Write the outcome of each row of the table, the FORM selected (`SwiftUI` or `UIKit`), the
  measurements, the branch's head and the screenshots' paths under "Decisions made while building", "Task 6", on the
  slice's branch, and set Task 7's line "**Form selected by Task 6:**" to that form. Commit `docs(native): the Tasks cell,
  checked on the simulator` (this plan only).

### Task 7: UI: the row and the list

**Form selected by Task 6:** SwiftUI. A builder handed this task reads that line,
and "Decisions made while building", "Task 6", for why. Both forms are specified below; build only the selected one. No
test of this task names either form: every test reads `TaskRowLook`, `TasksList` and the cell's size, so the same tests
hold for both.

**Files:**
- Create, either form: `native/Packages/DaythreadUI/Sources/DaythreadUI/TaskRowLook.swift`,
  `…/DaythreadUI/TasksList.swift`, `native/Tests/TasksFixtures.swift`, `native/Tests/TaskRowLookTests.swift`,
  `native/Tests/TasksListTests.swift`
- Create, the SwiftUI form only: `…/DaythreadUI/TaskRowView.swift`
- Create, the UIKit form only: `…/DaythreadUI/TaskRowContentView.swift` (the view and its configuration)
- Modify: `docs/design/native-system.md` (a Tasks row and the Tasks list among the views built, the first
  `UIHostingConfiguration`; the segmented control and its accessibility-size button; the empty row)

**Interfaces:**
- Consumes: Task 5 (`TaskLists`, `RowMenu.tasks`), Task 6's form.
- Produces:

```swift
/// How a Tasks row is drawn now (§15.3), from its row and the screen's state: no UIKit.
struct TaskRowLook: Equatable, Sendable {
  enum Ink: Equatable, Sendable { case label, secondary, tertiary }
  let row: TaskLists.Row
  /// Ticked and held: the circle filled, the words struck in the tertiary colour, no repeat mark.
  let drawnDone: Bool
  /// Its to-do's action (or Undo) is out on this screen: the words in the tertiary colour.
  let acting: Bool
  /// `⋯`, the swipe, the context menu and the custom actions are offered (not held, no action out anywhere).
  let actionsEnabled: Bool
  /// Its `Blocked by` line went and is kept, drawn empty, until he scrolls (D23).
  let keepsBlockedLine: Bool
  let accessibilitySize: Bool
  /// One outline step in points (`step(circleWidth:)`).
  let step: CGFloat

  /// Drawn done > acting > set aside > the label.
  var wordsInk: Ink { get }
  var struck: Bool { get }
  /// `circle`, or `checkmark.circle.fill` when drawn done (the symbol replace transition between them is seen only).
  var circleSymbol: String { get }
  var showsRepeat: Bool { get }        // repeatName != nil && !drawnDone
  /// The tag's words (`row.tag`), nil when none; the system's red when `tagIsRed`, else the secondary colour.
  var tag: String? { get }
  var tagIsRed: Bool { get }           // row.tag != nil && row.tagPassed
  /// ` · Not today` after the tag: an Upcoming row set aside only (`tasks-screen.tsx:119`), never a `Not today` row's.
  var showsNotTodayMark: Bool { get }  // row.id.view == .upcoming && row.setAside
  /// `↳ <parent>` (U+21B3 and a space), nil when none.
  var parentLine: String? { get }
  /// `Blocked by …`; `""` (an empty line of the footnote's height) when kept; nil when neither.
  var blockedLine: String? { get }
  /// The tag (and ` · Not today`, the repeat) under the words, at the words' leading edge (D6).
  var tagUnderWords: Bool { get }      // accessibilitySize
  var leadingPadding: CGFloat { get }  // depth * step
  var circleValue: String { get }      // "done" / "not done"
  var spoken: String { get }           // row.spoken(showingRepeat: showsRepeat)
  /// The menu's items flattened, in its order: VoiceOver's custom actions. Empty when not `actionsEnabled`.
  func customActions(of menu: RowMenu) -> [RowMenu.Item]
  /// `max(44, circleWidth)`: `TodoBlockCell`'s target rule, the circle's width at the body style for the text size.
  static func step(circleWidth: CGFloat) -> CGFloat
}

// The SwiftUI form: a Tasks row's content in `UIHostingConfiguration`, §15.3's one line. Its `Menu`'s buttons and the
// words' `.accessibilityActions` call `choose`, which `TasksList` points at `perform(_:on:)`.
struct TaskRowView: View {
  let look: TaskRowLook
  let menu: RowMenu
  let tick: @MainActor () -> Void
  let choose: @MainActor (RowMenu.Item) -> Void
}

// The UIKit form: the same arrangement in stacks of system labels and buttons, the system's text styles and colours;
// `⋯` a `UIButton` with `showsMenuAsPrimaryAction` and a `UIMenu` of the row's groups; the words' label the element
// carrying `accessibilityCustomActions` named as `look.customActions(of:)`; every look read from `look`; every choice
// through `choose`, which `TasksList` points at `perform(_:on:)`.
struct TaskRowContentConfiguration: UIContentConfiguration {
  let look: TaskRowLook
  let menu: RowMenu
  let tick: @MainActor () -> Void
  let choose: @MainActor (RowMenu.Item) -> Void
  // makeContentView() -> TaskRowContentView; updated(for:) -> self
}
final class TaskRowContentView: UIView, UIContentView { /* init(configuration:), var configuration */ }

/// The Tasks list (§15.3, §15.4): a plain list, its control's section, the selected view's sections or its empty row.
@MainActor
final class TasksList: NSObject, UICollectionViewDelegate {
  enum Section: Hashable { case control, day(LocalDate), list, empty }
  enum Item: Hashable { case control, empty, row(TaskLists.ItemID) }
  struct State: Equatable {
    var held: [String: TodoTask.Status] = [:]
    var acting: String?
    var actionsEnabled = true
    var keptBlocked: Set<TaskLists.ItemID> = []
  }
  let collectionView: UICollectionView
  var selectedView: TaskLists.View        // drawn by the control; set by the screen
  var state: State                        // a change reconfigures the rows whose look it changes, no others
  private(set) var lists: TaskLists?
  /// The items the last `apply` or state change reconfigured (tests read it).
  private(set) var reconfigured: [TaskLists.ItemID]
  var onSelectView: ((TaskLists.View) -> Void)?
  var onTick: ((String) -> Void)?
  /// A menu's, a swipe's, a context menu's or a custom action's item, with the today of the lists it was drawn from.
  var onChoose: ((TaskLists.ItemID, RowMenu.Item, LocalDate) -> Void)?
  var onMore: ((TaskLists.ItemID) -> Void)?
  var onDragBegan: (() -> Void)?

  init()
  /// The control's section, then the lists' sections, or the empty row; every row whose `Row` changed reconfigured.
  func apply(_ lists: TaskLists)
  /// Every item of a to-do, reconfigured (a tick).
  func reconfigure(taskId: String)
  /// The one entry point that runs a row's item, whichever way it was chosen (the row's `⋯`, the swipe, the context
  /// menu, VoiceOver's custom actions): `onChoose(itemID, item, lists.today)`; nothing when the row is held, actions are
  /// not enabled, or the item is not in the row's menu now.
  func perform(_ item: RowMenu.Item, on itemID: TaskLists.ItemID)
  func look(of item: TaskLists.ItemID) -> TaskRowLook?
  /// The context menu of a row: the menu's groups (`Another day` titled), nil when held or not enabled.
  func contextMenu(of item: TaskLists.ItemID) -> UIMenu?
  /// The swipe of a row: the first item (short title), then `More`; no full swipe; nil when held or not enabled.
  func swipe(of item: TaskLists.ItemID) -> UISwipeActionsConfiguration?
  /// The row's trailing 44-point square level with its first line, in the list's coordinates; nil when not drawn.
  func sourceRect(of item: TaskLists.ItemID) -> CGRect?
}
```

  **The look** (§15.3; the builder reads it there and in the web's phone CSS lines it cites): a plain list with no
  separators; each section's layout made from `NSCollectionLayoutSection.list(using:layoutEnvironment:)` with each
  header's `pinToVisibleBounds = false` (D20); `allowsSelection = false`; the control's cell holds a
  `UISegmentedControl` (four titles, `TaskLists.label`, compact width filling the row inside the margins, regular width
  its own width at the leading edge) or, when the text size is an accessibility size, a `UIButton` with
  `.plain()` configuration, `indicator = .popup`, `showsMenuAsPrimaryAction`, `changesSelectionAsPrimaryAction`, a menu
  of four `UIAction`s with the selected one `.on`; an Upcoming header `UIListContentConfiguration.header()` with the
  section's title; the empty row's content `UIContentUnavailableConfiguration.empty()` with `lists.empty` as its text.
  A row's cell: `UIHostingConfiguration { TaskRowView(…) }`, at least 44 points tall, the words padded 9 points above
  and below; the circle and `⋯` 44 points square, level with the middle of the words' first line; the parent line above
  the words, `Blocked by` under them (one line each, cut at the end); the tag, ` · Not today` and the repeat mark at the
  line's end, `fixedSize`, never cut, below the accessibility sizes, under the words from them; the leading padding
  `depth * step`; the menu `Menu { Section { first group } Section("Another day") { … } }` built from the row's
  `RowMenu` when opened (in the UIKit form, `⋯`'s `UIMenu`). A row's cell in the UIKit form: its
  `TaskRowContentConfiguration`, the same rules. VoiceOver: the circle (label `circleLabel`, value `circleValue`), the
  words as one element (`spoken`, custom actions `customActions`), `⋯` (`menuLabel`). Every way of choosing calls
  `perform(_:on:)`. The step: `TaskRowLook.step(circleWidth:)` with the circle symbol's width at `.body` for the cell's
  traits. An Upcoming header's view carries the `.header` accessibility trait, set by `TasksList`.

  **`TasksFixtures`** (a world of its own in Swift, written as JSON, on Thursday 2026-11-26; like Task 1's
  `tasksWorld()` in kind, not the same world; every row a plan row dated its page's day unless said) with these ids: today's page `day:2026-11-26` rows `p1` `pack` (`Pack the bag`) with `s1` `sun` nested,
  `b1` `bank` (due 11-26), `t1` `bins` (a `todoRepeats` record `{ taskId: "bins", every: "week", interval: 1, from:
  "schedule" }`), `f1` `ferns` (`paused` true); `day:2026-11-25` `r1` `read`, `g1` `garage` (done) with `o1` `boxes`;
  `day:2026-11-27` `k1` `flights` with `c1` `seats`; a document `errands` with rows of `bike`, `paint`, `buy` (no plan
  day) and `links` `[{ blockedId: "paint", blockerId: "buy" }]`; `plants` (`paused`, due 11-30, no row); `passport`
  (start 11-29, due 12-01, no row); the workspace's `tasks` in the order `pack, sun, bank, bins, ferns, read, garage,
  boxes, flights, seats, bike, paint, buy, plants, passport`; every `createdOn` `2026-11-20`, ids chosen so
  `localeCompare` and code units agree.
  `TasksFixtures.lists(_ view:held:)` gives `TaskLists.of` on it. Its lists: Today `[pack, sun, bank, bins, ferns]`;
  Open `[pack, sun, bank, bins, read, boxes, bike, paint, buy, passport]`; Not today `[ferns, plants]`; Upcoming Nov 27
  `[flights, seats]`, Nov 29 `[passport]`, Nov 30 `[plants]`, Dec 1 `[passport]`.

- [ ] **Step 1: Write the failing tests.**
  - `TaskRowLookTests` (no window): `the_words_ink`: set aside → `.secondary`; acting → `.tertiary`; drawn done →
    `.tertiary` and `struck`; none → `.label`; drawn done and set aside → `.tertiary`. `the_repeat_mark_goes_when_drawn_done`.
    `the_tag_goes_under_the_words_only_at_the_accessibility_sizes`. `the_padding_is_depth_times_the_step`: depth 2, step 44
    → 88. `the_step_is_the_circles_target`: `step(circleWidth: 20) == 44`, `step(circleWidth: 61) == 61`.
    `custom_actions_follow_the_menu`: Today's `pack` on Thursday: `["Not today", "Tomorrow · Fri 11/27", "This weekend ·
    Sat 11/28", "Next week · Mon 11/30", "Pick date…"]`; not enabled: `[]`. `the_circle_says_done_or_not_done`
    (`circleValue` and `circleSymbol`). `a_passed_tag_is_red`: `tagPassed` true: `tagIsRed`; false: not; no tag: not.
    `not_today_follows_the_label_in_upcoming_only`: an Upcoming row set aside: `showsNotTodayMark`; a `Not today` row:
    not; an Upcoming row not set aside: not. `the_parent_line`: `parentWords` `Clean the garage` → `↳ Clean the garage`;
    nil → nil. `the_blocked_line`: `blockedBy` set → its words; nil and kept → `""`; nil and not kept → nil.
  - `TasksListTests` (hosted, `TasksList` in `testWindow(width: 402)`, applied with `TasksFixtures`):
    - `the_control_is_the_first_section_alone`: Today: sections `[.control, .list]`, `.control` holds `[.control]` only.
    - `each_view_lists_the_rows_in_order`: the four lists' items as `TasksFixtures` gives them; `seats` and `sun` at depth 1.
    - `upcoming_has_a_header_per_day_that_scrolls_away`: sections `[.control, .day(11-27), .day(11-29), .day(11-30),
      .day(12-01)]`; the first header's text `Fri, Nov 27`; the list scrolled 300 points: that header's frame unchanged
      and above the visible top (not pinned).
    - `an_empty_list_is_one_row_saying_its_sentence`: Not today of a world with nothing set aside: sections `[.control,
      .empty]`, the empty cell's configuration a `UIContentUnavailableConfiguration` with text `Nothing set aside.`
    - `a_second_apply_reconfigures_only_the_rows_that_changed`: Open applied; Open of the world with `bank`'s due date
      moved to 11-27 applied: `reconfigured == [bank's item]`.
    - `a_state_change_reconfigures_only_the_rows_it_changes`: Upcoming; `state.held = ["passport": .done]`:
      `reconfigured` holds both of `passport`'s items and nothing else; `look(of:)` of each `drawnDone`, not
      `actionsEnabled`.
    - `the_control_at_the_accessibility_sizes_is_a_pop_up_button`: at `.accessibilityLarge` (trait override) the control
      cell holds a `UIButton` with `showsMenuAsPrimaryAction`, `changesSelectionAsPrimaryAction`, `configuration?.indicator
      == .popup`, its menu's titles `["Today", "Upcoming", "Open", "Not today"]`, `Today` `.on`; at `.large` a
      `UISegmentedControl` with those titles, segment 0 selected. Choosing `Open`: in the button, the menu's `Open`
      `UIAction` run by its handler (`performWithSender(nil, target: nil)`: a menu cannot be presented in a hosted test,
      and the handler skips `changesSelectionAsPrimaryAction`'s own update, so the title is not asserted here); in the
      control, `selectedSegmentIndex = 2` then `sendActions(for: .valueChanged)`: each calls `onSelectView(.open)` once.
      The real menu and its title are looked at on the simulator (Task 11's screenshots).
    - `the_swipe_holds_the_first_item_then_more`: `swipe(of:)`'s titles for `pack` (Today) `["Not today", "More"]`,
      `read` (Open) `["Plan today", "More"]`, `plants` (Not today) `["Bring back", "More"]`;
      `performsFirstActionWithFullSwipe` false; `state.actionsEnabled = false`: nil; `pack` held: nil.
    - `the_context_menu_holds_the_menus_groups`: `contextMenu(of:)` for `read`: an inline group `["Plan today"]`, then a
      submenu titled `Another day` with `["Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30",
      "Pick date…"]`; nil for a held row and when not enabled.
    - `a_choice_reports_the_item_and_the_lists_today`: the swipe's first action on `read` performed: `onChoose(read's
      item, .bringToToday item, 2026-11-26)`; `More`: `onMore(read's item)`.
    - `perform_is_the_one_entry_point`: `perform(look(of: read)!.customActions(of: menu)[1], on: read's item)`
      (`Tomorrow · Fri 11/27`): `onChoose(read, .move(2026-11-27), 2026-11-26)` once; the context menu's `Next week`
      `UIAction` run by its handler: `onChoose(read, .move(2026-11-30), 2026-11-26)`; `perform` on a held row, with
      actions not enabled, or of an item not in the row's menu: nothing reported.
    - `an_upcoming_header_is_a_header_for_voiceover`: the first header view's `accessibilityTraits` contains `.header`.
    - `the_row_is_at_least_44_points_and_grows_at_the_largest_size`: a row whose words are sixty words long: its cell's
      height at `.large` ≥ 44, at `.accessibilityExtraExtraExtraLarge` greater than at `.large`; every row ≥ 44.
    - `the_list_takes_no_selection`: `collectionView.allowsSelection == false`.
    - `the_source_rect_is_the_rows_trailing_square`: `sourceRect(of: pack)` 44 wide, its maxX at the cell's content
      trailing edge within 1; nil for an item not drawn.
  App unit test command with the two suites. Expected: fails to compile (the accepted red). Commit `test(native): a Tasks
  row and the Tasks list (red)`.
- [ ] **Step 2:** Implement the form Task 6 selected. In `native-system.md`: the Tasks row
  (its arrangement, its inks, the tag's place below and at the accessibility sizes, the step, the three VoiceOver
  elements), the list (no separators, the headers not pinned, the control's section and its button at the accessibility
  sizes, the empty row), and `UIHostingConfiguration` among the views built.
- [ ] **Step 3:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Look**: a screenshot test (as `GuestRowScreenshots.swift`, not committed as an assertion) of Today and
  Upcoming at `.large` and `.accessibilityExtraExtraExtraLarge`, light and dark, rendered with the clip on and off: the
  builder looks at each and describes it; at the largest size the last word of the long row and the tag under it are
  drawn whole (ink present in both renders); a passed tag red; ` · Not today` after an Upcoming label. Report. (The
  symbol's replace transition on a tick and the real menus are judged on the simulator in Task 11.)
- [ ] **Step 5: Commit** `feat(native): a Tasks row in a list cell, and the Tasks list`.

### Task 8: The cost, measured

A measurement; no red commit. **If a bar is missed, stop here, record the figures and the cause found, and report; Task
9 is not started.** §15.5's remedies, in order: keep each page's part of the index between states; apply only the
sections that changed and reconfigure rather than replace; build the rows' cells lazily (they are).

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (three measurements; `workspace(…)` gains `tasks: Bool = false`),
  `native/README.md` (the three tests), `docs/plan/native-phase-1e1.md` ("Cost, measured")

**The Tasks fixture** (`tasks: true`; with `false` the fixture is byte for byte as it was): the large workspace of
`test_the_draft_view_on_a_large_workspace` (3,000 to-dos on 300 day pages, 200 chips, 100 set aside, 100 due, a year of
stored drafts) plus: 30 day pages after today, each with plan rows of 5 of the past to-dos (150 planned later, so out of
`Open` and in `Upcoming`); 300 of the past to-dos given a Start date spread over the next 60 days; on 50 past pages one
to-do nested under another; and a day template with 10 to-do rows nested two deep. The test asserts `Open`'s row count
and `Upcoming`'s dates and rows before measuring, and prints them.

- [ ] **Step 1: Base and head, the old fixture, one sitting.** Each alone (inside the lock, no other build meanwhile,
  bounded to ten minutes), budgeted, back to back: main at the commit this slice branched from, then this slice's head
  (Task 7), each `placed` and `off` (events `few`), twice; and `test_the_strips_facts_on_a_large_workspace`' index time
  on both. Expected: every run holds its budget; the head's state drawn and index time read as the base's within the
  runs' spread (the day screen builds no ancestry).
- [ ] **Step 2: The off-main reading** (`test_the_tasks_reading_on_a_large_workspace`, not budgeted, median of
  `Self.runs`): `TodoIndex(w, ancestry: true)` whole, then reusing the one before (`reusing:`); `TaskLists.of(.open, …)`;
  `TaskLists.of(.upcoming, …)`; their sums for a state (index reusing plus `Open`; index reusing plus `Upcoming`).
  **Bar: each sum's median at most 150 ms.**
- [ ] **Step 3: The main actor** (`test_the_tasks_list_on_a_large_workspace`, hosted, `TasksList` in `testWindow(width:
  402)`): the first `apply` of `Open` with every row of the fixture's `Open` and `layoutIfNeeded` (**bar: median at most
  100 ms**; Task 6's (f) figure written beside it with the difference explained; a missed bar stops here whatever (f)
  said); then a state with one to-do's due date changed: the reading's key compare (two `Workspace` values of the
  fixture equal in content but of distinct storage, as `model.workspace` gives with a tick pending, compared with `==`;
  Question 28), `apply` and `layoutIfNeeded`, their sum (**bar: median at most 16 ms**; the compare also printed alone);
  and the same for `Upcoming`, recorded.
- [ ] **Step 4:** Write every figure, the machine, the date, the trees and every run made, counted or not, with its
  variants, under "Cost, measured"; say which bar each meets and by how much. Commit `test(native): the Tasks reading and
  list measured on a year's workspace` (the test file and README), then `docs(native): the cost of Tasks, measured`.

### Task 9: UI: the Tasks screen and its tab

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController.swift`, `native/Tests/TasksScreenTests.swift`
- Modify: `…/DaythreadUI/AppTabBarController.swift` (the Tasks tab, eager; its reselect rule),
  `native/Tests/AppTabBarTests.swift` (`a_place_not_built_yet_says_so` skips Tasks; two tests added),
  `native/UITests/DayUITests.swift` (`test_a_place_not_in_the_app_yet_says_so` taps `Calendar`), `docs/design/native-system.md`
  (the Tasks screen's strings, each where it shows)

**Interfaces:**
- Consumes: Tasks 2, 5, 7; `AppModel.today`, `state`, `workspace`, `refresh()`, `tick(taskId:)`, `actionIsOut`.
- Produces:

```swift
@MainActor
final class TasksViewController: UIViewController {
  /// How a reading is made: the index (reusing the one given, with ancestry) and the view's lists, off the main actor.
  typealias Read = @Sendable (Workspace, TodoIndex?, TaskLists.View, LocalDate, Set<String>) async -> (TodoIndex, TaskLists)
  init(
    model: AppModel, noticeSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
    voiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning },
    holdSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep,
    read: @escaping Read = TasksViewController.readOffMain)
  /// `TodoIndex(workspace, reusing:, ancestry: true)`, then `TaskLists.of`, off the main actor. A static function (not
  /// a `static let`), `@concurrent nonisolated`, passed as the default value `TasksViewController.readOffMain`, whose
  /// type is `Read`.
  @concurrent nonisolated static func readOffMain(
    _ workspace: Workspace, _ previous: TodoIndex?, _ view: TaskLists.View, _ today: LocalDate, _ held: Set<String>
  ) async -> (TodoIndex, TaskLists)
  let list: TasksList
  /// `lazy`, as the day screen's (its closures name the screen, `[weak self]`): `actionIsOut` is this screen's own
  /// action out (`acting != nil`), `onWithdrawn` forgets the screen's record of its notice.
  lazy var screenNotice: ScreenNotice
  private(set) var selectedView: TaskLists.View          // .today when made
  private(set) var held: [String: TodoTask.Status]        // the to-dos held, with the status drawn
  private(set) var readingsStarted: Int                   // tests
  private(set) var readingsApplied: Int                   // tests
  func select(_ view: TaskLists.View)
  /// The tab tapped again while shown: to the top; at the top, `Today`.
  func reselected()
  /// What a circle's tap does (the list's `onTick`).
  func tick(_ taskId: String)
}

// AppTabBarController: `let tasksScreen: TasksViewController`, made in `init`; the Tasks tab's provider returns one
// `UINavigationController(rootViewController: tasksScreen)` with `navigationBar.prefersLargeTitles = true`; the loop
// that makes `NotInTheAppYetViewController`s skips the place `tasks`. `shouldSelectTab`: the Tasks tab while it is the
// selected one calls `tasksScreen.reselected()`.
```

  **The rules** (§15.3, §15.5, §15.7): `updateProperties` reads `model.state` (its owner and phase), `model.workspace`,
  `model.today` and `model.actionIsOut`. No workspace: `contentUnavailableConfiguration` `.empty()` with text `Loading
  tasks…`, `navigationItem.title` empty, the list hidden. With one: title `Tasks`, `largeTitleDisplayMode = .always`, the
  list shown. A reading is due when the key (the workspace, `==`; today; the selected view; the held ids; the owner)
  differs from the last one asked; it starts only while the screen is in a window (from `viewIsAppearing` on, until
  `viewDidDisappear`), numbered; its result is applied only when its number is the newest asked and the owner it was made
  under is the state's. The last index and the workspace it is of are kept and handed to the next reading. A tick:
  `model.tick(taskId:)`; when it answers true, the light haptic, `held[taskId]` = the status `model.workspace` now
  draws (read once), the to-do's items reconfigured in the tap's turn, and a hold timer by token (`holdSleep(.seconds(1))`):
  a tap on a held to-do (it reopens) ends its hold at once; when a timer ends with its token current, the hold goes and
  a reading is due. A `Blocked by` line that a reading removes from a row drawn with one is kept (`state.keptBlocked`),
  set when that reading's lists are applied (for a tick of the blocker, the reading the tick itself brings: the blocker
  is `done` in `model.workspace` from the tap, `AppModel.swift:187-189`, so the line goes at the first reading after it,
  not when the hold ends), until `onDragBegan`, a segment change, an account change or `reselected()`. A segment chosen: `selectedView`, the offset
  to the top unanimated, a reading. An account change (the owner differs from the last drawn, or signed out): `Today`,
  the top, the holds dropped, the notice dismissed. Pull to refresh: `model.refresh()`. The notice placed by
  `screenNotice.place(in: self)` in `viewIsAppearing`. `state.actionsEnabled` is `!model.actionIsOut`.

- [ ] **Step 1: The fixture** (committed with Step 2's tests in the red commit), in `native/Tests/TasksFixtures.swift` beside the world (Task 10's builder may add members;
  Task 9's tests keep passing):

```swift
@MainActor
struct TasksScreen {
  let harness: Harness              // over TasksFixtures' world, clock at Thursday noon (1_795_694_400)
  let window: UIWindow              // testWindow(width:), 402 by default
  let navigation: UINavigationController   // prefersLargeTitles
  let screen: TasksViewController
  let holds: Waits                  // `NoticeViewTests`' actor: the hold sleep the test answers (`release(_:)`)
  init(_ harness: Harness, width: CGFloat = 402, size: UIContentSizeCategory? = nil,
       noticeSleep: @escaping @Sendable (Duration) async throws -> Void = neverEnding,
       read: TasksViewController.Read? = nil)   // nil: the default reader
  func drawn()                                   // updatePropertiesIfNeeded, layoutIfNeeded
  func items(_ view: TaskLists.View) -> [TaskLists.ItemID]   // what the list shows once the view's lists applied
  func item(_ taskId: String, on date: LocalDate? = nil) throws -> TaskLists.ItemID
  func look(_ taskId: String, on date: LocalDate? = nil) throws -> TaskRowLook
  func swipeTitles(_ taskId: String) throws -> [String]
  func choose(_ title: String, on taskId: String) throws    // the row's menu item of that title, through `list.perform`
  var notice: Notice? { get }                    // screen.screenNotice.notice.shown
  func undo() throws                             // the notice's Undo, as `RowScreen.undo()` taps it
  func close()                                   // as `RowScreen.close()`
}
```

  A command's answer is scripted as `RowActionTests` scripts it: `harness.server.add([applied(try changes(from:to:
  tasks:pages:undo:), receipt:)])` with `changes` and `applied` of `DayScreenFixtures.swift`; the command read back from
  `await harness.server.sent`.
- [ ] **Step 2: Write the failing tests** (`TasksScreenTests`, hosted, each through `TasksScreen`, the default reader
  unless named):
  - `with_no_copy_it_says_loading_tasks_alone`: a model not started: `Loading tasks…`, the title empty, the list hidden;
    started over the world: soon the title `Tasks`, the list shown with Today's items.
  - `it_opens_on_today_with_a_large_title`: `selectedView == .today`, `largeTitleDisplayMode == .always`,
    `prefersLargeTitles`.
  - `a_segment_shows_its_list_from_the_top`: scrolled 200 points, `select(.open)`: offset at the top; soon Open's items.
  - `a_state_with_the_same_workspace_brings_no_reading`: soon applied; a state that changes only `offline`
    (`StateRelay.changeKept`): soon `model.state.offline` (the positive wait), then `turns()`: `readingsStarted` unchanged; a state with a new revision: one more.
  - `an_older_reading_is_never_applied_over_a_newer`: a reader that waits for the test to release each call; two
    readings asked; the second released first, then the first: the lists applied are the second's, `readingsApplied == 1`.
  - `a_tick_draws_every_row_of_its_to_do_in_the_taps_turn_and_holds_them_one_second`: Upcoming; `tick("passport")`: in
    the same turn both of its items' looks `drawnDone`; the state holding the tick arrives: soon a reading applied and
    both still listed; the hold's sleep answered: soon `passport` not listed.
  - `a_second_tap_in_the_second_reopens_and_ends_the_hold`: the clock moved 0.6 s, `tick("passport")` again: `held` has
    no `passport`, its items not drawn done, its status `open`; the hold's sleep answered later: still listed.
  - `the_hold_survives_a_segment_change_and_a_tab_change`: held, `select(.open)`, then the screen off screen and back:
    `passport` still held and listed until its sleep is answered.
  - `a_held_row_offers_no_action`: held: `list.swipe(of:)` and `contextMenu(of:)` nil, look not `actionsEnabled`.
  - `a_blocked_by_line_that_goes_keeps_its_height_until_a_scroll`: Open; `tick("buy")`; soon a reading applied after the
    tick (`readingsApplied` one more), its hold NOT answered: `paint`'s row `blockedBy` nil and `state.keptBlocked` holds
    `paint`'s item, its look's `blockedLine` `""`; `onDragBegan`: not kept, `blockedLine` nil.
  - `an_account_change_goes_back_to_today_and_drops_the_holds`: Open, scrolled, a hold; the engine's state under owner
    `two`: `.today`, the top, `held` empty, no notice.
  - `midnight_works_the_lists_out_again`: the clock to 2026-11-27 00:00:01 UTC (`1_795_737_601`), `model.checkToday()`: soon a reading with
    today 2026-11-27 (Today lists `flights`, `seats`).
  - `off_screen_it_works_nothing_out_and_catches_up_on_return`: the screen out of the window; a new state: no reading;
    back: one reading.
  - `pull_to_refresh_asks_the_server`: the refresh control's action: the server's loads answered rise by one.
  - `AppTabBarTests.the_tasks_tab_holds_the_tasks_screen`: the second tab's controller a `UINavigationController` whose
    root is `tabs.tasksScreen`, `prefersLargeTitles`.
  - `AppTabBarTests.the_tasks_tab_tapped_again_goes_to_the_top_then_today`: Tasks selected, `Open`, scrolled 300: the
    delegate's `shouldSelectTab` for it: soon at the top, still `Open`; again: `Today`.
  - `AppTabBarTests.a_place_not_built_yet_says_so`: loops over Calendar and Pages only (changed in this commit).
  - `DayUITests.test_a_place_not_in_the_app_yet_says_so`: taps `Calendar` (changed in this commit; run in Step 4).
  App unit test command with `TasksScreenTests` and `AppTabBarTests`. Expected: fails to compile (the accepted red).
  Commit `test(native): the Tasks screen and its tab (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Tasks`, the four segments, the four sentences, `Loading tasks…`, the
  date header, each where it shows.
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build;
  `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/DayUITests`. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the Tasks screen in its tab, its four lists and the second's hold`.

### Task 10: UI: a Tasks row's actions, its notice and its Undo

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Actions.swift`,
  `native/Tests/TasksActionTests.swift`
- Modify: `…/DaythreadUI/TasksViewController.swift` (the list's `onChoose`, `onMore`, the notice's `onUndo`),
  `docs/design/native-system.md` (the notices after a Tasks action; the swipe, `More` and the context menu on a Tasks row)

**Interfaces:**
- Consumes: Tasks 2, 3, 5, 7 (`TasksList`: `onChoose`, `onMore`, `perform`, `swipe`, `contextMenu`, `sourceRect`, `state.acting`), 9; `AppModel.plan`, `act`, `undo`, `beginAction`, `endAction`; `DayCalendar.picker`;
  `DayContent.content`; `DayFacts.planNotice`; `RowNotice.cantUndo`.
- Produces:

```swift
extension TasksViewController {
  /// An item of a row's menu, swipe, context menu or custom actions (`TasksList.onChoose`); `madeFor` the lists' today.
  func choose(_ item: RowMenu.Item, on itemID: TaskLists.ItemID, madeFor: LocalDate)
  /// The swipe's `More`: the system's action sheet with the menu's `more` items and `Cancel`; a popover from the row's
  /// trailing square on a wide screen.
  func presentMore(_ itemID: TaskLists.ItemID)
}
// The screen's record of its notice: `(taskId, view, pageId: String?, owner, operationId)`, set right after
// `screenNotice.say` returns an offer; nil on `onWithdrawn` and when the notice goes.
```

  **The rules** (§15.6): a choice goes only with no action out (`!model.actionIsOut`), nothing presented, the row not
  held, an owner shown, and `madeFor == lists.today == model.today` (else `Not done · your text is kept`). `.bringToToday`
  → `plan(taskId, on: today)`; `.move(d)` → `plan(taskId, on: d)`; `.pickDate` → `DayCalendar.picker(selected: nil,
  notBefore: model.today, …, anchor: .view(list.collectionView, list.sourceRect(of:) ?? the list's middle))`, a day
  picked sent once the calendar's dismissal completes (§14.4), cancelling nothing, a day before today by then `Not done ·
  your text is kept`; `.notToday` → `model.act(.notToday, taskId:, pageId: today's page id or nil, pageDate: today,
  owner:, still:)`. `plan` is `model.plan(taskId, on: day, notOvertaking: <day's page id or nil>, owner:, notice:
  DayFacts.planNotice(date: day, today: today), still:)`; the page id from `DayContent.content(for: day, today:, in:
  model.workspace)` (`.page(p)` → `p.id`, else nil), in every state of today's page (none is silent). Before sending:
  `model.beginAction(for: self)` (false: nothing), `screenNotice.notice.withdrawUndo()`, the record forgotten, the
  to-do's items dimmed (`list.state.acting`). `still` (after his words are handed over): `model.today == today`, the
  owner the same, `TaskLists.holds(taskId, in: view, …, holding: Set(held.keys))` with the kept index when it is of
  `model.workspace`, else one built then without ancestry, and for the first group's item `index.plannedOn(taskId) ==
  today` as when chosen. The answer: `endAction`, the dimming off; said only while the owner is the same
  (`screenNotice.say`, its offer recorded). `Undo` (`notice.onUndo`): the record's operation, `!model.actionIsOut`,
  `screenNotice.take(op)`; `beginAction`; its to-do's items dimmed again when still listed; `model.undo(op, pageId:,
  owner:, refused: RowNotice.cantUndo)`; `endAction`; `screenNotice.said(answer)` while the owner is the same.

- [ ] **Step 1: Write the failing tests** (`TasksActionTests`, the `TasksScreen` fixture of Task 9, the server scripted
  with each command's answer and the next workspace as `RowActionTests` scripts them):
  - `plan_today_sends_plan_task_with_no_from_and_says_on_today`: Open, `read`'s `Plan today`: the last sent action is
    `{"type":"plan-task","taskId":"read","date":"2026-11-26","today":"2026-11-26"}`; the notice `On today` with `Undo`;
    `read`'s menu key becomes `(false, true)` with the state.
  - `bring_back_to_today_leaves_not_today_with_the_answer`: Not today, `plants`' `Bring back to today`: the same command
    for `plants`; the row listed until the state holding the answer, then not; `On today`.
  - `not_today_sends_the_day_rows_form`: Today, `pack`'s `Not today`: `{"type":"not-today","taskId":"pack","date":"2026-11-26","onlyThisDay":true}`;
    `Not today — won’t carry over`; `bank`'s: `Not today — won’t carry over · due Thu still tracked`; a receipt
    `Removed from the day` with `bank` planned 11-27 in the answer: `Removed from Thu · still planned for Fri`.
  - `a_day_of_another_day_says_the_short_form`: Open, `read`'s `Next week · Mon 11/30`: `plan-task` with `date`
    `2026-11-30`; `Moved to Mon 11/30`; `read` leaves Open with the state.
  - `another_day_from_today_keeps_the_row_in_today` (D25): Today, `pack`'s `Next week · Mon 11/30`: `plan-task` with
    `date` `2026-11-30` and no `from`; the answer scripted as the server gives it (today's row of `pack` kept, a plan row
    on 2026-11-30 added): `Moved to Mon 11/30`; with the state `pack` STILL in Today, its look's menu `Plan today`
    (`menuKey` `(false, false)`), and listed in Upcoming under Mon, Nov 30.
  - `plan_today_is_sent_in_each_of_todays_page_states`: today's page live (the command sent; the notice), today's page
    being asked for (a world with no page of today and none in Trash: sent, its notice), today's page in Trash (sent,
    its notice): three sends, three notices, none silent.
  - `pick_date_opens_the_calendar_and_a_day_picked_is_sent_after_its_dismissal`: `read`'s `Pick date…`: a
    `DayPickerViewController` presented, nothing selected, `notBefore` today; 2026-11-28 picked: once dismissed,
    `plan-task` `date` `2026-11-28`, `Moved to Sat 11/28`. `cancelling_the_calendar_sends_nothing`.
    `a_day_before_today_by_then_says_not_done`: the clock past midnight before the pick of 2026-11-26.
  - `undo_brings_the_row_back`: after `Bring back to today`'s answer, `Undo`: `{"type":"undo","targetOperationId":…}`;
    `Undone`; `plants` listed again in Not today with the state.
  - `a_refused_undo_says_cant_undo` (`Can't undo · changed since`); `a_failed_undo_says_couldnt_undo`.
  - `the_undo_is_withdrawn_when_the_slot_moves`: a state whose marker is another operation: the notice's `Undo` gone,
    the words stay.
  - `a_choice_after_the_to_do_left_the_list_sends_nothing`: `read`'s `Plan today` chosen while the state holding it
    done elsewhere arrives during the hand-over (`server.holdSaves()` as `RowActionTests` does): nothing sent, `Not done
    · your text is kept`.
  - `offline_says_not_done`: the engine offline: `Not done · your text is kept`, nothing changed.
  - `a_menu_made_yesterday_sends_nothing`: `choose(…, madeFor: 2026-11-25)`: `Not done · your text is kept`, nothing sent.
  - `one_action_at_a_time_across_tasks_and_the_day_screen`: commands held; a Tasks action out: the day screen's row
    swipe sends nothing; released; a day-screen action out (held): Tasks' swipe is nil and `choose` sends nothing.
  - `the_acting_to_dos_rows_are_dimmed_and_every_rows_actions_held`: commands held after `read`'s `Plan today`: `read`'s
    look `acting`, every row's `actionsEnabled` false, the circles still tick (`tick("bank")` sends a `task-status`).
  - `the_tasks_notice_holds_the_slot_while_it_offers_undo`: `On today` with `Undo`: `model.holdsUndoSlot`; withdrawn:
    not.
  - `an_account_change_while_an_action_is_out_says_nothing`.
  - `more_holds_another_day_and_pick_date_then_cancel`: `presentMore(read)`: a `UIAlertController` `.actionSheet` with
    `["Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Cancel"]`.
  - `voiceovers_custom_actions_run_the_same_items`: `list.perform(look(of: read).customActions(of: menu)[1], on: read's
    item)`, the entry point VoiceOver's custom actions call (Task 7): `plan-task` `2026-11-27`, `Moved to Fri 11/27`.
    That the row's view wires its custom actions to `perform` is seen on the simulator (Task 11) and by him (Task 12).
  App unit test command with `TasksActionTests`. Expected: fails to compile (the accepted red). Commit `test(native): a
  Tasks row's actions, notices and Undo (red)`.
- [ ] **Step 2:** Implement. In `native-system.md`: `On today`, `Moved to Sat 11/28`, the `Not today` words, `Undo`
  and its answers on Tasks; the swipe, `More`, the context menu and the custom actions of a Tasks row.
- [ ] **Step 3:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 4: Commit** `feat(native): a Tasks row plans, sets aside and brings back, with its notice and Undo`.

### Task 11: On the simulator, and the record

**Files:**
- Modify: `native/scripts/ui-test.sh`, at each of these places: the header's comment (its first line's "four throwaway
  servers" becomes five, and a `3747` entry in its list, `:2-23`); a `tasks_port=3747` beside the others (`:40-45`); the
  port-in-use loop (`:58-63`); a `start tasks $tasks_port DAYTHREAD_AUTH=off` and its `wait_for` beside the others'
  (`:115-135`); the seed's heredoc after the draft's (`:381-483`), echoing `ui-test: seeded the tasks on $tasks_port`;
  the `--serve` banner (`:486-490`); `TEST_RUNNER_DAYTHREAD_TASKS_SERVER_URL="http://127.0.0.1:$tasks_port"` among the
  exports (`:493-499`). `native/UITests/Launch.swift` only if a helper is shared (`SeededServer` already reads, plans,
  sets aside and sends). `endTheAppFirstWhenDone` is `private` in `MorningUITests.swift` and `DraftUITests.swift`: it is
  copied into `TasksUITests` as they each hold it. Also `native/README.md`, `docs/plan/native-parity.md`, `docs/design/native-system.md`, `PRODUCT.md`,
  `docs/plan/native-phase-1e1.md` (Status)
- Create: `native/UITests/TasksUITests.swift`, `tests/evidence/native-phase-1e1/*.png`

**The seed** (3747, sign-in off, a heredoc of the server's own commands and saves following 3743's pattern exactly
(`ui-test.sh:258-377`: its `read`, `post`, `send`, `taskId` and `save` helpers, `today` from the workspace's zone,
`addDays`), from the repository root, no model variable). The commands: `ensure-day` for yesterday, today, tomorrow and
the day after; `create-document` for `Errands` (`pageId` `tasks-errands`); `add-task` (`pageId`, `title`, and
`plannedOn`, `attentionOn`, `deadlineOn` as each needs, `command-schema.ts:90`) for every to-do; nesting by one
`save` of the page whose blocks move the child under the parent's `children` (as 3743's `morning-events` save edits
blocks); `task-status` done for `Clean the garage`; `set-todo-repeat` (`{ every: "week", interval: 1, from: "schedule"
}`, with `today` and `at`) for `Take out the bins`; `not-today` (`date` today) for the two set aside, each first planned
today; `link-tasks` (`taskId` the fence, `add` [the paint], `remove` [], `at`). The world: today's page with `Pack the bag` and nested `Buy sunscreen`, `Call the bank` due today, `Take out
the bins` repeating weekly (`set-todo-repeat`), `Set me aside` (planned today, for the `Not today` test), `Move me from today` (planned today, for the D25 test);
`Fix the bike`
on an `Errands` document with no dates (`Unscheduled`), `Plan me today`, `Move me`, `Pick a day for me` there too; `Read
a chapter` planned yesterday; yesterday's `Clean the garage` done with `Sort the boxes` nested and open; `Water the
ferns` added on today, given a Due date next week, then set aside (`not-today`); `Bring me back` set aside the same way;
tomorrow's page with `Book the flights` and nested `Choose seats`; `Renew the passport` starting in three days and due
in five (on `Errands`, no plan day); `Pay the rent` planned, starting and due on the day after tomorrow (Corrections);
`Paint the fence` blocked by `Buy paint` (`link-tasks`, both on `Errands`; the builder checks `workspace.links` reads
`blockedId` the fence, `blockerId` the paint); forty more unplanned to-dos on `Errands` for scrolling.

- [ ] **Step 1: Write the UI tests** (`TasksUITests`, each ending the app with `endTheAppFirstWhenDone`'s pattern and
  putting the server back: an action's `Undo` in the test, and in the teardown, from a nonisolated block, the to-do's
  planned day or `paused` set back by the server's own commands and waited for with `waitForPlannedDay` /
  `waitForPaused`; expected words from `Wrapper.today()` and `Words`):
  - `test_the_four_lists_show`: the Tasks tab: `Tasks`, the segments; Today's rows `Pack the bag`, `Buy sunscreen`
    (its circle's `frame.minX` at least 40 points right of `Pack the bag`'s, read inside a bounded predicate expectation
    that waits until it holds, never once after `waitForExistence`), `Call the bank` with `Due today`; Upcoming's headers
    (`Words.longLabel`) and `Renew the passport` under two of them, `Pay the rent` with `Do · Due · Start`; Open's `Sort
    the boxes` with `↳ Clean the garage` and `Fix the bike` with `Unscheduled`; Not today's `Water the ferns`.
  - `test_a_tick_holds_both_rows_of_renew_the_passport_and_then_they_go`: Upcoming; its first circle tapped (a real
    touch); with no wait or scroll before it, ONE predicate expectation, bounded to 0.8 s, that the row tapped is still
    there and its circle's value is `done` (a single read that does not race the second: no second value is read inside
    it); then a bounded wait (5 s) until no row of `Renew the passport` exists; the server holds it done; the teardown
    reopens it (`task-status` open) and waits. No test hook lengthens the hold: the hold's length, every row of the
    to-do and the second tap inside it are the hosted tests' (Task 9), with an injected sleep.
  - `test_plan_today_from_open_then_undo` (`Plan me today`, `⋯`, `Plan today`, `On today`, `Undo`, `Undone`).
  - `test_not_today_from_today_then_undo` (`Set me aside`: `Not today — won’t carry over`; the row leaves Today).
  - `test_bring_back_to_today_then_undo` (`Bring me back`).
  - `test_another_day_by_the_swipe_and_more_then_undo` (`Move me`: swipe, `More`, the first day of
    `Words.anotherDay(today)`; `Moved to <short label>`).
  - `test_pick_date_then_undo` (`Pick a day for me`: `⋯`, `Pick date…`, tomorrow in the calendar; `Moved to …`).
  - `test_the_context_menu_holds_the_menus_groups`: a press on `Fix the bike`'s words: `Plan today`, `Another day`'s
    items; dismissed; nothing sent.
  - `test_the_tab_tapped_again_goes_to_the_top_then_today`.
  - `test_another_day_from_today_keeps_the_row_in_today` (D25): `Move me from today`'s `⋯`, the last day of
    `Words.anotherDay(today)`: `Moved to <short label>`; the row still in Today; `Undo`, `Undone`.
  - `test_tasks_as_it_looks`: screenshots (light: the four lists, a menu open, the swipe, `More`, the context menu, a
    notice with `Undo`; dark: Today and Upcoming; `accessibilityExtraExtraExtraLarge`, light: the list button and a row
    with its tag under its words, through the app's launch argument; landscape, or a note that the simulator does not
    turn the app). A test that sets the appearance or orientation puts it back in a synchronous teardown block of its
    own; and the task's last step, inside the lock, sets the simulator's `content_size large` and `appearance light`
    (Global Constraints).
  - The existing `DayUITests` pass (one changed in Task 9).
- [ ] **Step 2:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/TasksUITests`. Expected: pass at
  once; each test is then seen to fail once against the rule it pins turned the other way, a change not committed (the
  hold not by task id; `Not today` sent without `onlyThisDay`; the swipe's `More` empty; the reselect rule off), each
  mutation's failure recorded under "Decisions made while building". Then `ui-test.sh` in full: every earlier UI test
  passes; `TypingFeelTests` within its budget. Commit `test(native): the Tasks tab on the simulator, by real touches`.
- [ ] **Step 3:** A defect found here in an earlier task's code is fixed with its own failing unit test first, in
  commits of its own.
- [ ] **Step 4:** The screenshots into `tests/evidence/native-phase-1e1/`; look at each and describe it plainly; say
  whether each list matches the web's phone layout in arrangement (pills as a segmented control, D1; tags as words,
  D15), anything that cannot be told apart, and what the largest size draws (the list button, the tag under the words,
  nothing cut).
- [ ] **Step 5:** The documents: every string of the table above in `native-system.md` (checked against §15.10);
  `native-parity.md` (Tasks and Upcoming built, with the differences: D1, D2, D3, D4, D5, D6, D7, D10, D11, D12, D15,
  D16, D17, D18, D20, D21, D22, D23; the commands list: `plan-task` without `from` and `not-today` with `onlyThisDay`
  from Tasks); `native/README.md` (the server on 3747, `TasksUITests`, the Tasks measurements); `PRODUCT.md`; this plan's
  Status. Commit `docs(native): what phase 1e.1 holds, with screenshots`.

### Task 12: On his data

Nothing here is code, and Brian does the tapping: these actions write to his real workspace, and those writes are his
to make. Nothing in Tasks 1 to 11 runs against production.

- [ ] A Debug build against production, signed in by him, beside the web's phone layout: the four lists hold the same
  rows in the same order, outline and words; the tags and labels the same; `Loading tasks…` on a cold start with no copy.
- [ ] A scroll of `Open` and a tick on his device with no hitch he can see; a tick on a to-do with rows on two dates in
  `Upcoming`: both stay a second, then leave.
- [ ] `Plan today`, `Not today`, `Bring back to today`, a day of `Another day`, `Pick date…`, each with `Undo`; on the
  web after each, the same; the swipe and `More`; the context menu; VoiceOver on a row (three elements, the custom
  actions); the largest text size. The cost line the Debug build logs against "Cost, measured".
- [ ] **Rulings he may overrule** (§15.15 and this plan's Questions): D4 (no notice after a tick), D13 (no Start or Due
  date set anywhere), D21 (actions wait and fail offline), D1/D19 (a segmented control; a pop-up button at the
  accessibility sizes), D5 (a swipe and a context menu beside `⋯`), D2 (the tab keeps its list; tapped again, the top
  then `Today`), D18 (`Not today` sends `onlyThisDay`), D6 (the tag under the words at the accessibility sizes), D15
  (tags as words, not pills), D25 (moved to another day from Tasks, a to-do planned today stays on today's page and in
  `Today`, as on the web: changing it takes a `from` in the command on both sides); and Questions 3 (the step), 4 (the
  popover's anchor), 5 (a stale menu says `Not done`), 8 (old rows for a moment after a segment change), 13 (the kept
  `Blocked by` line), 16 (the done look), 26 (any failed cell check selects the UIKit row). Also by him: VoiceOver's
  custom actions on a row run their items (no shell tool reads them; Question 27). Record the
  results here and set the Status line.

## Order and independence

- **Task 1 first, alone, as its own pull request** (it touches `src/` and deploys). Tasks 4 and 5 need its fixture
  files; nothing else does.
- **Task 2 is the day screen and the model** and can be built beside Task 1. **Task 3** comes after Task 2 (both edit
  `DayViewController.swift` and `AppModel.swift`).
- **Task 4 then Task 5 are the Core only**: after Task 1, beside Tasks 2 and 3.
- **Task 6 is a spike on its own branch**, cut after Task 2; beside Tasks 3 to 5. Its record (this plan) lands on the
  slice's branch.
- **Task 7** needs Tasks 5 and 6. **Task 8** needs Tasks 3 and 7, and stops the plan if a bar is missed. **Task 9**
  needs Task 8's bars met (and Tasks 2 and 3). **Task 10** needs Task 9. **Task 11** needs all. **Task 12** is his.
- **This plan itself** is edited by Tasks 3 and 8 ("Cost, measured"), 6 (its record and Task 7's "Form selected" line),
  3, 6, 9 and 11 ("Decisions made while building", each its own entry) and 11 (Status): each in its own section, in task
  order. **`native/README.md`** by Tasks 8 then 11. **`TasksFixtures.swift`** by Tasks 7, 9 (the `TasksScreen`
  fixture) and 10 (members added, Task 9's tests kept passing).
- **`docs/design/native-system.md`** is edited by Tasks 7, 9, 10 and 11: each adds only its own paragraph under the
  entry it names, so tasks built side by side merge without a conflict.
- **"Beside" means editing.** Every verification step runs `xcodebuild` on the one shared simulator inside the lock, so
  the steps of tasks built side by side run one after another; tasks built side by side are in worktrees of their own
  (they share `native/DerivedData/{app,catalyst}` otherwise).
- **Two pull requests**: Task 1 alone, then Tasks 2 to 11.

## Not in 1e.1 (§15.12, §15.13), one line each

- **The Calendar and a later day without a page**: 1e.2.
- **`Blocked by…` and `Repeat…`** in a Tasks row's menu, and the repeat mark and the `Blocked by` line as controls
  (D16): 1e.3.
- **Setting a Start or a Due date** (D13): the web's Tasks has no control for it; the To-dos database is phase 4.
- **The notice after a tick** (`Done`, `Reopened`, with `Undo`, D4): the tick is queued and the engine publishes no
  acknowledged tick's operation; the second's hold and a second tap are the way back.
- **A tap on a row opening its line** on a day page: the web's row has none; the jump exists (1d.3a) if he asks.
- **Tags tinted in a title** (`TagText`): the app draws no tag anywhere yet.
- **The held changes' button, the status line and the account menu** on the Tasks screen (D17): the Today tab's.
- **Words not saved** reach Tasks with their save's answer, offline only when back (D9).
- **Actions offline** (D21): waited for; offline `Not done · your text is kept`.
- **Remembering where each list was scrolled** across segments: each opens at its top.
- **A second to-do of one id** in a list: the app lists the first.
- **A non-ASCII id's place** among to-dos of one `createdOn` in `Upcoming`: code units after the ASCII rule.

## Cost, measured

**Task 3, the typing budget (2026-12-01, `TypingFeelTests` budgeted, each run alone in the lock, no other `xcodebuild`
seen beside any of them; medians in ms, 300 lines / 10 lines; limits 10.56 / 4.01).** Base `e3beaeb7` and head
`6d5ebdf3` (Task 3's feat commit, before Task 2's review fixes were merged), interleaved:

| Run | 300 lines | 10 lines |
|---|---|---|
| base 1 | 7.826 | 3.362 |
| head 1 | 7.832 | 3.400 |
| base 2 | 7.889 | 3.395 |
| head 2 | 7.854 | 3.513 |

All four passed their budget. Two runs each, head against base: +0.006 / +0.038 ms (pair 1) and -0.035 / +0.118 ms
(pair 2), a change in neither direction beyond the runs' own spread of 0.1 to 0.2 ms; that is what four runs support.
That nothing of the change is on a keystroke's path (it runs when the screen disappears) is read from the code, not
measured. Task 2's one unbudgeted run of 8.65 / 3.95 inside a whole-suite run is not reproduced by a budgeted run
alone, on the base or the head (the cause is not measured). Task 8 writes the rest.

**Task 8, the Tasks screen at a year's size (2026-12-01, Apple M4, 10 cores, 24 GB; Xcode 27.2; the iPhone 17 simulator
on iOS 26.5; Debug builds; every run in the lock with no other `xcodebuild` running: the only other processes seen
named `xcodebuild` were another builder's shells waiting for the lock; VS Code's plugin helper held one core at 100%
throughout; load average 6 to 11).** **Two of the three bars are missed: the off-main reading of `Upcoming` (about 275
ms against 150) and the main actor's state with a due date changed (about 32 ms for `Open`, 40 for `Upcoming`, against
16).** That was the first hand-back, now superseded: the controller ruled that the remedies be built, and they are
below (the reading's sort, then the list's `apply`), with the bars as they stand at the end.

*Step 1, the day screen, old fixture, budgeted* (`TypingFeelTests`, events `few`, moves `none`; base `e064bf09`, the
main this slice branched from; head `de95918a`, Tasks 1 to 5 with Task 7 merged; one hold of the lock, 13:49 to 14:02,
base then head, each built once and then run four times back to back; ms per keystroke, the median of five runs, then
the first state drawn and the strip's index, not budgeted):

| Run | 300 lines | 10 lines | first state drawn, 300 / 10 lines | strip's index median |
|---|---|---|---|---|
| base 1 placed | 8.516 | 3.875 | 869.0 / 336.9 | 58.570 |
| base 2 off | 8.551 | 3.754 | 347.1 / 185.9 | 58.461 |
| base 3 placed | 8.896 | 3.865 | 543.0 / 340.7 | 62.160 |
| base 4 off | 8.626 | 3.798 | 342.4 / 188.3 | 60.204 |
| head 1 placed | 8.652 | 3.927 | 806.0 / 346.0 | 59.942 |
| head 2 off | 8.613 | 3.837 | 354.1 / 188.7 | 58.781 |
| head 3 placed | 8.480 | 3.909 | 532.4 / 341.7 | 59.228 |
| head 4 off | 8.623 | 3.780 | 356.6 / 182.3 | 59.216 |

All eight passed the budget (limits 10.56 / 4.01). Head against base, by variant: placed 8.652 and 8.480 against 8.516
and 8.896 (300 lines), 3.927 and 3.909 against 3.875 and 3.865 (10 lines); off 8.613 and 8.623 against 8.551 and 8.626,
3.837 and 3.780 against 3.754 and 3.798: no difference beyond the runs' own spread (0.4 ms at 300 lines, 0.06 at 10).
The first state drawn on the 300-line page with the draft placed reads 806 to 869 ms on the first run after a build
and 532 to 543 on the third, on both trees alike; the strip's index 58.5 to 62.2 ms on both. These runs read higher
than Task 3's (7.8 / 3.4) on both trees; the cause is not measured (the machine's load differed). That the day screen
builds no ancestry is read from the code (`TodoIndex(…)` with `ancestry` false at its every call there).

*The Tasks fixture* (`workspace(…, tasks: true)` on the draft view's workspace; with `false` the fixture is unchanged,
and `test_the_draft_view_on_a_large_workspace` reads it as before): 3,010 to-dos (the 3,000, and 10 of the day
template's own); `Open` 2,760 rows (49 at depth 1, 4 at depth 2); `Upcoming` 60 dates, 2026-11-26 to 2027-01-24, 3,350
rows: **2,910 on the first date**, then 10 a day for 29 days and 5 a day for 30. The 2,910 are there because the old
fixture gives every to-do but the 100 due yesterday a due date of tomorrow (`todo(…)`'s default): a real year would not
put nearly every to-do on one date, but the bar is read on the fixture as the brief set it, and no variant fixture was
measured.

*Step 2, the off-main reading* (`test_the_tasks_reading_on_a_large_workspace`, on a detached task; four invocations,
the first at 14:11 alone, then three back to back at 14:13; medians of five runs, ms):

| Invocation | index whole | index reusing | `Open` | `Upcoming` | state with `Open` (runs) | state with `Upcoming` (runs) |
|---|---|---|---|---|---|---|
| 1 | 195.9 | 78.5 | 46.8 | 194.7 | **124.7** (124.6 126.3 122.4 125.5 124.7) | **272.7** (272.9 269.8 272.5 273.3 272.7) |
| 2 | 200.3 | 79.6 | 47.8 | 196.8 | **127.9** (129.8 122.8 127.9 123.9 143.1) | **277.3** (304.2 273.2 277.3 271.1 289.7) |
| 3 | 202.5 | 80.3 | 47.6 | 198.5 | **128.4** (130.9 153.6 128.4 127.9 125.8) | **278.3** (278.3 302.7 299.0 274.2 277.8) |
| 4 | 198.5 | 77.4 | 46.5 | 193.6 | **123.9** (127.3 123.8 123.9 124.1 122.3) | **272.5** (272.5 267.6 273.1 275.2 269.0) |

**Bar 150 ms: `Open` met** (123.9 to 128.4, 14 to 17 percent under; within 30 percent of it, so four invocations);
**`Upcoming` missed** (272.5 to 278.3, 82 to 86 percent over). For comparison, on the old fixture the index without
ancestry reads 180 ms whole and 66 reusing (Step 1's `draft index` lines); with ancestry and the Tasks fixture 196 to 203
and 77 to 80.

*Step 3, the main actor* (`test_the_tasks_list_on_a_large_workspace`, `TasksList` in `testWindow(width: 402)`, each run a
new list; same four invocations; medians of five runs, ms). The key compare is of two workspaces as `model.workspace`
gives them with a tick pending (each predicting the same tick: the to-dos' list of storage of its own, the pages'
shared); invocation 1 measured instead two workspaces built apart, no storage shared, and invocations 2 to 4 print that
stricter variant beside, not summed.

| Invocation | `Open` first apply and layout | `Open` compare + apply + layout | `Upcoming` first | `Upcoming` compare + apply + layout |
|---|---|---|---|---|
| 1 | **44.5** (93.2 46.3 44.3 44.5 44.1) | (built apart: 128.8 + 30.9 = 159.7) | 50.3 | (built apart: 131.8 + 38.8 = 170.6) |
| 2 | **48.5** (221.0 50.4 43.1 48.5 47.1) | **32.7** = 0.97 + 31.7 + 0.04 | 49.6 | **40.0** = 0.96 + 39.0 + 0.04 |
| 3 | **48.6** (83.0 53.0 45.6 48.6 44.8) | **32.4** = 0.96 + 31.4 + 0.04 | 51.7 | **40.4** = 0.94 + 39.4 + 0.04 |
| 4 | **46.9** (81.9 52.1 46.9 46.8 43.2) | **31.3** = 0.98 + 30.3 + 0.04 | 49.5 | **40.0** = 0.93 + 38.9 + 0.04 |

(The sum's median is of the per-run sums, so it is not exactly the medians added.) The `Open` sums' runs: 32.7 31.9 32.7
32.8 30.4; 32.6 32.4 31.8 32.8 31.2; 32.6 32.0 30.9 31.3 30.7. The compare built apart: 125.9 to 127.6 (`Open`), 125.2 to
126.8 (`Upcoming`). **Bar 100 ms, the first layout of `Open`: met** (44.5 to 48.6, about half). Task 6's (f) read 57.2 ms
for 1,000 rows on its scratch screen (a median of five launches, the whole screen's first layout), and 204 to 244 ms on
the first launch after a build; here 2,760 rows read lower because only the list's `apply` and layout are timed in a
window already up, and its first run in each process (81 to 221 ms) is the first SwiftUI-hosted cell of the process,
the counterpart of (f)'s first launch; that reading of the difference is not measured. **Bar 16 ms, a state: missed**
for `Open` (31.3 to 32.7, about twice) and for `Upcoming` (40.0 to 40.4). The compare with a tick pending is about 1 ms
(built apart about 126 ms, which the model never gives); the layout 0.04 ms; the change redraws `Open`'s one row (the
test asserts it). The cost is `apply` itself.

*The causes, measured by a throwaway test (not committed: pieces of the code copied or called alone, same fixture,
medians of five, ms).* `Upcoming`'s reading of 194 ms: the to-dos and their facts 2.4, bucketing them by date 11.0,
**the collation keys and the sort per date 131.6**, the kinds, the outline and the labels 28.5, the rows' facts 9.0. The
keys alone take 4.3 for all 3,010 ids and createdOn. The sort's cost is its comparisons: the fixture's rows arrive in
the workspace's order and need about 33,000, each of which walked the two ids' long shared prefix (`past-2026-1…`) up to
four times (`!=`, then `<`, which asks `!=` again), generically, in a Debug build. (A first reading blamed the sort's
moving of whole entries: the diagnostic had sorted rows already in order, which Swift's sort does in linear time, and read
5.9 ms.) `TasksList.apply`'s 31 ms on
`Open`: a new snapshot of all 2,761 items 7.3, the rows kept looked up in the last lists and compared 6.8, the items
hashed into a set 2.6 (`apply` does this once over the snapshot's items), and the rest, about 14, the data source's
apply diffing every item, read as the remainder, not timed alone. Each is proportional to the list's whole length, not to
what changed. The remedies (built below): for the reading, compare a pair of keys once and cheaply (a Core change
outside §15.5's list); for the state, §15.5's second remedy (apply only the sections that changed, reconfigure rather
than replace), which a one-section `Open` of 2,760 rows does not reach as worded, so the list's apply skips the
snapshot when the items are unchanged and reconfigures the changed rows alone.

*Not proven:* Release builds; a real device; a real year's `Upcoming` (the fixture's one date of 2,910); the reading on
the screen's own `@concurrent` reader (a detached task here); the day screen's figures against Task 3's on another day.

**Task 8, the remedy for the off-main reading (the controller ruled the stop: the causes are local; 2026-12-01, same
machine and conditions, every run in the lock, load average 7 to 14).** Three changes to the Core, each measured alone
(four invocations of `test_the_tasks_reading_on_a_large_workspace`, medians of five runs) with the stages timed by the
same throwaway test (pieces copied from `TaskLists.of`, not committed):

The first change was made on the first, wrong reading of the cause (moving entries) and gained about 15 ms; the second
and third answer the comparisons.

| Change (commit) | `Upcoming` medians (four invocations) | index reusing + `Upcoming` medians | stage c, keys and sort |
|---|---|---|---|
| before (`69a1bc8b`) | 194.7 196.8 198.5 193.6 | 272.7 277.3 278.3 272.5 | 131.6 |
| 1. sort the places, gather once (`8136c449`) | 179.6 180.5 181.3 180.1 | 256.8 256.9 259.2 256.1 | 114.7 to 120.1 |
| 2. one three-way walk per pair, by `memcmp` of each key's bytes (`ae9a550a` red, `b3cede7c`) | 95.0 95.5 94.4 97.0 | 176.8 172.2 171.4 177.7 | 34.2 to 35.1 (change measured first as a plain loop: 96 ms, 160 ms `Upcoming`; not kept) |
| 3. one run of bytes per row, createdOn then id (`fbd18512` red, `c4741bb2`) | 87.6 87.9 86.1 93.6 | 165.9 166.2 163.1 173.0 | 13.5 to 13.8 keys + 11.2 to 11.8 sort |

The index reusing reads 76 to 82 ms throughout and `Open` 45 to 48 ms; index reusing plus `Open`: 124.2 125.9 123.1
127.3 after the last change (met, as before). The order is unchanged: the tie rule is explicit (createdOn's key, then
the id's, then the place met), so the order is total and the sort's stability never mattered; the shared cases
(`the_lists_are_the_webs`, `the_order_is_the_webs`) and every `TaskLists` and collation test pass unchanged, and two new
tests pin that a string's run of bytes (`JavaScriptCollation.bytes(of:)`), compared by `JavaScriptCollation.order` (one
`memcmp`), answers as its key's `<` and `==` do (225 strings: mixed, the encoding's 16 edge strings, non-ASCII, prefixes
and case differences; every pair) and that a run of two keys orders pairs by the first then the second (a sample, and
since the fix wave every ordered pair of the edge strings against every other). Core `swift test`: 479 tests in 56
suites before, 481 after.

*Stages of `Upcoming` after the last change* (medians of five, one invocation each of four, ms): to-dos and facts 2.4 to
2.6; bucketing by date 10.8 to 11.5; keys 13.5 to 13.8; sort and gather 11.2 to 11.8; kinds 1.8 to 1.9; outline
(`TaskTree`) 14.2 to 14.8; labels 10.9 to 11.1; date titles 0.08; the rows' facts 8.7 to 9.1. The list's own
construction is the remainder (about 2).

*The variant, measured after the code on the brief's fixture* (`spreadingDueDates`: every to-do due tomorrow is due
instead on one of the 60 days, by its place; `Open` 2,760 rows as before; `Upcoming` 60 dates, 3,358 rows, 53 to 59 a
date), same four invocations: `Upcoming` 85.6 86.9 87.6 87.9; index reusing plus `Upcoming` 163.8 164.0 166.7 166.6;
index reusing plus `Open` 128.6 128.1 129.5 129.9. On the brief's fixture in the same invocations: `Upcoming` 87.0 88.6
88.4 88.9, plus the index 165.8 169.4 168.7 169.1.

**Which bars are met now.** Off-main reading, 150 ms: `Open` met (123 to 130); **`Upcoming` still missed** (163 to 173,
9 to 15 percent over), on both fixtures. The rest of `Upcoming` is spread over six stages of 9 to 15 ms each;
the largest single piece of the state is the index reusing the one before (76 to 82 ms, the whole workspace walked again
with ancestry), whose remedy is §15.5's first (keep each page's part of the index between states), not a local change.
Not taken further here; the controller rules. Main actor: the first layout met; the 16 ms state missed (part B).

**The ruling on `Upcoming`'s reading (the controller, 2026-12-01).** The bar for `Upcoming`'s off-main reading is
**MISSED in Debug by 9 to 15 percent** (163 to 173 ms against 150), on the brief's fixture and on the spread variant
alike. Accepted: the reading is off the main actor, so the miss is about 20 ms more before the list catches up, not a
hitch. What is left is mostly the index reusing the one before (76 to 82 ms, the whole workspace walked again with
ancestry); its remedy, §15.5's first (keep each page's part of the index between states), is deferred to a later slice.
No further Core change is made for it (an ASCII weight table and a memo of the labels, about 15 ms together by
estimate, were not built).

**Task 8, part B: the remedy for `TasksList.apply` (2026-12-01; Task 7's final `TasksList.swift` merged first, at
`a07e538b` then `f3b8aa1f`).** When the new lists hold the same rows in the same sections and places, `apply` builds no
new snapshot of every item: it compares the two lists pairwise (no lookup by id) and reconfigures only the rows whose
`Row` changed (every row on another today) on the data source's own snapshot; otherwise the snapshot path as before.
UIKit refuses the collection view's own `reconfigureItems(at:)` under a diffable data source (`UICollectionView must be
updated via the UICollectionViewDiffableDataSource APIs`; tried first, not kept). Red: `4d94eec0`
(`lists_with_the_same_rows_apply_no_snapshot_and_lists_with_others_apply_one`: does not compile without the seam; with
the counter `snapshotsApplied` alone added it failed at runtime, `snapshotsApplied == 1` and `== 2` read 2 and 3); green
`ec7418c5`. `TasksListTests` and `TasksListTestHostTests`: 26 tests in 2 suites pass, every earlier one unchanged.

Four invocations of `test_the_tasks_list_on_a_large_workspace` (`34a5f711`, 16:12 to 16:13, in the lock, load average
5.6 to 5.8), medians of five runs, ms. Two cases each list: the same rows (one row changed in place) and the rows
changed (membership). In `Open` a due date's change is a row changed in place and a to-do set aside leaves the list; in
`Upcoming` the due date's change moves its to-do to another date (membership) and a to-do set aside stays with its row
changed (` · Not today`). "State" is the key compare with a tick pending plus `apply` plus layout; the set-aside figures
are `apply` plus layout alone (the compare is about 1 ms more).

| Invocation | `Open` first | `Open` one row (state) | `Open` a to-do leaves | `Upcoming` first | `Upcoming` one row (apply + layout) | `Upcoming` a to-do moves date (state) |
|---|---|---|---|---|---|---|
| 1 | 45.7 | **8.5** (9.1 8.5 8.3 8.2 8.7) | 35.0 | 49.7 | **10.0** | 39.5 |
| 2 | 43.6 | **8.4** (9.3 8.4 8.4 8.4 8.7) | 34.2 | 48.1 | **10.0** | 39.1 |
| 3 | 47.0 | **8.5** (9.2 8.7 8.4 8.5 8.2) | 34.4 | 48.8 | **10.2** | 39.5 |
| 4 | 46.6 | **8.6** (9.5 9.0 8.4 8.3 8.6) | 34.7 | 48.6 | **10.0** | 39.1 |

Of `Open`'s one-row state, `apply` is 7.4 to 7.6 ms (the pairwise compare of 2,760 rows, the shown snapshot taken, one
row reconfigured and applied), the key compare 0.94 to 0.95, the layout 0.04. **Bar 16 ms, a state that changes rows in
place: met** for `Open` (8.4 to 8.6, about half the bar) and `Upcoming` (10.0 to 10.2 plus about 1 ms of compare).
**A state that changes which rows are listed: still missed** (`Open` 34.2 to 35.0; `Upcoming` 39.1 to 39.5): it takes
the snapshot path, unchanged by this remedy. The first layout: met (43.6 to 47.0 `Open`; 48.1 to 49.7 `Upcoming`).
Task 9's screen does not call `apply` at all when the workspace is equal (detected off the main actor), so these are
the costs of a state in which something did change.

Pinned after review (2026-12-05): the measurement asserts which path each case takes (`snapshotsApplied`: 0 in place,
1 when the listed rows change); a list of another today with the same rows redraws every row in place, a row the same
on both days included; and a row changed in place draws, pixel for pixel, what a list given the new lists from the
start draws. Each was seen to fail with its rule turned off (a change not committed): the today rule off, the first; the
reconfigure off, the second (its drawing unchanged). A row just below the screen when it changes, scrolled on after,
draws its new content too, but that test passed with the reconfigure off as well: the hosted list had no cell prepared
for it, so whether a cell UIKit prefetched would be redrawn is not proven by a test and stays on the hand-check list.

**The ruling on the listed rows' change (the controller, 2026-12-05).** A state that changes which rows are listed (34
to 40 ms on the main actor in Debug, against 16) is accepted. It happens when a to-do enters or leaves a list (after his
own action's hold, or a change from elsewhere), not while he scrolls or types; the cost is the data source's diff of a
snapshot of about 2,760 items. The one Release-like reading puts it at 8 to 14 ms. If wrong: two or three dropped frames
at that moment at a year's size; the remedy would be a snapshot per section or a cheaper item identity, not built.

**One Release reading (one invocation, not a median of four; 2026-12-01 16:41, in the lock, its own derived data).**
`-configuration Release ENABLE_TESTABILITY=YES` alone does not build the test target (`ServerOriginTests` reads
`AppDelegate.debugServer`, which exists only under `DEBUG`); built again with `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG`
added, so optimised code with the Debug-only members compiled in. Medians of five runs, ms:

| | Debug (above) | Release, one invocation |
|---|---|---|
| index whole | 196 to 203 | 39.3 |
| index reusing | 76 to 82 | 12.6 |
| `Open` / `Upcoming` | 45 to 48 / 86 to 94 | 9.3 / 15.4 |
| reading for a state, `Open` / `Upcoming` | 123 to 130 / 163 to 173 | **21.9 / 28.0** (spread: 22.5 / 28.2) |
| first apply and layout, `Open` / `Upcoming` | 43.6 to 47.0 / 48.1 to 49.7 | 36.5 / 40.6 |
| one row in place, `Open` state / `Upcoming` apply and layout | 8.4 to 8.6 / 10.0 to 10.2 | **2.2 / 3.8** |
| rows changed, `Open` leaves / `Upcoming` moves (state) | 34.2 to 35.0 / 39.1 to 39.5 | **8.3 / 13.8** |
| key compare with a tick pending | 0.94 to 0.98 | 0.08 |

In that one invocation every bar reads met, the membership case included (8.3 and 13.8 against 16): one invocation, of
an optimised build with testability and the `DEBUG` condition on, not a shipped build. The bars are stated on Debug
and are judged there. **The bars as they stand (Debug, simulator):** reading 150 ms: `Open` met, `Upcoming` missed by 9
to 15 percent (ruled accepted, above); first layout 100 ms: met; a state 16 ms: met when rows change in place, **missed
when the listed rows change** (34 to 40 ms; ruled accepted, above). Not proven: a device; the release reading's spread
(one invocation). For the record: commit `8136c449` carries `perf(native):`, a prefix the Global Constraints do not
list; the history is kept.

## Decisions made while building

Each with its reason and what it costs if it is wrong.

- **Task 3: `viewWillDisappear` saves unconditionally** (`commitComposition()`, then `saveNow()`), as the day screen's
  own leaving of a day does (`model.saveNow()`): `saveNow` stores nothing and sends nothing when nothing is waiting, so
  a leave with nothing written, and a second leave with nothing new, send nothing (`LeavingTodayTests` pins both).
  Hiding a window or changing a tab now also reaches `viewWillDisappear`; no existing assertion changed. The whole unit
  suite reported 545 tests in 42 suites on the base (`e3beaeb7`); 550 in 44 with Task 3's five first tests (existing
  tests all passing unchanged); 551 with Task 2's review commits merged (one test more); 553 with the review round's
  two tests (the sheet over the day screen, and a page with unsaved words against `act`'s page). If wrong: a flush request more per leave, which
  the engine answers with a pass that sends nothing.
- **Task 3: when the screen is told it is going is observed, not known.** Observed on this Mac's simulator: with the
  save in place, a check made right after `selectedTab` was set still found the line composing, and a check made by
  waiting passed. So the leave tests wait (`soon`) for the day screen's view to be off its window before they assert,
  and the composition test waits for `markedTextRange` to be nil. The cause (the tab bar delivering the callback a turn
  later) is a reading, not a probe.
- **Task 3: `act(pageId: String?)` changes no caller** (a `String` passes as `String?`); nil is `performWaited`'s
  `notOvertaking: nil`. Pinned by `ActWithoutAPageTests`: a page with unsaved words holds an action that names it
  (nothing sent but its save attempt) and does not hold one that names none.
- **Carried to Tasks 9 and 10 (i):** `model.workspace` is the drawn copy with stored drafts over it, so a to-do just
  typed shows on Tasks before its save is answered, which differs from §15.7 and D9 ("once the save is answered").
  Not built; the controller rules.
- **Carried to Tasks 9 and 10 (ii):** with `pageId: nil` the guard "its page has words not saved yet" is gone. Only the
  leave's `saveNow` puts the save ahead of the command, and not when the save is refused, queued behind another, or
  offline. Not built; the controller rules.
- **Ruled, on the two notes carried (the controller, 2026-12-01).** (i) Tasks shows the drawn workspace as it is: a
  to-do typed in a stored draft appears at once, under the id the server will give it (`Workspace.drawing(draft:of:)`),
  as on the day page; the list is applied again on every published state, never read once on appearing. This departs
  from §15.7's "once the save is answered" (D9). If wrong: one filter on the list's input. (ii) A Tasks action passes
  the to-do's own line page (`sourcePageId`) to `act(pageId:)`, nil only when the to-do has none, so the existing guard
  answers as on the day page and no command overtakes a save that was refused or is behind. If wrong: one argument.
  Task 10 tests the refusal.
- **Task 6 (the cell, checked on the simulator, 2026-12-01; spike branch `spike/native-1e1-cell` at `e42fead7`, not
  merged).** Form selected: **SwiftUI** (`TaskRowView` in `UIHostingConfiguration`): (a) to (e) all hold.
  - (a) A tap on `⋯` opens only its menu: the circle unchanged, no swipe, no selection.
  - (b) The trailing swipe opens by a drag on the words, on `⋯` or on the circle (a drag on the circle does not tick
    it); a tap on the circle ticks with no selection and no swipe. UI automation's `swipeLeft()` opens no list's swipe,
    not even the system's plain cell's: **tests drag** (press, drag 220 points, let go). The navigation bar's overflow
    button is also named `More`: a test finds the swipe's `More` inside the list, never by name alone. A tap on the
    navigation bar does not close a swipe; a tap inside the list does.
  - (c) A hold on the words opens the list's context menu with the row as its preview; a hold on `⋯` opens `⋯`'s own
    menu.
  - (d) Read in the running app: three elements, the circle (`Mark … done`, value `not done`), the words (`under …,
    …, Due Fri, Blocked by …`) with the custom actions, and `Actions for …`; the first custom action runs the row's
    code. UI automation's tree also lists children VoiceOver never meets (the `.ignore` children, a hidden tag), so a
    test reads the order from the app, not from the snapshot. **SwiftUI hands VoiceOver the custom actions in the
    reverse of their declaration** (one `.accessibilityActions` builder and chained modifiers alike), so `TaskRowView`
    declares `look.customActions(of:)` reversed (checked: the menu's order then), and a test pins the order.
  - (e) At AX5 a 60-word row grows from 327 to 2,864 points with its last word inked; a live text-size change lays the
    list out again (44 to 136 points) and back; the tag goes under the words; a sub-task's circle starts at its
    parent's words (x 60 at the default size, 94 at AX5); after 25 fast swipes and back row 1's frame is unchanged.
  - Reuse: a fast scroll to row 505 and back shows no cell with another row's content, and a tick stays on its row.
  - (f), Debug, simulator, median of five launches: first layout 57.2 ms (1,000 rows) and 56.5 ms (500 rows), 9 cells;
    the first launch after a build read 204 to 244 ms; a full reapply with every row reconfigured 11.3 ms. The hitch
    ratio is not reported on the simulator (scroll duration only).
  - **Rulings for Task 7, from what the spike found and its screenshots showed.** (1) With one row's swipe open, a tap
    on another row's SwiftUI circle ticks it and leaves the swipe open (the UIKit form closes the swipe and does not
    tick). The list closes any open swipe when a row's circle or `⋯` acts, so no two rows are in action at once; if
    wrong, one call to remove. (2) `⋯`'s glyph outgrows its 44-point frame at AX5: its frame is `max(44, scaled)`, as
    the circle's. (3) At AX5 the words start at the circle's edge with no gap: the gap between the circle and the words
    is kept at every size, and the AX5 drawn-pixel test covers it.
  - Not proven by the spike: an item chosen from `⋯`'s menu running the row's code; the swipe at accessibility sizes;
    heights during a scroll (only the round trip); the parent line cut at its end; iPad and the Mac. Task 7 and Task
    11 prove the first four; the last is a hand check.
  - If the form is wrong: the UIKit form, half built on the spike branch (its view crashes at AX5, not investigated).
- **Task 7 (the row and the list, SwiftUI form, 2026-12-01).**
  - **Ruling (3), the gap: the circle's width passed to `TaskRowLook.step(circleWidth:)` is the symbol's image width
    plus 8 points on each side** (`TasksList.circleInset`), and the circle's target is the step wide with the glyph
    centred. So the step is still where the words start (a sub-task's circle under its parent's words, Question 3) and
    a gap is kept at every size: about 12 points at the default size (the step stays 44), 8 at AX5 (where the glyph
    alone is wider than 44); the AX5 drawn-pixel test asks at least 6 of the ink.
    The brief's `step(circleWidth: 20) == 44` and `(61) == 61` hold as written. If wrong: one constant; the other
    reading (a gap added after the step) would put a sub-task's circle 8 points past its parent's words.
  - **Ruling (2): `⋯`'s label is the glyph at the body style padded 8 points each side, then `.frame(minWidth: 44,
    minHeight: 44)`**: `max(44, scaled + 16)` with no measurement. The 8 points came in the third review round: at
    AX5 the glyph alone is wider than 44, so its frame was the glyph and the words (`Choos…`) ran into its ink; now the
    words and a tag under them keep at least 8 points from `⋯`'s ink at every size, which the drawn checks read at AX5
    and at the default size (no ink in the 8 points left of the dots on any line of the row). If wrong: one padding.
    The rule is one pure function, `TaskRowLook.moreWidth(glyph:)` (`max(44, glyph + 2 * moreInset)`, `moreInset` 8),
    unit-tested as `step(circleWidth:)` is: the view draws it as SwiftUI sizes it (the glyph padded `moreInset` each
    side, at least 44), the drawn tests' `DrawnRow` reads it, and `TasksList.sourceRect` anchors on it, so from the
    accessibility sizes the popover's anchor is `⋯`'s real target (wider than 44), not a 44-point square beside the
    glyph (fourth round; the anchor stays 44 points tall).
  - **Ruling (1), the mechanism: `collectionView.isEditing = true` then `false`, only when a visible cell's
    `configurationState.isSwiped`,** run first by a tick and by `perform` (so by `⋯`'s menu, the context menu, the
    custom actions and the swipe's own action). Checked on the simulator: with `Call the bank`'s swipe open, a tap on
    `Pack the bag`'s circle left the swipe open with no mechanism (and ticked), closed it with this one, and closed it
    with a reload of the swiped item too (not taken: it rebuilds the cell). An item chosen from another row's `⋯` menu
    closed the swipe even with the mechanism removed (the system's own), so that UI test pins the behaviour but not the
    call. If wrong: a toggle of editing has a side effect not seen yet (no row has an editing accessory); remove one
    call.
  - **The VoiceOver order and the swipe are proved by UI tests on a Debug-only test host, a temporary exception
    (review ruling): it goes with Task 11**, which moves `TasksListUITests` onto the real Tasks screen and deletes
    `TasksListTestHost.swift`, `AppDelegate.Launch` with `launch(arguments:)`, the switch in `SceneDelegate` and
    `TasksListTestHostTests`. Not a hosted unit test: there the hosted SwiftUI row hands accessibility nothing (the walk
    found no element). What holds: the host is on only for the launch argument `-DaythreadTasksListTestHost YES`, read
    from the argument domain (as `AppDelegate.launchArgument`), never a stored default
    (`TasksListTestHostTests.a_stored_default_does_not_turn_the_host_on`); `AppDelegate.launch` is decided from it
    before anything else, and with the host on `application(_:didFinishLaunchingWithOptions:)` returns before
    `model.start()`, `SceneDelegate` builds the host without reading `app.model`, and `sceneDidEnterBackground`
    returns before reading it, so the lazy model (store, engine, transport) is never made. Checked by the decision's
    unit test (`launch(arguments:)` is a pure function) and by reading every read of `model` in `native/App` (three:
    `didFinishLaunching`, the scene's root, the background save), each behind `launch == .app`. The host shows four
    to-dos and asks no server. If wrong: one file and the `Launch` switch to delete early.
  - **The UI tests came after the red commit: an exemption, stated as such.** Each was seen to fail once against its
    rule turned the other way, a change not committed, in place of a red: no close, the swipe stayed open after a tap
    on another row's circle; the custom actions declared in order, VoiceOver got them reversed. One passes with the rule
    off and pins behaviour, not the call: an item of another row's `⋯` menu (the system closes the swipe itself
    there). The swipe's own action (review round) was not run against a change: it pins that `perform`'s close, run
    inside UIKit's action handler before `done(true)`, leaves the action run, no swipe open and the app alive, which it
    does, so the close is kept on that path too.
  - **Two red tests were reworked in the feat commit** (`6a6a0e62`): the VoiceOver unit test was dropped, since a hosted
    unit test reads no element from the SwiftUI row (its walk found `[]`), and the order moved to the UI test; the AX5
    pixel test was rebuilt to draw the list a screen at a time, since a window taller than the screen draws nothing (its
    first run read a blank image). A nested `#require` that did not compile was split.
  - **The outline at the accessibility sizes (review ruling, replaced once): a level is a fixed 20 points, depth not
    capped**: `leadingPadding` is `depth * (accessibilitySize ? 20 : step)` (`TaskRowLook.accessibilityLevel`, a named
    constant pointing at the day page editor's `DocumentViewController.indentationWidth`, which is internal to
    DaythreadEditor; making it public would change that package for one number). Below them nothing changes: a level is
    the step, so a sub-task's circle stands under its parent's words. `TaskRowLook.step` keeps its meaning, the
    circle's target. The first ruling drew a row at depth `min(depth, 1)` (`drawnDepth`, now removed): it hid the
    outline (a depth-two row stood beside its parent) and did not fix the cause, a step of the circle's width (about 78
    points at AX5), so `Choose seats` at depth one still broke inside `Choose`. With 20 points `Choose` fits its line at
    depth one at AX5 on a 402-point phone (a drawn check). VoiceOver's words do not change. If wrong: one expression.
  - **The drawn-pixel tests draw the list a screen at a time** (`ListDrawing`, in `TasksFixtures.swift`): a window
    taller than the screen draws nothing, and the 60-word row at AX5 is several screens tall. Each compares every pixel
    with each cell clipped and not. At AX5 the long row's words' ink reaches their last line, with the column read with
    `⋯`'s real width (the `ellipsis` symbol at the body style plus 16, at least 44); the circle-to-words gap and `⋯`
    inside the content on the first line; no ink in the 8 points left of `⋯`'s dots on any line. At the default size a
    long trailing tag (`Start Sun · Due Tue`) leaves the words their column's start and their last line, `⋯` inside
    the content and 8 points clear before it. At AX5 a depth-two row's circle starts 40 points right of a depth-zero
    row's (within 1), its row is no taller than its words need, and nothing is near `⋯`; and `Choose seats` at depth
    one in `Upcoming` breaks between words (`Choose` fits its column; the row at most two lines). Mutation-checked
    once in the second round, not committed: the words given `.lineLimit(10)` and the depth then uncapped; the AX5 long
    row failed ("the row is 639 tall, its words need 3721", "the last line is not drawn"). The clip comparison alone
    did not catch the cut: SwiftUI truncates inside the cell, so the last-line check is the one that does. The `⋯` gap
    check was mutation-checked in the third round (below).
  - **The `⋯` gap check does not pin the padding** (mutation-checked in the third round, not committed): with the 8
    points removed, every drawn check still passed, a word broken by letter included; the ink read 10 to 51 points
    clear at AX5 and 15 to 19 at the default size, since a line's slack (under one letter) and the glyph's own side
    bearing add room the frames do not promise. The padding makes the 8 points hold in the worst case (a line filled
    to the column's end); the check guards what is drawn, not the padding.
  - **The empty row's sentence is the configuration's `secondaryText` (review ruling)**, with no `text` and no image:
    as `text` it was drawn as the system's large bold title, far heavier than the web's quiet empty line. If wrong: one
    property.
  - **The pop-up button's title starts at the list's leading margin** (`contentInsets.leading = 0`): with the plain
    configuration's own inset it began about 23 points in, right of both the margin and the rows' circles; now it
    starts where the segmented control does. If wrong: one inset.
  - **The step's cache is keyed by the text size and Bold Text** (both registered); a width class change reconfigures
    only the control's item, a text size or Bold Text every item (`reconfiguredForTraits`, read by a test).
  - **` · Not today` can only follow a tag** (the view draws it inside the tag's text); `Not today` alone is not drawn.
  - **`apply` also redraws a kept row when the lists' today changed** (its menu's days changed though its `Row` did not),
    and the empty row when its sentence changed. If wrong: a few rows redrawn more on a new day.
  - **The tick's light haptic is the screen's** (as `DayViewController.tickFeedback`), not the row's: Task 9.
  - **Not proven here:** the real `⋯` menu's look and the context menu's preview (Task 11); the swipe and the menu at
    the accessibility sizes; iPad and the Mac; `sourceRect`'s height on a row with a parent line (computed from font
    metrics, not read back from SwiftUI).
- **Task 9 (the Tasks screen and its tab, 2026-12-01).**
  - **The list follows every published state, as ruled** (Task 3's note (i)): `updateProperties` reads `model.workspace`
    (stored drafts drawn over it) and asks a reading whenever the key differs, never once on appearing.
    `a_to_do_typed_shows_at_once_whether_shown_or_back_from_another_tab` pins both halves through the real tab bar: a
    draft stored by `model.wrote` reaches `Open` while Tasks is shown, and one stored while Calendar is shown reaches
    it when Tasks is shown again, with nothing sent to the server. If wrong: one filter on the reading's input.
  - **The list is hidden until lists of the account shown are applied** (the brief: shown once there is a workspace).
    Before the first reading `TasksList` has no item, not even its control, and after an account change it still
    holds the last account's rows; hiding it covers both for the frame or two a reading takes. The title shows
    meanwhile. If wrong: one line; the other shows an empty list, or another account's rows, for that moment.
  - **A tick's haptic fires for every tick the model takes**, reopening a held to-do included (as the day page's).
    The held status is read once per tap with `model.workspace?.task(_:)` (one search of the workspace per tap, never
    per row). A second tap ends the hold and cancels its sleep; the token still guards a sleep answered late.
  - **`keptBlocked`** is worked out when a reading is applied: a row of the new lists with no `Blocked by` line is kept
    when the lists drawn had one for it, or it was kept already; a row that leaves the lists, or whose line comes back,
    is no longer kept. Cleared by a drag (`onDragBegan`), a segment, an account change and `reselected()`.
  - **`acting` and the notice's record are seams only** (Task 10 sets them): `screenNotice`'s `actionIsOut` reads
    `acting != nil`, `onWithdrawn` clears the record; the screen ends its own action in `deinit`.
  - **The top is read with the large title expanded** (corrected after review). Seen on the simulator at AX5 on the
    seeded morning server: with the title collapsed (bar 54 points, expanded 127), the day screen's rule
    `-adjustedContentInset.top` is the collapsed bar's top, so a reselect left the title collapsed and a second tap
    then went to `Today` with it still collapsed. `TasksReselectUITests` pins the rule (bar back to its expanded
    height, still `Open`; a second tap, `Today`), seen to fail before the change. iOS 26's tab bar does nothing visible
    by itself on a reselect of this tab with our delegate answering true (the screen's root is shown, so there is
    nothing to pop); not measured with the delegate removed.
    - **Second review: the top is read now, remembered nowhere.** A first fix remembered the largest inset seen
      (`expandedTop`); it went stale (a landscape phone shows no large title, and a refresh's inset could be latched),
      leaving blank space above the control and the second tap never at the top. Now the top is the inset as it is
      plus what the bar would grow by: `navigationBar.sizeThatFits` answers the expanded height whatever the bar
      shows (measured in a hosted test: 106 while its frame was 54) and its plain height where the traits show no
      large title (54 with a compact height), so the difference is zero in landscape and when already expanded.
      Pinned by `a_top_learned_in_portrait_is_not_the_top_in_landscape` (the window turned and its height compact:
      this simulator does not rotate) and `a_refresh_in_progress_does_not_raise_the_top`; both failed against the
      remembered top. A refresh's real inset in a hosted window: `beginRefreshing()` added none a test could see, so
      the test lays one in by hand; how the refresh's inset moves on a device is not confirmed. If wrong:
      `sizeThatFits` answering otherwise on some bar (iPad, the Mac) puts the top a bar's difference off.
  - **An account change is seen only on screen**: `updateProperties` reads nothing off its window, so while the Tasks
    tab is not shown, the screen's record of its notice (`noticeOf`), the notice's offer and the hold timers can
    still belong to the previous account until the screen is shown again and `accountChanged` runs. Task 10 to
    weigh: an answer said under the new account would be the action's own check (its owner), not this.
  - **`shown` takes the new source on an unchanged reading**, so a year's workspace is not held twice.
  - **The account round trip's test cannot fail on the owner-mismatch branch alone** (the ask's key asks again by
    itself); the branch is kept as a safety net, and both say so.
  - **Two of the brief's test steps were done otherwise, each because the brief's way does not happen:** a state that
    changes only `offline` is the engine's own (a refresh the server does not answer), since a refresh answered
    `unchanged` publishes no state for `StateRelay.changeKept` to change; and "the screen off screen" is a controller
    pushed over it in its navigation (`TasksScreen.away()`/`back()`), since hiding the test window reaches no
    `viewDidDisappear`. Both test files changed after the red commit for this, before the feat commit.
  - The whole app unit suite: 580 tests in 46 suites on the base (`ac69e00f`), 597 in 47 after (15 `TasksScreenTests`,
    two `AppTabBarTests`). The packages unchanged: Core 479, Sync 277, Editor 32.
  - **Ruled after review (the controller, 2026-12-01): the main actor never compares workspaces.** The plan's key "the
    workspace, `==`" (Question 28) was its mistake: Task 8 read that compare at about 126 ms at a year's size while a
    draft or a pending entry makes every state's workspace equal but built apart. Now:
    - **The ask** is decided on the main actor from `AskKey`: `SyncState.published` (every state), the model's
      replayed records by id (`AppModel.replayedRecords`, new: every prediction), today, the view, the held ids and
      the owner. The type holds no `Workspace`, so no compare of one can happen on the main actor; it changes on
      every state, which is the "ask on every state" fallback made cheap (no complete token finer than the published
      number exists: any state may change the drawn workspace). If wrong: readings started that apply nothing, off the
      main actor.
    - **One reading at a time**: an ask while one is out waits in one slot; when the reading returns, a waiting ask
      starts (handed the index just built) and the returned lists are not applied.
    - **Off the main actor** (`work`, the screen's `@concurrent` step around `read`; `Read` and `readOffMain`
      unchanged): what is to be read (`ReadFrom`: workspace, view, today, held) is compared with what the lists shown
      were read from; equal, nothing is read or applied. Reset by an account change.
    - **A reading back under an account the state no longer shows** forgets what was asked and asks again
      (`setNeedsUpdateProperties()`), so an account gone and back before an update asks cannot leave the list hidden.
    - **Off its window** `updateProperties` returns at once, reading nothing of the model (it does run there:
      `updatesOffWindow` counts it); `viewIsAppearing` asks.
    - **An account change empties the list** (it applies the lists of an empty workspace) as well as hiding it, so no
      row of the last account's is held while the new one's are worked out; the title alone shows meanwhile.
    - `shown` (what the lists shown were read from, and their index) replaces `kept`; Task 10's `still` reads it.
    - A row whose `Blocked by` line a reading takes away is still reconfigured twice in that turn (by `apply`, its
      row changed, and by the state, its kept line): one reconfigure needs `TasksList` to take both at once (Task 7's
      file), not done.
- **Task 10 (a Tasks row's actions, its notice and its Undo, 2026-12-01).**
  - **The page an action names (the controller's ruling after review, replacing the first).** The first build applied
    the ruling on Task 3's note to every action: each named the to-do's own page (`sourcePageId`), never the target
    day's. The controller corrected it (the ruling was worded wider than meant): `Plan today`, `Bring back to today`
    and `Not today` name today's live page, a move to another day (`Tomorrow`, `This weekend`, `Next week`, a day
    picked) that day's live page, both read with `DayContent.content` as the brief had it; only where that gives no
    page (`.askingForToday`, `.inTrash`, a day with none) the to-do's own `sourcePageId`; nil when it has neither.
    `Undo` names the page its action named. `TasksViewController.pageNamed(onDay:taskId:)` is the one reading, used by
    the send and read by the tests. Why: `plan-task` and `not-today` write on the target day's page, and a command that
    overtakes that page's unsaved words can leave two rows of one to-do or bring a removed row back; a to-do whose own
    page is unsaved and not named is merely refused by the server (`Not done`), which loses nothing. Only one page can
    be named (`notOvertaking: String?`). If wrong: one expression; guarding both pages is an engine change, deferred.
    `native-phase-1.md` §15.6's table is corrected where it now differs (the fallback). A to-do typed on today's page
    is planned today by its row there (the index reads a day page's plan rows as planned that day), so its first item
    is `Not today`, not `Plan today`: the test of "saved first, then the command" uses `Not today`.
  - **Every guard on the way says `Not done · your text is kept`**, but the app-wide gate (silent, as on the day page,
    whose row swipe also says nothing then; the rows' actions are drawn held meanwhile), and an account changed under an
    action, a calendar or `More`'s sheet (silent: what was chosen was the other account's, as the day page's M1).
    After review: `TasksList.perform` stays silent only when `state.actionsEnabled` is false (the gate, read from the
    state, not the look, which also folds in the hold); every other choice reaches `choose`, which says `Not done` when
    the row is gone, held, or its menu no longer holds the item (a menu left open across midnight: the lists' today
    moved on, and Friday's menu does not hold Thursday's `Tomorrow · Fri 11/27`). `More`'s sheet no longer keeps its
    own copy of that check. Task 7's `perform_is_the_one_entry_point` changed with it: a held row and an item not in
    the menu are now reported (the screen refuses them, with words), the gate still is not.
  - **Nothing is said once he has left the Tasks screen** (`inWindow` false when the answer or the Undo's answer
    arrives), as the day screen says an answer only on the page it was made on (`DayViewController.run`, the
    `openPage` check before `say`; `sendPlan`, the `date == today` check): a notice off screen offering `Undo` would
    hold the server's slot, so a draft on Today would wait for an Undo he cannot see.
  - **`More`'s sheet item is taken to run once the sheet has gone** (UIKit calls an alert action's handler from the
    dismissal's completion), so it meets the "nothing presented" guard as any choice does; the test helper waits for
    the sheet to go before running the handler. Changed in the test file after the red commit: a non-animated
    dismissal in a test window has not finished in the same turn. If wrong (the handler ran with the sheet still up):
    every `More` item would say `Not done`; Task 11's UI pass taps one on the simulator.
  - **`Pick date…` with its row not drawn** (`sourceRect` nil) anchors on a zero-size rect in the middle of the list's
    visible bounds, as the day page's `Pick date…` does. A day picked is checked against today when picked, not against
    the today the menu was made for: a calendar left open across midnight still sends a day that is not before the new
    today. If wrong: one comparison.
  - **`Undo` always sets `acting`** (the to-do's rows dim where listed): `acting` is what the notice reads to hold the
    server's slot while an action is out, so it is set even when no row of the to-do is listed, as the day page holds
    its slot for an Undo whose row has gone.
  - **The record of the notice (`noticeOf`) reads nil once the notice has gone** or its offer was taken or withdrawn:
    a getter over a stored record, checked against `ScreenNotice.offer` and the notice shown, so no site has to clear it
    when the notice times out.
  - **What the brief said and the code changed:** `TasksViewController.swift` beyond its three seams: `model` and
    `acting` became internal (the extension in its own file reads them), and `noticeOf` became the `Acted?` record.
    After Task 9's fix round was merged, `still` reads `shown` (Task 9's, in place of `kept`): it reuses `shown.index`
    only when `shown.from.workspace` is the workspace it checks and `appliedOwner` (made readable for this) is the
    owner the action was made under, since `shown` carries no owner of its own (it is of `appliedOwner`'s lists and
    goes with an account change); else it builds an index without an outline.
- **Fix wave (after the whole-branch review, 2026-12-05).**
  - **M1, an `Undo` with no time limit is given up when its screen stops being shown (the controller's ruling).** With
    VoiceOver on, a notice that offers `Undo` starts no timer (`NoticeView.show`), and while it offers that `Undo` its
    screen holds the server's slot (`ScreenNotice.noteSlot`): `Plan today` on Tasks, then Today, and the day page's
    `set-draft` waited on the slot with no limit (`undoSlotLetGo`), its line `Preparing…`. Now `NoticeView` says what
    it decided (`undoHasNoTimeLimit`: an `Undo` shown with its timer held back, read from the timer it did not start,
    VoiceOver not asked again), and `ScreenNotice.screenLeft()` gives such an `Undo` up as a withdrawal does (the offer
    forgotten, the screen told, the `Undo` withdrawn: the words stay, on the timer a notice without an offer gets, and
    the slot is let go). `TasksViewController.viewDidDisappear` calls it. A notice with its timer (VoiceOver off) is left
    exactly as it was: the 8 seconds the design accepts. Why: an `Undo` he cannot see must not hold a send he is
    waiting for; with a timer the wait is bounded already. If wrong: one call per screen.
  - **S3, the same on the day screen**: its `viewWillDisappear` (which commits his composition and saves since Task 3)
    calls `screenLeft()` after the save; nothing else of it changed. (A skip's `Undo` was first given up the same
    way; the review round narrowed that, below.) If wrong: one call per screen.
  - **S1, `still` compares no workspace on the main actor (the controller's ruling).** It compared `shown.from.workspace
    == workspace` once per action (about 126 ms at a year's size when equal but built apart). Now `shown` keeps beside
    its index the state its lists were read at (`ReadAt`: `SyncState.published` and `model.replayedRecords`, read in
    the same turn as `model.workspace` for the reading, and moved on by an `.unchanged` reading too; `AskKey` holds the
    same value), and `still` reuses `shown.index` only when the state's published number and replayed records now equal
    it and the owner is the applied one; otherwise it builds an index as before. `model.workspace` is the state's
    workspace with the replayed records' actions over it, so equal keys mean the workspace the index was built from. No
    `Workspace ==` runs on that path by construction: `ReadAt` holds two `Int` values and an `[Int]`, and `stillLists`
    reads nothing of `shown.from`. Counted by `stillIndexesReused` / `stillIndexesBuilt`. A state published by his
    words' hand-over before `still` (a save sent) makes it build one, correctly. If wrong: an index rebuilt once per
    action.
  - **Test hygiene (S2, S4).** `LeavingTodayTests.leaving_with_nothing_written_sends_nothing` first waits for the day
    screen to be on its window; `ActWithoutAPageTests` closes its day screen in a `defer`; the in-place pixel test
    requires its changed row on the first screen; `a_row_changed_just_off_the_screen_draws_its_new_content_when_scrolled_on`
    is now `a_row_changed_off_the_screen_is_drawn_new_when_scrolled_on` (it does not prove the reconfigure, Task 8's
    record); `TasksScreenTests.a_refresh_in_progress_does_not_raise_the_top` (named above under Task 9) is now
    `nothing_of_a_refreshs_inset_is_remembered`; `CollationTests` checks every ordered pair of the 16 edge strings
    against every other (65,536 comparisons); `TaskLists`' local `order` is `compared`, and `DrawnRow.moreWidth` is
    `actionsTargetWidth`, neither named after the function its initialiser calls.
  - **Two test races, fixed in the tests.** `an_account_change_goes_back_to_today_and_drops_the_holds` (failed on CI):
    `TestServer` answers calls in arrival order whatever their kind, and the tick's command, sent by a pass of its
    own, could arrive after the account change's load was scripted and take it (`Pass failed: unreadable`), leaving the
    refresh nothing (`offline`). Forced locally by holding the command until after the add: it failed the same way.
    The test now scripts the tick's answer and waits for it to be sent and the engine settled before scripting the
    load. One other test ticks and then scripts a reply, `the_acting_to_dos_rows_are_dimmed_and_every_rows_actions_held`:
    harmless (the engine sends one call at a time, so the plan's call, held before the tick, takes the reply), and it
    now waits for that held call and checks one call is out before scripting; no other does.
    `a_late_sleep_of_an_ended_hold_does_not_end_a_later_one` (failed once locally): `DeafSleeps` numbers sleeps by
    arrival, and the first and third holds' tasks arrive in no set order; the test now waits for the first sleep
    before the second tap.
  - **`More`'s anchor from the swipe (one account).** First inferred from the screenshot: `sourceRect` read the cell's
    frame, slid by the open swipe, so the layout attributes were read instead (`7513d8f2`, its hosted test moving the
    cell by hand). Wrong: the retaken screenshot was unchanged. Then measured on the simulator (a temporary probe at
    `presentMore`, `More` tapped from `Fix the bike`'s open swipe): the cell's frame and the item's layout attributes
    both at x -205.3 (the swipe slides the row through the layout), the content view at (0, 0) untransformed, the
    `sourceRect` passed (136.7, 311, 44, 44) against a resting x of 342; after presentation the row was back at x 0.
    Fixed (`8f45eef6`): a row rests across the list's full width, so `sourceRect` takes x from the collection view's
    bounds and only y and height from the item. The retaken `more-sheet.png` shows the menu beside `Fix the bike`,
    its arrow at that row's `⋯`; the sheet's `Pick date…` reads the same anchor. No hosted test can set a slid
    layout attribute: the screenshot is the proof. If wrong: one rect.
  - **The review's round (2026-12-05).** An answer said after the day screen left (its command out as he left)
    offered under VoiceOver an `Undo` with no time limit that held the slot while he was elsewhere: `ScreenNotice`
    now knows whether its screen is shown (`screenLeft()` records it left; `place(in:)`, which each screen already
    calls in `viewIsAppearing`, that it is back) and gives such an `Undo` up as it is said, by the path `screenLeft()`
    uses; the words are still said. **The ruling narrowed:** the first form gave up every `Undo` with no time limit,
    a skip's (reopen) and its `Move to` included; they hold no slot and block nothing, so leaving must not take them
    away. Now only an `Undo` that uses the server's slot (`offer.usesSlot`) is given up. If wrong: one guard.

- **Task 11 (on the simulator, and the record, 2026-12-05).**
  - **The seed** (3747, `ui-test.sh`'s heredoc `TASKS`) is the brief's world, with forty "Errand 01" to "Errand 40" on
    `Errands` for scrolling; the server's `workspace.links` is read back after `link-tasks` and the seed stops unless it
    reads `blockedId` the fence, `blockerId` the paint. The workspace's zone is the server's (`America/Vancouver` here).
  - **`TasksReselectUITests` moved into `TasksUITests` on 3747** (`test_the_tab_tapped_again_goes_to_the_top_then_today`,
    at the default size: `Open` scrolls there), and the file is deleted; 3743 is no longer read by a Tasks test. The
    second tap's `Today` is read from the segment's selected state: `Open` lists today's to-dos too, so a `Today` row
    proves nothing (the first form passed with the rule off).
  - **Task 7's test host is gone** (`TasksListTestHost.swift`, `AppDelegate.Launch` and `launch(arguments:)`, the switch
    in `SceneDelegate`, `TasksListTestHostTests`, `TasksListUITests`; `AppDelegate` and `SceneDelegate` are as before
    Task 7, byte for byte). What replaced each pin: (1) the swipe closed by another row's circle:
    `test_a_tap_on_another_rows_circle_closes_the_open_swipe_and_ticks` (`Call the bank`'s swipe, `Pack the bag`'s
    circle); **it passes with `closeOpenSwipe` turned off**: on the real screen the tick's reading and apply close the
    swipe by themselves, so it pins the behaviour, not the call (the host had no reading). **`closeOpenSwipe` is pinned
    by no test**: no hosted test calls it, and on the simulator nothing it closes stayed open without it. (2) `⋯`'s menu with a swipe
    open: `test_another_day_from_today_keeps_the_row_in_today` opens `Call the bank`'s swipe first, chooses from `Move me
    from today`'s `⋯`, and reads the swipe closed (the system's own close, as Task 7 found). (3) The swipe's own action:
    `test_not_today_from_today_then_undo` sends `Not today` by the swipe's first action (found inside the list, level
    with its `More`, at the trailing edge), then reads no swipe open and the app alive. (4) The order of VoiceOver's
    custom actions: `TasksVoiceOverTests`, a hosted unit test that **runs only when asked**
    (`TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`, review ruling: it calls a private switch, possibly device-wide on the shared
    simulator, beside every other suite, and a later Xcode could break it), and his hand check with VoiceOver; the
    default suite and CI do not pin the order. XCUITest's snapshot of the words exposes no custom
    actions (its properties and `additionalAttributes` were read: nothing), iOS 26.5 has no `XCUIVoiceOverService`
    (iOS 27), and the real screen gains no test control; but SwiftUI builds a hosted row's accessibility elements as soon
    as the app's accessibility is turned on, which the test does as an assistive technology does
    (`_AXSApplicationAccessibilitySetEnabled` from `libAccessibility`, looked up at run time in the test bundle only,
    after reading `_AXSApplicationAccessibilityEnabled`, and puts that value back on every path), then walks the real `TasksList` cell as VoiceOver walks a container: three elements, the words'
    actions `Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…`. Seen to fail
    with the reversed declaration removed. What it does not prove: what VoiceOver itself speaks (a hand check).
  - **The tick's read is one snapshot, not a predicate expectation**: an `XCTNSPredicateExpectation` bounded to 0.8 s
    never evaluated in that time on this simulator (it polls about once a second), so the test reads the tapped row (found
    by its words, `Renew the passport, Start`) once right after the tap and asserts its value `done` (about 0.4 s after
    the tap began here). UI automation's tap waits for the app to be idle, so on a loaded machine the read can come after
    the hold has ended (review ruling): when the read ended more than 0.95 s after the tap began, the timings are
    attached, the drawn-done read is not asserted, both rows leaving and the server's `done` still are, and the test is
    reported skipped, saying the machine was too slow to observe the hold (`TypingFeelTests`' held-alone wait skips the
    same way when the machine itself stalled).
  - **`More`'s order (Task 10) holds on the simulator**: a day of `More`'s sheet is sent and said (`Moved to Mon 12/7`)
    and undone. iOS 26 draws the phone's action sheet as a menu over the list, and draws no `Cancel` (a tap outside
    cancels); `native-system.md` says so. Its arrow first pointed above the row, left of the middle (x about 157 on a
    402-point screen; `⋯` at about 364), also after `bf5e4a9b`; after the fix wave's measured fix (`8f45eef6`, the
    anchor's x from the list) `more-sheet.png` was retaken and the menu stands beside the row, its arrow at `⋯`.
  - **A restore that does not land stops the class** (review round): each restore uses forms whose every outcome
    throws (`SeededServer.require`, `requireSoon`, in `TasksUITests.swift`, beside `Launch.swift`'s `send` and
    `waitFor…`, which record a failure and return and stay as Morning and Draft use them), so a refused or late restore
    marks the seed changed and every later test of the class stops in its setup, naming the first. The mark is also
    written on the seeded server (a document page `tasks-seed-changed` holding why), since a failure in an async test
    restarts the test runner, which forgets a static. Proved once, not committed: the reopen of `Pack the bag` pointed
    at a to-do id that does not exist; the server refused it, the test failed saying so, the runner restarted, and the
    tick test stopped in `setUp` with "not run against a changed seed: … test_a_tap_on_another_rows_circle… could not
    put Pack the bag back (task-status not applied: … Task not found …)".
  - **A row changed in place (Task 8's reconfigure)**: `test_plan_today_from_open_then_undo` reads `Plan me today`
    redrawn in `Open` without its tag with the answer, then scrolls the list away while the `Undo`'s answer comes, and
    back: the row reads `Plan me today, Unscheduled` and no row of it is left without its tag. Whether the answer landed
    while its cell was off screen is likely, not controlled.
  - **Seen to fail once each, a change not committed** (two runs): the reading given no held to-dos (the tick test: the
    row tapped already gone); `More`'s sheet emptied (the `More` test and the looks test); the reselect rule off (the tab
    test); the custom actions declared in order (`TasksVoiceOverTests`); and with their expectations changed, the four
    lists (`Due tomorrow`), `Plan today` and `Bring back to today` (another notice), `Not today` (`Removed from today`),
    `Pick date…` (another day), the context menu (then a revision; now the to-do's own state), D25 (the row expected gone). **Not seen to fail:**
    `Not today` sent without `onlyThisDay` (from Tasks `Not today` is offered only for a to-do planned today, where the
    server treats both forms alike; the bytes are `TasksActionTests`'), and `closeOpenSwipe` off (above).
  - **A failed UI test in an async test method restarts the test runner** ("Restarting after unexpected exit"), and a
    SpringBoard crash was logged once on the simulator during the first run; neither is the app's. Runs with a restart
    were only the failing ones; every counted green run had none.
  - **Not on the screenshots:** landscape (the simulator did not turn the app; the test records a note), iPad and the
    Mac, VoiceOver speaking.
  - **The screenshots** (`tests/evidence/native-phase-1e1/`, from the green run after Tasks 8 and 9's last merges):
    `today-light`, `upcoming-light`, `open-light`, `not-today-light` (the four lists: the segmented control in the web's
    pills' place, D1; tags as words at the line's end, D15; the sub-task a step in; `↳ Clean the garage`; `Do · Due ·
    Start`; `Due · Not today` in the secondary colour, D7; `upcoming-light` is taken after a pull to refresh and a
    segment: the control right under the expanded title, no blank, as Task 9's second round asks; a second file of the
    same screen, taken separately and byte-identical, is dropped), `menu-open` (`⋯`'s menu,
    `Another day` a titled section), `swipe`, `more-sheet`, `context-menu` (`Another day` a submenu), `notice-with-undo`
    (`On today`, `Plan me today` redrawn in place without its tag), `today-dark`, `upcoming-dark`, and at the largest
    size `today-largest-text` (the list button, the tag under the words), `list-button-menu-largest-text`,
    `upcoming-largest-text`. **What looks wrong, for his eye:** `More`'s menu first pointed its arrow at empty space
    left of `Fix the bike`'s `⋯` (the swipe slides the row's layout attributes, from which the anchor's x was read;
    measured and fixed in the fix wave, `more-sheet.png` retaken with the arrow at `⋯`); the swipe's two buttons are pale grey with white words (the system's `.normal` style, or the capture caught their
    fade-in); at the largest size `Buy sunscreen` breaks as `Buy` / `sun-` / `screen` (the system's hyphenation in a
    narrow column) and the list button's menu draws its checkmark touching `Today`.

- **Left after the fix wave (the controller, 2026-12-05).** The fix wave's last review was clean; these four small
  things were found by it and are not built, each for a later slice:
  - `More`'s anchor takes its x from the list's own width. Where a row is inset from the list's edges (a notched phone
    in landscape, an iPad's readable width) the menu's arrow sits about that inset off the row's `⋯`. Only the arrow.
  - When an Undo is given up as it is said (its screen not shown, VoiceOver keeping it open), `ScreenNotice.say` still
    answers the offer, so the day screen records an Undo that is no longer offered. Nothing reads that record: the
    button is gone and `undo` needs it. The slot is noted held and then free within the one turn.
  - `the_source_rect_is_the_rows_resting_place_while_its_swipe_is_open` moves only the cell, not the layout's
    attributes, so it would pass on the code before the fix: the proof of the anchor is `more-sheet.png`.
  - `ScreenNotice`'s knowing whether its screen is shown has no unit test of its own; two `DraftAskTests` cover it.
- **The whole verification of the merged branch (the controller, 33e20819, 2026-12-05, one sitting inside the lock).**
  The editor's on-screen tests: 321 in 20 suites. Mac Catalyst builds. `native/scripts/ui-test.sh`: the app's unit
  tests, 655 in 49 suites with the one known issue, and 85 UI tests with no failure and 3 skipped (the landscape tests
  of three classes: this simulator does not turn the app). The budgeted typing test twice, alone: 7.853 and 8.004 ms on
  300 lines, 3.438 and 3.456 ms on 10 lines, against 10.56 and 4.01. The simulator read `light` and `large` afterwards.
