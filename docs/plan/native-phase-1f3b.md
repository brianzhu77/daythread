# Native app, phase 1f.3b (`@` and making a date chip): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On a day page, `@` (or `＠`) typed at the start of a line or after anything but a word character, in any line
the app edits, a to-do included, opens the web's `@` list at the caret: with nothing typed after it, the page's day and
the three days after it; then one row for what he typed when it reads as a date (`tomorrow`, `fri 3pm`, `11/20`,
`Nov 20`, `明天`, `周五`, `12月25日`, a time alone), a quiet `Keep typing a date` row while it may still become one or
while his input method composes, and no list once it cannot (`@brian` stays text). A tap on a row, Return on the
highlighted one, or VoiceOver's action of that name replaces `@` and the words the reading used with a date chip,
exactly as the web writes it: the words it did not use stay after the chip, a space follows it unless one is already
there, a new event id, the time when he typed one. The chip is drawn as 1f.3a's pill at once; the line's undo is
emptied (D97); the page is saved as any edit is. A keystroke with no list open reads no date.

**Architecture:** The web lifts the `@` list's rows into a pure `src/components/date-items.ts` (`dateItems`) and the
chip's making into `src/domain/date-chip.ts` (`chipTail`, used by the web's own `chooseDate`, and `withDateChip` over
the stored words), and exports `dates/reading.json`, `lists/at.json` and `chips/made.json` (Task 1, its own pull
request). The Core gets `DateReading` (the web's `readDate` and `mayRead`, Task 2) and `DateList`, `DateChip`,
`InlineContent.insertToken(_:replacing:followedBy:)`, `InlineContent.makeDateChip` and `EditablePage.makeDateChip`
(Task 3). The editor gets `AtTrigger` and the date list on 1f.2's host, placement and keys (Task 4: opening, rows,
closing, composition, reopening after a composition, the measured heights bounded); the pick, drawn by the line's own
redraw, with its real-touch test (Task 5); Return, the arrows and Escape, with theirs (Task 6); VoiceOver, the text
sizes and the regular-width badge (Task 7). The cost is measured (Task 8); the slice is looked at on the simulator and
the whole run made in its five runs (Task 9); Task 10 is his.

**Tech Stack:** As 1f.2: Swift 6 language mode, UIKit (`UICollectionView` lists, `UIListContentConfiguration`, TextKit 2
text views, `UIKeyCommand`), Swift Testing, XCTest. TypeScript in Task 1 only (`src/components/date-items.ts`,
`src/domain/date-chip.ts`, `src/components/page-editor.tsx`, `scripts/export-core-fixtures.ts`,
`tests/date-items.test.ts`, `tests/date-chip.test.ts`, `tests/date-labels.test.ts`). No change to `src/` after Task 1;
no new command; no word on screen that the web does not show; one spoken sentence of 1f.2's form (`4 choices`).

**Spec:** `docs/design/native-phase-1.md` §19 (19.5's `@` half and "Composing"; 19.6 in full, its "made" half and the
paragraph "The line's undo after a chip is made (1f.3b)"; D83, D84, D85, D88, D91, D97; 19.9's M1, M4, M10; 19.10's
`dates/reading.json`, `lists/at.json`, `chips/made.json`; 19.11's 1f.3b tests and `testAtTomorrowMakesAChip`; 19.12's
`@明天 3pm` and `@fri` hand checks; 19.13's 1f.3b list; 19.14's Correction 3; 19.16; every "As built" note overrules the
sentence beside it), and `docs/plan/native-phase-1f-spike.md` (it measured nothing of `@`; its items 8 and 10 bind:
`keyboardWillHide` is posted at a drag's begin with no keyboard up, and `LineTextView.layoutSubviews` does not run on a
scroll; its chip-tap path 1 is the one built). `docs/plan/native-phase-1f2.md`'s and `docs/plan/native-phase-1f3a.md`'s
Global Constraints, Rulings (R1 to R27), Decisions and fix waves bind here as copied and corrected below. Where any of
these disagrees with the code, the code wins, and this plan says so under Corrections; where the spike disagrees with
§19, the spike wins.

**Branch:** this plan was written on `claude/native-1f3b-plan`, cut from `d9789d97` (main after slices 1f.1, 1f.3a and
1f.2). **Two pull requests**: Task 1 alone (it touches `src/` and deploys), then Tasks 2 to 10 on one branch cut from
main once Task 1 is merged.

**Status (2026-12-11):** Tasks 1 to 9 built. Task 1 is the web's pull request (274). Tasks 2 to 8 built the `@` list,
the pick, the keys, VoiceOver and the sizes, and measured the cost. M4 is undetermined on this machine (P29): it was
missed in most runs with the bar at 8.33 ms, and the swing between runs is larger than the bar. The bar stays committed,
and a check on a device is on his list. Task 9 checked the slice on the simulator against 3751 (`testTheDateListLooks`,
on request; `tests/evidence/native-phase-1f3b/`): the four days below an `@` and above one, one row, the hint, the
panel above a line just over the keyboard, and the chip just made, at the default and the largest size, light and dark.
`ChipsUITests` passes as a class. The whole run in its five runs is the controller's, once, on the slice's final head
(P26), and its counts and times go in the pull request and `native/README.md`. Task 10 is his.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its tests are seen to fail before the code step and committed with it,
  as 1f.2's Task 1; the shared cases are generated); Task 8 (measurements: each new bar is shown to fail once with its
  limit turned to 0.001 ms, not committed); Task 9's looks and docs (green at once; the looks test seen to fail once
  against the rule it pins made dead, not committed, recorded); Task 10 (his checks). **The real-touch UI tests of the
  tasks that build the row's tap (Task 5) and the keys (Task 6) are NOT exempt: each is part of its task's red commit
  and fails there because the touch or the key does nothing yet.** **A red commit that does not compile is the
  accepted form of red in the Swift packages here.** **A test that cannot fail is a finding**: a guard test that is
  green at once says so in its commit message and is shown to bite with the rule it guards made dead (not committed,
  recorded under its task's Decisions).
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what does
  not exist yet; its `feat(native): …` follows before anything else is built on the branch.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a save. **Nothing of the save path
  changes.** A chip made is one change of the page, reported through `onChange` once, as a `/` pick is; the list itself
  writes nothing, and nothing is stored or predicted before the pick (no event drawn ahead, no id kept). A pick asked
  for while his composition is held commits the composition first (reported as any commit is), then picks: two
  reports, or one when the commit leaves nothing to pick (Ruling 6).
- **The chip is written exactly as the web's `withDateChip` writes it** (`chips/made.json`): `{"type":"dateMention",
  "props":{"eventId":…,"date":…,"time":…}}` in that key order, `time` `""` when none, the event id
  `UUID().uuidString.lowercased()` made at the pick, the words after it as the shared cases say.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only. `DaythreadSync` never imports UIKit. **`AtTrigger` (Foundation only) lives in
  a file of the editor package that imports no UIKit, beside `SlashTrigger`, so `swift test` (CI's, no simulator) runs
  its tests on the Mac.**
- The server stays the authority. **No change under `src/` after Task 1**, and Task 1 changes nothing the web shows or
  saves.
- **The keystroke path, exactly.** With 1f.3b and no list open, a keystroke adds to 1f.2's path: in
  `lineTextDidChange`, after `slashOpening`'s gates, `dateListOpening`'s in this order: `dateList == nil`, the inserted
  words compared with `"@"` and `"＠"` (or, for a read that ends a composition, their last character, then
  `AtTrigger.reopening` on the line's words before the caret, only on such a read), then the Bool flags (marking,
  giving up the keyboard, leaving the page, committing from outside, `changeIsPasted`), then one `UTF-16` read of the
  character before the `@` only when the words are a trigger. **No row kind read (the list opens in a to-do), no
  `DateReading` run, no list built, no host laid out** (Task 4's count test; `dateListOpening` takes no page). In
  `lineSelectionDidChange`, one `dateList != nil` check beside 1f.2's; in `scrollViewDidScroll` the same. With the list
  open a keystroke also runs `DateList.items` (at most two `DateReading` calls and the labels of at most four rows), at
  most one diffable apply and one placement, **and builds no measuring list** (Ruling 7). Judged by M1 turn about with
  the lists closed, M4 and M10 (Task 8).
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).** The caret list is a
  subview of the collection view and is skipped by `lines`' filter; nothing else walks the subviews.
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** This slice moves no offset and no inset of its own.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test, a
  `ui-test.sh` part or class) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`**, the
  lock being the directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (this Mac has no `timeout` command): **ten minutes for one suite, twenty-five for all of
  `DaythreadEditorTests`, thirty for all of `DaythreadTests` or for one `ui-test.sh` class alone, fifty for one
  `ui-test.sh` part**. A failed async XCTest can hang holding the lock. A typing measurement counts only from a run
  during which no other build ran. The lock's command is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths.
- **The whole run is five runs, each its own taking of the lock with its own watchdog**: all of
  `DaythreadEditorTests` (about 5 minutes; watchdog 25), the app's unit tests (`-only-testing:DaythreadTests`, about 14;
  watchdog 30), `ui-test.sh --part a` (about 30; watchdog 50), `ui-test.sh --part b` (about 32 before this slice, about
  3 more with Task 5's and Task 6's tests; watchdog 50), and the cost suites on request (`SlashCostTests` and Task 8's
  `DateListCostTests`, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`; watchdog 25). It passes when all five pass; its counts are
  the runs' counts summed, and its classes are every UI class (`ui-test.sh` refuses to start a part while a class is in
  neither part or in both). **`ui-test.sh --part a -only-testing:…` runs the whole part AND the named ones (it widens
  the run); one class is run with `-only-testing:` and no `--part`.** No verification in this plan, the controller's
  included, depends on one process longer than fifty minutes.
- **Free disk is checked before every test phase**: `df -g /System/Volumes/Data | awk 'NR==2 {print $4}'` (about 60 GB
  when this plan was written); under 20 (GB), the builder stops and reports before building. **Every `xcodebuild` of
  this plan builds into ONE derived data folder, `"$ROOT/native/DerivedData"`, and reuses it** (the editor scheme, the
  app, the Catalyst build and the UI tests alike). The one exception is Task 8's main worktree, which needs its own; the
  builder deletes it once Task 8's numbers are recorded.
- **A fresh worktree has no `node_modules`; the seeded servers and `npm` need them.** The builder links the main
  checkout's: `ln -s /Users/dogrod/Developer/daythread/node_modules "$ROOT/node_modules"` (never `npm install` into the
  main checkout; the link is not committed: `git status --short` shows nothing for it, else stop and report).
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour), nor runs into it: a builder who
  would start one that cannot end by 00:00 waits for 01:00. This binds each part, each class run, each looks run.
- **CI's compiler is Xcode 26.6 (local 27.2).** It rejects a constant named after a function its own initialiser calls
  inside `#require` or `XCTUnwrap` (name the constant differently; `items`, `read`, `reading`, `make`, `list`, `line`,
  `cell`, `rows`, `chip`, `trigger` are types', helpers' or functions' names in this slice); it refuses a detached task
  that takes a value bound by a loop's tuple pattern (bind through a function's parameter); it refuses a
  `Task.detached { … }.value` written inside a test function: the detached call goes in a function of its own. The
  controller reads CI after every merged task.
- **The Native CI job takes 45 to 80 minutes of its 90-minute limit and stops at its first failing step. A new push
  cancels the run in progress.** Push a head only when its own suites pass locally; do not push twice in a row to see a
  later step. CI runs no UI test (`.github/workflows/native.yml:83`). **The draft pull request is opened early (at the
  first `feat` of Task 2) so CI runs on every pushed head**; if a push takes CI's job past 80 minutes, the builder
  reports it.
- **Hosted package tests cannot run on Mac Catalyst**: the Mac is the Catalyst build plus his hand checks (Task 10).
  **One simulator, an iPhone: the panel's regular-width figures, the badge and the hardware keys are proven only as far
  as a hosted test can (a window given a regular horizontal size class and a 1024-point width by `traitOverrides` and
  its frame; the line's key commands performed as the system performs them); iPad and the Mac are hand checks.** Each
  task says what is proven and what is his.
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`), which count the main actor's time;
  never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to be on screen with a bounded
  predicate expectation; it never reads a frame once right after `waitForExistence`, and it never times a window from
  before a helper's own element queries.** `turns()` asserts an ABSENCE only, and only after a positive wait in the same
  test. The editor's tests wait with `Screen.wait(_:until:)`.
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives.** Script an answer
  only after every earlier call was sent and answered, or is deliberately held.
- **A hosted test cannot see a presentation or an appearance inside a synchronous `layoutIfNeeded`.** It waits turn by
  turn for the screen's own flag, forces nothing, asserts in that turn, and is shown to bite with the rule turned off (a
  change not committed, recorded under "Decisions made while building").
- **A count of work proves a cost rule, never a time.** `DocumentViewController.dateReadRuns` counts `DateList.items`'
  runs, 1f.2's `caretListPlacements` the host's placements, `CaretList.applies` the list's snapshot applies,
  `CaretList.measuringListsBuilt` the measuring lists, `CaretList.measuredHeightsCount` the store's size, and
  `caretList == nil` says the host was never made. Tests bound them.
- **A menu's or action's item in a hosted test is run through `performWithSender(nil, target: nil)` (a custom action
  through its handler); a hosted "tap" on a row of the list calls the list's delegate
  (`collectionView(_:shouldSelectItemAt:)`, then `collectionView(_:didSelectItemAt:)`); a hardware key is the line's own
  key command performed (`Screen.press`), asked first whether the line takes it (`Screen.takesKey`).** Only the
  real-touch tests prove the touch and the keys reach them.
- **What UIKit does on screen is MEASURED on the simulator before it is fixed. A reviewer's or a brief's claim about a
  frame, a pixel or what VoiceOver reads is measured before it is fixed (this plan's own claims included); a builder
  who measures a premise false stops and reports the numbers**, changing nothing that rests on it. **A premise about
  what a system gesture, component or XCUITest does is MEASURED in the task's FIRST step, before anything is built on
  it.** Known from 1f.2 (measured, binding): a system list row of the caret list is 52 pt at `.large` (93.33 at AX5),
  never 44; `typeKey(.downArrow, modifierFlags: [])` is delivered with the software keyboard up, Escape and Delete are
  NOT; UIKit keeps the focused line's cell when the line is scrolled off; the simulator now turns the app in landscape
  tests. This plan's premises, each measured where named: `typeText("@tomorrow")` after `useKeyboard(.english)` reaches
  the line as typed (the `@` through the keyboard's symbol plane, `tomorrow` not autocorrected) (Task 5, Step 1); the
  four-day panel and the one-row panel stand 10 pt clear of the keyboard and of the `@`'s line (Task 5, Step 1); a
  subtitle cell's height at `.large` (Task 4, Step 1); a date row's laid-out height at each size equals the sizing
  row's (Task 4, Step 1).
- **The list's look and rules are 1f.2's (binding):** rows are the system's list rows as laid out (52 pt at `.large`,
  never 44); the panel stands 10 pt from the keyboard's top and from the trigger's line, and 10 pt from the screen's
  sides (R21); the scroll indicators flash once at open when rows are hidden (R22); the inner list never takes the
  status bar's tap (`scrollsToTop` false); a part-shown last row is drawn as the system draws it; **the `@` list is on
  the same host (`CaretList`, `showCaretList`) and the same placement (`CaretListPlacement.frame`) as `/`, no fork**;
  it is the web's panel at the `@`, never a strip on the keyboard (1f.2's Correction 13).
- **VoiceOver: while the list is open the line offers each pickable row as a custom action named by its title (R18)**,
  before its own actions; the line keeps VoiceOver's focus.
- **An on-request test that measures an element asserts which element it measured** (its value, its label, the rows it
  shows).
- **Every new control or gesture gets one real-touch UI test INSIDE the task that builds it** (Task 5: a tap on a date
  row; Task 6: Return at the list). It asserts the awaited state is NOT yet true before the touch, and is shown to bite
  by making the touch or key dead once, a change never committed, recorded. **A coordinate tap is preceded by bringing
  its row on screen by its frame; a row lying under a bar or the panel is never asked `isHittable`; a test that taps a
  row of the list first checks the panel and that row are on screen by their frames (inside the window, above the
  keyboard).** **A test aims after the keyboard has settled and asserts that it has** (`waitForTheKeyboardToSettle`).
  Real-touch UI tests do not run in CI; the builder runs them on the shared simulator and records the run.
- **A UI class added by a task is added to a part of `ui-test.sh` in that task's RED commit.** This slice adds no class:
  its UI tests join `ChipsUITests` (part b).
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift`** (`SeededServer.require`,
  `requireSoon`, `requireSave`) and a seed-changed mark. **This slice's UI tests write on the chips seed (3751)**:
  `ChipsUITests`' `setUp` already reads the seed (`chipsSeedDocument()`), registers `restoreTheChipsSeedWhenDone(_:)`,
  and stops when a seed-changed mark is found (`stopIfTheChipsSeedChanged()`); nothing new of the kind is written.
  **Revised from 1f.2 ("a UI test never types a date word"): this slice's UI tests type `@tomorrow` and
  `@tomorrow 3pm` only, and check the chip against the seeded server's `DAYTHREAD_TODAY` (`Wrapper.today()`) plus one
  day, never the device's clock.**
- **Nothing on the shared simulator's own settings is changed: no `simctl ui`, no keyboard setting, no language, no
  date or time zone, no orientation, and the shared pasteboard is neither written nor read.** A UI test may pass launch
  arguments to the app (`-UIPreferredContentSizeCategoryName …`) and set `XCUIDevice.shared.appearance`, put back to
  `.light` in a synchronous teardown block, pass or fail. The software keyboard is turned to English with the app's own
  `useKeyboard(.english)` (the globe key), as every typing test does. **Chinese typed through an input method cannot be
  driven by XCUITest without changing the simulator's keyboards: `@明天`, `@下周一`, `@12月25日` are proven by the shared
  cases (Tasks 2, 3), by hosted tests that drive `setMarkedText` and `unmarkText` (Tasks 4, 6), and by his hand check
  (Task 10).**
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`endTheAppFirstWhenDone`'s pattern).**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence.**
- **The typing budget is judged turn about by paired differences (§19.9's note, 1f.1's fix wave).** Main (in a detached
  worktree, `git worktree add --detach`, its own derived data) and the head are built once each, then run alternately,
  main then head, each pair back to back, **at least nine pairs over at least three sittings** (a sitting is one taking
  of the lock with nothing else running). For each test: the mean of head minus main, its standard error, and the count
  of signs, every median printed beside its bar (300 lines 10.56 ms, 10 lines 4.0065 ms; the chip line has no bar).
  **A miss is the slice's when, on any test, the mean difference is above 0.1 ms AND above twice its standard error.** A
  slice's miss stops the plan. **A builder who meets a missed bar anywhere runs main's control BEFORE it stops**, and
  reports both. **A keystroke with the list open is held to one 120 Hz frame, 8.33 ms, absolute (Debug, simulator),
  as 1f.2's R20 held `/`'s.**
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. Everything here runs against the tests' fake server, the seeded local servers (3751 is this
  slice's) and Task 1's dev server on 3761; nothing runs against production. The checks on his real pages are his (Task
  10).
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name.**
- **Two tasks built side by side never append to the same place in this plan**: each builder writes under its own
  heading in "Decisions made while building" and "Cost, measured", already present and empty below, and nowhere else in
  this file.
- **A builder writes its report at its own worktree's root** (`REPORT-task-<n>.md`, not committed), and hands back its
  path with the summary.
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …`, `fix(native): …`, English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after, quoted.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN, not only frames the code computed.** Every new thing on screen (the four days
  below the `@`, one date row, the hint row, the panel above an `@` near the keyboard, the chip just made) is looked at
  on the real screen at the default and the largest text size, light and dark.
- **"Today" is the app's today (`DocumentViewController.today`, the account's day), never the device's clock.** The `@`
  list reads against the page's date, or today on a page with no date (Correction 6). Hosted tests set `today` to
  `2026-11-26` (a Thursday) while the device's clock says otherwise, so a test that passes cannot be reading the
  device's day.
- Every on-screen and spoken string is one that exists, verbatim (the table below). `docs/design/native-system.md` gains,
  in the task that first shows each, only the paragraph it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented.**
  **Real-screen screenshots: default and largest size, light and dark, compact width, of the seeded world only; iPad
  and the Mac are not shown (one simulator only) and each such task says so plainly.**
- `SchemaV2` of the local store does not change. Nothing of the list is stored.
- **Ids, offsets and a reading's `used` are UTF-16 code units everywhere in this slice** (1e.1's rule; the web's
  `query.slice(reading.used)` counts them so). **JavaScript's `\s` is `JavaScriptSpace`, its `\d` is ASCII `0`–`9`
  only, and its `/i` folds ASCII letters only**: a port that reads `Character.isNumber`, `isWhitespace` or folds
  Unicode case is wrong (Task 2's cases pin each).
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).
- **Carried from 1f.3a, standing:** if `DraftUITests.swift:400` or `:1167` flakes in any run of this slice, it takes
  1f.3a Task 2's ordering (recorded under that task's Decisions) in the task whose run met it.
- **Carried from 1f.2, standing:** `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it`'s CI
  flake. No task of this slice touches how the list keeps a line in place while rows above it come or go; if one comes
  to, that task finds the cause first, from the record the test now writes when it misses.

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock, after the free-disk check. **Every `-derivedDataPath` is `"$ROOT/native/DerivedData"`.**

- **The web:** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0, no output after the command line);
  `npm run fixtures`; **fixtures unchanged:** `node scripts/export-core-fixtures.ts --check`, also as CI runs it:
  `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check` (exit 0, no file listed as
  changed). **The web's look:** a dev server from this checkout started as `ui-test.sh`'s `start` does, on port 3761.
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`. This slice's suites: `DateCaseCountTests` (Task
  1), `DateReadingCaseTests` (2), `DateListCaseTests`, `DateChipCaseTests` and `InsertTokenTests` (3); `SlashListCaseTests`,
  `SlashPickTests`, `DateLabelCaseTests` stay green unchanged.
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData" -only-testing:DaythreadEditorTests/OnScreen/<Suite>` (watchdog 10);
  `-only-testing:DaythreadEditorTests` for all of them (watchdog 25). This slice's suites: `DateListOpenTests` (Task 4),
  `DatePickScreenTests` (5), `DateListKeyTests` (6), `DateListAccessTests` (7), `DateListCostTests` (8, on request).
  1f.2's `SlashOpenTests`, `SlashPickScreenTests`, `SlashKeyTests`, `CaretListAccessTests`, `CaretListTests`,
  `CaretListHeightTests` stay green unchanged (counts quoted).
  **Editor (as CI also runs it):** `cd "$ROOT/native/Packages/DaythreadEditor" && swift test` (no simulator;
  `AtTriggerTests`, Task 4, runs here with `SlashTriggerTests` and `CaretListPlacementTests`).
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them (watchdog 30). This slice changes
  no app suite.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData" CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** one class: `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog
  30, no `--part`); a part: `"$ROOT/native/scripts/ui-test.sh" --part a` or `--part b` (watchdog 50); the parts listed,
  no server, no simulator: `"$ROOT/native/scripts/ui-test.sh" --list-parts`. This slice's class: `ChipsUITests` (part
  b), its tests `testAtTomorrowMakesAChip` (Task 5) and `testReturnAtTheDateListMakesAChip` (Task 6).
- **The whole run:** all `DaythreadEditorTests`, then the app unit tests (all), then `--part a`, then `--part b`, then
  the cost suites, each its own taking of the lock (Global Constraints).
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_a_150th_line_of_300_holding_a_chip`, always turn about.
  **This slice's bars (on request):** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/DateListCostTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` with no `failed`; for `--check`, exit 0 with no file listed; for `npm test`, `# fail 0`; for the budget,
the paired rule above; for `DateListCostTests`, each printed median under its bar.

### The strings this slice shows

| Where | Words | Source |
|---|---|---|
| A date row's title | the web's `pickerLabel(date, pageDate ?? today)`: `Thu, Nov 26`, `Fri, Nov 27`, `Tue, Jan 5, 2027` | `date-labels.ts:7`; the Core's `DateLabels.pickerLabel` (1f.3a), held by `dates/chip-labels.json` and `lists/at.json` |
| A date row's badge, **at regular width only** (the web hides it under 900 px, `styles.css:235`) | `Today`, `Tomorrow`, `in 2 days`, `in 3 days`, `6 days ago` (the four days); `All day`, `3:00 PM`, `9:30 AM` (one reading) | `relativeDay` (`date-labels.ts:11`), `rowTime` (`event-words.ts:68`); the Core's `DateLabels.relativeDay`, `EventWords.rowTime` |
| The hint row (not a choice) | `Keep typing a date`, under it `Nov 20 · Fri · 3pm` | `page-editor.tsx:1795` (`keepTyping`), moved verbatim into `date-items.ts` |
| Spoken when the list opens (VoiceOver's announcement) | `4 choices` (the count of date rows; `1 choice` for one); `Keep typing a date` when it opens on the hint alone | 1f.2's form (§19.5); Ruling 9 |
| A VoiceOver custom action on the line while the list is open | each date row's title (`Fri, Nov 27`) | R18 |
| The chip made | 1f.3a's pill words (`Tomorrow`, `Tomorrow · 3 PM`, `Fri, Dec 25`) | `chipLabel`, unchanged |
| Kept | every string of 1c's to 1f.2's tables, unchanged | |

## Corrections to the spec made by this plan

Each with what it costs if it is wrong.

1. **§19.10's `lists/at.json` shape** (`{ query, anchor, composing, items: [{ title, badge, date, time, pickable }] |
   null }`) **is `{ name, query, today, pageDate, composing, items: [DateItem] | null }`**, `DateItem` being `{ kind:
   'date', title, badge, reading: { date, time, used } }` or `{ kind: 'hint', title, subtext }`. The web's `dateItems`
   reads the page's date AND today (`pickerLabel(…, pageDate ?? today)`, `relativeDay(date, today)`), so a case without
   both cannot be checked; the anchor is `pageDate ?? today` (`page-editor.tsx:1777`), so it is not a field of its own;
   the hint row is not a refused choice but a row of its own kind (it never looks picked, `event-rows.tsx:148`), so
   `pickable` is `kind`. *Cost if wrong:* none; a field renamed.
2. **§19.10's `chips/made.json`** gains `name` and `caret` (the line offset after the chip and what follows it, the
   web's `chooseDate` caret, `page-editor.tsx:1825`), and `range` is `[start, end]` in UTF-16 units of the line's words
   (a token one unit). *Cost if wrong:* none.
3. **D91 ("the web lifts `dateItems` and `withDateChip` into `src/domain`")**: `dateItems` goes to
   `src/components/date-items.ts`, because its words are `pickerLabel`, `relativeDay` (`src/components/date-labels.ts`)
   and `rowTime` (`src/components/event-words.ts`), and `src/domain` imports nothing from `src/components`. It imports
   no React and no `.tsx`, as `date-labels.ts` does not, so `node --test` and the export script reach it.
   `withDateChip` and `chipTail` go to `src/domain/date-chip.ts`. *Cost if wrong:* a file moved.
4. **"`withDateChip` exported from the web's own functions" cannot be had whole: the web makes a chip in ProseMirror**
   (`chooseDate`, `page-editor.tsx:1807-1828`, `tr.replaceWith` with a `dateMention` node and `schema.text(after)`), and
   no function of the web writes a chip into stored words. Task 1 lifts the decision the web makes (`chipTail`: the
   words the reading did not use, the space) into `date-chip.ts` and has `chooseDate` call it, so that half is the web's
   own; `withDateChip` applies it to the stored words by the rules ProseMirror and BlockNote follow (the chip carries no
   styles; the text it adds is a plain run; a plain run beside it joins it; a link around the `@` is split), and its
   expected outputs are **measured from the web editor first** (Task 1, Step 1: each case's line made by `@` in the dev
   server on 3761 and the saved document read). *Cost if wrong:* a case the measure did not cover could differ from
   what the web would save; the shapes measured are every shape the cases hold.
5. **§19.6's `InlineContent.insertToken(_:replacing:)` is `insertToken(_:replacing:followedBy:)`.** The words after the
   chip must be a plain run joined only to a plain run after it (`schema.text(after)` carries no marks); inserting the
   token and then `replace`-ing the words in would join them to a styled run that starts there (`replace`'s rule,
   `InlineContent.swift:61-66`), which the web does not do (`chips/made.json`'s `in-bold-words` and
   `space-before-styled-words` cases). It returns the caret after the added words. *Cost if wrong:* none; one parameter.
6. **The day it reads against.** The web reads a page with no date against the device's day (`todayIso()`,
   `page-editor.tsx:1777`); the app against the account's day (`DocumentViewController.today`), as every "today" of the
   app (1d's rule). On a day page both read against the page's date; the badges and the year of a title use today, the
   account's in the app. *Cost if wrong:* on a document page near midnight in another zone, a different anchor; the app
   edits day pages only in this phase.
7. **§19.5's composing rules are kept and one is added.** "While marked no list opens; `@` committed by pinyin opens once
   committed; a list already open stays and shows the keep-typing row" stand (Task 4). §19 does not name the web's
   `reopenDateListAfterComposition` (`page-editor.tsx:1722-1747`): after a composition, a line ending in `@word` that
   reads or may still read as a date opens the list over that word. It is ported (Ruling 11), because a pinyin keyboard
   can commit `＠明天` in one composition. *Cost if wrong:* `@明天` committed whole would stay text.
8. **§19.9's M4 bar ("M1 + 2 ms")** is one 120 Hz frame, 8.33 ms absolute (Debug, simulator), as 1f.2's R20 ruled for
   M3; the lists-closed keystroke stays under M1's paired rule. *Cost if wrong:* none; the controller's rule.
9. **§19.11's `testAtTomorrowMakesAChip` "(typed on the simulator's keyboard)"** is typed in English after
   `useKeyboard(.english)`, in `ChipsUITests` against 3751 (part b), the chip's day checked against the seed's
   `DAYTHREAD_TODAY` plus one. Chinese is not typed by XCUITest (Global Constraints): the shared cases, hosted tests and
   Task 10. *Cost if wrong:* none; the input method's own behaviour is his to check.
10. **D83 ("phone rows carry no right label; iPad and the Mac show it") is the web's width rule**: the badge is shown
    when the panel takes the web's wide figures (the visible width at least 900 pt, `CaretListPlacement.wideFrom`), as
    the web hides `[data-slot="badge"]` under 900 px (`styles.css:232-235`). An iPad in portrait (834 pt) shows none, as
    the web on it. *Cost if wrong:* on an iPad in portrait the badge he might expect is absent; one comparison.
11. **1f.2's Global Constraint "A UI test never types a date word"** is revised for this slice's two UI tests (Global
    Constraints). *Cost if wrong:* a run across the seed's midnight checks the wrong day; the midnight rule stands.
12. **§19.6 names `redrawLine` for drawing the chip; the code's `/` pick draws with `restructure`.** Both are possible;
    the chip keeps the row and its kind, so this plan follows §19.6 (Ruling 8), and says what the builder does if the
    caret cannot be placed after it that way. *Cost if wrong:* the builder falls back to `restructure`, recorded.

## Rulings (where §19 is silent; the controller may overrule any)

1. **The trigger (the web's, `page-editor.tsx:1712`).** `@` or `＠` typed (or the last character of a committed
   composition), the caret empty right after it, and the UTF-16 unit before it absent (the line's start) or not one of
   `A`–`Z`, `a`–`z`, `0`–`9`, `.`, `_`, `%`, `+`, `-`, `@`, `＠`. A chip before it (U+FFFC) is not a word character: it
   opens. Pasted words, a change from outside, marked text and a drop open nothing (1f.2's gates). **In every line the
   app edits, a to-do included** (the web's `linkableLines` and `task`); unlike `/`.
2. **The close rules are 1f.2's Ruling 9 for `/`** (the caret leaves the query or the line, a selection, the `@` gone or
   moved, another page shown or edited, editing ended), **with the web's own for `@` in place of the useful-length
   rule**: once the query cannot become a date (`DateList.items` answers nil, `mayRead` false) the list closes and the
   words stay as typed. A tap inside the query reads it again (as `/`, 1f.2's Ruling 9).
3. **While text is marked in the line, the open list shows the hint row alone and nothing can be picked** (the web's
   `composing` branch, `page-editor.tsx:1779`); ↑ ↓ Return and Escape are the input method's (1f.2's rule). Once the
   composition commits, the committed words are read.
4. **The hint row** is drawn as the system's subtitle cell in its disabled state (the web's quiet `ink-3`), never
   highlighted, `.staticText` for VoiceOver (label its title, value its subtext). **Return with only the hint shown
   closes the list and is the line's Return** (it splits, the words as typed; the web's `keepTyping`, Bumblebee
   37b2c238). A tap on it does nothing.
5. **The badge** is the row's `secondary` text at regular width only (Correction 10), drawn as 1f.2 drew `secondary` (a
   value cell); VoiceOver reads it as the row's value.
6. **A pick** is 1f.2's `pickSlash` sequence: his composition committed first (`commitComposition`), the words waiting
   and on screen read into the page, the row read again from the words now in the line, then the page's
   `makeDateChip(in: row, replacing: trigger..<caret, reading:, eventId:)`. A commit that leaves no date (`@frix`)
   closes the list and picks nothing: one report (the commit's). **The reading picked is the one the list shows at the
   pick, read again from the line's words**, never one kept from an earlier keystroke.
7. **The measured heights stay bounded (1f.2's Task 9 comment: "a later list of his own words must cap it").** A date
   row is measured as one fixed sizing row (`DateList.sizingTitle` `Wed, Sep 30, 2026`, with the badge
   `365 days ago` when one is shown), so the store gains at most two entries (the sizing row and the hint) per size,
   weight, size class, scale and width, however many dates he types, and **no keystroke builds a measuring list once
   those are measured**. Pinned by `typing_dates_measures_no_row_twice` (Task 4). The display scale joins the key
   (1f.2's deferred minor of Task 9).
8. **The chip is drawn by the line's own redraw (§19.6)**: `editedPage` takes the change, the row learns its words as
   `typed(in:caret:)`'s only-its-words branch does (`rowsByID`, `drawn`), the line is drawn again from the page
   (`redrawLine`), the cell's configuration applied at once (`updateConfigurationIfNeeded()`), the caret placed after
   the chip and its words, the typing attributes set, **the line's undo emptied** (D97), one report, `onTyped`. No other
   row is drawn. If Step 1 of Task 5 measures the caret not placeable that way, the builder uses `restructure` (the
   `/` pick's) and records it.
9. **The announcement** at open: `N choices` counting the date rows (`4 choices`, `1 choice`); a list that opens on the
   hint alone (a reopening over `@11月`) announces `Keep typing a date`. Nothing is announced as the query changes.
10. **Opening one list closes the other; never both.** `/@` closes the `/` list and opens the `@` list at the `@`.
11. **Reopening after a composition** (Correction 7): on a read that ends a composition, with no list open, the words
    before the caret are matched by the web's rule (`(?:^|[^A-Za-z0-9._%+\-@＠])([@＠])([^@＠U+FFFC\n]{1,24})$`, the
    query 1 to 24 UTF-16 units holding no `@`, `＠`, token or line break), and the list opens over that word when
    `DateList.items` answers rows for it. Only after a composition, so Escape is never undone by typing on (the web's
    reason). Ported with its own tests (`AtTriggerTests`), not a shared case (the rule is one line; the cost of a drift
    is a list not reopened).
12. **`@下周一` reads nothing** (the web reads `周X`, not `下周X`): once committed the list closes and the words stay.
    Recorded for him (Task 10).
13. **The event id** is made at the pick by `DocumentViewController.makeEventID` (internal, `{ UUID().uuidString
    .lowercased() }`, a test sets it), never earlier, never kept.
14. **The panel draws above the tint and the drop line** (1f.2's deferred minor of Task 4): the host's `zPosition` is
    1001.
15. **The custom actions are made once per rows shown** (1f.2's deferred minor of Task 8): the line's
    `accessibilityCustomActions` returns the same action objects while the list's rows are the same, for `/` and `@`.
16. **`listTakesKeys` asks the delegate first** (1f.2's deferred minor of Task 8): `lineDelegate?.lineTextViewListIsOpen
    (self) == true && markedTextRange == nil`, the cheap and usually false Bool before the text view's marked range.
17. **iPad and the Mac:** the same panel with the regular-width figures and the badge from 900 pt, the hardware keys, a
    click on a row picks it. Proven: hosted tests with a regular size class and a 1024-point window, and the Catalyst
    build. His: everything else (Task 10).

## Review Focus

The five input classes or failure modes §19 implies that the tasks' main tests would not otherwise exercise, the most
likely to bite a person first. Each is pinned by the named test, added to the task that owns the code.

1. **A chip written differently from the web's** (the words after it lost, two spaces, the space joined to bold words,
   a styled run eaten, the wrong time). Pinned by `every_made_case_writes_the_web_s_chip` (Task 3, over
   `chips/made.json`) and `a_pick_keeps_the_rest_after_the_chip` (Task 5, on screen).
2. **A list opening where nothing was typed, or in an email.** `brian@home`, a pasted `@`, a change from outside, marked
   text, a composition merged with a held change. Pinned by `nothing_but_his_typed_at_opens_the_date_list` (Task 4, one
   case per way in) and `only_after_a_non_word_character` (Task 4, `AtTriggerTests`).
3. **His input method fighting the list.** `@明天` composed must show the hint and then read `明天` once committed; a
   pinyin `Return` must commit, not pick. Pinned by `while_marked_the_list_holds_only_the_hint`,
   `a_pinyin_commit_reads_the_committed_words` (Task 4) and `while_marked_the_keys_are_the_input_method_s` (Task 6).
4. **Reading against the wrong day** (the device's clock, today on a past day's page). Pinned by
   `the_list_reads_against_the_page_s_day_not_the_device_s` (Task 4).
5. **Typing that pays for the list.** Pinned by `a_keystroke_with_the_lists_closed_reads_no_date` and
   `typing_dates_measures_no_row_twice` (Task 4), and M1 turn about and M4 (Task 8).

---

## Tasks

### Task 1: The web: `dateItems` and the chip's making as pure functions; `dates/reading.json`, `lists/at.json`, `chips/made.json`

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints): the tests are seen to fail in Step 2 and committed with the code.

Taken here from 1f.3a's carried list: `tests/date-labels.test.ts` gains `pickerLabel` across years and the chip's
`23:59` and `12:30` (`11:59 PM`, `12:30 PM`).

**Files:**
- Create: `src/components/date-items.ts`
- Modify: `src/domain/date-chip.ts` (`chipTail`, `withDateChip`)
- Modify: `src/components/page-editor.tsx` (`dateItems` at `:1775-1789` maps the pure function's items; `keepTyping` at
  `:1794` takes its title and subtext from it; `chooseDate` at `:1807-1828` computes `after` and the caret with
  `chipTail`; nothing else)
- Modify: `scripts/export-core-fixtures.ts` (three blocks and three README lines)
- Create: `tests/date-items.test.ts`, `tests/date-chip.test.ts`; modify `tests/date-labels.test.ts`
- Create (generated): `fixtures/core/dates/reading.json`, `fixtures/core/lists/at.json`, `fixtures/core/chips/made.json`;
  regenerated: `fixtures/core/README.md`
- Create (Swift, test only): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/DateCaseCountTests.swift`
  (`the_reading_cases_are_fifty_six`, `the_at_cases_are_twenty`, `the_made_cases_are_twelve`), and in `Fixtures.swift`
  `readingCases()`, `atCases()`, `madeCases()`

**Interfaces:**

```ts
// src/components/date-items.ts: imports date-reading.ts, date-labels.ts, event-words.ts and dates.ts only.
export type DateItem =
  | { kind: 'date'; title: string; badge: string; reading: Reading }
  | { kind: 'hint'; title: string; subtext: string }
export const keepTypingTitle = 'Keep typing a date'
export const keepTypingSubtext = 'Nov 20 · Fri · 3pm'
/** The `@` list's rows (B27), or null when it closes: the web's `dateItems` without the editor. Anchored on
 *  `pageDate ?? today`. */
export function dateItems(query: string, at: { today: LocalDate; pageDate: LocalDate | null; composing: boolean }): DateItem[] | null

// src/domain/date-chip.ts
/** What follows a chip made from `@query`: the words the reading did not use (`rest`), after a space unless they start
 *  with one; with none, a space unless `next` (the character after the query, '' at the line's end) is white space. */
export function chipTail(rest: string, next: string): string
/** The stored words with `range` (`@query`, UTF-16 units, a token one unit) replaced by the chip and `chipTail`'s words,
 *  as the web's editor saves them; and the caret after them. */
export function withDateChip(content: unknown[], range: [number, number], reading: Reading, eventId: string):
  { content: unknown[]; caret: number }
```

**Rules:** `dateItems`: `composing` → `[hint]`; `!mayRead(query, anchor)` → null; `query` reads → one date row
(`pickerLabel(reading.date, pageDate ?? today)`, badge `reading.time ? rowTime(reading.time) : 'All day'`); empty query →
the anchor and the three days after it, each `{ date, time: null, used: 0 }` with badge `relativeDay(date, today)`; else
`[hint]`, in that order of tests, character for character the web's. `page-editor.tsx`'s `dateItems` becomes: null →
`queueMicrotask(() => menu?.closeMenu())` and `[]`; a hint → `keepTyping(trigger, query)` (its title and subtext from
the pure item); a date → `{ title, badge, onItemClick: () => chooseDate(trigger, query, item.reading) }`.
`chipTail(rest, next)`: `rest ? (/^\s/.test(rest) ? rest : ' ' + rest) : /\s/.test(next) ? '' : ' '`; `chooseDate`'s
`after` is `tail ? chipTail(tail, '') : chipTail('', next)` (the web's two branches, unchanged in effect: `tail` is
empty unless the whole `@query` was found). `withDateChip`: the query is the words from `range[0] + 1` to `range[1]`, the
rest `query.slice(reading.used)`, `next` the unit at `range[1]` (U+FFFC for a token, `''` at the end); the content split
at `range[0]` and `range[1]` (a run or link straddling a seam becomes two with its fields), the middle dropped, then
`{ type: 'dateMention', props: { eventId, date, time: reading.time ?? '' } }`, then the tail's words as
`{ type: 'text', text, styles: {} }` when not empty, joined to the next run when that run's fields besides `text` are
those; nothing else merged; the caret `range[0] + 1 + tail.length`.

**The cases.** `dates/reading.json`: `{ name, anchor, query, reading: { date, time, used } | null, mayRead }`,
`readDate(query, anchor)` and `mayRead(query, anchor)`; anchor `2026-11-26` (a Thursday) unless named. Fifty-six; the
script asserts the count and each row of this literal:

| name | query | reading (date, time, used) | mayRead |
|---|---|---|---|
| `nothing` | `` | null | true |
| `t` | `t` | null | true |
| `today` | `today` | 2026-11-26, null, 5 | true |
| `tod` | `tod` | 2026-11-26, null, 3 | true |
| `toda` | `toda` | null | true |
| `today-upper-case` | `TODAY` | 2026-11-26, null, 5 | true |
| `tomorrow` | `tomorrow` | 2026-11-27, null, 8 | true |
| `tmr` | `tmr` | 2026-11-27, null, 3 | true |
| `tmrw-across-the-year` (anchor 2026-12-31) | `tmrw` | 2027-01-01, null, 4 | true |
| `tomorrow-3pm` | `tomorrow 3pm` | 2026-11-27, 15:00, 12 | true |
| `tomorrow-comma-3-30pm` | `tomorrow, 3:30pm` | 2026-11-27, 15:30, 16 | true |
| `tomorrow-15-00` | `tomorrow 15:00` | 2026-11-27, 15:00, 14 | true |
| `tomorrow-and-a-space` | `tomorrow ` | 2026-11-27, null, 8 | true |
| `tomorrow-3` | `tomorrow 3` | 2026-11-27, null, 8 | true |
| `words-after-a-date` | `tomorrow and` | 2026-11-27, null, 8 | false |
| `a-leading-space` | ` tomorrow` | null | false |
| `a-time-alone` | `3pm` | 2026-11-26, 15:00, 3 | true |
| `half-past-nine` | `9:30am` | 2026-11-26, 09:30, 6 | true |
| `noon` | `12pm` | 2026-11-26, 12:00, 4 | true |
| `midnight` | `12am` | 2026-11-26, 00:00, 4 | true |
| `p-dot-m-dot` | `3 p.m.` | 2026-11-26, 15:00, 6 | true |
| `a-24-hour-time` | `15:00` | 2026-11-26, 15:00, 5 | true |
| `no-thirteen-pm` | `13pm` | null | false |
| `fri` | `fri` | 2026-11-27, null, 3 | true |
| `the-weekday-it-is` | `thu` | 2026-11-26, null, 3 | true |
| `thursday` | `thursday` | 2026-11-26, null, 8 | true |
| `monday` | `monday` | 2026-11-30, null, 6 | true |
| `sunny` | `sunny` | null | false |
| `mayor` | `mayor` | null | false |
| `jintian` | `今天` | 2026-11-26, null, 2 | true |
| `mingtian` | `明天` | 2026-11-27, null, 2 | true |
| `mingtian-3pm` | `明天 3pm` | 2026-11-27, 15:00, 6 | true |
| `mingtian-then-3pm` | `明天3pm` | 2026-11-27, null, 2 | true |
| `zhou-wu` | `周五` | 2026-11-27, null, 2 | true |
| `zhou-ri` | `周日` | 2026-11-29, null, 2 | true |
| `zhou-alone` | `周` | null | true |
| `xia-zhou-yi` | `下周一` | null | false |
| `december-25th-in-chinese` | `12月25日` | 2026-12-25, null, 6 | true |
| `november-20th-in-chinese-is-next-year` | `11月20号` | 2027-11-20, null, 6 | true |
| `twelve-yue` | `12月` | null | true |
| `full-width-digits` | `１２月２５日` | null | false |
| `iso` | `2026-12-03` | 2026-12-03, null, 10 | true |
| `an-impossible-iso-day` | `2026-02-30` | null | true |
| `m-slash-d` | `12/25` | 2026-12-25, null, 5 | true |
| `m-slash-d-gone-by` | `1/5` | 2027-01-05, null, 3 | true |
| `m-slash-d-slash-y` | `11/20/2027` | 2027-11-20, null, 10 | true |
| `a-leap-day-ahead` | `2/29` | 2028-02-29, null, 4 | true |
| `on-its-way-m-slash` | `11/` | null | true |
| `nov-20` | `Nov 20` | 2027-11-20, null, 6 | true |
| `nov-2` | `nov 2` | 2027-11-02, null, 5 | true |
| `november-20th` | `november 20th` | 2027-11-20, null, 13 | true |
| `dec-25-2027` | `Dec 25, 2027` | 2027-12-25, null, 12 | true |
| `dec-alone` | `Dec` | null | true |
| `nov-and-a-space` | `nov ` | null | true |
| `20-nov` | `20 Nov` | 2027-11-20, null, 6 | true |
| `nov-20-3pm` | `Nov 20 3pm` | 2027-11-20, 15:00, 10 | true |

(Fifty-six rows. `brian` is `lists/at.json`'s.) The values were worked by hand from `date-reading.ts`; **the script's
literal is the authority**: a row the web computes otherwise is a finding, reported with the web's value, never
"fixed" to agree.

`lists/at.json`: `{ name, query, today, pageDate, composing, items }` (Correction 1). Twenty, today `2026-11-26` and
pageDate `2026-11-26` and composing false unless named; the script asserts the count and each row:

| name | query | items (title / badge; `hint` the hint row) |
|---|---|---|
| `nothing-typed` | `` | `Thu, Nov 26` / `Today`; `Fri, Nov 27` / `Tomorrow`; `Sat, Nov 28` / `in 2 days`; `Sun, Nov 29` / `in 3 days` |
| `tomorrow` | `tomorrow` | `Fri, Nov 27` / `All day` |
| `tomorrow-3pm` | `tomorrow 3pm` | `Fri, Nov 27` / `3:00 PM` |
| `a-time-alone` | `9:30am` | `Thu, Nov 26` / `9:30 AM` |
| `on-its-way` | `Nov` | hint |
| `nothing-it-could-be` | `brian` | null |
| `composing` (composing) | `mingt` | hint |
| `composing-anything` (composing) | `brian` | hint |
| `mingtian` | `明天` | `Fri, Nov 27` / `All day` |
| `zhou-wu-3pm` | `周五 3pm` | `Fri, Nov 27` / `3:00 PM` |
| `xia-zhou-yi` | `下周一` | null |
| `next-year` | `jan 5` | `Tue, Jan 5, 2027` / `All day` |
| `a-past-page` (pageDate 2026-11-20) | `` | `Fri, Nov 20` / `6 days ago`; `Sat, Nov 21` / `5 days ago`; `Sun, Nov 22` / `4 days ago`; `Mon, Nov 23` / `3 days ago` |
| `tomorrow-on-a-past-page` (pageDate 2026-11-20) | `tomorrow` | `Sat, Nov 21` / `All day` |
| `a-page-with-no-date` (pageDate null) | `` | as `nothing-typed` |
| `across-the-year` (today and pageDate 2026-12-31) | `` | `Thu, Dec 31` / `Today`; `Fri, Jan 1, 2027` / `Tomorrow`; `Sat, Jan 2, 2027` / `in 2 days`; `Sun, Jan 3, 2027` / `in 3 days` |
| `words-after-a-date` | `tomorrow and` | null |
| `half-typed-time` | `tomorrow 3` | `Fri, Nov 27` / `All day` |
| `an-impossible-date` | `2026-02-30` | hint |
| `a-leading-space` | ` tomorrow` | null |

`chips/made.json`: `{ name, content, range, reading, eventId, pageDate, after, caret }`, `eventId` `e1`, the reading
`readDate(query, anchor)` of the case's query (so it is the web's); `after` and `caret` from `withDateChip`. Twelve; the
script asserts the count and each `after` (runs written `text{styles}`, the chip `chip(date, time)`):

| name | content (before) | range | after | caret |
|---|---|---|---|---|
| `alone` | `@tomorrow{}` | 0, 9 | `chip(2026-11-27, "")`, ` {}` | 2 |
| `after-words` | `Call mom @tomorrow{}` | 9, 18 | `Call mom {}`, chip, ` {}` | 11 |
| `before-a-space` | `@fri then{}` | 0, 4 | chip(2026-11-27), ` then{}` | 1 |
| `before-a-chip` | `@fri{}`, `chip(e0, 2026-12-01)` | 0, 4 | chip(e1), ` {}`, chip(e0) | 2 |
| `with-a-time` | `@tomorrow 3pm{}` | 0, 13 | `chip(2026-11-27, "15:00")`, ` {}` | 2 |
| `the-rest-stays` | `@明天3pm{}` | 0, 6 | chip(2026-11-27, ""), ` 3pm{}` | 5 |
| `a-rest-that-starts-with-a-space` | `@tomorrow 3{}` | 0, 11 | chip, ` 3{}` | 3 |
| `in-bold-words` | `Call @fri{bold}` | 5, 9 | `Call {bold}`, chip, ` {}` | 7 |
| `space-joins-plain-words-after` | `@fri{bold}`, `x{}` | 0, 4 | chip, ` x{}` | 2 |
| `space-before-styled-words` | `@fri{}`, `next{italic}` | 0, 4 | chip, ` {}`, `next{italic}` | 2 |
| `in-a-link` | `link(Call @fri more){}` | 5, 9 | `link(Call ){}`, chip, `link( more){}` (no space added: one follows; Step 1 measures this one first) | 6 |
| `in-a-to-do-s-words` | `Pay @fri{}` | 4, 8 | `Pay {}`, chip, ` {}` | 6 |

- [ ] **Step 1: Measure first** on the dev server on 3761 (390 wide, a day page): for each shape of `chips/made.json`
  (plain, after words, before a space, before a chip, with a time, bold, a styled word after, inside a link, a to-do),
  type the case's words, pick the row, wait for the save, and read the page's stored line (`GET /api/v1/workspace`).
  Recorded verbatim under this task's Decisions. Any line the table above does not match: stop and report it (the table
  is then corrected to what the web saves, by the controller).
- [ ] **Step 2:** `tests/date-items.test.ts` (every `lists/at.json` row above as a test), `tests/date-chip.test.ts`
  (`chipTail`'s four branches; `withDateChip` for every `chips/made.json` row, the measured lines), `tests/date-labels.test.ts`'s
  additions. `npm test`: fails (the modules' exports do not exist).
- [ ] **Step 3:** The modules; `page-editor.tsx` uses them. `npm test`, `npm run typecheck`. Expected: `# fail 0`, every
  existing test unchanged (counts quoted before and after).
- [ ] **Step 4:** The fixture blocks. `npm run fixtures`, both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only the three new files and
  ` M fixtures/core/README.md`.
- [ ] **Step 5:** The Core's count tests, then the Core's `swift test`. Expected: passed, N three more than before.
- [ ] **Step 6: Look**: on port 3761 at 390 wide: `@` on a day page shows the four days with no right label; at 1200
  wide the badges; `@Nov` the hint; `@brian` closes; `@tomorrow` then Return makes the same chip as before the change,
  then `⌘Z` gives back `@tomorrow` (the web's history, unchanged). Reported in the pull request.
- [ ] **Step 7: Commit** `feat(native): the at list's rows and the chip's making as pure functions, with their shared
  cases`.

**Order:** first; its own pull request, merged before Task 2 starts.

### Task 2: Core: `DateReading`

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/DateReading.swift`
- Create (tests): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/DateReadingCaseTests.swift`

**Interfaces:**

Consumes: `LocalDate` (`adding(days:)`, `weekday`, `init?(year:month:day:)`), `JavaScriptSpace`; Task 1's
`Fixtures.readingCases()`.

```swift
/// What a `@` query reads as (the web's `readDate` and `mayRead`, `src/domain/date-reading.ts`), anchored on the page's
/// date (today on a page with none). Every length and offset is UTF-16 units, as the web's.
public struct DateReading: Hashable, Sendable {
  public let date: LocalDate
  /// `HH:mm`, or nil.
  public let time: String?
  /// UTF-16 units of the query the reading used; the rest stays as words after the chip.
  public let used: Int

  /// `readDate(query, anchor)`.
  public static func read(_ query: String, anchor: LocalDate) -> DateReading?
  /// `mayRead(query, anchor)`.
  public static func mayRead(_ query: String, anchor: LocalDate) -> Bool
}
```

**Rules:** a port of `date-reading.ts:46-129`, branch for branch and in its order, by hand over UTF-16 units (no
`NSRegularExpression` needed; the builder may use it with the patterns transcribed if the cases pass and M4 holds):
JavaScript's `\s` is `JavaScriptSpace.contains`, `\d` ASCII digits, `/i` ASCII case only, `\b` after a month word an ASCII
word character boundary, `trimStart` and `trimEnd` `JavaScriptSpace`'s; `nextMonthDay` tries the anchor's year and the
four after it; `toLowerCase()` in `mayRead` is `lowercased()` (the words compared are ASCII and Chinese).

**Tests** (Swift Testing):
- `every_reading_case_reads_as_the_web` (`@Test(arguments:)` over `readingCases()`): `read`'s date, time and used equal
  the case's, nil when null; `mayRead` equals the case's.
- `the_query_is_measured_in_utf16`: `read("明天3pm", anchor: 2026-11-26)?.used` is 2 and `read("🙂")` nil (a surrogate
  pair, not two characters of a date).
- `only_ascii_folds`: `read("ＴＯＤＡＹ")` nil and `mayRead` false; `read("toDAY")` the anchor.
- `the_years_ahead_end_at_four`: `read("2/29", anchor: 2096-03-01)` 2096+4 = 2100 is not a leap year: nil (no fifth year).

- [ ] **Step 1:** The tests. `swift test`: fails to compile. **Commit** `test(native): the date reading, from the web's
  cases (red)`.
- [ ] **Step 2:** The code. `swift test`: passed, counts quoted. **Commit** `feat(native): the date reading in the Core`.

### Task 3: Core: `DateList`, `DateChip`, `insertToken` and the chip made in a page

Taken here from 1f.3a's carried list: the chip read back with no time and with an empty event id
(`a_chip_made_with_no_time_reads_back_with_none`, `an_empty_event_id_is_no_chip`).

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/DateList.swift`,
  `native/Packages/DaythreadCore/Sources/DaythreadCore/DateChip.swift`
- Modify: `InlineContent.swift` (`insertToken(_:replacing:followedBy:)`, `makeDateChip(replacing:reading:eventId:)`)
- Create: `EditablePage+DateChip.swift` (`canMakeDateChip`, `makeDateChip`)
- Create (tests): `DateListCaseTests.swift`, `DateChipCaseTests.swift`, `InsertTokenTests.swift`

**Interfaces:**

Consumes: Task 2's `DateReading`; `DateLabels.pickerLabel`, `DateLabels.relativeDay`, `EventWords.rowTime`; Task 1's
`atCases()`, `madeCases()`.

```swift
/// The `@` list's rows (the web's `dateItems`, `src/components/date-items.ts`).
public enum DateList {
  public enum Item: Hashable, Sendable {
    case date(title: String, badge: String, reading: DateReading)
    /// `Keep typing a date`: not a choice.
    case hint
  }
  public static let hintTitle = "Keep typing a date"
  public static let hintSubtext = "Nov 20 · Fri · 3pm"
  /// The words a date row is measured as (Ruling 7), and its badge when one is shown.
  public static let sizingTitle = "Wed, Sep 30, 2026"
  public static let sizingBadge = "365 days ago"
  /// The rows for `query`, or nil when the list closes. Anchored on `pageDate ?? today`.
  public static func items(query: String, today: LocalDate, pageDate: LocalDate?, composing: Bool) -> [Item]?
}

public enum DateChip {
  /// `{"type":"dateMention","props":{"eventId":…,"date":…,"time":…}}`, keys in that order, `time` `""` for none.
  public static func make(date: LocalDate, time: String?, eventId: String) -> JSONValue
  /// The web's `chipTail` (`date-chip.ts`).
  public static func tail(rest: String, next: Unicode.Scalar?) -> String
}

extension InlineContent {
  /// `range` replaced by `token`, then `text` as a plain run (`{"type":"text","text":…,"styles":{}}`) joined to the run
  /// after it only when that run's fields besides `text` are those; a run or link straddling a seam split, nothing else
  /// merged. Returns the UTF-16 offset after `text`.
  public mutating func insertToken(_ token: JSONValue, replacing range: Range<Int>, followedBy text: String) -> Int
  /// The web's `withDateChip`: `range` (`@query`) replaced by the chip and `DateChip.tail`'s words. Nil, unchanged, when
  /// `range` is outside the words or does not start at `@` or `＠`. Returns the caret.
  public mutating func makeDateChip(replacing range: Range<Int>, reading: DateReading, eventId: String) -> Int?
}

extension EditablePage {
  /// Whether `range` in `block` is `@query` in a line the page edits (a to-do included).
  public func canMakeDateChip(in block: String, replacing range: Range<Int>) -> Bool
  /// The chip made in `block`; the caret after it and its words. Nil, the page unchanged, when refused.
  public mutating func makeDateChip(in block: String, replacing range: Range<Int>, reading: DateReading,
    eventId: String) -> Caret?
}
```

**Tests:**
- `DateListCaseTests.every_at_case_lists_the_web_s_rows` (`@Test(arguments:)` over `atCases()`): nil for null; else
  each item's kind, title, badge and reading equal the case's.
- `DateChipCaseTests.every_made_case_writes_the_web_s_chip` (Review Focus 1; over `madeCases()`): `makeDateChip` on
  `InlineContent(case.content)` with the case's range, reading and `e1`: `json` written by `JSONWriter` equals the
  case's `after` written the same way, character for character; the caret equals the case's.
- `DateChipCaseTests.the_chip_is_written_in_the_web_s_key_order`: `JSONWriter` of `make(date: 2026-11-27, time: nil,
  eventId: "e1")` is exactly `{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-27","time":""}}`.
- `DateChipCaseTests.a_chip_made_with_no_time_reads_back_with_none`: `DateMention(make(…, time: nil, …))?.time` nil;
  with `"15:00"`, `"15:00"`.
- `DateChipCaseTests.an_empty_event_id_is_no_chip`: `DateMention(make(…, eventId: ""))` nil.
- `InsertTokenTests.a_token_in_an_empty_line`, `…_between_two_tokens`, `…_after_a_surrogate_pair` (the range snapped as
  `replace` snaps), `…_with_no_text_after` (`followedBy: ""`: no run added), each with its JSON written exactly.
- `InsertTokenTests.a_range_not_at_an_at_makes_nothing`: `makeDateChip` with the range at `x`: nil, the words
  unchanged (`json` the original).
- `EditablePage`: `a_chip_made_in_a_line`: a page `p` `Call @fri`; `makeDateChip(in: "p", replacing: 5..<9, …)`: the
  caret `Caret(block: "p", offset: 7)`, `document` holds the chip; `a_chip_made_in_a_to_do_keeps_its_task`: a to-do
  `t` `Pay @fri`: the chip in its words, `props.taskId` unchanged; `an_unreadable_page_makes_none`: nil, `document` the
  stored string.

- [ ] **Step 1:** The tests. `swift test`: fails to compile. **Commit** `test(native): the date list, the chip and the
  token inserted, from the web's cases (red)`.
- [ ] **Step 2:** The code. `swift test`: passed; `SlashPickTests`, `InlineContentTests` and the shortcuts' suites
  unchanged (counts quoted). **Commit** `feat(native): the date list and the date chip made in the Core`.

### Task 4: Editor: `@` opens the date list at the caret; its rows, its close rules, composition and reopening

Proven here: every way in and out, hosted; the four days, a reading, the hint; the measured heights bounded. His: the
look on a device (Task 10).

Taken here: 1f.2's deferred minors of Task 4 (the panel above the tint and the drop line, Ruling 14) and of Task 9 (the
display scale in the measured key, Ruling 7); 1f.2's Task 5 minor "the `isMarkingText` gate pinned by nothing" (pinned
here for `@` by its own case).

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/AtTrigger.swift` (Foundation only)
- Modify: `CaretList.swift` (`Row.subtitle`; the hint drawn as a disabled subtitle cell; `Row.sizedAs`; the store keyed
  with the display scale; `measuredHeightsCount`)
- Modify: `DocumentViewController.swift` (`DateListState`, `dateList`, `dateReadRuns`, `dateListOpening(in:after:)`, the
  opening and the reopening in `lineTextDidChange`, `readDateList(in:)` on each change and selection change and after
  each redraw, `closeDateList()`; `lineDidEndEditing`, `edit(page:…)`, `show(page:…)` close it; opening one list closes
  the other; the host's `zPosition` 1001; `makeEventID`)
- Create (tests): `Tests/DaythreadEditorTests/AtTriggerTests.swift` (pure), `Tests/DaythreadEditorTests/DateListOpenTests.swift`
  (on screen)
- Modify: `docs/design/native-system.md` (**The list at the caret**: one paragraph, `@`: what opens it, its rows, the
  hint, when it closes)

**Interfaces:**

Consumes: Task 3's `DateList`, `DateReading`; 1f.2's `showCaretList`, `hideCaretList`, `TypedRead`, `lastRead`.

```swift
// AtTrigger.swift: import Foundation only.
/// Where a change he made opens the `@` list (Ruling 1), and where a composition's end opens it again (Ruling 11).
enum AtTrigger {
  /// The UTF-16 offset of the `@` or `＠` in `words`, or nil; as `SlashTrigger.trigger`, with the web's rule on the unit
  /// before it.
  static func trigger(inserted: String, at start: Int, endsComposition: Bool, words: String, caret: NSRange) -> Int?
  /// After a composition: the `@`'s offset and the query when the words before `caret` end in the web's `@word`.
  static func reopening(words: String, caret: Int) -> (trigger: Int, query: String)?
}

// CaretList.Row
/// The line under the title (the hint row's); drawn as the system's subtitle cell, read as the row's value.
var subtitle: String? = nil
/// The row whose height this one takes (a date row: `DateList.sizingTitle`), so a row whose words change with each
/// keystroke is measured once (Ruling 7); nil: measured as itself.
var sizedAs: String? = nil

// CaretList
/// The measured heights kept for the process (tests).
static var measuredHeightsCount: Int { get }

// DocumentViewController
/// The `@` list open in a row: its `@`'s offset, the query read last, the rows listed.
struct DateListState: Equatable { let row: String; let trigger: Int; var query: String; var items: [DateList.Item] }
private(set) var dateList: DateListState?
/// Times `DateList.items` ran (tests).
private(set) var dateReadRuns: Int
/// Makes a chip's event id (tests set it).
var makeEventID: () -> String
/// Where `read` opens the `@` list in `line`, or nil; no side effect, no read of the page.
func dateListOpening(in line: LineTextView, after read: TypedRead) -> Int?
/// Closes the `@` list and hides the host.
func closeDateList()
```

**Rules:** `lineTextDidChange`, after 1f.2's `slashOpening`: when no list is open, `dateListOpening` (Global
Constraints' gates; `AtTrigger.trigger`, then, on a read with `endsComposition`, `AtTrigger.reopening`) and the page's
anchor (`pageDate ?? today`; no list when both are nil) decide; open: `dateList` made, `DateList.items` for the query
(empty, or the reopening's) counted by `dateReadRuns`, rows shown by `showCaretList(rows, anchor: trigger..<caret, in:
line, opening: true, onPick: pickDate)` (Task 5's `pickDate`; a stub that returns false until then); a date row
`Row(title:, secondary: wide ? badge : nil, pickable: true, sizedAs: DateList.sizingTitle)`, the hint
`Row(title: DateList.hintTitle, secondary: nil, pickable: false, subtitle: DateList.hintSubtext)`, `wide` the visible
width at least `CaretListPlacement.wideFrom`. Opening it closes `slash` (Ruling 10). `readDateList(in:)`: 1f.2's close
rules (Ruling 2); else the query is the words from `trigger + 1` to the caret, `composing` is
`line.markedTextRange != nil`, `items == nil` closes, else the rows shown (the highlight on the first date row, none for
the hint). `rowsHeight`: a row with `sizedAs` is keyed `(traits, width, sizedAs, secondary == nil ? nil :
DateList.sizingBadge)`.

**Tests** (`AtTriggerTests`, pure; `caret` empty unless named):
- `a_typed_at_at_the_start`: `@` at 0 in `@`, caret 1: 0. `a_full_width_at`: `＠`: 0.
- `only_after_a_non_word_character` (Review Focus 2): `Call @` (5): 5; `Call@`, `a.@`, `x_@`, `5%@`, `a+@`, `a-@`, `@@`,
  `＠@`: nil; `(@`, `你@`, U+FFFC then `@`, `🙂@` (a low surrogate before it): the `@`'s offset.
- `a_composition_ending_in_an_at`: `你@` ending a composition, caret 2: 1; `@你` ending one: nil.
- `an_autocorrected_word_opens_nothing`: inserted `x@` not ending a composition: nil.
- `reopening_reads_the_web_s_word`: `@明天` caret 3: (0, `明天`); `Call ＠12月` caret 9: (5, `12月`); `a@明天`: nil;
  `@` alone: nil (one unit at least); a query of 25 units: nil; `@a@b`: (2, `b`); `@明 U+FFFC`: nil.

**Tests** (`DateListOpenTests`, on screen; a day page `2026-11-26`, `today` `2026-11-26`; rows `p` empty paragraph, `w`
paragraph `Call`, `t` a to-do `Pay `, `c` a paragraph holding a chip of `2026-12-01` then nothing):
- `typing_at_opens_the_four_days`: `@` typed (`insertText`) in `p`: `dateList?.trigger` 0, the host shown, its rows'
  titles `Thu, Nov 26`, `Fri, Nov 27`, `Sat, Nov 28`, `Sun, Nov 29`, `secondary` nil (390 wide), all pickable, the
  highlight 0.
- `the_query_reads_a_date`: then `tomorrow`: one row `Fri, Nov 27`; then ` 3pm`: one row `Fri, Nov 27`, its item's
  reading time `15:00`.
- `on_its_way_it_shows_the_hint`: `@Nov` in `p`: one row, title `Keep typing a date`, subtitle `Nov 20 · Fri · 3pm`, not
  pickable, no highlight.
- `a_word_that_is_no_date_closes_it_and_keeps_the_words`: `@b` in `p`: `dateList` nil, the host hidden, `p`'s words `@b`;
  then `rian`: still closed, `@brian`.
- `in_a_to_do_it_opens` and `after_a_chip_it_opens`: `@` at `t`'s end and right after `c`'s chip: open.
- `a_full_width_at_opens_it`: `＠` in `p`: open, `trigger` 0.
- `nothing_but_his_typed_at_opens_the_date_list` (Review Focus 2; one `@Test(arguments:)` case each, `dateList` nil
  after): `@` typed at `w`'s end (`Call@`); `setMarkedText("@")` in `p` (the marking gate alone: no list while marked);
  `whilePasting { insertText("@") }` in `p`; words `a\n@` given by the delegate's `shouldChangeTextIn`, once
  `Screen.wait` sees them in; `replace(document:in:)` giving `p` the words `@` with the caret in `p`; a composition in
  `p` ending in `@` while a `replace` was held (`commitHeld`).
- `a_pinyin_commit_ending_in_at_opens_it`: `setMarkedText("你@")`, then `unmarkText()`: open, `trigger` 1.
- `while_marked_the_list_holds_only_the_hint` (Review Focus 3): `@` open (four rows); `setMarkedText("mingtian")`: one
  row, the hint, no highlight; `setMarkedText("明天")`, `unmarkText()`: one row `Fri, Nov 27`, the highlight 0.
- `a_pinyin_commit_reads_the_committed_words` (Review Focus 3): `@12` typed, `setMarkedText("月")`, `unmarkText()`: the
  hint (`12月` may still read); `25` typed: `Fri, Dec 25`; `setMarkedText("日")`: the hint; `unmarkText()`:
  `Fri, Dec 25`, its reading's `used` 6. Then a new `@` in `p`'s next line, `setMarkedText("下周一")`, `unmarkText()`:
  closed, the words `@下周一`.
- `a_composition_that_commits_at_and_a_date_opens_it_over_them` (Ruling 11): no list; `setMarkedText("@mingtian")` (no
  list while marked), `setMarkedText("@明天")`, `unmarkText()`: open, `trigger` 0, query `明天`, one row
  `Fri, Nov 27`. `reopening_needs_a_date_or_its_way`: the same with `@你好`: closed.
- `the_list_reads_against_the_page_s_day_not_the_device_s` (Review Focus 4): the page dated `2026-11-20`, `today`
  `2026-11-26`: `@`: `Fri, Nov 20` … `Mon, Nov 23`; `@tomorrow`: `Sat, Nov 21`. (The device's clock is neither.)
- `deleting_the_at_closes_it`, `a_selection_closes_it`, `the_caret_in_another_line_closes_it`,
  `ending_editing_closes_it`, `an_outside_change_that_moves_the_at_closes_it` (1f.2's cases with `@tom` for `/h`).
- `a_tap_inside_the_query_reads_it_again`: `@tomorrow`, caret to 4 (`tom`): open, the hint.
- `opening_one_list_closes_the_other` (Ruling 10): `/` in `p` (the `/` list open), then `@`: `slash` nil, `dateList`
  open with `trigger` 1.
- `a_keystroke_with_the_lists_closed_reads_no_date` (Review Focus 5; the count rule): 20 characters `and then` typed in
  `w` on a fresh screen: `caretList` nil, `dateReadRuns` 0, `caretListPlacements` 0. Then `@` opened and Escaped
  (`closeDateList()`): 20 more: `dateReadRuns`, `applies`, `caretListPlacements` unchanged.
- `typing_dates_measures_no_row_twice` (Ruling 7; Review Focus 5): `CaretList.forgetMeasuredHeights()`; `@` in `p`;
  `1/` (the hint): `measuringListsBuilt` and `measuredHeightsCount` read; then `1`, deleted, `2`, deleted … through
  `9` (nine readings, `Fri, Jan 1, 2027` to `Sat, Jan 9, 2027`, each a new title): both counts unchanged.
- `the_display_scale_is_in_the_measured_key`: the window's `displayScale` trait overridden from 3 to 2 with the list
  open: `measuringListsBuilt` one more.
- `the_panel_draws_above_the_tint_and_the_drop_line` (Ruling 14): the host's `layer.zPosition` greater than 1000.

- [ ] **Step 1: Measure first** (an uncommitted probe after Task 3's head): a subtitle cell's laid-out height at `.large`
  in a 280-wide list (the hint), and each of `Thu, Nov 26`, `Tue, Jan 5, 2027`, `Wed, Sep 30, 2026` at `.large`,
  `.accessibilityMedium` and `.accessibilityExtraExtraExtraLarge`, 280 and 360 wide. Recorded. A date title taller
  than the sizing row's at any size: stop and report (Ruling 7's sizing row is then the controller's to change).
- [ ] **Step 2:** The tests. Both commands fail to compile. **Commit** `test(native): at opens the date list, closes by
  the web's rules, and waits for his input method (red)`.
- [ ] **Step 3:** The code. `AtTriggerTests` (`swift test`), `DateListOpenTests`, all `DaythreadEditorTests` (counts
  quoted; the slash suites unchanged), the Catalyst build. **Commit** `feat(native): at opens the date list at the
  caret`.

### Task 5: Editor and app: a date picked makes the chip, and its real-touch test

Proven here: the chip as the web writes it, drawn at once, the caret after it, the undo emptied, one report; a tap on a
row by a real touch. His: a device (Task 10).

Taken here: 1f.2's Task 6 minor "no hosted test of a tap after a commit that closed the list"
(`a_pick_while_marked_commits_and_picks_nothing_when_the_commit_closed_it`).

**Files:**
- Modify: `DocumentViewController.swift` (`pickDate(_:)`, the list's `onPick`; `drawMadeChip(in:caret:)`)
- Modify: `native/UITests/ChipsUITests.swift` (`testAtTomorrowMakesAChip`)
- Create (tests): `Tests/DaythreadEditorTests/DatePickScreenTests.swift`
- Modify: `docs/design/native-system.md` (**The list at the caret**: a date picked; the line's undo after it)

**Interfaces:**

```swift
// DocumentViewController
/// The row at `index` of the open `@` list picked (Ruling 6): his composition committed, the words read into the page,
/// the list read again from the line, then `makeDateChip(in: row, replacing: trigger..<caret, reading:, eventId:
/// makeEventID())`; the list closed, the line drawn again (Ruling 8), its undo emptied (D97), reported once, `onTyped`.
/// False, nothing changed, when the row is the hint, no longer listed, or the page refuses.
@discardableResult
func pickDate(_ index: Int) -> Bool
```

**Tests** (`DatePickScreenTests`, on screen; `onChange` reports collected; a day page `2026-11-26`, `today`
`2026-11-26`; `makeEventID` answering `e1`, `e2`, … in turn; the pick made by the delegate's select on the row):
- `a_tap_on_tomorrow_makes_the_chip`: `@tomorrow` in an empty paragraph `p`, tap row 0: `p`'s content written is
  `[{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-27","time":""}},{"type":"text","text":" ","styles":{}}]`;
  `line.text` is U+FFFC and a space; `selectedRange` (2, 0); the line's cell shows a pill of `Tomorrow` (the cell's
  `faces`); `dateList` nil, the host hidden; one report; the keyboard kept (`KeyboardWatch`: none dropped).
- `a_pick_keeps_the_rest_after_the_chip` (Review Focus 1): `@明天` then `3pm` typed (`insertText` each), the row
  `Fri, Nov 27` tapped: content chip(`2026-11-27`, `""`) then ` 3pm`; caret 5.
- `a_pick_before_words_adds_no_second_space`: `p` holding ` then`, the caret at 0, `@fri` typed: the chip then ` then`;
  caret 1.
- `a_pick_in_bold_words_adds_a_plain_space`: `p` holding `Call ` bold, the caret at its end, `@fri`: `Call ` bold, the
  chip, ` ` plain (`styles` `{}`); caret 7.
- `a_pick_with_a_time`: `@tomorrow 3pm`: the chip's `time` `15:00`; the pill `Tomorrow · 3 PM`.
- `a_chip_made_in_a_to_do`: `t` `Pay `, `@fri`: the to-do's words `Pay `, chip, ` `; `taskId` unchanged; one report.
- `the_line_s_undo_is_cleared_after_a_chip` (D97): after the pick `undoManager?.canUndo` false; `x` typed:
  `canUndo` true; `undo()`: the words chip, ` ` (the `x` gone, the chip kept).
- `the_hint_row_picks_nothing`: `@Nov`: `shouldSelectItemAt` row 0 false; `pickDate(0)` false; the page unchanged, the
  list open; no report.
- `a_pick_while_marked_commits_and_picks_nothing_when_the_commit_closed_it` (Ruling 6): `@fri`, `setMarkedText("x")`
  (the hint), `pickDate(0)`: one report, the words `@frix`, no chip, the list closed, nothing marked.
- `a_pick_reads_the_row_as_shown`: `@fri`, then `pickDate(0)` after the words changed under the list from outside so
  that the list closed (`replace(document:in:)` giving `p` `x`): false, no chip.
- `nothing_is_stored_before_the_pick`: with the list open on `@tomorrow`, every report's document holds no
  `dateMention`; after the pick one does.
- `each_pick_makes_a_new_event_id`: two chips made in turn: `e1`, `e2`.

**UI test** (`ChipsUITests`, on 3751; writes, restored by the class's `setUp`): `testAtTomorrowMakesAChip`: launch;
today's title shown; tap the end of ` Review the notes`'s line (brought on screen); `waitForTheKeyboardToSettle()`
(asserted); `useKeyboard(.english)`; `typeText("\n")` (a new line after it); `typeText("@tomorrow")`; the list's row
`Words.nextDayLabel(today, adding: 1)` (`app.collectionViews["caretList"].cells.staticTexts[…]`) exists within 5 s, and
no cell shows a badge (`Tomorrow` is not a static text of the list); **before the touch** the server's line after
`Review the notes` holds no `dateMention` (`chipsSeedDocument()` read through `requireSoon`); **the list brought on
screen by its frame** (inside the window, its `maxY` at most the keyboard's `minY - 10`, clear of the focused line by
10, the cell wholly inside the panel); tap the row by its cell's frame centre; within 10 s the server's line after
`Review the notes` is exactly a `dateMention` whose `date` is the seed's today plus one (`Wrapper.today()`), `time`
`""`, `eventId` matching `^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`, then a text run ` `;
`app.keyboards.count` 1; the list's row gone; the new line's value (VoiceOver's) starts with `Tomorrow`. Shown to bite
with `didSelectItemAt` doing nothing for the date list (not committed): the server never holds the chip.

- [ ] **Step 1: Measure first** (an uncommitted probe in `ChipsUITests`, after Task 4's head): `typeText("@tomorrow")`
  after `useKeyboard(.english)` reaches the line as typed (the line's value `@tomorrow`, not autocorrected); the panel's
  frame against `app.keyboards.firstMatch.frame.minY` and the focused line's frame with the four days and with one row;
  and, hosted, that `redrawLine` then `updateConfigurationIfNeeded()` lets `selectedRange` be set after the chip in the
  same turn. Recorded. `@` or the word not delivered as typed: stop and report; the panel less than 10 pt clear: stop and
  report the numbers; the caret not placeable: Ruling 8's fallback, recorded.
- [ ] **Step 2:** The tests. The hosted command fails to compile; the UI test fails (no chip yet). **Commit**
  `test(native): a date row picked makes the chip (red)`.
- [ ] **Step 3:** The code. `DatePickScreenTests`, all `DaythreadEditorTests` (counts quoted), the Catalyst build,
  `ui-test.sh -only-testing:DaythreadUITests/ChipsUITests` (watchdog 30; every test of the class, counts quoted).
  **Commit** `feat(native): a date picked from the at list makes the chip`.

### Task 6: Editor: Return, ↑, ↓ and Escape at the date list, and their real-touch test

Proven here: the line's key commands as the system performs them (hosted); Return sent by XCUITest with the software
keyboard up (1f.2 measured it delivered; ↓ too; Escape and Delete are not). His: an iPad's and a Mac's hardware
keyboard (Task 10).

Taken here: 1f.2's deferred minor of Task 8, `listTakesKeys` asks the delegate first (Ruling 16).

**Files:**
- Modify: `DocumentViewController.swift` (the top of `line(_:didPress:)`; `LineInput`'s `lineTextViewListIsOpen`,
  `movesList`, `ClosesList` answer for whichever list is open; `moveDateList(_:)`)
- Modify: `Cells/LineTextView.swift` (`listTakesKeys`' order)
- Modify: `native/UITests/ChipsUITests.swift` (`testReturnAtTheDateListMakesAChip`)
- Create (tests): `Tests/DaythreadEditorTests/DateListKeyTests.swift`

**Rules:** `line(_:didPress:)` begins, after 1f.2's `/` branch: when `key == .returnKey`, `dateList?.row ==
line.rowID`, nothing is marked and the list is shown: a highlighted row → `pickDate(highlighted)` and true; the hint
alone → `closeDateList()` and the Return goes on as the line's (Ruling 4). ↑ ↓ move among the date rows (`CaretList.move`
already skips the hint); Escape closes and keeps the words.

**Tests** (`DateListKeyTests`, on screen; as Task 5's page):
- `return_picks_the_highlighted_date_by_both_ways_in`: `@` in `p`, `insertText("\n")`: a chip of `2026-11-26`, the
  page's count of lines unchanged (no split); again with `@fri` in a new empty paragraph and `"\n"` given by the
  delegate's `shouldChangeTextIn`: a chip of `2026-11-27`, no split.
- `the_arrows_move_among_the_four_days_and_wrap`: `@`: highlighted 0; `press(↓)` twice: 2; Return: a chip of
  `2026-11-28`. `press(↑)` from 0: 3.
- `return_on_the_hint_closes_and_splits` (Ruling 4): `@Nov`, Return: `dateList` nil, two lines `@Nov` and ``.
- `escape_closes_and_keeps_the_words`: `@tom`, `press(Escape)`: closed, `@tom`; Return then splits.
- `while_marked_the_keys_are_the_input_method_s` (Review Focus 3): `@` open, `setMarkedText("m")`: `takesKey(↓)`,
  `takesKey(↑)` false, no Escape taken; `insertText("\n")`: the composition committed (`@m`), no chip, the list open on
  the hint (`m` may still read).
- `backspacing_the_at_closes_and_return_splits_again`: `@` then `deleteBackward()`: closed; Return: two lines.
- `with_no_list_the_keys_are_the_line_s`: `KeyTests`', `JumpTests`' and `SlashKeyTests`' counts unchanged, quoted.

**UI test** (`ChipsUITests`): `testReturnAtTheDateListMakesAChip`: as Task 5's to the new line after `Review the notes`;
`typeText("@tomorrow 3pm")`; one row, `Words.nextDayLabel(today, adding: 1)`, its cell `isSelected`; **before the key**
the server's line holds no chip and the page's count of lines read; `typeText("\n")`: within 10 s the server's line is
a `dateMention` of today plus one with `time` `15:00`, then ` `; the count of lines unchanged. Shown to bite with the
date branch of `line(_:didPress:)` removed (not committed): the line is split, no chip.

- [ ] **Step 1:** The tests. The hosted command fails to compile; the UI test fails (Return splits). **Commit**
  `test(native): Return, the arrows and Escape at the date list (red)`.
- [ ] **Step 2:** The code. `DateListKeyTests`, `KeyTests`, `JumpTests`, `InputMethodTests`, `SlashKeyTests`, all
  `DaythreadEditorTests` (counts quoted), the Catalyst build, `ChipsUITests` (watchdog 30). **Commit** `feat(native):
  Return picks, the arrows move, Escape closes the date list`.

### Task 7: Editor: VoiceOver, the text sizes and the badge at regular width

Proven here: the announcement's words, the rows' labels, values and traits, the custom actions, the badge in a
1024-wide regular window, the sizes' frames. His: VoiceOver on a device, an iPad, the Mac (Task 10).

Taken here: 1f.2's deferred minor of Task 8, the custom actions made once per rows (Ruling 15).

**Files:**
- Modify: `CaretList.swift` (a row with `subtitle` is `.staticText`, its value the subtitle)
- Modify: `DocumentViewController.swift` (`announce` at the `@` list's open, Ruling 9; `dateListActions(at:)`; the
  actions cached per rows for both lists)
- Create (tests): `Tests/DaythreadEditorTests/DateListAccessTests.swift`
- Modify: `docs/design/native-system.md` (**The list at the caret**: VoiceOver and the badge; the strings table's rows)

**Tests** (`DateListAccessTests`, on screen; `announce` and `postsAccessibilityNotification` collected):
- `opening_says_four_choices`: `@` in `p`: announced `["4 choices"]`; `tomorrow` typed announces nothing more.
- `opening_on_the_hint_says_its_words`: the reopening over `@12月` (Task 4's way): announced `["Keep typing a date"]`.
- `each_row_reads_its_title_and_the_hint_is_static_text`: the four cells' labels the titles, traits `.button`, the first
  `.selected`; the hint cell's label `Keep typing a date`, value `Nov 20 · Fri · 3pm`, traits `.staticText` only.
- `the_line_offers_each_date_as_an_action` (R18): the line's custom actions begin `Thu, Nov 26`, `Fri, Nov 27`,
  `Sat, Nov 28`, `Sun, Nov 29`, then the line's own; performing `Sat, Nov 28` makes a chip of `2026-11-28`; on the hint
  the list adds none.
- `the_actions_are_made_once_per_rows` (Ruling 15): two reads of `accessibilityCustomActions` with the same rows give
  identical objects (`===`); after `t` typed (other rows) new ones; the same for `/`.
- `the_line_keeps_voiceover_s_focus`: no `.screenChanged` or `.layoutChanged` posted with the host or its list.
- `at_regular_width_the_rows_carry_their_badge` (Ruling 5): a 1024×768 window with a regular horizontal size class:
  `@`: `secondary` `Today`, `Tomorrow`, `in 2 days`, `in 3 days`, each cell's `accessibilityValue` the same; `@tomorrow
  3pm`: `3:00 PM`; the window made 390 wide again: `secondary` nil after the next read.
- `at_the_accessibility_sizes_the_date_rows_are_whole`: `.accessibilityExtraExtraExtraLarge`, 390×844: the panel 350
  wide; each drawn cell's title label not truncated (its `intrinsicContentSize` height within its cell); the panel at
  least 2.5 rows where the room allows.

- [ ] **Step 1:** The tests. The hosted command fails. **Commit** `test(native): the date list for VoiceOver, the text
  sizes and a wide window (red)`.
- [ ] **Step 2:** The code. `DateListAccessTests`, `CaretListAccessTests`, all `DaythreadEditorTests` (counts quoted),
  the Catalyst build. **Commit** `feat(native): the date list for VoiceOver, the text sizes and a wide window`.

### Task 8: The cost: M4, M10, the count rule, M1 turn about (exempt)

**Exempt** (measurements): each new bar shown to fail once with its limit turned to 0.001 ms (not committed).

**Files:** `Tests/DaythreadEditorTests/DateListCostTests.swift` (on request, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`);
nothing else.

- **M10** (`the_at_check_costs_under_a_tenth_of_a_millisecond`): the 300-line page, the caret in line 150; the median of
  100 calls of `dateListOpening(in:after:)` with a `TypedRead` of `x`, of 100 with one of `@`, and of 100 with a read
  of `明天` that ends a composition (the reopening's match); bar 0.1 ms each. Asserts the line measured holds line 150's
  words.
- **M4** (`a_keystroke_with_the_date_list_open_is_within_a_frame`, Correction 8): the 300-line page; `@` open; 50
  keystrokes, each a query of `dates/reading.json` (read from the shared file, the first 50 in order) put in place of the
  last (`replace` of the query by the case's, as one change) and the list laid out; the median, bar 8.33 ms; beside it
  the same 50 changes in a line with no `@`, printed. Asserts `dateList` was open through the first (or closed by the
  case's `mayRead` false, counted) and nil through the second, and `measuringListsBuilt` unchanged through both (Ruling 7).
- **The count rule** (Task 4's `a_keystroke_with_the_lists_closed_reads_no_date` and `typing_dates_measures_no_row_twice`)
  quoted.
- **M1, turn about** (Global Constraints' procedure): main at Task 1's merge in a detached worktree with its own derived
  data (free disk checked first), the head; the three typing tests; nine pairs over three sittings at least. Per test:
  the mean of head minus main, its standard error, the signs, every median beside its bar. **Expected:** within noise;
  the suspects on a miss are the second comparison of the inserted words (`@` and `＠`) and `listTakesKeys`' order.

- [ ] **Step 1:** The bars shown to bite; M10, M4; the turn about. Every number under "Cost, measured, Task 8". The main
  worktree and its derived data removed.
- [ ] **Step 2: Commit** `test(native): the cost of the date list`.

### Task 9: On the simulator against 3751: the looks, the whole run in its five runs, the record (exempt)

**Exempt** (Global Constraints): green at once; the looks test seen to fail once against the rule it pins made dead (not
committed), recorded.

**Files:** `native/UITests/ChipsUITests.swift` (`testTheDateListLooks`, on request,
`TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`), `tests/evidence/native-phase-1f3b/` (screenshots), `docs/plan/native-parity.md`
(`:67`: made in 1f.3b, with what differs: the badge by width, the hint row as the system's disabled cell, the line's undo
emptied after a chip), `docs/design/native-phase-1.md` (§19.5, §19.6, §19.9, §19.10, §19.11: an "As built (1f.3b)" note
beside each sentence a Correction overrules, naming it; no original sentence rewritten), `native/README.md` (the parts'
measured times).

**Looks** (real screen, iPhone 17, default and largest size by launch argument, light and dark by
`XCUIDevice.shared.appearance` put back to `.light` in a synchronous teardown; iPad and the Mac not shown; each
screenshot described plainly; on 3751, the seed put back): the four days below an `@` in a new line after `Review the
notes` (the highlight on the first); one row for `@tomorrow 3pm`; the hint for `@Nov`; the panel above an `@` typed in a
line just over the keyboard; the chip just made, the caret after it. **Asserts** the rows it photographs (titles; no
badge) and, in each, that the panel's frame is inside the window, at least 10 pt clear of the keyboard and of the `@`'s
line. Shown to bite with the flip above made dead (not committed): the panel near the keyboard is cut to under a row or
runs under it.

- [ ] **Step 1:** The looks; screenshots under `tests/evidence/native-phase-1f3b/` (seeded data only).
- [ ] **Step 2:** The whole run (Global Constraints): all `DaythreadEditorTests`, the app's unit tests, `--part a`,
  `--part b`, the cost suites, each its own taking of the lock and watchdog; each one's time and counts. If the parts
  differ by more than ten minutes, the lists are rebalanced (one commit) and the moved classes run again in their new
  part.
- [ ] **Step 3:** The docs. **Commit** `docs(native): slice 1f.3b seen on the simulator`; `Status` updated.

### Task 10: On his data

Rulings a person would notice, each his to overrule:
- **Ruling 1**: `@` opens in a to-do's words too, and after a chip; never in `brian@home` or `5%@`.
- **Ruling 2**: `@brian` closes the list at once and keeps the words; a tap inside the query keeps it.
- **Rulings 3 and 4, Correction 7**: while pinyin is composing the list shows `Keep typing a date` alone; `@明天`
  committed whole opens it; Return on `Keep typing a date` splits the line as if no list were open.
- **Correction 10**: no right label on the phone, nor on an iPad in portrait; from 900 pt wide `Today`, `3:00 PM`.
- **Ruling 8, D97**: after a chip is made, Undo does not bring `@tomorrow` back (the web's does); typing after it undoes.
- **Ruling 12**: `@下周一` reads nothing.
- **Correction 6**: a page with no date reads against the account's day.

Hand checks, each one line:
- On his iPhone: `@fri 3pm` and Return in a line with words; `@tomorrow` tapped at the bottom of a long page (the panel
  above the `@`); `@` in a to-do; in landscape; at the largest text size; a scroll with it open.
- Pinyin: `@明天 3pm` (§19.12), `@12月25日`, `@下周一`, `＠` typed full-width, a tap on a row while composing.
- English: `@fri` (§19.12), `@Nov 20`, `@11/20`, `@brian` stays text.
- The chip made syncs: open the web on the same day; the chip is there with its time, and the day's events show it.
- VoiceOver: `4 choices` heard; the line's actions `Thu, Nov 26` …; a double-tap on a row makes the chip.
- On an iPad: the panel at the `@` (no badge in portrait, badges from 900 wide), ↑ ↓ Return Escape on a hardware
  keyboard, the floating keyboard.
- On the Mac: the panel, the badges, the keys, a click on a row.

## Order and independence

- **Task 1** first, alone, its own pull request; merged before Task 2. No simulator (`npm`, the Core's `swift test`, the
  dev server on 3761 for Step 1 and Step 6; about 30 minutes).
- **Task 2** on main after Task 1's merge (the controller gives the commit). No simulator. The draft pull request of the
  second branch opened at its first `feat`.
- **Task 3** on Task 2's `feat` commit (`DateList` reads `DateReading`). No simulator.
- **Task 4** on Task 3's `feat` commit. The simulator: the probe (10), the editor suites (about 5 for all, watchdog 25),
  the Catalyst build (10).
- **Task 5** on Task 4's `feat` commit. The simulator: the probe (15), the editor suites (5), the Catalyst build (10), one
  `ChipsUITests` run (about 10).
- **Task 6** on Task 5's `feat` commit. The simulator: the editor suites (5), the Catalyst build (10), one `ChipsUITests`
  run (10).
- **Task 7** on Task 6's `feat` commit. The simulator: the editor suites (5), the Catalyst build (10).
- **Task 8** after 7: three sittings, each one taking of the lock with nothing else running (about 90 minutes in all).
- **Task 9** after 8: the looks (about 30 minutes) and the whole run in its five runs (about 90 minutes); never across
  00:00 to 01:00.
- **Task 10** is his, after the pull request merges.
- **Side by side:** Tasks 2 and 3 (Core only) may run beside another slice's editor work; Task 7's `CaretList` changes
  and Task 4's touch the same file, so they never run side by side. Nothing of this slice runs beside 1f.4 (the
  formatting bar), which edits `LineTextView` and the key routing.

## Not in 1f.3b, one line each

- The formatting bar, Aa and `+` (1f.4).
- `[[` and page references (a later slice); the `@` list's host and key routing are their hooks.
- Anything a chip's tap does beyond 1f.3a's (opening its day).
- A chip's date or time changed after it is made (the web's chip menu); a chip on Tasks and Calendar rows (D95).
- One undo step back from a chip to `@tomorrow` (D97: the line's undo is emptied).
- `@` on the web's button editor (`button-editor.tsx:290`), which the app does not edit.

## Carried to later slices

From 1f.2's and 1f.3a's lists, those this slice's tasks do not touch, carried on unchanged:
- The keyboard-up case of a row's move from a pill is covered by measurement only.
- `heldForLift` has no sheet check (1f.1's).
- The four per-seed restore helpers (lines, repeats, calendar, chips) fold into one (this slice adds none: its UI tests
  use `ChipsUITests`' own).
- `testPressingAPillMovesItsLine`'s first "moved" check is weak.
- `a_chip_opens_its_day` checks the heading's value, not the drawn title; `a_tap_while_he_composes_keeps_his_words`
  does not prove the save before the day changes; `sheetComing` is untested (1f.3a's chip tap, not touched here).
- Undo of a chip's deletion does not bring the chip back (the re-inserted attachment character is cleaned); this slice
  empties the line's undo after a chip is made and does not touch deletion.
- 1f.2's Task 5 minors: "another page shown or edited" closes by two paths, neither pinned alone; with a list open,
  `text == syncedText` builds the line's String once per selection report; no test pins `commitComposition`'s
  `lastRead` clear; the undo and redo tests wait a fixed 0.2 s. Task 6's: a fixed 0.5 s wait before an absence check; no
  screen test of its Ruling 4. Task 7's: the UI test's closing check duplicated; no hosted test that keys in another
  row's line stay that line's; `LineInput` re-checks `slashListIsShown`.
- `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it`'s CI flake (Global Constraints).
- 1f.3a's "No action (recorded)" and "Not this slice's" lists stand as written there.

Taken into this slice: 1f.3a's `pickerLabel` across years and `23:59` / `12:30` web tests (Task 1); the chip read back
with no time and with an empty event id (Task 3); 1f.2's panel above the tint and the drop line (Task 4), the display
scale in the measured key (Task 4), the measured store's cap (Task 4), a hosted tap after a commit that closed the list
(Task 5), `listTakesKeys`' order (Task 6), the custom actions made once per rows (Task 7); the `DraftUITests.swift:400`
/ `:1167` ordering, if either flakes (Global Constraints, standing).

## Cost, measured

### Task 4, the count rule

`DateListOpenTests.a_keystroke_with_the_lists_closed_reads_no_date` (hosted, iPhone 17 on iOS 26.5, `.large`, 390
wide): 20 characters ` and then, and then ` typed at the end of `Call` on a fresh screen: `caretList` nil (no host
made), `dateReadRuns` 0, `caretListPlacements` 0. Then `@` typed (the list opened: one `DateList.items` run, its
rows applied and placed) and closed with `closeDateList()`; 20 more characters: `dateReadRuns`, `CaretList.applies`
and `caretListPlacements` each unchanged (difference 0), `dateList` nil. `typing_dates_measures_no_row_twice`: after
`@` and `1/` (the hint), nine readings `1/1` to `1/9` (`Fri, Jan 1, 2027` to `Sat, Jan 9, 2027`, each a new title),
each typed and deleted: replaced in fix round 1 (P18): `@1/1`, then `0` (`Sun, Jan 10, 2027`: one measure, one
more height kept), deleted back to `Fri, Jan 1, 2027` (no measure), `2` (one more), deleted (none): two measures for
two new rows, none for a row shown again. `the_measured_heights_are_capped`: 276 rows measured one by one, the store
reaches 256 and never passes it; a row measured before the forgetting is measured again once.
`the_display_scale_is_in_the_measured_key`: a scale changed from 3 to 2 with the list open builds exactly one
measuring list (the rows and the unit row together, below), and no more after a later wait.

The cost by pairs (P19; uncommitted probe, hosted, iPhone 17 on iOS 26.5, one run, turn about; times from the
keystroke to the page laid out; load averages 39.10 30.29 25.91 at the run's end, from the user's own apps):

| Pair | Pairs | New, median | Measured, median | Difference, median of pairs | Lists built (new turns) |
|---|---|---|---|---|---|
| A date typed not yet measured / measured (390 wide, `1/2`…`3/9` against `1/1`…`3/1`) | 24 | 5.688 ms | 4.548 ms | **1.435 ms** | 0 (24 measures) |
| `@` opening four unmeasured days / four measured (1024 wide, badges) | 21 | 9.867 ms | 5.493 ms | **3.738 ms** | 21 (21 measures) |

The aim (2 ms or less) is met for a typed date; it is **not met** for the `@` that opens four days not yet measured
(3.74 ms): that opening builds the measuring list, dropped when the last list was hidden. For the controller and
Task 8. Counts of work, not times; the bars are Task 8's.

### Task 8, M4, M10, M1 turn about

`DateListCostTests` (on request, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`; hosted, iPhone 17 on iOS 26.5, `.large`, Debug;
today `2026-11-26` on the controller, the 300-line page that day's page, the caret in line 150). Load averages
(`sysctl -n vm.loadavg`, 1, 5 and 15 minutes) before and after each run; the load is the user's own apps, 2026-12-11.

**M10, the check with the lists closed** (`dateListOpening(in:after:)`, 100 calls each; bar 0.1 ms each): **met.**

| Run | Load before → after | `x` | `@` (opens at 9) | `明天` ending a composition (reopens at 9) |
|---|---|---|---|---|
| 1 | 10.75 13.36 21.28 → 40.50 27.97 26.33 | 0.0001 ms | 0.0008 ms | 0.0010 ms |
| 2 (with `SlashCostTests`) | 56.05 57.12 41.16 → 30.99 50.63 40.32 | 0.0002 ms | 0.0008 ms | 0.0010 ms |

**M4, a keystroke with the `@` list open** (the first 50 queries of `dates/reading.json` in order, each put in place
of the query before it as one `replace`, to the page's list laid out; bar 8.33 ms on the first pass's median):
**undetermined: missed in most runs, with a run-to-run swing larger than the bar** (see the probe below). Seven cases close the list (`words-after-a-date`,
`a-leading-space`, `no-thirteen-pm`, `sunny`, `mayor`, `xia-zhou-yi`, `full-width-digits`; asserted equal to the
cases' `mayRead`), and the `@` is typed again untimed after each. The control is the same 50 changes after
`Line 150 ` (no `@`), emptied where the list closed. "Paired" is the median of first-pass minus control keystroke by
keystroke (same change, same index); the passes run one after the other in the same run, not interleaved (a second
line would take the keyboard and close the list).

| Run | Load before → after | First pass (bar 8.33) | Again, all measured | Control, no `@` | Paired | Medians' difference |
|---|---|---|---|---|---|---|
| 1 (whole suite) | 10.75 13.36 21.28 → 40.50 27.97 26.33 | **8.4004** (min 2.73, max 23.49) | 5.0025 | 3.8656 | 4.9982 | 4.5348 |
| 2 (M4 alone) | 31.52 26.74 25.93 → 96.54 43.11 31.91 | **13.8437** (max 84.97) | 8.1366 | 2.4392 | 11.4413 | 11.4045 |
| 3 (M4 alone) | 96.54 43.11 31.91 → 105.31 53.25 36.20 | **10.2805** (max 110.41) | 12.9383 | 4.0030 | 6.7345 | 6.2775 |
| 4 (M4 alone) | 105.31 53.25 36.20 → 98.61 60.14 39.69 | **9.3611** (max 41.17) | 13.3006 | 9.7805 | -1.3633 | -0.4193 |
| 5 (the bite run, M4 bar at 0.001) | 72.30 56.63 38.91 → 69.17 58.26 40.34 | 7.4288 (max 19.94) | n/a | n/a | -0.7601 | -0.9072 |
| 6 (with `SlashCostTests`) | 56.05 57.12 41.16 → 30.99 50.63 40.32 | **9.8322** (max 35.31) | 15.7144 | 8.3943 | 2.0115 | 1.4379 |

The bar is committed as the brief sets it (8.33 ms); not loosened, not retried to pass. The medians move by more than
the bar between runs (the control alone ran from 2.44 to 9.78 ms), and the second pass, which measures nothing, read
above the first in five runs of nine.

The counts, identical in all six runs (asserted): the first pass ran 7 measures for exactly the 7 keystrokes that
showed a row not yet measured, and built 3 measuring lists, exactly the first new row after a close (the close drops the
kept list, `hideCaretList`; the opening and the untimed priming built and kept the first); 50 `DateList.items` runs.
The second pass: 0 measures, 0 lists built. The control: 0 measures, 0 lists built, 0 date reads, no list open.

**The first `@` of a page** (21 pairs on fresh screens of the 300 lines, order alternating, the first pair dropped;
not yet measured: `forgetMeasuredHeights()` first; no bar): each not-yet-measured `@` built 1 list and ran 1 measure,
each measured one 0 and 0 (asserted).

| Run | Width | Not yet measured | Measured | Difference, median of pairs |
|---|---|---|---|---|
| 1 (load as above) | 390 | 12.5301 ms | 9.0620 ms | 3.9006 ms |
| 1 | 1024 (badges) | 14.0850 ms | 9.8239 ms | 4.3356 ms |
| 6 | 390 | 10.0695 ms | 6.6043 ms | 2.9015 ms |
| 6 | 1024 (badges) | 10.2355 ms | 6.7304 ms | 3.4939 ms |

Task 4 measured 3.74 ms (1024 wide); these agree. The first opening pays one list build, as the first `/` does.

**Each bar shown to bite** (uncommitted, the file put back byte for byte afterwards): with M10's three limits and M4's
at 0.001 ms (load 72.30 → 69.17): `DateListCostTests.swift:127: Expectation failed: median(mingtianRuns.times) <
0.001` and `:270: Expectation failed: median(first.times) < 0.001`; the `x` (0.0001) and `@` (0.0008) medians are
under 0.001, so those two were turned to 0 (load 59.69 → 64.68): `:125: Expectation failed: median(xRuns.times) < 0`,
`:126: Expectation failed: median(atRuns.times) < 0`.

**`SlashCostTests` with the gate, same run as row 6 above: passed** (M10 `x` 0.0000, `/` 0.0007 ms; M2 9.3082 ms,
bar 16; M3 open 5.6610 ms, bar 8.33, closed 2.8800; scroll difference -0.4038 ms, bar 1). The run ended
`Test run with 7 tests in 3 suites failed … with 1 issue`: M4's bar only.

**The count rule** (Task 4's, in the whole editor run below): `a_keystroke_with_the_lists_closed_reads_no_date()
passed`, `typing_dates_measures_no_row_twice() passed`, `the_measured_heights_are_capped() passed`.

**All of `DaythreadEditorTests`, no gate** (load 30.99 50.63 40.32 → 11.11 28.03 33.39): `Test run with 696 tests in
50 suites passed after 277.663 seconds with 1 known issue` (`PillTests`' known issue, before this task too);
`** TEST SUCCEEDED **`. Before: 693 tests in 49 suites; the 3 tests and 1 suite added are `DateListCostTests`, skipped
("only when asked") and counted as `SlashCostTests`' are.

**M1, turn about** (`TypingFeelTests`, the three typing tests, ms per keystroke to the list laid out; main `546ea952`
in a detached worktree in the scratch folder with its own derived data, the head `189ad640` plus this task's test
file; each built once, then three sittings of three pairs, main then head, each sitting one taking of the lock; every
run `TEST EXECUTE SUCCEEDED`, each log naming only its own worktree; no restart):

| Test (bar) | Pairs | Mean head − main | SE | Signs + / − | Miss rule (> 0.1 AND > 2 SE) |
|---|---|---|---|---|---|
| 300 lines, line 150 (10.56) | 9 | +0.042 ms | 0.014 | 8 / 1 | no (0.042 ≤ 0.1) |
| 10 lines, line 5 (4.0065) | 9 | +0.020 ms | 0.010 | 7 / 2 | no |
| 300 lines with a chip (none) | 9 | +0.069 ms | 0.038 | 6 / 3 | no |

| Sitting-pair | 300 main / head | 10 main / head | chip main / head | Load before main → after head |
|---|---|---|---|---|
| s1-p1 | 8.130 / 8.180 | 3.659 / 3.619 | 8.789 / 8.902 | 19.13 26.07 32.05 → 54.30 37.02 35.41 |
| s1-p2 | 8.146 / 8.156 | 3.601 / 3.628 | 8.437 / 8.625 | 54.30 37.02 35.41 → 17.07 32.40 34.29 |
| s1-p3 | 8.188 / 8.233 | 3.559 / 3.623 | 8.593 / 8.505 | 17.07 32.40 34.29 → 14.48 27.46 32.14 |
| s2-p1 | 8.134 / 8.205 | 3.707 / 3.729 | 8.478 / 8.454 | 14.48 27.46 32.14 → 10.63 23.98 30.07 |
| s2-p2 | 8.233 / 8.256 | 3.638 / 3.634 | 8.465 / 8.640 | 10.63 23.98 30.07 → 13.75 24.46 29.37 |
| s2-p3 | 8.225 / 8.256 | 3.602 / 3.616 | 8.520 / 8.530 | 13.75 24.46 29.37 → 12.41 23.27 28.15 |
| s3-p1 | 8.166 / 8.128 | 3.588 / 3.615 | 8.411 / 8.366 | 12.41 23.27 28.15 → 40.09 26.99 28.45 |
| s3-p2 | 8.109 / 8.199 | 3.582 / 3.603 | 8.388 / 8.624 | 40.09 26.99 28.45 → 13.01 23.23 26.79 |
| s3-p3 | 8.144 / 8.240 | 3.598 / 3.646 | 8.587 / 8.639 | 13.01 23.23 26.79 → 13.31 22.10 25.72 |

Every median is under its bar. Within noise by the plan's rule; the 300-line mean (+0.042, 3 SE, 8 of 9 positive) is
a small consistent difference below the rule's 0.1 ms floor. The main worktree and its derived data were removed
(`git worktree remove`) once these were recorded.

**The quieter round (the controller's, 2026-12-11 12:48 to 12:52 MST; nothing else of ours running).** Three runs of
`DateListCostTests` back to back, then the new turn about twice.

| Run | Load before → after | M4 first pass (bar 8.33) | Again, all measured | Control | Paired | Medians' difference |
|---|---|---|---|---|---|---|
| Q1 | 5.05 15.11 22.27 → 26.02 20.18 23.72 | 6.4625 (max 21.03), met | 11.6858 | 5.4493 | 0.3593 | 1.0132 |
| Q2 | 26.02 20.18 23.72 → 29.48 22.67 24.50 | 6.0607 (max 32.20), met | 9.4338 | 7.2376 | 0.2908 | -1.1769 |
| Q3 | 29.48 22.67 24.50 → 29.53 25.60 25.57 | **13.2166** (max 97.61), missed | 9.6490 | 2.7264 | 9.0475 | 10.4902 |

The counts in all three are as before (7 measures for 7 new rows, 3 lists built, 50 date reads; the second pass and
the control 0). M10 in the same runs: `x` 0.0002 / 0.0001 / 0.0002, `@` 0.0020 / 0.0008 / 0.0020, `明天` 0.0010 /
0.0010 / 0.0026 ms, all met. The first `@`, not yet measured against measured, median of pairs: 390 wide 2.78 /
2.73 / 2.74 ms, 1024 wide 3.32 / 3.48 / 3.35 ms.

**A date keystroke beside a slash keystroke**
(`a_date_keystroke_beside_a_slash_keystroke_is_printed`, no bar): the 300-line page, line 150, turn about in one run.
Each pair is a date keystroke (the open `@` list's query `1/1` replaced by `1/2`, or the reverse, one date row
becoming another) and then a slash keystroke (the open `/` list's filter `` replaced by `h`, or the reverse, nine rows
becoming five or five nine). Each list is opened untimed before its keystroke, and each keystroke is timed to the
page's list laid out. 26 pairs, the first dropped. Every row was measured first. Asserted: each list was open and its
rows changed on every timed keystroke, and `measuresRun` was unchanged (0 measures in both runs).

| Run | Load before → after | Date, median | Slash, median | Date minus slash, median of pairs |
|---|---|---|---|---|
| D1 | 24.53 24.69 25.25 → 44.47 28.97 26.75 | 5.5103 ms | 13.0025 ms | -4.3459 ms |
| D2 | 44.47 28.97 26.75 → 55.82 32.57 28.09 | 8.3233 ms | 11.9465 ms | -3.7414 ms |

M4 is undetermined: it was missed in most runs (6 of 10 with the bar at 8.33), and its first pass swung by about
twice between runs at the same load (Q1 6.46, Q3 13.22 ms, loads 26 and 30). One keystroke of 97.6 ms cannot move a
median of 50, so in Q3 the whole first pass was slow. In this setup a date keystroke was no costlier than a slash
keystroke that changes its rows. This is not a matched control: the date keystroke changes one row for one, the slash
keystroke nine rows for five, and each comes right after its list was opened. Why the slash keystroke read 12 to 13
ms in D1 and D2, against M3's 5.66 ms with the list kept open, was not measured.

**Fix round 1: what drifts (an uncommitted probe; product source put back byte for byte, `shasum` checked).** The
probe timed one keystroke's stages with temporary timers in the product code. The timers wrapped: the line's own work
(`read` and the cell's `lineTextDidChange`), `DateList.items`, the list's apply (`CaretList.show`), `rowsHeight`, and
the placement. It ran 150 keystrokes in line 150 of the 300-line page, the query alternating `1/1` and `1/2` (both
measured first, so no measure ran; asserted), each to the page's list laid out. The same was run with five
variations, each on its own screen: the same changes with no `@` (control); the undo stack emptied before every
keystroke; a fresh line per window of 50; a fresh screen per window; a line 214 characters long. The probe ran twice,
back to back, each its own taking of the lock (no other builder's run came between): P1 load 10.28 14.06 20.21 →
45.88 22.31 22.88, P2 45.88 22.31 22.88 → 68.77 29.97 25.65. Medians in ms for keystrokes 1 to 50, 51 to 100 and 101
to 150. Placement excludes `rowsHeight`. "Text" is the change minus the timed stages. "Layout" is the page's
`layoutIfNeeded` after the change; no placement ran inside it.

| Variant, run | Whole | Line's own | `DateList.items` | Apply | `rowsHeight` | Placement | Text | Layout |
|---|---|---|---|---|---|---|---|---|
| Plain, P1 | 8.05 / 5.45 / 6.22 | 2.79 / 1.91 / 1.68 | 0.08 / 0.04 / 0.04 | 2.33 / 1.37 / 1.46 | 0.02 / 0.01 / 0.01 | 0.47 / 0.23 / 0.25 | 0.57 / 0.34 / 0.35 | 2.27 / 1.15 / 1.23 |
| Plain, P2 | 5.87 / 4.55 / 5.84 | 1.77 / 1.48 / 1.96 | 0.04 / 0.04 / 0.04 | 1.31 / 1.12 / 1.24 | 0.01 / 0.01 / 0.01 | 0.22 / 0.20 / 0.20 | 0.36 / 0.31 / 0.34 | 1.20 / 1.12 / 1.28 |
| No `@`, P1 | 3.74 / 4.86 / 4.85 | 1.61 / 2.12 / 2.14 | – | – | – | – | 0.40 / 0.66 / 0.70 | 1.23 / 1.93 / 2.05 |
| No `@`, P2 | 6.78 / 3.40 / 2.40 | 3.14 / 1.63 / 1.24 | – | – | – | – | 0.83 / 0.37 / 0.30 | 2.57 / 1.13 / 0.88 |
| Undo emptied, P1 | 8.48 / 6.52 / 7.51 | 2.75 / 2.03 / 2.32 | 0.05 / 0.04 / 0.05 | 2.18 / 1.87 / 2.27 | 0.02 / 0.01 / 0.02 | 0.42 / 0.30 / 0.29 | 0.57 / 0.47 / 0.46 | 2.60 / 1.70 / 1.77 |
| Undo emptied, P2 | 6.44 / 3.52 / 3.45 | 2.11 / 1.27 / 1.27 | 0.04 / 0.04 / 0.03 | 1.35 / 0.87 / 0.85 | 0.01 / 0.01 / 0.01 | 0.22 / 0.15 / 0.15 | 0.34 / 0.25 / 0.24 | 1.20 / 0.93 / 0.92 |
| Fresh line a window, P1 | 5.95 / 4.64 / 4.79 | 1.72 / 1.51 / 1.51 | 0.05 / 0.04 / 0.04 | 1.44 / 1.10 / 1.10 | 0.01 / 0.01 / 0.01 | 0.25 / 0.18 / 0.17 | 0.42 / 0.30 / 0.29 | 1.51 / 1.07 / 1.13 |
| Fresh line a window, P2 | 5.66 / 2.83 / 2.86 | 1.91 / 1.10 / 1.12 | 0.04 / 0.02 / 0.02 | 1.41 / 0.62 / 0.63 | 0.01 / 0.00 / 0.00 | 0.19 / 0.13 / 0.13 | 0.29 / 0.19 / 0.20 | 1.26 / 0.75 / 0.77 |
| Fresh screen a window, P1 | 4.64 / 4.82 / 4.51 | 1.43 / 1.51 / 1.43 | 0.04 / 0.04 / 0.04 | 1.09 / 1.11 / 1.09 | 0.01 / 0.01 / 0.01 | 0.18 / 0.17 / 0.17 | 0.29 / 0.29 / 0.29 | 1.12 / 1.11 / 1.13 |
| Fresh screen a window, P2 | 3.30 / 2.89 / 2.89 | 1.19 / 1.12 / 1.13 | 0.03 / 0.03 / 0.03 | 0.76 / 0.64 / 0.63 | 0.01 / 0.00 / 0.00 | 0.14 / 0.13 / 0.13 | 0.22 / 0.20 / 0.20 | 0.86 / 0.77 / 0.78 |
| Line of 214, P1 | 5.52 / 5.30 / 8.04 | 1.57 / 1.62 / 2.50 | 0.04 / 0.04 / 0.05 | 1.08 / 1.07 / 2.10 | 0.01 / 0.01 / 0.01 | 0.24 / 0.22 / 0.30 | 0.38 / 0.38 / 0.50 | 1.54 / 1.54 / 1.99 |
| Line of 214, P2 | 3.50 / 3.55 / 3.61 | 1.28 / 1.28 / 1.31 | 0.02 / 0.02 / 0.03 | 0.61 / 0.62 / 0.63 | 0.00 / 0.00 / 0.00 | 0.17 / 0.17 / 0.17 | 0.27 / 0.27 / 0.28 | 1.11 / 1.12 / 1.14 |

At every window's end the line's text storage held one attribute run and the same length (13, 12 with no `@`, 214).
No accumulating drift is shown. No variant rises from its first 50 keystrokes to its last 50 by more than the
run-to-run noise in both runs. Only the line of 214 rose in both: by 2.5 ms in P1, as the load climbed from 10 to 46,
and by 0.1 ms in P2. Its line's own work, apply and layout rose with it. A cost that grows with a line's length is
therefore not ruled out by this probe, only not shown. Where a window is slower, every stage is slower by a like
factor, the line's own work and the control's included. In one example, plain P1 window 1 against fresh screen P2
window 3, the factor is between 2.5 and 3.7 times: the line's own work 2.79 against 1.13 (2.5 times), the apply 2.33
against 0.63 (3.7 times), the layout 2.27 against 0.78 (2.9 times). The slowdowns follow the run and the moment. They
do not follow the number of replacements, the undo stack, or the screen. The slowest runs came as the load climbed
(P1 10 → 46, P2 46 → 69). In the date list's own path, `DateList.items` is 0.02 to 0.08 ms, `rowsHeight` at most
0.02 ms, and placement 0.13 to 0.47. The apply is the
largest at 0.6 to 2.3 ms, and it does not grow. The test is therefore not changed for fairness: nothing it does
accumulates in a way a person's typing would not. The swing between M4's runs is the machine's, which the test cannot
separate from the date list. What is shown is that the date list's part of a keystroke (`DateList.items`, apply,
`rowsHeight`, placement) was 0.8 to 2.9 ms in these windows, against a whole keystroke of 2.8 to 8.5 ms.

After the fix round's test changes, one gated run of `DateListCostTests` (load 24.68 29.96 26.58 → 37.69 34.12 28.47)
passed: M4 first pass 5.4452 ms (max 14.04), again 4.3345, control 5.1564, paired 1.0391; M10 0.0001 / 0.0018 /
0.0010 ms; date beside slash 3.4274 against 5.9463 ms, median of pairs -2.1472 ms; the first `@` 2.64 ms (390 wide)
and 3.39 ms (1024 wide).

## Decisions made while building

### Task 1

# Task 1, Step 1: what the web editor saves (measured by the controller, 2026-12-11)

A dev server from the integration checkout (f0ef6752) on 127.0.0.1:3761, sqlite, sign-in off, no model; today's page
(2026-12-11, a Friday) seeded with one line per shape through the server's own commands and one save; in the web
editor each `@` typed, then the query, then Return on the highlighted row; the page's stored lines read from
`GET /api/v1/workspace` after "Saved". Event ids replaced by `<uuid>` (each a lower-case v4 UUID). Measured at the
browser pane's desktop width (its 390-wide emulation dropped clicks and the End key; what is saved does not depend on
the width). Two lines (`m-rest`, `m-rest-space`) kept a marker letter (C, D) after the caret, so their tail joined it;
their list item was turned to a paragraph by a stray Backspace, which changes nothing of the content.

Before (seeded) -> what was typed -> after (saved):

- to-do `Pay ` -> `@sat` at its end
- `m-alone` empty -> `@tomorrow`
- `m-after-words` `Call mom ` -> `@tomorrow` at its end
- `m-before-space` ` then` -> `@fri` at its start
- `m-before-chip` a chip (e0, 2026-12-25) -> `@fri` at its start
- `m-time` empty -> `@tomorrow 3pm`
- `m-rest` `C` -> `@明天3pm` at its start
- `m-rest-space` `D` -> `@tomorrow 3` at its start
- `m-bold` `Call ` bold -> `@sat` at its end (typed bold)
- `m-bold-then-plain` `a ` bold, `x` plain -> `@sat` after `a ` (typed bold)
- `m-plain-then-italic` `a ` plain, `next` italic -> `@sat` after `a ` (typed plain)
- `m-link` a link over `Call  more` -> `@sat` after `Call ` (typed inside the link)

Saved, verbatim (id, type, content):

```
day:2026-12-11:h0      heading         [{"type":"text","text":"TODO","styles":{}}]
e0f0028a-47e8-4e7b-930 task            [{"type":"text","text":"Pay ","styles":{}},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" ","styles":{}}]
day:2026-12-11:h3      heading         [{"type":"text","text":"Notes","styles":{}}]
m-alone                bulletListItem  [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" ","styles":{}}]
m-after-words          bulletListItem  [{"type":"text","text":"Call mom ","styles":{}},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" ","styles":{}}]
m-before-space         bulletListItem  [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-11","time":""}},{"type":"text","text":" then","styles":{}}]
m-before-chip          bulletListItem  [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-11","time":""}},{"type":"text","text":" ","styles":{}},{"type":"dateMention","props":{"eventId":"e0","date":"2026-12-25","time":""}}]
m-time                 bulletListItem  [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":"15:00"}},{"type":"text","text":" ","styles":{}}]
m-rest                 paragraph       [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" 3pmC","styles":{}}]
m-rest-space           paragraph       [{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" 3D","styles":{}}]
m-bold                 bulletListItem  [{"type":"text","text":"Call ","styles":{"bold":true}},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" ","styles":{}}]
m-bold-then-plain      bulletListItem  [{"type":"text","text":"a ","styles":{"bold":true}},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" x","styles":{}}]
m-plain-then-italic    bulletListItem  [{"type":"text","text":"a ","styles":{}},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"text","text":" ","styles":{}},{"type":"text","text":"next","styles":{"italic":true}}]
m-link                 bulletListItem  [{"type":"link","href":"https://example.com","content":[{"type":"text","text":"Call ","styles":{}}]},{"type":"dateMention","props":{"eventId":"<uuid>","date":"2026-12-12","time":""}},{"type":"link","href":"https://example.com","content":[{"type":"text","text":" more","styles":{}}]}]
```

Every line agrees with the plan's `chips/made.json` table: the chip is `{"type":"dateMention","props":{"eventId",
"date","time"}}` in that key order with `time` `""` for none; the tail is a plain run (`styles` `{}`) that joins
plain words after it and never styled ones; no space is added when white space follows; a link around the `@` is split
into two links with the same `href`, the chip between them, and no space added before ` more`.

Built (the builder's notes):

- No row of the three tables disagreed with the web: `readDate` and `mayRead` give every row of `dates/reading.json`'s
  literal, the lifted `dateItems` every row of `lists/at.json`'s, and `withDateChip` every `after` and `caret` of
  `chips/made.json`'s (the `in-a-link` case is the measured `m-link` shape exactly). The script holds each table with
  one check that names every row that differs, not only the first.
- `page-editor.tsx`'s `dateItems` passes `pageDate` as `page.type === 'daily' && page.date ? page.date : null` (the old
  anchor's test), so one value serves the anchor and the titles' year. The old code read the year from
  `page.date ?? null`, which differs only for a day page whose `date` is `""`, a page the server never makes.
- `tests/date-chip.test.ts` already existed (the reading's own tests); the `chipTail` and `withDateChip` tests were added
  to it, not to a new file.
- The main checkout's `node_modules` (the one linked) has no `maplibre-gl`, so `npm run typecheck` there fails on
  `src/components/database-map.tsx` only, before and after this task. Run with the integration checkout's
  `node_modules` linked instead, it passes (exit 0, no output).

### Task 2

- `DateReading` is a port by hand over UTF-16 units, no `NSRegularExpression`. Each of the web's patterns that could
  backtrack into another match (`monthWord`'s `\b`, the `M/D[/Y]` day and year, the month word's day, ordinal and year,
  the 12-hour time's hour and minute, the 24-hour time's three hour forms) tries its alternatives in the order
  JavaScript's engine tries them; patterns with no backtracking that can change the match read maximal runs.
- Checked beyond the 56 shared cases by a differential run, not committed: 385,164 generated queries (random pieces,
  and dates followed by every shape of time, spaces, `a.m.` and tails) over six anchors, read by the web's
  `readDate`/`mayRead` under Node and by the port. Zero differences, except the one class below.
- The one deliberate difference: where the web writes a date that is no `yyyy-MM-dd`, the port reads nothing. The web's
  `iso` pads the year to two digits only and `Date.UTC` builds the years 100 to 9999 and beyond, so `Nov 2, 0123`
  (also reached by `Nov 20123`: day 2, year 0123) reads on the web as `123-11-02`, and `tomorrow` on 9999-12-31 as
  `10000-01-01`. No `LocalDate` holds either, so `real` keeps the years 1000 to 9999 and a shift past 9999 reads as
  nil (the web's years 0 to 99, which `Date.UTC` reads as 19xx, are already not real there). The differential run met
  4,429 such queries, all on the anchors 0100-01-01 and 9999-12-30 or with a written year under 1000; none is a case.
- `mayRead`'s `toLowerCase()` is `lowercased()`, as the brief says; every other fold is ASCII only.
- The red commit's `#require(entry["mayRead"]?.boolValue, …)` warned that a `Bool?` requirement is ambiguous; the feat
  commit writes it `as Bool?` (the test's meaning unchanged).
- Review round 1 (guard assertions, green at once; each confirmed against the web's `readDate`/`mayRead` under Node first,
  each shown to bite by a mutation not committed): `tomorrow\r\n3pm` (web: 2026-11-27, 15:00, used 13) fails at
  `crlf?.used == 13` when `used` counts Characters; `ſun` (web: nil, false) and `tueſ` (web: 2026-12-01, used 3, false)
  fail four expectations when the word match folds by `uppercased()`; `today` + U+212A (web: the anchor, used 5, false)
  fails `kelvin?.date` and `kelvin?.used` when `ends` folds by `lowercased()`; `2/29` from 2024-03-01 (web: 2028-02-29)
  fails when `nextMonthDay` tries three years ahead.

### Task 3

- `DateReading`'s implicit memberwise initialiser is internal, so the Core (`DateList`'s four days, `used` 0) and the
  tests (`@testable`) build a reading with it; `DateReading.swift` is unchanged.
- `insertToken` clamps and snaps its range exactly as `replace` does, then cuts with `InlineContent`'s own `split`
  (a straddled run or link becomes two with the same fields, as the web's `cut`). The words after the token join the
  first item after the range only when it is a run whose fields are `type`, `text` and an empty `styles` object (the
  web's `isPlain`; a run with no `styles` is not plain); the joined run is written as a fresh
  `{"type","text","styles":{}}` object, as the web writes it, not in the old run's key order.
- `makeDateChip` refuses (nil, unchanged) an empty range, one outside the words, or one not starting at `@` (U+0040)
  or `＠` (U+FF20); the check is `InlineContent.holdsAtQuery`, which `EditablePage.canMakeDateChip` also uses. The
  rest of the query is `query.slice(used)` in UTF-16 units and `next` the one unit after the range (a surrogate unit
  reads as nil, which is not white space either way). A range whose end cuts a surrogate pair is not refused: the
  editor never gives one, and `insertToken` snaps it outward as `replace` would.
- `DateChip.tail`'s white space is `JavaScriptSpace` (the web's `\s`), tested on the first scalar of `rest`.
- `DateList.items` reads in the web's order (composing, `mayRead`, the four days for `""`, `readDate`, the hint); the
  badge of a reading is `EventWords.rowTime`, whose nil is `All day`, the web's `reading.time ? rowTime(…) : 'All day'`.
- The brief's three page tests are a suite of their own, `DateChipPageTests`, in `DateChipCaseTests.swift` (the brief
  names no file for them). One test beyond the brief, `InsertTokenTests.a_full_width_at_makes_a_chip`, pins `＠`,
  which no shared case holds.
- The red commit's `#require(entry["range"]?.arrayValue?.compactMap(\.intValue))` did not compile once the code
  existed (the macro expands a key path passed to a `rethrows` call into a throwing closure); the feat commit reads the
  range without `#require` and requires its count instead. Its `#require(…boolValue)` is written `as Bool?`, as Task 2's.
- Shown to bite, not committed: with the plain-run check made always true, `every_made_case_writes_the_web_s_chip`
  failed (`space-before-styled-words`); put back, `git diff` showed only this task's lines.

### Task 4

- **Step 1, measured** (uncommitted probe, iPhone 17 simulator on iOS 26.5, both through a real `CaretList`'s
  `rowsHeight(width:)` and through a bare system list of the same configuration; the two agreed to the point):

  | Size | Width | `Wed, Sep 30, 2026` (sizing) | `Thu, Nov 26` | `Tue, Jan 5, 2027` | sizing + `365 days ago` | `Thu, Nov 26` + badge | `Tue, Jan 5, 2027` + badge | hint (subtitle, disabled) |
  |---|---|---|---|---|---|---|---|---|
  | `.large` | 280 | 52 | 52 | 52 | 74.67 | 52 | 52 | 68.33 |
  | `.large` | 360 | 52 | 52 | 52 | 52 | 52 | 52 | 68.33 |
  | `.accessibilityMedium` | 280 | 63.67 | 63.67 | 63.67 | 101.33 | 101.33 | 101.33 | 93.67 |
  | `.accessibilityMedium` | 360 | 63.67 | 63.67 | 63.67 | 101.33 | 101.33 | 101.33 | 93.67 |
  | `.accessibilityExtraExtraExtraLarge` | 280 | 155.33 | 155.33 | 155.33 | 284.67 | 284.67 | 284.67 | 272 |
  | `.accessibilityExtraExtraExtraLarge` | 360 | 155.33 | **93.33** | 155.33 | 222.67 | **160.67** | 222.67 | 272 |

  No date title is taller than the sizing row at any size measured, but it is not always equal: at the largest size,
  360 wide, a title without a year (`Thu, Nov 26`) fits one line (93.33) where the sizing row wraps (155.33); and at
  `.large`, 280 wide (the wide figures, 900 points and more), the sizing row with its badge wraps (74.67) where a
  real date row with a badge measured 52, so the four days took about 90 points of blank panel at the default size.
- **Why Ruling 7 fell (fix round 1).** The controller first ruled a sizing row per class (P16: the widest title of its
  kind, with or without a year, and the row's own badge with every digit written as the widest digit). Measured
  (uncommitted probes; title and badge both `.SFUI-Regular` read from the laid-out value cell, 17, 28 and 53 points):

  | Size | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | widest |
  |---|---|---|---|---|---|---|---|---|---|---|---|
  | `.large` | 10.276 | 7.454 | 9.828 | 10.227 | **10.509** | 10.077 | 10.393 | 9.247 | 10.426 | 10.393 | 4 |
  | AX-M | 17.363 | 12.797 | 16.229 | 16.953 | 17.309 | 16.762 | **17.664** | 15.695 | 17.172 | **17.664** | 6 = 9 |
  | AX5 | 32.452 | 23.809 | 30.304 | 31.676 | 32.349 | 31.313 | **33.021** | 29.295 | 32.090 | **33.021** | 6 = 9 |

  | Size | widest title, no year (of 2026 and 2027) | `Wed, Sep 30` | widest with a year | `Wed, Sep 30, 2026` |
  |---|---|---|---|---|
  | `.large` | `Wed, May 26` 99.86 | 97.92 | `Wed, May 20, 2026` 148.37 | 146.55 |
  | AX-M | `Wed, May 26` 158.21 | 154.44 | `Wed, May 20, 2026` 235.73 | 232.26 |
  | AX5 | `Wed, May 26` 294.92 | 287.77 | `Wed, May 20, 2026` 439.17 | 432.59 |

  No digit is widest at every size, and the named sizing titles are not the widest. Worse, one class's real rows lay
  out at two heights at `.large`, 280 wide: `Tue, Jan 5, 2027` + `45 days ago` 52, `Wed, May 20, 2026` + `45 days ago`
  74.67; `Tue, Jan 5, 2027` + `365 days ago` 52, `Mon, May 4, 2027` + `365 days ago` 74.67. No sizing row can equal
  them all. **P18 (the controller):** a date row is measured as itself, as a `/` row is, and the store is capped.
- **P18 as built.** `CaretList.Row.sizedAs` is gone, and with it `CaretList`'s import of the Core;
  `DateList.sizingTitle` and `DateList.sizingBadge` are removed from the Core (no test pinned either). The store is
  capped at `CaretList.measuredHeightsCap`, 256 (`remember`): when a batch would take it past the cap the whole store
  is forgotten first, and `rowsHeight` sums from the batch it just measured as well as the store (keeping the batch may
  have forgotten the rest). 256 is far above one size's `/` rows and the unit (ten) and a day's typed dates (a few
  dozen), and a dictionary that size costs nothing to keep or drop. The no-blank test's year row is the four days of
  a page dated 2024-12-30 with today 2027-09-28 (`Wed, Jan 1, 2025` + `1000 days ago`, 74.67 among rows of 52): a date
  read from the query shows its time as its badge (`All day`), so the brief's `45 days ago` beside a year cannot be
  reached. Shown failing on b850e142's single sizing row (a stub `measuredHeightsCap`, not committed): the four days
  `claimed 298.67, laid out 208.0`; the year row `claimed 74.67, laid out 52.0` (its badge `All day` there).
- **P19, the kept measuring list.** Measured on P18 as first built (a list built per measure; hosted, iPhone 17 on
  iOS 26.5, medians of 20 or more keystrokes, the machine's load from the user's own apps): a keystroke showing a
  date not yet measured against one showing a measured date, 7.6 / – (load about 20), 17.9 / 6.2 (40), 17.3 / 7.4
  (40 to 61), 17.1 / 7.7 (10 to 30), 8.2 / 3.6 (30 to 47), 17.3 / 21.4 ms (47 to 80); unreadable against an absolute
  bar, and most of the difference was building a list. So one measuring list is kept (`CaretList.MeasuringList`) for
  the traits and width it was built at (size, weight, size class, display scale: the measured key's `Traits`) and
  built anew when either differs; its rows are loaded afresh with `applySnapshotUsingReloadData` each measure, so no
  cell or height carries over. `measuringListsBuilt` still counts lists built; `measuresRun` counts measures, and
  `typing_dates_measures_no_row_twice` and `the_measured_heights_are_capped` pin measures. **Its life:** it is
  dropped when the list at the caret is hidden (`hideCaretList`) and by `forgetMeasuredHeights()`. Keeping it
  across a hide was measured once (the `@` opening four new days against four measured: difference median 6.09 ms
  at load 56, against 3.74 ms at load 39 when dropped): no gain readable under the load, so the plain rule holds.
  `the_kept_measuring_list_tells_the_truth` (`.large` and the largest accessibility size; `Numbered List`, `Thu, Nov
  26` with and without `Today`, `Wed, Jan 1, 2025` + `1000 days ago`, the hint; 280 wide): every row's height from
  the kept list, in order and in reverse, equals a list built for it alone and its height laid out in the shown
  panel. Green at once (a guard), and shown to bite: the kept list loaded only when built (later measures answer the
  first rows' heights) failed it at both sizes (`kept == fresh`, `keptReversed == fresh`) and the no-blank test's
  year row. No slash test's number changed: `SlashCostTests`' first `/` builds one list on a fresh screen either way.
- **The cap crossing (fix round 2):** `rowsHeight` reads the shown rows' stored heights before keeping a batch and
  keeps them with it (and the unit's), so a batch that forgets the store neither sums the panel's stored rows at the
  unit's height nor loses them (`a_panel_shown_across_the_cap_is_still_as_tall_as_its_rows`: on 2b901de6 claimed
  208.0 against 253.33 laid out, and the four measured again; green after).
- **Minor 3:** a reopening after a composition needs no list open (`slash == nil` on that branch only; the web's
  `menu.shown()`); a typed `@` still closes the `/` list. **Minor 4:** a read after a redraw runs `DateList.items`
  again though the query is the same, so a new today words the badges anew; no count assertion changed.
- **Ruling 11's `@a@b` case: the brief's expected `(2, b)` is not the web's.** The web's expression
  (`page-editor.tsx:1736`) finds no match in `@a@b` (run with node: `null`): the second `@` follows `a`, a word
  character, and the query after the first may hold no `@`. `AtTrigger.reopening` follows the web and Ruling 11's own
  expression; `AtTriggerTests` asserts nil for `@a@b` and `x @a@b`, and `(3, b)` for `@a @b` (also checked with
  node). For the controller to confirm.
- `dateListOpening`'s gates: `dateList == nil`, the inserted words (`@`, `＠`, or a read that ends a composition),
  the Bool flags and the line's state (as `slashOpening`'s), then `AtTrigger.trigger`, then `AtTrigger.reopening`
  only on a read that ends a composition. The reopening's scan runs after the Bool flags, not before them (the Global
  Constraints' order puts it beside the words' check): the same answer, and the cheaper gates first.
- `lineTextDidChange` runs, in order: the `/` list's read if it is open, else its opening (`openSlashIfTyped`, gated
  on `dateList == nil`); then the `@` list's read if it is open; then the `@` opening; and consumes the read once at
  the end unless still marking (1f.2's behaviour for `/` unchanged; the `/`
  list's read was cleared up front before, which would have kept a pinyin `@` from opening the date list while the
  `/` list was open). **A `/` typed while the `@` list is open does not open the `/` list** (`@11/20` is a date on
  its way): `openSlashIfTyped` is gated on `dateList == nil` (Ruling 10's "never both", the `@` list keeping its query).
  Typing `@` with the `/` list open opens the date list and closes the `/` list (`opening_one_list_closes_the_other`).
- `readDateList` reads `DateList.items` again when the query or whether text is marked changed (a commit keeps the
  words and changes `composing`, kept in `DateListState`), and after every redraw; the selection's report and the
  text's report of one keystroke run it once.
- The anchor: `DateList.items(query:today: today ?? pageDate, pageDate: pageDate, …)`; no list when both are nil.
- The pick: `showCaretList`'s `onPick` is `{ _ in }` until Task 5's `pickDate`. `makeEventID` is made
  (`{ UUID().uuidString.lowercased() }`) and not called yet. No announcement at open (Ruling 9 is Task 7's), and the
  hint's `.staticText` trait is Task 7's; the hint's subtitle is the row's `accessibilityValue` already (the row's
  doc comment says so).
- **The measured key** gains the display scale and the subtitle. **The unit row is measured in the
  same list as the rows when the panel is 280 wide and both are missing** (`rowsHeight` is now worked before
  `rowHeight` in `caretListInputs`): without it a display-scale change with the list open built two measuring lists
  (the unit row's and the rows'; measured, `the_display_scale_is_in_the_measured_key` failed `before + 1`),
  where the brief's test asks one. At the accessibility sizes (panel 350 or 360 wide) they are still two.
- The test page adds `e`, an empty paragraph after `c`: the brief's "a new `@` in `p`'s next line" needs a line
  whose words end as `@下周一` (`w` holds `Call`, and `Call@` opens nothing).
- Guard tests, each shown to bite with its rule made dead (one run, not committed; `git diff` afterwards showed only
  this task's lines): `!line.isMarkingText` taken out of `dateListOpening` →
  `while_his_composition_commits_no_read_opens_it` failed (a read inside the commit's first report opened);
  (fix round 1, P18) a date row's height never stored → `typing_dates_measures_no_row_twice` failed (the first
  date's return measured again; the store's count); the display
  scale left out of the key → `the_display_scale_is_in_the_measured_key` failed (no measuring list built);
  `zPosition` 1001 not set → `the_panel_draws_above_the_tint_and_the_drop_line` failed.
  `while_his_composition_commits_no_read_opens_it` is added in the feat commit (green at once, a guard): 1f.2's Task
  5 minor ("the `isMarkingText` gate pinned by nothing") pinned for `@` by asking `dateListOpening` from inside the
  commit's first report (`onComposingChange(false)`, `isMarkingText` true, nothing marked); the brief's
  `setMarkedText("@")` case cannot reach that gate (a line holding marked text gives the page no read).

### Task 5

**Step 1, measured (2026-12-11, uncommitted probes, each run inside the lock).**

- *On the simulator* (`ChipsUITests`, seeded 3751, its today 2026-12-11; the caret at the end of ` Review the notes`,
  `useKeyboard(.english)`, `typeText("\n")`): `typeText("@")` reaches the new line as typed (its value `@`), the list
  showing `Fri, Dec 11`, `Sat, Dec 12`, `Sun, Dec 13`, `Mon, Dec 14`; then `typeText("tomorrow")` leaves the value
  `@tomorrow` (not autocorrected), the list's one row `Sat, Dec 12`, no badge. Window 402 x 874; the keyboard's top 583;
  the focused line (57, 537, 329 x 20.33). Four days: the panel (57, 318, 280 x 208), four cells of 52, its bottom 11 pt
  above the line and 57 above the keyboard (placed above the line: less than 300 pt left below). One row: the panel
  (57, 474, 280 x 52), 11 pt above the line, 57 above the keyboard. Both premises hold; no stop.
- *Hosted* (a probe in the controller, reverted): the chip made by the Core, the row's words learnt, `redrawLine`, then
  `selectedRange` set after the chip: in the same turn `(2, 0)`, the line's text U+FFFC and a space; after half a
  second of run-loop turns still `(2, 0)`, the line first responder, `syncedText` equal to its text. Ruling 8's way
  stands; no fallback to `restructure`.
- *The brief's `updateConfigurationIfNeeded()`* is no member of a `UICollectionViewCell` (the probe's first build
  failed on it); `redrawLine`'s `redrawWords` already applies the configuration in the same turn
  (`updateConfiguration(using: configurationState)`), which is what the step needed. `drawMadeChip` calls the cell's
  `lineTextDidChange()` after it so the row is sized again for the pill.

**Built.** `pickDate(_:)` follows `pickSlash`: the hint refused at once unless the list was read while marked (then
the hint stands for what the commit will list, so the commit is made and the row read again); `commitComposition`;
the waiting words read; `readDateList` reads the row again from the line; `canMakeDateChip` before `makeEventID()`,
so a refused pick makes no id; `makeDateChip`; the list closed; `drawMadeChip(in:caret:)`; one report; `onTyped`.
The list's `onPick` calls it. `drawMadeChip` learns the row's words as `typed(in:caret:)` does, `redrawLine`, sizes
the row, sets the caret and the typing attributes, and empties the line's undo.

**As fixed in the fix wave:** the hint is refused whether or not the list was read while marked (Ruling 3 stands over
the sentence above): asked for while marked, `pickDate` commits the composition and returns false, the list showing
what the committed words list. And the row read again must be the row at that index of the rows he picked from, else
nothing is picked and the list stays open on the new rows (the final review's Important 1; see `### Fix wave`).

**Tests and bites (not committed, the tree put back byte for byte).** Red: the hosted suite did not compile (no
`pickDate`); the UI test failed at the server's wait after the touch, every frame check before it passing. Green:
`DatePickScreenTests` 12 of 12; `ChipsUITests` 8 (4 passed, the 4 looks skipped on request). Bites: the date list's
`onPick` made `{ _ in }` again: `testAtTomorrowMakesAChip` fails ("the server does not hold tomorrow's chip and a
space after Review the notes after 10.0 s"). `commitComposition()` taken out of `pickDate`:
`a_pick_while_marked_commits_and_picks_nothing_when_the_commit_closed_it` fails five ways (`reports.count == 1`,
`@frix`, closed, nothing marked, not composing). The line's `removeAllActions()` taken out: the red commit's
`the_line_s_undo_is_cleared_after_a_chip` stayed GREEN (the typed `@fri` was not shown to be undoable before the
pick); the test now first waits for `canUndo` after typing, and with the mutation fails at `!undoing.canUndo`.
Guards, green against any `pickDate` that refuses: `the_hint_row_picks_nothing` (its tap is refused by the row's
`pickable`, Task 4's) and `a_pick_reads_the_row_as_shown` (the outside change closes the list, Task 4's
`readDateListAfterRedraw`, so the pick meets no list); recorded as such, not made to bite.

### Task 6

**Built.** `line(_:didPress:)` gains, after the `/` branch, the `@` one: Return, nothing marked, the `@` list open at
the line (`dateListIsShown(at:)`, which is `dateList?.row == line.rowID`: the list closes rather than hides, so open is
shown): the host's highlighted row picked (`pickDate`) and the key taken; with none highlighted (the hint alone, which
`CaretList` never highlights) `closeDateList()` and the Return goes on as the line's. So `pickDate` is never called
while text is marked nor on the hint (Task 5's two open findings are not leaned on); its body is unchanged.
`lineTextViewListIsOpen`, `movesList` and `ClosesList` answer for whichever list is open (Ruling 10: at most one);
`moveDateList(_:)` is `CaretList.move`. `listTakesKeys` asks the delegate first (Ruling 16).

**Tests and bites (not committed; the tree put back byte for byte, checked against a saved patch).** Red: the hosted
suite did not compile (`dateListIsShown`); the UI test failed at the server's wait after the key, every check before it
(the one row, `isSelected`, `@tomorrow 3pm` on the server with no chip) passing. With the feature dead (the delegate's
`|| dateListIsShown` and the `@` Return branch taken out, the new functions kept so the suite compiles), three tests
fail (`return_picks…` 7 issues, `the_arrows_move…` 10, `escape_closes…` 2) and four are green at once, guard tests:
`return_on_the_hint_closes_and_splits` (bites with the hint path made `return true`: list open, no split),
`while_marked_the_keys_are_the_input_method_s` (bites with `listTakesKeys` not checking the marked range: ↓ ↑ taken,
Escape offered), `with_no_list_the_keys_are_the_line_s` (bites with `lineTextViewListIsOpen` always true: Escape
offered, ↑ stays in the line), `backspacing_the_at_closes_and_return_splits_again` (bites with Task 4's close on the
`@` gone made a plain `return`: not closed, no split). The brief's "the list open on the hint (`m` may still read)":
measured, `@m` committed reads as the hint alone, and the test asserts it. UI bite: the `@` branch of `line(_:didPress:)` removed,
`testReturnAtTheDateListMakesAChip` fails ("the server does not hold tomorrow's chip at 15:00 and a space after Review
the notes after 10.0 s"). Counts: `KeyTests` 17, `JumpTests` 20, `InputMethodTests` 28, `SlashKeyTests` 18 before and
after; all `DaythreadEditorTests` 678 in 47 suites before, 685 in 48 after; `ChipsUITests` 9 (5 passed, the 4 looks
skipped on request).

### Task 7

**Built.** `openDateListIfTyped` announces, once at open, `choices(n)` counting the date rows (1f.2's words, which are
the editor's `DocumentViewController.choices`, not the Core's: reused as they are), or `DateList.hintTitle` when it
opens on the hint alone (Ruling 9). `CaretList`'s row cell reads a row with a `subtitle` (the hint) as `.staticText`
only, its value the subtitle (Ruling 4). The line's list actions go through one `listActions(at:)` for both lists:
`slashListActions(at:)` (unchanged, now private) or the new `dateListActions(at:)`, one action per date row named by
its title, which calls `pickDate(index)` only while the list still shows the rows the action was made for (an index
names a row of those alone; a pick while marked never comes from an action, since a marked query shows the hint
alone, so Task 5's two open findings are not leaned on; `pickDate`'s body is unchanged). The actions are kept with
their key (the list, its row, the rows shown) and answered again while the key holds; let go in `hideCaretList`
(Ruling 15). No measuring (`rowsHeight`, `remember`, `MeasuringList`) and no placement changed. `CaretListAccessTests`'
four cell helpers (`labels(in:)`, `rowCell`, `drawnRowsHeight`, `expectNoTitleCut`) lost `private` so the new suite
reuses them; none of its tests changed.

**Tests and bites (not committed; the tree put back from a saved copy, `git diff` clean of every mutation).** Red: 24
tests in 3 suites, 7 issues, five tests failing (the two announcements, the hint's traits, the date actions, the actions
made once). `the_actions_are_made_once_per_rows` failed at its first `#require` (no date actions), before its `/` half;
that half asserts the slash actions are the same objects on a second read, which they were not before (made at every
read). Three guard tests green at once, each bitten: `the_line_keeps_voiceover_s_focus` (a `.layoutChanged` with the
host posted in `showCaretList`: `moved.isEmpty` failed); `at_regular_width_the_rows_carry_their_badge` (`secondary`
always nil in `showDateRows`: 4 issues; and `wide` always true: the 390-wide half failed, 2 issues);
`at_the_accessibility_sizes_the_date_rows_are_whole` (the placement's `accessibilitySizes` made false: the width 350
check failed). Deviation: the brief's "after `t` typed (other rows) new ones" for `@` types `tod`: `@t` lists the hint
alone (`reading.json`'s `t` case: no reading, `mayRead`), which offers no action to compare.

**Measured (AX5, `.accessibilityExtraExtraExtraLarge`, 390×844, `@` on an empty line).** The panel 350×380 at
(16, 89); the unit row 93.33; each date row 160.67 (`Thu, Nov 26` wraps to two lines in 350), the rows 642.67; room
below 679; no blank under the rows (the panel 380 is the phone's cap, the list scrolls). Every title whole
(`expectNoTitleCut`). The panel holds 2.37 date rows: 1f.2's floor is 2.5 one-line rows (233.3), met; 2.5 of these
two-line rows (401.67) would fit under the phone's half height (422) but not its 380 cap. Recorded for the controller,
not changed (placement is 1f.2's).

### Task 8

- **M4's last assertion, after Ruling 7 fell (P18, P19).** The brief's "`measuringListsBuilt` unchanged" cannot hold:
  a date row is measured as itself. Asserted exactly instead: the first pass's measures equal the keystrokes that
  showed a row not yet shown since `forgetMeasuredHeights()` (a set of the rows shown, kept by the test), and its lists
  built equal the first such keystroke after each close. The controller's "at most one" assumed no close; the
  shared cases close the list seven times, and each close drops the kept list, so the count is 3, not 1. The second
  pass and the control: 0 and 0.
- **Each pass starts from the last case's query** (`nov 2`, put in untimed after the `@`), so the first case,
  `nothing` (the empty query), is a change; replacing the empty query at the `@` by the empty query would be none.
  The second pass then makes the same 50 changes as the first.
- **A case that closes the list** (its `mayRead` false): the `@` and the query are deleted and the `@` typed again,
  untimed, so every timed keystroke starts at an open list; the control empties its words at the same points.
- **The control's pairing** is by keystroke (same change, same index), the passes one after the other in one run. A
  control interleaved keystroke by keystroke needs a second line, which takes the keyboard and closes the list.
- **Read from the shared file with `EditorFixtures.core`** and the Core's `JSON.parse`; no new reader beside it.
- **The first `@`** is measured at 390 and 1024 wide, as Task 4's probe was at 1024.
- **Fix round 1.**
  - M4 asserts its counts keystroke by keystroke: a measure ran exactly on the keystrokes that showed a row not yet
    measured. It also asserts `showedANewRow > 0`, and that the rows follow the query on every keystroke the list
    stayed open: the four days for the empty query; for a case read against this page's day, the date read, titled by
    `DateLabels.pickerLabel`; the hint where nothing reads; one row for the one case read against another day.
  - `dateReads == 50` is asserted for both passes.
  - The date-beside-slash test alternates which keystroke goes first each pair, and each side's direction every two
    pairs.
  - Every test ends with `CaretList.forgetMeasuredHeights()` in a `defer`.
  - No change for fairness: the probe found nothing in the test that accumulates.

### Task 9

- **Step 2 is not this task's (controller's ruling P26).** The whole run in its five runs is the controller's, run once
  on the slice's final head. `native/README.md` keeps one marked line for the parts' times
  (`TO FILL, measured on the final head: see the pull request`). This task ran only the looks test on request and
  `ChipsUITests` as a class without the looks gate.
- **`testTheDateListLooks`** (`ChipsUITests`, on request with `TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`; one test that
  covers four looks, as `SlashUITests/testTheSlashListLooks` does). The four looks are the default and the largest size
  (the app's launch argument) in light and dark (`XCUIDevice`, put back to light in a synchronous teardown). Each look
  is three launches, with the page put back after each, as the slash looks put theirs back:
  - First launch: `@` in a new line after `Review the notes` (the four days), then `tomorrow 3pm` (one row), then
    Return (the chip, checked on the server at 15:00).
  - Second launch: `@` in a new line after the page's last line, just over the keyboard (the panel above it, asserted),
    then `Nov` (the hint).
  - Third launch (fix round 1): a new line after `Review the notes` brings the keyboard up and scrolls the page to its
    end; then `@` in the seed's empty line under `Events`, which then stands high on the screen (the panel below it,
    asserted at both sizes: its top below the line's bottom).

  Each shot asserts the rows shown by their titles (all of them at the default size; at the largest, at least two, each
  title whole), the first highlighted, and no badge. It also asserts the panel is inside the window, 10 points inside
  its sides, and 10 points clear of the keyboard and of the `@`'s line. The seed is read through `server.document(of:)`:
  a main-actor test cannot send `self` to `chipsSeedDocument()` (the compiler's region check).
- **Runs** (each inside the lock with a watchdog of 30 minutes, after the free-disk check). The looks on request:
  `Test Case '-[DaythreadUITests.ChipsUITests testTheDateListLooks]' passed (321.956 seconds)`, 374 s with the build
  (13:06 to 13:12 MST). `ui-test.sh -only-testing:DaythreadUITests/ChipsUITests` without the looks gates:
  `Executed 10 tests, with 5 tests skipped and 0 failures`, `** TEST SUCCEEDED **`, 164 s. The 5 skipped are the four
  chips looks and this looks test, each on request.
  Fix round 1, with the third launch: the looks on request, `Test Case
  '-[DaythreadUITests.ChipsUITests testTheDateListLooks]' passed (534.008 seconds)`, 589 s with the build (13:47 to
  13:57 MST; every frame the same as in the run at 13:35 to 13:45 that took the `four-days-below-*` shots, which had
  the below assertion at the default size only). The class without the looks gates: `Executed 10 tests, with 5 tests
  skipped and 0 failures (0 unexpected) in 106.018 (106.027) seconds`, `** TEST SUCCEEDED **`, 154 s with the build.
- **Where the four days open.** On the chips seed a new line after `Review the notes` opens the panel above it,
  because it sits just over the keyboard (the page ends three lines later; as Task 5 measured: the panel at (57, 318,
  280 x 208), the line at (57, 537, 329 x 20.33), the keyboard's top at 583). A line higher up opens it below. The
  seed's empty line under `Events`, tapped with the keyboard already up, stands at (57, 268.33, 329 x 20.33) at the
  default size, and the panel opens below it at (57, 299.33, 280 x 208). At the largest size the line is at (109, 215,
  277 x 63.33) and the panel opens below it too, at (32, 289, 360 x 267): two rows whole and the third cut by its
  edge. These are the `four-days-below-*` looks (fix round 1). The first draft of this entry said no line of this seed
  could stand high enough; that was wrong. A first try tapped that line with the page at its top, and there it sat at
  (57, 477.33) and the panel opened above it (the test's below assertion failed, as it should).
- **At the largest size on the iPhone 17 every date title fits one line.** The panel is 360 points wide in the
  402-point window, and each date row is 93.33 points tall. The panel (32, 126, 360 x 357), bounded by the room above
  the line, shows three whole rows and part of a fourth. P23's "about 2.4 rows" was measured in a 390-point window
  (350 wide, two-line rows of 160.67); it is not what this phone shows. The design's note says both.
- **The hint row is no cell for XCUITest**: it reads as static text (Ruling 4), so the test finds it among the panel's
  static texts, asserts its value `Nov 20 · Fri · 3pm`, that it is not highlighted, and that the panel holds no cell.
- **The page's last line** is reached by a tap 8 points above the bottom of its own frame, at its trailing edge.
  `startLineAtTheEnd` tapped the middle of the wrapped line's right edge, which put the caret before `early`; its Return
  then split the line (the first run, put back by the class's restore).
- **Shown to bite** (not committed; the file put back from a saved copy, and `git status` showed no change under
  `native/Packages`). `CaretListPlacement.frame`'s flip was made dead (`if false, roomBelow < roomWanted, …`, so the
  panel always goes below). The looks test then failed at its first look: `ChipsUITests.swift:363: … XCTAssertTrue
  failed - the list's first row Fri, Dec 11, four-days-after-review-default-light`. The line was at (57, 537, 329 x
  20.33) and the keyboard's top at 583. Below the line that leaves 583 - 10 - 567.33 = 5.67 points of panel, which is
  under one row. No `caretList` element was in the tree. At `3a35e161` line 363 is `let first = …` and the assertion is
  at 364: after the bite was seen, and after all runs, the class's doc comment gained one line (the mention of the `@`
  and `DATE_LIST_LOOKS`), which moved every later line down by one.
- **Shown to bite, the clearance** (fix round 1; not committed, the file put back from the saved copy, and `git diff`
  showed no change under `native/Packages`). `CaretListPlacement.offset`, the gap between the panel and its line, was
  set from 10 to 0. The panel stays shown, but it now touches its line. The looks test failed at its first look, on
  `checkThePanel`'s clearance assertion: `ChipsUITests.swift:458: error: … XCTAssertTrue failed - the panel (57.0,
  328.0, 280.0, 208.0) clear of the at's line (57.0, 537.0, 329.0, 20.33333333333337),
  four-days-after-review-default-light` (99 s with the build, 13:47 MST).
- **Docs.** `docs/design/native-phase-1.md` has "As built (1f.3b)" notes, and no original sentence was rewritten:
  - §19.5: the date list's function and the measured store (Corrections 1 and 6, Ruling 7 fallen, P18 to P20); the
    trigger and the reopening (Correction 7, Rulings 1 to 3 and 11, P13, P17); VoiceOver, the badge and the largest
    size (Rulings 4 and 9, Correction 10, P23).
  - §19.6: Core (Corrections 4 to 6, Rulings 12 and 13, P10); the pick and the undo (Correction 12, Ruling 8, D97);
    Differences (Correction 10).
  - §19.8: D83 (Correction 10) and D91 (Corrections 3 and 4). These two are beyond the brief's list: the Corrections
    overrule them.
  - §19.9: M4 (Correction 8; undetermined, P29), M10 and M1. Fix round 1 rewrote this note: it first said
    "ruled met (P25)", a ruling withdrawn after this task was dispatched.
  - §19.10: Corrections 1 and 2.
  - §19.11: Correction 9 and the looks test.
  - §19.13: ten tasks.

  `docs/plan/native-parity.md` changes the date chip's row (made in 1f.3b, with what differs). The row "`@` and `[[`
  menus … absent" now names `[[` alone.

### Task 10

### Fix wave

The final review's list (`final-review.md`, "For the fix wave"), items 1 to 13, with the controller's rulings. Every
run below was inside the simulator's lock with its watchdog, after the free-disk check (45 GB free at the start).

1. **A pick reads the row he picked, or nothing (Important 1).** `pickDate` applies the words waiting (a cleaned
   paste, `replaceSoon`), reads the list again, and now picks only when `shown.items[index] == opened.items[index]`;
   otherwise it reports what was read, returns false, and the list stays open on the new rows. Red, three ways in
   (`DatePickScreenTests`: a tap through the list's delegate, Return through `lineTextView(_:didPress:)`, the
   `Thu, Nov 26` action): `@` open on the four days, `tomorrow` waiting, the pick of row 0 made a `Fri, Nov 27` chip
   (each test failed on `typedIn.text == "@tomorrow"`, no `dateMention`, `dateList?.query == "tomorrow"`, the panel
   shown; the action's handler also answered true). Green after the fix.
2. **The hint never picks (Minor 2, Ruling 3 over Task 5's Decision).** `pickDate` on the hint returns false; asked
   while marked it commits first. Its test (`@tomorro` + marked `w`, then `pickDate(0)`: false, one report, `@tomorrow`,
   the list open on `Fri, Nov 27`) is a guard test: green at once on item 1's fix (the hint is no date, so the check of
   item 1 refuses it), red on the slice's `pickDate` (item 1's check made `true`: a chip made, five issues). With item
   2's rule in place and item 1's check made `true`, it stays green (each rule alone refuses it) and the three tests of
   item 1 fail. The Decision under `### Task 5` has its "As fixed" line; `native-system.md`'s sentence is corrected.
3. **`the_actions_are_made_once_per_rows` names the four days.** Bites (not committed): with the date list offering no
   action the test already failed at its first `#require` (the line's actions are nil on an empty line, so the review's
   "passes with `first` empty" was measured false); with the date list offering only its first row's action, the new
   expectation `first.prefix(4).map(\.name) == fourDays` was the one failure.
4. **The badges follow a live width change (Minor 3).** `viewDidLayoutSubviews` shows the date rows again when the
   width has crossed 900 points since they were shown (`dateRowsShownWide`). Red: narrowed from
   1024 to 390 with nothing typed, the row kept `3:00 PM` (`secondary == [nil]` and the cell's value failed); the test
   now also widens back and asserts the badge returns. Green after the fix. As the re-review found: the highlight is
   not kept at a crossing, though the call asks for it (`CaretList.show` keeps it only while the rows' words are the
   same, and a crossing changes every badge), so it returns to the first row; the test's `highlighted == 0` is on a
   one-row list and cannot fail. Left as it is (the controller's ruling P36); the fix is to keep the highlight by
   title, with a test on the four days and the highlight moved, red first.
5. **`DayLineTests.a_line_gone_by_the_jump_says_couldnt_find_that_line`.** (a) Repeated: one build, then twenty
   `test-without-building` runs of `DayLineTests` in one taking of the lock: 20 passed, 0 failed (load 40 to 94).
   Perturbed (not committed): `day.drawn()` right after the tap, in the tap's job, so an update pass falls between it and
   the state's job: 3 of 3 failed exactly as CI did (`soon` timed out at 10.6 s, `day.notice` nil). (b) A probe in
   `takePendingJump` (not committed) logged the exit: unperturbed, `not found` at revision 2; perturbed, `found and
   tinted` at revision 1. The update pass drew tomorrow on the state that still held the row, and the jump scrolled to
   it and tinted it. That is the product's rule (the notice is for a line not drawn once its day is shown), so a person
   is never misled: the line was there when the jump was taken. (c) The test now taps with the day screen out of its
   window (a view controller pushed over it, `animated: false`), releases the kept state, waits for revision 2,
   asserts nothing was said, and pops back: its first draw takes the jump on the state without the row. Chosen over
   the model intake because no product code changes and nothing widens. It still proves that the tap is checked against
   the state drawn (the jump is pending, `measure`) and that a row gone at the jump's draw says `Couldn't find that
   line`. With the probe: `not found` at revision 2, three runs of the suite passed. Perturbed the same way (the
   window's update and layout passes forced after the tap): 2 of 2 passed, `not found` at revision 2. Bite (not
   committed): `takePendingJump`'s not-found branch made silent, it fails as CI did (`soon` timed out, `day.notice`
   nil).
6. **One `openList(at:) -> OpenList?`** (`.slash`, `.date`) answers which list is open at a line; the delegate's open,
   move and close, the list actions (their key names the list) and Return in `line(_:didPress:)` switch over it.
7. **The hint's Return through the line's own key** (`return_on_the_hint_through_the_line_s_key_closes_and_splits`):
   a guard test, green at once. Bite (not committed): the hint's Return made `return true` in `line(_:didPress:)`, it
   fails three ways (not closed, panel shown, no split), as does its `insertText` twin.
8. **`drawMadeChip`'s first guard** fails an assertion and draws the page again with `restructure` (as a `/` pick
   does), so the line never shows `@query` over a chip the page holds; the path of a correct pick is unchanged. Not
   reachable by a test (the assertion stops a Debug run).
9. **`DatePickScreenTests`' 0.2 s waits.** Measured with a probe (not committed): after the pick the undo group level
   is 0 and nothing can be undone, the same after 0.2 s of turns; after `x` is typed the level is 1 (canUndo already
   true) until the run loop ends the event. The first wait is gone, the state asserted (`groupingLevel == 0`); the
   second waits for `groupingLevel == 0`. Bite: `removeAllActions` taken out of `drawMadeChip`, the test fails at
   `!undoing.canUndo` and at the level (1), and the later undo raises inside the text storage (an `NSRangeException`
   on the line's two characters): D97's reason, seen.
10. **Core: `holdsAtQuery` refuses an upper bound inside a surrogate pair**; `replace` and `insertToken` share one
    `wholeCharacters` (clamp, then the outward snap, as `replace` wrote it). Red: `@😀x` with the range `0..<2`
    made a chip (caret 3). Green: the Core's 643 tests in 85 suites (642 before, all unchanged).
11. **Bites recorded.** Ruling 15's `/` half: the actions' cache bypassed for `/` alone,
    `the_actions_are_made_once_per_rows` fails at `zip(slashFirst, slashAgain).allSatisfy { $0 === $1 }`. Task 9's
    no-badge assertion: the date rows given their badge at every width, the looks run (`TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`,
    `-only-testing:DaythreadUITests/ChipsUITests/testTheDateListLooks`, 14:57 to 14:59 MST) failed at its first look:
    `ChipsUITests.swift:415: … XCTAssertFalse failed - no badge under the web's 900 points,
    four-days-after-review-default-light`.
12. **`DateListAccessTests`' badge test**: the size-class overrides stay, with a comment (they key the measured heights;
    the badge goes by the width). The `_ = screen.list` after the `@` was not a no-op (it lays the page out) but nothing
    after it needed that layout: it is gone, and the suite passes.
13. **Docs and formatting**: §19.9's note says every M10 and M1 median; `native-system.md`'s unindented line indented
    (with item 4's sentence); the README's long line re-wrapped (its `TO FILL` line untouched); `DateList`'s four days
    commented for 9999-12-31; `InsertTokenTests`' token wrapped.

Runs while building: all of `DaythreadEditorTests` 702 tests in 50 suites (after item 4) and 703 (after items 6, 7 and
12), each with the one known issue (`PillTests`); the Core 643 in 85 suites.
