# Native app, phase 1e.3c (the day page's row: `Repeat…`, `Blocked by…`, its mark and line as controls): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On a day page, an open to-do's row offers what the web's phone layout offers and Tasks already has:
`Blocked by…` (or `Blocked by 2…`) and `Repeat…` (or `Repeat · Every week…`) in the row's third group, after `Cancel
task`, in its four ways in (the circle's menu, ⌘/, VoiceOver's custom actions, the swipe's `More`), opening the blocker
picker and the repeat editor over the day page, with their notices and `Undo`, by the one implementation Tasks uses. The
row's repeat mark opens the repeat editor; its `Blocked by` line opens a blocker's line (one), or a menu of them
(several), on the page shown at once or on another day page at its first draw; neither takes the caret, the keyboard
or a selection, and nothing drawn moves. Typing is as fast as main's.

**Architecture:** The web composes the third group once, in a pure `rowThirdGroup` in `task-lists.ts`, with its shared
cases `fixtures/core/rows/third-group.json` (Task 1, its own pull request). The Core gains `RowMenu.thirdGroup`, lifts
`TaskLists.Blocker` to `Blocker` and `todoLine` to `Blockers.line(of:index:)`, and gives `RowFacts` the row's
`repeatName`, `repeatLabel`, `blockedByLabel` and `blockers` (Task 2); the day row's menu is not changed there. The
two sheets' presentation, models, sends, closing and reading intake move out of `TasksViewController` into
`RowSheets`, Tasks forwarding, every Tasks test unchanged (Task 3). The marks line's layout is replicated by
`MarksReplica` (TextKit 2) and measured against the label's ink before anything is built on it (Task 4; Task 4b, D52's
fallback, only if M1 fails). `TodoBlockCell` gains two transparent controls placed from the replica, the marks
element split in three, and the line's own report path `onLineRequested` (Task 5). The day screen appends the group in
`RowFacts.of`, answers `.editRepeat` and `.pickBlockers` through `RowSheets` with a day site, a reader of its own and
the hand-over before present (Task 6), and opens a blocker's line through `openLine(_:on:)` (Task 7). The cost is
measured turn about against main (Task 8), seen on the simulator against 3749 and recorded (Task 9); Task 10 is his.

**Tech Stack:** As 1e.3b: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest, TextKit 2
(`NSTextLayoutManager`, `NSTextContentStorage`) for the replica only. TypeScript in Task 1 only (`src/components/`,
`scripts/export-core-fixtures.ts`, `tests/`). No change to `src/` after Task 1; no new command; no new string.

**Spec:** `docs/design/native-phase-1.md` §18 (18.1 to 18.14; D52 to D66 and M1 to M6, delegated by the user to the
controller and standing as revised after its review; each remains a ruling he may overrule, with its cost if wrong),
with §17 (1e.3a, 1e.3b) behind it. `docs/plan/native-phase-1e1.md`'s, `native-phase-1e2.md`'s,
`native-phase-1e3a.md`'s and `native-phase-1e3b.md`'s Global Constraints, Corrections, "Cost, measured", "Decisions
made while building", fix waves and "Left after" bind here too. Where any of these disagrees with the code, the code
wins, and this plan says so under Corrections.

**Branch:** this plan was written on `claude/native-1e3c-plan`, cut from `370f25b0` (§18 as revised, on main after
slice 1e.3b's fix wave, `f871e51f`). **Two pull requests**: Task 1 alone (it touches `src/` and deploys), then Tasks 2 to
9 (with 4b only if M1 fails) on a branch cut from main once Task 1 is merged.

**Status (2026-12-07):** Tasks 1 to 9 built. A day row's `Repeat…` and `Blocked by…`, its repeat mark and its
`Blocked by` line seen on the simulator against 3749 by real touches (`DayRowSheetsUITests`), screenshots in
`tests/evidence/native-phase-1e3c/`. The simulator pass found that a real tap on the repeat mark opened nothing (the
hosted tests had sent the control's event by hand); fixed in Task 9 (its Decisions). Not shown: the controls after a
rotation (the simulator did not turn the app) and the popover at regular width. M4 run in a window on the simulator;
Task 10, on his data and with VoiceOver on a device, is not done.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its tests are seen to fail before the code step and committed with it,
  as 1e.3a's Task 1; the shared cases are generated); Task 3 (code moved, behaviour unchanged: every Tasks suite's
  counts before and after stand for the red); Task 4's M2 (a printed measurement, recorded; M1's tests ARE red first,
  naming `MarksReplica` before it exists); Task 7's two list-level repeat tests (green at once on the merge of 5 and 6,
  each seen to fail once with the rule it pins turned the other way, a change not committed, recorded); Task 8
  (measurements: each new bar is shown to fail once with its limit turned to 0.001 ms, a change not committed); Task 9's
  looks and UI tests (green at once: each UI test seen to fail once against the rule it pins turned the other way, a
  change not committed); Task 10 (his checks). **A red commit that does not compile is the accepted form of red in the
  Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load. Neither
  command writes a page; a sheet from a day row opens only after his words are handed over (D63), so a to-do typed a
  moment ago is the server's before anything is sent for it. Nothing of the save path changes.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`. `DaythreadSync`
  never imports UIKit. **`Blocker`, `Blockers.line`, `RowMenu.thirdGroup` and `RowFacts`' new values hold strings, ids
  and dates only: nothing of UIKit.**
- The server stays the authority. **No change under `src/` after Task 1**, and Task 1 changes no behaviour of the web.
- **Nothing predicted is stored as the server's** (D36): each sheet's change is sent once and waited for, not through
  the outbox; the row's marks change with the reading that holds the answer.
- **A command goes only to the account it was built for**: every send names the owner its sheet was opened under, and
  checks it before it goes.
- **One action at a time, for the whole app (§15.6, D8). NEW: in `RowSheets`, `Site.began` is the only code that begins
  an action**, once per send, and `Site.ended` ends it with the answer; no action is held while a sheet is merely up
  (§18.6).
- **Nothing on a keystroke's path, and nothing per row or per day when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first; a new reading goes through `TodoIndex`, built once per state, off the main actor.
  The main actor never compares workspaces** (1e.1's ruling). `RowFacts`' new values are read from the index the marks
  are read from (`linkedBlockers`, `blockers`, `rows(of:)`, `repeatRule`), per row, never by a scan. **The controls'
  rects are computed only when the frames' key, the available width or the secondary guide changes; a keystroke that
  changes none costs one compare** (§18.2, §18.9). The day sheet's reading is off the main actor (D62).
- **NEW: nothing in this slice adds to the Tasks screen's reading.** The Tasks reading with the picker open measured
  143 to 150 ms against its 150 ms bar alone; the lift (Task 3) and the Core's lift (Task 2) change no work of
  `TasksViewController.readReading` or `TaskLists`, and each measures it turn about with main.
- **`DayGuests.place` parses the shown page at most once per state, and not at all when there is nothing to place.** No
  task here touches it.
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).**
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** Task 7's jump is `takePendingJump`'s, unchanged.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test,
  `ui-test.sh`) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`, the lock being the
  directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (this Mac has no `timeout` command): ten minutes for a suite, thirty for one
  `ui-test.sh` class alone, sixty for the whole `ui-test.sh` run (about 41 minutes): a failed async XCTest can hang
  holding the lock. A typing measurement counts only from a run during which no other build ran.** The lock's command
  is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths. **A UI test puts no
  wait, scroll or screenshot before a step that must happen while an alert or a notice shows.**
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour); a builder who would start one then
  waits for 01:00.
- **A UI test reads a notice while the sheet is still up when the design allows it, and taps `Undo` at once after the
  sheet goes**: the picker's notice comes only after the sheet goes, so its test asserts the notice and taps `Undo`
  with no other wait, scroll or screenshot between `Done` and `Undo`.
- **CI's compiler is Xcode 26.6 (local 27.2).** It rejects a constant named after a function its own initialiser calls
  inside `#require` or `XCTUnwrap` (name the constant differently; `marks`, `cell`, `line`, `facts`, `group`, `menu`,
  `rects`, `item`, `sheet`, `reading` are fixtures' or types' names in this slice); it refuses a detached task that takes
  a value bound by a loop's tuple pattern (bind through a function's parameter); **NEW: it refuses a
  `Task.detached { … }.value` written inside a test function: the detached call goes in a function of its own.** The
  controller reads CI after every merged task.
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`), which count the main actor's time;
  never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to be on screen with a bounded
  predicate expectation; it never reads a frame once right after `waitForExistence`.** The one exception: `turns()`
  asserts an ABSENCE only, and only after a positive wait in the same test. **`Task.sleep(for:)` is never used for a
  wait that may be cancelled**: `SyncEngine.sleep` is.
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives.** Script an answer
  only after every earlier call was sent and answered, or is deliberately held: wait for it in `server.sent` before
  scripting. **Fake sleeps and held readings are never numbered by arrival where two can race.** The hand-over before a
  day sheet (D63) is a save: a test scripts the sheet's send only after the save is in `server.sent`.
- **A hosted test cannot see a tab switch, a presentation or an appearance inside a synchronous `layoutIfNeeded`.** It
  waits turn by turn (`soon`) for the screen's own flag (`presentedViewController`, `sheets.sheetsPresented`, the day
  screen's `pendingJump`, `sheetComing`), forces nothing, asserts in that turn, and is shown to bite with the rule
  turned off (a change not committed, recorded under "Decisions made while building").
- **A count of work proves a cost rule, never a time.** The cell keeps `replicaLayouts` (the replica run) and the tests
  bound it; the day screen keeps `indexesBuilt` as now; the day sheet reader's `readingsStarted` as built.
- **An alert's or a sheet's action is reached in a hosted test through the shared helper beside `select` in
  `native/Tests/CalendarScreenTests.swift`** (`alertAction(_:on:)`, `chooseInAlert(_:on:)`). **A menu's item in an
  editor test is reached through `menuItem(_:_:)` and `performWithSender(nil, target: nil)`, as `RowActionsTests` do. A
  test's fixture that closes a window first dismisses what is presented.**
- **What UIKit does on screen is MEASURED on the simulator before it is fixed. A reviewer's or a brief's claim about a
  frame, a pixel or what VoiceOver reads is measured before it is fixed (this plan's own claims included: M1, M2, M3,
  M4); a builder who measures a premise false stops and reports the numbers**, changing nothing that rests on it.
- **An on-request test that measures an element asserts which element it measured** (its accessibility label or trait,
  the symbol or the words it draws).
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift` (`SeededServer.require`,
  `requireSoon`) and the seed-changed mark (`markSeedChanged(_:page:)`, the page `repeats-seed-changed`), so a restore
  that does not land stops its class. A UI test never types a date word: every expected word comes from the server's
  today (`Wrapper.today()`, `Words`).** **NEW: a new UI class uses 3749's seed unchanged; every writing UI test restores
  the server, and a failed restore stops the class.**
- **NEW: a UI test that ticks and must write nothing on a read-only seed row ends without `Done`** (the picker sends
  on its way out whatever changed: such a test unticks what it ticked, or ticks nothing, and leaves by `Cancel` or a
  swipe with nothing changed; the read-only rows are `Call mum`, `Water the fern`, `Take vitamins`).
- **A test that flips process-wide or device-wide state runs only on request and puts back what it found**
  (`TasksVoiceOverTests`, `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`; this slice's M4 test the same way).
- **Whatever a task sets on the shared simulator for the whole device (the text size, the appearance, the orientation)
  is put back (`content_size large`, `appearance light`, portrait) as its last step, inside the lock, pass or fail.** A
  UI test prefers the app's own launch arguments (`-UIPreferredContentSizeCategoryName …`).
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`endTheAppFirstWhenDone`'s pattern). A UI test that
  writes anything leaves the server as it found it and waits for the server to hold it so.**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence.**
- **NEW: the typing budget is judged turn about (§18.9), never from runs before and after.** Main (in a detached
  worktree, `git worktree add --detach`, carrying the same test-only patch where the head adds a fixture, never
  committed there) and the head are built once each, with their own derived data, and run alternately, main then head,
  three pairs, in one taking of the lock with nothing else running. **The spread** is the largest difference between
  main's three pair medians. A miss is the slice's only when the head's median exceeds its pair's main by more than the
  spread; main over a bar where the head is within the spread is the machine's, recorded with the numbers. A slice's
  miss stops the plan. **A builder who meets a missed bar anywhere runs this control first: main in a detached worktree
  in its scratch folder with its own derived data, the same tests, three rounds turn about inside the lock, and reports
  both.** This machine ran at load 7 to 21; main itself missed the 10-line bar (4.0065 ms; the 300-line bar is 10.56 ms).
- **The Native CI job takes 35 to 55 minutes (limit 70) and stops at its first failing step. A new push cancels the
  run in progress.** Push a head only when its own suites pass locally; do not push twice in a row to see a later step.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **`set-todo-repeat` and `link-tasks` WRITE on the server: everything in this plan runs against
  the tests' fake server (`TestServer`) and the seeded local servers only (3749 is this slice's); nothing runs against
  production. The writes on his real workspace are his to make (Task 10).**
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name** (Order and independence).
- **Two tasks built side by side never append to the same place in this plan**: each builder writes its entry under its
  own heading in "Decisions made while building" and "Cost, measured", already present and empty below, and nowhere
  else in this file.
- **NEW: a builder writes its report at its own worktree's root** (`REPORT-task-<n>.md`, not committed), and hands back
  its path with the summary.
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …`, English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after, quoted.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN (pixels with a sentinel colour, or ink present), not only frames the code
  computed.** **NEW: every new line of text in a row is looked at on the real screen at the largest text size** (the
  pressed look, the line's menu, a sheet's notice over the day page).
- "Today" is the app's today (`AppModel.today`), never the device's clock. "Now" is the model's clock
  (`AppModel.now()`), which tests set.
- Every on-screen string is one that exists (§18.5), verbatim (the table below). `docs/design/native-system.md` gains,
  in the task that first shows each, only the paragraph under the bullet or row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented** (§18.1's
  anti-goals: no control inserted into the row's stack, no row grows for a control, no constraint changes on a
  keystroke, nothing drawn changes byte for byte when nothing is pressed). **Anything at the largest text size, a menu,
  a sheet, a popover and anything translucent is judged on the simulator's real screen, by the builder AND described
  plainly. Real-screen screenshots: default and largest size, light and dark, compact width, of the seeded world
  only; the popover at regular width is NOT shown on this simulator and each such task says so plainly.**
- `SchemaV2` of the local store does not change. Nothing of a sheet, a reading or a control's rect is stored.
- **Ids are compared by UTF-16 code units everywhere in this slice** (1e.1's rule): in the Core through `CodeUnitKey`
  and `hasSameCodeUnits`, in the UI through `utf8.elementsEqual` / `utf16.elementsEqual` or the Core's answers, never
  `==` on `String`. `Blocker.Line`'s `==` stays the code-unit one.
- **NEW: a sheet reopened is a new ask** (the opening count, `sheetsPresented`, is part of what is asked), on Tasks as
  now and on the day screen; the lift keeps it.
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints):

- **The web:** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0, no output after the command line);
  `npm run fixtures` (regenerates `fixtures/core/`); **fixtures unchanged:** `node scripts/export-core-fixtures.ts
  --check`, also as CI runs it: `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts
  --check` (exit 0 with no file listed as changed). **The web's look:** a dev server from this checkout started as
  `ui-test.sh`'s `start` does, on port 3761 (never 3000).
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData/editor" -only-testing:DaythreadEditorTests/OnScreen/<Suite>`;
  `-only-testing:DaythreadEditorTests` for all of them. **Editor (as CI also runs it):** `cd
  "$ROOT/native/Packages/DaythreadEditor" && swift test` (no simulator; the `OnScreen` suites are compiled out where
  UIKit is absent).
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them.
- **The Tasks suites** (Task 3's before and after, and every task that touches `TasksViewController`): the app unit
  test command with `-only-testing:DaythreadTests/TasksScreenTests -only-testing:DaythreadTests/TasksActionTests
  -only-testing:DaythreadTests/TasksListTests -only-testing:DaythreadTests/TasksBlockerTests
  -only-testing:DaythreadTests/TasksSheetReadingTests -only-testing:DaythreadTests/RepeatEditorTests
  -only-testing:DaythreadTests/BlockerPickerListTests -only-testing:DaythreadTests/AppTabBarTests
  -only-testing:DaythreadTests/OffMainReaderTests`.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog 30
  minutes); the whole run `"$ROOT/native/scripts/ui-test.sh"` (watchdog 60 minutes).
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10` (and, from Task 8, the two marked
  tests below), always turn about (Global Constraints). **The Tasks reading with the picker open:** the app unit test
  command with `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` and
  `-only-testing:DaythreadTests/TypingFeelTests/test_the_tasks_reading_with_the_picker_open_on_a_large_workspace`.
- **VoiceOver's order (on request):** `TEST_RUNNER_DAY_ROW_VOICEOVER_ORDER=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/RowVoiceOverTests` (Task 9's M4).

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` (Swift Testing's own line) with no `failed`; for `--check`, exit 0 with no file listed as changed; for
`npm test`, `# fail 0`; for a budget, every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`, judged turn
about.

### The strings this slice shows

None new (§18.5). The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Where | Words | Source |
|---|---|---|
| A day row's third group; the swipe's `More`; VoiceOver's custom actions | `Blocked by…`, `Blocked by 2…`, `Repeat…`, `Repeat · Every week…` | `blockedByLabel`, `repeatMenuLabel` |
| The repeat control's accessibility label | `Repeats every week` (the rule's mark name) | `repeatMarkName` |
| The line control, its menu (exist as words) | `Blocked by Buy paint`, `Blocked by 2`; the blockers' titles | `blockedByWords`, `blockers.tsx:45-47` |
| The two sheets over the day page, their notices, `Undo` | every word of §17.14's tables | 1e.3a, 1e.3b |
| A blocker's line gone by the jump (exists) | `Couldn't find that line` | §14.7 |
| The notice (exist) | `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | §11.5 |
| Kept | every string of 1c's to 1e.3b's tables, unchanged | |

## Corrections to the spec made by this plan

- **A done or cancelled row draws no `Blocked by` line, so it has no line control** (D56 says "the control is on every
  to-do row that draws the line, whatever the row's status", and §18.4 and §18.11 name a done row's line and the test
  `the_line_reports_its_line_while_actions_are_held_on_a_done_row`). A link is in force only while the BLOCKED to-do is
  open (`TodoIndex.readBlockers`, `TodoIndex.swift:253-254`, `blocked.status == .open, blocker.status == .open`; the
  web's `blockedNow` the same through `finished(blocked)`), so `RowFacts.blockedBy` is nil on a done or cancelled row
  and the web's `BlockedMark` draws nothing there either. That test is replaced by
  `a_done_or_cancelled_row_draws_no_line_and_no_control` (Task 5). The line's own report path (not `RowRequest`) still
  stands: it is needed for the line while actions are held (D66), which `the_line_reports_its_line_while_actions_are_held`
  pins.
- **The editor's list has no delegate: it reports through closures** (`DocumentViewController.onRowAction`, `onTick`,
  `onGuestAction`). §18.4's "the list's delegate gains `lineRequested(rowID:line:)`" becomes a closure:
  `DocumentViewController.onLineRequested: ((_ rowID: String, _ line: Blocker.Line) -> Void)?`, fed by a cell callback
  `onLineRequested` given at `configure` (Task 5).
- **The web's `rowThirdGroup(ws, task)` gated on `open` cannot be called by `tasks-screen.tsx` unchanged**: the Tasks
  screen composes the group for any row it lists (a held done row included, `tasks-screen.tsx:123`). Task 1 adds one
  pure `thirdGroupLabels(ws, task)` (the two labels) that all three callers use; `rowThirdGroup(ws, task)` is
  `task.status === 'open' ? listRowThirdGroup(thirdGroupLabels(ws, task)) : null`, called by `page-editor.tsx`'s `⋯`
  and `phoneRowBar`; `tasks-screen.tsx` calls `listRowThirdGroup(thirdGroupLabels(ws, task))`. Behaviour unchanged at
  all three: `page-editor.tsx:292` reads the repeat from `seen` only when open, and when the stored status is open but
  `seen` is not, `rowMenu` gives no model and no `⋯` is drawn, so reading the repeat from the stored to-do changes
  nothing drawn.
- **`rows/third-group.json`'s cases carry `pageId`, `blockId`, `today` and `menu` besides §18.4's `{ name, workspace,
  taskId, group }`**: the Core reads each case through `RowFacts.of` on the row the case names (as `rows/marks.json`
  does), and `menu` (`rowMenu(...) !== null` for that row) says whether the row has a menu at all, since a row with no
  menu shows no group whatever `rowThirdGroup` answers.
- **`RowSheets.Site.anchor(taskId)` cannot place a Tasks popover**: Tasks anchors on an ITEM (`anchorRect(of:
  TaskLists.ItemID)`; one to-do may be listed twice). The anchor is given per presentation (`RowSheets.Anchor`, a view
  and a rect closure), by Tasks from the item and by the day screen from `document.sourceRect(ofRow:)`.
- **`RowSheets` keeps its own count of `dismissAll()` for `Done`'s completion guard**; Tasks keeps `accountResets`
  (tests read it) and calls `sheets.dismissAll()` from `accountChanged()`. §18.6 names neither.
- **The opening check of a day sheet's reading is the day screen's**: `RowSheets.read` keeps Tasks' check (the reading
  was asked for the sheet open now, `read.asked == sheet`, unchanged); the day screen forwards a reading only when its
  `DaySheetAsked.opening` equals `sheets.sheetsPresented` (`a_day_sheets_reading_for_an_earlier_opening_is_applied_to_nothing`).
- **The repeat control's report cannot be tested through the list before the group exists** (§18.12 puts the control
  in task 5 and the group in task 6, side by side; `reportRowAction` refuses an action the menu does not hold). Task 5
  tests the control at the cell (`configure(… onRowAction:)` given a recorder, as `RowActionsTests:528` configures a
  cell); `a_tap_on_the_repeat_control_reports_edit_repeat_and_keeps_the_caret` and
  `…_while_actions_are_held_reports_nothing` at the list, and the repeat mark presenting the editor on the day screen,
  are Task 7's, on the merge of 5 and 6 (exempt, green at once, each shown to bite).
- **`TypingFeelTests` types into a paragraph, not a to-do row**: line 150 of 300 and line 5 of 10 are paragraphs (`index
  % 3 == 1` makes a to-do), so M5's "a to-do row holding the repeat mark and a `Blocked by` line of two" needs the typed
  line made a to-do row with a weekly repeat and two blockers on the same page: a `marked` variant of `typingWorkspace`
  and two new tests (Task 8), the test-only patch main carries. The linked fixture's `602` links become `604` in that
  variant only.
- **M1 measures the code Task 5 uses**: the replica is built in Task 4 as `MarksReplica` (internal, DaythreadEditor),
  red first, not a throwaway harness; Task 5 calls it from the cell.
- **`native-parity.md:32` is the Tasks row** (its `Blocked by` line), unchanged in meaning; only its cross-reference to
  the day row's absent line changes (Task 9). The day row's entries are `:64-65`.
- **Task 5's text "a line on a document page is a line, as on Tasks" was wrong and is overruled** (Task 5's
  `several_are_a_menu_with_an_unopenable_one_disabled`, which had `Grout`'s item, on a document page only, enabled; and
  Task 5's Decisions entry that followed it). D56 holds: a blocker whose line is not on a live day page is plain words
  on a day row (no control, no button trait), and its item in the menu of several is disabled, as on the Tasks row. The
  day row decides it by the same property the Tasks row does, `Blocker.opens` (nil unless the line's `day` is set), not
  by having a line (Task 7, Fix round 1).

## Questions the plan raised (decided; the controller may overrule any)

1. **The web's helper is two functions, `thirdGroupLabels` and `rowThirdGroup`** (Corrections). *Alternative:* one
   `rowThirdGroup` with an `anyStatus` flag. *Cost if wrong:* a flag in a pure function; none to a person.
2. **The shared cases' shape adds `pageId`, `blockId`, `today`, `menu`** (Corrections). Eight cases, §18.4's: `open`,
   `repeats` (weekly), `no-words`, `no-words-repeats`, `two-linked-one-done`, `done` (null), `cancelled` (null),
   `set-aside` (paused). *Alternative:* a synthetic plan row built by the Core test. *Cost if wrong:* the Core test
   would read a row the web never drew.
3. **`TaskLists.Blocker` becomes Core's top-level `Blocker`, with `public typealias Blocker = DaythreadCore.Blocker`
   inside `TaskLists`**, so every existing `TaskLists.Blocker(taskId:words:line:)` in tests and the app compiles
   unchanged. *Alternative:* rename every use. *Cost if wrong:* one alias to remove later.
4. **`RowFacts` of a to-do the workspace does not hold** (`a_to_do_the_workspace_does_not_hold_has_no_facts`): `repeatName`
   nil, `repeatLabel` nil, `blockedByLabel` `Blocked by…`, `blockers` []: no menu exists there, so none is read.
   `repeatName` is set only when the to-do is open (as the `.repeats` mark). *Cost if wrong:* none drawn.
5. **`RowFacts`' new values are part of its `Hashable`**, so `MarksKey` and the list's `ListReading` see a change of a
   label or a blocker's line and redraw the marks (§18.4: a blocker's line moving moves the frames). A link added to a
   DONE blocker changes `blockedByLabel` (`Blocked by 2…`) and redraws a row whose marks did not change: rare, and one
   reconfigure. *Alternative:* keep the labels out of the equality. *Cost if wrong:* a stale menu label.
6. **The replica is `MarksReplica`, a value type with a static `rects(of:width:lineBreakMode:numberOfLines:)`** returning
   the attachment's rect, the `Blocked by` paragraph's and the marks paragraph's (for `marksElement`), in the guide's
   space. One `NSTextLayoutManager` per call, made and let go (no per-cell TextKit objects kept). *Alternative:* a
   layout manager kept per cell. *Cost if wrong:* a 1 ms bar at the largest size (Task 8 measures).
7. **The controls**: `repeatControl` a `UIControl` subclass (`MarksControl`, no title, its pointer region the glyph's
   rect); `blockedControl` a `UIButton` with no configuration drawn (clear: `UIButton.Configuration.plain()`, empty
   title, `background` clear), `showsMenuAsPrimaryAction` for several. Both `isAccessibilityElement = false`: the
   elements are separate `UIAccessibilityElement`s (`repeatElement`, `blockedElement`) so VoiceOver reads them with the
   labels §18.3 gives, framed on the parts' rects. *Alternative:* the controls as the elements. *Cost if wrong:* the
   element frame would be the grown touch area, not the words.
8. **The pressed look's key**: `MarksKey` gains `pressed: PressedPart?` (`.repeatMark`, `.blockedBy`); the frames' key
   (`FramesKey { facts, regularWidth, contentSize, legibilityWeight, width, guide identity }`) does not, and dimmed is in
   neither frames key (a colour). `replicaLayouts` counts replica runs; a press and a release leave it unchanged.
9. **D53's areas are stated in points per size after M2** (Task 4 records them; Task 5's tests read the recorded
   numbers as their expected values, within 0.5).
10. **`RowSheets` is one class for both sheets** with the Site's closures; Tasks keeps the forwarding members by their
    current names and kinds (`sheet` with its setter, `sheetReading`, `repeatEditor`, `repeatNavigation`,
    `blockerPicker`, `blockerNavigation`, `sheetsPresented`, `presentRepeatEditor(for:)`, `presentBlockerPicker(for:)`,
    `closeRepeatEditor()`, `closeBlockerPicker()`, `presentationControllerDidDismiss(_:)`, `sendRepeat(_:editor:)`,
    `presentSheet(_:for:)`, `sheetStartable(owner:)`). *Alternative:* change the tests to reach `screen.sheets`. *Cost
    if wrong:* forwarding members to remove later; changing the tests would lose the lift's proof.
11. **The day screen's `began`** refuses in silence when `model.actionIsOut`; otherwise sets `actionOut = .row(rowID)`
    (its `didSet` begins the model's action), withdraws `Undo` and clears `noticeOf`. `ended` sets `actionOut = nil`.
    `answered` says the notice through the day screen's `say(_:of:pageId:date:owner:)` only while the page shown and the
    owner are those the send named (as `run` does).
12. **`DaySheetAsked { sheet: TasksSheet, opening: Int }`**, `Equatable`, `Sendable`, with `TasksSheet`'s code-unit
    `==`. The reader is asked on opening and at each `showDay()` while a sheet is up; never otherwise.
13. **`OffMainReader` gains `forget()` and `lend`**: `forget()` drops `lastIndex` and `shown` and resets the asks (as
    `accountChanged()` does, without bumping its reset count); `lend: (@MainActor () -> (workspace: Workspace, index:
    TodoIndex)?)?`, an init parameter defaulting to nil, consulted at a read's start only when `lastIndex` is nil and
    the lent workspace's owner is the drawn one, its index passed as `previous`. Tasks passes none (unchanged).
14. **The presenting guard `sheetComing`** is a `Bool` on the day screen; while true, `rowRequested`, `More`'s items, a
    control's report and `openLine` from the line all do nothing. Released before present, and on any refusal.
15. **The editor's first fill on the day screen** reads `RepeatEditor.Value.of(taskId:index:today:weekStartsOnMonday:)`
    from the day screen's newest index (`todoIndex(of: model.workspace)`, the one the row's facts came from after the
    hand-over), `shownAt` the model's `state.published`, nothing awaited.
16. **The line's check on the day screen** reads the row's facts from the list's newest reading (`document`'s facts of
    the row, as `rowStillOffers` reads them: `RowFacts.of` on `workspace.drawing(draft:of:)` with `indexForATap`) and
    accepts the line only when one of its `blockers` has an equal `line` (`Blocker.Line`'s code-unit `==`).
17. **The day row's `More` on a past day** gains `More` with `Blocked by…` and `Repeat…` (D60); its swipe becomes
    `["Bring to today", "More"]`.
18. **The UI class lives in a new file `native/UITests/DayRowSheetsUITests.swift`**; the shared helpers of
    `RepeatBlockerUITests.swift` (`reach`, `onScreen`, `landed`, `restoreWhenDone`, `putTheSeedBackWhenDone`,
    `putTheLinksBackWhenDone`, `endTheAppFirstWhenDone`, `keepScreenshot`, `swipeMore`, `openSwipe`, `tapUndo` and the
    `SeededServer` extension) move to `native/UITests/RepeatsSeed.swift`, their access widened from `private`/
    `fileprivate` to internal and nothing else; `RepeatBlockerUITests` is run before and after the move.
19. **M4 is an on-request editor test** (`RowVoiceOverTests`, `TEST_RUNNER_DAY_ROW_VOICEOVER_ORDER=1`), reading the
    cell's elements and their frames in screen space in order; VoiceOver itself by hand is Task 10's.

## Review Focus

The five ways this slice is most likely to go wrong for a person, which §18 implies and no other test would exercise,
each pinned by a test in the task that owns the code:

1. **The controls drift from what is drawn**: after a keystroke, a reuse, a rotation, a size change or a new secondary
   guide, a tap on the repeat glyph misses or opens the line, or a tap on the words opens a sheet. Pinned in Task 5 by
   `a_keystroke_that_keeps_the_marks_does_not_move_the_controls`, `a_new_secondary_guide_is_taken_by_identity` and
   `the_repeat_control_covers_the_marks_attachment` (after reuse and after a rotation, by M1's rule).
2. **A sheet opens for a to-do the server does not have, or twice**: a row typed a moment ago, or a second ⌘/ during the
   hand-over. Pinned in Task 6 by `edit_repeat_for_a_row_just_typed_waits_for_its_to_do` and
   `a_second_request_during_the_hand_over_does_nothing`.
3. **An action held for a sheet's life, or begun twice**: the editor's controls disabled on the day screen, or a send
   refused by its own hold, or Tasks' sends begun by the lift as well as the site. Pinned in Task 6 by
   `no_action_is_out_while_a_day_sheet_is_up`, `each_send_begins_and_ends_one_action` and
   `the_editor_s_controls_are_enabled_on_the_day_screen`; on Tasks by Task 3's suites unchanged.
4. **A sheet outlives its account or its page**: another account drawn, a sign-out, midnight moving the page, a merge
   closing it, and the sheet sends, or the reader keeps a year's index. Pinned in Task 6 by
   `another_owner_drawn_dismisses_a_day_sheet_sends_nothing_and_resets_the_reader`,
   `the_page_shown_changing_dismisses_a_day_sheet` and `a_closed_day_sheet_leaves_the_reader_holding_no_index`.
5. **The line loses his notice or opens a line no longer there**: a tap opening another day while an action is out
   (dropping the notice and its `Undo`), or a stale line opened. Pinned in Task 7 by
   `open_line_to_another_day_while_an_action_is_out_does_nothing`, `a_line_no_longer_shown_by_the_row_does_nothing` and
   `a_line_gone_by_the_jump_says_couldnt_find_that_line`.

## Tasks

### Task 1: The web: `rowThirdGroup`, its three callers, `rows/third-group.json`

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints): the tests are seen to fail in Step 1 and committed with the code.

**Files:**
- Modify: `src/components/task-lists.ts` (`thirdGroupLabels`, `rowThirdGroup`), `src/components/tasks-screen.tsx`
  (`:123`), `src/components/page-editor.tsx` (`:292`'s `⋯` and `phoneRowBar`'s `more`, `:2605`),
  `tests/task-lists.test.ts`, `scripts/export-core-fixtures.ts` (the rows area, after `rows/marks.json`, about line 780)
- Create (generated): `fixtures/core/rows/third-group.json`; regenerated: `fixtures/core/README.md` (one line after
  `rows/marks.json`'s)
- Create (Swift, test only): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/RowThirdGroupCaseTests.swift`
  (the count only: `the_third_group_has_eight_shared_cases`), and `Fixtures.thirdGroupCases()` in `Fixtures.swift`
  (`cases("rows/third-group.json")`)

**Interfaces** (no React; imports carry their `.ts` extension; no `.tsx` file is imported by a `.ts` one):

```ts
// src/components/task-lists.ts gains
/** The two labels of a row's third group: `blockedByLabel(ws, id)`; the repeat's label when the to-do repeats or has
 *  words (`repeatMenuLabel(repeat)`), else null. */
export function thirdGroupLabels(ws: Workspace, task: Task): { blockedByLabel: string; repeatLabel: string | null }
/** A day row's third group: null unless the to-do is open. */
export function rowThirdGroup(ws: Workspace, task: Task): ReturnType<typeof listRowThirdGroup> | null
```

`page-editor.tsx`'s `⋯` group becomes `rowThirdGroup(workspace, t!)` mapped to its items (`blockers` →
`openBlockerPicker(t!.id, taskLine.current)`, `repeat` → `openRepeatEditor(t!.id, taskLine.current)`); `phoneRowBar`'s
the same with its `selected.current = []; setSelectionLabel('')` first; `tasks-screen.tsx`'s becomes
`listRowThirdGroup(thirdGroupLabels(workspace, task))`. The JSX and every element drawn stay as they are.

**The cases** (today `TODAY`, Thursday 2026-11-26; worlds built with `harness()` and the server's own commands; each
case's row a plan row on today's page): `{ name, workspace, pageId, blockId, taskId, today, menu, group }`, `group`
`{ items: [{ label, intent }] } | null`, `menu` `rowMenu(task, role, plannedOn, pageDate, today) !== null`:

| name | to-do | group |
|---|---|---|
| `open` | `Water the plants`, open | `Blocked by…`, `Repeat…` |
| `repeats` | `Water the plants`, weekly from today | `Blocked by…`, `Repeat · Every week…` |
| `no-words` | blank title | `Blocked by…` |
| `no-words-repeats` | blank title, weekly | `Blocked by…`, `Repeat · Every week…` |
| `two-linked-one-done` | blocked by `Buy paint` (open) and `Buy brushes` (done) | `Blocked by 2…`, `Repeat…` |
| `done` | done | null |
| `cancelled` | cancelled | null |
| `set-aside` | paused | `Blocked by…`, `Repeat…` |

The script asserts each against a literal (`expect('rows/third-group: …', …)`) and
`expect('rows/third-group: the cases', cases.length, 8)`.

- [ ] **Step 1:** Tests in `tests/task-lists.test.ts`: `thirdGroupLabels` with and without a repeat, a blank title;
  `rowThirdGroup` null for done and cancelled, equal to `listRowThirdGroup(thirdGroupLabels(…))` for open and paused.
  `npm test`: fails (the names do not exist).
- [ ] **Step 2:** The two functions; the three callers. `npm test`, `npm run typecheck`. Expected: `# fail 0`, every
  existing test unchanged.
- [ ] **Step 3:** The fixture area. `npm run fixtures`, then both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only `?? fixtures/core/rows/third-group.json` and
  ` M fixtures/core/README.md`.
- [ ] **Step 4:** The Core's count test (`Fixtures.thirdGroupCases().count == 8`), then the Core's `swift test`.
  Expected: `Test run with N tests in M suites passed after …`, N one more than before, none failed.
- [ ] **Step 5: Look**: the web's phone layout on port 3761 at a phone's width: a day row's `⋯` (the third group after
  `Cancel task`), the bar's `More` with a row selected, `/tasks`'s `⋯`, each as before. Reported in the pull request.
- [ ] **Step 6: Commit** `feat(native): a day row's third group as one pure function, with its shared cases`.

### Task 2: Core: `RowMenu.thirdGroup`, `Blocker` and its line lifted, `RowFacts`' new values

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/RowMenu.swift` (`thirdGroup`),
  `TaskLists.swift` (`Blocker` moved out, the alias, `todoLine` removed in favour of `Blockers.line`, `menu(of:)` on
  `thirdGroup`), `RepeatRule.swift` (`Blockers.line(of:index:)`), `RowFacts.swift` (the four values)
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/Blocker.swift`
- Modify (tests): `RowMenuTests.swift`, `RowFactsTests.swift`, `RowThirdGroupCaseTests.swift`

**Interfaces:**
- Consumes: `TodoIndex` (`task(_:)`, `repeatRule(of:)`, `blockers(of:)`, `linkedBlockers(of:)`, `rows(of:)`),
  `RepeatEditor.menuLabel(rule:title:)`, `BlockerPicker.label(linkedCount:)`, `RepeatRule.markName`, `CodeUnitKey`.
- Produces:
  ```swift
  // Blocker.swift: TaskLists.Blocker as it is, moved (its code-unit == and hash unchanged)
  public struct Blocker: Hashable, Sendable {
    public struct Line: Hashable, Sendable { public let pageId: String; public let blockId: String; public let day: LocalDate? }
    public let taskId: String
    public let words: String
    public let line: Line?
    public init(taskId: String, words: String, line: Line?)
  }
  extension TaskLists { public typealias Blocker = DaythreadCore.Blocker }

  // Blockers (RepeatRule.swift): todoLine, moved out of TaskLists unchanged
  public static func line(of taskId: String, index: TodoIndex) -> Blocker.Line?

  // RowMenu
  /// The web's `listRowThirdGroup`: `Blocked by…` (with its count), then `Repeat…` when `repeatLabel` is not nil;
  /// untitled; neither destructive.
  public static func thirdGroup(blockedByLabel: String, repeatLabel: String?) -> Group

  // RowFacts gains
  public let repeatName: String?       // the open to-do's rule's markName; nil otherwise
  public let repeatLabel: String?      // RepeatEditor.menuLabel(rule:title:)
  public let blockedByLabel: String    // BlockerPicker.label(linkedCount: index.linkedBlockers(of:).count)
  public let blockers: [Blocker]       // index.blockers(of:) in link order, each with Blockers.line(of:index:)
  ```
  Whatever `Blocker.Line`'s initialiser is as built stays; `Line` keeps `opens` if it has it.

**Rules (the code step):**
- `TaskLists.menu(of:)` builds its third group with `RowMenu.thirdGroup(blockedByLabel: row.blockedByLabel,
  repeatLabel: row.repeatLabel)`; its groups, swipe and more are what they are now (`more` gains the group's items, as
  now).
- `RowFacts.of`: the four values as above; for a to-do the workspace does not hold, nil, nil, `Blocked by…`, []
  (Questions 4). **The day row's `menu` is not changed here, nor `spoken`.**
- No new pass over `workspace.tasks` or `workspace.pages`.

**Tests** (Swift Testing; red first by naming what does not exist):
- `RowMenuTests.the_third_group_is_blocked_by_then_repeat`: `thirdGroup(blockedByLabel: "Blocked by 2…", repeatLabel:
  "Repeat · Every week…")` is one untitled group of two items, `(Blocked by 2…, .pickBlockers, false)`, `(Repeat ·
  Every week…, .editRepeat, false)`; with `repeatLabel` nil, the first alone.
- `RowFactsTests.a_day_rows_facts_hold_each_blockers_line`: `TestWorkspace` with `t` on today's day page blocked by `a`
  (a row on today's page) and `b` (a row on tomorrow's day page), links `t`←`a`, `t`←`b`: `blockers == [Blocker(a,
  "Order tiles", Line(today's page id, a's block id, today)), Blocker(b, "Measure the wall", Line(tomorrow's page id,
  b's block id, tomorrow))]`.
- `RowFactsTests.a_day_rows_facts_hold_each_blockers_line_a_blocker_on_a_document_has_no_day`: `a`'s only row on a page
  of type `document`: its `line.day == nil`, `line.pageId` that page's.
- `RowFactsTests.a_day_rows_facts_hold_its_labels`: a weekly to-do titled `Water the plants` blocked by an open and a
  done to-do: `repeatName == "Repeats every week"`, `repeatLabel == "Repeat · Every week…"`, `blockedByLabel ==
  "Blocked by 2…"`, `blockers.count == 1`; a plain to-do: nil, `Repeat…`, `Blocked by…`, []; a blank-titled to-do with
  no repeat: `repeatLabel == nil`; a done weekly to-do: `repeatName == nil`.
- `RowFactsTests.a_to_do_the_workspace_does_not_hold_has_no_facts` (existing) gains the four defaults.
- `RowThirdGroupCaseTests.the_labels_make_every_shared_cases_group` (arguments: the eight names): for a case with
  `menu` true and a non-null `group`, `RowMenu.thirdGroup(blockedByLabel: facts.blockedByLabel, repeatLabel:
  facts.repeatLabel)`'s items' titles and actions equal the case's labels and intents (`blockers` → `.pickBlockers`,
  `repeat` → `.editRepeat`), `facts` being `RowFacts.of` on the case's row.
- Unchanged, counts recorded before and after: `TaskListsTests`, `RowMenuTests` (but the one added), `RowFactsTests`
  (but those added), `BlockerTests`, every `TodoIndex*Tests`.

**Verification:** Core `swift test` (pass line, no `failed`); the fixtures' `--check` (nothing changed); app unit tests
`-only-testing:DaythreadTests` once (`** TEST SUCCEEDED **`); Mac Catalyst build. **Inside the lock, turn about (Global
Constraints): the typing budget (both tests) and the Tasks reading with the picker open, main (`f871e51f` or main when
this task starts, by commit ID, in a detached worktree in the builder's scratch folder with its own derived data) and
the head, three pairs each**; every median and the spread written under "Cost, measured", Task 2. A head over main by
more than the spread stops the plan.

**Commits:** `test(native): the third group's one function and a day row's labels and blockers (red)`, then
`feat(native): RowMenu.thirdGroup, Blocker lifted, and a day row's labels and blockers in RowFacts`.

### Task 3: UI: `RowSheets` lifted out of Tasks

**Exempt** (Global Constraints): code moved, behaviour unchanged. **What stands for the red: the Tasks suites' counts
before the move and after, quoted, every test unchanged and passing.** No test file under `native/Tests/` is edited
(byte for byte: `git diff --stat <start>.. -- native/Tests` is empty).

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/RowSheets.swift`
- Modify: `TasksViewController+Repeat.swift`, `TasksViewController+Blockers.swift` (bodies move; forwarding stays),
  `TasksViewController.swift` (`sheets`, the site, `accountChanged()` calls `sheets.dismissAll()`, `sheetApplied` and
  `moved` forward), `TasksViewController+Actions.swift` only if a member it calls moved

**Interfaces:**
- Consumes: `AppModel` (`state`, `workspace`, `today`, `now()`, `actionIsOut`, `change(_:taskId:notOvertaking:owner:
  notice:still:)`), `RepeatEditorModel`, `RepeatEditorController`, `BlockerPickerModel`, `BlockerPickerViewController`,
  `TasksSheet`, `TasksSheetReading`, `ReadAt`, `Changed`, `Command.setTodoRepeat`, `Command.linkTasks`.
- Produces:
  ```swift
  @MainActor final class RowSheets: NSObject, UIAdaptivePresentationControllerDelegate {
    struct Anchor { let view: UIView; let rect: @MainActor () -> CGRect }
    /// What a send names and to whom its answer goes.
    struct Sent { let taskId: String; let pageId: String?; let owner: String }
    struct Site {
      let host: @MainActor () -> UIViewController?          // presents and dismisses
      let inWindow: @MainActor () -> Bool
      let pageId: @MainActor (_ taskId: String) -> String?   // Tasks: the to-do's sourcePageId; day: openPage.id
      let began: @MainActor (_ taskId: String) -> Bool       // the only begin of an action
      let ended: @MainActor () -> Void
      let answered: @MainActor (_ changed: Changed, _ sent: Sent) -> Void
      let sayNotDone: @MainActor () -> Void
      let sheetChanged: @MainActor () -> Void                // asks a reading
    }
    init(model: AppModel, site: Site)
    var sheet: TasksSheet? { get set }                       // didSet: sheetReading reset when another, site.sheetChanged()
    private(set) var sheetReading: (sheet: TasksSheet, reading: TasksSheetReading, readAt: ReadAt)?
    var repeatEditor: RepeatEditorModel?;  weak var repeatNavigation: UINavigationController?
    var blockerPicker: BlockerPickerModel?; weak var blockerNavigation: UINavigationController?
    var sheetsPresented: Int
    private(set) var dismissals: Int                         // bumped by dismissAll(); Done's completion guard
    func presentRepeatEditor(taskId: String, owner: String, value: RepeatEditor.Value, shownAt: Int, awaiting: Int?,
      anchor: Anchor) -> Bool
    func presentBlockerPicker(taskId: String, owner: String, subtitle: String, anchor: Anchor) -> Bool
    func present(_ navigation: UINavigationController, anchor: Anchor) -> Bool   // the helper: popover, adapted sheet
    func closeRepeatEditor(); func closeBlockerPicker()
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController)
    func sendRepeat(_ edit: RepeatEditor.Edit, editor: RepeatEditorModel)
    func sheetStartable(owner: String) -> Bool
    func read(_ reading: TasksSheetReading?, for asked: TasksSheet, owner: String?, at readAt: ReadAt)
    func moved(to readAt: ReadAt, shownAskedFor: TasksSheet?)
    func dismissAll()                                        // both dismissed from code, nothing sent; forgets
  }
  ```
  `TasksViewController` keeps, as forwarding members of the same names and kinds: `sheet` (get and set),
  `sheetReading`, `repeatEditor`, `repeatNavigation`, `blockerPicker`, `blockerNavigation`, `sheetsPresented`,
  `presentRepeatEditor(for:)`, `presentBlockerPicker(for:)`, `presentSheet(_:for:)`, `closeRepeatEditor()`,
  `closeBlockerPicker()`, `presentationControllerDidDismiss(_:)`, `sendRepeat(_:editor:)`, `sheetStartable(owner:)`,
  `repeatEditorRead`, `blockerPickerRead`, `dismissRepeatEditor()`, `dismissBlockerPicker()`; and its own `reader`,
  `TasksAsked` (`opening: sheets.sheetsPresented`), `acting`, `accountResets`.

**Rules (the move):**
- **The Tasks site**: `host` self; `inWindow` the reader's; `pageId` `model.workspace?.task(taskId)?.sourcePageId`;
  `began` = `sheetStartable`'s checks already passed by `RowSheets`, then `model.beginAction(for: self)` (false: return
  false), `screenNotice.notice.withdrawUndo()`, `noticeOf = nil`, `acting = taskId`, true; `ended` `model.endAction(for:
  self)`, `acting = nil`; `answered` the guard `model.state.owner == owner, inWindow`, then `screenNotice.say` and
  `noticeOf = Acted(taskId:view:pageId:owner:operationId:)` with the view selected when the send began (the site
  captures it in `began`); `sheetChanged` `setNeedsUpdateProperties()`.
- **The guards, exactly as now**: `presentRepeatEditor(for:)` and `presentBlockerPicker(for:)` keep their checks in
  Tasks (no action out, nothing presented, the owner applied, the reading shown) and hand the value and the anchor to
  `RowSheets`; the editor's send is silent when the owner differs or an action is out, says `Not done · your text is
  kept` when no copy is shown, and is silent when `began` is false; the picker's send is silent when the owner differs
  and says `Not done · your text is kept` when no copy is shown or `began` is false. `Done`'s completion sends only when
  `dismissals` has not moved and no other sheet of its kind is up. A swipe down sends what changed (the picker) or the
  pending `Every` (the editor). `sheetsPresented += 1` at each present.
- `RowSheets` never calls `model.beginAction` or `model.endAction`.
- **What state stays on each screen**: Tasks keeps its reader, `TasksAsked`, `acting`, `accountResets`, `noticeOf`,
  the anchor of an item and the selected view; `RowSheets` holds the sheet asked, its last reading, both models and
  navigations, the opening count and its dismissal count. The day screen (Task 6) keeps its reader, `actionOut`,
  `noticeOf`, `sheetComing` and the row a sheet was opened from.

**Verification:** before any edit, the Tasks suites command (above) on the start commit: counts quoted. After: the same
command, the same counts, all passing; the whole app unit suite `-only-testing:DaythreadTests`; Mac Catalyst build.
`git diff --stat <start>.. -- native/Tests` empty. **Inside the lock, turn about: the Tasks reading with the picker open,
main and the head, three pairs**; medians and spread under "Cost, measured", Task 3. A head over main by more than the
spread stops the plan.

**Commits:** `feat(native): RowSheets: both row sheets lifted out of the Tasks screen, Tasks forwarding` (one commit;
exempt).

### Task 4: Measure M1 and M2: `MarksReplica` against the label's ink

M1's tests are red first (they name `MarksReplica`); M2 is printed and recorded (exempt: a measurement). **The plan
stops on a failed M1**: the builder records the failing cases and their numbers, and Task 4b is built before Task 5.

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/Cells/MarksReplica.swift`
- Create: `native/Packages/DaythreadEditor/Tests/DaythreadEditorTests/MarksReplicaTests.swift` (`extension OnScreen`,
  `@Suite struct MarksReplicaTests`)
- Modify: `TodoBlockCell.swift` only to make `marksText` reachable from tests (`internal`), nothing drawn changed

**Interfaces:**
- Consumes: `TodoBlockCell`'s marks string as built (`marksText`), the configuration's `secondaryTextProperties`
  (`lineBreakMode`, `numberOfLines`), the content view's `secondaryTextLayoutGuide` and `layoutMarginsGuide`.
- Produces:
  ```swift
  struct MarksReplica {
    struct Rects: Equatable {
      var marks: CGRect?        // the first paragraph's lines (the marks before "\n"); nil when it is empty
      var repeatMark: CGRect?   // the attachment's glyph
      var blockedBy: CGRect?    // the `Blocked by` paragraph, all its lines
    }
    /// The label's layout replayed in TextKit 2: one container `width` wide, no line fragment padding; a truncating
    /// mode with `numberOfLines` 0 laid out `.byWordWrapping`, `lineBreakStrategy` `.standard` (as UILabel applies);
    /// rects in the text's own space (origin at the first line's top-left).
    static func rects(of marks: NSAttributedString, width: CGFloat, lineBreakMode: NSLineBreakMode,
      numberOfLines: Int) -> Rects
    /// The width available to the label: from the secondary guide's leading edge to the content view's trailing
    /// layout margin (as `pinWords` takes the words' width).
    static func availableWidth(in content: UIListContentView) -> CGFloat?
  }
  ```

**M1's pass rule** (§18.2), each case one parameterised test: the cell's secondary label (found in the content view
as the `UILabel` whose `attributedText` string equals the marks') re-given the marks with ONLY the target range in a
sentinel colour (`UIColor(red: 1, green: 0, blue: 1, alpha: 1)`) and the rest `.clear`, rendered with
`UIGraphicsImageRenderer` at the screen's scale (`layer.render(in:)`); the ink's bounding box (pixels whose colour is
within 0.1 of the sentinel's, alpha over 0.5) converted to points in the guide's space; **pass:** the ink inside the
replica's rect grown by 1 point; the ink's left and right within 1 point of the rect's; its top and bottom within the
typographic box of the lines the range spans (ascent to descent of the footnote font at that size, `font.ascender`,
`font.descender`, per line). The tests assert which label they measured (its string).

**Tests** (each named; red first):
- `the_repeat_control_covers_the_marks_attachment` (arguments: `.large`, `.extraExtraExtraLarge`,
  `.accessibilityMedium`, `.accessibilityExtraExtraExtraLarge`, and `.large` with `legibilityWeight` bold; at widths
  320, 390 and regular 820): `Due tomorrow · Since Nov 3 · ` then the attachment (a repeat among three marks); a date
  tag that wraps (`Start Mon · Due Sun 12/6` at 320 at the largest size); the attachment alone on its last line.
- `the_blocked_control_covers_its_paragraph` (the same sizes and widths): `Blocked by Buy paint`; a `Blocked by` of
  two lines (a blocker titled `Buy paint, brushes and tape for the hallway, the kitchen and the stairs`); a wrap that
  leaves one word on the last line; a blocker's title in a fallback font (a Chinese title, the code points U+4E70 U+6CB9
  U+6F06; and U+1F3A8 followed by ` Buy paint`; each written as a Swift escape in the test's source); a right-to-left
  title (Hebrew, U+05E9 U+05DC U+05D5 U+05DD, likewise); `Reference` and `Moved to Fri 11/27` before it at regular width.
- `the_replica_holds_after_a_rotation` (390 by 844, then 844 by 390, both targets) and
  `the_replica_holds_after_a_reuse` (a cell scrolled off and given another row, then back, against a fresh cell of the
  same row: the rects equal within 0.5 and both pass).
- `the_marks_rect_is_the_first_paragraph`: `Due tomorrow\nBlocked by Buy paint`: `marks` spans the first line only,
  `blockedBy` the second.
- **M2** `the_bands_per_size` (printed, `M2:` lines, no assertion but that each band is non-negative): for `.large`,
  `.extraExtraExtraLarge`, `.accessibilityMedium`, `.accessibilityExtraExtraExtraLarge`, at 390: the space below the
  words' frame and above the cell's bottom, and each part's rect, for the mark alone, the line alone, both stacked, and
  a reference row whose plan button stands under the marks at the accessibility sizes. The builder writes the bands and
  D53's resulting areas in points per size under "Cost, measured", Task 4, and the expected values Task 5 reads.

**Verification:** the editor command `-only-testing:DaythreadEditorTests/OnScreen/MarksReplicaTests` (pass, or M1's
failing cases recorded and the plan stopped); then `-only-testing:DaythreadEditorTests` (`** TEST SUCCEEDED **`);
editor `swift test`.

**Commits:** `test(native): the marks line's replica against the label's ink (red)`, then `feat(native): MarksReplica,
the marks line's layout replayed in TextKit 2, measured`.

### Task 4b (only if M1 fails): D52's fallback: the marks drawn by a text view over a clear measuring label

Built only when Task 4 records a failed M1, before Task 5; Task 5 then asks the drawing view for the rects in place of
`MarksReplica`, and every Task 5 test stands.

**Files:** Modify `TodoBlockCell.swift` (a `MarksTextView`, non-interactive, `isEditable = false`, `isSelectable =
false`, `isUserInteractionEnabled = false`, TextKit 2, pinned over the secondary guide by the `pinWords` identity
pattern; the configuration's secondary text kept as a clear measuring label sizing the row); create
`MarksTextView.swift`; `MarksReplicaTests.swift` gains the same cases against the drawing view.

**Tests** (red first): M1's cases with the ink taken from the drawing view; `the_fallback_draws_the_marks_as_the_label_did`
(each of `RowMarksTests`' strings rendered by both at `.large` and `.accessibilityExtraExtraExtraLarge`: the ink's
bounding boxes within 1 point; the attachment's baseline within 1 point); `no_row_changes_height_with_the_fallback`
(the rows of `RowMarksTests` laid out before and after: heights equal within 0.5). Every existing `RowMarksTests` test
passes unchanged. **Every new line of text is looked at on the real screen at the largest size** (fallback fonts and
the attachment's baseline drawn by another engine).

**Verification:** the editor command, all suites; Mac Catalyst build; screenshots of the marks at the default and
largest size, light and dark, looked at and described.

**Commits:** `test(native): the marks drawn by a text view over a measuring label (red)`, then `feat(native): the marks
line drawn by a text view, its rects asked of the view that draws`.

### Task 5: Editor: the controls, their elements, `spoken`'s split, the line's report path

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/Cells/TodoBlockCell.swift` (the two controls, the
  frames in `layoutSubviews`, the touch areas, the pressed look, the pointer, the line's three forms, the elements),
  `DocumentViewController.swift` (`onLineRequested`, the cell's wiring at the cell registration, about line 956)
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/Cells/MarksControl.swift`
- Modify (Core): `RowFacts.swift` (`spoken` drops the repeat's name and `Blocked by`)
- Modify (tests): `RowMarksTests.swift` (the tests below; `the_marks_are_one_element_after_the_words` and
  `a_reused_cell_speaks_for_the_row_it_now_shows` change as said), Core `RowFactsTests.swift`
  (`the_spoken_marks_are_one_line_in_order`, `blocked_by_alone_is_spoken`)
- Modify: `docs/design/native-system.md` (the marks-line paragraph, `:214-226`: the repeat mark and the line are
  controls, the rest still puts the caret in the words; the VoiceOver label's row, `:106`)

**Interfaces:**
- Consumes: `MarksReplica` (or Task 4b's view), `RowFacts` (`repeatName`, `blockers`, `blockedBy`), `Blocker.Line`.
- Produces:
  ```swift
  // DocumentViewController
  /// A blocker's line asked from a row's `Blocked by` line: not a row action, never held.
  public var onLineRequested: ((_ rowID: String, _ line: Blocker.Line) -> Void)?
  // TodoBlockCell
  let repeatControl: MarksControl
  let blockedControl: UIButton
  let repeatElement: UIAccessibilityElement      // a button, labelled with repeatName
  let blockedElement: UIAccessibilityElement     // a button, a pop-up button, or static text
  private(set) var replicaLayouts: Int           // the replica's runs (tests)
  func configure(…as now…, onRowAction: …, onLineRequested: @escaping (Blocker.Line) -> Void = { _ in })
  // RowFacts (Core)
  public func spoken(regularWidth: Bool) -> String?   // the marks without `.repeats` and without blockedBy
  ```

**Rules (the code step):**
- **Frames** set in `layoutSubviews` from the guide's frame and the kept rects (no constraint, no constant changed
  there). The rects computed only when `FramesKey` (Questions 8), the available width or the guide (by identity,
  `guide !==`) changes; a new guide drops the kept rects; a nil guide hides both controls. A control is hidden when its
  part is absent.
- **Touch areas** (D53): each part's rect grown toward 44 by 44, centred, clipped to its band: never over `line`'s
  frame, `circle`, `planButton` or the other control, never outside the cell; a row with both: the areas meet at the
  midpoint between the repeat mark's rect's bottom and the paragraph's top. The visible part does not move. The areas
  per size are those Task 4 recorded.
- **Repeat control**: `primaryActionTriggered` reports `.action(.editRepeat)` through the cell's `report(_:for:)` (the
  same owner check as a menu item); it takes no first responder; a press redraws the attachment `.tertiaryLabel`
  (D54) through `MarksKey.pressed`, released on `touchUpInside`, `touchUpOutside`, `touchCancel`.
- **Line control** (D56): one blocker with a line: a button, `primaryActionTriggered` → `onLineRequested(line)`;
  several: `menu` of one `UIAction` per blocker in link order titled with its words, disabled
  (`.disabled`) where `line` is nil, `showsMenuAsPrimaryAction = true`; one with no line: hidden, the element static
  text. Not checked against held actions. The pressed look on the paragraph as on the mark.
- **Pointer**: a `UIPointerInteraction` on each control, its region the part's rect (not the area), the system's
  highlight effect.
- **Elements** (D58): `accessibilityElements = [circle, line] + marksElement? + repeatElement? + blockedElement? +
  planButton?`; `marksElement` framed on `Rects.marks`, labelled `facts.spoken(regularWidth:)`, absent when nil;
  `repeatElement` `.button`, label `repeatName`, no hint, framed on the glyph's rect; `blockedElement` `.button` (one),
  `.button` with the pop-up value (several: `accessibilityTraits = .button`, `accessibilityRespondsToUserInteraction`,
  activation opening the menu through `blockedControl`), `.staticText` (none opens), label `blockedBy`.
- `DocumentViewController` hands `onLineRequested` the row's id, with no `actionsHeld` check.

**Tests** (editor `OnScreen`, Swift Testing; each red first):
- `the_repeat_control_hands_edit_repeat_to_the_rows_report`: a `TodoBlockCell` configured directly in a window (as
  `RowActionsTests:528`), `facts` from `RowFacts.of` on a weekly to-do, `onRowAction` a recorder:
  `repeatControl.sendActions(for: .primaryActionTriggered)`: the recorder holds `[.action(.editRepeat)]`; a cell
  configured again for another row before the tap records nothing.
- `a_tap_on_the_repeat_control_keeps_the_caret`: `screen.focus(0)` with the caret at the end of `Book the flights`; the
  control's action sent: `line.isFirstResponder`, the selected range unchanged, `cell.hitTest(centre of the glyph)`
  returns `repeatControl`, `hitTest` on the words returns `line`.
- `a_press_does_not_run_the_replica_again`: `replicaLayouts` before; `isHighlighted = true`: the attachment's colour is
  `.tertiaryLabel`; false: `.secondaryLabel`; `replicaLayouts` unchanged; the frames equal.
- `a_control_never_overlaps_the_words_the_circle_or_plan_for_today`: a reference row with `Plan for today`, a repeat and
  a line, at `.large` and `.accessibilityExtraExtraExtraLarge`: each control's frame intersects none of `line`,
  `circle`, `planButton` (by more than 0.5) and lies inside the cell.
- `a_row_with_both_splits_the_areas_at_the_midpoint`: `repeatControl.frame.maxY` and `blockedControl.frame.minY` equal
  within 0.5 to `(rects.repeatMark.maxY + rects.blockedBy.minY) / 2` in cell space.
- `no_row_is_taller_with_a_control`: the cells of `Book the flights` (mark and line) and of the same row with both
  controls removed from the cell (test only) and laid out again: heights equal within 0.5.
- `one_openable_blocker_is_a_button`: `Paint the hall` blocked by `Buy paint` on today's page: `blockedControl` shown,
  no `menu`; its action sent: `onLineRequested` records `("one", Line(today's page, Buy paint's block, today))`.
- `several_are_a_menu_with_an_unopenable_one_disabled`: blocked by `Buy paint` (today) and `Grout` (on a document page
  only, so `day` nil) and `Tiles` (no live row, `line` nil): `showsMenuAsPrimaryAction`, items `Buy paint`, `Grout`,
  `Tiles` in link order, `Tiles` disabled; `Buy paint`'s item performed records its line. (A line on a document page
  is a line, as on Tasks; the day screen refuses to open it, Task 7.)
- `one_unopenable_blocker_is_words`: blocked by `Tiles` alone: `blockedControl.isHidden`, `blockedElement` traits
  `.staticText`.
- `the_line_reports_its_line_while_actions_are_held`: `screen.controller.actingRow = "other"` and, separately,
  `pausesRowActions = true`: the line's tap still records its line.
- `a_done_or_cancelled_row_draws_no_line_and_no_control`: done and cancelled to-dos blocked by an open one: no
  `Blocked by` in the marks, both controls hidden, no `repeatElement`, no `blockedElement` (Corrections).
- `the_elements_are_circle_words_marks_repeat_line_plan`: a reference row with a date tag, Since, a repeat, a line and
  `Plan for today`: `accessibilityElements` are `circle`, `line`, `marksElement`, `repeatElement`, `blockedElement`,
  `planButton` in that order, each frame non-empty in screen space.
- `the_marks_element_says_no_repeat_and_no_blocked_by`: `Book the flights`: `marksElement.accessibilityLabel == "Due
  tomorrow, Since Nov 3"`, `repeatElement.accessibilityLabel == "Repeats every week"`, `blockedElement`'s `Blocked by
  Buy paint`; a row whose repeat and line are all it has: no `marksElement`.
- `a_keystroke_that_keeps_the_marks_does_not_move_the_controls`: `" now"` typed into `Book the flights`: both frames
  unchanged, `replicaLayouts` unchanged, no snapshot applied (as `typing_in_a_row_with_marks_redraws_nothing_else`).
- `a_new_secondary_guide_is_taken_by_identity`: a size change (`.large` → `.accessibilityMedium` through the window's
  trait override) that gives the content view a new guide: the controls follow (M1's rule passes after it) and a nil
  guide hides both.
- **Existing tests that change** (each with what it now asserts): `RowMarksTests.the_marks_are_one_element_after_the_words`
  (five elements: circle, line, marks `Due tomorrow, Since Nov 3`, repeat `Repeats every week`, line `Blocked by Buy
  paint`); `a_reused_cell_speaks_for_the_row_it_now_shows` (the marks element's label without the repeat and line);
  Core `RowFactsTests.the_spoken_marks_are_one_line_in_order` (`Due tomorrow, Since Nov 3`) and
  `blocked_by_alone_is_spoken` (renamed `blocked_by_alone_is_not_spoken`: nil), as
  `spoken_leaves_out_the_repeat_and_blocked_by` (§18.11) also pins: the four marks with a repeat and a line speak
  `Due tomorrow, Since Nov 3, Reference` at regular width. `the_button_takes_its_own_touches_and_the_marks_line_is_the_words`
  (a date-tag row) is unchanged. Every other `RowMarksTests` and `RowActionsTests` test unchanged.

**Verification:** the editor command `-only-testing:DaythreadEditorTests/OnScreen/RowMarksTests`,
`…/MarksReplicaTests`, `…/RowActionsTests`, then `-only-testing:DaythreadEditorTests`; editor `swift test`; Core `swift
test`; app unit tests `-only-testing:DaythreadTests` once; Mac Catalyst build. **On the real screen (the app on the
simulator against 3749, inside the lock), at the default and largest size, light and dark**: `Stop repeating`'s mark
pressed (the glyph tertiary), `Hang the shelf`'s line pressed, `Sand the door`'s line; looked at and described (no
tap result is read yet: the day screen answers in Tasks 6 and 7).

**Commits:** `test(native): the day row's repeat mark and Blocked by line as controls, and their elements (red)`, then
`feat(native): the day row's mark and line as controls over the label, placed by the replica`.

### Task 6: UI: the third group and the sheets on the day screen; M3

**Files:**
- Modify (Core): `RowFacts.swift` (`of` appends `RowMenu.thirdGroup` for an open to-do with a menu, to `groups` and
  `more`; `swipe` unchanged), `RowThirdGroupCaseTests.swift`, `RowFactsTests.swift`
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`rowRequested`, `presentMore`,
  the hand-over, `sheetComing`, the day site, `sheets`, `sheetReader`, `dismissSheetsIfAway()`), `OffMainReader.swift`
  (`forget()`, `lend`)
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController+Sheets.swift`, `native/Tests/DayRowSheetsTests.swift`
- Modify (tests): `native/Tests/OffMainReaderTests.swift` (two added), `native/Tests/DayScreenFixtures.swift`
  (`RowScreen` gains a weekly to-do and a blocker, and `sheets`, `sheetReader` reads), the editor's
  `RowActionsTests.swift` and `native/Tests/RowActionTests.swift` and `native/UITests/RowUITests.swift` (as §18.11 says)
- Modify: `docs/plan/native-parity.md` (`:64-65`: the editor and the picker no longer absent from the day row; D45 done)

**Interfaces:**
- Consumes: `RowSheets` (Task 3), `RowMenu.thirdGroup` and `RowFacts`' values (Task 2), `AppModel.handOverHisWords(owner:)`,
  `document.commitComposition()`, `document.sourceRect(ofRow:)`, `TasksSheetReading.of`, `TodoIndex(_:reusing:)`.
- Produces:
  ```swift
  // OffMainReader
  func forget()                      // drops the index and the shown reading; resets the asks
  var holdsAnIndex: Bool { get }     // tests
  init(…as now…, lend: (@MainActor () -> (workspace: Workspace, index: TodoIndex, owner: String?)?)? = nil)
  // DayViewController
  struct DaySheetAsked: Equatable, Sendable { let sheet: TasksSheet; let opening: Int }
  private(set) var sheets: RowSheets
  private(set) var sheetReader: OffMainReader<DaySheetAsked, TasksSheetReading>
  private(set) var sheetComing: Bool
  func dismissSheetsIfAway()         // first in showDay(), before its guard
  ```

**Rules (the code step):**
- **The group** (D59, D60): `RowFacts.of` appends `RowMenu.thirdGroup(blockedByLabel:repeatLabel:)` when the to-do is
  open and `menu` is not nil: after the last group (`Cancel task`'s), and its items after `more`'s (`…, Pick date…,
  Cancel task, Blocked by…, Repeat…`). A past day's open row's `more` becomes the two items, so its swipe draws `More`.
- **`rowRequested`** (D63), for `.action(.editRepeat)` and `.action(.pickBlockers)` and the same from `More`'s items:
  refused while `sheetComing`; then in order: `document.commitComposition()`, `view.endEditing(true)`; `sheetComing =
  true`; `await model.handOverHisWords(owner:)`; `rowStillOffers(action, for:, afterHandOver: true)`, `model.workspace`
  holds the to-do (code units), the page shown and the owner those of the tap; `sheetComing = false`; then present (or
  nothing, in silence). Present: the editor with the day screen's index's `RepeatEditor.Value` (Questions 15); the
  picker with its subtitle (`BlockerPicker.key(title).isEmpty ? untitled : title`). The anchor `document.sourceRect(ofRow:)`
  in `list`. The row the sheet was opened from is kept (`rowID`, `taskId`, `pageId`, `owner`).
- **The day site** (Questions 11); `pageId` `openPage?.id` (D65).
- **The reader** (D62): `read` builds `TodoIndex(workspace, reusing: previous)` (no ancestry pass) and returns
  `TasksSheetReading.of(asked.sheet, workspace:, index:, today:, weekStartsOnMonday:)`; asked with `DaySheetAsked(sheet,
  opening: sheets.sheetsPresented)` on `sheetChanged` and in `showDay()` while `sheets.sheet != nil`; `applied`
  forwards to `sheets.read` only when `asked.opening == sheets.sheetsPresented`; `lend` returns `readingIndexes.first`
  with `indexesOwner`; `forget()` called from the day site when a sheet closes (close, dismissal, `dismissAll`).
- **`dismissSheetsIfAway()`**: when a sheet is up and `model.state.owner` or `openPage?.id` (nil when none) differs by
  code units from the owner and page the sheet was opened under: `sheets.dismissAll()`, `sheetReader.accountChanged()`,
  `sheetReader.forget()`.

**Tests** (`DayRowSheetsTests`, hosted, Swift Testing, red first; the fixture `RowScreen` with `Water the plants`
(weekly), `Paint the hall` blocked by `Buy paint`, on today's page):
- `edit_repeat_from_a_day_row_presents_the_editor_after_the_hand_over`: the circle's `Repeat · Every week…`: the save of
  his words is in `server.sent` before anything is presented; `presentedViewController` (soon) is the editor's
  navigation; `sheets.repeatEditor?.taskId == "water"`.
- `edit_repeat_for_a_row_just_typed_waits_for_its_to_do`: a row typed (`editor-task:n1`, words `Feed the cat`) and its
  `Repeat…` chosen: nothing presented until the save's answer is scripted and the state holding the to-do drawn; then
  the editor, for the server's id.
- `edit_repeat_ends_editing_before_the_wait`: the line has the keyboard; `Repeat…`: `lineHasKeyboard` false in the same
  turn, before the save is answered; no composition left marked.
- `a_second_request_during_the_hand_over_does_nothing`: `Repeat…`, then `Blocked by…` and ⌘/ before the save is
  answered: `sheetComing`; after it, one presentation, `sheetsPresented == 1`.
- `edit_repeat_names_the_page_shown`: a plan row on today for a to-do whose `sourcePageId` is `Errands`: the editor's
  `Daily` sends `set-todo-repeat` and the change's `notOvertaking` page is today's page id; the notice shows on the day
  screen.
- `pick_blockers_from_a_day_row_presents_the_picker`: `Blocked by…` from the swipe's `More` (`chooseInAlert`): the
  picker, empty until its first reading, then the options.
- `no_action_is_out_while_a_day_sheet_is_up`: with each sheet up: `model.actionIsOut == false`, `actionOut == nil`.
- `each_send_begins_and_ends_one_action`: `Daily` in the editor: `actionIsOut` true while held, the row dimmed; with
  the answer, false; the picker's `Done` the same; `model.beginAction` called once per send (the model's counter).
- `the_editor_s_controls_are_enabled_on_the_day_screen`: `RepeatEditorModel.controlsEnabled` true when it opens and
  after a send's answer.
- `a_day_sheets_reading_for_an_earlier_opening_is_applied_to_nothing`: the editor opened, its reading held; closed and
  opened again on the same to-do; the first reading released: nothing applied (`sheetReading` nil); the second applied.
- `another_owner_drawn_dismisses_a_day_sheet_sends_nothing_and_resets_the_reader`: the picker up with a tick; a state of
  another owner drawn: dismissed, `server.sent` holds no `link-tasks`, the reader's asks reset and `holdsAnIndex` false.
- `the_page_shown_changing_dismisses_a_day_sheet`: the editor up; today moved on (the model's clock past midnight) so
  the page shown changes: dismissed, nothing sent.
- `a_closed_day_sheet_leaves_the_reader_holding_no_index`: the picker opened, read, closed by `Done` with nothing
  changed: `holdsAnIndex` false.
- `the_first_reading_reuses_the_lent_index`: the first reading's `previous` is the day screen's `newestIndex` (identity),
  and `indexesBuilt` does not grow for it.
- `OffMainReaderTests.forget_drops_the_index_and_the_shown_reading` and `a_lent_index_is_the_first_reads_previous`.
- **Core** (`RowFactsTests`, red first): `the_day_rows_menu_holds_the_third_group_after_cancel_task` (an open plan row
  today: groups' last `[Blocked by…, Repeat…]` after the group holding `Cancel task`; `more` ends `Cancel task,
  Blocked by…, Repeat…`), `…_for_a_reference_row`, `…_on_a_past_day_after_bring_to_today` (`more == [Blocked by…,
  Repeat…]`), `a_done_or_cancelled_day_row_has_no_third_group`, `a_to_do_with_no_words_offers_blocked_by_alone`,
  `the_third_group_is_in_more_and_not_in_swipe`; `RowThirdGroupCaseTests.every_shared_case_through_the_rows_facts`
  (eight): a case with `menu` false has no menu; `group` null: no item `.pickBlockers` or `.editRepeat` in any group;
  else the last group's titles and actions equal the case's.
- **Existing tests that change** (§18.11): `RowActionsTests.the_swipe_per_kind_of_row` (the past day's open row
  `["Bring to today", "More"]`), `voiceover_custom_actions_are_the_rows_actions` (rows 0 and 1 end `Blocked by…`,
  `Repeat…` after `Cancel task`; done none; cancelled `["Restore"]`), `the_circles_menu_items_in_order_per_kind_of_row`
  and `each_action_is_reported_once_with_its_row` (the group after `Cancel task`; `more` ends `…, "Cancel task",
  "Blocked by…", "Repeat…"`; `.pickBlockers` and `.editRepeat` reported once each);
  `RowActionTests.more_opens_the_action_sheet_with_the_rest_in_the_webs_order` (`…, "Pick date…", "Cancel task",
  "Blocked by…", "Repeat…", "Cancel"`); `RowUITests.test_the_circles_menu_holds_every_action` (ends `Blocked by…`,
  `Repeat…`); `RowUITests.test_cancel_and_restore` unchanged.
- **M3, recorded** (by hand on the simulator against 3749, inside the lock): whether the words keep the keyboard behind
  a `.medium` sheet (it should not: D64 ends editing first), what the caret does when the sheet goes, and whether a menu
  opened from the line's button with the keyboard up leaves the first responder alone. Written under "Decisions made
  while building", Task 6.

**Verification:** Core `swift test`; the editor command `…/RowActionsTests` and all editor suites; app unit tests
`-only-testing:DaythreadTests/DayRowSheetsTests -only-testing:DaythreadTests/OffMainReaderTests
-only-testing:DaythreadTests/RowActionTests`, then the Tasks suites (unchanged, counts as Task 3's), then
`-only-testing:DaythreadTests`; `ui-test.sh -only-testing:DaythreadUITests/RowUITests` (not between 00:00 and 01:00);
Mac Catalyst build.

**Commits:** `test(native): Repeat… and Blocked by… on a day row, and their sheets on the day screen (red)`, then
`feat(native): the day row's third group and both sheets on the day screen, through RowSheets`.

### Task 7: UI: the line opening a line; the repeat control end to end

**Files:**
- Modify: `DayViewController.swift` (`lineRequested(rowID:line:)` wired to `document.onLineRequested`, `openLine(_:on:)`
  with its commit and its at-once jump)
- Create: `native/Tests/DayLineTests.swift`
- Modify (tests, exempt part): the editor's `RowActionsTests.swift` (two list-level repeat tests),
  `DayRowSheetsTests.swift` (`the_repeat_mark_presents_the_editor`)

**Interfaces:**
- Consumes: `DocumentViewController.onLineRequested` (Task 5), `RowFacts.blockers` (Task 2), `openLine(_:on:)`,
  `takePendingJump()`, `lineNotFound()`, `sheetComing` (Task 6).
- Produces: `private func lineRequested(rowID: String, line: Blocker.Line)`; `openLine(_:on:)` keeps its signature.

**Rules (the code step)** (D66):
- `lineRequested`: refused in silence while `sheetComing` or `presentedViewController != nil`, when the line's `day` is
  nil (not a day page), or when the row no longer shows a blocker with that line (Questions 16). Then: on the page
  shown (`line.day == date`), opened whether or not an action is out; to another day, refused in silence while
  `model.actionIsOut`. Then `openLine(line.blockId, on: day)`.
- `openLine(_:on:)`: first `document.commitComposition()` and `view.endEditing(true)`; when `day == date` and the
  screen is in its window, `pendingJump` set and `takePendingJump()` at once (the row a third down, tinted, the page not
  reopened); otherwise as now (`open(…)` when not the day drawn, the jump left for the first draw). Tasks' call is
  unchanged in effect.

**Tests** (`DayLineTests`, hosted, red first; the fixture: today's page with `Sand the door` blocked by `Fix the door`
on the same page and `Hang the shelf` blocked by `Order tiles` (today) then `Measure the wall` (tomorrow's page), 40
filler lines so the jump scrolls):
- `open_line_on_the_page_shown_jumps_at_once`: `Sand the door`'s line: in the same turn `pendingJump == nil`, the list's
  offset puts `Fix the door` a third down (within 1 point), the row tinted, `open` not called (the day drawn unchanged,
  no new `showDay` reading asked).
- `open_line_on_another_day_opens_it_and_jumps_at_its_draw`: `Hang the shelf`'s menu, `Measure the wall`: the day
  becomes tomorrow; at its first draw (`soon`) the row a third down and tinted.
- `open_line_on_the_page_shown_while_an_action_is_out_still_jumps`: a row action held (`server` holding its answer):
  the line jumps; the notice and `Undo` of the answer still come.
- `open_line_to_another_day_while_an_action_is_out_does_nothing`: the same hold, `Measure the wall`: the day unchanged,
  `pendingJump` nil.
- `a_line_no_longer_shown_by_the_row_does_nothing`: the link removed by a state drawn, then the line's old request
  (sent through `document.onLineRequested` with the old line): nothing.
- `a_line_gone_by_the_jump_says_couldnt_find_that_line`: `Measure the wall`'s row removed from tomorrow's page in the
  state drawn when tomorrow opens: `Couldn't find that line`.
- `open_line_from_tasks_still_waits_for_the_first_draw`: `openLine(_:on:)` called while the day screen is off its window
  (Tasks shown): no jump until the Today tab appears; then the row a third down.
- **Exempt (green at once on the merge of 5 and 6; each shown to bite with its rule turned the other way, not
  committed, recorded):** the editor's `RowActionsTests.a_tap_on_the_repeat_control_reports_edit_repeat_and_keeps_the_caret`
  (through the list: one `RowRequest(.action(.editRepeat), rowID, taskId, menu)`, the line still first responder) and
  `a_tap_on_the_repeat_control_while_actions_are_held_reports_nothing` (`actingRow` set: none);
  `DayRowSheetsTests.the_repeat_mark_presents_the_editor` (`Water the plants`' control: after the hand-over, the
  editor).

**Verification:** app unit tests `-only-testing:DaythreadTests/DayLineTests -only-testing:DaythreadTests/DayRowSheetsTests
-only-testing:DaythreadTests/EventJumpTests -only-testing:DaythreadTests/TasksBlockerTests`, then
`-only-testing:DaythreadTests`; editor `…/RowActionsTests`; Mac Catalyst build.

**Commits:** `test(native): a day row's Blocked by line opening a line (red)`, then `feat(native): a blocker's line
opened from a day row, at once on the page shown`, then `test(native): the repeat control end to end on the day
screen` (the exempt tests).

### Task 8: The cost: M5 turn about, its per-state figure, the rects, M6

**Exempt** (measurements; each new bar shown to fail once with its limit at 0.001 ms, not committed, recorded).

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (the test-only patch main carries: `typingWorkspace(page:draft:linked:
  marked:)`, `model(page:linked:marked:)`, `measureTyping(lines:into:linked:marked:)`; with `marked`, line `target` is a
  to-do row `todo-<target>` with a weekly repeat record and links from it to `todo-1` and `todo-4`, both open on the
  same page, the `602` assertion `604`; tests `test_typing_into_a_marked_150th_line_of_300`,
  `test_typing_into_a_marked_5th_line_of_10` (bars 10.56 and 4.0065 ms), `test_the_list_reading_of_a_marked_page_per_state`
  (`ListReading(of:pageDate:in:index:today:)` on the 300-line marked page with words typed, index reused, twenty runs,
  median printed), `test_the_day_sheets_reading_on_a_large_workspace` (M6: `TodoIndex(reusing:)` then
  `TasksSheetReading.of` for the picker of `todo-1` on `largeWorkspace(tasks: true, linked: true)`, warm with the
  index lent, cold without; bar 150 ms warm; cold printed; after `forget()`, `holdsAnIndex` false)
- Modify (editor): `MarksReplicaTests.swift` (`the_replica_layout_costs_under_a_millisecond_at_the_largest_size`, on
  request with `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`: one cell's replica layout at `.accessibilityExtraExtraExtraLarge`
  for `Book the flights`, median of 50 under 1 ms)

**Steps:**
- [ ] Commit the patch to the head; write it as `git diff <base>..HEAD -- native/Tests/TypingFeelTests.swift` into the
  scratch folder; `git worktree add --detach <scratch>/main <base>` (the commit the slice's branch was cut from, by ID);
  `git apply` the patch there; never committed there.
- [ ] Inside one taking of the lock, nothing else running: build each once with its own derived data; then main, head,
  three pairs, of the two marked tests and the two existing typing tests; then three pairs of the per-state test.
- [ ] M6 and the rects on the head (their code exists only there), twice each.
- [ ] Each figure, the spread, and the verdict under "Cost, measured", Task 8; the editor's first fill inside the
  presentation's animation and the editor's hold (one reading after a send) as read by Task 6's tests, quoted.

**Pass:** no slice's miss by the turn-about rule; M6 warm under 150 ms; the rects under 1 ms; the per-state figure within
main's plus 1 ms. A slice's miss stops the plan.

**Commits:** `test(native): the day row's controls' cost and the day sheet's reading, measured`.

### Task 9: On the simulator against 3749; the record

**Exempt in part** (Global Constraints): the looks and the UI tests.

**Files:**
- Create: `native/UITests/RepeatsSeed.swift` (the moved helpers, Questions 18), `native/UITests/DayRowSheetsUITests.swift`
- Modify: `native/UITests/RepeatBlockerUITests.swift` (helpers moved out, nothing else)
- Create: `native/Packages/DaythreadEditor/Tests/DaythreadEditorTests/RowVoiceOverTests.swift` (M4, on request)
- Modify: `docs/plan/native-parity.md` (`:32`'s cross-reference to the day row), `docs/design/native-system.md` (the
  day page's `Blocked by` row, where the line opens), `native/README.md`, `PRODUCT.md` if it lists the day row's
  actions, this plan's Status
- Create: `tests/evidence/native-phase-1e3c/` (screenshots)

**The seed:** 3749's, unchanged (Global Constraints).

**UI tests** (`DayRowSheetsUITests`; each writing test restores with `require`/`requireSoon` and the mark page
`repeats-seed-changed`; `RepeatBlockerUITests` run before and after the helpers move, its count quoted):
- `test_the_repeat_mark_opens_the_editor_then_undo`: `Stop repeating`'s mark: the editor, the keyboard down; `Weekly`:
  the notice read while the sheet is up; `Done`; `Undo`; `Undone`; the server's repeat back to daily (`requireSoon`).
- `test_repeat_from_the_circles_menu`: `Repeat me`'s circle, `Repeat…`: the editor; `Daily`; restored to none.
- `test_blocked_by_from_the_swipes_more`: `Plan the trip`'s swipe, `More`, `Blocked by…`: the picker; tap `Order
  tiles`; `Done`; the notice `Blocked by Order tiles` and `Undo` with nothing between; `Undone`; the links the seed's.
- `test_sand_the_door_jumps_to_fix_the_door`: `Sand the door`'s line: `Fix the door` on screen (a third down), the day
  unchanged.
- `test_hang_the_shelf_opens_tomorrows_line`: its line's menu `Order tiles`, `Measure the wall`; `Measure the wall`:
  tomorrow's page, the line on screen.
- `test_mount_the_mirror_is_words`: static text, no button.
- `test_a_tap_on_call_mums_date_tag_puts_the_caret_in_the_words`: read-only, writes nothing, ends without `Done`.
- `test_day_row_sheets_looks`: screenshots, default and largest size (launch argument), light and dark (set and put
  back): `Stop repeating`'s row with its mark, `Sand the door` (a line of one), `Hang the shelf` (a line of two) and its
  menu, the pressed look, each sheet over the day page; compact width only; the popover at regular width said as not
  shown.

**M4** (`RowVoiceOverTests`, on request): a reference row with every element on the simulator's real screen: the
elements' order and their screen frames printed and asserted (circle, words, marks, repeat, line, plan), each element's
label asserted; recorded.

**Verification:** `ui-test.sh -only-testing:DaythreadUITests/RepeatBlockerUITests` (before and after the move),
`-only-testing:DaythreadUITests/DayRowSheetsUITests` (30 minutes), then the whole `ui-test.sh` (60 minutes), none
started between 00:00 and 01:00; app unit tests `-only-testing:DaythreadTests`; editor all; Core `swift test`; the
fixtures' `--check`; Mac Catalyst build. The screenshots looked at and described.

**Commits:** `test(native): the day row's sheets and line on the simulator, by real touches`, then `docs(native): what
phase 1e.3c holds, with screenshots`.

### Task 10: On his data

Nothing here is code, and Brian does the tapping: `set-todo-repeat` and `link-tasks` write to his real workspace, and
those writes are his to make. Nothing in Tasks 1 to 9 runs against production.

- [ ] A Debug build against production, signed in by him, beside the web's phone layout.
- [ ] (His to make) a repeat set from a day row's mark and from `Repeat…`: the web shows it; `Undo`. A blocker picked
  from a day row's `Blocked by…`; its line opened from today's page (on the page, and on another day from the menu of
  several). The pointer over both controls and ⌘/ on iPad or the Mac; a swipe started on a control scrolls and does not
  open it; a sheet at compact and regular width; VoiceOver on a row with every element (M4).
- [ ] **Rulings he may overrule, the ones a person would notice** (§18.14, this plan's Questions): **D53** (the targets
  as large as the band allows, short of 44 tall at the default size, rather than taller rows); **D60** (the group after
  `Cancel task`, so the destructive item is not last; a past day's swipe gains `More`); **D64** (the keyboard goes down
  when a sheet opens and the caret is not put back, on iPad too); **D57** (the `Blocked by` line wraps and goes at once
  with its last blocker, not cut to one line and kept); and **a tap on the repeat mark or the `Blocked by` line no
  longer places the caret in the words** (the rest of the marks still does). Also D54, D55, D56, D58, D65, D66 as
  §18.14 lists them. Record the results here and set the Status line.

## Order and independence

- **Task 1 first or beside 3 and 4**, from main (`f871e51f` or main as it is when this plan is merged, by commit ID).
  No simulator: Node and the Core's `swift test` only; about 30 minutes. Its own pull request; the controller reads CI.
- **Task 3 and Task 4** need nothing of each other or of Task 1 and start at once from the same main commit, each in a
  worktree of its own. Task 3: the lock for the Tasks suites twice, the app suite and the Tasks reading turn about,
  about 70 minutes. Task 4: the lock for the editor suites, about 20 minutes.
- **Task 2** needs Task 1's cases: it starts on Task 1's last commit (its Swift can be written before). The lock: the app
  suite once and the turn-about budget and Tasks reading (two builds, six runs of each), about 90 minutes.
- **Task 4b** only if Task 4 records a failed M1; before Task 5, on Task 4's last commit. The lock: about 40 minutes.
- **Task 5** needs Tasks 2 and 4 (or 4b): it starts on their merge, by commit ID. The lock: the editor suites, the app
  suite, a look on the simulator, about 45 minutes.
- **Task 6** needs Tasks 2 and 3, not 5: it starts on their merge, by commit ID, **beside Task 5**. Both edit
  `RowFactsTests.swift` (Task 5 the spoken tests; Task 6 the menu tests) in different places, and the editor's test
  target (Task 5 `RowMarksTests`; Task 6 `RowActionsTests`): the merge takes both. The lock: the app suite, the Tasks
  suites, one UI class, M3 by hand, about 75 minutes.
- **Task 7** needs Tasks 5 and 6 merged (by commit ID). The lock: about 30 minutes.
- **Task 8** needs Tasks 5, 6 and 7 merged. The lock, ALONE: two builds and the turn-about runs, about 120 minutes.
- **Task 9** needs Tasks 1 to 8 merged. The lock: two classes (30 minutes' watchdog each), the whole run (about 41
  minutes, 60 minutes' watchdog), none started between 00:00 and 01:00; about 2 hours.
- **Task 10** is his.
- **Every merge between tasks is named by commit ID**, never by branch name. Tasks built side by side are in worktrees
  of their own (their own `native/DerivedData/{app,editor,catalyst}`); "beside" means editing: every verification runs
  on the one shared simulator inside the lock, one after another.
- **`docs/design/native-system.md`** is edited by Tasks 5 and 9, **`docs/plan/native-parity.md`** by Tasks 6 and 9, each
  adding only its own paragraph under the entry it names. Each builder writes only under its own heading in "Cost,
  measured" and "Decisions made while building" below.

## Not in 1e.3c, one line each

- **The kept `Blocked by` line** after its last blocker goes, until a scroll (the web's hold, Tasks' `.kept`): D57.
- **A one-line `Blocked by` cut with an ellipsis**: D57; the day row wraps it, as before.
- **A pressed look beyond the recolour** (a background, a scale): D54.
- **The caret put back when a sheet goes** (the web's wide layout): D64.
- **A line on a page that is not a day page**, opened from `Blocked by`: Pages is phase 3 (D43, D56).
- **Keyboard focus on the two controls** on the Mac and iPad: the menu reaches both sheets.
- **`Copy`, `Copy link to line` and `Comment`** in the row's menu and `More`: §11.8.
- **A disabled look while actions are held**: D55.
- **The web's toast for a line that cannot open** (`That to-do's line is gone`): words or a disabled item (D56).
- **A `Blocked by` line on a done or cancelled row**: none is in force there, on the web or here (Corrections).
- **1e.3b's leftovers** (the repeat editor's popover at regular width unseen; the zone data's midnight hour worked
  around; a repeat record whose rule reads but whose slot does not): not touched.

## Cost, measured

(Written by the builders, each under its own heading.)

### Task 2, the typing budget and the Tasks reading, turn about

### Task 3, the Tasks reading with the picker open, turn about

`TypingFeelTests/test_the_tasks_reading_with_the_picker_open_on_a_large_workspace` with
`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, main (`f871e51f`, a detached worktree in the builder's scratch, its own derived
data) and the head (the lift, its own derived data), each built once (`build-for-testing`), then run
`test-without-building` alternately, main then head, inside one taking of the lock with nothing else of ours running.
Each figure is the test's own median of five runs of a state with the picker open (index reusing, Open and the picker),
bar 150 ms. Two rounds of three pairs (the second reusing the first's builds, the lock taken again at once), because
one main run of the first round read about 30 % high in every part (index 112 ms against 85).

| Round | Pair | Main | Head | Head − main | Load (1 min) |
|---|---|---|---|---|---|
| 1 | 1 | 147.912 | 145.870 | −2.04 | 15.1 |
| 1 | 2 | 147.029 | 148.942 | +1.91 | 14.3 |
| 1 | 3 | 194.204 (missed) | 147.733 | −46.47 | 13.5 |
| 2 | 4 | 165.762 (missed) | 142.310 | −23.45 | 11.6 |
| 2 | 5 | 141.787 | 145.037 | +3.25 | 10.9 |
| 2 | 6 | 148.249 | 142.408 | −5.84 | 10.0 |

**The spread** (largest difference between main's pair medians): round 1 47.18 ms, round 2 23.98 ms; without main's
two missed runs, main ranges 141.8 to 148.2 (6.5 ms). The head is never over its pair's main by more than the spread;
its largest excess is +3.25 ms, inside main's own 6.5 ms range, and every head median is under the bar (142.3 to
148.9). Main missed the bar twice (194.2, 165.8): the machine's, as the plan records it (load 10 to 15). Read from the
code, as expected: the lift changes no work of `readReading`, `TaskLists` or `TasksSheetReading.of`; the per-state
work on the main actor adds one forwarding getter (`sheets.sheet`, `sheets.sheetsPresented`) to `updateProperties`.

### Task 4, M1 and M2

**M1 restated by the controller: layout within 1, ink contained, excess at most 6 a side, after trailing space is
dropped; ink rects not taken.** Under it (fix round 1, `MarksReplica` dropping a line's trailing space), **M1 passes:
174 / 174**. Layout = the largest difference on any edge between the replica's own TextKit 2 drawing of the range and
the label's ink (rule ≤ 1); excess = how far the rect reaches past the label's ink across, on the worse side (rule
≤ 6); the label's ink lies inside the rect grown by 1 and inside the lines' typographic box in every measurement.

**As M1 ends (fix round 3): M1 passes 175 / 175** (the 174 and the title holding a line break), under four checks:
layout ≤ 1; the ink inside the rect grown by 1 and inside the typographic box of the lines the INK spans; the rect inside
that box grown by 1 up and down; excess ≤ 6. A paragraph's rect runs from its first line's top to its last line's
descent (ruling (a)); in fix round 2, before it, the third check failed 102 / 175 by the leading below the last line
(2.49 `.large` and bold, 1.33 xxxLarge, 1.55 axMedium). Worst figures over all 175: layout 0.67, excess 5.50 (the
repeat symbol; text 3.47), the rect past the ink's lines 0.51, the ink outside the box 0.00; containment in all 175.

| Case | Part | Pass / run | Worst layout (where) | Worst excess (where) | Worst rect past the ink's lines (where) |
|---|---|---|---|---|---|
| a repeat among three marks | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.42 (axXXXL, 820) | 0.00 |
| a date tag that wraps | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.50 (axXXXL, 820) | 0.00 |
| the attachment alone on its last line | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.33 (axXXXL, 320) | 0.00 |
| `Blocked by Buy paint` | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) | 0.51 (axXXXL) |
| `Blocked by` of two lines | blockedBy | 15 / 15 | 0.33 | 3.31 (axXXXL, 390) | 0.51 (axXXXL) |
| a wrap leaving one word on the last line | blockedBy | 15 / 15 | 0.33 | 2.67 (axXXXL, 390) | 0.51 (axXXXL) |
| Chinese title | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) | 0.51 (axXXXL) |
| emoji title (colour ink counted) | blockedBy | 15 / 15 | 0.33 | 3.46 (axXXXL, 390) | 0.51 (axXXXL) |
| Hebrew (right-to-left) title | blockedBy | 15 / 15 | 0.33 | 3.47 (axXXXL, 320) | 0.51 (axXXXL) |
| `Reference` before it (regular) | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) | 0.51 (axXXXL) |
| `Moved to Fri 11/27` before it (regular) | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) | 0.51 (axXXXL) |
| after a rotation (390x844, 844x390) | repeat / blockedBy | 4 / 4 | 0.00 / 0.33 | 1.78 / 1.33 | 0.00 |
| after a reuse, and a fresh cell | repeat / blockedBy | 4 / 4 | 0.00 / 0.33 | 1.78 / 1.33 | 0.00 |
| the first paragraph (`Due tomorrow\nBlocked by…`) | blockedBy | 1 / 1 | 0.33 | 1.33 | 0.00 |
| a title holding a line break (`Blocked by Buy\npaint`) | blockedBy | 1 / 1 | 0.33 | 1.00 | 0.00 |

The 0.51 at axXXXLarge is its negative leading: the rect's last line is ascent to descent (52.51), the box's pitch
52.00. The lone last word's line begins at 0.00 (typographic origin and caret) at every size and width.

The table above it (174 / 174) is fix round 1's, before the vertical check was honest.

| Case | Part | Pass / run | Worst layout (where) | Worst excess (where) |
|---|---|---|---|---|
| a repeat among three marks | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.42 (axXXXL, 820) |
| a date tag that wraps | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.50 (axXXXL, 820) |
| the attachment alone on its last line | repeat | 15 / 15 | 0.67 (`.large` bold, 320) | 5.33 (axXXXL, 320) |
| `Blocked by Buy paint` | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) |
| `Blocked by` of two lines | blockedBy | 15 / 15 | 0.33 | 3.31 (axXXXL, 390) |
| a wrap leaving one word on the last line | blockedBy | 15 / 15 | 0.33 | 2.67 (axXXXL, 390) |
| Chinese title | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) |
| emoji title (colour ink counted) | blockedBy | 15 / 15 | 0.33 | 3.46 (axXXXL, 390) |
| Hebrew (right-to-left) title | blockedBy | 15 / 15 | 0.33 | 3.47 (axXXXL, 320) |
| `Reference` before it (regular) | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) |
| `Moved to Fri 11/27` before it (regular) | blockedBy | 15 / 15 | 0.33 | 3.00 (axXXXL, 320) |
| after a rotation (390x844, 844x390) | repeat / blockedBy | 4 / 4 | 0.00 / 0.33 | 1.78 / 1.33 |
| after a reuse, and a fresh cell | repeat / blockedBy | 4 / 4 | 0.00 / 0.33 | 1.78 / 1.33 |
| the first paragraph (`Due tomorrow\nBlocked by…`) | blockedBy | 1 / 1 | 0.33 | 1.33 |

The largest excess is the repeat symbol's own margin at axXXXL (5.33 to 5.50 a side); the text's is the first glyph's
bearing (up to 3.00) and, on a right-to-left or emoji last word, up to 3.47.

**The first measurement, under M1 as first written (before the ruling and before the trailing space was dropped):**

Measured on `iPhone 17` / iOS 26.5 (scale 3), `MarksReplicaTests`, 174 measurements (each argument of the parameterised
tests, every case). **M1 FAILS as written, on its horizontal edges only, in every case but nine.** The label's settings
read back from the configuration and from the label itself, at every size and width: `lineBreakMode`
`byTruncatingTail`, `numberOfLines` 0, `lineBreakStrategy` 65535 (`.standard`), `preferredMaxLayoutWidth` 0, no
paragraph style in the marks; the label's frame equals `secondaryTextLayoutGuide`'s. Footnote: 13 pt (ascender 12.38,
descender -3.14, leading 2.49) at `.large`; 19 at xxxLarge; 23 at axMedium; 44 at axXXXLarge (leading -0.51). Both the
label and TextKit 2 set a line `lineHeight + leading` below the last (18.00 at `.large`).

M1, worst figure per case over five sizes (`.large`, xxxLarge, axMedium, axXXXLarge, `.large` bold) and three widths
(320, 390, 820 regular); horizontal = the larger of |ink left - rect left| and |ink right - rect right|; vertical = how
far the ink lies outside the lines' typographic box (0 = inside); "layout" = the largest difference between the label's
ink and the same range drawn by the replica's own TextKit 2 layout:

| Case | Part | Pass / run | Worst horizontal (where) | Worst left gap | Worst right gap | Worst vertical | Ink inside rect + 1 | Layout |
|---|---|---|---|---|---|---|---|---|
| a repeat among three marks | repeat | 0 / 15 | 5.42 (axXXXL, 820) | 5.42 | 5.33 | 0.00 | all | ≤ 0.67 |
| a date tag that wraps | repeat | 0 / 15 | 5.50 (axXXXL, 820) | 5.50 | 5.33 | 0.00 | all | ≤ 0.67 |
| the attachment alone on its last line | repeat | 0 / 15 | 5.33 (axXXXL, 320) | 5.33 | 5.33 | 0.00 | all | ≤ 0.67 |
| `Blocked by Buy paint` | blockedBy | 3 / 15 | 10.79 (axXXXL, 390) | 3.00 | 10.79 | 0.00 | all | ≤ 0.33 |
| `Blocked by` of two lines | blockedBy | 2 / 15 | 12.70 (axXXXL, 390) | 1.67 | 12.70 | 0.00 | all | ≤ 0.33 |
| a wrap leaving one word on the last line | blockedBy | 0 / 15 | 11.43 (axXXXL, 820) | 2.67 | 11.43 | 0.00 | all | ≤ 0.33 |
| Chinese title | blockedBy | 0 / 15 | 10.79 (axXXXL, 390) | 3.00 | 10.79 | 0.00 | all | ≤ 0.33 |
| emoji title (colour ink counted) | blockedBy | 3 / 15 | 12.85 (axXXXL, 390) | 3.00 | 12.85 | 0.00 | all | ≤ 0.33 |
| Hebrew (right-to-left) title | blockedBy | 0 / 15 | 12.77 (axXXXL, 320) | 3.00 | 12.77 | 0.00 | all | ≤ 0.33 |
| `Reference` before it (regular) | blockedBy | 3 / 15 | 10.79 (axXXXL, 390) | 3.00 | 10.79 | 0.00 | all | ≤ 0.33 |
| `Moved to Fri 11/27` before it (regular) | blockedBy | 3 / 15 | 10.79 (axXXXL, 390) | 3.00 | 10.79 | 0.00 | all | ≤ 0.33 |
| after a rotation (390x844, 844x390) | repeat / blockedBy | 0 / 4 | 1.78 / 1.33 | 1.56 / 1.33 | 1.78 / 0.66 | 0.00 | all | ≤ 0.33 |
| after a reuse, and a fresh cell | repeat / blockedBy | 0 / 4 | 1.78 / 1.33 | 1.56 / 1.33 | 1.78 / 0.66 | 0.00 | all | ≤ 0.33 |
| the first paragraph (`Due tomorrow\nBlocked by…`) | blockedBy | 0 / 1 | 1.33 | 1.33 | 0.66 | 0.00 | all | 0.33 |

The nine passes are `.large` bold (its "B" bears 1.00). Reused and fresh cells' rects are equal within 0.5; the
`marks` rect is the first line only (0, 0, 85.83 by 18.00), `blockedBy` the second (0, 18.00, 126.99 by 18.00).

What fails, measured: (1) **the repeat symbol's image is wider than its ink**, by the same margin on both sides (1.58 to
1.78 at `.large`, 2.55 to 2.82 at xxxLarge, 2.91 to 3.10 at axMedium, 5.33 to 5.50 at axXXXL), and the image's
`alignmentRectInsets` are 0 across (they give no correction); (2) **the first glyph's side bearing** ("B": 1.33 at
`.large`, 1.67 at xxxLarge and axMedium, 3.00 at axXXXL; 1.00 bold); (3) **a wrapped line's trailing space** is in its
typographic width (the right gap of every multi-line paragraph: about one space, 3.6 at `.large` to 12.8 at axXXXL).
None is the layout: the replica's own drawing of every range lies within 0.67 of the label's ink (line breaks, the
`.standard` push-out of an orphan, line positions, the attachment's place, fallback fonts and right-to-left alike);
containment (ink inside the rect grown by 1) and the vertical rule hold in all 174.

### M2, the bands at 390 (points; band = from the words' frame's bottom to the cell's bottom, or to the plan button's top when it stands under the marks)

| Size | Mark alone: band, repeat rect | Line alone: band, `Blocked by` rect | Both stacked: band, repeat, line | Reference row, plan button |
|---|---|---|---|---|
| `.large` | 34.67; 17.00 by 13.33 | 34.67; 126.99 by 15.51 | 52.67; 17.00 by 13.33, 126.99 by 15.51 | beside (87 by 44), band 52.67 |
| xxxLarge | 42.00; 24.67 by 19.33 | 42.00; 176.89 by 22.67 | 66.00; 24.67 by 19.33, 176.89 by 22.67 | beside (119 by 44), band 66.00 |
| axMedium | 46.67; 30.00 by 23.33 | 46.67; 207.10 by 27.45 | 75.67; 30.00 by 23.33, 207.10 by 27.45 | under (131 by 44), band 60.67; the line's rect ends 0.22 above the button's top |
| axXXXLarge | 71.67; 56.67 by 44.33 | 123.67; 205.73 by 105.02 (two lines) | 175.67; 56.67 by 44.33, 205.73 by 104.51 | under (249 by 52), band 160.67; the line's rect ends 0.35 below the button's top |

(After fix round 3: a `Blocked by` rect ends at its last line's descent, so its height lost the leading below it
(18.00 to 15.51, 24.00 to 22.67, 29.00 to 27.45) and at axXXXLarge, where the leading is -0.51, gained 0.51 (104.51 to
105.02, 104.00 to 104.51). The bands and the repeat rects are unchanged. Fix round 1 had changed one figure: at
axXXXLarge the two-line `Blocked by Buy paint` rect is 205.73 wide, 215.12 before.)

D53's areas as the test computes them (each rect grown toward 44 by 44, centred, clipped to the band and the cell, its
leading edge kept off the circle where they overlap down, off a plan button beside; with both, split at the midpoint
between the repeat rect's bottom and the line's top), width by height, `.large`, xxxLarge, axMedium, axXXXLarge: mark
alone 36.50 by 33.71, 44.00 by 37.42, 44.00 by 39.90, 56.67 by 44.33; line alone 126.99 by 33.76, 176.89 by 37.34,
207.10 by 39.72, 205.73 by 105.02; both stacked, repeat 36.50 by 20.19, 44.00 by 26.55, 44.00 by 31.28, 56.67 by 44.33
and line 126.99 by 31.57, 176.89 by 34.79, 207.10 by 37.44, 205.73 by 104.51; the reference row as both at `.large` and
xxxLarge, and the line clipped at the plan button's top at axMedium (29.38 tall) and axXXXLarge (104.16 tall). Task 5
reads these as its expected values (within 0.5). (Fix round 3 changed only the line's areas: before it, line alone
34.67, 38.00, 40.50, 104.51 tall and both stacked 32.48, 35.45, 38.22, 104.00; the axXXXLarge reference row's line was
not clipped. The mark's areas and the axMedium reference row's 29.38 are unchanged.)

**The reference row's line and the plan button under it, as it ends (fix round 3; printed by `the_bands_per_size`,
`line-past-plan-top`).** At axMedium the `Blocked by` rect is (64.67, 81.67, 207.10 by 27.45), its bottom at 109.12,
0.22 ABOVE the button's top (109.33): the 1.34-point overlap below is gone with the leading. At axXXXLarge the rect is
(94.33, 196.84, 205.73 by 104.51), its bottom at 301.35, 0.35 BELOW the button's top (301.00), across the button's width
(94.33 to 299.95 of 94.33 to 343.33): the rect's last line is ascent to descent (52.51) where this size's pitch is
52.00. So one sub-point overlap remains, at axXXXLarge, not axMedium; Task 5 clips the area to the band either way and
keeps its axMedium test (whether it also tests axXXXLarge, where the overlap now is, is the controller's).

**Before fix round 3: the axMedium reference row, the line under the plan button (recorded, not a test).** In the cell's space at 390:
the `Blocked by` rect is (64.67, 81.67, 207.10 by 29.00), its bottom edge at 110.67; the plan button, under the marks,
is (64.67, 109.33, 131.00 by 44.00), its top edge at 109.33. So the rect's BOTTOM edge lies 1.34 below the button's TOP
edge, across the button's whole width (64.67 to 195.67; the rect runs on to 271.77). The label's ink of the line ends
3.00 above the rect's bottom (at 107.67), so no drawn pixel is under the button: the overlap is the last line's descent
and leading (29.00 = `lineHeight` 27.45 + `leading` 1.55). Nowhere else at the four sizes does a rect reach the button
(axXXXLarge: the rect ends at 300.84, the button begins at 301.00). `MarksReplica` does not expose the band: its rects
are the text's alone; the band (the words' frame's bottom to the cell's bottom, or to the plan button's top) is the
cell's to take, and Task 5 clips the control's area to it, as D53 says.

### Task 8, M5 turn about, the per-state figure, the rects, M6

Main is `0093b1d9` (origin/main, the slice's merge base) in a detached worktree in the builder's scratch folder,
carrying the test patch of `8605d3d6` (`git diff b6969748..8605d3d6 -- native/Tests/TypingFeelTests.swift`, applied,
never committed) less the two tests that name code only the head has (`test_the_replica_layouts_of_a_marked_page_s_first_draw`
and `test_the_day_sheets_reading_on_a_large_workspace`, with their helpers: one contiguous block). The head is
`8605d3d6`. Each built once (`build-for-testing`, its own derived data) inside one taking of the lock (21:37 to 21:52,
nothing else of ours running; every log names only its own root), then `test-without-building` with
`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, main then head. Every figure is the test's own median of five runs, ms per
keystroke to the list laid out (`placed` draft, `few` events, `none` moves). Load is the 1-minute average at the
pair's start and end. Pairs 1 to 3 are the plan's; pairs 4 and 5 were added at once with the same builds (a second
taking, 21:52 to 22:02) because the 300-line head read above main in every one of the first three.

**The typing tests, turn about.** Marked = `typingWorkspace(…, linked: true, marked: true)`: line 150 (or 5) a to-do row
`Due tomorrow · ⟨repeat⟩` over `Blocked by 2` (its blockers `todo-1`, `todo-4` on the same page), 604 links.

| Pair | Load | Marked 300, main / head (head − main) | Marked 10, main / head | 300, main / head | 10, main / head |
|---|---|---|---|---|---|
| 1 | 11.8 to 7.7 | 8.322 / 8.361 (+0.039) | 3.732 / 3.739 (+0.007) | 8.061 / 8.133 (+0.072) | 3.606 / 3.599 (−0.007) |
| 2 | 7.7 to 6.2 | 8.237 / 8.363 (+0.126) | 3.791 / 3.719 (−0.072) | 8.056 / 8.075 (+0.019) | 3.590 / 3.593 (+0.003) |
| 3 | 6.2 to 7.1 | 8.221 / 8.465 (+0.244) | 3.720 / 3.763 (+0.043) | 7.967 / 8.226 (+0.259) | 3.630 / 3.670 (+0.040) |
| 4 | 6.9 to 6.8 | 8.237 / 8.322 (+0.085) | 3.738 / 3.780 (+0.042) | 8.047 / 8.092 (+0.045) | 3.574 / 3.557 (−0.017) |
| 5 | 6.8 to 7.2 | 8.234 / 8.434 (+0.200) | 3.656 / 3.752 (+0.096) | 8.013 / 8.084 (+0.071) | 3.571 / 3.581 (+0.010) |
| Bar | | 10.56 | 4.0065 | 10.56 | 4.0065 |
| Spread (pairs 1 to 3; 1 to 5) | | 0.101; 0.101 | 0.071; 0.135 | 0.094; 0.094 | 0.040; 0.059 |

**Verdict: no slice's miss, and no machine's miss.** Every median of both builds is under its bar (the largest, head
8.465 against 10.56 and head 3.780 against 4.0065), so the turn-about rule has no missed bar to attribute. Recorded
plainly beside it: **at 300 lines the head reads above main in every pair**, marked by +0.04 to +0.24 (mean +0.14, about
1.7 %; over main's spread in pairs 2, 3 and 5) and unmarked by +0.02 to +0.26 (mean +0.09; over the spread in pair 3
only). At 10 lines the head is within main's spread in every pair. ("Main's spread" is the range of main's five
medians, pairs 1 to 5, in that column; "over" or "within" it compares the pair's head − main with it.) The cause is not measured; read from the code, the
keystroke's timed span (`insertText` and the layout) on the head adds, per to-do cell laid out, the frames' key compare
in `placement()` (with `RowFacts`' larger equality: labels and blockers) and the controls' placement from the kept
rects; no replica runs on a keystroke (pinned by `a_keystroke_that_keeps_the_marks_does_not_move_the_controls`).

**The per-state figure** (`test_the_list_reading_of_a_marked_page_per_state`: `ListReading` of the marked 300-line page
with ` and then` typed into line 150, 101 to-do rows, the state's index built once reusing the one before, 20 runs,
median), turn about in the same taking, load 7.1 to 7.6:

| Pair | Main | Head | Head − main |
|---|---|---|---|
| 1 | 5.905 | 6.025 | +0.120 |
| 2 | 6.010 | 5.914 | −0.096 |
| 3 | 5.749 | 5.856 | +0.107 |

Spread 0.261. **Passes**: the head is within main's plus 1 ms in every pair (largest +0.12), and within the spread.
(The index reusing, built once and not timed, read 73 ms on the head in the trial run; printed only.)

**The rects** (`MarksReplicaTests.the_replica_layout_costs_under_a_millisecond_at_the_largest_size`, on request:
`Book the flights`, `Due tomorrow · Since Nov 3 · ⟨repeat⟩`, axXXXLarge at 390, available width 279.67, one uncached
`MarksReplica.rects`, median of 50): **0.131 and 0.135 ms** (a trial run before, 0.134). Bar 1 ms: **passes**. Single
runs reach 0.51 to 0.66 at most.

**The first draw of the marked page of 300** (`test_the_replica_layouts_of_a_marked_page_s_first_draw`, printed, not
budgeted): the first draw lays out **4 to-do cells, each running the replica once (4 layouts)**; those four replayed
cost **0.099 and 0.100 ms** together (median of five), against a first draw of 558 and 494 ms (713 and 715 in two
trial runs). Bringing line 150 to the middle of the screen (73.5 and 73.1 ms) leaves **9 to-do cells that have run 9
layouts in all**, replayed at **0.309 and 0.302 ms**. The marked line's cell draws
`Due tomorrow · ⟨repeat⟩\nBlocked by 2` and has run the replica (asserted). What a person waits for on opening the page
is the draw, not the replica: under 0.1 ms of about half a second.

**M6, the day sheet's reading** (`test_the_day_sheets_reading_on_a_large_workspace`, on the head, twice: the picker of
`todo-1` on `largeWorkspace(tasks: true, linked: true)`, through `DayViewController.readSheet`, 2,999 options, median
of five):

| Run | Load | Warm (index lent) | Cold (no index) |
|---|---|---|---|
| 1 | 7.3 | 81.491 | 196.794 |
| 2 | 7.2 | 82.249 | 202.889 |

(Trial runs: warm 80.112, cold 195.673; the bite run below, warm 82.194, cold 200.827.) Bar 150 ms warm: **passes**.
Cold is about 2.4 times warm: the year of drafts parsed again, which the lent index spares a sheet's first reading. The
reader itself, lent that index, applies one reading, `holdsAnIndex` is true, and after `forget()` it is false.

**The editor's first fill and its hold, as Task 6's tests read them (quoted, not timed here).** The first fill is made
on the main actor before presenting, from the day screen's newest index (`DayViewController.swift:1262`,
`RepeatEditor.Value.of(…)` with `shownAt: model.state.published, awaiting: nil`), so the editor is filled when it
appears and nothing waits inside the presentation's animation: `edit_repeat_from_a_day_row_presents_the_editor_after_the_hand_over`
finds `navigation.viewControllers.first is RepeatEditorController` and `day.sheets.repeatEditor?.taskId == "water"` as
soon as the sheet is presented, and `the_first_reading_reuses_the_lent_index` finds
`day.screen.indexesBuilt == built` ("the reading built its own index, off the main actor") with the gate's
`lent == [true]`. The hold after a send waits for one reading at or past the send's published number
(`RepeatEditorModel`, `.awaitingShow`), that is one warm reading off the main actor, M6's 81 to 82 ms on this fixture;
`each_send_begins_and_ends_one_action` finds `h.model.actionsBegun == begun + 1` per send.

**The new bars bite** (each limit turned to 0.001 ms, not committed, one run): M6 failed, "XCTAssertLessThanOrEqual
failed: ("82.193791") is greater than ("0.001") - ms, the day sheet's reading with the index lent"; the rects failed,
"Expectation failed: median < 0.001 … median → 0.13775". The marked typing tests use the existing budget check; the
per-state figure has no bar of its own (judged turn about).

## Decisions made while building

(Written by the builders, each under its own heading.)

### Task 1

### Task 2

### Task 3

- **`ReadAt` is lifted out of the generic `OffMainReader`** to a top-level `ReadAt` in `OffMainReader.swift`, with
  `OffMainReader.ReadAt` a typealias of it. A type nested in a generic class is a different type for each
  specialisation, so `RowSheets` could not take the readings of both Tasks' reader and the day screen's. Every existing
  spelling (`TasksViewController.ReadAt`, `OffMainReader<LocalDate, Int>.ReadAt` in `OffMainReaderTests`) compiles
  unchanged.
- **The Tasks site's `answered` compares the owner by code units for both sheets** (`hasSameCodeUnits`). Before the
  lift the picker's answer did, the editor's used `==`; the two differ only for an owner id canonically equal but not
  equal by code units, which the slice's rule settles. `sheetStartable` and `stillRepeatable` keep their `==` as they
  were.
- **The list a send's notice is of** (`Acted.view`) is captured by the site's `began` into `sheetSendView`, read by
  `answered`: one action at a time, and `ended` and `answered` run in the same turn, so no other `began` falls between.
- **`RowSheets.read` with a nil reading applies nothing** (the brief's signature takes an optional; Tasks unwraps its
  `TasksReading.Sheet?` first, as before). In `moved`, the picker's branch is `break`: before the lift it called
  `blockerPickerRead(nil, …)`, whose nil case did nothing.
- **`RowSheets` is the sheets' presentation delegate; `TasksViewController` no longer conforms to
  `UIAdaptivePresentationControllerDelegate`** and keeps `presentationControllerDidDismiss(_:)` as a forwarding method
  (the tests call it directly). `blockerPickerDismissed(_:)` is folded into `RowSheets.presentationControllerDidDismiss`;
  `sendLinks` is private to `RowSheets` (no test or other file named either).
- **`TasksViewController.sheetAnchor(of:)`** builds the `RowSheets.Anchor` from an item (the list and
  `anchorRect(of:)`), used by both present paths and `presentSheet(_:for:)`.
- `TasksViewController+Actions.swift` is unchanged: nothing it calls moved.

### Task 4

- **M1 restated by the controller: layout within 1, ink contained, excess at most 6 a side, after trailing space is
  dropped; ink rects not taken.** The replica stands; Task 4b is not built. Every M1 test asserts the three checks
  (and the vertical box rule as before) and passes, 174 / 174.
- **Fix round 1, correction (a):** each line's rect ends at the rightmost caret position among its characters before
  the spaces that end it (`NSTextLineFragment.locationForCharacter(at:)`), not at its typographic width. Subtracting
  the space's width would not do: TextKit caps a wrapped line's width at the container's (seen: 240.00 for words 239.66
  wide plus a space), so the caret is read instead, over every character so that a right-to-left word ending the line
  is still covered. Pinned by `a_wrapped_line_s_rect_ends_at_its_last_word` (red at axXXXLarge: 240.00 against
  230.98).
- (First run, before the ruling.) **M1 failed (Cost, measured, Task 4); the plan stopped here for the controller's ruling.** The `MarksReplicaTests`
  M1 tests are left failing on `measured.horizontal <= 1` alone (160 issues); nothing was loosened. Every other
  expectation holds: containment in the rect grown by 1, the vertical rule, the reuse and rotation equalities, the
  paragraphs, M2.
- **No principled correction of the replica's layout is needed or available: its layout agrees with the label's**
  (its own drawing within 0.67 of the label's ink in all 174). What differs is what a rect means: TextKit's typographic
  line bounds and the attachment's image frame, against ink. Two corrections would close it, neither built: (a) per
  line, end the width at the last non-whitespace character (`NSTextLineFragment.locationForCharacter(at:)`), which
  removes the trailing space (the right gaps of 3.6 to 12.8) and is right for a control anyway; (b) ink rects: each
  line's glyph image bounds (Core Text's `CTLineGetImageBounds` on the line's string) and, for the repeat symbol, the
  image's own opaque bounds measured once per size and weight. (a) alone still fails on the first glyph's bearing (1.33
  to 3.00) and the symbol's margins (1.6 to 5.5). (a) with (b) is what the "layout" column measures (the replica drawn
  and its ink taken), so would pass by these figures, at a cost not measured here (a render or a Core Text pass per
  rect computation; Task 8's 1 ms bar). The alternative reading: keep typographic rects and state M1's horizontal rule
  as "the ink inside the rect grown by 1, the replica's drawn ink within 1 of the label's" (which passes all 174), a
  change of the rule that is the controller's to make, not the builder's.
- **The emoji case counts colour ink**: a colour emoji draws in its own colours whatever the sentinel, so the
  sentinel-only box missed the glyph (a 69-point "difference" at axXXXL 390 in the first run). The emoji case takes
  every opaque pixel (the rest of the marks being clear, only the target paragraph can draw one); stricter, not looser.
- **The orphan case is found in the replica's lines and checked in the label's ink**: the label's strategy `.standard`
  pushes a word down to avoid a one-word last line (seen: "for / the hall"), and TextKit 2 with `.standard` does too
  (Core Text without it does not). A width leaving `hall` alone exists at every size and width, and the label drew it
  so in all 15.
- **The line pitch is `lineHeight + leading`** (18.00 at `.large`, not `lineHeight` 15.51) in both engines; the box
  rule uses it per line, ascent to descent within it.
- **Blockers are given a row on a page of their own** in the fixtures: a link is in force only while its blocker has a
  live row (`TodoIndex.readBlockers`).
- **`MarksReplica.Layout`** (the configured TextKit 2 storage and manager) is internal so the tests draw and read
  lines from the very layout `rects` uses; `marksText` is internal as asked, nothing drawn changed.
- `Blocked by` is found as the paragraph after "\n", or the whole string when it begins `Blocked by` (no other mark
  begins so), as `Rects` takes only the string. (Superseded in fix round 2, below: the prefix is tested first.)
- **The excess limit of 6 is FITTED to today's repeat symbol**: its worst is 5.50 (axXXXLarge, 820), the symbol image's
  own margin at the largest size; bold was measured at `.large` only. A miss after an OS update (a redrawn symbol, a
  new font) reads as drift to be measured again, not as a replica fault.
- **Fix round 2, the vertical check made honest.** M1's lines' box is now built from the label's ink (it was built
  from the rect under test, so a rect taking in a line too many passed), and a fourth check holds the rect inside that
  box grown by 1 up and down. Shown to bite: with `blockedBy` made to take one extra line, axXXXLarge (which passes
  honestly) fails it in all 24 of its `Blocked by` measurements ("the rect (0.0, 0.0, 205.73, 156.51) reaches 52.0
  past the ink's lines"); containment and excess did not catch it. **Measured, it fails without the mutation, by the
  leading and nothing else:** each line's rect is the line's pitch (`lineHeight + leading`), the box ascent to descent,
  so the rect's bottom passes the box by the font's leading wherever the leading is over 1: 2.49 at `.large` (and
  bold), 1.33 at xxxLarge, 1.55 at axMedium; 0 at axXXXLarge (leading -0.51), and never at the top. No slack was
  added; the ruling is the controller's (the rect's last line ending at its descent, or the box taking the leading).
- **Fix round 2, a blocker's title can hold a line break.** `Blockers.words` (Core, `RepeatRule.swift`) interpolates
  the title as the server sends it (`TodoTask.title`, nothing strips "\n"), and `TodoBlockCell.marksText` appends the
  words unchanged. So the paragraphs are taken as `marksText` builds them: a string that begins `Blocked by` is that
  paragraph whole (no marks); otherwise the first "\n" ends the marks (no mark's own words hold one). Pinned by
  `a_blocker_title_holding_a_line_break` (red: marks (0, 0, 93.16 by 18.00), `Blocked by` only the second line).
- **Fix round 2, a blank line adds nothing**, pinned by `a_blank_line_adds_nothing`; and `MarksReplica.Layout` asserts
  (`assertionFailure`) the one configuration it replays, `numberOfLines` 0 with `.byTruncatingTail`.
- **Fix round 2, the one-word check tightened to 1 point fails on the glyph's left bearing**: the lone word's ink
  begins 1.00 (`.large`, bold at 390 and 820), 1.67 (xxxLarge, axMedium), 2.67 (axXXXLarge) right of the line's start
  (14 of 15). Not loosened; the controller's.

- **Fix round 3, ruling (a): a paragraph's rect ends at its last line's descent.** Each line's box runs from its top
  down ascent to descent of its font (`ascender - descender`), not its typographic height (which holds the leading
  below it); the union keeps the leading between lines. At axXXXLarge (leading -0.51) the same rule makes a line 0.51
  taller than its pitch. The honest vertical check (20594aea, the red for it) then passes as written: M1 175 / 175,
  the rect past the ink's lines at most 0.51 (axXXXLarge). M2's `Blocked by` rects and D53's line areas changed by the
  leading (Cost, measured); the axMedium overlap with the plan button is gone (0.22 clear), and one of 0.35 appears at
  axXXXLarge.
- **Fix round 3, the lone last word**: the check is typographic now, the replica's last line's origin and the caret
  before its first character within 1 of the line's start (0.00 everywhere); the ink's bearing is the excess check's.

**For Task 5 (from Task 4):**

- (a) `rects` must be computed after layout (`layoutSubviews` or later): `availableWidth` reads the secondary guide's
  frame, which is stale until the content view lays out.
- (b) Both the touch area and the `accessibilityFrame` of each control are clipped to the band, with a test at
  axMedium on a reference row (measured 1.34 into the plan button before fix round 3, 0.22 clear after it; the one
  overlap left is 0.35 at axXXXLarge; Cost, measured, Task 4).

### Task 4b

### Task 5

- **The rects' cache key**: `FramesKey { facts, regularWidth, contentSize, legibilityWeight, width }` (the width is
  `MarksReplica.availableWidth`), beside the secondary guide compared by identity (`guide !== rectsGuide` drops the
  kept rects). Dimmed and pressed are colours and in neither. The replica runs in `placement()`, reached from
  `layoutSubviews` (after `contentView.layoutIfNeeded()`, so the guide's frame is current) and from the elements'
  frame getters; never from `updateConfiguration`. A keystroke that changes neither the marks nor the width costs one
  key compare (pinned: `a_keystroke_that_keeps_the_marks_does_not_move_the_controls`, `replicaLayouts` unchanged).
- **Measured: a size change does not give the content view a new guide.** `.large` to `.accessibilityMedium` through
  the window's trait override keeps the cell and its `secondaryTextLayoutGuide` (the same object); the frames' key (the
  size) is what runs the replica there. The marks going and coming back gave another guide object each time (never
  nil). `a_new_secondary_guide_is_taken_by_identity` keeps its name and pins what was measured: the controls follow the
  size on the same guide, are hidden when the marks go, and follow the new guide when they come back. A nil guide is
  handled (both hidden) but no UIKit path here gave one.
- **A part gone is hidden at once in `updateConfiguration`** (no marks, no repeat, or a line that opens nothing); where
  a part lies waits for the next layout. New marks call `setNeedsLayout()` (on a marks cache miss only), since marks of
  the same height lay out the content view and not the cell.
- **D53's areas are the M2 test's formula**, in the cell: grown toward 44 by 44, clipped to the band (the words'
  bottom to the cell's bottom, or the plan button's top when it is under), the leading edge off the circle, the
  trailing edge off a plan button beside, split at the midpoint with both. The reference row's controls measure at
  390 (width by height): `.large` repeat 36.50 by 20.19, line 126.99 by 31.57; axMedium line 207.10 by 29.38;
  axXXXLarge line 205.73 by 104.16, all as Task 4 recorded. **Each element's frame is its part clipped to its area**,
  so neither the touch area nor `accessibilityFrame` meets the plan button: shown to bite by returning the line's
  unclipped rect (a change not committed): axXXXLarge failed, "Blocked by Buy paint (94.33, 196.84, 205.73, 104.51)
  over the plan button (94.33, 301.0, 249.0, 52.0)" and out of its band; axMedium (0.22 clear) passed, as measured.
- **The owner check**: a press records the row it began on (`touchDown`); the repeat's report and the line's request
  go only while the cell still shows that row (the menu's items capture the row they were made for, as the circle's
  menu does). A reconfigure for another row cancels a press in progress and its pressed look.
- **`blockedControl` is a `.custom` `UIButton` subclass (`MarksButton`)** with no title, image or background, so it
  draws nothing (the plan's Questions 7 said `.plain()` with a clear background; `.custom` is the same with less);
  `repeatControl` is `MarksControl`. Both have their pressed look through an `isHighlighted` override calling the cell,
  which rebuilds the marks with the part in `.tertiaryLabel` synchronously (`updateConfiguration(using:)`, as a
  keystroke does).
- **VoiceOver's activation**: the repeat's element reports `editRepeat`, the one-line button's element requests the
  line; the menu's element returns false, so the system taps at its middle, on `blockedControl`, which opens the menu.
  There is no public pop-up trait: the menu's element is `.button` with `accessibilityRespondsToUserInteraction`; no
  new words are added.
- **A line on a document page is a button** (`Mount the mirror` in 3749, its blocker on `Errands`), as the brief's
  `several_are_a_menu_…` says (a line, as on Tasks; the day screen refuses to open it, Task 7). D56's sentence calling
  it words is the design's; the brief and Tasks win.
  - *Note, 2026-12-07 (Task 7, Fix round 1):* overruled. The Tasks row does not draw such a line as a button
    (`TaskRowLook.blockedControl` decides by `Blocker.opens`, nil for a line with no day), so D56 was not departed from
    by Tasks and is not by the day row: a document page's line is words, and disabled in the menu. See Corrections.
- **A blocker in force with no line cannot be made from a workspace**: `TodoIndex.readBlockers` keeps a link only while
  its blocker has a live row, and `Blockers.line` finds that row. The words form (and the menu's disabled item) is
  tested on a cell configured directly with facts made by hand (`@testable import DaythreadCore` in `RowMarksTests`
  for `RowFacts`' memberwise init).
- **`spoken_leaves_out_the_repeat_and_blocked_by` (Core)**: "Due tomorrow, Since Nov 3, Reference" cannot be one row's
  (Since is a plan row's for today, Reference a reference row's). It pins a plan row moved on (`Due Sat, Moved to Fri
  11/27` at regular width, `Due Sat` compact) and a reference row (`Due tomorrow, Reference`; `Due tomorrow`), each
  with a repeat and a line.
- **Test corrections after the red** (the code unchanged by them): `the_elements_are_…` reads the views' frames, not
  their `accessibilityFrame` (empty for a view without VoiceOver running); the words' hit is a view inside the text
  view (`isDescendant(of: line)`); a press and release leave the same string and colours (the symbol's image object is
  made again, so `isEqual` is false); the screen-to-cell conversion uses `convertToScreenCoordinates`' offset; the
  reference row's arguments are typed (a second red commit, `b4b96e06`, for CI's compiler as for this one).

### Task 6

- **The hand-over sends nothing by itself (the code wins over the brief).** `AppModel.handOverHisWords(owner:)` writes
  his words to the engine and waits for a state that draws them (`draftsWritten`); their save goes to the server ahead
  of the first command (the outbox's order), as for every row action. So opening a sheet sends nothing, and the
  brief's "the save of his words is in `server.sent` before anything is presented" cannot hold. The four hand-over
  tests hold the write in the store instead (`TestStore.holdPut`, and `waitingPuts`, added): nothing is presented
  while it waits, then the sheet is. `edit_repeat_for_a_row_just_typed_waits_for_its_to_do`: a row offers its third
  group only once a state draws its to-do (`RowFacts` reads the screen's index of the drawn workspace), so the test
  types on in a row already drawn and checks the state with his newest words is drawn before the editor opens.
- **`OffMainReader.forget()` bumps the reset count** (the plan said it would not): otherwise a reading out when the
  sheet closes would keep its index when it returns, against "a closed sheet holds no index". It is now what
  `accountChanged()` was, and `accountChanged()` calls it. Pinned by `a_reading_out_when_forgotten_keeps_no_index`.
- **The reader's lists are `DaySheetReading` (the reading with its `DaySheetAsked`), not `TasksSheetReading`:**
  `applied` is handed no ask of its own, and `sheetApplied` needs the opening the reading was asked for.
- **`dismissSheetsIfAway()` runs first in `showDay()` and again at its end** (with the ask for the sheet's reading):
  at the start `openPage` is still the page drawn before, so midnight moving the page shown is seen only once the
  draw has handed the new page. `accountChanged()` makes the reader forget, so it is not also called.
- **P1:** `sheetStartable` and `stillRepeatable` compare the owner by code units (`hasSameCodeUnits`), pinned by
  `a_sheets_owner_is_compared_by_code_units` ("é" composed against decomposed).
- **P2: no per-send field copied from Tasks.** The day site's `answered` reads `sheetRow`, the row, page, day and
  account the sheet was opened from, set before presenting: no sheet presents while an action is out, so it cannot
  change while a send is out.
- **The model's counter** is `AppModel.actionsBegun` (`@ObservationIgnored`, counts each `beginAction` that
  succeeded); `actionOut` became `private(set)` for the tests.
- **Bite checks:** with the `sheetComing` guards and the `endEditing(true)` taken out, `a_second_request_…` and
  `edit_repeat_ends_editing_before_the_wait` fail (see the report); restored.
- **M3** (on the simulator against 3749, inside the lock, through a throwaway UI test that was never committed): with
  the caret at the end of `Repeat me` and the keyboard up, the circle's menu opens with the keyboard still up and the
  caret still on the line (a menu leaves the first responder alone). Choosing `Repeat…` brings the editor up at
  `.medium` with no keyboard behind it and no line focused (D64 ends editing first); after Done the sheet goes and
  neither comes back (the caret is not put back, as planned). At the largest accessibility text size both sheets open
  over the day page with their title, the row's words under it and Done readable; the picker's search field and rows
  and the editor's Repeat, Every, the weekday circles and From wrap or scroll, nothing clipped.
- **Fix round 1 (`sheetRow` and the page a send names):** `sheetRow` is set only once `RowSheets` has presented the
  sheet (a present refused, off-window or with something else up, leaves the row before it), and it is kept after the
  sheet goes. The day site's `pageId` is that row's page, not `openPage` at send time, so `Done`'s send (made in the
  dismissal's completion) names the page the sheet was opened on even when another page is shown by then; its notice
  is then said on no page. Keeping the row past the close does not meet `dismissSheetsIfAway()` (it acts only while a
  sheet is up) and cannot be overwritten mid-send (no sheet presents while a send is out, nor while one is still
  dismissing). Pinned by `a_present_refused_leaves_the_sheets_row_as_it_was` and
  `a_send_after_done_names_the_rows_page_when_the_page_shown_changed`.

### Task 7

Carried from Task 5's review:

- **A1, the line's control quiet from its init**: `MarksButton` now runs `MarksControl.makeQuiet` in `init(frame:)`
  (hidden, no element) and takes focus only while shown. Measured on a fresh cell before the change: the button was
  NOT hidden (the red); `isAccessibilityElement` was already false (an untitled `.custom` button) and
  `canBecomeFocused` false on this simulator: the review's premise held for the first only. Pinned by
  `the_controls_are_quiet_until_placed` (a fresh cell, and a row with a repeat and no line).
- **A2, VoiceOver's activation**: measured before the change, the `Blocked by` element's default activation point was
  already its frame's midpoint and lay on `blockedControl` (and a hit test there reached it) in the button and the menu
  form at `.large` and the largest size: green before any change. The override (`accessibilityActivationPoint`, the
  midpoint of `accessibilityFrame`) is added as asked, so it no longer rests on the system's default; pinned by
  `voiceovers_activation_of_the_line_lands_on_its_control`. The repeat's element now returns true after an attempted
  report, taken or refused: before, a refused one returned false and the system's tap at the control reported a
  second time (red: two reports). Pinned by `one_activation_of_the_repeat_makes_at_most_one_report`.
- **A3, the owner check, and a defect it found**: `a_press_begun_on_one_repeating_row_reports_nothing_once_the_cell_shows_another`
  FAILED on the code as built: a report went out after the cell was given the second repeating row. `configure`'s
  `cancelTracking(with: nil)` ends the press with `.touchCancel`, whose action cleared `pressOwner`, so the tap that
  followed fell back to `actionsOwner` (the new row) and passed the owner check. Fixed by keeping the press's owner
  across that cancel (only that change made the test pass, which is what measured the cause). Shown to bite with the
  owner check in `report(_:for:)` removed (not committed): "RowMarksTests.swift:702:9: Expectation failed:
  lone.reported.isEmpty" (and the four menu tests of `RowActionsTests` that pin the same check).
- **A4**: the `print` calls are gone; the control areas' recorded sizes are now in their expectations' messages.
  `a_new_secondary_guide_is_taken_by_identity` now pins identity: with the marks back at the same size (the frames'
  key equal to the kept one) the same cell's content view has another guide object, and the replica runs exactly once
  more for it. Shown to bite with the identity check replaced by `rectsGuide == nil` (not committed):
  "Expectation failed: back.replicaLayouts == bareLayouts + 1". The guide's sameness across a size change (Task 5's
  measurement) is UIKit's, not the cell's, and is not asserted.
- **A5**: reverted in Fix round 1 (below); the Corrections now record the opposite.

Task 7 proper:

- **`lineRequested(rowID:line:)`** is wired to `document.onLineRequested` in `viewDidLoad`. Refused in silence while
  `sheetComing` or anything is presented (a sheet coming or up: the sheet has the screen, D64; nothing is opened
  under it and its row's send is not disturbed: chosen and pinned by `a_line_while_a_sheet_is_coming_or_up_does_nothing`),
  for a line with no day (a backstop since Fix round 1: the row draws such a line as words and never sends it; pinned
  by `a_line_on_no_days_page_does_nothing`, which sends through `onLineRequested` directly), and for a line the row no longer shows. The last reads the row's facts as
  `rowStillOffers` reads a row (Questions 16): `drawnFacts(ofRow:holding:afterHandOver:)`, factored out of
  `drawingThatOffers`, which now uses it too (behaviour unchanged: Task 6's suites pass). Then on the page shown it
  opens whether or not an action is out; to another day it is refused while `model.actionIsOut`.
- **`openLine(_:on:)`** commits the composition and ends editing first, then takes the jump at once when the day is
  the one drawn and the screen is in its window, the flag being the sheets' reader's `inWindow` (set in
  `viewIsAppearing`, cleared in `viewDidDisappear`). Measured: right after the tab bar's `selectedTab = todayTab` it
  is still false, so Tasks' path keeps its jump for the first draw (`AppTabBarTests`' "not taken at once" passes
  unchanged); `view.window != nil` was not used for that reason (not measured; the reader's flag is the screen's
  own appearance). Tasks' call otherwise unchanged: off the window it was already committed and not editing.
- **`a_line_gone_by_the_jump_says_couldnt_find_that_line`** needs the check to pass and the draw to see the row gone.
  The test keeps the server's next state back in a `StateRelay`, queues the menu item's tap as a main-actor job, then
  releases the relay: the tap is checked against the state drawn, the model takes the kept state next, and the screen
  draws tomorrow from it (the main actor runs its jobs in the order queued, both before the next layout pass).
- **Bite checks** (each a change not committed, `DayLineTests` run once): the sheet guard removed:
  `a_line_while_a_sheet_is_coming_or_up_does_nothing` failed (tint, offset); the row's check removed:
  `a_line_no_longer_shown_by_the_row_does_nothing` failed (day, offset, tint); a nil day taken as the day shown:
  `a_line_on_no_days_page_does_nothing` failed (`Couldn't find that line` said); the action-out guard removed:
  `open_line_to_another_day_while_an_action_is_out_does_nothing` failed, and with it the action's notice lost its
  `Undo` (Review Focus 5); the in-window condition removed: `open_line_from_tasks_still_waits_for_the_first_draw`
  failed (the jump taken while away, nothing tinted at the draw).
- **The exempt tests** (`RowActionsTests`' two through the list, `DayRowSheetsTests.the_repeat_mark_presents_the_editor`)
  were green at once on the merge; each was seen to fail with its rule turned the other way (recorded in the report).
- **Fix round 1 (D56 stands; the day row does what the Tasks row does):** `TodoBlockCell.LineForm` decides by
  `Blocker.opens`, not by `line != nil`: the button only for one blocker whose line is on a live day page; one whose
  line is on a document page (or has none) is words (control hidden, `.staticText`, no activation; a tap there is a tap
  on the marks, the caret at the words' end); in the menu of several its item is disabled. Red first:
  `one_blocker_on_a_document_page_is_words`, `a_menu_disables_the_item_whose_line_is_on_a_document_page`, and
  `several_…` corrected (`Grout` disabled). `lineRequested`'s nil-day guard stays as a backstop;
  `a_line_on_no_days_page_does_nothing` now checks the row draws words and sends the line through `onLineRequested`
  itself. A press ended inside (`.touchUpInside`, added after the taps so a release's tap reads the owner first) clears
  `pressOwner`, so an owner kept across `configure` cannot swallow a later keyboard activation
  (`a_press_that_ended_leaves_no_owner_behind`; the press-begun test now releases with both events at once). The A5
  Correction is reverted and replaced (Corrections); Task 5's Decisions entry carries a dated note.
  `a_control_never_overlaps_the_words_the_circle_or_plan_for_today` had its blocker on a document page (`errands`),
  so its line became words and the test failed; the blocker now lies on tomorrow's day page. The marks drawn are the
  same, and the recorded areas hold unchanged.

### Task 8

- **The marked tests run on the linked fixture** (`linked: true, marked: true`), as the brief's "the `602` assertion
  `604`" implies: the two links of the marked line come after the fixture's 602. The marked line's to-do is added to
  today's to-dos (`todayTasksLast`), so the past holds one to-do fewer; the strip's and the draft's expectations hold
  unchanged. The repeat record is written inline (`marking(_:blockedBy:in:)`), not through `DayScreenFixtures`'
  `repeatRecord`, which main does not have.
- **Main's copy of the test file is the patch less one block**: the M6 test and the first draw's replica count name
  `OffMainReader.forget()`/`lend`, `DaySheetReading`, `holdsAnIndex`, `MarksReplica` and `replicaLayouts`, which main
  lacks, so they would not compile there. They sit in one contiguous block after the per-state test and are cut from
  main's copy whole; everything main runs is byte for byte the head's.
- **The per-state test times `ListReading` alone**, with the state's index built once before the runs, reusing the
  untyped workspace's (as `todoIndex(of:)` does for a new state); the index's own time is printed once.
- **One test added beyond the brief, `test_the_replica_layouts_of_a_marked_page_s_first_draw`** (printed, not
  budgeted), for the replica count and cost of a first draw, then of line 150 scrolled to. It types one character at
  its end: the tear-down waits for the server to hold a save before removing the store, and with no keystroke none ever
  comes (the first trial hung there until stopped). Since the whole-branch review's fix wave, a failure before that
  keystroke lets the tear-down go without waiting (the test drops its server in a `defer` unless it typed), so it fails
  in seconds with its message rather than hanging CI to its limit.
- **What under "The editor's first fill and its hold" is Task 8's, and what is quoted.** Quoted from Task 6's tests,
  not timed here: the first fill made on the main actor before presenting (no figure; the tests
  `edit_repeat_from_a_day_row_presents_the_editor_after_the_hand_over`, `the_first_reading_reuses_the_lent_index`
  and `each_send_begins_and_ends_one_action` and what they find). Task 8's own: the hold's length, 81 to 82 ms, which
  is Task 8's M6 reading (one warm reading with the index lent) taken as the hold's cost, since the hold waits for one
  such reading; the hold itself was not timed.
- **Pairs 4 and 5** of the typing tests were run (a second taking of the lock, same builds): the 300-line head read
  above main in all of pairs 1 to 3. They read the same way; no bar is near.
- The rects test is gated by `.enabled(if: DAYTHREAD_FEEL_BUDGET == "1")`, as the app's on-request tests are.

### Task 9

- **A defect found by real touches, and fixed (the controller's ruling).** On 3749 a real tap on `Stop repeating`'s
  repeat mark highlighted its control (the pressed look drawn) and opened nothing: `MarksControl` is a plain
  `UIControl`, UIKit sends a plain control no `.primaryActionTriggered` for a touch (a `UIButton` gets one, which is
  why the line's control worked), and `repeatTapped` listened for that event alone. Every hosted test fired the
  control with `sendActions(for: .primaryActionTriggered)` by hand, so none could see it. **The lesson: a hosted test
  that sends a control's event by hand does not prove a touch reaches it**; a control's tap is tested with the events
  UIKit sends for a touch, and seen once by a real touch. Red `d463195e` (`RowMarksTests.swift:705`,
  `a_touch_that_ends_inside_the_repeat_control_reports_once`: "Expectation failed: lone.reported ==
  [.action(.editRepeat)]", nothing reported), then `b28f721d`: `MarksControl` sends `.primaryActionTriggered` from a
  `.touchUpInside` action added in its init, once per touch that ends inside, none for one that ends outside or is
  cancelled; `repeatTapped` stays on `.primaryActionTriggered`, so VoiceOver's and the keyboard's paths are unchanged.
- **Why `.touchUpInside` and not `endTracking`** (measured in a throwaway hosted probe, not committed): a bare
  `UITouch` reaches `beginTracking`/`endTracking`, but the base `endTracking` sends no event and reads
  `isTouchInside` false; `touchesBegan` needs the system's event (a plain `UIEvent()` throws on
  `_firstTouchForView:`, a nil event does nothing). So the order of `endTracking` against the `.touchUpInside` UIKit
  sends for a real touch could not be measured here. An action on `.touchUpInside` added in the control's init needs
  no such order. Nor, since the fix round, does it rest on the order a control calls one event's actions in (seen to
  be the order added; Apple does not document it): the cell adds no `.touchUpInside` action of its own to the repeat's
  control, and `repeatTapped` clears the press's owner itself (a press ended outside or cancelled is cleared by its
  own event, pinned by `a_press_ended_outside_or_cancelled_leaves_no_owner_behind`). The line's control rested on it
  until the whole-branch review's fix wave, and the order was the other way (below, "Whole-branch review"); nothing
  rests on it now. A
  hosted test's tap is therefore `.touchDown` then `.touchUpInside` (never `.primaryActionTriggered`): the nearest a
  hosted test gets to a touch. The tests that mean a tap moved to it (the control's report, the caret kept, the press
  begun on one row and released on another, the system's tap after an unhandled VoiceOver activation); the keyboard's
  and VoiceOver's activations keep `.primaryActionTriggered`. The press-on-another-row test still bites on that path
  (the owner check in `report(_:for:)` removed, not committed: "RowMarksTests.swift:732: Expectation failed:
  lone.reported.isEmpty"). The `Blocked by` control (a `UIButton`) is unchanged; its button form and menu form each
  opened one line per real tap in `DayRowSheetsUITests` (a hosted guess at the event set UIKit sends a button failed
  and was not kept: it was not a measurement).
- **The UI tests' helpers moved** to `native/UITests/RepeatsSeed.swift` as a protocol `RepeatsSeedTests: XCTestCase`
  both classes adopt, bodies unchanged and access internal; beyond Questions 18's list, the helpers they call or both
  classes use (`repeatsServer`, the `waitUntil` family, `thirdDown`, `seedLinks`, `picker`, `pick`, `closeEditor`,
  `option`, `tick`). One shared `RepeatsSeed.changedBy` replaces each class's mutex (a noncopyable `Mutex` cannot be a
  protocol requirement; one seed, one mark: a failed restore in either stops both). `RepeatBlockerUITests` 12 / 12
  before and after.
- **What UI automation sees of a day row** (printed): the marks one static text (`Stop repeating`'s glyph alone,
  17.3 by 15.7 at the default size), the repeat's control an unnamed Other, the line's an unnamed Button; the parts'
  VoiceOver elements are not in the tree. A test touches the repeat glyph at the marks label's leading edge and finds
  the line as the one unnamed button of its row's cell, lying on the marks, and asserts the row by what opens.
- **M4** (`RowVoiceOverTests`, on request, in a window on the simulator, not on a device): order, labels, traits
  and frames of a reference row's six elements at `.large` and axXXXLarge, in the cell's space: with VoiceOver off,
  `convertToScreenCoordinates` gives the views no window origin and the parts' frames come back cell-relative, and a
  `UIButton`'s own label and traits are empty (its title is asserted). At `.large`: circle (6, 3, 44 by 44), words
  (56, 15, 231 by 20.33), marks `Due tomorrow` (56, 39.33, 113.78 by 15.51), `Repeats every week` (152.78, 40.38,
  17.00 by 13.33), `Blocked by Buy paint` (56, 57.33, 126.99 by 15.51), `Plan for today` beside (287, 3, 87 by 44). At
  axXXXLarge: circle (16, 16.33, 62.33 by 60.33), words (94.33, 15, 279.67 by 125.33), marks (94.33, 144.33, 264.52 by
  105.02), repeat (113.54, 200.56, 56.67 by 44.33, wrapped under the tag), line (94.33, 248.84, 205.73 by 104.16),
  `Plan for today` under it (94.33, 353, 249 by 52); a touch 2 points under the line lands on `Plan for today`, 2
  points inside it on the line's control. No VoiceOver pass on a device was run (Task 10).
- **The real-screen checks the reviews left:** (a) a horizontal drag begun on `Hang the shelf`'s menu-form line opens
  the row's swipe, not the menu (`a-swipe-begun-on-the-menu-form-light.png`); (b) not shown: the simulator did not turn the
  app to landscape (the words' frame unchanged), and no other margin-only relayout was made; (c) at the largest text
  size the mark and the line take a tap (the editor opens from the mark, `Fix the door`'s line from `Sand the door`'s
  line) and nothing in the rows or sheets is cut; the tap just under the line on a reference row is M4's (3749 has no
  reference row); (d) the pressed look, light and dark (and at the largest size): the part drawn lighter while held,
  the rest of the marks and the row's words unchanged (`repeat-mark-pressed-*.png`, `line-pressed-*.png`).
- **The looks test's helpers, as measured on the screen:** at the largest size a row is a third of the screen and the
  list keeps no row it has scrolled far past, so a row not held is found from the top by slow drags (a swipe's
  momentum carried the list past it, and `reach` cannot tell which way a row it does not hold lies); an open swipe is
  closed by a swipe back on its row (a tap above it left it open).
- The looks test catches the pressed look with the host's `simctl io screenshot` about once a second while it holds
  a 4-second press (the test prints the time); a screenshot taken by the test itself would come after the release.

### Whole-branch review

Rulings of the controller, recorded as made (not the builder's to change):

- **M4, left.** Both cache keys hold the whole `RowFacts`, so a state that changes only the menu runs the replica
  again for the affected visible rows, about 0.13 ms each: correct, and under every bar. Cost if wrong: a few wasted
  tenths of a millisecond on rare states.
- **M5, left for the next slice that touches either.** The blockers-in-force rule, the line's form and the picker's
  subtitle rule are each written twice, for the day row and the Tasks row; a refactor here would land with one
  review. Cost if wrong: the two rows drift; the shared fixtures pin the labels, not the form.
- **M6, left.** A line tap with words typed since the last state builds a full index on the main actor (cold, 197 ms
  on a year's workspace), as the menu's choices already do; a hand check on his data.
- **M10, unchanged in this slice.** The real-touch UI tests do not run in CI. Cost if wrong: a regression in a real
  touch shows only in a local run of `ui-test.sh`, not in CI.

What the fix wave found and decided:

- **The line's owner, a real defect (W2).** On a `UIButton`, `.touchUpInside` sent alone also runs the handlers of
  its primary action, after the actions added for `.touchUpInside` (measured hosted: one `.touchUpInside` opened one
  line; that and a sent primary action opened two). So the cell's own `.touchUpInside` clear of the press's owner ran
  before `lineTapped`, and a press begun on one row and released after the cell was given another opened the line of
  the row it now shows. Red `a_press_on_the_line_begun_on_one_row_opens_nothing_once_the_cell_shows_another`
  (`RowMarksTests.swift:809`, "Expectation failed: lone.lines.isEmpty"); the fix clears there only in the menu form,
  whose menu opens on touch-down and which `lineTapped` does not act on. Both taps now clear their owner in their own
  primary action's handler: **nothing depends on the order a control calls its actions in.** This also explains the
  earlier hosted guess that failed (sending `.touchUpInside` and the primary action both ran `lineTapped` twice).
- **A reused cell's owner (W3, ruling: accepted, not changed).** `configure` puts a left-over press's owner back
  after cancelling it, so it may stay the old row's until the next touch: the bound is one keyboard activation
  dropped in silence, never an action for the wrong row.
- **A failure before the replica test's keystroke (W1)** now fails in seconds (made to throw once, not committed:
  "XCTUnwrap failed … line 150 is listed", the test failed after 2.191 seconds), where it hung CI to its limit.
- **A throw inside the typing tests' `model(…)` before the server holds (residue R2)** also fails fast now: the
  server is kept for the tear-down only once it holds (made to throw once, not committed: two tests failed in 1.137
  and 0.728 seconds).
- **A line's jump on the same day (residue R1):** `Fix the door` is the row right above `Sand the door`, so it can
  lie a third down before the tap. The tests move the list until it plainly does not, assert so, then tap; on Tasks
  the day page is not on screen before the tap, which is asserted too.
- **The shared cases of the third group (W5)** gained words that trim to nothing (a tab and spaces; a no-break space
  alone) and a link to a deleted to-do; Core agrees with the web on all three (no change to Core).
- **The Catalyst hosted run (ruling 6 of fix round 1):** `DaythreadEditor`'s hosted tests do not run on Mac Catalyst
  (no host app: "NSApplication has not been created yet" in each), so the Catalyst build stands alone and the click
  on the Mac stays a hand check.

### Task 10
