# Native app, phase 1e.3b (`Blocked by…` from a Tasks row): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** From any Tasks row he can choose or take off what blocks it, with the web's rule, order and words:
`Blocked by…` (or `Blocked by 2…`) in the row's third group, before `Repeat…` (`⋯`, the context menu, the swipe's
`More`, VoiceOver's custom actions), opens the blocker picker, a searchable list of the to-dos he may pick, checked when
picked, greyed with its reason when it would close a loop. Nothing is sent while it is open; on any way out it sends
one `link-tasks` with what changed, waits for it, and says it in the Tasks notice with `Undo`. The row's `Blocked by`
line becomes a control: one blocker a button, several a menu of their titles, each opening the blocker's line on the
Today tab, a third of the way down and tinted; a blocker whose line is not on a live day page stays words. Where rows
are inset (a notched phone in landscape, an iPad's margins), `⋯`'s popovers, `More` and both sheets point at `⋯`.

**Architecture:** The Core keeps the links it reads (`TodoIndex.linkedBlockers`, `isLive`) and gains `BlockerPicker`
(options, the loops' walk, search keys matched as JavaScript does, the change, the notice's fallback, his picks) and
`Command.linkTasks` (Task 1); `TaskLists` gains the row's `blockedByLabel` and `blockers` and puts `Blocked by…` before
`Repeat…` in the third group (Task 2). The picker's list (`BlockerPickerModel`, `BlockerPickerViewController`) and its
reading through `TasksSheet.blockerPicker` are built and tested without the screen (Task 3) and measured on a year's
workspace with links (Task 4) before the Tasks screen presents it through the presentation helper lifted out of the
repeat editor's code (Task 5). The line becomes a control and opens a line through the tab bar and
`DayViewController.openLine` (Task 6). `TasksList.sourceRect` takes the row's real trailing edge (Task 7). Task 8 sees it
all on the simulator against 3749 with its seed extended and records it; Task 9 is his.

**Tech Stack:** As 1e.3a: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest. UIKit for the picker (a
`UISearchController` and a plain `UICollectionView` list, `native-app.md` §4: SwiftUI's `.searchable` would want a
SwiftUI navigation stack); SwiftUI for the row's `Blocked by` control (inside the row's `UIHostingConfiguration`, as
now). Shell and TypeScript only in Task 8's seed in `native/scripts/ui-test.sh`. No change under `src/`.

**Spec:** `docs/design/native-phase-1.md` §17 (17.1 to 17.17; D36 to D51 and the rulings R1 to R7, delegated by the user
to the controller and standing as designed and revised), with §15 (1e.1) and §16 (1e.2) behind it. This plan holds 1e.3b
only (§17.12's second list). `docs/plan/native-phase-1e1.md`'s, `native-phase-1e2.md`'s and `native-phase-1e3a.md`'s
Global Constraints, Corrections, "Cost, measured" and "Decisions made while building" bind here too. Where any of these
disagrees with the code, the code wins, and this plan says so under Corrections.

**Branch:** this plan was written on `claude/native-1e3b-plan`, cut from `be13d4e7` (main after slice 1e.3a). The slice
is built on a branch cut from main once this plan is merged. One pull request: Tasks 1 to 8 (no web pull request: the
shared cases 1e.3b reads are on main, Questions 1).

**Status (2026-12-07):** Tasks 1 to 8 built; the picker, its notice with `Undo`, the loop's reason, and the `Blocked by`
line as a control seen on the simulator against 3749 by real touches (`RepeatBlockerUITests`), screenshots in
`tests/evidence/native-phase-1e3b/`. At the largest size the Tasks `Blocked by` line was cut to `Blocked b…`; the fix
wave after the whole-branch review makes it wrap there (below). The popover at regular width is not shown. Task 9, on
his data, is not done.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 4 (measurements: its tests are timings and counts of work already built; each bar
  is shown to fail once with its limit turned to 0.001 ms, a change not committed, recorded under "Decisions made while
  building"); Task 5's lift of the presentation helper (code moved, the repeat editor's behaviour unchanged: the existing
  `TasksRepeatTests`, `TasksActionTests` and `TasksListTests` with their counts before and after stand for the red;
  every other test of Task 5 is red first); Task 9 (his checks); and within Task 8 the looks (screenshots a person looks
  at, recorded) and the UI tests (green at once, since Tasks 1 to 7 built what they read: each is seen to fail once
  against the rule it pins turned the other way, a change not committed, as 1e.3a's Task 9). **A red commit that does
  not compile is the accepted form of red in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load. The
  picker's send names the to-do's own page (`sourcePageId`), so a to-do typed in a stored draft is saved before the
  server is asked about it (§17.9); nothing of the save path changes.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names are
  the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never imports
  UIKit. **`BlockerPicker` holds strings, ids, code units and numbers only: nothing of UIKit or SwiftUI**, as
  `TaskLists` and `RepeatEditor`.
- The server stays the authority. **No change under `src/`.** Task 8's seed is a script in `native/scripts/ui-test.sh`
  that talks to a local server.
- **Nothing predicted is stored as the server's** (D36): the picker's change is sent once on its way out and waited
  for, not through the outbox; the row's line and label change with the reading that holds the answer.
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under. The picker is made under the owner shown, and its commit checks that owner before it sends (1e.2's
  prompt).
- **One action at a time, for the whole app (§15.6, D8)**: the picker's change goes through `model.beginAction`.
- **Nothing on a keystroke's path, and nothing per row or per day when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first; a new reading goes through `TodoIndex`, built once per state, off the main actor.
  The main actor never compares workspaces** (1e.1's ruling): an ask is keyed by `ReadAt` (two `Int` values and an
  `[Int]`), today, the screen's `Asked` and the owner. **The picker's options are made off the main actor with the
  reading, one pass over `workspace.tasks` per reading, never per row; a keystroke filters the keys made then, and
  nothing else.** A tap on the `Blocked by` line reads nothing: the row carries where it opens (§17.7).
- **`DayGuests.place` parses the shown page at most once per state, and not at all when there is nothing to place.** No
  task here touches it.
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).** Task 6's jump uses
  the day screen's existing `scroll(toRow:)` and `tint(row:)`, which do.
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** Task 6's jump is `takePendingJump`'s, unchanged.
- **The Tasks screen works its lists (and a sheet's reading) out off the main actor, only while it is on screen.** A
  sheet presented over it (a popover, or a popover adapted to a sheet) does not take it off its window
  (`viewDidDisappear` is not called), so readings go on while the picker is up.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test,
  `ui-test.sh`) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`, the lock being the
  directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (this Mac has no `timeout` command): ten minutes for a suite, **thirty for one
  `ui-test.sh` class alone, sixty for the whole `ui-test.sh` run** (NEW: it takes about 41 minutes with nine ports): a
  failed async XCTest can hang holding the lock. A typing measurement counts only from a run during which no other
  build ran.** The lock's command is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths. **A UI test puts no
  wait, scroll or screenshot before a step that must happen while an alert or a notice shows.**
- **NEW: no seeded UI run starts between local 00:00 and 01:00.** In that hour the simulator's zone data and Node's
  disagree about America/Vancouver (UTC-7 against UTC-8), and a seeded run fails on today's words. A builder who would
  start one then waits for 01:00.
- **NEW: a UI test reads a notice while the sheet is still up when the design allows it, and taps `Undo` at once after
  the sheet goes**: the notice lives 8 seconds and each wait of UI automation costs about one. The picker's notice comes
  only after the sheet goes (it sends on its way out), so its test asserts the notice and taps `Undo` with no other wait,
  scroll or screenshot between `Done` and `Undo`; the screenshot of the notice is taken after `Undone`'s check from a
  second change made for it, or not at all.
- **CI's compiler (Xcode 26.6) rejects a constant named after a function its own initialiser calls inside `#require`
  or `XCTUnwrap` (`let fold = try #require(fold(x))`): name the constant differently.** No local constant in a test is
  named after a helper function the same test or its fixtures call, however it is made (`item`, `look`, `menu`,
  `value`, `picker`, `options`, `change`, `notice`, `blockers`, `links` are fixtures' or types' names in this slice).
  **It also refuses a detached task that takes a value bound by a loop's tuple pattern (`for (name, value) in … {
  Task.detached { use(value) } }`): bind through a function's parameter.**
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`), which count the main actor's time;
  never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to be on screen with a bounded
  predicate expectation; it never reads a frame once right after `waitForExistence`.** The one exception, the suites'
  existing idiom: `turns()` (a 300 ms sleep) asserts an ABSENCE only, and only after a positive wait in the same test.
  **`Task.sleep(for:)` is never used for a wait that may be cancelled**: anything that waits and may be cancelled uses
  `SyncEngine.sleep` (`Task.sleep(nanoseconds:)`), in code and tests.
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives.** Script an answer
  only after every earlier call was sent and answered, or is deliberately held (a tick, a save on leaving Today, a
  save of his words): wait for it in `server.sent` (or `engine.settled()` then `server.sent` empty) before scripting.
  **Fake sleeps and held readings are never numbered by arrival where two can race**: a test waits for one to be asked
  before causing the next.
- **A hosted window on CI does not grow a large title back: a hosted test of the top waits on `isAtLargeTitleTop(_:)`,
  never on an inset or a bar height; the bar's height is read only by a UI test on the simulator.**
- **A hosted test cannot see a tab switch, a presentation or an appearance inside a synchronous `layoutIfNeeded`.** It
  waits turn by turn (`soon`) for the screen's own flag (`reader.inWindow`, `accountResets`, `presentedViewController`,
  the picker's `value`, the day screen's `pendingJump`), forces nothing (no `updatePropertiesIfNeeded()` on the tab bar,
  no `layoutIfNeeded()` inside the wait where the thing waited for is UIKit's to do), asserts in that turn, and is shown
  to bite with the rule turned off (a change not committed, recorded under "Decisions made while building").
- **A count of work proves a cost rule, never a time.** The picker keeps counters (`filters`, `reloads`,
  `reconfigures`) and the tests bound them; the loops' walk keeps `walked` (links visited) and a test bounds it.
- **An alert's or a sheet's action is reached in a hosted test through the shared helper beside `select` in
  `native/Tests/CalendarScreenTests.swift`** (`alertAction(_:on:)`, `chooseInAlert(_:on:)`: it fails on a non-cancel
  action without a handler). `More`'s sheet is read that way. **A test's fixture that closes a window first dismisses
  what is presented** (`TasksScreen.close()` does; a fixture added here does the same).
- **What UIKit does on screen is MEASURED on the simulator before it is fixed.** A cause read off a screenshot is a
  guess. **NEW: a reviewer's or a brief's claim about a frame, a pixel or what VoiceOver reads is measured before it is
  fixed (this plan's own claims included: the anchor's safe-area premise, Task 7; the line's 44-point target, Task 6;
  the element order, Task 6); a builder who measures a premise false stops and reports the numbers**, changing nothing
  that rests on it.
- **NEW: an on-request test that measures an element asserts which element it measured** (its accessibility label or
  trait, or the symbol it draws), so a change of layout that hands it another element fails it rather than passing on
  the wrong one.
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift` (`SeededServer.require`,
  `requireSoon`) and the seed-changed mark (`markSeedChanged(_:page:)`, the page `repeats-seed-changed`), so a restore
  that does not land stops its class even across a test-runner restart. A UI test never types a date word: every
  expected word comes from the server's today (`Wrapper.today()`, `Words`).**
- **A test that flips process-wide or device-wide state runs only on request and puts back what it found**
  (`TasksVoiceOverTests`, `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`).
- **Whatever a task sets on the shared simulator for the whole device (the text size by `xcrun simctl ui <udid>
  content_size`, the appearance, the orientation) is put back (`content_size large`, `appearance light`, portrait) as its
  last step, inside the lock, pass or fail.** A UI test prefers the app's own launch arguments
  (`-UIPreferredContentSizeCategoryName …`) and sets an appearance it needs and puts it back.
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`endTheAppFirstWhenDone`'s pattern). A UI test that
  writes anything leaves the server as it found it and waits for the server to hold it so.**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence.**
- **The typing budget is judged only from a run ALONE inside the lock, twice**; inside a whole `ui-test.sh` run the
  10-line median reads up to 0.4 ms higher on this Mac and has read over its limit with no regression. Task 1 (it
  changes `TodoIndex`) runs it alone, twice, and the Tasks reading once, and writes the medians into "Cost, measured".
  The figures to read them against (1e.3a and main after it): 300 lines 7.96 to 8.65 ms (limit 10.56), 10 lines 3.46 to
  3.96 ms (limit 4.0065); the Tasks reading `Open` 116 to 131 ms, `Upcoming` 153 to 168 ms, the index whole 181 to 192
  ms, reusing 70 to 80 ms.
- **The Native CI job takes 35 to 55 minutes (limit 70) and stops at its first failing step: a head's later steps are
  unseen until the earlier ones pass. A new push cancels the run in progress.** Push a head only when its own suites
  pass locally; do not push twice in a row to see a later step.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **`link-tasks` WRITES on the server: everything in this plan runs against the tests' fake server
  (`TestServer`) and the seeded local servers only (3749 is this slice's; Task 5's look reads 3747 and writes nothing);
  nothing runs against production. The writes on his real workspace are his to make (Task 9).**
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name** (Order and independence).
- **NEW: two tasks built side by side never append to the same place in this plan**: each builder writes its entry
  under its own heading in "Decisions made while building" and "Cost, measured", already present and empty below, and
  nowhere else in this file.
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …`, English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN (pixels with a clip on and off, or ink present), not only frames the code
  computed.**
- "Today" is the app's today (`AppModel.today`, the workspace's zone), never the device's clock. "Now" is the model's
  clock (`AppModel.now()`), which tests set: the command's `at` is `isoTime(model.now())`.
- Every on-screen string is one of §17.14's (1e.3b), verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows; each task adds only its own
  paragraph under the bullet or table row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented. Anything
  at the largest text size, a menu, a sheet, a popover, a search field and anything translucent is judged on the
  simulator's real screen, by the builder AND described plainly**, not on an offscreen render. **The picker's tasks
  (5 and 8) take real-screen screenshots: default and largest size, light and dark, compact width; the popover at
  regular width is NOT shown on this simulator (an iPhone 17 is compact in both orientations) and each says so
  plainly.**
- `SchemaV2` of the local store does not change. Nothing of a list, a reading or the picker is stored.
- **Ids are compared by UTF-16 code units everywhere in this slice** (1e.1's rule; JavaScript's `===`): in the Core
  through `CodeUnitKey` (internal), in the UI through `utf16.elementsEqual` or the Core's answers, never `==` on
  `String` (which compares canonically equivalent strings equal).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints):

- **Fixtures unchanged:** `node scripts/export-core-fixtures.ts --check`, also as CI runs it:
  `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check` (no file under
  `fixtures/` is edited by this slice; run once by Task 1 and by Task 8 as a guard).
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog 30
  minutes); the whole run `"$ROOT/native/scripts/ui-test.sh"` (watchdog 60 minutes).
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests`. **The Tasks reading's measurement:** the app unit test command with
  `-only-testing:DaythreadTests/TypingFeelTests/test_the_tasks_reading_on_a_large_workspace` (not budgeted; read from
  its printed medians). **The picker's measurements (Task 4):** the app unit test command with
  `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` and
  `-only-testing:DaythreadTests/TypingFeelTests/test_the_tasks_reading_with_the_picker_open_on_a_large_workspace`
  `-only-testing:DaythreadTests/TypingFeelTests/test_the_pickers_list_on_a_large_workspace`.
- **VoiceOver's order (on request):** `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1` with the app unit test command and
  `-only-testing:DaythreadTests/TasksVoiceOverTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` (Swift Testing's own line) with no `failed`; for `--check`, exit 0 with no file listed as changed; for
the budget, every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`.

### The strings this slice shows

Each once, with its source (§17.14, 1e.3b). The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Where | Words | Source |
|---|---|---|
| A Tasks row's third group; `More`'s sheet; VoiceOver's custom actions | `Blocked by…`, `Blocked by 2…` | `blockedByLabel`, `blockers.tsx:23` |
| The line's button or pop-up button, and its menu (exist as words) | `Blocked by Buy paint`, `Blocked by 2`; the blockers' titles | `blockedByWords`, `blockers-view.ts:16`; `blockers.tsx:57` |
| The picker's title, its subtitle for a blank title, its bar button | `Blocked by`, `Untitled`, `Done` | `blockers.tsx:76`, `property-editors.tsx:180-183` |
| The picker's field, its label, the empty row (the search bar's Cancel is the system's) | `Search`, `Search Blocked by`, `No options yet` | `property-editors.tsx:444-449` |
| An unavailable row's reason | `Waits on this one`, `Would make a loop through Order tiles (deleted)`, `Would make a loop through a to-do (deleted)` | `loopReason`, `task-links.ts:76-78` |
| The notice after the picker | `Blocked by Buy paint`, `Unblocked`, `2 blockers taken off`, `Blockers changed` | the receipt, `workspace.ts:1101`; else `BlockerPicker.notice` |
| A blocker's line gone by the jump (exists) | `Couldn't find that line` | §14.7 |
| The notice (exist) | `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | §11.5 |
| Kept | every string of 1c's, 1d's, 1d.3a's, 1d.3b's, 1e.1's, 1e.2's and 1e.3a's tables, unchanged | |

## Corrections to the spec made by this plan

- **`Row.spoken` loses `Blocked by` in Task 6, not Task 2** (§17.12's 1e.3b list puts it in task 2). Until Task 6 the
  line is words inside the words' VoiceOver element and `spoken` is the only way VoiceOver reads it; taking it out in
  Task 2 would leave the line unread for four tasks. It goes in the commit that makes the line its own element (the
  brief's rule; 1e.3a did the same for the repeat's name, moved to the mark's task).
- **The menu shows `Blocked by…` from Task 2, before the picker exists (Task 5).** The app draws `TaskLists.menu(of:)`
  in all four ways in, so the item appears the moment the Core holds it, and `RowAction` is matched exhaustively in
  `TasksViewController.choose`. Task 2 adds `case .pickBlockers: sayNotDone()` there, a placeholder Task 5 replaces.
  Between the two commits a choice of `Blocked by…` says `Not done · your text is kept`; nothing is shipped between
  them (one pull request). The alternative, keeping the Core's menu without the item until Task 5, would make Task 2's
  shared cases fail against the fixture's third group.
- **The presentation helper `TasksViewController.presentSheet(_:for:)` was never built** (§17.9 names it as 1e.3a's;
  1e.3a presented the editor inline in `presentRepeatEditor(for:)`, `TasksViewController+Repeat.swift`). Task 5 lifts
  it, the editor's behaviour unchanged, and presents both sheets through it.
- **`TasksSheetReading.of` takes no workspace as built** (`of(_:index:today:weekStartsOnMonday:)`); §17.8's
  `BlockerPicker.of(taskId:in:index:)` needs one (the options are one pass over `workspace.tasks`; `deletedTasks` is in
  `workspace.rest`). Task 3 adds `workspace:`; `readReading` already has `from.workspace`.
- **`TaskLists.Blocker` carries the line whole** (`line: Line?`, `Line { pageId, blockId, day: LocalDate? }`) and derives
  `opens` from it; §17.8 names only `opens: (day, blockId)?`. The shared case `tasks/lists.json` gives `line: { pageId,
  lineId } | null` for every blocker, a document page's included, and Task 2 pins the rows to it; `opens` alone could
  not be compared to a line on `errands`.
- **The anchor formula of §17.7 may count the safe area twice.** A list cell's `directionalLayoutMargins` include the
  safe area where `insetsLayoutMarginsFromSafeArea` is true (UIKit's default for a cell), and `sourceRect` already
  subtracts `cell.directionalLayoutMargins.trailing` (`TasksList.swift:296`), not the list's width alone as §17.7 says.
  Task 7 measures first which of the cell's, the content view's and the list's insets hold the safe area, and where
  `⋯`'s ink stands, with a trailing safe-area inset; if the rect already stands on `⋯` the premise is false and the
  builder stops and reports the numbers (Global Constraints).
- **§17.7's `openLine` says the jump "survives" while the day screen is away; `takePendingJump` takes or drops it at any
  draw.** If the day screen draws while it is not in a window (an `updateProperties` from a model change while Tasks
  shows), the jump would be taken against a list not laid out, or dropped. Task 6 measures whether such a draw happens
  (a counter of `showDay` calls while `view.window == nil`); if it does, `takePendingJump` keeps the jump while the view
  has no window; if it never does, no guard is added and the measurement is recorded.
- **The line's 44-point target and "its words and place unchanged" (§17.4, §17.10) cannot both hold by the line's own
  frame**: the footnote line is about 18 points tall, 2 under the words and 9 over the row's bottom. Task 6 keeps the
  place drawn and grows the target only (an inner padding and content shape, a negative outer padding), so the target
  overlaps the words' last line above and the row's padding below; it measures on the real screen that nothing drawn
  moved (Questions 7).
- **§17.6's "Lowercasing is Swift's `lowercased()`" and §17.13's line on it stand overruled** (1e.3a's review): the keys
  are JavaScript's (`trim()` over its white-space set, `toLocaleLowerCase()`, compared by UTF-16 code units). Swift's
  `lowercased()` is used for the case mapping and checked against JavaScript's where they may differ: the dotted
  capital `İ` (the shared cases) and the final sigma (`Σ` at a word's end lowers to `ς` in JavaScript, Task 1's test);
  where Swift answers otherwise, the Core applies JavaScript's rule itself (Questions 3).
- **`presentRepeatEditor` has no off-window guard** (1e.3a's leftover). The helper Task 5 lifts presents nothing while
  the screen is not in its window, for both sheets; for the editor this changes nothing reachable (no path chooses an
  item off the window), and a test pins it for both.
- **The `offers` guard matches `.editRepeat` on its action alone (R6); `.pickBlockers` joins it** (Task 5), so `Blocked by
  2…` chosen from a menu opened when it read `Blocked by…` is taken.
- **`DayScreenFixtures.changes(from:to:pages:tasks:undo:todoRepeats:)` writes no links, and
  `TasksFixtures.workspace(changing:grandchild:)` only its one link (`paint` blocked by `buy`).** Task 5 adds `links:` to
  the first (a reading after a `link-tasks` answer) and Task 2 a `links:` parameter to the second (the default is the
  one link, so every existing test reads the same world).
- **His picks are kept as his ticks and unticks, apart from the links** (`BlockerPicker.Picks`), where the web keeps one
  `picked` list made from `linked` when it opens: a blocker linked on another device while the picker is open is not
  taken off by its commit here, and is there (Questions 5).

## Questions the plan raised (decided; the controller may overrule any)

1. **No web pull request.** The shared cases on main (`blockers/picker.json` 13, `search.json` 14, `change.json` 7,
   `blockers/actions/` 7, `tasks/lists.json`'s `blockedByLabel` and `blockers`) hold every rule 1e.3b's Core reads. The
   cases they lack (a to-do gone; a loop through an id in neither list; which of two paths names the deleted to-do; a
   cycle away from the to-do; the final sigma; `linkedBlockers` with a link to a done blocker and a link whose blocked
   to-do is not live; `todoLine`'s `sourcePageId` preference) are Core tests on `TestWorkspace` with the web's answer
   worked out from `task-links.ts` and `todos-source.ts` in the test's comment. *Alternative:* a web pull request adding
   them as shared cases. *Cost if wrong:* a Core test whose expected value misreads the web passes while the app
   differs; each is small and cites the line it follows.
2. **`TodoIndex` keeps every link that reads, unknown ids included** (`(blocked, blocker)` pairs, in link order, plus a
   map by blocked id), built in `readBlockers`' loop, which no longer returns early for a to-do not live. The loops'
   walk needs a deleted to-do's links (`loopThrough` counts every link), so they cannot be dropped at read.
   *Alternative:* the picker reads `workspace.rest["links"]` itself. *Cost if wrong:* a second parse of up to 5,000
   links per reading with the picker open (under 1 ms), and two readings of one rule.
3. **The search keys are JavaScript's**: `JavaScriptSpace.trimmed`, then `lowercased()`, as `[UInt16]`; matching is a
   code-unit substring search. A final sigma (`Σ` before a non-letter or the end, after a cased letter) is lowered to
   `ς` as JavaScript's `toLowerCase` does if Swift's `lowercased()` gives `σ` (Task 1 measures it). *Alternative:*
   Swift's answer, recorded as a difference. *Cost if wrong:* a Greek title in capitals would not match a query typed
   with `ς`, or would where the web does not.
4. **The picker lists the first of two to-dos of one id**, as §17.6 and `picker.json`'s `app` say; `linked` and the
   change compare by code units.
5. **His picks are `Picks { ticked, unticked }`**, applied to the latest reading's `linked` (`picked(linked:)` = the
   linked not unticked, then the ticked not linked). §17.6 says "the picked set is kept by id … `linked` is the latest
   reading's"; this reads it so that only what he touched changes. *Alternative:* the web's one list, made from the
   first reading's `linked`. *Cost if wrong:* the app keeps a link added elsewhere while it was open, which the web
   would take off on its commit; the web's way silently removes a link he never saw, so this plan prefers the app's.
6. **The picker's model is a plain `@MainActor final class`, not `@Observable`**: the view controller redraws through
   the model's answers (`Redraw`: reload, reconfigure ids, nothing), which carry the counters the tests bound.
   *Alternative:* `@Observable` with `updateProperties`. *Cost if wrong:* a pattern unlike the editor's model; none to a
   person.
7. **The `Blocked by` line's target is at least 44 points tall without moving anything drawn** (Corrections): its
   footnote text stays where it is, the target grows over the words' last line and the row's lower padding. A tap on
   the words' last line near the line opens the line; the words take no tap today (`allowsSelection = false`, the
   circle and `⋯` are apart). *Alternative:* the line's own 18 points (under the 44 §17.10 asks), or a row taller by
   26 points with a line (a layout the web does not have). *Cost if wrong:* a stray tap opens a blocker's line, undone
   by Back to Tasks.
8. **At the accessibility sizes the line stands under the words and above the tag's line** (the tag, then the repeat
   mark), as the web's phone layout holds `.blocked-mark` inside `.task-title` before the tag and the repeat after it
   (`styles.css`, the phone rules). Below them, unchanged: under the words. *Alternative:* after the tag's line.
   *Cost if wrong:* one `VStack` order.
9. **VoiceOver's order is set by sort priority**: the circle 3, the words 2, the line 1 (it stands under the words),
   the repeat mark 0, `⋯` -1 (as built; the fix wave's correction of the 0, 0, -0.5, -1 first written here). Below the accessibility sizes the mark stands beside `⋯` on the
   first line, above the line, and would come before it by place. Measured by the on-request test first.
10. **A blocker that cannot open, in the menu of several, is a disabled item** with its title (§17.4); a single such
    blocker leaves the line as words (static text). A kept empty line (D23) is no control.
11. **The tap on the line is not gated** (§17.7: not an action), and is not disabled while an action is out or the row
    is held (§17.4). It goes through `TasksList.onOpenLine`, not `perform`, since it is no `RowAction`.
12. **`openLine` takes the jump at the first draw after the Today tab appears, never at once** (R4), with
    `DayViewController.openLine(_:on:)` as §17.7 writes it; `openEvent` is not changed.
13. **The picker's keyboard**: at compact width the field is not focused when it opens, nothing offered included
    (§17.6); at regular width the field is focused when it has appeared (`viewDidAppear`, `searchController.isActive =
    true` then the search bar's `becomeFirstResponder()`). Not provable here at regular width on the simulator's
    screen; a hosted test sets the horizontal size class.
14. **A reading of the picker with the same option ids in the same order and the same matches reconfigures only the
    visible rows whose words, reason or check changed; anything else reloads** (`reloadData`, the offset clamped). The
    bar for the first is 16 ms (§17.8).
15. **The text the search controller hands back equal to the query shown filters nothing** (`updateSearchResults` runs on
    focus and on Cancel with the text unchanged; the 1e.3a lesson that a control hands back its shown value). The
    search bar's Cancel clears the query to empty, which is a change and filters (to every option).
16. **The picker at the accessibility sizes starts at the large detent**, as the editor does (1e.3a Questions 12).
17. **The commit's notice**: the receipt's `message`; for an `already-applied` answer (no receipt)
    `BlockerPicker.notice(_:addedTitle:)`, the server's rule from the change sent (the title of the one added, trimmed,
    from the reading the picker shows).
18. **The gate refusing the commit** (a race no path reaches, §17.6) says `Not done · your text is kept`; no change sends
    nothing and says nothing.
19. **The off-window guard of the presentation helper applies to both sheets** (Corrections).
20. **Task 5's look reads 3747 (the Tasks server) and writes nothing**: it opens the picker and closes it with nothing
    changed. The writing checks are Task 8's on 3749.

## Review Focus

The five ways this slice is most likely to go wrong for a person first, which §17 implies and no other test would
exercise, each pinned by a test in the task that owns the code:

1. **A reading lands while he types in the search** (another device renames a to-do, or his own earlier change
   arrives): the query's filter is applied to the new options, the field's text and focus are untouched, the offset is
   clamped, his picks are kept. Pinned in Task 3 by
   `a_reading_applied_mid_search_keeps_the_query_its_text_and_focus_and_clamps_the_offset`.
2. **Two ways out at once send twice, or a dismissal from code sends at all**: `Done` followed by UIKit's own
   `presentationControllerDidDismiss` (a swipe begun as he tapped), and an account change while the picker is up. Pinned
   in Task 5 by `done_then_a_late_dismissal_sends_one_link_tasks` and
   `an_account_change_dismisses_the_picker_and_hands_nothing`.
3. **The loops' walk differs from the web's on a shape the shared cases do not hold**: a cycle that does not reach the
   to-do (the walk must end), two paths of which the breadth-first one by link order names the deleted to-do, a path
   through an id in neither list. Pinned in Task 1 by `a_cycle_away_from_the_to_do_ends_the_walk`,
   `the_first_breadth_first_path_names_the_deleted_to_do` and `an_id_in_neither_list_is_passed_over`, each against
   `loopReason` as `task-links.ts:62-79` reads.
4. **A blocker linked elsewhere while the picker is open is taken off by his commit** (the web's way). Pinned in Task 3
   by `a_link_made_elsewhere_while_it_is_open_is_kept` (the model's change after a second reading).
5. **Ids or titles that differ only in their Unicode form**: two ids canonically equal but not code-unit equal must be
   two to-dos in `change`, `Picks` and the options; a final sigma must key as JavaScript's. Pinned in Task 1 by
   `ids_are_compared_by_code_units` and `a_final_sigma_keys_as_javascript_does`.

## Tasks

### Task 1: Core: the links in `TodoIndex`, `BlockerPicker`, `Command.linkTasks`; the typing budget run

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/TodoIndex.swift` (`readBlockers` keeps the links;
  `linkedBlockers(of:)`, `isLive(_:)`, an internal `links`)
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/BlockerPicker.swift`
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/Command.swift` (`linkTasks`)
- Create: `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/BlockerPickerTests.swift`,
  `BlockerSearchTests.swift`, `BlockerActionTests.swift`, `TodoIndexLinkTests.swift`
- Modify: `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/Fixtures.swift` (`blockerActionNames()`,
  `blockerActionCase(_:)`, as `repeatActionNames()` and `repeatActionCase`)

**Interfaces:**
- Consumes: `TodoIndex` (`tasksById`, `rowsByTask`, `task(_:)`, `blockers(of:)`), `CodeUnitKey`, `JavaScriptSpace`
  (`trimmed`, `contains`), `Workspace.rest`, `TodoTask`, `JSONValue`, `Command`'s private `isoTime`.
- Produces:
  ```swift
  // TodoIndex
  public func linkedBlockers(of taskId: String) -> [String]   // link order; blockers that are to-dos of the workspace
  public func isLive(_ taskId: String) -> Bool                 // rowsByTask holds it (liveTaskIds)
  var links: [(blocked: String, blocker: String)] { get }      // internal: every link that reads, in link order

  public enum BlockerPicker {
    public struct Option: Hashable, Sendable {
      public let taskId: String
      public let words: String          // the title as stored
      public let key: [UInt16]          // BlockerPicker.key(words)
      public let why: String?           // nil: offered; else the reason it would close a loop
    }
    public struct Value: Hashable, Sendable {
      public let taskId: String
      public let words: String          // the to-do's title as stored
      public let title: String          // the subtitle: words, or "Untitled" when blank after trim
      public let label: String          // "Blocked by…" / "Blocked by 2…"
      public let linked: [String]       // linkedBlockers(of:)
      public let options: [Option]
      public static func of(taskId: String, in workspace: Workspace, index: TodoIndex) -> Value?
      public func sameOptionIds(as other: Value) -> Bool   // ids equal in order, by code units
    }
    public struct Change: Hashable, Sendable { public let add: [String]; public let remove: [String] }
    public struct Picks: Hashable, Sendable {
      public init()
      public func picked(linked: [String]) -> [String]
      public func isPicked(_ taskId: String, linked: [String]) -> Bool
      public mutating func toggle(_ taskId: String, linked: [String])
      public func change(linked: [String]) -> Change?
    }
    public static func label(linkedCount: Int) -> String
    public static func key(_ name: String) -> [UInt16]
    public static func matching(_ keys: [[UInt16]], query: String) -> [Int]   // indices, in order
    public static func change(linked: [String], picked: [String]) -> Change?  // nil when both are empty
    public static func notice(_ change: Change, addedTitle: String?) -> String
    public static let title = "Blocked by", untitled = "Untitled", done = "Done", search = "Search",
      searchLabel = "Search Blocked by", noOptions = "No options yet", waitsOnThisOne = "Waits on this one"
    static func of(taskId: String, in workspace: Workspace, index: TodoIndex, walked: inout Int) -> Value?
    // internal: `Value.of` calls it; `walked` counts the links both walks visit (tests)
  }

  // Command
  public static func linkTasks(taskId: String, add: [String], remove: [String], at: Date) -> JSONValue
  // { type: "link-tasks", taskId, add, remove, at } in that order, `at` as isoTime
  ```
  `walked` is a per-call count, not shared state (no global mutable state under Swift 6).

**Rules (the code step):**
- `readBlockers`: for each element of `workspace.rest["links"]` (an array; absent or empty: nothing) read `blockedId` and
  `blockerId` as strings, else skip it; append `(blocked, blocker)` to `links` and the blocker id to
  `linksByBlocked[CodeUnitKey(blocked)]`; then, as now, the in-force test against the `live` map (the later to-do of an
  id winning, as `blockedNow`) appends to `blockersByTask`. `blockers(of:)` answers exactly as before.
- `linkedBlockers(of:)`: `linksByBlocked[key]` filtered to ids `tasksById` holds (the web's `ws.tasks.find`), in link
  order, one entry per link (a link repeated counts twice, as the web's `blockersOf.map`).
- `Value.of`: nil when `index.task(taskId)` is nil. `linked = index.linkedBlockers(of:)`. Options: one pass over
  `workspace.tasks` in order, the first of each id only (a `Set<CodeUnitKey>` of ids seen), leaving out `taskId` itself,
  a title blank after `JavaScriptSpace.trimmed`, and a to-do neither `isLive` nor in `linked`. `why`: nil for a linked
  one (the web's `loopsFor` skips linked ones); otherwise, for the ids the reverse walk reached, `loopReason`'s words.
  The reverse walk: a map by blocker (`blocker -> [blocked]`, link order) made once from `index.links`, then a
  breadth-first walk from `taskId` along it, `visited` keyed by `CodeUnitKey`; every to-do reached waits on `taskId`.
  For each reached option, `loopReason`'s own walk: breadth first from the option's id along `blocked -> [blocker]`
  (link order) to `taskId`, the path rebuilt from the `from` map; the first id on the path that is not a to-do of the
  workspace and is in `workspace.rest["deletedTasks"]` (by `id`, first of an id) gives `Would make a loop through
  \(title trimmed, or "a to-do") (deleted)`; none, `Waits on this one`; an id in neither list is passed over.
  `walked` counts links visited by both walks.
- `key`: `Array(JavaScriptSpace.trimmed(name).lowercased().utf16)`, with the final-sigma rule applied if the test shows
  Swift's `lowercased()` does not (Questions 3). `matching`: an empty key of the query gives every index; otherwise the
  indices whose key contains the query's key as a contiguous code-unit run.
- `change(linked:picked:)`: `add` the picked not in linked (picked order), `remove` the linked not in picked (link
  order), by code units; nil when both are empty.
- `Picks.toggle`: if `isPicked`: remove from `ticked` if there, else insert into `unticked`; if not: remove from
  `unticked` if there, else append to `ticked`. `picked(linked:)` = `linked` less `unticked`, then `ticked` less
  `linked`. `change(linked:)` = `change(linked:picked: picked(linked:))`.
- `notice`: one added and none removed with a non-blank trimmed title: `Blocked by \(trimmed)`; none added: one removed
  `Unblocked`, else `\(remove.count) blockers taken off`; otherwise `Blockers changed` (`workspace.ts:1101`).
- `label`: `Blocked by…` for 0, else `Blocked by \(n)…`.

**Tests** (Swift Testing; each red first by naming what does not exist):
- `BlockerPickerTests.the_picker_has_thirteen_shared_cases`: `picker.json` holds 13 cases.
- `BlockerPickerTests.the_picker_reads_every_shared_case` (arguments: the 13 names): `Value.of(taskId:in:index:)` gives
  the case's `title`, `label`, `linked`, and `options` mapped to `(taskId, words, why)` equal to the case's `app` when
  present, else `options` (`two-to-dos-of-one-id` lists the first only).
- `BlockerPickerTests.a_to_do_gone_has_no_picker`: an id no to-do has: nil.
- `BlockerPickerTests.a_cycle_away_from_the_to_do_ends_the_walk`: `TestWorkspace` with `a`, `b`, `c`, `t`; links `a`
  blocked by `b`, `b` by `c`, `c` by `a`; the picker of `t`: every option's `why` nil, and `walked` at most the number
  of links times two.
- `BlockerPickerTests.the_first_breadth_first_path_names_the_deleted_to_do`: to-dos `t`, `x`; a deleted `g` titled
  ` Grout ` in `deletedTasks`; links `x` blocked by `t` (first) and `x` blocked by `g`, `g` blocked by `t`: `x`'s why is
  `Waits on this one` (the one-step path comes first); with the two links' order swapped and the direct link removed:
  `Would make a loop through Grout (deleted)`.
- `BlockerPickerTests.an_id_in_neither_list_is_passed_over`: `x` blocked by `ghost` (in neither list), `ghost` blocked by
  `t`: `x`'s why `Waits on this one`.
- `BlockerPickerTests.a_blank_deleted_title_reads_a_to_do`: as the case `a-loop-through-a-deleted-to-do-with-a-blank-title`
  but built here with a title of three spaces: `Would make a loop through a to-do (deleted)`.
- `BlockerPickerTests.ids_are_compared_by_code_units`: two ids canonically equal but not code-unit equal (`é` as U+00E9, and as U+0065 U+0301, written in the Swift
  source) are two to-dos: both offered; `change(linked:picked:)` with one linked and the other picked adds one and
  removes one; `Picks` toggling one leaves the other unpicked.
- `BlockerPickerTests.picks_keep_his_ticks_apart_from_the_links`: linked `["a"]`; toggle `b`: picked `["a", "b"]`;
  toggle `a`: picked `["b"]`, change add `["b"]` remove `["a"]`; then linked becomes `["a", "c"]`: picked `["c", "b"]`,
  change add `["b"]` remove `["a"]`; toggle `b` and `a` again: change nil.
- `BlockerSearchTests.search_has_fourteen_shared_cases` and `search_matches_every_shared_case` (14): `matching(names.map
  (key), query:)` mapped to names equals `matches`.
- `BlockerSearchTests.a_final_sigma_keys_as_javascript_does`: `key("ΟΔΟΣ") == Array("οδος".utf16)`, `key("ΟΔΟΣ ΚΑΙ")
  == Array("οδος και".utf16)`, `key("Σ") == Array("σ".utf16)` (a lone capital sigma is not final in JavaScript's rule).
  The builder states in "Decisions made while building" what Swift's `lowercased()` answered before any rule was added.
- `BlockerSearchTests.change_reads_every_shared_case` (7, `change.json`): `add` and `remove` equal; nil when both empty.
- `BlockerActionTests.the_blocker_actions_have_seven_cases`.
- `BlockerActionTests.link_tasks_is_the_web_action_of_every_shared_case` (7): `Command.linkTasks(taskId:add:remove:at:)`
  from the case's `taskId`, the action's `add` and `remove`, and `at` parsed from `2026-11-26T18:04:05.123Z`, encoded
  as `RepeatActionTests` encodes, equals the case's `action` text byte for byte.
- `BlockerActionTests.the_notice_is_the_receipts_for_every_accepted_case`: for each case with a `receipt`,
  `notice(Change(add:remove:), addedTitle:)` (the title of the one added from `before`'s tasks) equals its `message`
  (`Blocked by Buy paint`, `Unblocked`, `2 blockers taken off`, `Blockers changed`, `Unblocked`).
- `TodoIndexLinkTests.linked_blockers_are_every_link_to_a_to_do_in_link_order`: `t` blocked by `done1` (done), `gone`
  (no to-do), `live2`; `linkedBlockers(of: "t") == ["done1", "live2"]`; `blockers(of: "t")` is `[live2]` alone.
- `TodoIndexLinkTests.a_link_whose_to_do_is_not_live_is_still_linked`: `t` on no live page, blocked by `b`:
  `linkedBlockers(of: "t") == ["b"]`, `isLive("t") == false`, `isLive("b") == true`, `blockers(of: "t")` empty.
- The existing `BlockerTests` (9 cases) and every `TodoIndex*Tests` pass unchanged, their counts recorded.

**Verification:** Core `swift test` (pass line, no `failed`); the fixtures `--check` twice (exit 0, nothing changed);
inside the lock, ALONE: the typing budget twice and the Tasks reading once (app unit test commands above), every
median under its limit; medians written under "Cost, measured", Task 1. App unit tests `-only-testing:DaythreadTests`
once (it compiles against the Core): `** TEST SUCCEEDED **`.

**Commits:** `test(native): the links in the index, the blocker picker's rules and link-tasks (red)`, then
`feat(native): the links in the index, BlockerPicker and Command.linkTasks`.

### Task 2: Core: a Tasks row's `blockedByLabel` and `blockers`, `Blocked by…` before `Repeat…`, `RowAction.pickBlockers`

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskLists.swift` (`Blocker`, `Row.blockedByLabel`,
  `Row.blockers`, `menu(of:)`)
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/RowMenu.swift` (`RowAction.pickBlockers`)
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/Command.swift` (`forRow`: nil),
  `RowNotice.swift` (`""`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Actions.swift` (`case .pickBlockers:
  sayNotDone()`, the placeholder; Corrections)
- Modify tests: `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/TaskListsTests.swift`; the app tests that read
  the menu exactly: `native/Tests/TasksListTests.swift` (`the_context_menu_holds_repeat_in_its_third_group`,
  `the_context_menu_holds_the_menus_groups`), `native/Tests/TasksActionTests.swift` (`More`'s titles, about lines 986 and
  1071), `native/Tests/TasksVoiceOverTests.swift` (the custom actions' strings, line 75 and the `bins` case);
  `native/Tests/TasksFixtures.swift` (`workspace(changing:grandchild:links:)`, default the one link)

**Interfaces:**
- Consumes: Task 1's `linkedBlockers(of:)`, `BlockerPicker.label(linkedCount:)`; `TodoIndex.blockers(of:)`, `task(_:)`,
  `rows(of:)` (`TaskRow { pageId, day, blockId, role }`).
- Produces:
  ```swift
  public struct Blocker: Hashable, Sendable {       // TaskLists.Blocker
    public struct Line: Hashable, Sendable { public let pageId: String; public let blockId: String; public let day: LocalDate? }
    public let taskId: String
    public let words: String
    public let line: Line?                          // todoLine; nil: no row on a live page
    public var opens: (day: LocalDate, blockId: String)? { get }   // line.day set: a live day page
  }
  // TaskLists.Row gains
  public let blockedByLabel: String                 // "Blocked by…" / "Blocked by 2…"
  public let blockers: [Blocker]                    // in force, link order (index.blockers(of:))
  // RowAction gains
  case pickBlockers
  ```
  `menu(of:)`: the keyed menu, then the third group, untitled: `Blocked by…` (`row.blockedByLabel`, `.pickBlockers`)
  always, then `Repeat…` when `row.repeatLabel` is set; `more` = keyed `more` + the same items; `swipe` unchanged.

**Rules:**
- `line` is `todoLine`: the blocker's row on `index.task(id)?.sourcePageId`'s page, else its first row (`index.rows(of:)`
  is in page order, then document order: the builder checks it in `TodoIndex` and states it); `day` is that row's `day`.
- `blockedBy` (the words) stays as built; `spoken` is NOT changed here (Task 6).
- `TaskRowLook.repeatItem(of:)` keeps searching the last group: the third group is still last and still holds
  `Repeat…`, now after `Blocked by…`; `every_row_that_draws_its_mark_offers_the_item_it_chooses`
  (`TaskRowLookTests`) is the guard and passes unchanged.

**Tests** (red first):
- `TaskListsTests.rows_read_blocked_by_and_its_blockers_of_every_shared_case` (the 13 cases of `tasks/lists.json`, by
  key): each row's `blockedByLabel` and `blockers` mapped to `(taskId, words, line?.pageId, line?.blockId)` equal the
  case's `blockedByLabel` and `blockers` (`pageId`, `lineId`; null as nil).
- `TaskListsTests.the_third_group_holds_blocked_by_then_repeat`: the case `the-third-group`'s `hs`: the last group's
  titles are `[hs.blockedByLabel, hs.repeatLabel]` (the second only when present) and `more`'s last items are `Pick
  date…` then the same titles; the actions `.pickBlockers`, `.editRepeat`.
- `TaskListsTests.a_blank_title_offers_blocked_by_alone`: a row with no `repeatLabel`: the third group is `[Blocked by…]`.
- `TaskListsTests.a_blocker_on_a_document_page_does_not_open`: in `the-third-group`, the blocker on `errands`:
  `opens == nil`, `line?.pageId == "errands"`; the one on `day:2026-11-26`: `opens?.day == 2026-11-26`.
- `TaskListsTests.a_done_blocker_counts_but_draws_no_line`: `TestWorkspace`, `t` blocked by a done `b`:
  `blockedByLabel == "Blocked by 1…"`, `blockers` empty, `blockedBy == nil`.
- `TaskListsTests.a_blockers_own_page_wins_for_its_line`: `b` with rows on yesterday's and today's pages and
  `sourcePageId` today's: its line is today's.
- `RowCommandTests` / `RowNoticeTests`: `forRow(.pickBlockers, …) == nil`, the notice `""`.
- App tests, their expectations updated: the context menu's third group `["Blocked by…", "Repeat…"]` (for `pack`),
  `More`'s titles end `…, "Pick date…", "Blocked by…", "Repeat…"`, VoiceOver's strings gain `;Blocked by…` before
  `;Repeat…` (and `Blocked by 1…` where the fixture links one: `paint`'s `Blocked by 1…`).
  `TasksActionTests.blocked_by_says_not_done_until_the_picker_exists` is NOT written (a placeholder is not pinned).

**Verification:** Core `swift test`; app unit tests `TasksListTests`, `TasksActionTests`, `TaskRowLookTests`,
`TasksScreenTests`, then `-only-testing:DaythreadTests`; the on-request VoiceOver run; Mac Catalyst build.

**Commits:** `test(native): a Tasks row's Blocked by… and its blockers (red)`, then
`feat(native): a Tasks row's blockedByLabel and blockers, Blocked by… in the third group`.

### Task 3: UI: the picker's list and search, and its reading through `TasksSheet.blockerPicker`

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/BlockerPickerModel.swift`,
  `BlockerPickerViewController.swift`
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksReading.swift` (`TasksSheet.blockerPicker(taskId:)`,
  `TasksSheetReading.blockerPicker(BlockerPicker.Value?)`, `of(_:workspace:index:today:weekStartsOnMonday:)`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController.swift` (`readReading` passes
  `from.workspace`; `sheetApplied` and `moved` ignore the picker's case until Task 5: a `switch` with `.blockerPicker:
  break`)
- Create: `native/Tests/BlockerPickerListTests.swift`
- Modify: `native/Tests/TypingFeelTests.swift` (the `linked:` variant of the Tasks fixture, and its shape test)

**Interfaces:**
- Consumes: Task 1's `BlockerPicker` (`Value`, `Option`, `Picks`, `matching`, strings).
- Produces:
  ```swift
  @MainActor final class BlockerPickerModel {
    enum Redraw: Equatable { case nothing, reload, reconfigure([String]) }   // ids of rows to reconfigure
    let taskId: String
    let owner: String
    private(set) var value: BlockerPicker.Value?       // nil until the first reading
    private(set) var picks: BlockerPicker.Picks
    private(set) var query: String
    private(set) var matches: [Int]                     // indices into value.options
    private(set) var filters: Int, reloads: Int, reconfigures: Int   // counters (tests)
    init(taskId: String, owner: String)
    func show(_ value: BlockerPicker.Value) -> Redraw
    func search(_ text: String) -> Redraw               // .nothing when text == query
    func tap(_ row: Int) -> Redraw                      // row in matches; an unavailable one: .nothing
    func isPicked(_ option: BlockerPicker.Option) -> Bool
    var change: BlockerPicker.Change? { get }           // nil without a value
  }
  final class BlockerPickerViewController: UIViewController, UISearchResultsUpdating, UICollectionViewDataSource,
    UICollectionViewDelegate {
    init(model: BlockerPickerModel, subtitle: String)
    var onDone: (() -> Void)?
    func show(_ value: BlockerPicker.Value)             // a reading: model.show, then the redraw
    let list: UICollectionView                          // tests
    static let popoverSize = CGSize(width: 320, height: 480)
  }
  ```
- `title` `BlockerPicker.title`; `navigationItem.subtitle` the subtitle; a plain `Done` bar button (D38, as the
  editor's); `navigationItem.searchController` with `preferredSearchBarPlacement = .stacked`,
  `hidesSearchBarWhenScrolling = false`, `obscuresBackgroundDuringPresentation = false`,
  `hidesNavigationBarDuringPresentation = false`, placeholder `Search`, the search text field's accessibility label
  `Search Blocked by`; `preferredContentSize = popoverSize`.
- The list: `UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))`, the data source `self`
  (non-diffable), one section of `model.matches.count` items; a cell `UICollectionViewListCell` with
  `UIListContentConfiguration.valueCell()`: text the option's words, secondary text its `why`; picked: the checkmark
  accessory and `accessibilityTraits` with `.selected`; unavailable: text and secondary in `.tertiaryLabel`,
  `collectionView(_:shouldHighlightItemAt:)` and `shouldSelectItemAt` false. A tap (`didSelectItemAt`) calls
  `model.tap` and deselects at once. With a value whose options are empty and an empty query:
  `contentUnavailableConfiguration = .empty()` with secondary text `No options yet`; otherwise nil (a query with no
  match: an empty list).
- `Redraw`: `.reload` calls `reloadData()` and clamps the content offset to the new content height
  (`max(0, min(offset.y, contentSize.height + adjustedContentInset.bottom - bounds.height))` after `layoutIfNeeded`);
  `.reconfigure(ids)` reconfigures the visible index paths of those ids only.
- `show(_:)` rule (Questions 14): matches recomputed for the current query; if the option ids are the same in order
  (`sameOptionIds`) and the matches are the same, `.reconfigure` the ids whose words, `why` or picked state differ;
  else `.reload`.
- `TasksSheetReading.of(.blockerPicker(taskId), workspace:index:…)` = `.blockerPicker(BlockerPicker.Value.of(taskId:in:
  index:))`, off the main actor in `readReading`.
- The keyboard (Questions 13): at compact width nothing focuses the field; at regular width `viewDidAppear` makes the
  search controller active and its bar first responder.
- The `linked:` variant (`largeWorkspace(tasks: true, linked: true)`): the to-dos `tasks[1_210 ..< 1_810]` (plain open
  past to-dos) in 60 chains of ten, chain `c` = `tasks[1_210 + 10c ..< 1_220 + 10c]`; in each chain member `i` is
  blocked by member `i + 1` (9 links); chain 0's member 9 is blocked by `todo-1`; chain 1's member 9 is blocked by
  `tiles-gone`; for `c >= 2` member 0 is blocked by `tasks[1_810 + c]` (60 chains, 600 links); then `tiles-gone`
  blocked by `todo-1` and `tiles-gone` blocked by chain 1's member 0 (the cycle through a deleted to-do): 602 links in
  `rest["links"]`, link order as listed; `rest["deletedTasks"]` holds `tiles-gone` titled `Order tiles`.

**Tests** (hosted, `BlockerPickerListTests`, a phone-wide test window, the controller in a navigation controller; red
first by naming the new types):
- `the_title_subtitle_and_search_field_are_set`: title `Blocked by`, subtitle `Fix the bike`, and `Untitled` for a
  blank-titled to-do; the search controller's four flags and placement as above; placeholder `Search`; the field's
  label `Search Blocked by`; the bar button's title `Done` and not `.done` style.
- `it_opens_empty_then_lists_every_option_in_order` (the Tasks fixture, the picker of `bike`, with `links:` `bike`
  blocked by `pack`, and `read` blocked by `bike`): before `show`, zero items and no unavailable configuration; after,
  the items' texts in the workspace's order, without `bike` itself; `pack` checked with `.selected`; `read` in the
  tertiary colour with secondary text `Waits on this one`, not selectable.
- `nothing_offered_says_no_options_yet`: a workspace with one to-do: `No options yet`; with a query `zz` on the Tasks
  fixture: zero items and no unavailable configuration.
- `a_tap_toggles_and_an_unavailable_row_does_nothing`: tap `bank`: checked, `change` add `["bank"]`; tap `read`
  (unavailable): nothing; tap `bank` again: unchecked, `change == nil` (Questions 15's lesson: a value chosen again
  sends nothing).
- `a_keystroke_filters_and_reloads_once`: `search("pa")`: `filters` +1, `reloads` +1, the items `Pack the bag`, `Paint the fence`, `Buy paint` (the
  fixture's titles holding `pa`, in its order).
- `the_query_shown_handed_again_filters_nothing`: `updateSearchResults(for:)` with the text already shown: `filters`
  and `reloads` unchanged.
- `a_reading_with_one_title_changed_reconfigures_the_visible_row_only`: a second `show` with `pack` renamed `Pack the
  bags`: `reloads` unchanged, `reconfigures` +1 with `["pack"]`.
- `a_reading_applied_mid_search_keeps_the_query_its_text_and_focus_and_clamps_the_offset` (Review Focus 1): query
  `o`, the field first responder, scrolled to the end; a reading with half the options gone: the field's text `o`,
  still first responder, `model.query == "o"`, the matches the new options' holding `o`, the offset clamped (at most
  the new maximum), picks kept.
- `a_link_made_elsewhere_while_it_is_open_is_kept` (Review Focus 4): `show` with `linked` `["pack"]`, tap `bank`, then
  `show` with `linked` `["pack", "flights"]`: `change` add `["bank"]`, remove `[]`.
- `the_keyboard_stays_down_at_compact_width_even_with_nothing_offered` and `the_field_is_focused_at_regular_width`
  (the window's `traitOverrides.horizontalSizeClass`), waiting with `soon` for the field's `isFirstResponder`.
- `a_picker_sheet_asked_reads_its_value_with_the_lists` (`TasksViewController.readReading` with `TasksAsked(sheet:
  .blockerPicker(taskId: "bike"))`): the reading's `sheet` is `.blockerPicker(value)` with `value.taskId == "bike"`;
  for an id no to-do has: `.blockerPicker(nil)`.
- `TypingFeelTests.test_the_linked_fixture_holds_its_chains_and_its_cycle` (not budgeted, fast): 602 links; the picker
  of `todo-1`: 3,009 options, 10 with `Waits on this one` (chain 0), 10 with `Would make a loop through Order tiles
  (deleted)` (chain 1), the rest offered.

**Verification:** app unit tests `BlockerPickerListTests`, `TasksRepeatTests`, `TasksScreenTests`,
`TypingFeelTests/test_the_linked_fixture_holds_its_chains_and_its_cycle`, then `-only-testing:DaythreadTests`; Mac
Catalyst build.

**Commits:** `test(native): the blocker picker's list, search and reading (red)`, then
`feat(native): the blocker picker's list and search, and its reading`.

### Task 4: The picker's cost on a year's workspace with links (§17.8's 1e.3b rows)

**Exempt from the red** (Global Constraints): timings of code already built. Each bar is shown to fail once with its
limit set to 0.001 ms (not committed), recorded.

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (two tests; the picker's part reported beside `reportTheTasksReading`)

**Interfaces:**
- Consumes: Task 3's fixture, `TasksViewController.readReading`, `BlockerPickerViewController`, `BlockerPickerModel`.
- Produces: printed `TypingFeel: picker …` lines (per run and medians), asserted only under
  `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`.

**Tests:**
- `test_the_tasks_reading_with_the_picker_open_on_a_large_workspace`: off the main thread as the reader runs, `Self.runs`
  runs on the `linked` fixture: the index reusing the one before, `Open`, then `BlockerPicker.Value.of(taskId:
  "todo-1", …)` alone; medians printed; bar: index reusing + `Open` + the picker at most **150 ms**; the picker's part
  printed alone; `walked` printed and at most 602 × 21 (the reverse walk once, and one walk for each of the 20 options it reaches).
- `test_the_pickers_list_on_a_large_workspace` (main actor, a phone-wide window): each run a new controller: the first
  `show` of the 3,009 options and the layout after it, at most **100 ms**; a keystroke `o` (`search`, `reloadData`,
  layout), the count of matches printed, at most **16 ms**; a reading with one title changed (`reconfigure`), at most
  **16 ms**.

**Verification:** inside the lock, ALONE, the picker's measurement command (above), twice; every median under its bar
and `** TEST SUCCEEDED **`. Medians under "Cost, measured", Task 4. **A bar missed stops the plan here**: the builder
reports the figures and the remedy §17.8 names first (keep the options between readings while `workspace.tasks` is the
same storage; then filter off the main actor, the last query winning), and builds none without the controller's word.

**Commits:** `test(native): the blocker picker's cost on a year's workspace`.

### Task 5: UI: the picker on the Tasks screen: its four ways in, its commit, the notice, `Undo`, refusals

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Blockers.swift`
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Repeat.swift` (the presentation lifted
  into `presentSheet`; `presentationControllerDidDismiss` hands the picker's case on)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Actions.swift` (`choose`'s
  `.pickBlockers`, `offers`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController.swift` (`blockerPicker`,
  `blockerNavigation`; `sheetApplied` and `moved` hand the picker its reading; `accountChanged()` dismisses it)
- Modify: `native/Tests/DayScreenFixtures.swift` (`changes(…, links:)`)
- Create: `native/Tests/TasksBlockerTests.swift`
- Modify: `native/UITests/TasksUITests.swift` (`test_the_blocker_picker_looks`, reads 3747, writes nothing)
- Modify: `docs/design/native-system.md` (the picker's strings, under the Tasks screen's sheets)

**Interfaces:**
- Consumes: Task 3's model and controller; `AppModel.change`, `beginAction`/`endAction`, `ScreenNotice.say`,
  `sheetStartable(owner:)`, `undo(_:)`, `readAtNow`, `reader.shown`; Task 1's `Command.linkTasks`,
  `BlockerPicker.notice`.
- Produces:
  ```swift
  // TasksViewController+Repeat.swift (lifted; the editor's behaviour unchanged)
  func presentSheet(_ navigation: UINavigationController, for itemID: TaskLists.ItemID) -> Bool  // false: not presented
  // TasksViewController+Blockers.swift
  func presentBlockerPicker(for itemID: TaskLists.ItemID)
  func closeBlockerPicker()                         // Done
  func blockerPickerRead(_ reading: TasksSheetReading?, at readAt: ReadAt)
  func dismissBlockerPicker()                       // from code; hands nothing
  func sendLinks(_ change: BlockerPicker.Change, picker: BlockerPickerModel)
  // TasksViewController.swift
  var blockerPicker: BlockerPickerModel?
  var blockerNavigation: UINavigationController?
  ```

**Rules:**
- `presentSheet`: nothing (false) while `presentedViewController != nil`, an action is out, or `!inWindow`; else the
  popover from the list (`sourceView` the collection view, `sourceRect` `anchorRect(of:)`), its adaptive sheet's
  detents `.medium()` and `.large()`, `.large` selected at the accessibility sizes, grabber visible, the delegate `self`,
  presented animated. `presentRepeatEditor` calls it in place of its inline code.
- `presentBlockerPicker(for:)`: with a copy shown and the owner drawn (else `Not done · your text is kept`), a model
  under that owner, the controller with the subtitle from the shown reading's index (`index.task(taskId)`: its title,
  `Untitled` when blank after trim; the to-do gone there: `Not done · your text is kept`), `onDone` = `closeBlockerPicker`;
  through `presentSheet`; then `sheet = .blockerPicker(taskId:)`, which asks a reading (R3: an empty list at once, no
  "Loading" words, filled when the reading lands).
- `blockerPickerRead`: only while `sheet == .blockerPicker(taskId: picker.taskId)`; `.blockerPicker(value?)`: the
  controller's `show(value)`; `.blockerPicker(nil)`: `dismissBlockerPicker()` (nothing handed, nothing said); nil (a
  reading found unchanged): nothing.
- `closeBlockerPicker()` and `presentationControllerDidDismiss` for the picker's navigation: take `picker.change`,
  forget the picker (`blockerPicker`, `blockerNavigation`, `sheet` nil) FIRST, then: nil sends nothing and says nothing;
  else `sendLinks` once the sheet has gone (`Done`: in the dismissal's completion, guarded by the account-reset count
  as `closeRepeatEditor`; a swipe: at once). Forgetting first makes a second way out find no picker (Review Focus 2).
- `sendLinks`: `sheetStartable(owner:)` false: silent (another account) or `Not done` (no copy) as for the editor;
  `beginAction` false: `Not done · your text is kept` (§17.6, his picks are lost otherwise); then as `sendRepeat`:
  `withdrawUndo`, `acting`, the command `Command.linkTasks(taskId:add:remove:at: model.now())`, `model.change(…,
  notOvertaking: model.workspace?.task(taskId)?.sourcePageId, owner:, notice:, still:)` with `notice` the receipt's
  `message` else `BlockerPicker.notice(change, addedTitle:)` (the one added's title from the picker's value), `still`
  = the same owner and the to-do in the drawn workspace; `endAction`; the notice under its account while the screen
  shows, with `noticeOf` for `Undo`.
- `choose`: `case .pickBlockers: presentBlockerPicker(for: itemID)`. `offers`: `.editRepeat` and `.pickBlockers` matched
  on the action alone.
- `accountChanged()`: dismisses the picker first, with the editor, handing nothing.

**Tests** (hosted, `TasksBlockerTests`, through the screen's fixture `TasksScreen`; the `TestServer` scripted after
every earlier call is answered; red first):
- `blocked_by_presents_the_picker_at_once_with_an_empty_list_then_fills_it`: `choose("Blocked by 1…", on: "paint")`:
  `presentedViewController` is the picker's navigation in the same turn; zero items until the reading lands, then
  `Buy paint` checked.
- `each_way_in_presents_the_picker` (arguments: `⋯`'s menu, the context menu, `More`'s sheet through
  `chooseInAlert("Blocked by…", …)`, the custom action): each presents the picker for `pack`.
- `done_sends_one_link_tasks_with_the_diff`: on `bike`, tap `pack`, `Done`: once the sheet has gone, `server.sent`'s last
  is `{"type":"link-tasks","taskId":"bike","add":["pack"],"remove":[],"at":"<model.now() as isoTime>"}` byte for byte;
  the receipt `Blocked by Pack the bag` says it with `Undo`.
- `a_swipe_down_sends_the_same`: `presentationControllerDidDismiss` with the picker's presentation controller: one
  `link-tasks`, the same text.
- `done_then_a_late_dismissal_sends_one_link_tasks` (Review Focus 2): `Done`, then `presentationControllerDidDismiss`
  called with the same controller before the completion: exactly one `link-tasks` sent.
- `nothing_changed_sends_nothing_and_says_nothing`: open, `Done`: nothing sent, no notice; and tap `pack` twice, `Done`:
  the same.
- `taking_one_off_says_unblocked`: `paint`, untick `Buy paint`: `remove: ["buy"]`, the receipt `Unblocked` said.
- `an_already_applied_answer_says_the_composed_words`: the answer `already-applied` (no receipt): `Blocked by Pack the
  bag` from `BlockerPicker.notice`.
- `undo_undoes_the_link_change`: `Undo` sends `undo` with the receipt's `operationId`; `Undone`.
- `a_refusal_says_not_done`: the server refuses (`Order tiles already waits on this one`): `Not done · your text is kept`.
- `on_a_set_aside_to_do_with_no_line_it_opens_and_a_refused_add_says_not_done` (D51): `plants`' `Blocked by…` presents;
  tap `pack`, `Done`: the refusal `That to-do is in Trash` says `Not done · your text is kept`.
- `the_gate_refusing_the_change_says_not_done`: an action held out (a held `plan-task` answer) before `Done`: nothing
  sent, `Not done · your text is kept`.
- `the_picker_closes_when_its_to_do_is_gone`: a reading without `bike`: dismissed, nothing sent, no notice.
- `an_account_change_dismisses_the_picker_and_hands_nothing` (Review Focus 2): picks made, the account changed:
  dismissed, nothing sent, no notice, `sheet == nil`.
- `a_reading_keeps_his_picks_by_id`: tap `bank`, a reading with `bank` renamed: still checked; `Done` adds `bank`.
- `blocked_by_from_a_menu_whose_count_changed_is_taken` (R6): a choice made from the menu as it read `Blocked by…` after
  a reading made it `Blocked by 1…`: presented, not `Not done`.
- `neither_sheet_presents_off_its_window` (Corrections): the Tasks tab not shown: `presentBlockerPicker` and
  `presentRepeatEditor` present nothing.
- `at_the_accessibility_sizes_the_picker_starts_large`: the adaptive sheet's `selectedDetentIdentifier == .large`.
- The repeat editor's suites (`TasksRepeatTests` and the editor's cases in `TasksActionTests`, `TasksListTests`) pass
  unchanged, their counts before and after recorded (the lift's proof).

**The look** (real screen; Task 5's own UI test, `TasksUITests.test_the_blocker_picker_looks`, against 3747, which it
reads and does not write): `Blocked by…` on a row with no blockers, the picker as it opens (keyboard down), a search
typed (`a`), the picker at the largest size (the large detent), the same in dark; `Done` with nothing changed (nothing
sent: the test asserts the row's line and label unchanged after). Screenshots in
`tests/evidence/native-phase-1e3b/task-5/`, each described plainly; the popover at regular width said as not shown.

**Verification:** app unit tests `TasksBlockerTests`, `TasksRepeatTests`, `TasksActionTests`, `TasksListTests`, then
`-only-testing:DaythreadTests`; `ui-test.sh -only-testing:DaythreadUITests/TasksUITests/test_the_blocker_picker_looks`
(30 minutes' watchdog; not between 00:00 and 01:00); Mac Catalyst build.

**Commits:** `feat(native): the sheets presented through one helper, the editor unchanged` (the lift, exempt, the
suites' counts before and after in the message's body), then `test(native): the blocker picker on the Tasks screen (red)`, then
`feat(native): the blocker picker on the Tasks screen, its commit, notice and Undo`.

### Task 6: UI: the `Blocked by` line as a control, `openLine` through the tab bar

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskLists.swift` (`Row.spoken` without `blockedBy`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TaskRowLook.swift` (`blockedControl`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TaskRowView.swift` (the line out of the words' element; its
  control; the order at the accessibility sizes; sort priorities)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksList.swift` (`onOpenLine`, handed to each row)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController.swift` (`onOpenLine`, set into the list)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`openLine(_:on:)`; the window
  guard in `takePendingJump` only if measured needed, Corrections)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/AppTabBarController.swift` (`openLine(_:on:)`;
  `tasksScreen.onOpenLine` set after `super.init`)
- Modify tests: `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/TaskListsTests.swift`,
  `native/Tests/TaskRowLookTests.swift`, `TasksListTests.swift`, `TasksVoiceOverTests.swift`, `AppTabBarTests.swift`;
  `native/Tests/TasksFixtures.swift` (a `links:` world for these tests: `bank` blocked by `flights`; `bike` blocked by
  `pack` and `buy`; `paint` by `buy` as now)
- Modify: `docs/design/native-system.md` (rows 102 to 106 and 170: the line no longer "words only")

**Interfaces:**
- Consumes: Task 2's `Row.blockers`, `Blocker.opens`.
- Produces:
  ```swift
  enum BlockedControl: Equatable {           // TaskRowLook
    case none                                 // no line
    case kept                                 // a kept empty line (D23): " ", no control
    case words(String)                        // one blocker that cannot open: static text
    case one(String, day: LocalDate, blockId: String)
    case several(String, items: [(title: String, opens: (day: LocalDate, blockId: String)?)])  // nil: disabled
  }
  var blockedControl: BlockedControl { get }  // TaskRowLook
  var onOpenLine: ((LocalDate, String) -> Void)?   // TasksList and TasksViewController
  func openLine(_ blockId: String, on day: LocalDate)   // DayViewController
  func openLine(_ blockId: String, on day: LocalDate)   // AppTabBarController
  ```
  (`BlockedControl` holds tuples, so its `Equatable` is written by hand or the items are a small struct; the builder's
  choice, stated.)

**Rules:**
- The control (§17.4, Questions 10): one openable blocker: a `Button` whose label is the line's text (footnote,
  secondary, one line, cut at its end), `.buttonStyle(.plain)`, a tap `onOpenLine(day, blockId)`; several: a SwiftUI
  `Menu` whose label is the same text and whose items are the blockers' titles in link order, an item whose blocker
  cannot open disabled; one that cannot open: `Text`, no trait. Not disabled while an action is out or the row is held.
- The target (Questions 7): the label padded so its target is at least 44 points tall, the same amount taken back by a
  negative padding outside, so the drawn text and every other part of the row keep their frames. Measured first on the
  real screen and in a hosted window: the row's height and the words' and the tag's frames with a line drawn as words
  (before) and as the control (after) equal within 0.5 points.
- Its place: under the words (below the accessibility sizes, as now); at the accessibility sizes under the words and
  above the tag's line (Questions 8). The words' element holds the parent line and the words (and the tag where it is
  inside it now); the line is its own element after it.
- VoiceOver (Questions 9): the circle, the words (custom actions as now), the line (`Blocked by Book the flights`, a
  button; `Blocked by 2`, a pop-up button; static text when it cannot open), the repeat mark, `⋯`. `Row.spoken` leaves
  out `blockedBy`.
- `DayViewController.openLine(_:on:)` as §17.7: when `day` is not the day drawn, `open(day == model.today ? nil :
  day)`; then `pendingJump = (day, blockId)` last; then `setNeedsUpdateProperties()`. It never takes the jump itself.
- `AppTabBarController.openLine(_:on:)`: `selectedTab = todayTab`, then `dayScreen.openLine(blockId, on: day)`.
  `tasksScreen.onOpenLine = { [weak self] day, blockId in self?.openLine(blockId, on: day) }`.
- First step, measured and recorded before any code (Corrections): with Tasks shown and the day screen away, does the
  day screen's `showDay` run (a counter added for the test, kept if the guard is kept)? Then the jump's guard as
  measured.

**Tests** (red first):
- `TaskListsTests.spoken_leaves_out_blocked_by`: `paint`'s `spoken` holds no `Blocked by`.
- `TaskRowLookTests.the_blocked_line_is_a_button_a_menu_or_words`: `bank` `.one("Blocked by Book the flights", day:
  2026-11-27, blockId: "row-flights")`; `bike` `.several("Blocked by 2", items: [("Pack the bag", (2026-11-26,
  "row-pack")), ("Buy paint", nil)])`; `paint` `.words("Blocked by Buy paint")`; a kept line `.kept`; `pack`
  `.none`.
- `TasksListTests.a_tap_on_the_line_opens_its_blockers_line`: the `bank` row's line button activated (through the
  hosting view's accessibility activation, as the mark's tests do): `onOpenLine` called once with `(2026-11-27,
  "row-flights")`.
- `TasksListTests.the_line_is_not_disabled_while_an_action_is_out`: with an action out, the line's element is enabled.
- `TasksListTests.the_lines_target_is_44_tall_and_moves_nothing_drawn` (arguments: the default and the largest size):
  the line element's frame height ≥ 44; the row's height and the words' frame equal those of the same row with the line
  as words (`paint`'s shape, the same title length); at the largest size the line's frame is above the tag's (`bank`'s
  tag `Due today` is on `bank`: the fixture's `bank` holds both).
- `TasksVoiceOverTests.voiceover_is_handed_the_blocked_line_as_its_own_element` (on request; arguments: the default and
  the largest size): `bank`'s elements are `Mark Call the bank done`, `Call the bank, Due today` (its custom actions
  ending `;Pick date…;Blocked by 1…;Repeat…`), `Blocked by Book the flights` (button trait), `Actions for Call the bank`; the test asserts
  each element by its label (Global Constraints). The existing three tests updated only where `Blocked by` left the
  words' label.
- `AppTabBarTests.a_blockers_line_opens_on_today_already_on_that_day`: the Today tab left on tomorrow, Tasks shown;
  `tasksScreen.onOpenLine?(tomorrow, "row-flights")`: `selectedTab` is Today; with `soon`, the line tinted
  (`day.editor.tintView` over its row, `EventJumpTests`' check) at the first draw after the tab appears, and not before
  it (the jump still pending while away).
- `AppTabBarTests.a_blockers_line_opens_on_today_left_on_another_day`: the Today tab left on today; the same call: the day
  screen shows tomorrow, then the line tinted.
- `AppTabBarTests.a_jump_set_while_the_day_screen_is_away_waits_for_its_first_draw`: `dayScreen.openLine` called while
  Tasks shows (no tab change), a model state published meanwhile: `pendingJump` still set, no tint; then the Today tab
  selected: tinted.
- `AppTabBarTests.a_blockers_line_gone_by_the_draw_says_couldnt_find_that_line`: the line removed from tomorrow's page
  before the tab appears: `Couldn't find that line`.
- Each hosted test that waits on a tab switch is shown to bite with its rule turned off (the jump taken at once), a
  change not committed, recorded.

**The look** (real screen, the default and the largest size, light): `TasksUITests` against 3747 is NOT used (3747 has
no links); the line's screenshots are Task 8's. Task 6 measures the target and the place on the simulator through a
hosted test only, and says so.

**Verification:** Core `swift test`; app unit tests `TaskRowLookTests`, `TasksListTests`, `AppTabBarTests`,
`EventJumpTests`, `TasksScreenTests`, then `-only-testing:DaythreadTests`; the on-request VoiceOver run; Mac Catalyst
build.

**Commits:** `test(native): the Blocked by line as a control, opening its line on Today (red)`, then
`feat(native): the Blocked by line as a control, and openLine through the tab bar`.

### Task 7: UI: the anchor where rows are inset

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksList.swift` (`sourceRect(of:)`)
- Modify: `native/Tests/TasksListTests.swift`

**Interfaces:**
- Consumes: the visible cell, its `contentView`'s `directionalLayoutMargins`, the list's `safeAreaInsets`,
  `TaskRowLook.moreWidth(glyph:)`.
- Produces: `sourceRect(of:) -> CGRect?`, signature unchanged; every caller (`anchorRect(of:)`: `⋯`'s popovers, `More`,
  both sheets) uses it.

**Rules:**
- **Step 1, measured, before any code** (Corrections): a hosted window phone-wide, the list's host given
  `additionalSafeAreaInsets` trailing 44 (and 0): print the list's `safeAreaInsets.right`, the cell's and its content
  view's `directionalLayoutMargins.trailing`, the current rect's `midX`, and the middle of `⋯`'s ink columns in a render
  of the cell. If the current rect's `midX` is within 1 point of the ink's middle with the inset, the premise is false:
  stop and report the numbers.
- Else the x is §17.7's: the list's trailing edge less its trailing safe-area inset less the content view's trailing
  layout margin, less `⋯`'s target width (the content view's margins are not slid by an open swipe, the cell's layout
  attributes are); with no visible cell, the middle of the list, as now.

**Tests** (red first, when Step 1 holds the premise):
- `TasksListTests.the_anchor_stands_on_the_menu_button_with_a_trailing_inset` (arguments: inset 0 and 44): the rect's
  `midX` within 1 point of the middle of `⋯`'s ink columns (found in the render, the symbol named in the assertion's
  message), its height 44, its `midY` on the words' first line as now.
- The existing swipe screenshot and `More`'s anchor test pass unchanged.

**What this simulator can and cannot prove**: on the iPhone 17 in portrait no row is inset and every sheet is a sheet,
so nothing a person sees changes on the iPhone (the editor's and the picker's sheets carry no arrow); the hosted test
proves the rect with an inset; a popover's arrow at regular width is not seen here.

**Verification:** app unit tests `TasksListTests`, `TasksActionTests`, `TasksBlockerTests`, `TasksRepeatTests`, then
`-only-testing:DaythreadTests`; Mac Catalyst build.

**Commits:** `test(native): the anchor stands on the menu button where rows are inset (red)`, then
`feat(native): the anchor takes the row's trailing inset`.

### Task 8: On the simulator against 3749, and the record

**Exempt in part** (Global Constraints): the looks and the UI tests (green at once; each seen to fail once against its
rule turned the other way, a change not committed).

**Files:**
- Modify: `native/scripts/ui-test.sh` (the REPEATS seed, about lines 739 to 835: the blockers' to-dos, pages and links,
  and their read-back)
- Modify: `native/UITests/RepeatBlockerUITests.swift` (the blocker tests; `putTheSeedBackWhenDone` restores the links)
- Modify: `native/UITests/Launch.swift` only if a helper is missing (`SeededServer` link helpers live in
  `RepeatBlockerUITests.swift`'s extension, as the repeat ones)
- Modify: `docs/plan/native-parity.md` (the Tasks row: D40, D43, D44, D51; the commands list: `link-tasks` from Tasks;
  `:172`'s "no … blocker change" goes), `docs/design/native-system.md` (the line and the picker, where it shows),
  `native/README.md`, `PRODUCT.md`, this plan's Status
- Create: `tests/evidence/native-phase-1e3b/` (screenshots)

**The seed (§17.11), added to 3749's:** on today's page `Hang the shelf`, `Order tiles`, `Mount the mirror`, `Fix the
door`, `Sand the door`, `Plan the trip`; on tomorrow's page `Measure the wall`; on `Errands` (`repeats-errands`) `Buy
paint`; links `Hang the shelf` blocked by `Order tiles`, then by `Measure the wall`; `Mount the mirror` blocked by `Buy
paint`; `Sand the door` blocked by `Fix the door`. The read-back checks each to-do's page and the four links in order,
and stops on a mismatch. The existing seed (Repeat me, Stop repeating, Call mum, Water the fern, Take vitamins, Errand
01 to 40) unchanged.

**UI tests** (`RepeatBlockerUITests`; each writing test restores through `link-tasks` with `require` and `requireSoon`
and the mark page `repeats-seed-changed`):
- `test_blocked_by_a_search_a_pick_done_the_notice_and_undo`: `Plan the trip`'s `⋯`, `Blocked by…`: the picker,
  keyboard down; search `tiles`; tap `Order tiles` (checked); `Done`: the notice `Blocked by Order tiles` read and
  `Undo` tapped with nothing between (Global Constraints); `Undone`; the server's links back to the seed's
  (`requireSoon`).
- `test_a_loop_is_greyed_with_its_reason`: `Fix the door`'s picker: `Sand the door` reads `Waits on this one`, a tap
  leaves it unchecked; `Done`: nothing sent (the server's links unchanged).
- `test_one_blockers_line_opens_todays_page_at_the_line`: `Sand the door`'s line `Blocked by Fix the door`: the Today tab,
  today's page, `Fix the door` on screen (a third down, tinted).
- `test_the_menu_of_two_opens_tomorrows_line`: `Hang the shelf`'s `Blocked by 2`: the menu `Order tiles`, `Measure the
  wall`; `Measure the wall`: the Today tab shows tomorrow, the line on screen.
- `test_a_line_on_errands_is_words`: `Mount the mirror`'s `Blocked by Buy paint` is static text, no button.
- `test_blocked_by_looks`: screenshots: the picker (keyboard down), a search, a loop's reason, the line and the menu of
  two, the notice; light, dark (set and put back) and the largest size (launch argument); compact width only; the
  popover at regular width said as not shown.

**Verification:** `ui-test.sh -only-testing:DaythreadUITests/RepeatBlockerUITests` (30 minutes), then the whole
`ui-test.sh` (60 minutes), neither started between 00:00 and 01:00; app unit tests `-only-testing:DaythreadTests`; Core
`swift test`; fixtures `--check`; Mac Catalyst build. The screenshots looked at and described.

**Commits:** `test(native): Blocked by… on the simulator, by real touches`, then
`docs(native): what phase 1e.3b holds, with screenshots`.

### Task 9: On his data

Nothing here is code, and Brian does the tapping: a `link-tasks` writes to his real workspace, and those writes are his
to make. Nothing in Tasks 1 to 8 runs against production.

- [ ] A Debug build against production, signed in by him, beside the web's phone layout (`/tasks`).
- [ ] (His to make) a blocker chosen in the app from `Blocked by…` draws `Blocked by` on the web; one taken off; two at
  once; `Undo`. The line opening a blocker's line on Today (one, and from the menu of several); a line on a document
  page as words.
- [ ] The picker on his year of data: a scroll and a search with no hitch he can see; VoiceOver in the picker (the
  search field, a picked row read as selected, a greyed row with its reason) and on a row (the line its own button after
  the words); the largest text size.
- [ ] **Rulings he may overrule** (§17.17 and this plan's Questions): **D51 (for his eye: `Blocked by…` offered on a
  set-aside to-do with no line, though the server refuses any add there; a refused add says `Not done · your text is
  kept`)**; D40 (checks in the list, no chips of what is picked); D43 (a blocker's line opens only on a live day page;
  elsewhere words, or a disabled item); D44 (the Today tab, the day opened in place; Tasks keeps its list); R3 (the
  picker opens at once with an empty list, filled when the reading lands); R4 (the jump taken at the first draw after
  Today appears); R5 (of two to-dos with one id the picker lists the first only); D51 as §17.6 corrected (an add for a set-aside to-do with no line is refused, a removal accepted); R6
  (`Blocked by 2…` chosen from a menu that read otherwise is taken); and Questions 5 (a link made elsewhere while the
  picker is open is kept), 7 (the line's target over the words' last line), 8 (the line above the tag at the
  accessibility sizes). Record the results here and set the Status line.

## Order and independence

- **Task 1 first**, from main as it is when this plan is merged (given by commit ID). It holds the simulator for the
  app suite once and the typing budget twice and the Tasks reading once, ALONE: about 35 minutes in one taking of the
  lock.
- **Task 2** needs Task 1 (the index's `linkedBlockers`). Starts on Task 1's last commit. The lock: the app suite and the
  VoiceOver run, about 15 minutes.
- **Task 3** needs Task 1 only (the Core's `BlockerPicker`); it can be built **beside Task 2**, from Task 1's last commit.
  Both edit `TasksViewController.swift` and `+Actions.swift` in different places (Task 2 one `case`; Task 3
  `readReading` and the sheet `switch`es): the merge is by commit ID and takes both. The lock: about 15 minutes.
- **Task 4** needs Task 3 (on Task 3's last commit, or the merge of 2 and 3). The lock, ALONE: about 20 minutes. A bar
  missed stops the plan.
- **Task 5** needs Tasks 2, 3 and 4 (on the merge of 2 and 3, after Task 4's verdict). The lock: the app suite and one
  UI class, about 45 minutes.
- **Task 6** needs Task 2 (`Row.blockers`); it can be built **beside Tasks 3 to 5**, from Task 2's last commit. It edits
  `TasksViewController.swift` (one property and its wiring), which Tasks 3 and 5 edit elsewhere, and `TasksFixtures.swift`
  (a new world beside the old), which Task 5 does not. The lock: about 20 minutes.
- **Task 7** needs nothing of Tasks 3 to 6 in its code (`sourceRect` alone); it can be built **beside Tasks 3 to 6**,
  from Task 2's last commit; its verification names `TasksBlockerTests`, so it is verified last, on the merge of 5, 6
  and 7. The lock: about 15 minutes.
- **Task 8** needs Tasks 1 to 7 merged (by commit ID). The lock: one class (30 minutes' watchdog) and the whole run
  (about 41 minutes, 60 minutes' watchdog), neither started between 00:00 and 01:00.
- **Task 9** is his.
- **Every merge between tasks is named by commit ID**, never by branch name. Tasks built side by side are in worktrees
  of their own (they share `native/DerivedData/{app,catalyst}` otherwise); "beside" means editing: every verification
  runs on the one shared simulator inside the lock, one after another.
- **`docs/design/native-system.md`** is edited by Tasks 5, 6 and 8, **`docs/plan/native-parity.md`** by Task 8, each
  adding only its own paragraph under the entry it names. Each builder writes only under its own heading in "Cost,
  measured" and "Decisions made while building" below.

## Not in 1e.3b, one line each

- **The day page's `Blocked by…`, `Repeat…`, repeat mark and `Blocked by` line**: 1e.3c (§17.15, D45); nothing here
  touches `TodoBlockCell` or `RowMenu.of`.
- **The picked chips above the search** (D40) and **hardware-keyboard arrows and Return** in the picker.
- **A line on a page that is not a day page** opened from `Blocked by` (D43): Pages is phase 3.
- **A new to-do made from the picker**: the web's to-do picker makes none.
- **A second to-do of one id in the picker**: the first only (§17.6).
- **The server's refusal words in the notice** (D42).
- **A repeat record whose rule reads but whose slot or start does not** (Off cannot turn it off): 1e.3a's leftover, not
  touched.
- **The tab bar's reset riding on its own update** (a full-screen presentation would delay it): not touched.
- **1e.3a's untested paths** (a held tick dropped by a reset off the window; the A, B, A guard in
  `closeRepeatEditor`; the load-failed test's attempt): not touched.
- **1e.3a's by-design notes** (`Every` dropped by `Done` while another action is out; a swipe down committing `Every`; no
  `Undo` when the load after a change fails): unchanged.
- **The repeat editor's form held mid-send, its regular-width popover and the mark's disabled look on a real screen**:
  not proven here either (the popover at regular width cannot be shown on this simulator).
- **The date picker's calendar pinned**: not touched.
- **The zone data's midnight hour**: worked around (no seeded run then), not fixed.

## Cost, measured

(Written by the builders, each under its own heading.)

### Task 1, the typing budget and the Tasks reading

Each run alone inside the simulator's lock, one after the other, on the head `86cdaf1a`, after the whole unit suite and
the Mac Catalyst build (2026-12-07, about 05:52 to 05:56 local). Medians of five runs, in ms.

| Run | Load average before (1, 5, 15 min) | 300 lines (limit 10.56) | 10 lines (limit 4.0065) |
|---|---|---|---|
| Typing budget, first (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `TypingFeelTests`, 20 tests, `** TEST SUCCEEDED **`) | 5.92 5.92 5.55 | 7.980 | 3.502 |
| Typing budget, second (the same) | 5.92 6.11 5.68 | 7.924 | 3.426 |

The Tasks reading (`test_the_tasks_reading_on_a_large_workspace` alone, load 6.08 6.21 5.77, `** TEST SUCCEEDED **`):
a state's `Open` 118.514, `Upcoming` 156.559, the index whole 186.919, reusing 72.580 (the spread fixture: `Open`
120.044, `Upcoming` 154.481, whole 185.100, reusing 72.780). Every figure is inside the range 1e.3a and main read
(Global Constraints): keeping the links in `readBlockers` costs nothing these runs can see.

### Task 4, the picker

On the head `53a999a1` (Task 3 with its review round merged; WITHOUT Task 2's row fields `blockedByLabel` and
`blockers`, which this base does not hold). `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, the two picker tests alone inside the
simulator's lock, no other `xcodebuild` running at the start of either run, 2026-12-07 about 07:06 local, after a
warm-up run (which read the same: a state 135.692, first show 7.608, keystroke 7.373, a title changed 8.206). Medians of
five runs, in ms; `** TEST SUCCEEDED **` both times.

| Run | Load average before (1, 5, 15 min) | Index reusing | `Open` | Picker | A state with the picker open (bar 150) | First `show` and layout (bar 100) | Keystroke `o` (bar 16) | A title changed, reconfigured (bar 16) |
|---|---|---|---|---|---|---|---|---|
| First | 7.19 6.84 6.62 | 78.907 | 46.145 | 7.528 | 132.164 | 7.350 | 7.290 | 8.100 |
| Second | 7.01 6.81 6.61 | 79.808 | 46.438 | 7.694 | 134.385 | 7.253 | 7.140 | 8.090 |

The picker of `todo-1` holds 2,999 options; its walks visited 152 links in every run (bound 602 × 21 = 12,642). The
keystroke `o` matches all 2,999 (every title of the fixture is `A to-do`), so it is the heaviest a keystroke can be: a
reload of every row. The first `show` and the keystroke lay out only the rows on screen; their cost does not grow with
the options beyond the filter and `reloadData`.

### Task 8, read inside the whole unit suite

On the head `46a4f2a1` (the seed and `RepeatBlockerUITests` added; no product change), `-only-testing:DaythreadTests`
inside the simulator's lock, 2026-12-07 09:27 to 09:38 local, the budget not set (so nothing here is a gate). The
counts: `Test run with 851 tests in 61 suites passed after 457.010 seconds with 1 known issue` (the known issue is
`SoonTests`' own timeout test), `Executed 31 tests, with 5 tests skipped and 0 failures (0 unexpected)`,
`** TEST SUCCEEDED **`. Medians of five runs, in ms, printed by `TypingFeelTests` among the other suites:

| Reading | Median | Bar or limit |
|---|---|---|
| Keystroke, 300 lines | 8.749 | 10.56 |
| Keystroke, 10 lines | 4.080 | 4.0065 |
| Picker, first `show` and layout | 9.248 | 100 |
| Picker, keystroke `o` (2,999 matches) | 9.017 | 16 |
| Picker, a title changed, reconfigured | 9.106 | 16 |
| A state with the picker open | 150.729 | 150 |
| Tasks reading: index whole, reusing, `Open`, `Upcoming` | 211.961, 79.102, 48.111, 87.183 | |

The 10 lines' keystroke and the state with the picker open read just over their bars here, inside a whole suite where
other tests run before and around them; Task 1's and Task 4's figures, read alone with the budget set, are the gates
and were inside. This run is not a measure of the budget.

## Decisions made while building

(Each builder writes only under its own task's heading.)

### Task 1

- **The final sigma (Questions 3), measured before any rule was added:** Swift's `lowercased()` (this Mac's toolchain)
  maps each scalar alone: `"ΟΔΟΣ".lowercased()` gave `οδοσ` (U+03BF U+03B4 U+03BF U+03C3), `"ΟΔΟΣ ΚΑΙ"` gave
  `οδοσ και`, `"Σ"` gave `σ`, `"ΣΑΣ."` gave `σασ.`; `"İzmir"` gave `i̇zmir` (U+0069 U+0307 …), as JavaScript does. They
  differ on the sigma, so `BlockerPicker.key` applies Unicode's Final_Sigma itself, and only when the trimmed name holds a
  `Σ` (U+03A3): a cased scalar before it past any case-ignorable ones and none after it past the same gives `ς`, else `σ`;
  the runs between are lowered by `lowercased()` as before. Seen red first: with `key` as `trimmed.lowercased()` alone,
  `a_final_sigma_keys_as_javascript_does` failed on its four sigma-at-the-end lines (`key("ΟΔΟΣ")`, `key("ΟΔΟΣ ΚΑΙ")`,
  `key(" ΟΔΟΣ ")`, the match of `οδος`) and passed `key("Σ")`; every other test passed. The review round added Node's
  answers away from a plain word's end (`ΣΑΣ.` → `σας.`, `ΑΣ'Β` → `ασ'β`, `ΑΣ-Β` → `ας-β`, `ΟΔΟΣΟΣ` → `οδοσος`, `ΣΣ` →
  `σς`, `ΑΣ` with U+0301 → `ας` with U+0301); the rule as built answers each.
- **The keys lower without a locale** (ruling of the review): the web's `nameKey` (`property-values.ts:78`) uses
  `toLocaleLowerCase()`, so under a Turkish, Azeri or Lithuanian device language the web's answer differs (a capital
  I); the app's is the root locale's whatever the device's language. If wrong: one locale argument to `key`.
- **`Picks` and `Change` have a synthesised `==` that compares ids canonically** (Swift's `String ==`); later tasks
  compare ids by code units and must not rely on it.
- **`Picks.toggle` is the brief's rule with its two leftovers undone** (a deviation, its own red commit `82ec1860`). The
  brief's rule ("if picked: remove from `ticked` if there, else insert into `unticked`; if not: remove from `unticked` if
  there, else append to `ticked`") loses a tap when the links change under his ticks: a to-do he ticked and that was then
  linked elsewhere stays checked when he taps it (only `ticked` loses it, `linked` still picks it), and one he unticked
  and that was then taken off elsewhere stays unchecked when he taps it. As built: picked, it leaves `ticked` and, when
  linked, joins `unticked`; not picked, it leaves `unticked` and, when not linked, joins `ticked`. Where `ticked` holds
  nothing linked and `unticked` nothing unlinked (every state reached while the links stand still) this is the brief's
  rule exactly; `picks_keep_his_ticks_apart_from_the_links` passes unchanged, and
  `a_tap_turns_the_check_over_after_the_links_change_under_it` pins the two cases.
- **The first to-do of an id stands for the id in the options**: the set of ids seen takes an id at its first to-do,
  before the blank-title, itself and live tests, so a later to-do of that id is never offered even when the first is left
  out (as `index.task` and every other reading take the first).
- **The loops' walk** builds `blocker -> [blocked]` once per reading from `index.links` (only when there are links) and
  walks it breadth first from the to-do; `loopReason`'s own walk runs only for a reached option that is not linked, along
  the index's `blocked -> [blocker]` map (`linksByBlocked`, reached through the internal `blockerIds(ofBlocked:)`, not
  built again). `deletedTasks` is read (first of an id, a title that is not a string read as blank) only when some option
  is reached. `walked` counts each link examined by either walk.
- **Tests added beyond the brief's list**, each small: `the_same_option_ids_are_compared_in_order_by_code_units`
  (`sameOptionIds`), `the_label_counts_the_linked`, `a_blank_title_reads_untitled`, `a_blank_added_title_reads_blockers_changed`;
  in `the_first_breadth_first_path_names_the_deleted_to_do` two paths of one length (through a live `k` and the deleted
  `g`), the one whose first link comes first naming or not naming `Grout` (Review Focus 3: with the brief's direct link
  the one-step path always wins whatever the order, so link order alone was not pinned); in
  `linked_blockers_are_every_link_to_a_to_do_in_link_order`, `index.links` keeps the link to `gone`.
- **Counts before and after** (Core `swift test`): 518 tests in 65 suites before; 541 in 69 after, every one passing.
  `BlockerTests` (4 tests, its shared file's 9 cases), `TodoIndexTests` (12), `TodoIndexAncestryTests` (10),
  `TodoIndexLookupTests` (5), `TodoIndexRepeatTests` (4), `TodoIndexDueTests` (3) unchanged and passing.
- The red commit `801e1acd` failed to compile on what did not exist (`value of type 'TodoIndex' has no member
  'linkedBlockers'`, `… no member 'links'`, `static member 'isLive' cannot be used on instance of type 'TodoIndex'`; with
  the index's part written, `cannot find 'BlockerPicker' in scope` in the three other files). One of its lines,
  `#expect(!first.sameOptionIds(as: Self.reading(…)))`, was a test's own error (a throwing call inside `#expect` with
  no `try`) and was rewritten in the feat commit to read the two values first.

### Task 2

- **`todoLine`'s order, checked in `TodoIndex`:** `rows(of:)` appends each row as `init` walks `workspace.pages` in
  order (live pages only) and, within a page, `rows(in:)` depth first (a row, then its children, then the next), which
  is `taskRows`' page order then document order. `TaskLists.todoLine(of:index:)` (private) takes the first row whose page
  id equals the first to-do of the id's `sourcePageId` by code units (a `sourcePageId` that is not a string reads nil and
  matches nothing, as `===` would), else the first row; nil when the id has no to-do or no row on a live page. `day` is
  the row's (`page.date` of a `daily` page), so `opens` is nil for a line on any other page.
  `a_blockers_own_page_wins_for_its_line` pins both branches (today's page when it is the source, yesterday's, the first,
  when there is none); with the source preference taken out (a change not committed) it failed on its three line checks.
- **The third group is built in `menu(of:)` alone**, never stored per row: `[Blocked by…] + [Repeat…]?`, appended to the
  groups and to `more`; `Repeat…` stays the last group's last item, so `TaskRowLook.repeatItem(of:)` and
  `every_row_that_draws_its_mark_offers_the_item_it_chooses` are unchanged. The four stored menus still hold neither item
  (`the_four_stored_menus_hold_no_repeat` now checks `.pickBlockers` too).
- **`blockedByLabel` counts `index.linkedBlockers(of:)`** (every link to a to-do of the workspace, in force or not, a
  link repeated twice), through `BlockerPicker.label(linkedCount:)`; `blockers` is `index.blockers(of:)` (in force, link
  order), from the same array `blockedBy` words, read once per row.
- **Existing tests whose expectations changed, all for the new item:** `TaskMenuTests.a_rows_menu_holds_repeat_in_its_third_group`
  (Core; not in the brief's list: it reads the third group and `more` exactly); `TasksListTests` (the context menu's third
  group `[Blocked by…, Repeat…]` for `bins` and `pack`, the repeat action now the group's last child; the blocked-by action
  checked to report `.pickBlockers`); `TasksActionTests` (`More`'s titles, twice, and its styles one `.default` longer;
  `repeat_from_a_menu_whose_title_changed_is_taken` reads the last group's LAST item, `Repeat…`, where it read the first);
  `TasksVoiceOverTests` (`;Blocked by…` before `;Repeat…` for `pack` and `bins`; no VoiceOver test reads `paint`, so no
  `Blocked by 1…` there). `TaskWordsTests`' hand-made row gains the two fields. `TasksFixtures.workspace` gains
  `links:` (default the one link), which no test of this task passes yet.
- **Counts:** Core 541 tests in 69 suites before, 548 after (six in `TaskListsTests`, one in `RowCommandTests`).

### Task 3

- **The linked fixture's picker of `todo-1` offers 2,999 options, not the brief's 3,009** (measured: the shape test
  printed `2999 options, 10 waiting on todo-1, 10 looping through Order tiles`). The workspace holds 3,010 to-dos; the
  10 `template-*` ones have rows only on the day template, which is no live page (§17.6, `TodoIndex.isLive`), so they are
  never offered, as the web's `liveTaskIds` leaves them out. The test asserts 2,999 and that no `template-` id is
  offered; the chains read as the brief says (chain 0's ten `Waits on this one`, chain 1's ten `Would make a loop
  through Order tiles (deleted)`, the rest offered, 602 links). The red commit asserted 3,009.
- **The offset's clamp is `max(-adjustedContentInset.top, min(y, contentSize.height + adjustedContentInset.bottom -
  bounds.height))`, not the brief's `max(0, …)`.** The list sits under the navigation bar and its stacked search bar
  (`setContentScrollView`), so its top rests at `-adjustedContentInset.top`; `max(0, …)` would scroll a short list's
  first rows under the bar on every reload. The mid-search test asserts the offset at least the top and at most the new
  lowest.
- **`hasAppeared`** (set in the first `viewDidAppear`) is added for the compact-width test: the screen's own flag that
  the keyboard rule has run, waited for before `turns()` asserts the absence (Global Constraints).
- **The subtitle follows each reading** (`show` sets it from `value.title`), as the repeat editor's follows its
  readings; `init(model:subtitle:)` gives the first.
- **The cell registration is made in `init`** (an optional set after `super.init`, since its handler captures `self`):
  a `lazy` one is first made inside `cellForItemAt`, which UIKit refuses (`NSInternalInconsistencyException`, every
  test failed on the first green run).
- **The model keeps the options' keys** (`keys`, made once per reading in `show`), so a keystroke compares them and
  nothing else. `filters` counts every match against the query (each reading and each keystroke); `reloads` and
  `reconfigures` count the answers `.reload` and `.reconfigure`; a reading or a tap that changes nothing drawn answers
  `.nothing` and counts nothing. A query typed before the first reading is kept and applied by it.
- **The bite of each rule, shown with it turned off (changes not committed, put back):** the guard of Questions 15
  removed: `the_query_shown_handed_again_filters_nothing` failed on `filters`, `reloads` and `search("pa") == .nothing`,
  and `a_keystroke_filters_and_reloads_once` on `filters == +1` and `reloads == +1` (UIKit itself hands the text to
  `updateSearchResults` when `searchBar.text` is set, so without the guard the test's own call filters a second time);
  the clamp removed: the mid-search test failed on `contentOffset.y <= max(top, newLowest)`; the field focused at every
  width: the compact test failed on `isFirstResponder == false` and `isActive == false`; never focused: the regular
  test timed out waiting for `isFirstResponder`.
- **`TasksSheetReadingTests`' two `switch`es over the reading** gained `case .blockerPicker: nil` (the enum's new case);
  nothing else of that suite changed. `repeatEditorRead`'s `switch` gained `case .blockerPicker: break`, unreachable
  behind its guard. There is no `TasksRepeatTests` suite; the repeat editor's suite is `RepeatEditorTests`, run within
  the whole unit suite.
- **The review's round.** (1) `TasksSheet`'s `==` is written by hand: the same case and the ids equal by code units,
  through the Core's `String.hasSameCodeUnits(as:)`, made `public` for it (no new comparison). Nothing holding a
  `TasksSheet` is `Hashable`, so no hash had to agree. `TasksAsked`'s synthesised `==` now compares through it. Red
  first (`two_ids_of_one_letter_in_two_forms_are_two_sheets`, the ids `"\u{E9}"` and `"e\u{301}"`): it failed on both
  sheets' `!=`, on `sheetReading == nil` after the composed id's held reading returned into the decomposed id's sheet,
  and timed out twice in `backAndRead`, since the decomposed id's sheet asked no reading of its own.
  (2) The model keeps the picked ids as a set of code units (`pickedKeys`), made again from `Picks` after each reading
  and each tap. A row's check is one lookup, and `show` looks ids up only when the picked set turned over (its
  symmetric difference with the last one is not empty), then once a matched row at most. `pickLookups` counts those
  lookups, and a test bounds them: none for a title changed, at most the options' count when a link was made elsewhere.
  `Picks` stays the truth for the change sent.
  (3) The cell registration is a `let` made before `super.init`; its handler captures the model, and the cell is
  configured by a static function through `model.option(atRow:)`. No force unwrap is left.
  (4) Tests added: an in-range offset kept across a reload (300 points, one option fewer of 79); Cancel with nothing
  typed filters and reloads nothing; Cancel with a query clears the bar's text and the query to every option, in one
  filter; a reconfigure skips an id off screen, counted by the controller's `rowsReconfigured`. **Cancel, measured:** a
  hosted window draws no Cancel control (no control labelled `Cancel`, `showsCancelButton` false, no bar delegate,
  even with the field focused), so the tests end the search with `isActive = false`, which (measured) clears the text
  to `""` and hands it to `updateSearchResults`, as the Cancel does. After the red commit the Cancel test was split in
  two, because re-activating the search right after a deactivation never took the focus, and the helper was changed
  to `isActive = false`.

### Task 4

- **Built on Task 3's review head** (`abbc93dd`, merged into `claude/native-1e3b-t4` as `53a999a1`), so the cost is
  that of the fixed model: picked ids looked up from one set, the registration made before `init`.
- **The figures are without Task 2's row fields** (this base does not hold them); `Open` here, 46 ms a median, is
  `TaskLists.of(.open, …)` on the linked fixture before `blockedByLabel` and `blockers` join each row.
- **What is timed.** The reading: the index built whole once and not timed, then per run the index reusing the one
  before, `Open` from it, and the picker's value alone through the Core's internal `BlockerPicker.of(taskId:in:index:
  walked:)` (`@testable import DaythreadCore`, for `walked`), off the main thread in a detached task. The list: each run
  a new model and controller in a navigation controller in a 402-point window; the readings made once, before the
  runs. The keystroke sets the bar's text, which UIKit hands to `updateSearchResults` itself, then the test's own call
  with the same text, which filters nothing; the test asserts one filter and one reload a keystroke. The title changed
  is `todo-2`'s, on screen, its words still holding `o`, so the matches stay the same and the row is reconfigured: the
  test asserts no reload and one reconfigure.
- **The brief's 3,009 options read as the 2,999 the fixture offers** (Task 3's entry; the controller's ruling).
- **Each bar shown to fail once** with all four limits at 0.001 ms (a change not committed, put back): `XCTAssertLessThan
  OrEqual failed: ("133.288293") is greater than ("0.001") - ms, a state with the picker open`, `("7.24875") … the first
  show and its layout`, `("7.298208") … a keystroke`, `("8.164") … a title changed`, `** TEST FAILED **`.
- `walked` (a count, not a time) and the 2,999 options are asserted on every run, budget or not; the four times only
  with `DAYTHREAD_FEEL_BUDGET=1`.
- The merge commit `53a999a1` carries git's default message, without the Co-Authored-By line; it is left as it is (no
  history rewritten).

### Task 5

- **The lift's proof:** `RepeatEditorTests`, `TasksActionTests` and `TasksListTests` (there is no `TasksRepeatTests`,
  Task 3's entry) read `Test run with 97 tests in 3 suites passed` before the lift and after it. The lift moved the
  popover, its adaptive sheet and the presentation only; the off-window guard (`inWindow`) was added in the feat
  commit, after `neither_sheet_presents_off_its_window` was committed red, so the editor's `repeatEditor` and `sheet`
  now stay nil off the window where they were set before (UIKit itself refuses the presentation there).
- **`sendLinks` does not call `sheetStartable(owner:)`**: that guard is silent while an action is out, and the brief
  (and Questions 18) want `Not done · your text is kept` when the gate refuses the commit. Its own guards: another owner
  shown, silent; no copy shown, or `beginAction` false, `Not done`. Owners are compared by code units throughout.
- **`blockerPickerRead` takes the reading's owner** (`blockerPickerRead(_:of:at:)`, not the brief's two arguments): a
  reading is shown only while the open sheet is this picker's (`TasksSheet`'s code-unit `==`) and the reading was made
  under the picker's account. `sheetApplied` passes the reader's `applied` owner; `moved` passes `appliedOwner`, which
  inside `moved` is already the shown reading's. The Tasks reading is unchanged: no work added with no picker open.
- **The subtitle at presentation** is the to-do's title from the shown index, `Untitled` when `BlockerPicker.key(title)`
  is empty (empty exactly when blank after JavaScript's trim, the reading's own rule; `JavaScriptSpace` is internal to
  the Core); the controller's `show` replaces it with each reading's `title`.
- **Forgetting the picker leaves the editor's sheet alone** (`sheet` set nil only when it is `.blockerPicker`), since
  `accountChanged()` dismisses both and calls the picker's first.
- **`Done`'s completion is guarded as the editor's**: the account-reset count unchanged and no picker up again.
- **The gate test holds the action with a holder object** (`beginAction(for:)`), as the editor's
  `while_another_action_is_out_the_controls_are_held`, not with a held `plan-task`: the picker's sheet keeps every row
  action from starting while it is up, and the gate is the same either way.
- **Bites, shown with the rule turned off (changes not committed, put back):** `dismissBlockerPicker()` taken out of
  `accountChanged()`: `an_account_change_dismisses_the_picker_and_hands_nothing` failed (timed out waiting for the
  dismissal; `blockerPicker == nil` and `blockerNavigation == nil` failed). The forgetting moved from `Done` into its
  dismissal's completion: `done_then_a_late_dismissal_sends_one_link_tasks` still read one `link-tasks` (the second way
  out met the first's action out, the gate), so the test was strengthened in the feat commit to assert no notice while
  the first is held; with the mutation it then failed on `tasks.notice == nil`.
- The merge of Task 6 (`48f2367d`) carries git's default message, without the Co-Authored-By line (no history
  rewritten).

### Task 6

- **Measured first (Corrections, the jump's guard):** with a counter of `showDay` calls and of those with
  `view.window == nil` (a probe, not committed), the app over the Tasks world shown on Today, then Tasks selected: 2
  calls (1 off its window, the fixture's own `updatePropertiesIfNeeded()` before the window's first layout); a state
  published while Tasks showed (revision 2), its Tasks reading applied, then `setNeedsUpdateProperties()` on the day
  screen: still 2 and 1; the Today tab selected again: 3 and 1. **No draw runs while the day screen is away**, so
  `takePendingJump` keeps no window guard and no counter was kept; `a_jump_set_while_the_day_screen_is_away_waits_for_its_first_draw`
  pins it.
- **Measured first (the row before the control):** `bank` with its line as words inside the words' element, the row
  59.0 tall at the default size, 252.67 at AccessibilityXXXL; the words' element 38.0 tall (the words 20.33, 2, the
  line 15.67) and 234.67. After: the rows 59.0 and 252.67, the same; the line drawn in the same pixels (below).
- **The default suite cannot reach the line's element.** With the app's accessibility off a hosted SwiftUI cell hands
  no element at all (`bank`'s walk found none; on, it found three). So the brief's three element tests of
  `TasksListTests` (the tap by activation, enabled while an action is out, the 44-point target) are in the on-request
  `TasksVoiceOverTests` (`a_tap_on_the_line_opens_its_blockers_line`, `the_line_is_not_disabled_while_an_action_is_out`,
  `the_lines_target_is_44_tall`), and `TasksListTests.the_line_as_a_control_moves_nothing_drawn` (default suite) holds
  the drawn half: the whole list drawn with `bank`'s line a button is byte for byte the list drawn with the same line
  as words (tomorrow's page made a document), the row's frame equal, at both sizes; at the largest the line's ink above
  the tag's; `bike`'s menu row as tall as `paint`'s words row with the line's ink in the same rows.
- **The target (Questions 7):** the label padded by 44 less a footnote line (`@ScaledMetric(relativeTo: .footnote)`,
  15 points at the default size, a little under the 15.67 drawn, so the target is never under 44), at most 9 points
  below (the column's padding: the target stays inside the row) and the rest above, taken back by the same negative
  padding outside. Read: `bank`'s line element 45.0 tall at the default size (y 211 to 256 in a row from 197 to 256),
  `bike`'s menu 45.0; at AccessibilityXXXL 53.33 for both (the line's own height; no growth). With the negative padding
  taken out (a change not committed) the rows grew to 88.0 and 253.33 and the drawn test failed on its frame, size and
  byte checks at both sizes.
- **VoiceOver's order (Questions 9): the premise was false.** The repeat mark needs no sort priority: with a row both
  blocked and repeating (`bins` blocked by `flights`), with and without `.accessibilitySortPriority(-0.5)` on the mark,
  VoiceOver is handed the circle, the words, the line, the mark, `⋯` at both sizes (SwiftUI hands the words' column
  before the mark though the mark stands above the line below the accessibility sizes). No priority was added; the
  *(corrected in the fix wave: the review's round then set them, the circle 3, the words 2, the line 1, the mark 0 by
  default, `⋯` -1, because at the smallest sizes the line's target reaches above the words' top and VoiceOver met it
  first by place; `TaskRowView.swift`, Questions 9)* order is pinned on request in `voiceover_is_handed_the_blocked_line_as_its_own_element`. The menu's element has the
  button trait and the pop-up bit (traits 1099511627777, as `⋯`'s); the words' line is static text (64).
- **The tag at the accessibility sizes.** The line cannot stand between the words and a tag drawn inside the words'
  element (`.accessibilityElement(children: .ignore)` takes its children with it), so on a row with a line the tag goes
  to its own line after it, with the repeat mark when there is one, hidden from VoiceOver as before; the words' label
  still says it. A row with no line draws the tag where it was, inside the element (UI automation reads `Due today`
  there in `TasksUITests.test_tasks_as_it_looks`).
- **`BlockedControl`** holds small structs (`Item { title, opens: Opens? }`, `Opens { day, blockId }`) and its `==` is
  written by hand so block ids compare by code units.
- **The hosted tab bar tests bite:** with the jump taken at once in `openLine` (`takePendingJump()` after setting it, a
  change not committed) the three waiting tests failed (`pendingJump` read nil, `inWindowThen` false, and on another
  day `tintedThen` false and no page of tomorrow drawn).
- **Existing tests whose expectation changed:** the Core's `TaskListsTests.spoken_words` (`Paint the fence, Unscheduled`,
  no `Blocked by`). `TasksVoiceOverTests`' helper gained a world, a view and the traits and scrolls the row into the
  window (at the largest size an `Open` row stood below it); its three existing tests read the same strings.
- **`native-system.md`:** the Tasks row's `Blocked by` entry describes the control. The day page's rows of the same words
  (the day page's own line, 1e.3c) and the Tasks paragraph's VoiceOver sentence ("the words … `Blocked by …`") were left
  as they were: the brief names only the entry; the second is now out of date.

#### The review's round

- **A touch-and-hold and a swipe from the line's widened target (measured on the real screen):** a probe UI test
  (not committed) against 3741's `Paint the fence` (blocked by `Buy paint`, both planned today, so its line is a
  button; the Tasks seed of 3747 has no line that opens: its one link's blocker is on a document), reading only. The
  line's target read (60, 537, 127 × 45), the words' element (60, 534.83, 114 × 20.33), so the target's top 20 points
  lie over the words' line. From three starts, the words above the target (y 531), the target's growth over the words
  (y 545) and the drawn line (y 566): a 1.2-second hold opened the list's context menu each time, and a press dragged
  220 points leftwards opened the row's swipe each time; the line's tap did not fire (the Today tab stayed unselected).
  Nothing is lost on the target.
- **The target at five sizes:** `bank`'s and `bike`'s line read 45.0 tall at ExtraSmall and at Large, 47.0 at
  ExtraExtraExtraLarge, 47.33 at AccessibilityMedium and 53.33 at AccessibilityExtraExtraExtraLarge; all 44 or more,
  so the scaled constant stays. **But at ExtraSmall the order was wrong:** the target's top (y 208.33) stood above the
  words' element's (y 211), and VoiceOver was handed the circle, the line, the words, `⋯`. The row's order is now set,
  not left to place: the circle 3, the words 2, the line 1, the repeat mark 0, `⋯` -1. At ExtraSmall then: the circle,
  the words, the line, `⋯`; the order tests at the default and largest sizes, `bins` with its mark included, pass as
  before, and the drawn tests (`the_line_as_a_control_moves_nothing_drawn`) still pass byte for byte.
  `the_lines_target_is_44_tall` checks the line third at each of the five sizes.
- **A blocker's ids by code units:** `TaskLists.Blocker` and `Blocker.Line` write `==` and `hash` by hand, the task,
  page and block ids by code units (`hasSameCodeUnits`, `CodeUnitKey`), the words and day as before, so `Row !=`
  sees a blocker id changed only in its normalisation (`a_blockers_ids_compare_by_code_units`, NFC against NFD).
- **`TaskRowLook.blockedLine` deleted** (production read it nowhere; `TaskRowView`'s `blockedLine` is the view's own),
  its asserts moved to `blockedControl` in `TaskRowLookTests.the_blocked_line` and
  `TasksScreenTests.a_blocked_by_line_that_goes_keeps_its_height_until_a_scroll`; `BlockedControl.none` is `noLine`.
- **New tests:** `AppTabBarTests.the_lists_line_reaches_the_tab_bar_through_the_screen` (default suite: the list's
  `onOpenLine` reaches the tab bar's `openLine`), `TasksVoiceOverTests.the_line_is_not_disabled_on_a_held_row` (on
  request).
- **`native-system.md`:** the Tasks paragraph's VoiceOver, repeat mark and tag sentences describe the line; the day
  page's rows are left as they were.

### Task 7

- **The premise was false; `sourceRect(of:)` is unchanged.** Measured in a hosted phone-wide window (402 points) with the
  list's host given `additionalSafeAreaInsets.right` 0 and 44, row `pack` at the default size: the list's
  `safeAreaInsets.right` 0 and 44; the cell's `directionalLayoutMargins.trailing` 16 and 60 (its content view's 16 and
  16, `insetsLayoutMarginsFromSafeArea` true on both); the current rect `(342, 47, 44, 44)` and `(298, 47, 44, 44)`,
  `midX` 364 and 320; the middle of `⋯`'s ink columns (its three dots, 356..<371 and 312..<328) 363.5 and 320. Off by
  0.5 and 0, inside the brief's 1 point. So the cell's margins hold the safe area, and `sourceRect` subtracting them is
  already the right x; §17.7's "less the safe-area inset, less the content view's margin" would count the inset twice.
  Only a test was added, pinning the anchor to the drawn ink with and without an inset. Not seen on a real screen: the
  simulator's iPhone does not turn the app to landscape, so no row is inset there; the hosted test's set inset proves the
  rect.

### Task 8

- **The seed on 3749:** after `Take vitamins`, today's page gains `Hang the shelf`, `Order tiles`, `Mount the mirror`,
  `Fix the door`, `Sand the door`, `Plan the trip`; tomorrow's page (made with `ensure-day`) `Measure the wall`; Errands
  `Buy paint` after its forty errands. Then four `link-tasks`, one link each, in order: `Hang the shelf` by
  `Order tiles`, then by `Measure the wall`; `Mount the mirror` by `Buy paint`; `Sand the door` by `Fix the door`. The
  read-back checks each title is one to-do on its page and the links read `blocked < blocker` in that order, and throws
  on a mismatch. The existing seed is unchanged; the existing tests pass unchanged (`choose()` now scrolls `⋯` and
  `Another day` into reach, as `TasksUITests` does, since the list is longer).
- **The restore:** a writing test marks the page `repeats-seed-changed` and, when done, removes every link not in the
  seed and adds any missing one, then `requireSoon` reads the links back equal to the seed's in order; a failed restore
  stops the class.
- **Options found by the cell's label:** the Tasks rows behind the sheet hold the titles as static texts, so a query by
  text matched them. The picker's cells carry `label == title` (or `title, reason`); the Tasks cells carry none.
- **`reach` and `onScreen`:** an element counts as reached when it is hittable and between the navigation bar and the
  tab bar; `reach` checks that first, then waits 2 s, then drags 220 points slowly, 12 times at most. A 1 s
  `waitUntil` ended before its predicate was read again at the largest size, so the direct check comes first.
- **The search's start:** at compact width the field takes no keyboard even when activated from code, so a keyboard
  check alone did not bite when the regular-width guard was removed. Test 1 checks the search's `Close` button absent
  as the picker opens and drawn once he taps the field.
- **The jump to the line:** `Fix the door`'s words came to minY 357 against a third-down of 341 (the navigation bar ends
  at 116, the tab bar starts at 791); the test allows 30. Tomorrow's page is too short to bring `Measure the wall` a
  third down; it shows under TODO and the test checks it on screen, not its place. The tint has faded by the time the
  screenshot is taken and is not visible in it.
- **Each rule turned to see its test fail, then put back** (`git checkout --` on the product file):
  the regular-width guard in `viewDidAppear` removed failed test 1 ("the search not active as it opens");
  `isAvailable` always true with the tap guard gone failed the loop test ("the loop takes no tick"); the `.one` button
  opening nothing failed the line test ("the Today tab"); the menu's items reversed failed the menu test ("in link
  order", 442 not less than 400); the `.words` case drawn as a button failed the Errands test ("no button of it").
  The selected trait removed did NOT fail: the checkmark accessory alone reads as selected to XCUITest.
- **Seen and not fixed:** at the largest size every Tasks `Blocked by` line is cut to `Blocked b…` (`Hang the shelf`,
  `Mount the mirror`, `Sand the door`; none has a tag): the titles wrap, only the line is cut, its column ending before
  `⋯`. The picker's reason stands at the row's trailing end (the value cell), not under the words; `native-system.md`
  says so now. The popover at regular width is not shown: this simulator is compact only.

### Task 9

## The fix wave after the whole-branch review

Built on `claude/native-1e3b-fix` from `c55bba33`. Each code fix was red first; the tests that only add a check and the
docs are exempt. Every claim of a frame or a pixel was measured before the fix.

- **A1. A picked option is always available.** Available is `why == nil || isPicked(option)`
  (`BlockerPickerModel.isAvailable`, read by the view controller's `isAvailable` and `configure`); the reason and the
  tertiary colour are drawn only on an option not picked. Red: `a_picked_option_that_now_closes_a_loop_stays_available`
  failed on the ticked row's reason, colour, `shouldSelectItemAt`, the untick's change and the checkmark.
- **A2. The `Blocked by` line wraps at the accessibility sizes.** `lineWords` takes no line limit and fixes its
  vertical size there; below them it is one line cut at its end, as before. Measured: (i)
  `the_line_as_a_control_moves_nothing_drawn` byte-identical at Large (bank's row 59.0) and at AX3 (357.0), the control
  equal to the words; (ii) the target at the five sizes (`TasksVoiceOverTests`, on request): bank's 45.0, 45.0, 47.0,
  47.33 and 157.67 tall from ExtraSmall to AccessibilityXXXL, bike's menu 45.0, 45.0, 47.0, 47.33 and 105.33; (iii)
  the `.several` menu's label wraps: bike's label ink at AX3 133 rows tall, 12 at Large; (iv) the kept placeholder:
  with the least change only, paint's row at AX3 went from 512.67 (the line wrapped) to 304.67 when the line was taken
  away, so the rows below moved; the kept line now holds its old words, hidden (`BlockedControl.kept(String)`,
  `State.keptBlocked` a map of words), and the row stays 512.67. Bank's row at AX3 grew from 252.67 to 357.0, its line
  three bands of ink (a footnote line there is 52.5 points; at Large one band, 15.5). Screenshots at the largest size on
  3749: `rows-with-lines-largest-text.png` (`Hang the shelf`'s `Blocked by 2` on two lines under its words) and
  `rows-with-lines-largest-text-lower.png` (`Blocked by Buy paint` on two lines, `Blocked by Fix the door` on three),
  none cut.
- **A3. A sheet reopened is a new ask.** `TasksAsked.opening`, the count of sheets presented
  (`TasksViewController.sheetsPresented`, bumped in `presentSheet`), so a sheet opened again while the closing reading
  is out never equals the earlier ask. Red: `a_picker_reopened_while_the_closing_reading_is_out_is_filled` and
  `an_editor_reopened_while_the_closing_reading_is_out_is_handed_its_reading` each waited out for the reading.
- **A4. A blocker's line whose day page went to Trash** says `Couldn't find that line` at the first draw, the jump
  consumed once (`DayViewController.takePendingJump`, only for a jump `openLine` set; an events row's jump to a day
  with no live page keeps §14.7's silence, `that_day_with_no_live_page_shows_its_empty_state_and_nothing_more`). Red:
  `a_blockers_line_whose_page_went_to_trash_says_couldnt_find_that_line` failed on the notice.
- **B1 to B6.** Tests added; each guard turned (on the product files, put back with `git checkout --`) and its test
  seen to fail: `accountResets == resets` removed, the dismissal test sent a command; the owner check after the await
  removed, the mid-send test said a notice; the row's line made from one blocker fewer, the hosted line test timed out;
  `isPicked` by `String.contains`, the two-forms test ticked both; the reading closing on a to-do not open, the
  completed-elsewhere test lost its picker; the Questions 15 guard removed, Cancel with nothing typed filtered and
  reloaded. In the UI test, the row's own `Blocked by Order tiles` is read after `Done` and gone after `Undone`;
  `test_the_blocker_picker_looks` ends each ticked look with the app ended and closes one picker with `Done` and no
  tick, the links read before and after.
- **C1. The cost.** `TypingFeelTests` gained the 10- and 300-line keystroke with the linked fixture's 602 links. Run
  alone after a warm-up, twice, before the wave (load 6.4 and 7.9) and after it (load 6.8 and 8.7), medians in ms:

  | | 300 lines | 300, links | 10 lines | 10, links | `Open` | state, `Open` | picker | state, picker open (150) | first show | keystroke | title changed |
  |---|---|---|---|---|---|---|---|---|---|---|---|
  | before 1 | 9.352 | 9.078 | 4.253 | 4.295 | 51.129 | 130.137 | 8.442 | 147.610 | 9.025 | 8.973 | 9.351 |
  | before 2 | 8.760 | 9.278 | 4.327 | 4.325 | 48.888 | 129.293 | 8.375 | 143.292 | 8.677 | 8.626 | 9.148 |
  | after 1 | 9.060 | 9.086 | 4.177 | 4.144 | 53.331 | 128.532 | 9.447 | 148.494 | 8.613 | 8.841 | 8.787 |
  | after 2 | 8.994 | 9.098 | 4.275 | 4.221 | 52.517 | 122.956 | 8.162 | 144.169 | 8.169 | 7.876 | 8.511 |

  The 10-line bar (4.0065) is missed in every run, with links and without alike; the same miss on `86cdaf1a` under the
  same load ruled it the machine's (the controller's ruling). Every other bar is met in the counted runs; the links
  cost nothing measurable. The warm-ups (not counted) read the picker-open state at 162.1 before and 171.9 after.
- **D1 to D3.** The walk's debug `print` gone; `hasSameCodeUnits(as:)` documented for public callers;
  `Ink.ofEveryCellClippedOrNot` notes it is not valid with a safe-area inset.
- **E.** §17.4, §17.6 to §17.10 of `native-phase-1.md` carry "As built (1e.3b)" notes; `native-system.md`'s
  `Blocked by` line, third group and repeat mark entries; Questions 9's priorities and Task 6's first decision
  corrected; the Status line.

### Left after the fix wave

- `Done` tapped with a second finger during an interactive swipe, and a swipe then cancelled, may leave the sheet up
  with nothing behind it; the repeat editor has the same shape. For Brian's eye.
- A to-do he ticked and then deleted elsewhere cannot be seen or unticked (no chips, D40); `Done` says `Not done`.
- Owners and held ids compared with `String ==` in the Tasks screen's older paths (`sheetStartable`, `send`, `undo`,
  `choseInSheet`, `held`, `acting`, `takePendingJump`): unreachable with the server's ids; one sweep later.
- The UI test cannot see a selected trait removed (the checkmark reads as selected); the hosted tests pin it.
- The day page's tint on the opened line: asserted by hosted tests, on no screenshot.
- The popover at regular width, landscape: not shown on this simulator.
