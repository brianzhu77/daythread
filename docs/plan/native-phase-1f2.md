# Native app, phase 1f.2 (the list at the caret, and `/`): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On a day page, `/` typed in any line but a to-do opens the web's `/` list with the nine kinds the app makes
(Task, Bullet List, Heading 2, Heading 1, Heading 3, Quote, Numbered List, Body, Separator), filtered by what he types
after it with the web's aliases (`h2`, `todo`, `任务`, `---`, `正文`…). At every width it is the web's menu rebuilt with
native parts: a panel at the `/`, below it unless cramped, clear of the keyboard, the web's phone figures on the phone
and its desktop figures on iPad and the Mac. A tap on a row, or Return on the highlighted
one, removes the `/` and the query and turns an empty line into that kind or puts a new line of it after a line with
words; ↑ and ↓ move the highlight, Escape closes and keeps the text. A heading is refused (its rows drawn disabled)
where it could not stand at the top level with no lines under it. The line keeps the keyboard and his Chinese
composition throughout; nothing opens while text is marked or from pasted words. A keystroke with the list closed
builds, lays out and filters nothing.

**Architecture:** The web lifts the `/` items' words, order and filter into a pure `src/domain/slash-items.ts` and
exports `lists/slash.json` (Task 1, its own pull request). The Core gets `SlashList` (the nine, their kinds, the filter;
Task 2) and, in `EditablePage`, a public `setKind(_:of:)` lifted out of the shortcut with the web's `canHoldHeading`,
and the pick itself (`canPick`, `pick`: the query removed, the line changed or a line inserted, Task, Separator; Task
3). The editor gets `CaretList`, a view the document view controller owns inside its collection view, never first
responder, placed at the `/` by the web's placement rules at every width and following its line as the page scrolls
(Task 4); the trigger read from the change the page just took, the paste flag and the close rules (Task 5); the pick on
a tap, with its real-touch test (Task 6); Return, ↑, ↓ and Escape, with theirs (Task 7); VoiceOver and the text sizes
(Task 8). The cost is measured turn about and by counts (Task 9); the slice is looked at on the simulator and the whole
run made in its three runs (Task 10); Task 11 is his.

**Tech Stack:** As 1f.3a: Swift 6 language mode, UIKit (`UICollectionView` lists, `UIListContentConfiguration`,
TextKit 2 text views, `UIKeyCommand`, `keyboardLayoutGuide`), Swift Testing, XCTest. TypeScript in Task 1 only
(`src/domain/slash-items.ts`, `src/components/page-editor.tsx`, `scripts/export-core-fixtures.ts`,
`tests/slash-items.test.ts`). No change to `src/` after Task 1; no new command; no word on screen that the web does not
show, and one spoken sentence §19.5 names (`9 choices`).

**Spec:** `docs/design/native-phase-1.md` §19 (19.5 in full; D77, D78, D79, D90, D91, D94, D97, D98; 19.9's M1, M2,
M3, M10 and the note on judging M1; 19.10's `lists/slash.json`; 19.11's 1f.2 tests; 19.12; 19.13's 1f.2 list; 19.14;
19.15; 19.16 blockers 3, 8 and 10 and the gaps "Which layout where", "Pasted text", "Composition"; D77's phone half
and "The compact list" are overruled by the controller, Correction 13;
every "As built" note overrules the sentence beside it), and `docs/plan/native-phase-1f-spike.md` (it measured nothing
of the list; its items 8 and 10 bind: `keyboardWillHide` is posted at a drag's begin with no keyboard up, and
`LineTextView.layoutSubviews` does not run on a scroll). `docs/plan/native-phase-1f3a.md`'s and
`docs/plan/native-phase-1f1.md`'s Global Constraints, Decisions and fix waves bind here as copied and corrected below.
Where any of these disagrees with the code, the code wins, and this plan says so under Corrections.

**Branch:** this plan was written on `claude/native-1f2-plan`, cut from `780df7fe` (main after slices 1f.1 and 1f.3a).
**Two pull requests**: Task 1 alone (it touches `src/` and deploys), then Tasks 2 to 11 on one branch cut from main
once Task 1 is merged.

**Status (2026-12-10):** planned; nothing built. Revised the same day: the list is the web's panel at the caret at
every width (the controller's ruling on D77's phone half, Correction 13); the strip on the keyboard and its task are
gone, and the tasks renumbered (eleven).

**Status (2026-12-11):** Tasks 1 to 10 built: the `/` list at the caret, seen on the simulator against 3750 at the
default and the largest size, light and dark (`tests/evidence/native-phase-1f2/`), and the whole run made in its three
runs (Task 10's record). M2 passes since R19; M3's 2 ms bar was missed and the miss ruled accepted (R20). Left: Task
11, his checks on his own data, with the hand checks added while building (under Task 10's Decisions).

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its tests are seen to fail before the code step and committed with it,
  as 1f.3a's Task 1; the shared cases are generated); Task 9 (measurements: each new bar is shown to fail once with
  its limit turned to 0.001 ms, not committed); Task 10's looks and docs (green at once; the looks test seen to fail
  once against the rule it pins made dead, not committed, recorded); Task 11 (his checks). **The real-touch UI tests of
  the tasks that build the row's tap (Task 6) and the keys (Task 7) are NOT exempt: each is part of its task's red
  commit and fails there because the touch or the key does nothing yet.** **A red commit that does not compile is the
  accepted form of red in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what does
  not exist yet; its `feat(native): …` follows before anything else is built on the branch.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a save. **Nothing of the save path
  changes.** A pick is one change of the page, reported through `onChange` once, as a Return is; the list itself writes
  nothing. A pick while he composes commits his composition first (reported as any commit is), then picks.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only. `DaythreadSync` never imports UIKit. **`CaretListPlacement` (CoreGraphics
  only) and `SlashTrigger` (Foundation only) live in files of the editor package that import no UIKit, so `swift test`
  (CI's, no simulator) runs their tests on the Mac.**
- The server stays the authority. **No change under `src/` after Task 1**, and Task 1 changes no behaviour of the web.
- **The keystroke path, exactly.** With 1f.2 and the list closed, a keystroke adds: in `absorb`, one store of the change
  it read (`TypedRead`: the row's id, the UTF-16 start, the inserted words); in `lineTextDidChange`, `slashOpening`'s
  gates in this order: `slash == nil`, the inserted words compared with `"/"` (or, for a read that ends a composition,
  their last character), then the Bool flags (marking, giving up the keyboard, leaving the page, committing from
  outside, `changeIsPasted`), then one dictionary read (`rowsByID[id]`, the row's kind) only when the words are a
  trigger; in `lineSelectionDidChange`, one `slash != nil` check; in `LineTextView.keyCommands` and
  `canPerformAction` (asked by the system at its own times), one delegate call answering a Bool. **Nothing else: no
  list built, no host laid out, no filter run, no walk of the page** (Task 5's count test; `slashOpening` takes no
  page). **A scroll with the list closed adds one `slash != nil` check per `scrollViewDidScroll`.** With the list open a
  keystroke also runs `SlashList.items(query:)` over nine items, `canPick` per listed item (one path lookup each), at
  most one diffable apply (none when the rows did not change) and one placement; a scroll frame one placement (the
  web's `autoUpdate`). Judged by M1 turn about with the list closed and M3 with it open (Task 9).
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).** `lines` and
  `focusedLine` walk `collectionView.subviews` filtering `LineBlockCell`: the caret list is a subview and is skipped by
  that filter; nothing else walks the subviews.
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** This slice moves no offset and no inset of its own: the panel floats over the
  rows, as the web's menu does, and `followKeyboard` and `revealCaret` are unchanged.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test, a
  `ui-test.sh` part) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`**, the lock
  being the directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (this Mac has no `timeout` command): **ten minutes for a suite, thirty for all of
  `DaythreadTests` or for one `ui-test.sh` class alone, fifty for one `ui-test.sh` part**, a hundred for `ui-test.sh`
  with no part (which no check of this plan uses). A failed async XCTest can hang holding the lock. A typing measurement
  counts only from a run during which no other build ran. The lock's command is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths.
- **The whole run is three runs, each its own taking of the lock with its own watchdog**: the app's unit tests
  (`-only-testing:DaythreadTests`, thirty minutes; about 13), `ui-test.sh --part a` and `ui-test.sh --part b` (fifty
  minutes each; about 29 and 30 before this slice, part a about 6 more with `SlashUITests`). It passes when all three
  pass; its counts are the three runs' counts summed, and its classes are every UI class (`ui-test.sh` refuses to start
  a part while a class is in neither part or in both). No verification in this plan, the controller's included,
  depends on one process longer than fifty minutes.
- **Free disk is checked before every test phase**: `df -g /System/Volumes/Data | awk 'NR==2 {print $4}'`; under 20
  (GB), the builder stops and reports before building. **NEW (disk at about 22 GB): every `xcodebuild` of this plan
  builds into ONE derived data folder, `"$ROOT/native/DerivedData"`, and reuses it** (the editor scheme, the app, the
  Catalyst build and the UI tests alike). The one exception is Task 9's main worktree, which needs its own; the
  builder deletes it once Task 9's numbers are recorded.
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour), nor runs into it: a builder who
  would start one that cannot end by 00:00 waits for 01:00. This binds each part, each class run, each looks run.
- **CI's compiler is Xcode 26.6 (local 27.2).** It rejects a constant named after a function its own initialiser calls
  inside `#require` or `XCTUnwrap` (name the constant differently; `items`, `pick`, `slash`, `list`, `line`, `cell`,
  `rows`, `kind` are types', helpers' or functions' names in this slice); it refuses a detached task that takes a value
  bound by a loop's tuple pattern (bind through a function's parameter); it refuses a `Task.detached { … }.value`
  written inside a test function: the detached call goes in a function of its own. The controller reads CI after every
  merged task.
- **The Native CI job takes 50 to 65 minutes of its 90-minute limit and stops at its first failing step. A new push
  cancels the run in progress.** Push a head only when its own suites pass locally; do not push twice in a row to see a
  later step. CI runs no UI test (`.github/workflows/native.yml:83`). If a push of this slice takes CI's job past 80
  minutes, the builder reports it.
- **Hosted package tests cannot run on Mac Catalyst**: the Mac is the Catalyst build plus his hand checks (Task 11).
  **One simulator, an iPhone: the panel's regular-width figures and the hardware keys are proven only as far as a hosted test can
  (a window given a regular horizontal size class by `traitOverrides`; the line's key commands performed as the system
  performs them); iPad and the Mac are hand checks.** Each task says what is proven and what is his.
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
- **A count of work proves a cost rule, never a time.** `DocumentViewController.slashFilterRuns` counts the filter's
  runs, `caretListPlacements` the host's placements, `CaretList.applies` the list's snapshot applies, and
  `caretList == nil` says the host was never made. Tests bound them.
- **A menu's or action's item in a hosted test is run through `performWithSender(nil, target: nil)`, as
  `RowActionsTests` do. A hosted test that means "a tap" on a row of the list calls the list's delegate
  (`collectionView(_:shouldSelectItemAt:)`, then `collectionView(_:didSelectItemAt:)`); a hardware key is the line's
  own key command performed (`Screen.press`), asked first whether the line takes it (`Screen.takesKey`).** Only the
  real-touch tests prove the touch and the keys reach them.
- **What UIKit does on screen is MEASURED on the simulator before it is fixed. A reviewer's or a brief's claim about a
  frame, a pixel or what VoiceOver reads is measured before it is fixed (this plan's own claims included); a builder
  who measures a premise false stops and reports the numbers**, changing nothing that rests on it. **NEW (1f.1, 1f.3a):
  a premise about what a system gesture or a system component does is MEASURED in the task's FIRST step, before
  anything is built on it** (1f.3a planned "a long press lifts the row" and measured a menu). This plan's premises,
  each measured where named: a system list cell is 44 pt tall at the default size (Task 4, Step 1); the panel stays
  at least 10 pt clear of the software keyboard's top and of the `/`'s line on the simulator (Task 6, Step 1); `typeKey(.downArrow, modifierFlags: [])` and
  `typeText("\n")` reach the line's key commands and Return path with the software keyboard up (Task 7, Step 1);
  `UITextView.paste(_:)` changes the text before it returns (a hand check: the shared pasteboard is not touched, Task
  5).
- **An on-request test that measures an element asserts which element it measured** (its value, its label, the rows it
  shows).
- **Every new control or gesture gets one real-touch UI test INSIDE the task that builds it** (Task 6: a tap on a row;
  Task 7: Return and the arrow keys). It asserts the awaited state is NOT yet true before the touch, and is shown to
  bite by making the touch or key dead once, a change never committed, recorded. **A coordinate tap is preceded by
  bringing its row on screen by its frame; XCUITest cannot `reach` a label lying under a control; a row lying under a
  bar or the panel is never asked `isHittable`; the panel can cover lines near the caret, so a test that taps a row of
  the list first checks the panel and that row are on screen by their frames (inside the window, above the keyboard).** **With the keyboard coming up or going down the page moves under an
  aimed touch: a test aims after the keyboard has settled and asserts that it has** (`waitForTheKeyboardToSettle`,
  Task 6). Real-touch UI tests do not run in CI; the builder runs them on the shared simulator and records the run.
- **A UI class added by a task is added to a part of `ui-test.sh` in that task's RED commit** (the class check refuses
  to run any part otherwise). `SlashUITests` joins part `a`.
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift`** (`SeededServer.require`,
  `requireSoon`, `requireSave`) and a seed-changed mark. **`SlashUITests` writes on the lines seed (3750)**: each test
  reads the seed first (`seedDocument()`), registers `restoreTheSeedWhenDone(_:)`, and stops when a seed-changed mark is
  found (`stopIfTheSeedChanged()`), as `LinesUITests` do. A UI test never types a date word.
- **Nothing on the shared simulator's own settings is changed: no `simctl ui`, no keyboard setting, no language, no
  date, no orientation, and the shared pasteboard is neither written nor read** (reading it asks for permission and
  holds the test). A UI test may pass launch arguments to the app (`-UIPreferredContentSizeCategoryName …`) and set
  `XCUIDevice.shared.appearance`, put back to `.light` in a synchronous teardown block, pass or fail. The software
  keyboard is turned to English with the app's own `useKeyboard(.english)` (the globe key), as every typing test does.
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
  reports both.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. Everything here runs against the tests' fake server and the seeded local servers (3750 is this
  slice's); nothing runs against production. The checks on his real pages are his (Task 11).
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name.**
- **Two tasks built side by side never append to the same place in this plan**: each builder writes under its own
  heading in "Decisions made while building" and "Cost, measured", already present and empty below, and nowhere else in
  this file.
- **A builder writes its report at its own worktree's root** (`REPORT-task-<n>.md`, not committed), and hands back its
  path with the summary.
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …`, English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after, quoted.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN, not only frames the code computed.** Every new thing on screen (the panel with
  nine rows below the `/`, the panel above it near the keyboard, the panel filtered, a disabled heading row, the
  highlighted row) is
  looked at on the real screen at the default and the largest text size, light and dark.
- "Today" is the app's today (`AppModel.today`, the list's `today`), never the device's clock. A Task picked on a day
  page takes that page's date as its plan date (`NewBlock.make(.todo, …, pageDate:)`).
- Every on-screen and spoken string is one that exists, verbatim (the table below). `docs/design/native-system.md` gains,
  in the task that first shows each, only the paragraph it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented** (where
  §19's D77 departs from the web's phone menu, Ruling 1 says so and why). **Real-screen screenshots: default and
  largest size, light and dark, compact width, of the seeded world only; iPad and the Mac are not shown (one simulator
  only) and each such task says so plainly.**
- `SchemaV2` of the local store does not change. Nothing of the list is stored.
- **Ids are compared by UTF-16 code units everywhere in this slice** (1e.1's rule); so are the filter's substrings and
  every offset into a line's words.
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).
- **Carried from 1f.3a, standing:** if `DraftUITests.swift:400` or `:1167` flakes in any run of this slice, it takes
  1f.3a Task 2's ordering (recorded under that task's Decisions) in the task whose run met it.

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock, after the free-disk check. **Every `-derivedDataPath` is `"$ROOT/native/DerivedData"`.**

- **The web:** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0, no output after the command line);
  `npm run fixtures`; **fixtures unchanged:** `node scripts/export-core-fixtures.ts --check`, also as CI runs it:
  `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check` (exit 0, no file listed as
  changed). **The web's look:** a dev server from this checkout started as `ui-test.sh`'s `start` does, on port 3761.
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`. This slice's suites: `SlashCaseCountTests` (Task
  1), `SlashListCaseTests` (2), `SetKindTests` and `SlashPickTests` (3); `ShortcutTests` stays green unchanged (3).
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData" -only-testing:DaythreadEditorTests/OnScreen/<Suite>`; `-only-testing:DaythreadEditorTests`
  for all of them. This slice's suites: `CaretListTests` (Task 4), `SlashOpenTests` (5), `SlashPickScreenTests` (6),
  `SlashKeyTests` (7), `CaretListAccessTests` (8), `SlashCostTests` (9, on request).
  **Editor (as CI also runs it):** `cd "$ROOT/native/Packages/DaythreadEditor" && swift test` (no simulator;
  `CaretListPlacementTests`, Task 4, and `SlashTriggerTests`, Task 5, run here).
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them (watchdog 30). This slice
  touches `DraftSuggestionTests` (Task 4, the carried wait).
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData" CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** one class: `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog
  30); a part: `"$ROOT/native/scripts/ui-test.sh" --part a` or `--part b` (watchdog 50); the parts listed, no server, no
  simulator: `"$ROOT/native/scripts/ui-test.sh" --list-parts`. This slice's class `SlashUITests` (part a). (`ui-test.sh`
  builds with its own derived data inside the script; that stays.)
- **The whole run:** the app unit tests (all), then `--part a`, then `--part b`, each its own taking of the lock.
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_a_150th_line_of_300_holding_a_chip`, always turn about.
  **This slice's bars (on request):** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/SlashCostTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` with no `failed`; for `--check`, exit 0 with no file listed; for `npm test`, `# fail 0`; for the budget,
the paired rule above; for `SlashCostTests`, each printed median under its bar.

### The strings this slice shows

| Where | Words | Source |
|---|---|---|
| A row of the `/` list, in this order | `Task`, `Bullet List`, `Heading 2`, `Heading 1`, `Heading 3`, `Quote`, `Numbered List`, `Body`, `Separator` | the web's `/` menu: `Task` (`page-editor.tsx:3026`), BlockNote 0.56's `en.slash_menu` titles with the app's `Body` and `Separator` (`page-editor.tsx:187-190`), lifted into `slash-items.ts` in Task 1 |
| Spoken when the list opens (VoiceOver's announcement) | `9 choices` (the count of rows listed, refused ones included; `1 choice` for one) | §19.5, VoiceOver |
| Not shown | the web's group labels (`Suggested`, `Headings`, `Basic blocks`), its icons, BlockNote's `No items found` | Rulings 2 and 3 |
| Kept | every string of 1c's to 1f.3a's tables, unchanged | |

## Corrections to the spec made by this plan

Each with what it costs if it is wrong.

1. **§19.5 and §19.16 blocker 3: "a role heading" does not exist.** The web's `isRoleHeading` is `() => false`
   (`page-editor.tsx:2304`): no heading is refused for a role. `setKind` refuses a to-do turned into anything, the kind
   the line has, a divider, and a heading where `canHoldHeading` fails (`page-editor.tsx:2306`, `!parent &&
   !children.length`), and nothing for a role. *Cost if wrong:* none now; a role is one more guard.
2. **§19.5's `SlashList.items(query:onDayPage:)` is `SlashList.items(query:)`.** The web's list differs by page only in
   items the app does not make (`Page`, `CSV` and `Smart note` are left out on a template, `page-editor.tsx:3071`), and
   the app edits no template. The shared cases carry `onTemplate` and the app asserts its subset of every case,
   whatever its `onTemplate` (Task 2). *Cost if wrong:* one parameter, when the app edits a template.
3. **§19.13's order: the pick (Task 6) comes before the key routing (Task 7)**, because Return picks: a key routing
   built first would route Return to nothing. With one placement at every width (Correction 13) the panel, its
   regular-width figures and its trait change are Task 4's; §19.13's "regular placement and its close on his scroll"
   is no task of its own. VoiceOver and sizes follow the keys (Task 8). The Core's pick (`canPick`, `pick`) is in Task
   3 with `setKind`: the editor's list needs `canPick` to draw refused rows from its first show (Task 5). *Cost if wrong:* none.
4. **§19.9's "the trigger check (the two characters before the caret…)" and §19.5's "opens on `/` typed at any
   position".** The web opens its menu from ProseMirror's `handleTextInput` when the input is exactly the trigger
   (BlockNote's `SuggestionMenu.ts`), not from the characters before the caret. The app reads the change `absorb` just
   gave the page: it opens when the words inserted are exactly `/`, or when a composition ends with words whose last
   character is `/`, the caret right after it either way (`SlashTrigger`, Task 5). Two characters before the caret are
   never read. *Cost if wrong:* a word autocorrected in the same change as a typed `/` opens no list (Ruling 7).
5. **§19.5's paste flag "set by `replaceSoon` and `flatten`" misses the plain paste.** `LineTextView.paste(_:)` passes
   words that need no cleaning to `super.paste` (`LineTextView.swift:224-231`), which goes through neither. The flag is
   set around `super.paste`, `replacePending` and `flatten` (Task 5). With Correction 4 only a pasted lone `/` could
   open the list at all, so the flag guards that one case. Whether `super.paste` changes the text before it returns is
   not measurable here (the shared pasteboard is not touched): his hand check (Task 11). *Cost if wrong:* pasting a lone
   `/` opens the list.
6. **§19.9's M3 "turn about as M1" cannot be measured by M1's test.** `measureTyping` types the fixed words ` and then`;
   after `/` that query lists nothing from its second character and the list closes at its fifth (BlockNote's "more than
   3 past the last useful query"). M3 is measured in the editor (`SlashCostTests`, Task 9): the median of 50 keystrokes
   with the list open against the same keystrokes with it closed, in the same run, bar 2 ms between them; M1's three
   tests, run turn about, judge the keystroke with the list closed. *Cost if wrong:* the day screen's own work per
   keystroke is in neither side of M3, but it is the same with the list open or closed.
7. **§19.5's panel "at the caret's rect … follows the caret's rect after each keystroke".** BlockNote places
   its menu against the query's decoration, from the trigger to the caret (`bottom-start` of that rect): its left edge
   stays at the `/` while he types, and only its height follows a query that wraps. The panel is placed against the
   union of the selection rects from the `/` to the caret, at every width (Task 4). *Cost if wrong:* a panel that
   slides right with each letter typed.
8. **D94's "the item is drawn disabled" covers a pick that inserts too.** A pick after a line with words inserts the new
   line as the line's next sibling, so a heading inserted after a nested line would be nested. A heading row is refused
   when the line it would replace has a parent or children, or the line it would follow has a parent (`canPick`, Task
   3). *Cost if wrong:* none; the web makes a nested heading here too, which D94 refuses.
9. **§19.5's "rows of the system's height (44 pt at the default size)"** is a premise: Task 4's first step measures a
   system list cell's height with one line of the body style at `.large`. If it is not 44, the builder stops and
   reports; the placement uses the measured height, never 44 written in.
10. **§19.11's `testSlashListPicksByReturn` "(the simulator's hardware keyboard)".** The UI tests run with the
    simulator's software keyboard up (`useKeyboard` taps its globe key; `ChipsUITests` sends `typeKey(.rightArrow,
    modifierFlags: [])` with it up). XCUITest's `typeText("\n")` reaches `shouldChangeTextIn` as the keyboard's Return,
    and `typeKey(.downArrow, modifierFlags: [])` is sent as a hardware key event; Task 7 measures that it reaches the
    line's key command first. Nothing about the simulator's keyboard setting changes. If the arrow is not delivered,
    the test picks by Return alone (`/h2`, the one row) and the arrows are hosted tests plus his hand check.
11. **Line numbers §19.5 cites that have moved** (read at `780df7fe`): `loadView` is `DocumentViewController.swift:518`
    (§19 says `:473`), `line(_:shouldReplace:with:)` `:1740` (`:1309-1314`), `lineTextDidChange` `:1754` (`:1323`),
    `followKeyboard` `:2296` (`:1865`), `revealCaret` `:2310` (`:1879`), `flatten` `:2105` (`:1674`);
    `LineTextView.replaceSoon` `:160` (`:125`), `insertText` `:198` (`:163`), `keyCommands` `:331-343` (`:296-308`);
    the web's `/` controller `page-editor.tsx:3020-3071` (`:3021-3073`). What they say holds.
12. **§19.5's VoiceOver "its badge as the value"**: a `/` row has no badge (titles only, the web's phone hides the
    badge). The row's `secondary` text is kept in `CaretList.Row` for `@` (1f.3b) and is nil for every `/` row.
13. **D77's phone half is overruled by the controller (2026-12-10), and §19.5's "Horizontally compact" and §19.16's
    gap "The compact list" with it.** The user's standing rule for this app: the native UI keeps the web phone app's
    arrangement, rebuilt with native components; "native wins" decides how a control looks and behaves, not where it
    goes. The web's phone menu is a panel at the `/`, not a strip on the keyboard, so the app's is too, at every width:
    one placement, the web's (`suggestion-menu-placement.ts`), with the web's phone figures at compact width and its
    desktop figures at regular width (Correction 15). D77's other half stands: a view the document owns, never first
    responder; the line keeps the keyboard and its marked text. Nothing joins the bottom inset; `followKeyboard` and
    `revealCaret` are unchanged. *Cost if wrong:* the strip is one placement branch and its share of the bottom inset,
    about one task, to add later.
14. **§19.5's "closes only on a scroll he makes (`scrollViewWillBeginDragging`)" is overruled the same way.** The web's
    menu is positioned by floating-ui's `autoUpdate` (BlockNote's `useUIElementPositioning`) and is closed by no
    scroll, his or the page's: it moves with its query and is placed again on each scroll. The panel is laid out in the
    list's content coordinates, so it moves with its line, and is placed again (below or above, its height, clamped
    inside) at each `scrollViewDidScroll` while open, at every width (Task 4). *Cost if wrong:* a panel that rides off
    the top of the screen with its line where §19.5 closed it; one call in `scrollViewWillBeginDragging`.
15. **§19.5's sizes ("at most 8 rows", "the phone shows 2.5 rows", "iPad's list grows to 360 pt") give way to the web's
    figures, by width as the web's differ** (`styles.css:217`, `:232-236`, its phone below 900 px): at compact width
    `min(280, width - 40)` wide and at most `min(380, half the visible height)` tall; at regular width 280 wide and at
    most 420 tall; at both, at most the room the web's placement leaves (`MAX_HEIGHT` 600, the padding of 10 on every
    side, the keyboard below). Rows are the system list cell's height at both widths (the web's desktop rows are 34 px
    for a pointer; the app's iPad is touched). **At the accessibility sizes** (the web has none) the width is
    `min(360, width - 40)` and the height cap is at least 2.5 rows (`max(cap, 2.5 × row)`), still within half the
    visible height at compact width and within the room. *Cost if wrong:* a constant each.

## Rulings (where §19 is silent; the controller may overrule any)

1. **The placement is pinned by hand-written cases from the web's constants, not by shared cases exported from the
   web.** `suggestionMenuMiddleware` is not a pure function: it is floating-ui middleware that measures overflow
   through the browser's platform (`platform.detectOverflow`, the clipping rect of the DOM). Exporting cases would mean
   running it in node against a fake platform written for the export, which tests the fake, not the browser; and Task
   1's pull request would grow by a fake DOM. `CaretListPlacement.frame` is ported from the middleware's rules and
   constants (`OFFSET` 10, `PADDING` 10, `MIN_HEIGHT` 300, `MAX_HEIGHT` 600, `bottom-start`, `shift()` with no
   padding, `size()`'s room) and from `styles.css`' widths and caps, each case's numbers worked by hand in Task 4.
   *Cost if wrong:* a difference from the web's placement in an edge (the shift, the flip) goes unseen until his hand
   check.
2. **Titles only**: no icons and no group labels. §19.5 says "titles only"; the web draws an icon per row and
   BlockNote's group labels. *Cost if wrong:* nine SF Symbols as the cells' images, and section headers.
3. **When the query lists nothing the list is hidden, not closed, and Return is the line's.** BlockNote shows `No items
   found` and eats Enter with no items; an empty panel saying nothing is the app's word to invent or a fault to see,
   and a dead Return with nothing on screen is worse. The list closes by BlockNote's rule (more than 3 characters typed past the last query
   that listed an item). *Cost if wrong:* `/xyz` then Return splits the line, keeping `/xyz`, where the web does nothing.
4. **Picking the kind an empty line already has removes the query and changes nothing else** (the web's `updateBlock`
   with the same type). `setKind` refuses the same kind, as Aa needs; the pick does not call it then. *Cost if wrong:*
   none.
5. **A refused row** (Correction 8) is drawn with the system's disabled cell state, is not highlighted by ↑ and ↓
   (they skip it, wrapping), takes no tap, and its VoiceOver traits hold `.notEnabled`. With every listed row refused,
   Return does nothing and the list stays. *Cost if wrong:* a dimmed row he cannot pick, on a nested line only.
6. **The highlight** is the system list cell's selected look. It starts on the first row that can be picked and goes
   back there at every change of the query (BlockNote resets its index to 0 on each query). ↑ and ↓ wrap, as
   BlockNote's do. *Cost if wrong:* none.
7. **Only a typed `/` opens the list** (Correction 4): one change whose words are exactly `/`, or a composition ending
   in `/`. A full-width `／` does not open it (the web's trigger is `/` only). *Cost if wrong:* he retypes `/`.
8. **A composition merged with a change held from outside opens no list** (`commitHeld`'s path), and an open list is
   read again after every redraw of the page; it closes when its `/` is no longer at its offset in its row. *Cost if
   wrong:* a `/` committed by pinyin just as the server changed the same line opens nothing.
9. **Close rules** (D78, BlockNote's): the line's selection not empty; the caret before the character after the `/`; the
   `/` gone from its offset; the caret in another row; the line ending editing; more than 3 characters past the last
   query that listed an item; Escape; another page shown or edited. **No scroll closes it**, his or the page's: it
   moves with its line (Correction 14). **A tap inside the query keeps the list**, read again up to the caret; the web
   closes its menu on any pointer transaction. *Cost if wrong:* a tap that should have closed the list leaves it open
   until he types on.
10. **A tap on a row while he composes** commits his composition first (`commitComposition`), then picks that row,
    removing everything from the `/` to the caret, his committed words included (BlockNote's `clearQuery` runs after the
    composition ends). Return while he composes only commits (D78); the list stays. ↑, ↓ and Escape while he composes
    are the input method's. *Cost if wrong:* a tapped kind made from a query he had not finished.
11. **The visible bounds the panel is placed in** are the collection view's frame less its `adjustedContentInset.top`
    (under the navigation bar), down to the frame's bottom; the keyboard's top (the keyboard guide's `minY`) limits
    the room below as the web's `bottomRoom` does (there is no bar yet, 1f.4, so nothing is added to it). "Half the
    visible height" (the web's `50vh`) is half of those bounds. The panel may cover the lines near the `/`, as the web's
    does; it never covers the `/`'s own line, by the 10-point offset. *Cost if wrong:* a constant or an inset.
12. **The look, one at every width** (the web's menu: `--bg`, `--shadow-float`, a 1 px `--line-soft` border, radius
    `--radius-block`): the panel on `UIBlurEffect(style: .systemMaterial)` (the notice's material,
    `NoticeView.swift:47`), corner radius 13, a 1-pixel border in `.separator`, the shadow `UIColor.black` at opacity
    0.15, radius 12, offset (0, 4). Rows: `UIListContentConfiguration.cell()`, the system list's plain appearance, no
    separators (the web's menu has none), clear background. *Cost if wrong:* a constant each.
13. **The list's collection view has the accessibility identifier `caretList`**, the app's first identifier, never
    spoken, so the UI tests find its rows apart from the page's list. *Cost if wrong:* none.
14. **The host is made at the first `/`, not at the page's first draw** (§19.9's M2 names building it hidden as the
    fallback if M2 misses 16 ms). *Cost if wrong:* the first list of a session a frame late.
15. **VoiceOver hears the count once, at open** (`announce`, the existing injectable). The line keeps VoiceOver's focus:
    no screen or layout change is posted with the list. *Cost if wrong:* no count while he filters.
16. **The UI tests write on the lines seed (3750) and put it back**, a class of their own in part `a` (`LinesUITests`
    and `LinesSeedUITests`, the other writers there, are in part `b`, so no two writers of 3750 share a part). *Cost if
    wrong:* none; a seed of its own is one more server.
17. **iPad and the Mac:** the same panel with the regular-width figures (Correction 15) by the window's size class
    (a trait change places it again), the hardware keys, a click on a row picks it. Proven: hosted tests with a regular
    size class override, and the Catalyst build. His: everything else (Task 11).

## Review Focus

The five input classes or failure modes §19 implies that the tasks' main tests would not otherwise exercise, the most
likely to bite a person first. Each is pinned by the named test, added to the task that owns the code.

1. **A list that takes a key it should leave.** With pinyin marked, ↑ ↓ and Return belong to the input method; once the
   `/` is deleted, Return must split the line again. A stale list eating his Return is the first thing he would hit.
   Pinned by `while_marked_the_arrows_escape_and_return_are_the_input_method_s` and
   `backspacing_the_slash_closes_the_list_and_return_splits_again` (Task 7).
2. **A pick that loses his words or changes the wrong line.** `Call /h2` must keep `Call ` and put a heading after it;
   a tap while composing must commit first. Pinned by `a_pick_in_a_line_with_words_keeps_them_and_puts_the_line_after`
   and `a_tap_while_he_composes_commits_then_picks` (Task 6).
3. **The panel covering the `/`'s own line, or running under the keyboard**, near the keyboard, on a narrow screen
   or at the accessibility sizes. Pinned by `the_panel_never_covers_the_slash_s_line_or_the_keyboard` (Task 4, on
   screen, at the top, the middle and the bottom of the room) and the pure cases `above_it_near_the_keyboard` and
   `the_accessibility_sizes_hold_two_and_a_half_rows` (Task 4).
4. **A list opening where nothing was typed**: pasted words, a change from outside, marked text, a to-do row, a
   composition merged with a held change. Pinned by `nothing_but_his_typed_slash_opens_the_list` (Task 5, one case per
   way in).
5. **Typing that pays for the list when it is closed.** Pinned by
   `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` (Task 5), and M1 turn about (Task 9).

---

## Tasks

### Task 1: The web: the `/` items lifted into `slash-items.ts`; `lists/slash.json`

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints): the tests are seen to fail in Step 2 and committed with the code.

**Files:**
- Create: `src/domain/slash-items.ts`
- Modify: `src/components/page-editor.tsx` (the `dictionary`'s `slash_menu` is `slashMenuWords`, `:187-190`; the `/`
  controller's `getItems`, `:3020-3071`, maps `slashItems(query, { onTemplate, smartNotesOn })` to its items by `key`;
  the app items' titles, aliases and groups come from `appSlashWords`; icons and `onItemClick`s stay in the file)
- Modify: `scripts/export-core-fixtures.ts` (a `lists/slash.json` block and one README line)
- Create: `tests/slash-items.test.ts`
- Create (generated): `fixtures/core/lists/slash.json`; regenerated: `fixtures/core/README.md`
- Create (Swift, test only): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/SlashCaseCountTests.swift`
  (`the_slash_cases_are_twenty_four`), and in `Fixtures.swift` `slashCases()` (`cases("lists/slash.json")`)

**Interfaces:**

```ts
// src/domain/slash-items.ts
import { filterSuggestionItems } from '@blocknote/core'
import { en } from '@blocknote/core/locales'

export type SlashKey =
  | 'task' | 'page' | 'link' | 'database' | 'button' | 'synced' | 'smart' | 'csv'
  | 'heading' | 'heading_2' | 'heading_3' | 'quote' | 'numbered_list' | 'bullet_list' | 'paragraph' | 'divider'
  | 'image' | 'file'
export type SlashItem = { key: SlashKey; title: string; aliases: readonly string[]; group: string }

/** BlockNote's slash words with the app's own (B4): a plain line is "Body", the divider "Separator". */
export const slashMenuWords: typeof en.slash_menu
/** The BlockNote 0.56 items the `/` menu keeps, in `getDefaultSlashMenuItems`' order. */
export const slashLibraryKeys: readonly ['heading', 'heading_2', 'heading_3', 'quote', 'numbered_list', 'bullet_list',
  'paragraph', 'divider', 'image', 'file']
/** The items Brian uses most, first, in this order. */
export const suggestedSlashKeys: readonly ['bullet_list', 'heading_2']
/** The app's own items' words (title, aliases, group), moved from `page-editor.tsx:3026-3069` character for character. */
export const appSlashWords: Record<'task' | 'page' | 'link' | 'database' | 'button' | 'synced' | 'smart' | 'csv',
  { title: string; aliases: readonly string[]; group: string }>
/** The `/` menu's items for `query`: the web's order (`page-editor.tsx:3071`), filtered by BlockNote's
 *  `filterSuggestionItems`. */
export function slashItems(query: string, options: { onTemplate: boolean; smartNotesOn: boolean }): SlashItem[]
```

**Rules:** `slashItems` builds `[task, ...(onTemplate ? [] : [page]), link, database, button, synced, ...(smartNotesOn &&
!onTemplate ? [smart] : []), ...suggested, ...rest, ...(onTemplate ? [] : [csv])]`, where `suggested` is
`suggestedSlashKeys` (group `Suggested`) and `rest` the other `slashLibraryKeys` in order (their own group), each
library item's `title`, `aliases`, `group` from `slashMenuWords[key]`; then `filterSuggestionItems(items, query)`
(BlockNote's own, imported: it and `en` load under `node --test`, measured in Step 1). **`page-editor.tsx`'s
`getItems` returns `slashItems(...).map(entry => itemOf[entry.key])`**, `itemOf: Record<SlashKey, …>` holding the app's
items as today (icon, `onItemClick`) and the library's from `getDefaultReactSlashMenuItems(editor)` found by `key`,
with `subtext: undefined`, the icon from `slashIcons`, group `Suggested` for the suggested two, and the Separator's
`insertSeparator` override, all as today. `Record<SlashKey, …>` makes the typecheck refuse a key without an item.

**The cases** (`lists/slash.json`): `{ name, query, onTemplate, items: [{ title, aliases }] }`, `slashItems(query, {
onTemplate, smartNotesOn: false })`. Twenty-four; the script asserts the count and, for each case, the titles among the
app's nine (in order) against this literal:

| name | query | onTemplate | the app's nine that remain |
|---|---|---|---|
| `everything` | `""` | false | Task, Bullet List, Heading 2, Heading 1, Heading 3, Quote, Numbered List, Body, Separator |
| `h` | `h` | false | Heading 2, Heading 1, Heading 3, Body, Separator |
| `head` | `head` | false | Heading 2, Heading 1, Heading 3 |
| `h2` | `h2` | false | Heading 2 |
| `heading-2-by-title` | `heading 2` | false | Heading 2 |
| `li` | `li` | false | Bullet List, Numbered List, Separator |
| `list` | `list` | false | Bullet List, Numbered List |
| `to` | `to` | false | Task, Separator |
| `task-in-chinese` | `任务` | false | Task |
| `task-upper-case` | `TASK` | false | Task |
| `separator-in-chinese` | `分隔线` | false | Separator |
| `three-dashes` | `---` | false | Separator |
| `hr` | `hr` | false | Separator |
| `body-in-chinese` | `正文` | false | Body |
| `body-by-title` | `Body` | false | Body |
| `text` | `text` | false | Body |
| `q` | `q` | false | Quote |
| `sub` | `sub` | false | Heading 2, Heading 3 |
| `p` | `p` | false | Body, Separator |
| `one` | `1` | false | Heading 1 |
| `a-space` | `" "` | false | Bullet List, Heading 2, Heading 1, Heading 3, Numbered List, Separator |
| `nothing` | `xyz` | false | (none) |
| `page` (the web's alone) | `page` | false | (none) |
| `template-p` | `p` | true | Body, Separator |

- [ ] **Step 1: Measure:** `node --input-type=module -e "import { filterSuggestionItems } from '@blocknote/core';
  import { en } from '@blocknote/core/locales'; console.log(typeof filterSuggestionItems, en.slash_menu.heading_2.title)"`
  prints `function Heading 2`. If either import fails under node, stop and report (the fallback, a port of the
  six-line filter, changes what "the web's own function" means and is the controller's call).
- [ ] **Step 2:** `tests/slash-items.test.ts`: the `everything` order for `onTemplate` false and true and
  `smartNotesOn` true and false (titles: `Task, Page, Link to page, Database, Button, Synced block, Bullet List,
  Heading 2, Heading 1, Heading 3, Quote, Numbered List, Body, Separator, Image, File, CSV` with both false; `Page` and
  `CSV` gone on a template; `Smart note` after `Synced block` only with smart notes on and not on a template);
  `slashMenuWords.paragraph` is `Body` with `body`, `text`, `正文` after BlockNote's; the filter's `h2` and `任务`.
  `npm test`: fails (the module does not exist).
- [ ] **Step 3:** The module; `page-editor.tsx` uses it. `npm test`, `npm run typecheck`. Expected: `# fail 0`, every
  existing test unchanged (counts quoted before and after).
- [ ] **Step 4:** The fixture block. `npm run fixtures`, both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only `?? fixtures/core/lists/slash.json` and
  ` M fixtures/core/README.md`.
- [ ] **Step 5:** The Core's count test, then the Core's `swift test`. Expected: passed, N one more than before.
- [ ] **Step 6: Look**: on port 3761 at 390 wide, `/` on a day page: the same rows in the same order as before the
  change, with their icons and groups; `/h2` lists `Heading 2` alone. Reported in the pull request.
- [ ] **Step 7: Commit** `feat(native): the slash items as pure functions, with their shared cases`.

**Order:** first; its own pull request, merged before Task 2 starts.

### Task 2: Core: `SlashList`

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/SlashList.swift`
- Create (tests): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/SlashListCaseTests.swift`

**Interfaces:**

Consumes: `NewBlock.Kind`; Task 1's `Fixtures.slashCases()`.

```swift
/// The `/` list's items the app makes (D79), in the web's order with its words (`src/domain/slash-items.ts`).
public enum SlashList {
  public struct Item: Hashable, Sendable {
    public let title: String
    public let aliases: [String]
    /// What a pick makes: `.todo` for Task, `.numbered(start: nil)`, `.divider` for Separator.
    public let kind: NewBlock.Kind
  }
  /// The nine, in order.
  public static let all: [Item]
  /// BlockNote's `filterSuggestionItems`: every item whose title or any alias, lowercased, holds `query` lowercased,
  /// compared by UTF-16 code units; all nine for `""`.
  public static func items(query: String) -> [Item]
}
```

**Values** (`all`, in order; aliases verbatim): Task `[todo, task, 任务]` .todo; Bullet List `[ul, li, list,
bulletlist, bullet list]` .bullet; Heading 2 `[h2, heading2, subheading]` .heading(level: 2); Heading 1 `[h, heading1,
h1]` .heading(level: 1); Heading 3 `[h3, heading3, subheading]` .heading(level: 3); Quote `[quotation, blockquote, bq]`
.quote; Numbered List `[ol, li, list, numberedlist, numbered list]` .numbered(start: nil); Body `[p, paragraph, body,
text, 正文]` .paragraph; Separator `[divider, hr, line, horizontal rule, separator, ---, 分隔线]` .divider.

**Tests** (Swift Testing):
- `every_slash_case_lists_the_web_s_items_the_app_makes` (`@Test(arguments:)` over `slashCases()`): `items(query:)`'s
  titles equal the case's titles filtered to the nine's, in order; each such item's aliases equal the case's.
- `the_nine_are_the_web_s_with_their_aliases`: `all` equals the `everything` case's subset, titles and aliases.
- `each_item_makes_its_kind`: the kinds above, in order.
- `the_query_is_not_trimmed`: `items(query: " ")` titles are the `a-space` row of Task 1's table.

- [ ] **Step 1:** The tests. `swift test`: fails to compile. **Commit** `test(native): the slash list, from the web's
  cases (red)`.
- [ ] **Step 2:** The code. `swift test`: passed. **Commit** `feat(native): the slash list in the Core`.

### Task 3: Core: `setKind` with `canHoldHeading`, and the pick

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/EditablePage+Kinds.swift`
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/EditablePage+Shortcuts.swift` (the kind change at
  `:26-37` becomes a call to `changeKind(at:to:)`; `makeDivider(of:at:)` gains `replacing:`, internal)
- Create (tests): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/SetKindTests.swift`, `SlashPickTests.swift`

**Interfaces:**

Consumes: `NewBlock.make`, `InlineContent.replace`, `EditablePage.editablePath(of:)`, `modifySiblings`, `makeID`.

```swift
extension EditablePage {
  /// A line's kind changed in place (the shortcut, `/` and Aa, §19.5): its id, words and nested lines kept, its colours
  /// and alignment kept where the new kind has them, `taskId` `editor-task:<id>` and the page's role and plan date for a
  /// to-do. Nil, the page unchanged, when refused: the page unreadable, the block not a line of the page, a to-do (D90),
  /// the kind it has (a heading by level, a numbered line whatever its start), `.divider`, or a heading where
  /// `canHoldHeading` fails (the line has a parent or nested lines, D94).
  @discardableResult public mutating func setKind(_ kind: NewBlock.Kind, of block: String) -> Block?

  /// Whether picking `kind` from the `/` list in `block` is allowed once `range` (the `/` and the query) is removed:
  /// false for a to-do, a range that does not start at a `/`, and a heading that would have a parent or nested lines
  /// (replacing: the line's; inserting: the line's parent).
  public func canPick(_ kind: NewBlock.Kind, in block: String, removing range: Range<Int>) -> Bool

  /// A `/` item picked (BlockNote's `clearQuery`, then `insertOrUpdateBlockForSlashMenu` or `insertSeparator`): `range`
  /// removed from the line; then, when the line holds no words, it becomes `kind` (the same kind: nothing more),
  /// otherwise a new empty line of `kind` goes right after it, as its next sibling; a divider replaces an empty line
  /// keeping its nested lines, or goes after a line with words, and the caret goes to the next line when that is an
  /// empty paragraph with nothing nested, else to a new paragraph after the divider. Returns the caret (offset 0 of the
  /// line changed or made); nil, the page unchanged, when `canPick` says no.
  public mutating func pick(_ kind: NewBlock.Kind, in block: String, removing range: Range<Int>) -> Caret?

  /// The web's Aa rule: a heading only at the top level, with no lines under it.
  func canHoldHeading(at path: Path) -> Bool
  /// The kind change itself, unchecked (the typed shortcut keeps the web's input rule, which does not check).
  mutating func changeKind(at path: Path, to kind: NewBlock.Kind)
}
```

**Rules:** "holds no words" is `InlineContent(content).isEmpty` (a chip counts as words, as BlockNote's content length
does). A new line's id is `makeID()`, its content `[]`, made by `NewBlock.make(kind, id:, content: .array([]),
pageDate:)`. Every pick sets `changed`, clears `lastShortcut`. The `/` is UTF-16 unit `0x2F` at `range.lowerBound`.

**Tests** (`SetKindTests`; a day page on 2026-11-26 unless named; `p` a paragraph `Plan` with `textColor` red and a
nested `c`; `n` a bullet nested under `b`; `t` a to-do; `h` a heading of level 2):
- `a_line_becomes_each_kind_keeping_its_words_colours_and_nested_lines`: `p` to `.bullet`, `.numbered(start: nil)`,
  `.quote`, `.paragraph` (from `.bullet`): type changed, words `Plan`, `textColor` red, children `[c]`, id `p`.
- `a_line_made_a_to_do_gets_the_editor_s_task_id`: `p` to `.todo`: `taskId` `editor-task:p`, `role` `plan`,
  `planDate` `2026-11-26`; on a page with no date, `role` `reference`, `planDate` `""`.
- `a_to_do_turns_into_nothing`: `t` to each other kind: nil, `document` unchanged.
- `the_kind_a_line_has_is_refused`: `p` to `.paragraph`, `h` to `.heading(level: 2)`, a numbered line with `start` 3 to
  `.numbered(start: nil)`: nil; `h` to `.heading(level: 1)`: a heading of level 1.
- `a_heading_needs_the_top_level_and_no_nested_lines`: `n` to `.heading(level: 2)`: nil; `b` (has `n`): nil; a
  top-level bullet with none: a heading.
- `a_divider_is_no_kind_to_set`: `p` to `.divider`: nil.
- `the_typed_shortcut_still_makes_a_nested_heading` (the web's input rule): `## ` typed in a nested paragraph: a heading
  of level 2, nested.
- `an_unreadable_page_or_an_unknown_line_changes_nothing`.

**Tests** (`SlashPickTests`; `makeID` answering `n1`, `n2`, …; `a` a paragraph `/h2`; `b` a paragraph `Call /h2`; `g`
a bullet `Garden` with a nested bullet `d` `/h1` and a nested bullet `s` `Basil /h1`; `e` an empty paragraph after `b`;
`k` a top-level bullet `/h1` with a nested line; `t` a to-do `/h2`):
- `picking_in_a_line_of_only_the_query_changes_the_line`: `pick(.heading(level: 2), in: "a", removing: 0..<3)`: `a` a
  heading of level 2, content `[]`; caret `(a, 0)`.
- `a_pick_in_a_line_with_words_keeps_them_and_puts_the_line_after` (Review Focus 2): `pick(.heading(level: 2), in: "b",
  removing: 5..<8)`: `b` a paragraph `Call ` (its space kept); `n1` a heading of level 2, content `[]`, right after `b`;
  caret `(n1, 0)`.
- `a_task_replaces_an_empty_line_keeping_its_id`: `.todo` in `a`: `a` a to-do, `taskId` `editor-task:a`, `role` `plan`,
  `planDate` `2026-11-26`; caret `(a, 0)`.
- `a_task_after_words_is_a_new_to_do`: `.todo` in `b`: `n1` a to-do, `taskId` `editor-task:n1`; `b` `Call `.
- `the_kind_the_line_has_only_removes_the_query`: `a` holding `/p`, `.paragraph`, `0..<2`: `a` an empty paragraph,
  the document changed; caret `(a, 0)`.
- `a_separator_replaces_an_empty_line_and_the_caret_goes_below`: `a` holding `/sep`, `.divider`, `0..<4`: `n1` a
  divider in `a`'s place; `b` holds words, so `n2` a new empty paragraph after it; caret `(n2, 0)`. With `a` followed
  by an empty paragraph: no new paragraph; caret on that one.
- `a_separator_after_words_goes_after_the_line`: `b` holding `Call /---`, `5..<9`: `b` `Call `, `n1` a divider, then
  `e` (empty) takes the caret `(e, 0)`.
- `a_heading_is_refused_in_a_nested_line`: `d`, `.heading(level: 1)`, `0..<3`: `canPick` false; `pick` nil, document
  unchanged. `canPick(.quote, …)` true.
- `a_heading_after_words_in_a_nested_line_is_refused`: `s`, `.heading(level: 1)`, `6..<9`: false.
- `a_heading_replacing_a_line_with_nested_lines_is_refused_and_after_words_it_is_not`: `k`, `0..<3`: false; a
  top-level `Garden /h1` with nested lines, `7..<10`: true, the heading put after it at the top level.
- `the_range_must_start_at_a_slash`: `b`, `4..<8`: nil.
- `a_to_do_takes_no_pick`: `t`: `canPick` false for every kind; `pick` nil.
- `a_chip_counts_as_words`: a line of a date chip then `/q`: `.quote` inserts after it.
- `a_numbered_line_starts_at_one`: the new numbered line has no `start`.

- [ ] **Step 1:** The tests. `swift test`: fails to compile. **Commit** `test(native): a line's kind set, and the slash
  pick (red)`.
- [ ] **Step 2:** The code. `swift test`: passed; `ShortcutTests` unchanged (counts quoted before and after).
  **Commit** `feat(native): setKind with canHoldHeading, and the slash pick, in the Core`.

### Task 4: Editor: `CaretList`, its host in the collection view, the panel at the `/` by the web's placement

Proven here: the host, the panel's frame by the web's rules at a phone's and a wide window's width, against the keyboard
layout guide (whatever the hosted window's keyboard), its following the line as the page scrolls, the highlight, a
row's tap by the delegate. Not here: a real keyboard (Task 6's UI test), iPad and the Mac (Task 11).

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/CaretListPlacement.swift` (CoreGraphics only)
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/CaretList.swift`
- Modify: `DocumentViewController.swift` (`caretList`, `showCaretList(_:anchor:in:onPick:)`, `hideCaretList()`,
  `caretListPlacements`; `placeCaretList()` called at a show, in `viewDidLayoutSubviews` and from `ListTouches`' new
  `scrollViewDidScroll` while the list is shown; the host kept the collection view's last subview)
- Modify: `native/Tests/DraftSuggestionTests.swift` (carried from 1f.3a, the list's delegate being touched here: in
  `the_slot_he_is_in_stays_and_the_suggestion_follows_it`, the read after the fixed `settled` becomes `try await soon {
  abs(after() - before) <= 1 }`)
- Modify: `docs/design/native-system.md` ("Views built because the system has none" gains **The list at the caret**:
  the web's menu as a panel at the `/` at every width, its placement and figures, its material and rows, never first
  responder, moving with its line)
- Create (tests): `Tests/DaythreadEditorTests/CaretListPlacementTests.swift` (pure), `Tests/DaythreadEditorTests/
  CaretListTests.swift` (on screen)

**Interfaces:**

```swift
// CaretListPlacement.swift: import CoreGraphics only.
/// The web's `/` menu placement (`suggestion-menu-placement.ts`) and sizes (`styles.css:217`, `:232-236`), ported
/// (Ruling 1, Correction 15).
enum CaretListPlacement {
  /// The web's phone layout below this width (`@media (max-width: 899px)`).
  static let wideFrom: CGFloat = 900
  static let width: CGFloat = 280
  static let widthAtAccessibilitySizes: CGFloat = 360
  /// `calc(100vw - 40px)`.
  static let sideRoom: CGFloat = 40
  /// `max-height: min(380px, 50vh)` under 900; `420px` from it.
  static let phoneMaxHeight: CGFloat = 380
  static let wideMaxHeight: CGFloat = 420
  static let rowsAtAccessibilitySizes: CGFloat = 2.5
  /// `OFFSET`, `PADDING`, `MIN_HEIGHT`, `MAX_HEIGHT`.
  static let offset: CGFloat = 10
  static let padding: CGFloat = 10
  static let roomWanted: CGFloat = 300
  static let maxHeight: CGFloat = 600
  /// The panel's frame in the visible bounds' coordinates. `anchor` is the union of the line's rects from the `/` to
  /// the caret; `bounds` the visible bounds (Ruling 11); `keyboardTop` the keyboard guide's top in the same coordinates.
  static func frame(
    rows: Int, rowHeight: CGFloat, accessibilitySizes: Bool, anchor: CGRect, bounds: CGRect, keyboardTop: CGFloat,
    rightToLeft: Bool) -> CGRect
}

// CaretList.swift
/// The list at the caret: a view the document owns, never first responder (D77's standing half). A system list of rows,
/// the highlighted one drawn selected, on a panel.
@MainActor final class CaretList: UIView {
  struct Row: Hashable, Sendable {
    let title: String
    /// The trailing text of a row (`@`'s badge, 1f.3b); nil for every `/` row.
    let secondary: String?
    let pickable: Bool
  }
  /// The list's own collection view; accessibility identifier `caretList` (Ruling 13).
  let list: UICollectionView
  /// A tap on a row that can be picked: its index in `rows`.
  var onPick: ((Int) -> Void)?
  private(set) var rows: [Row]
  /// The highlighted row's index in `rows`; nil when no row can be picked.
  private(set) var highlighted: Int?
  /// Snapshot applies (tests).
  private(set) var applies: Int
  /// Shows `rows`, applying a snapshot only when they changed; the highlight goes to the first row that can be picked.
  func show(_ rows: [Row])
  /// The next row that can be picked that way, wrapping; the row scrolled into view as little as it can.
  func move(_ direction: LineTextView.Direction)
  /// One row's height at the current traits: a system list cell holding one line, measured, cached per size category.
  var rowHeight: CGFloat { get }
}

// DocumentViewController
/// The list at the caret, made at its first show (Ruling 14); nil until then.
private(set) var caretList: CaretList?
/// How many times the list was placed (tests bound it).
private(set) var caretListPlacements: Int
/// Shows `rows` at `anchor` (UTF-16, from the `/` to the caret) of `line`; no rows hides the view, which stays made.
func showCaretList(_ rows: [CaretList.Row], anchor: NSRange, in line: LineTextView, onPick: @escaping (Int) -> Void)
func hideCaretList()
```

**Rules of `frame`** (the web's middleware and CSS): `wide = bounds.width >= 900`; width `min(accessibilitySizes ? 360 :
280, bounds.width - 40)`; cap `wide ? 420 : min(380, bounds.height / 2)`, at the accessibility sizes `max(cap, 2.5 ×
rowHeight)` and, under 900, still at most `bounds.height / 2`; `h = min(rows × rowHeight, cap, 600)`. Below: `y =
anchor.maxY + 10`; `roomBelow = min(bounds.maxY, keyboardTop) - 10 - y`; `roomAbove = anchor.minY - 10 - (bounds.minY
+ 10)`. When `roomBelow < 300` and `roomAbove > roomBelow`: above, height `min(h, roomAbove)`, `y = anchor.minY - 10 -
height`; else height `min(h, max(0, roomBelow))`. `x = rightToLeft ? anchor.maxX - width : anchor.minX`, clamped to
`[bounds.minX, bounds.maxX - width]` (`shift()` with no padding). No rows: `.zero`.

**Rules of the host:** a subview of `collectionView` placed by its `frame` (no constraints), in the collection view's
bounds coordinates: `frame(...)` offset by `contentOffset`, so it moves with its line between placements.
`placeCaretList()` (counts `caretListPlacements`): the anchor is the union of `line.selectionRects(for:)` over `anchor`,
converted to the collection view and then to the visible bounds; `bounds` the collection view's bounds less
`adjustedContentInset.top` at the top, in the same coordinates; `keyboardTop` the keyboard guide's `layoutFrame.minY` in
them; `accessibilitySizes` the content size category's `isAccessibilityCategory`; `rightToLeft` the line's
`effectiveUserInterfaceLayoutDirection`. It runs at a show, in `viewDidLayoutSubviews` and in `scrollViewDidScroll`, the
latter two only while the list is shown (one `slash`/shown check otherwise). In `viewDidLayoutSubviews`,
`bringSubviewToFront` when the host is not the last subview (hit-testing follows the subviews' order, not `zPosition`).
**No inset, no offset:** `followKeyboard` and `revealCaret` are not touched. Rows: `UIListContentConfiguration.cell()`
with `text` (and `.valueCell()` with `secondaryText` when `secondary` is set); `UIBackgroundConfiguration
.listPlainCell()` with a clear colour; a refused row's configuration updated for a state with `isDisabled` true; the
list's layout a plain list with no separators; `shouldSelectItemAt` true only for a row that can be picked;
`didSelectItemAt` calls `onPick` and deselects. The list never becomes first responder (`allowsFocus` false,
`selectionFollowsFocus` false). The look is Ruling 12's.

- [ ] **Step 1: Measure first** (Correction 9; an uncommitted hosted probe): a `UICollectionViewListCell` with
  `UIListContentConfiguration.cell()` text `Heading 2` at `.large` in a 280-wide list, its `systemLayoutSizeFitting`
  height; and at `.accessibilityExtraExtraExtraLarge` in a 350-wide list. Recorded. Not 44 at `.large`: stop and
  report.

**Tests** (`CaretListPlacementTests`, pure; row height 44 and rows 9 unless named; worked from the rules above):
- At a phone's width, bounds (0, 100, 390, 744), keyboardTop 508:
  - `below_the_slash`: anchor (16, 200, 30, 22): (16, 232, 280, 266) (cap 372, room below 266, more than above).
  - `above_it_near_the_keyboard` (Review Focus 3): anchor (16, 450, 30, 22): (16, 110, 280, 330).
  - `shifted_inside_at_the_right_edge`: anchor (300, 200, 30, 22): x 110.
  - `a_narrow_screen_keeps_twenty_points_each_side`: bounds width 300: width 260.
  - `two_rows_are_two`: rows 2: height 88.
  - `the_accessibility_sizes_hold_two_and_a_half_rows` (Review Focus 3): row height 100, accessibility sizes: (16, 232,
    350, 266); with keyboardTop 844 (no keyboard): height 372, at least 2.5 rows and at most half the bounds.
- At a wide window's, bounds (0, 50, 1024, 718), keyboardTop 768:
  - `wide_below_the_slash`: anchor (100, 200, 2, 22): (100, 232, 280, 396).
  - `wide_above_it_near_the_bottom`: anchor (100, 600, 2, 22): (100, 194, 280, 396).
  - `wide_shifted_inside`: anchor (900, 200, 2, 22): x 744.
  - `right_to_left_ends_at_the_slash`: anchor (500, 200, 2, 22): x 222.
  - `a_docked_keyboard_leaves_it_below_with_less_room`: keyboardTop 400: (100, 232, 280, 158).
  - `wide_at_the_accessibility_sizes`: row height 100: (100, 232, 360, 420).
- `an_ipad_in_portrait_takes_the_phone_s_figures`: bounds (0, 50, 820, 1130), keyboardTop 1180, anchor (100, 200, 2,
  22): (100, 232, 280, 380) (under 900: the 380 cap).
- `no_rows_no_frame`: rows 0: `.zero`.

**Tests** (`CaretListTests`, on screen; `Screen.editing` 390×844 unless named, rows `a` `Walk`, `b` `/`, focus `b` at
1; the nine rows from `SlashList.all`'s titles, all pickable unless named; shown with anchor (0, 1) of `b`):
- `the_list_is_made_at_its_first_show_and_never_takes_the_keyboard`: `caretList` nil; shown: not nil, its superview
  the collection view, `b`'s line still first responder, neither the host nor its list first responder.
- `the_panel_is_placed_by_the_web_s_rule`: its frame less `contentOffset`, in the visible bounds' coordinates, equals
  `CaretListPlacement.frame(...)` from the inputs read off the screen (within 0.5); width 280; `rowHeight` the Step 1
  figure.
- `the_panel_never_covers_the_slash_s_line_or_the_keyboard` (Review Focus 3): a page of 40 lines, `b` the line shown
  at the top, the middle and the bottom of the visible bounds in turn (scrolled there without animation): each time the
  panel is wholly below `b`'s anchor rect plus 10 or wholly above it less 10 (within 0.5), and its `maxY` at most the
  keyboard guide's top less 10.
- `the_list_stays_in_front_of_the_rows`: shown; Return in `a` three times (new rows); after layout the host is the
  collection view's last subview.
- `it_moves_with_its_line_as_the_page_scrolls` (Correction 14): with 40 lines, `setContentOffset` by 40 without
  animation: after the scroll's `scrollViewDidScroll`, the frame is `frame(...)` again for the new bounds; the list
  still shown; the page's `scrollViewWillBeginDragging` (`ListTouches`) closes nothing.
- `it_stays_at_the_slash_as_the_query_grows`: `head` typed after `/` and shown again with anchor (0, 5): `minX`
  unchanged.
- `a_wide_window_takes_the_desktop_figures_and_a_narrower_one_the_phone_s`: 1024×768: height `min(396, 420, room)`;
  the window made 390 wide while shown: after layout, placed again with the phone's figures.
- `nothing_moves_the_page_s_inset`: `contentInset.bottom` the same before the show, while shown and after the hide.
- `hiding_hides_it`: the host hidden; a scroll then places nothing (`caretListPlacements` unchanged).
- `a_scroll_with_no_list_places_nothing`: on a fresh screen, a scroll: `caretList` nil, `caretListPlacements` 0.
- `the_highlight_starts_on_the_first_row_it_can_and_wraps`: rows A (refused), B, C: `highlighted` 1; `move(.down)` 2;
  `move(.down)` 1; `move(.up)` 2.
- `the_same_rows_apply_nothing`: shown twice with the same rows: `applies` unchanged; with other rows: one more.
- `a_tap_hands_the_row_s_index_and_a_refused_row_takes_none`: the delegate's select at item 1: `onPick` got 1; at a
  refused row `shouldSelectItemAt` false.
- `a_refused_row_is_drawn_disabled`: the refused row's cell's content configuration equals the system's `.cell()`
  updated for a disabled state, with its title.

- [ ] **Step 2:** The tests. The editor's `swift test` and the hosted command fail to compile. **Commit**
  `test(native): the list at the caret, placed as the web places it (red)`.
- [ ] **Step 3:** The code. `CaretListPlacementTests` (`swift test`), `CaretListTests`, all `DaythreadEditorTests`
  (counts quoted), `DraftSuggestionTests` and `-only-testing:DaythreadTests` (counts quoted), the Catalyst build.
  **Commit** `feat(native): the list at the caret, a panel at the slash`.

### Task 5: Editor: `/` opens the list, the paste flag, and the close rules

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/SlashTrigger.swift` (Foundation only)
- Modify: `DocumentViewController.swift` (`TypedRead`, `lastRead` stored by `absorb` and marked by `read` when it ends
  a composition; `SlashState`, `slash`, `slashOpening(in:after:)`, the open, `readSlash(in:)` on each change and
  selection change and after each redraw, `closeSlash()`, `slashFilterRuns`; `lineDidEndEditing`, `edit(page:…)`,
  `show(page:…)` close it)
- Modify: `Cells/LineTextView.swift` (`changeIsPasted`; `whilePasting(_:)` around `super.paste`, around
  `replacePending`'s `replace`; `flatten` sets it through `whilePasting` too)
- Create (tests): `Tests/DaythreadEditorTests/SlashTriggerTests.swift` (pure), `Tests/DaythreadEditorTests/
  SlashOpenTests.swift` (on screen)

**Interfaces:**

Consumes: Task 2's `SlashList`; Task 3's `canPick`; Task 4's `showCaretList`, `hideCaretList`.

```swift
// SlashTrigger.swift: import Foundation only.
/// Where a change he made opens the `/` list (Correction 4).
enum SlashTrigger {
  /// The UTF-16 offset of the `/` in `words` (the line's words after the change), or nil. `inserted` went in at
  /// `start`; `caret` is the selection after it. Typed: `inserted` is exactly "/". Ending a composition: `inserted`'s
  /// last character is "/". Either way `caret` is empty and right after `inserted`, and `words` holds "/" just before it.
  static func trigger(inserted: String, at start: Int, endsComposition: Bool, words: String, caret: NSRange) -> Int?
}

// DocumentViewController
/// The last change `absorb` gave the page from a line, for the `/` check, which consumes it.
struct TypedRead: Equatable { let row: String; let start: Int; let inserted: String; var endsComposition: Bool }
/// The `/` list open in a row: its `/`'s offset, the query read last, the UTF-16 length of the last query that listed
/// an item, and the items listed.
struct SlashState: Equatable {
  let row: String; let trigger: Int; var query: String; var usefulLength: Int; var items: [SlashList.Item]
}
private(set) var slash: SlashState?
/// Times the filter ran (tests).
private(set) var slashFilterRuns: Int
/// Where `read` opens the list in `line` (the `/`'s offset), or nil; no side effect, and no read of the page: the gates
/// of Global Constraints' "keystroke path", in that order.
func slashOpening(in line: LineTextView, after read: TypedRead) -> Int?
/// Closes the list and hides the host (Ruling 9's rules call it).
func closeSlash()

// LineTextView
/// True while words come in by a paste or a drop's cleaning: no list opens from them.
private(set) var changeIsPasted: Bool
/// Runs `body` with `changeIsPasted` set.
func whilePasting(_ body: () -> Void)
```

**Rules:** `lineTextDidChange`: after `read(line)`, when `slash` is nil, `lastRead` is taken (set to nil) and, if
`slashOpening` answers an offset, the list opens: `slash` made with the empty query, `announce` is Task 8's,
`showCaretList(rows, anchor: trigger..<caret, in: line)` with every item and `pickable` from `canPick(item.kind, in: row, removing: trigger..<caret)`.
When `slash` is set: `readSlash(in:)` (Ruling 9): closes on any rule; else the query is the words from `trigger + 1` to
the caret, read only while nothing is marked (while marked, the rows stay as they are, Ruling 10); `SlashList.items`
(count `slashFilterRuns`); when it lists something, `usefulLength` is the query's UTF-16 length, else the list closes
once the query is more than 3 longer than `usefulLength`, and is hidden until then (Ruling 3). `slashOpening`'s gates:
`!line.isMarkingText`, `!line.isGivingUpKeyboard`, `!leavingPage`, `!committingFromOutside`, `!line.changeIsPasted`,
`line.isFirstResponder`, `editableIDs.contains(row)`, the row's kind not `.todo` (`rowsByID`), then
`SlashTrigger.trigger`. A composition ending through `commitHeld` stores no `TypedRead` (Ruling 8).

**Tests** (`SlashTriggerTests`, pure; `caret` empty unless named):
- `a_typed_slash_at_the_start`: inserted `/` at 0 in `/`, caret 1: 0.
- `a_typed_slash_after_words`: at 5 in `Call /`, caret 6: 5.
- `a_typed_slash_inside_a_word`: at 1 in `a/b`, caret 2: 1.
- `other_words_open_nothing`: `a`; `//`; `x/` not ending a composition (an autocorrected word, Ruling 7); full-width
  `／`: nil.
- `a_composition_ending_in_a_slash`: `你/` at 0, ending a composition, caret 2: 1; `你` ending one: nil.
- `a_selection_or_a_caret_elsewhere_opens_nothing`: caret length 1; caret 0 after `/` at 0: nil.

**Tests** (`SlashOpenTests`, on screen; rows `p` empty paragraph, `w` paragraph `Call`, `t` a to-do `Pay`, `g` a bullet
`Garden` with nested `n` `Basil`):
- `typing_a_slash_opens_the_nine`: `/` typed (`insertText`) in `p`: `slash?.trigger` 0, the host shown, its rows' titles
  the nine in order, all pickable.
- `the_query_filters_the_rows`: then `h`: `Heading 2, Heading 1, Heading 3, Body, Separator`; then `ead`: the three
  headings.
- `in_a_nested_line_the_headings_are_refused`: `/` at `n`'s end (`Basil/`): the three heading rows not pickable, the
  rest pickable; the highlight on `Task`.
- `nothing_but_his_typed_slash_opens_the_list` (Review Focus 4; one `@Test(arguments:)` case each, `slash` nil and
  `caretList` nil after): `/` typed in `t`; `setMarkedText("/")` in `p` (no list while marked); words `a\n/` given by
  the delegate's `shouldChangeTextIn` (they need cleaning, so `replaceSoon`), once `Screen.wait` sees them in;
  `whilePasting { insertText("/") }`; `replace(document:in:)` giving `p` the words `/` with the caret in `p`; a
  composition in `p` ending in `/` while a `replace` was held (`commitHeld`).
- `a_pinyin_commit_ending_in_a_slash_opens_it`: `setMarkedText("你/")`, then `unmarkText()`: open, `trigger` 1.
- `a_composition_in_the_query_keeps_the_rows_until_it_commits`: `/h` open; `setMarkedText("e")`: rows unchanged;
  `unmarkText()`: rows for `he` (the three headings).
- `deleting_the_slash_closes_it`: `/h`, two `deleteBackward()`: `slash` nil, host hidden.
- `a_selection_closes_it`: `/h`, `selectedRange` (0, 2): closed.
- `the_caret_in_another_line_closes_it`: `/` in `p`, focus `w`: closed.
- `a_tap_inside_the_query_reads_it_again` (Ruling 9): `/head`, caret to 2: open, rows for `h`.
- `four_past_the_last_useful_query_closes_it` (Ruling 3): `/h2` then `xyz`: hidden, open; then `w` (4 past): closed;
  `slash` nil.
- `ending_editing_closes_it`: `/`, the line resigns: closed.
- `an_outside_change_that_moves_the_slash_closes_it`: `/` in `p` open; `replace(document:in:)` giving `p` the words
  `x/` with no caret change: closed (the `/` not at 0).
- `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` (Review Focus 5; the count rule): 20
  characters `and then` typed in `w` on a fresh screen: `caretList` nil, `slashFilterRuns` 0, `caretListPlacements` 0.
  Then a list opened and closed: 20 more: `applies`, `caretListPlacements`, `slashFilterRuns` unchanged.

- [ ] **Step 1:** The tests. Both commands fail to compile. **Commit** `test(native): slash opens the list, and closes
  it by BlockNote's rules (red)`.
- [ ] **Step 2:** The code. `SlashTriggerTests` (`swift test`), `SlashOpenTests`, all `DaythreadEditorTests` (counts
  quoted), the Catalyst build. **Commit** `feat(native): slash opens the list at the caret`.

### Task 6: Editor and app: a row picked, and its real-touch test

**Files:**
- Modify: `DocumentViewController.swift` (`pickSlash(_:)`: the list's `onPick`)
- Modify: `native/UITests/Launch.swift` (`XCUIApplication.waitForTheKeyboardToSettle(timeout:) -> Bool`)
- Create: `native/UITests/SlashUITests.swift` (`SlashUITests: XCTestCase, LinesSeedTests`,
  `testSlashListPicksHeadingByTouch`)
- Modify: `native/scripts/ui-test.sh` (`SlashUITests` in `part_a`, in the RED commit); `native/README.md` (carried from
  1f.3a: one line saying `--part a -only-testing:…` runs the part's classes AND the named ones, so it widens the run)
- Create (tests): `Tests/DaythreadEditorTests/SlashPickScreenTests.swift`
- Modify: `docs/design/native-system.md` (**The list at the caret**: a tap picks; what a pick does)

**Interfaces:**

Consumes: Task 3's `pick`; Task 5's `slash`, `closeSlash`; Task 4's `onPick`.

```swift
// DocumentViewController
/// The row at `index` of the open list picked: his composition committed first (Ruling 10), the words waiting and on
/// screen read into the page (as `pageTakes` does), then `pick(item.kind, in: row, removing: trigger..<caret)`; the
/// list closed, the page drawn again with the caret where the pick put it (`restructure`, which clears the line's undo,
/// D97), reported once, `onTyped`. Nothing when the page refuses it, the list stays.
func pickSlash(_ index: Int)

// Launch.swift
/// Waits until the keyboard is up and its frame is the same on two reads in a row: an aimed touch lands where it was
/// aimed (the page moves under a keyboard coming up).
func waitForTheKeyboardToSettle(timeout: TimeInterval = 10) -> Bool
```

**Tests** (`SlashPickScreenTests`, on screen; `onChange` reports collected; the page a day page with `today` 2026-11-26;
the pick made by the delegate's select on the row):
- `a_tap_on_heading_2_turns_an_empty_line`: `/` in an empty paragraph `p`, tap `Heading 2`: `p` a heading of level 2,
  its words empty; the caret in `p` at 0, `p`'s line first responder; the list closed; one report.
- `a_pick_in_a_line_with_words_keeps_them_and_puts_the_line_after` (Review Focus 2): `Call /h2`, tap `Heading 2`: words
  `["Call ", ""]`, the second a heading, the caret in it, the keyboard kept (`KeyboardWatch`: none dropped).
- `a_task_picked_makes_a_to_do_of_the_day`: `/` in `p`, tap `Task`: `p` a to-do row, `taskId` `editor-task:p`,
  `planDate` `2026-11-26`, the caret in it.
- `a_separator_picked_puts_the_caret_below`: `/` in `p` before `w`, tap `Separator`: a separator row, then a new empty
  paragraph holding the caret, then `w`.
- `a_tap_while_he_composes_commits_then_picks` (Review Focus 2): `/h` with `e` marked, tap `Heading 1`: two reports,
  the first with `p`'s words `/he` (the commit), the second with `p` a heading of level 1 and no words (the pick, `/he`
  removed whole); no marked text left; the caret in `p` at 0.
- `a_refused_row_picks_nothing`: nested `Basil/`, the delegate asked to select `Heading 2`: `shouldSelectItemAt` false;
  `pickSlash` at its index: page unchanged, list open.
- `the_line_s_undo_is_cleared_after_a_pick` (D97): `undoManager?.canUndo` false on the caret's line.

**UI test** (`SlashUITests`, on 3750; writes, restores): `testSlashListPicksHeadingByTouch`: launch; `seedDocument()`,
`restoreTheSeedWhenDone`; tap the end of `Long walk`; `waitForTheKeyboardToSettle()` (asserted); `useKeyboard(.english)`;
`typeText("\n")` (a new bullet after `Long walk`), `typeText("/")`; the list's `Heading 2` row
(`app.collectionViews["caretList"].cells.staticTexts["Heading 2"]`) exists within 5 s; **before the touch** the server's
line after `Long walk` is a `bulletListItem` (`waitForLines`); **the list brought on screen by its frame**: the
panel's frame (`app.collectionViews["caretList"].frame`) inside the window, its `maxY` at most
`app.keyboards.firstMatch.frame.minY - 10` and its `minY` at least the focused line's `maxY + 10` or its `maxY` at most
the focused line's `minY - 10` (Step 1's premise; the panel may cover other lines), and the `Heading 2` cell's frame
wholly inside the panel's (else the panel's list is swiped up from its own middle until it is); tap the row by its
cell's frame centre; within 10 s the server holds a `heading` with no words right after `Long walk` (and its `level` 2, read once from
`document(of:)`); `app.keyboards.count` 1; the list's row gone. Shown to bite with `didSelectItemAt` doing nothing (not
committed): the server never holds the heading.

- [ ] **Step 1: Measure first** (an uncommitted probe in `SlashUITests`, after Task 5's head): the panel's frame
  against `app.keyboards.firstMatch.frame.minY` with the software keyboard up, and against the focused line's frame, the
  `/` typed in a line near the top and in one near the keyboard. Recorded. The panel less than 10 pt clear of the
  keyboard or over the `/`'s line (more than 1 pt off): stop and report the numbers.
- [ ] **Step 2:** The tests; `SlashUITests` added to `part_a`. The hosted command fails to compile; `--list-parts`
  lists it in `a`; the UI class fails (no pick yet). **Commit** `test(native): a row of the slash list picked by a tap
  (red)`.
- [ ] **Step 3:** The code. `SlashPickScreenTests`, all `DaythreadEditorTests` (counts quoted), the Catalyst build,
  `ui-test.sh -only-testing:DaythreadUITests/SlashUITests` (watchdog 30). **Commit** `feat(native): a tap on a row of
  the slash list picks it`.

### Task 7: Editor: Return, ↑, ↓ and Escape, and their real-touch test

Proven here: the line's key commands as the system performs them (hosted); a Return and an arrow key sent by XCUITest
with the software keyboard up (Step 1 decides the arrow). His: an iPad's and a Mac's hardware keyboard (Task 11).

**Files:**
- Modify: `Cells/LineTextView.swift` (`LineTextViewDelegate` gains `lineTextViewListIsOpen(_:)`,
  `lineTextView(_:movesList:)`, `lineTextViewClosesList(_:)`; `keyCommands` adds Escape while the list is open;
  `canPerformAction` takes ↑ and ↓ for the list while it is open and nothing is marked, Escape only then)
- Modify: `DocumentViewController.swift` (the top of `line(_:didPress:)`; `LineInput` answers the three calls;
  `moveSlash(_:)`)
- Modify: `native/UITests/SlashUITests.swift` (`testSlashListPicksByReturn`)
- Create (tests): `Tests/DaythreadEditorTests/SlashKeyTests.swift`

**Interfaces:**

```swift
// LineTextViewDelegate
/// Whether a list is open at this line's caret: ↑ and ↓ go to it (nothing marked), and Escape is a key.
func lineTextViewListIsOpen(_ line: LineTextView) -> Bool
/// ↑ or ↓ with the list open and nothing marked.
func lineTextView(_ line: LineTextView, movesList direction: LineTextView.Direction)
/// Escape with the list open and nothing marked: it closes, the text kept.
func lineTextViewClosesList(_ line: LineTextView)

// DocumentViewController
/// The highlight moved (`CaretList.move`).
func moveSlash(_ direction: LineTextView.Direction)
```

**Rules:** `line(_:didPress:)` begins: when `key == .returnKey`, `slash?.row == line.rowID`, nothing is marked and the
list shows rows: `pickSlash(highlighted)` when there is a highlighted row, nothing otherwise (Ruling 5), and answers
true. With the list hidden (no rows, Ruling 3) Return goes on as today. The Escape command:
`UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(closeList))`,
`wantsPriorityOverSystemBehavior` true, in `keyCommands` only while `lineTextViewListIsOpen`. `caretToRowAbove` and
`caretToRowBelow` call `movesList` instead of `moveCaret` while the list is open and nothing is marked.

**Tests** (`SlashKeyTests`, on screen; `p` empty, `w` `Call`, `g` `Garden` with nested `n` `Basil`):
- `return_picks_the_highlighted_row_by_both_ways_in`: `/h2` in `p`, `insertText("\n")`: `p` a heading of level 2,
  the page's count of lines unchanged (no split); again with `/h3` typed in a new empty paragraph and `"\n"` given by
  the delegate's `shouldChangeTextIn`: that line a heading of level 3, no split.
- `the_arrows_move_the_highlight_and_wrap`: `/` in `p`: highlighted 0; `press(↓)` twice: 2 (`Heading 2`); `press(↑)`
  three times: 8 (`Separator`); Return: a separator.
- `the_arrows_skip_refused_rows`: `/h` at `n`'s end: highlighted 3 (`Body`); ↓: 4; ↓: 3.
- `escape_closes_and_keeps_the_text`: `/h`, `press(Escape)`: `slash` nil, `p`'s words `/h`; Return then splits the
  line (two lines `/h`, ``).
- `escape_is_a_key_only_while_the_list_is_open`: no Escape command before `/`; one after; none after it closes.
- `while_marked_the_arrows_escape_and_return_are_the_input_method_s` (Review Focus 1): `/` open,
  `setMarkedText("h")`: `takesKey(↓)` false, `takesKey(↑)` false, no Escape taken; `insertText("\n")`: the
  composition committed (`/h`), the page's kind unchanged, the list open with `h`'s rows.
- `backspacing_the_slash_closes_the_list_and_return_splits_again` (Review Focus 1): `/` then `deleteBackward()`:
  closed; Return: two lines.
- `with_no_rows_return_is_the_line_s` (Ruling 3): `/xyz` in `w`'s end (`Call/xyz`): hidden; Return: two lines,
  `Call/xyz` and ``.
- `with_every_row_refused_return_does_nothing` (Ruling 5): `/head` at `n`'s end: Return: the page unchanged, the list
  open.
- `the_arrows_leave_the_row_as_before_with_no_list`: on `w`'s first visual line, `takesKey(↑)` as before (true with a
  row above): `KeyTests`' and `JumpTests`' counts unchanged, quoted.

**UI test** (`SlashUITests`): `testSlashListPicksByReturn`: as Task 6's to the new bullet after `Long walk`;
`typeText("/sub")`; the rows `Heading 2`, `Heading 3`; **before the key** the `Heading 2` cell `isSelected` and the
server's line a bullet; `typeKey(.downArrow, modifierFlags: [])`: within 5 s the `Heading 3` cell `isSelected`;
`typeText("\n")`: within 10 s the server holds a `heading` with no words after `Long walk`, its `level` 3. Shown to
bite with the Return branch of `line(_:didPress:)` removed (not committed): the server's line is split, not a heading.

- [ ] **Step 1: Measure first** (an uncommitted probe after Task 6's head): with the software keyboard up, `typeKey(
  .downArrow, modifierFlags: [])` moves the highlight (the `isSelected` of the second row), and `typeText("\n")` picks.
  Recorded. If the arrow is not delivered: the UI test types `/h2` and Return (one row) and the arrows are the hosted
  tests plus Task 11's hand check, recorded.
- [ ] **Step 2:** The tests. The hosted command fails to compile; the UI test fails (Return splits). **Commit**
  `test(native): Return, the arrows and Escape at the slash list (red)`.
- [ ] **Step 3:** The code. `SlashKeyTests`, `KeyTests`, `JumpTests`, `InputMethodTests`, all `DaythreadEditorTests`
  (counts quoted), the Catalyst build, `SlashUITests` (watchdog 30). **Commit** `feat(native): Return picks, the
  arrows move, Escape closes the slash list`.

### Task 8: Editor: VoiceOver and the text sizes

Proven here: the announcement's words, the rows' labels and traits, no focus moved, the sizes' frames. His: VoiceOver
moving from the line to the rows in order, a double-tap picking (Task 11).

**Files:**
- Modify: `CaretList.swift` (each cell's `accessibilityTraits`: `.button`, `.notEnabled` when refused, `.selected` when
  highlighted; the row height measured again on a content size change), `DocumentViewController.swift` (`announce` at
  open; the existing content size registration places the list again; `isAccessibilityCategory` into the placement)
- Create (tests): `Tests/DaythreadEditorTests/CaretListAccessTests.swift`
- Modify: `docs/design/native-system.md` (**The list at the caret**: VoiceOver and sizes; the strings table's rows)

**Tests** (`CaretListAccessTests`, on screen; `announce` and `postsAccessibilityNotification` collected):
- `opening_says_how_many_choices`: `/` in an empty paragraph: announced `["9 choices"]`; typing `h` announces nothing
  more.
- `the_line_keeps_voiceover_s_focus`: no `.screenChanged` or `.layoutChanged` posted with the host or its list.
- `each_row_reads_its_title_and_a_refused_one_is_not_enabled`: the cells' `accessibilityLabel`s the nine titles; at a
  nested line the heading cells' traits hold `.notEnabled`, the others `.button`.
- `the_highlighted_row_is_selected`: `Task`'s traits hold `.selected`; after ↓, `Bullet List`'s, not `Task`'s.
- `at_the_accessibility_sizes_the_panel_holds_two_and_a_half_rows` (Correction 15): `category:
  .accessibilityExtraExtraExtraLarge`, 390×844, no keyboard: `rowHeight` above Task 4 Step 1's `.large` figure; the
  panel `min(360, 350) = 350` wide and its height `frame(… accessibilitySizes: true …)`'s, at least `min(9, 2.5) ×
  rowHeight` where the room allows; each drawn cell's title label not truncated (its `intrinsicContentSize` height
  within its cell).
- `at_the_accessibility_sizes_a_wide_window_s_panel_is_360_wide`: 1024×768, the same category: width 360.
- `a_text_size_change_while_open_places_it_again`: open at `.large`, the window's category set to `.extraExtraLarge`:
  once `Screen.wait` sees the change, `rowHeight` larger and the panel's frame `frame(...)`'s from it.

- [ ] **Step 1:** The tests. The hosted command fails. **Commit** `test(native): the slash list for VoiceOver and the
  text sizes (red)`.
- [ ] **Step 2:** The code. `CaretListAccessTests`, all `DaythreadEditorTests` (counts quoted), the Catalyst build.
  **Commit** `feat(native): the slash list for VoiceOver and the text sizes`.

### Task 9: The cost: M2, M3, M10, M1 turn about (exempt)

**Exempt** (measurements): each new bar shown to fail once with its limit turned to 0.001 ms (not committed).

**Files:** `Tests/DaythreadEditorTests/SlashCostTests.swift` (on request, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`);
nothing else.

- **M10** (`the_slash_check_costs_under_a_tenth_of_a_millisecond`): the 300-line page, the caret in line 150; the
  median of 100 calls of `slashOpening(in:after:)` with a `TypedRead` of `x`, and of 100 with one of `/`; bar 0.1 ms
  each. Asserts the line measured holds line 150's words.
- **M2** (`the_list_s_first_show_is_under_a_frame`): 20 fresh screens of the 300-line page, warm (one unmeasured
  first); each from `insertText("/")` to the host laid out (`collectionView.layoutIfNeeded()` returned with the host
  shown and its nine cells made); the median, bar 16 ms. Missed: the host built hidden at the page's first draw
  (§19.9), one change, measured again.
- **M3** (`a_keystroke_with_the_list_open_is_within_two_milliseconds`, Correction 6): the 300-line page; 50 keystrokes
  alternating `insertText("h")` and `deleteBackward()` after `/` (the list open throughout, the rows changing each
  time), and the same 50 in a line with no `/`; each to the list laid out; the median of each and their difference,
  bar 2 ms. Asserts `slash` was open through the first and nil through the second.
  (As built: renamed a_keystroke_with_the_list_open_is_within_a_frame and held to 8.33 ms absolute; the 2 ms
  difference missed and accepted, R20.)
- **The count rule** (Task 5's test) quoted.
- **A scroll with the list open** (Correction 14): the 300-line page, the list open, 60 `setContentOffset` steps of
  4 pt without animation, each to `layoutIfNeeded` returned; the median beside the same 60 with the list closed, bar 1
  ms between them; `caretListPlacements` 60 more.
- **M1, turn about** (Global Constraints' procedure): main at Task 1's merge in a detached worktree with its own derived
  data (free disk checked first), the head; the three typing tests; nine pairs over three sittings at least. Per test:
  the mean of head minus main, its standard error, the signs, every median beside its bar. **Expected:** within noise;
  the suspects on a miss are `absorb`'s `TypedRead` (a struct of a `String`) and `keyCommands`' delegate call.

- [ ] **Step 1:** The bars shown to bite; M10, M2, M3; the turn about. Every number under "Cost, measured, Task 9".
  The main worktree and its derived data removed.
- [ ] **Step 2: Commit** `test(native): the cost of the slash list`.

### Task 10: On the simulator against 3750: the looks, the whole run in its parts, the record (exempt)

**Exempt** (Global Constraints): green at once; the looks test seen to fail once against the rule it pins made dead
(not committed), recorded.

**Files:** `native/UITests/SlashUITests.swift` (`testTheSlashListLooks`, on request,
`TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1`), `tests/evidence/native-phase-1f2/` (screenshots), `docs/plan/native-parity.md`
(`:100`: `/` built, 1f.2; `@`, `[[`, the bar and styles as they are), `docs/design/native-phase-1.md` (§19.5, §19.9,
§19.11, §19.13: an "As built (1f.2)" note beside each sentence a Correction overrules, naming it; no original sentence
rewritten), `native/README.md` (the parts' measured times), `native/scripts/ui-test.sh` (the parts rebalanced, if Step 2
says so).

**Looks** (real screen, iPhone 17, default and largest size by launch argument, light and dark by
`XCUIDevice.shared.appearance` put back to `.light` in a synchronous teardown; iPad and the Mac not shown; each
screenshot described plainly; on 3750, the seed put back): the panel with nine rows below a new line after `Long
walk` (the highlight on `Task`); the panel filtered by `h`; the panel above a `/` typed in a line just over the
keyboard; `/` at `Basil`'s end (nested: the three headings drawn disabled); at the largest size the panel at least 2.5
rows, its rows' titles whole. **Asserts** the rows it photographs (titles) and, in each, that the panel's frame is
inside the window, at least 10 pt clear of the keyboard and of the `/`'s line. Shown to bite with the flip above made
dead (not committed): the panel near the keyboard is cut to under a row or runs under it.

- [ ] **Step 1:** The looks; screenshots under `tests/evidence/native-phase-1f2/` (seeded data only).
- [ ] **Step 2:** The whole run (Global Constraints): the app's unit tests, `--part a`, `--part b`, each its own taking
  of the lock and watchdog; each one's time and counts. If the parts differ by more than ten minutes, the lists are
  rebalanced (one commit) and the moved classes run again in their new part.
- [ ] **Step 3:** The docs. **Commit** `docs(native): slice 1f.2 seen on the simulator`; `Status` updated.

### Task 11: On his data

Rulings a person would notice, each his to overrule:
- **Correction 13 (D77's phone half, overruled by the controller)**: on the phone the list is the web's panel at the
  `/`, which can cover the lines around it, not a strip on the keyboard; the page does not move when it opens.
- **Correction 14**: a scroll does not close it; it moves with its line, as on the web.
- **Rulings 2 and 3**: titles only (no icons, no group labels); `/xyz` hides the list and Return splits the line.
- **D94, Correction 8**: in a nested line the heading rows are dimmed and cannot be picked.
- **Ruling 9**: a tap inside the query keeps the list (the web closes it).
- **Ruling 7**: only a typed `/` opens it (a full-width `／` does not).

Hand checks, each one line:
- On his iPhone: `/` in a line with words, then `Heading 2` (inserted after); `/todo` and Return at the bottom of a long
  page (the panel above the `/`); in landscape; at the largest text size; a scroll with it open.
- Pinyin: `/` typed while composing, and a pick tapped while composing.
- A paste of a lone `/` into a line: no list (Correction 5).
- VoiceOver: `9 choices` heard; swipe from the line to the rows in order; a double-tap on a row picks; the line keeps
  the focus.
- On an iPad: the panel at the `/` (the phone's figures in portrait, the desktop's from 900 wide), ↑ ↓ Return Escape
  on a hardware keyboard, the floating keyboard, Slide Over, a scroll with it open.
- On the Mac: the panel, the keys, a click on a row.

## Order and independence

- **Task 1** first, alone, its own pull request; merged before Task 2. No simulator (`npm`, the Core's `swift test`,
  about 5 minutes).
- **Task 3** may start at once from `780df7fe` beside Task 1 (Core only; it takes `NewBlock.Kind`, not `SlashList`). No
  simulator.
- **Task 4** may start at once from `780df7fe` beside Tasks 1 and 3 (editor only; the panel at every width, the work of
  the old Tasks 4 and 8). The simulator: the editor suites (about 15 minutes), the app's unit tests (about 13), the
  Catalyst build (10).
- **Task 2** on main after Task 1's merge (the controller gives the commit). No simulator.
- **Task 5** on the merge of Tasks 2, 3 and 4 (a commit id). The simulator: the editor suites (15), the Catalyst build
  (10).
- **Task 6** on Task 5's `feat` commit. The simulator: the probe (10), the editor suites (15), the Catalyst build (10),
  one `SlashUITests` run (10).
- **Task 7** on Task 6's `feat` commit. The simulator: the probe (10), the editor suites (15), the Catalyst build (10),
  one `SlashUITests` run (10).
- **Task 8** on Task 7's `feat` commit. The simulator: the editor suites (15), the Catalyst build (10).
- **Task 9** after 8: three sittings, each one taking of the lock with nothing else running (about 90 minutes in all).
- **Task 10** after 9: the looks (about 30 minutes) and the whole run in its three runs (about 80 minutes); never across
  00:00 to 01:00.
- **Task 11** is his, after the pull request merges.
- **Beside slice 1f.3b's Core work** (`DateReading`, its web pull request), which touches none of these files. 1f.3b's
  `@` list reuses `CaretList` and `showCaretList` (Task 4) and the key routing (Task 7) as they are.

## Not in 1f.2, one line each

- `@` and the date list, `DateReading`, making a chip (1f.3b); the host's `secondary` text is its hook.
- The formatting bar, Aa and `+` (1f.4); `setKind` is Aa's hook, `canHoldHeading` its rule.
- Items the app does not make: Page, Link to page, Database, Button, Synced block, Smart note, Image, File, CSV (D79).
- The web's icons and group labels in the list (Ruling 2); `No items found` (Ruling 3).
- A to-do turned into another kind (D90, B42).
- `、` opening `/` (not built on the web either, 19.14's Correction 6).
- One undo step back from a pick (D97: the line's undo is cleared).

## Carried to later slices

From 1f.3a's list, those this slice's tasks do not touch, carried on unchanged:
- The keyboard-up case of a row's move from a pill is covered by measurement only.
- `heldForLift` has no sheet check (1f.1's).
- The four per-seed restore helpers (lines, repeats, calendar, chips) fold into one (`SlashUITests` uses the lines
  seed's own, unchanged).
- `testPressingAPillMovesItsLine`'s first "moved" check is weak (`ChipsUITests`, not touched here).
- 1f.3a's "No action (recorded)" and "Not this slice's" lists stand as written there.

- `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it` failed once more on CI, on this slice's
  final head (run 48783171550, a slow machine: the unit step took 48 minutes where it takes 30): `soon`'s whole wait
  ended with the line still more than 1 pt from where it was. So Task 4's remedy (waiting) is not the cure: when it
  misses, the line stays moved. It has never missed on this machine (every whole run of this slice passed it). The
  test now records the list's offset, content height, insets, hidden lines and rows when it misses (the controller's
  edit, test code only); the cause is to be found from that record the next time, before the list is next touched.

Taken into this slice: `DraftSuggestionTests`' wait (Task 4); the README line on `--part a -only-testing:…` (Task 6);
the `DraftUITests.swift:400` / `:1167` ordering, if either flakes (Global Constraints, standing).

## Cost, measured

### Task 5, the count rule

- `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` (on `iPhone 17, OS=26.5`): 20 characters
  (` and then and then a`, one `insertText` each) typed in `w` on a fresh screen: `caretList` nil (no host made),
  `slashFilterRuns` 0, `caretListPlacements` 0. Then `/` typed (the list opens: the host made, one placement at least)
  and deleted (closed), and 20 more characters: `CaretList.applies`, `caretListPlacements` and `slashFilterRuns` each
  unchanged across the 20 (a difference of 0 each), `slash` nil. Counts of work, not times; the times are Task 9's.
- A scroll with the list closed costs what it did before this task: `pageDidScroll`'s one `caretListAnchor != nil`
  check. `slash` adds no check there (a hidden list, Ruling 3, has no anchor either).

### Task 9, M2, M3, M10, a scroll with the list open, M1 turn about

All on `iPhone 17, OS=26.5`, `SlashCostTests` with `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, each run alone inside the
lock, the machine loaded by others (Spotlight's `mds_stores` at 200 % CPU and an editor's helpers; nothing of ours;
the load averages read are under "The load, as read" below). Three runs of the whole suite (the third the bite run, its figures as valid), in
order; milliseconds.

| | run 1 | run 2 | run 3 | bar |
|---|---|---|---|---|
| M10, read `x`, median of 100 | 0.0000 | 0.0001 | 0.0000 | 0.1 |
| M10, read `/`, median of 100 | 0.0007 | 0.0017 | 0.0007 | 0.1 |
| M2, unmeasured first open | 49.13 | 39.96 | 31.07 | |
| M2, median of 20 fresh screens | **19.22** | **18.78** | **18.82** | 16 |
| M2, min / max of the 20 | 14.98 / 110.56 | 14.72 / 117.76 | 15.02 / 66.48 | |
| M2 beside: opened again on the same screen, median | 5.61 | 5.82 | 5.27 | |
| M3, open median of 50 | 7.57 | 7.02 | 7.11 | |
| M3, closed median of 50 | 3.46 | 3.43 | 3.55 | |
| M3, difference | **4.11** | **3.60** | **3.57** | 2 |
| Scroll, open median of 60 | 1.03 | 1.18 | 1.37 | |
| Scroll, closed median of 60 | 0.92 | 0.82 | 0.75 | |
| Scroll, difference | 0.11 | 0.36 | 0.62 | 1 |
| Scroll, placements over the 60 open | 60 | 60 | 60 | 60 |

- **M10 passes** (both medians under a microsecond and a half). **The scroll passes**: one placement a step, none closed.
- **M2 misses** (about 19 against 16). The 20 first opens fall from about 110 to 15 to 19 over the run (the first
  eight high); the median sits at 18.8 to 19.2 in the three runs, and
  at 18.47 in a fourth with the brief's change below (the host built at the first draw, measured and reverted). Cells made: 7 of the 9 rows in each (the panel on
  the phone holds about seven of 52 points; every row in its bounds has its cell; the brief's "nine cells made" cannot
  hold at this width, so the test asserts nine rows listed and a cell for each row inside the panel).
  - **Where it goes (measured, an uncommitted probe, median of 20 fresh screens):** `CaretList()` and its `addSubview`
    1.10; the first `show` (the apply) 0.25; `rowHeight`'s measuring list (one row) 3.42; `rowsHeight`'s (nine rows)
    10.81; the panel's frame set and laid out (seven cells) 11.03; both heights again, cached, 0.002. The two measuring
    lists are about 14 of the first show.
  - **The measuring lists are built again on every fresh screen**: `rowHeights` and `laidOutHeights` are properties of
    the `CaretList` instance, made per `DocumentViewController` (one per page shown), so the first `/` on each new
    screen measures again; on the same screen they are not rebuilt (the reopen above, about 5.5).
  - **The brief's one change, measured** (not committed): the host built hidden at the page's first draw (in
    `edit(page:)` after `redraw`, `makeCaretList().isHidden = true`): the unmeasured first 114.98, median of 20
    **18.47** (min 14.59, max 69.83), reopen 5.78. It saves about the host's 1 ms; M2 still misses. (It also fails
    Ruling 14's `caretList == nil` before the first `/`, pinned by `SlashOpenTests` and Task 5's count test.) Reverted;
    nothing further changed: the next step (measuring the heights at the host's build, or sharing the caches across
    screens) is the controller's.
- **M3 misses** (3.6 to 4.1 (the first round's three runs; all eight: 3.57 to 4.26) against 2). **Breakdown, measured (the probe, median of 50, the list's rows alternating
  five and nine):** the filter `SlashList.items(query:)` 0.008; `rowsHeight` after a change of rows 0.021 (the cached
  sum); the host's `show` (the diffable apply, the cells reconfigured, the highlight selected) with the panel's list
  laid out 2.66; with the frame changed (260 and 358 points) and the page laid out 2.73. So the named suspects
  `rowsHeight` and the filter are not it; the apply and the cells' reconfiguration and layout are about 2.7 of the
  3.6 to 4.1 (the first round's three runs; all eight: 3.57 to 4.26); the rest (nine `canPick`, the placement's inputs, the anchor's selection rects) was not split. Nothing
  was changed: a change beyond a cache is the controller's.
- **The bars bite.** With every limit turned to 0.001 ms (not committed, the file put back, `cmp` equal): M2, M3 and
  the scroll failed (`median(firstOpens) < 0.001`, `difference < 0.001` twice); **M10 did not**: its medians (0.0000
  and 0.0007) are under 0.001 ms. With M10's two limits at 0.00001 ms (10 ns, not committed, put back) both failed
  (`SlashCostTests.swift:84` and `:85`).
- **The count rule** (Task 5's, quoted from `SlashOpenTests`): `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing`
  types 20 characters (` and then and then a`) into `w` on a fresh screen and asserts `caretList == nil`,
  `slashFilterRuns == 0`, `caretListPlacements == 0`; then a `/` typed and deleted, and 20 more: `applies`,
  `caretListPlacements` and `slashFilterRuns` unchanged, `slash` nil.
- **Round 1 (R19, the shared height cache, `c24b64c6`).** The table above is for the code at `9bae7a17` (each
  `CaretList` with its own heights). With the heights one store for the process, three runs of `SlashCostTests`
  (load average 46 to 56), ms:

  | | run 1 | run 2 | run 3 | bar |
  |---|---|---|---|---|
  | M10, `x` / `/` medians | 0.0000 / 0.0007 | 0.0000 / 0.0007 | 0.0001 / 0.0007 | 0.1 |
  | M2, median of 20 fresh screens | **10.06** | **14.24** | **11.05** | 16 |
  | M2, unmeasured first open | 19.88 | 12.85 | 16.13 | |
  | M2, min / max | 9.25 / 31.77 | 10.16 / 35.03 | 9.13 / 34.77 | |
  | M2 beside: reopen on the same screen, median | 5.16 | 6.38 | 4.83 | |
  | M3, open / closed medians | 7.00 / 3.34 | 7.30 / 3.47 | 7.37 / 3.44 | |
  | M3, difference | **3.66** | **3.83** | **3.93** | 2 |
  | Scroll, open / closed medians, difference | 1.44 / 0.76, 0.69 | 1.14 / 0.78, 0.36 | 1.20 / 0.83, 0.38 | 1 |
  | Scroll, placements | 60 | 60 | 60 | 60 |

  **M2 now passes.** Which open pays for the measuring depends on what ran before it in the process (Swift Testing
  promises no order, and in a full run earlier suites warm the store): run alone, M2's dropped open pays, or an
  earlier test of the suite does (the dropped open read 12.85 to 19.88 in round 1, 35.91 in round 2, 17.17 in round 3
  where it built no measuring list). After R19 no figure exists for the process's first, measuring `/` beyond those
  dropped opens and the pre-R19 first opens of 31 to 49 ms.
- **Round 1, M3's bounded look** (an uncommitted instrumentation around each part, `DispatchTime`, 50 keystrokes
  alternating `h` and a backspace after `/`, median of a call, load average 36 to 100 while measured, so every figure
  is high against the runs above). Base code, three rounds:

  | part (median call, ms) | round 1 | round 2 | round 3 |
  |---|---|---|---|
  | `readSlash`, all of it | 8.29 | 9.14 | 8.67 |
  | its filter, `SlashList.items(query:)` | about 0.02 (a first probe: 0.017) | | |
  | the nine `canPick` (in `showSlashRows`) | 1.22 | 1.50 | 1.11 |
  | `host.show`, all of it | 6.52 | 6.70 | 6.90 |
  | of it the diffable apply | 5.42 | 5.38 | 5.48 |
  | of it `drawHighlight` (the selection redrawn) | 0.94 | 0.95 | 1.06 |
  | of that its own `list.layoutIfNeeded()` | 0.82 | 0.88 | 1.01 |
  | `caretListInputs()` | 0.49 | 0.53 | 0.50 |
  | `place` | about 0.07 (first probe) | | |
  | the page's `layoutIfNeeded` after the keystroke | 4.23 | 4.63 | 5.27 |

  The largest part is the apply (the rows' cells reconfigured), then the nine `canPick`, then the highlight's layout.
  - **(1) The apply's form.** It is already `apply(_:animatingDifferences: false)` (no animation; it diffs).
    `applySnapshotUsingReloadData` tried (switched at run time, one build, alternated with base in one sitting): M3's
    difference base / reload 8.82 / 11.62, 4.29 / 5.59, 3.34 / 6.08; the apply's median call unchanged (5.42, 5.09,
    5.44). Dropped.
  - **(2) The list laid out twice.** Yes, twice when the rows change: `drawHighlight` lays the panel's list out at its
    old frame, then the placement changes the frame (five rows against nine) and the page's layout lays it out again.
    `drawHighlight` without its `layoutIfNeeded` (its row's frame read from the layout's attributes): its median call
    0.06, but the page's layout rose (4.73, 6.37, 7.23 against 4.23, 4.63, 5.27); M3's difference 18.20, 5.64, 3.95
    against 8.82, 4.29, 3.34. No gain; dropped.
  - **(3) The nine `canPick`.** Not cached: its inputs can change between query keystrokes without a redraw. It reads
    the line's words with the `/`..caret range removed (`rest`), and for a heading the answer turns on `rest.isEmpty`
    (empty: the line must hold a heading, `canHoldHeading`; not empty: top level only). The query is the words from
    the `/` to the caret, so a caret moved back inside the query (`/h|ead`) leaves words after it, and a top-level line
    with nested lines turns from refused to allowed for the headings with no change of structure. Nothing changed.
  - **Kept: nothing.** M3 stays at 3.66, 3.83, 3.93 against 2 (the three runs of round 1 above); the bar's fate is the
    controller's.
- **M3: missed: 3.57 to 4.26 over eight runs (4.11, 3.60, 3.57 at `9bae7a17`; 3.66, 3.83, 3.93 at `c24b64c6`; 4.22
  at `fa237b13`; 4.26 at `9f7cfa6b`), with the open medians 7.00 to 7.58; against 2 (Correction 6); ruled accepted,
  R20; the bar kept by the test is 8.33 ms absolute.** The list-open medians in the same order: 7.57, 7.02, 7.11,
  7.00, 7.30, 7.37, 7.58, 7.44. The test is now
  `a_keystroke_with_the_list_open_is_within_a_frame`: the list-open median under 8.33 ms (one frame at 120 Hz); it
  prints the closed median and the difference every run. Shown to bite once (the limit 0.001 ms, not committed, put
  back, `cmp` equal): `median(open) < 0.001` failed at `SlashCostTests.swift:201`.
- **Round 2, `SlashCostTests` once more** (the code at `c24b64c6` with the renamed test; load average 50), passed, ms:
  M10 `x` 0.0001, `/` 0.0017 (bar 0.1); M2 median of 20 fresh screens 10.85 (bar 16), the unmeasured first 35.91, min
  8.91, max 47.99, reopen 5.60; M3 open 7.58 (bar 8.33), closed 3.36, difference 4.22 (Correction 6's 2, accepted
  missed: above the six before it); scroll open 1.12, closed 0.94, difference 0.18 (bar 1), 60 placements.
- **Round 3, `SlashCostTests` once more** (the code at `9f7cfa6b`: the size class in the store's key, M2's new
  assertion; load average 45.90 before, 55.23 after), passed, ms: M10 `x` 0.0001, `/` 0.0017 (bar 0.1); M2 median of
  20 fresh screens 11.25 (bar 16), the dropped open 17.17, min 9.49, max 48.44, reopen 5.37, measuring lists built by
  the dropped open 0 (an earlier test of the run had measured), by the 20 timed opens 0 (asserted); M3 open 7.44 (bar
  8.33), closed 3.18, difference 4.26 (the eighth run above); scroll open 1.02, closed 0.79, difference 0.23 (bar 1),
  60 placements.
- **The load, as read** (one-minute load average from `uptime` or `sysctl vm.loadavg`, read by the builder's
  commands; none was read during a run):
  - The first three cost runs (23:29 to 23:35): run 1 had 6.05 read just before it; run 2, 29.24 before and 36.03
    after; run 3 (the bite run, 23:34) had none read beside it: the nearest, 31.85, was at 23:33, after the run of
    the brief's change. The probe between them read 18.59 before and 40.27 after.
  - The turn about's sittings (read before each run and at each sitting's end): sitting 1, 10.07 to 33.26; sitting 2,
    11.54 to 51.31 (51.31 before main's second run); sitting 3, 10.01 to 14.63.
  - Round 1: the three cost runs read 45.91, 52.19 and 56.25 after each; the instrumentation's sitting 36.39 at its
    start (00:46) and 37.73 to 100.88 before its nine runs.
  - Round 2: the cost run 49.66 after it; none before.
  - Round 3: the cost run 45.90 before and 55.23 after.
- **M1, turn about** (the list closed): main at `f415a912` (Task 1's merge, `origin/main`) in a detached worktree in the
  builder's scratch folder with its own derived data, the head at `9bae7a17` plus this task's test file (nothing of
  the app changed), each built once (`build-for-testing`), then `test-without-building` with the budget variable and
  the three typing tests, main then head, three pairs a sitting, three sittings (23:37 to 00:24, each one taking of the
  lock, load average 10 to 51 from others). Medians in ms per keystroke, main / head (difference):

  | sitting, pair | 300 lines (bar 10.56) | 10 lines (bar 4.0065) | 300 lines with a chip (no bar) |
  |---|---|---|---|
  | 1, 1 | 8.978 / 9.018 (+0.040) | 4.154 / 4.099 (-0.055) | 9.315 / 9.385 (+0.070) |
  | 1, 2 | 9.072 / 9.027 (-0.045) | 4.187 / 4.130 (-0.057) | 9.261 / 9.277 (+0.016) |
  | 1, 3 | 8.991 / 9.046 (+0.055) | 4.209 / 4.212 (+0.003) | 9.277 / 9.318 (+0.041) |
  | 2, 1 | 8.988 / 9.027 (+0.039) | 4.122 / 4.140 (+0.018) | 9.371 / 9.290 (-0.081) |
  | 2, 2 | 9.021 / 9.063 (+0.042) | 4.108 / 4.136 (+0.028) | 9.291 / 9.291 (+0.000) |
  | 2, 3 | 9.131 / 9.020 (-0.111) | 4.150 / 4.191 (+0.041) | 9.278 / 9.287 (+0.009) |
  | 3, 1 | 8.924 / 9.024 (+0.100) | 4.114 / 4.182 (+0.068) | 9.310 / 9.441 (+0.131) |
  | 3, 2 | 9.019 / 9.075 (+0.056) | 4.143 / 4.110 (-0.033) | 9.402 / 9.372 (-0.030) |
  | 3, 3 | 8.915 / 9.002 (+0.087) | 4.056 / 4.095 (+0.039) | 9.435 / 9.456 (+0.021) |
  | mean head - main, SE | +0.0292, 0.0221 | +0.0058, 0.0149 | +0.0197, 0.0199 |
  | signs (+ / -) | 7 / 2 | 6 / 3 | 6 / 2 (one 0) |

  **Within noise**: no mean is above 0.1 ms, so no test meets the slice's miss rule. Every run of both sides failed the
  10-line test's own bar (4.06 to 4.21 against 4.0065; main as often as the head, on this loaded machine), the only
  failure in the 18 runs; the 300-line medians are all under 10.56. No run was ended by its watchdog and no app process
  was replaced. The suspects (`absorb`'s `TypedRead`, `keyCommands`' delegate call) need no look. Main's worktree and
  its derived data were removed afterwards.

## Decisions made while building

### Task 1

- **The fixture's "nine" is the app's subset, asserted by the script.** `lists/slash.json` carries every item the web lists
  (with smart notes off); the script holds each case's titles among the app's nine (Task, Bullet List, Heading 2,
  Heading 1, Heading 3, Quote, Numbered List, Body, Separator) to the brief's table and the count to 24.
- **`page-editor.tsx` keeps icons and `onItemClick`s only.** `slashIcons` is now keyed by BlockNote's own item `key`
  (not by title), the library's items are found by `key` (BlockNote 0.56 sets it at runtime; its types do not declare it,
  so one cast in `getItems` says so), and `getItems` returns `slashItems(...)` mapped by `key` through `itemOf:
  Record<SlashKey, MenuEntry>`, so the typecheck refuses a key with no item. Title, aliases and group of every row come
  from `slash-items.ts`. A library item no longer carries BlockNote's `key` or `subtext` into the menu (the menu reads
  neither; `subtext` was `undefined` before too).
- **Step 6 (the look on port 3761) is the controller's**, not run here: the same rows, order, icons and groups, and `/h2`
  listing `Heading 2` alone, are asserted in `tests/slash-items.test.ts` and the fixture, not looked at in a browser.
- **Counts:** `npm test` 1535 tests, 1521 pass, 14 skipped, 0 fail before; 1541 tests, 1527 pass, 14 skipped, 0 fail
  after. The Core's `swift test` 590 tests in 75 suites before, 591 in 76 after.

### Task 2

- **The filter** compares the lowercased title and aliases with the lowercased query through `NSString.range(of:options: .literal)`, so it is UTF-16 code units without canonical equivalence; the empty query returns `all` before any search (`range(of: "")` finds nothing, JavaScript's `includes("")` is true). The query is not trimmed. Swift's `lowercased()` agrees with `toLowerCase()` on every word and query of the 24 cases (`TASK`, `任务`, `Body`, `Heading 2`); the two differ only for special-casing (for example a capital I with a dot), which no word here holds.
- **The tests** read the cases by name (`@Test(arguments:)` over the names), so the argument is a `String`; the test constants are named `entry`, `wanted`, `listed`, `made`, `everything` (none is a function's name).
- **Counts:** the Core's `swift test` 617 tests in 78 suites before, 621 in 79 after (four test functions; the parameterised one counts once).

### Task 3

- `EditablePage.markChanged()` (internal, in `EditablePage.swift`) is new: `changed` is private to that file and
  `setKind` and `pick` live in another. It sets `changed` and clears `lastShortcut`.
- The typed shortcut now sets the emptied words, then calls `changeKind(at:to:)`; `ShortcutTests` unchanged (8 tests
  before and after). Its behaviour is the same: it never checks `canHoldHeading`.
- `makeDivider(of:at:replacing:)` looks at the sibling after the line in both modes (the divider is inserted
  after the line, or takes its place).
- `canPick` for a heading whose line already is that heading (emptied by the pick) skips `canHoldHeading`: the pick
  then only removes the query. A nested heading line is stored by the web too; this keeps the pick from refusing it.
- `pick` and `setKind` refuse a heading by the line's path alone (top level, no nested lines): a line under a
  parent that is not a drawn kind cannot be found by `editablePath`, so it is refused earlier.
- A range is refused when it is empty, past the line's length, or does not start at `0x2F` of `InlineContent.plain`
  (a chip is one unit, `U+FFFC`).

### Task 4

- **Step 1, measured (Correction 9's premise is false on iOS 26.5).** A hosted probe (not committed) on `iPhone 17,
  OS=26.5`: a `UICollectionViewListCell` with `UIListContentConfiguration.cell()` text `Heading 2` and
  `.listPlainCell()`, in a `.plain` list with no separators. At `.large` in a 280-wide list: `systemLayoutSizeFitting`
  height **52.0**, the layout's row height 52.0, its content view fitted 52.0; the configuration's margins (15, 16, 15,
  8), the label 20.33 tall at y 16. At `.accessibilityExtraExtraExtraLarge` in a 350-wide list: **93.33** (fitted, laid
  out and content view alike; the label 63.33 tall at y 15, so 15 + 63.33 + 15). At `.large` the row is the system's
  minimum list row height (the content wants about 50.3), not 44. The builder stopped here, as Step 1 says, and built
  nothing on it. With 52-point rows the phone's cap (372 in the brief's case) holds about 7.2 rows and the wide cap (420)
  about 8.1.
- **Ruled (controller, ledger R10):** Step 1: 52.0 pt at .large, 93.33 at accessibilityExtraExtraExtraLarge;
  Correction 9's premise (44) is false; the controller ruled the measured height stands (ledger R10), margins
  untouched, caps as Correction 15. `CaretList.rowHeight` is measured from a cell inside a list of its own (a lone cell
  fits to a meaningless 112), cached per size category; `the_panel_is_placed_by_the_web_s_rule` pins 52 within 0.5. The
  fourteen pure cases keep 44 and 100 as inputs.
- **The host's rule for the keyboard (from the measure below):** `keyboardTop` in the visible bounds is
  `keyboardLayoutGuide.layoutFrame.minY - contentOffset.y`, read at each placement.
- **A refused row drawn enabled, caught by `a_refused_row_is_drawn_disabled`.** With the cell's automatic updates on,
  the system's own `updated(for:)` of the content (its state not disabled) ran after the registration's draw and gave
  the refused row the label colour again (measured: `labelColor` against the expected `tertiaryLabelColor`). The rows
  turn the cell's automatic content and background updates off and draw both in their `configurationUpdateHandler`
  alone, the background clear unless selected or highlighted (so the highlight keeps the system's selected look).
- **Counts:** `swift test` in the editor 57 tests in 7 suites (14 of them `CaretListPlacementTests`); all
  `DaythreadEditorTests` 508 tests in 35 suites before, 536 in 37 after (1 known issue both times);
  `-only-testing:DaythreadTests` 914 Swift tests in 65 suites and 39 XCTests (6 skipped) both times, the run before
  failing once on `DayLineTests.a_line_gone_by_the_jump_says_couldnt_find_that_line` (a timed-out wait at
  `DayLineTests.swift:356`, on the base, nothing of this task's) and the run after passing whole.
- **Fix round 1.** A scroll with the list shown placed it twice a frame, measured by
  `it_moves_with_its_line_as_the_page_scrolls` (after `setContentOffset` and the layout: 2). `scrollViewDidScroll`
  places as Correction 14 names it; `viewDidLayoutSubviews` places only when an input of the placement changed since the
  last (the line's rect, the bounds, the top inset, the keyboard's top, the rows, the row height, the offset): 1.
  A touch on the shown panel is the panel's: `caretListHolds(_:)` is asked by `takesTapUnderTheLastLine` (which the
  tap-under-the-lines recognizer's `gestureRecognizerShouldBegin` and its action both call) and by `heldForLift` (the
  drag's items). Tested hosted through those two functions with the panel over a short page's empty space, and the
  drag's items for a row under the panel; the recognizer's delegate itself is not driven (it reads a touch's
  location), Task 6's real-touch test carries a short-page case. `hideCaretList` drops `onPick`.
  Four accessibility-size placement cases added, each shown to bite (not committed): the `max(cap, 2.5 × row)` rule
  deleted failed `wide_at_the_accessibility_sizes_the_cap_grows_to_two_and_a_half_rows`,
  `on_a_tall_phone_the_cap_grows_under_the_half` and `nothing_is_taller_than_six_hundred`; the under-900 half limit
  deleted failed `on_the_phone_two_and_a_half_rows_still_stop_at_half_the_visible_height`; `MAX_HEIGHT` deleted failed
  `nothing_is_taller_than_six_hundred`. `the_list_stays_in_front_of_the_rows` with the `bringSubviewToFront` line
  removed (not committed): failed (`screen.list.subviews.last === panel`, `CaretListTests.swift:161`).
- Measured beside it: the collection view's `keyboardLayoutGuide.layoutFrame` is in its bounds coordinates and moves
  with `contentOffset` at once, without a layout pass (no keyboard, 390 by 844: minY 778 at offset -62, 818 after
  `setContentOffset` by 40), as `frameLayoutGuide.layoutFrame` does; so the keyboard's top in the visible bounds is
  `keyboardLayoutGuide.layoutFrame.minY - contentOffset.y` measured from the frame's top (840 here before and after the
  scroll: the frame's 844 less the bottom safe area of 4; the top inset is 62).

### Task 5

- **The gates run in the Global Constraints' order** (the pre-flight ruling over the brief's list): in
  `lineTextDidChange`, after `read`, `slash == nil`; then `slashOpening`: the inserted words compared with `"/"` (or,
  for a read that ends a composition, their last character), then the flags (`isMarkingText`, `isGivingUpKeyboard`,
  `leavingPage`, `committingFromOutside`, `changeIsPasted`, `isFirstResponder`, the line still the read's row), the
  `editableIDs` set read, then the one dictionary read (`rowsByID`, a to-do opens nothing), then
  `SlashTrigger.trigger` with the line's words and selection. It takes no page and walks nothing.
- **`lastRead` is consumed at every report but one**: committed marked text is reported twice, inside
  `super.unmarkText` (`isMarkingText` still set) and after it. A read made in the first is kept for the second (the
  marking gate refuses it there), so a pinyin commit ending in `/` opens the list. Otherwise `lineTextDidChange`
  clears it whatever the answer, as do a key the page takes (`pageTakes`, after its own `absorb`) and a line ending
  editing (its commit is read there): a read never outlives its report. `commitHeld` calls no `absorb`, so a
  composition merged with a held change stores nothing (Ruling 8).
- **The paste flag** wraps all of `paste(_:)` (the plain `super.paste` and the cleaned `insertText`), `replacePending`'s
  `replace`, and `flatten`'s two writes. `flatten` runs inside `absorb`, after the change, so its flag is down by the
  time the gates read it; it is set as the brief says, and the words it makes are never a lone `/` anyway (a lone `/`
  needs no cleaning). A drop of a lone `/` (no cleaning, the system's own drop) is not flagged: it opens the list.
- **The rows** are `SlashList.items(query:)` (counted in `slashFilterRuns`), each `pickable` from
  `canPick(kind, in: row, removing: trigger..<caret)` against the page, anchored at `trigger..<caret`. The open lists
  `SlashList.all` with no filter run. `onPick` does nothing (Task 6).
- **Read only when the query changed.** A typed change reports its selection BEFORE `read` has given the page its
  words, so `canPick` would refuse every row against the page's shorter line: `lineSelectionDidChange` reads the list
  only when the line's text is what the page last synced (`text == syncedText`), and the change's own report reads it.
  A read whose query is the one read last runs no filter and shows nothing again, except after a redraw (`afresh`),
  when the page under the rows may have changed (a sync nesting the line refuses the headings).
- **Ruling 3, as built:** a query that lists something sets `usefulLength` to its UTF-16 length; one that lists nothing
  hides the host (`hideCaretList`) and keeps `slash` with no items, until its length is more than `usefulLength + 3`,
  which closes it (`/h2xyz` hidden, `/h2xyzw` closed).
- **Close paths:** `readSlash` closes on the line not being the list's row or not holding the keyboard (another line's
  `textViewDidBeginEditing` reads it), a selection, the caret at or before the `/`, the `/` gone from its offset;
  `lineDidEndEditing` closes it; `show(page:)` and `edit(page:)` of another page close it first; every `redraw` of the
  edited page reads it again (`readSlashAfterRedraw`), closing it when the row has no line shown. **A row scrolled far
  off while the list is open:** the cell is given to another row only through `LineBlockCell.releaseLine` (from
  `prepareForReuse`, or `setWords` with another row id before the id changes), which resigns the line first:
  `textViewDidEndEditing` reaches `lineDidEndEditing`, which closes the list before the line is bound to another row,
  so the host never holds a line of another row. A hand-shown list (`CaretListTests`, no `slash`) is closed by none of
  these.
- `CaretListTests` reads its titles from `SlashList.all`. In `SlashOpenTests` a key path inside `#expect`
  (`allSatisfy(\.pickable)`) failed to compile ("call can throw"); written as a closure.
- **Counts:** the editor's `swift test` 61 tests in 7 suites before, 67 in 8 after. All `DaythreadEditorTests` 542 tests
  in 37 suites (1 known issue) before, 562 in 39 after (1 known issue; the parameterised test counts once). The Mac
  Catalyst build succeeds.
- **The scroll departs from Global Constraints' "one `slash != nil` check per `scrollViewDidScroll`"**, by less: no
  check of `slash` is added there; `pageDidScroll`'s `caretListAnchor != nil` check, already there from Task 4, is the
  one check a scroll with the list closed (or hidden) costs.
- **Fix round 1.**
  - The cleaning path can deliver a lone `/`: `shouldChangeTextIn` with U+FFFC then `/` cleans to `/` and goes through
    `replaceSoon`. The `wordsThatNeedCleaning` case now uses those words; with the `changeIsPasted` gate removed (not
    committed) it failed (`slash` and `caretList` not nil), as did the `pasted` case. So `replace` reports its change
    synchronously, inside `whilePasting`.
  - Measured: an outside change to another line (`w`'s words changed by `replace`) and a redraw that reconfigures `w`
    with the same words (made bold) both leave the list open with its nine rows; `redrawnRows` holds `w` in both. The
    selection report feared from `LineTextView.show(_:)` does not close it; nothing changed for it.
  - After the first gate `slashOpening` also requires `line.markedTextRange == nil` (the outer report of
    `setMarkedText` runs with `isMarkingText` false and the text still marked) and refuses while the line's undo
    manager is undoing or redoing. Measured: an undo of the deletion of a typed `/` puts it back SELECTED (`{0, 1}`), so
    it opened nothing before; a redo of the typed `/` puts it back with the caret after it (`{1, 0}`) and opened the
    list before the gate. `commitComposition`'s fallback `read` clears `lastRead` (no report follows it).
  - A drop: `LineTextView` owns no drop hook of its own (only `UITextDragDelegate`), so nothing is added; a dropped
    lone `/` opens the list (an accepted difference, the controller's).
  - `the_caret_before_the_slash_closes_it` pins "the caret at or before the `/`" alone.
  - Counts after the round: the editor's `swift test` 67 in 8; all `DaythreadEditorTests` 568 tests in 39 suites (1
    known issue); the Mac Catalyst build succeeds.

### Task 6

- **Step 1, measured (an uncommitted probe in `SlashUITests`, on 3750, `iPhone 17, OS=26.5`, default size).** Window
  402 by 874, navigation bar's bottom 116, software keyboard (0, 583, 402, 233), one keyboard. Frames in points (x, y,
  width, height); "gap" is the clear space between the panel and the `/`'s line (its text view's frame) or the
  keyboard's top.
  - `/` in a new line after `Long walk` (Return at its end; the line drawn at the keyboard): line (57, 537, 329, 20.33),
    panel above it (57, 147, 280, 379), gap to the line 11.0, to the keyboard 57.0; eight rows of 52 shown,
    `Heading 2`'s cell (57, 251, 280, 52), wholly inside.
  - `/` in a new line after `Dentist` (the page's last line, near the keyboard): the same frames (line at 537, panel
    above, gaps 11.0 and 57.0).
  - `/` in a new line after `Slept well` dragged near the top (it at y 230.67 before the tap): line (57, 282.67, 329,
    20.33), panel below it (57, 313.67, 280, 242.33), gap to the line 10.67, to the keyboard 27.0; `Heading 2`'s cell
    (57, 417.67, 280, 52), inside.
  - So Task 4's `layoutFrame.minY - contentOffset.y` holds with the real keyboard: at least 10 clear of the keyboard and
    of the `/`'s line in all three. `app.collectionViews["caretList"]` and its cells (each labelled with its title)
    were found at once: the tree reaches the non-cell subview of the page's list.
- **The short page.** The lines seed cannot put the panel under its last line with the keyboard up: the page is longer
  than the room above the keyboard, so at its end the last line sits at the keyboard (537 to 557.33, 26 points left
  above 583), and a `/` there puts the panel above. Writing a shorter page to the server would drop the seed's chips
  and rows from a save, so it was not done: no second test. `testSlashListPicksHeadingByTouch` carries what can be
  proven: after the tap the server holds exactly the seed's lines with the heading after `Long walk` (no line appended
  at the end, no line lifted), the caret in the picked line (the focused line's value empty), one keyboard. The
  recognizer's refusal over empty space under the last line stays proven by the hosted tests of Task 4 only.
- **`pickSlash`** takes the tapped item's kind before `commitComposition` (whose report reads the query again, and may
  list other rows at other indices), then reads the line as `pageTakes` does (`applyPendingReplacement` held, `absorb`,
  `lastRead` cleared), picks against the `/`'s offset and the caret, and on success closes the list BEFORE
  `restructure` (so the redraw's `readSlashAfterRedraw` has nothing to read), reports once and calls `onTyped`. A refused
  pick reports only words it read, and leaves the list open. The list's `onPick` is `{ [weak self] in
  self?.pickSlash($0) }`.
- **The UI test's frames** are read after `waitForTheKeyboardToSettle()` a second time (after the typing), and the
  row is checked inside the panel's frame (it was in every probe; the swipe from the panel's middle stays as the
  fallback). `waitForTheKeyboardToSettle` is a predicate expectation comparing the keyboard's frame with the previous
  poll's.
- **Red:** the hosted command failed to compile with one error, `SlashPickScreenTests.swift:165:27: value of type
  'DocumentViewController' has no member 'pickSlash'`; the UI test failed at its wait after the tap (`SlashUITests.swift:84`,
  the line after `Long walk` still `bulletListItem "/"` after 10 s) with the frame checks before it passing.
  **Bite** (not committed, put back by hand): `didSelectItemAt` with `onPick` removed failed the UI test the same way.
- **Counts:** `SlashPickScreenTests` 7 tests (passed at the first green run); all `DaythreadEditorTests` 568 tests in 39
  suites before, 575 in 40 after (1 known issue both times); the editor's `swift test` 67 in 8 both times; the Mac
  Catalyst build succeeds; `-only-testing:DaythreadTests` at the head 914 Swift tests in 65 suites (1 known issue,
  `SoonTests`' own) and 39 XCTests (6 skipped), passed; `SlashUITests` 1 test, passed.

### Task 7

- **Step 1, measured (an uncommitted probe on 3750, `iPhone 17, OS=26.5`, the software keyboard up, English).** The
  probe logged each `pressesBegan` key and each key command the line ran into its accessibility identifier, which the
  UI test read. After `/sub` in the new line after `Long walk` (rows `Heading 2`, `Heading 3`; `Heading 2`'s cell
  `isSelected` true, `Heading 3`'s false: XCUITest reads the list's highlight):
  - `typeKey(.downArrow, modifierFlags: [])`: delivered as a hardware key, `pressesBegan` with key code 81
    (`UIKeyInputDownArrow`), then the line's own key command (`caretToRowBelow`); with no Task 7 code that took the
    caret to `Notes` and closed the list. `.upArrow`: code 82 and `caretToRowAbove`, back to the line. So the arrows
    reach the line's key commands first, as the brief assumes; the UI test uses the arrow.
  - `typeText("\n")`: the keyboard's Return through `shouldChangeTextIn` (Task 6's run already split a line by it).
  - `typeKey(.escape, modifierFlags: [])` and `typeKey(.delete, modifierFlags: [])`: **not delivered at all** with the
    software keyboard up: no `pressesBegan`, no key command (a probe Escape command that typed `!` typed nothing), the
    line's words unchanged. The brief proves Escape hosted only (the line's command performed as the system performs
    it), so nothing here rests on it; Escape on a hardware keyboard is his check (Task 11).
  - Hosted, a key is the line's own command performed (`Screen.press`, asked first by `Screen.takesKey`); a hosted test
    cannot make a `UIPressesEvent`.
- **The keys.** `keyCommands` adds Escape (`closeList`, priority over the system) only while
  `lineTextViewListIsOpen`, which is true while the `/` list is open in that line's row WITH rows (`slash.items` not
  empty): hidden (Ruling 3) it answers false, so every key is the line's. `canPerformAction` takes ↑, ↓ and Escape for
  the list only while nothing is marked (`listTakesKeys`); the arrows otherwise leave the row as before. With the list
  closed a key costs `keyCommands` and `canPerformAction` one delegate call each (`slash == nil` answers at once);
  nothing on the typing path changed (`a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` green).
- **Return** at the top of `line(_:didPress:)`: Return, nothing marked, the list shown in that line's row:
  `pickSlash(caretList.highlighted)`, and true. **A refused row under the highlight** (decided; the brief names only
  "every row refused"): the highlight never rests on a refused row (it starts on the first pickable one and the arrows
  skip refused ones), and a pick the page refuses at the moment of Return (the page changed under the rows) picks
  nothing, the list stays, and the line takes no Return: no new paragraph under a list he is looking at. With no row
  highlighted (every row refused) the same. While marked Return only commits (`insertText` and `shouldChangeTextIn`
  never reach `line(_:didPress:)` then).
- **`pickSlash`, fix (1):** `commitComposition()` is called unconditionally (it returns at once when nothing composes):
  a composition whose marked text ended without the line being told (`composingRow` set, nothing marked; made in the
  test as `commit_composition_ends_a_composition_the_system_ended_silently` makes it) was picked over with the page
  still composing. `a_pick_ends_a_composition_the_system_ended_silently` failed first (`isComposing` still true, no
  `done`), passes now.
- **`pickSlash`, fix (2), measured, no code:** the premise (a pick from a stale offset after the commit) is false, so
  nothing was changed for it. `SlashState.row` and `.trigger` are constants and the commit cannot open another list
  (`committingFromOutside` gates `slashOpening`), so after the commit `slash` is either nil or the list with the same
  row and `/` offset; and the page's `pick` refuses a range that does not start at a `/`
  (`EditablePage+Kinds.swift:81-82`, `canPick`). Which states pick: the list still open after the commit, shown or
  hidden (the kind he chose, his committed words removed with the query, Ruling 10); the list closed by the commit's
  read because the query grew past the useful length plus 3, the `/` still at its offset in its row (the same);
  **not**: the list closed by a redraw that found the `/` moved or gone (no `/` at the offset: the page refuses), the
  row gone or the line not holding the keyboard (guards), the caret at or before the `/`. Pinned by
  `a_commit_that_moved_the_slash_picks_nothing` (a merge puts `X/he` in the row: nothing picked, the list closed) and
  `a_commit_past_the_useful_length_still_picks` (`/h` then `xyzw` composed: Heading 1 picked, the line emptied); both
  passed before the change and after. A `/` the merge moved while another `/` lands at the old offset cannot be told
  from the list's own (Ruling 8 reads the character at the offset); that stays as Ruling 8 has it.
- **Red:** the hosted command failed to compile, `SlashKeyTests.swift:108:30: error: value of type 'any
  LineTextViewDelegate' has no member 'lineTextViewListIsOpen'` (and `:229:31`, the same). Run without those two lines
  (not committed), 7 of 13 failed (Return split, the arrows left the row, no Escape command, a refused list's Return
  split, the silent composition not ended); the marked, backspaced, hidden and no-list cases and both fix (2) pins
  passed (they hold as before). The UI test failed at `SlashUITests.swift:151` ("the down arrow moved the highlight to
  Heading 3", after its checks before the key passed: `Heading 2` selected, `Heading 3` not, the server's line a bullet
  `/sub`). **Bite** (not committed, put back by hand, `cmp` equal): the Return branch of `line(_:didPress:)` removed,
  the UI test failed at `:156`: the server held `bulletListItem "/sub"` then `bulletListItem ""` after `Long walk` (the
  line split), not a heading.
- `InputMethodTests`' `RefusesOneResign` (a pass-through delegate) gains the three calls.
- **Counts:** `SlashKeyTests` 13 tests; `KeyTests` (17 tests), `JumpTests` (20) and `InputMethodTests` (28) unchanged
  and green, with `SlashOpenTests` and `SlashPickScreenTests` (105 tests in 7 suites in that run); all
  `DaythreadEditorTests` 575 tests in 40 suites before, 588 in 41 after (1 known issue both times); the editor's
  `swift test` 67 in 8 both times; the Mac Catalyst build succeeds; `SlashUITests` alone (`ui-test.sh
  -only-testing:DaythreadUITests/SlashUITests`) 2 tests, passed (`ui-test.sh --part a -only-testing:…` runs the whole
  part, since `--part` adds every class of it: that run was stopped by the builder and repeated as the class alone);
  `-only-testing:DaythreadTests` at the head 914 Swift tests in 65 suites (1 known issue) and 39 XCTests (6 skipped),
  passed.

### Task 8

- **Measured first: the accessibility order.** Hosted (an uncommitted probe walking the tree from the page's view with
  the list open): with no assistive technology running the tree is empty: the page's collection view, the panel, its
  list and the window all answer `accessibilityElementCount() == 0` and `accessibilityElements == nil`, and the cells
  have no label and no traits of their own (`isVoiceOverRunning` false). So a hosted test cannot say the order; what it
  shows is the subviews' order, the panel last, after the cells and the scroll indicators. Measured instead through
  XCUITest's tree (an uncommitted probe in `SlashUITests` on 3750, `iPhone 17, OS=26.5`, default size, the keyboard up:
  `/` in a new line after `Long walk`, the panel above it at (57, 147, 280, 379), the line at y 521): the page's
  collection view lists its children **by their frames, top to bottom**, and the panel is one of them, between the rows
  whose tops lie above and below its top: `TODO`, `Pack the bags`, `Hold my circle`, `Events` (y 112.3), then the
  panel's list (`caretList`, its cells `Task` (Selected) … `Body`, the eight laid out), then `9:30 AM, Standup, in
  Notes` (y 168.7), … `Long walk`, `/` (the line, y 521), `Notes`, … So VoiceOver reads the list in its place on
  screen: when it lies **below** the line (its top 10 points under the line's words, above the next row's top) the next
  swipe from the line is its first row; when it lies **above** the line (near the keyboard, the common case on the
  phone) it comes before the rows it covers, several swipes back from the line. The page's rows under the panel stay in
  the tree. Nothing was built on the order (no reordering of the page's elements); it is left as measured, a concern
  for the controller and his check (Task 11).
- **Ruled (controller, R18):** the order stays the system's (by frame), no `accessibilityElements` override; so that a
  pick never depends on it, the line holding the `/` offers each pickable row as a custom action, named by its title,
  first, while the list shows rows (built only when VoiceOver asks; an action whose item is no longer listed or
  pickable answers false and changes nothing).
- **Measured: the nine rows at every size** (a hosted probe, not committed: the panel's own list, all nine rows laid
  out, `UIListContentConfiguration.cell()`), heights in points, the one-word row first: `.large` 52 at 280, 350 and
  360 wide, none wraps; `.extraExtraExtraLarge` 59, none wraps; AX1 (`accessibilityMedium`) 63.67, none; AX2 69.67,
  none; AX3 78: `Numbered List` wraps to two lines, 126, at 280 (not at 350 or 360); AX4 86.33: `Numbered List` 142.33
  at 280 (one line at 350 and 360); AX5 93.33: `Numbered List` 155.33 at 280, 350 and 360. No other title wraps; no
  title is cut (the cell grows). 280 is the panel's width at the accessibility sizes in a 320-point window
  (`min(360, 320 - 40)`), 350 in a 390-point one, 360 from 400. Nine rows at AX5 lay out to 902 against 9 × 93.33 = 840.
- **So the panel's height comes from the rows as laid out.** `CaretListPlacement.frame` takes `rowsHeight` (optional:
  the pure cases keep `rows × rowHeight`); `rowHeight`, the one-word row, stays the caps' unit (two and a half rows),
  so the caps hold. `CaretList.rowsHeight(width:)` measures each shown row once per size category and width in a list
  of its own (as `rowHeight` does), tall enough that every row is laid out rather than estimated, and keeps the sum
  while the rows stay: a placement (a scroll frame) costs one comparison when nothing changed. The width is
  `CaretListPlacement.panelWidth(accessibilitySizes:in:)`, which the frame uses too. Before it, `/num` at AX5 placed a
  panel 93.33 tall over its one row of 155.33 (`at_the_largest_size_a_title_that_wraps_makes_the_panel_taller`).
- **VoiceOver.** The rows are a `CaretList.RowCell` (a `UICollectionViewListCell`) whose `accessibilityLabel` is the
  title, `accessibilityValue` the secondary text (nil for `/`, Correction 12), and `accessibilityTraits` read off the
  cell when asked: `.button`, `.notEnabled` added when refused, `.selected` while highlighted. The count is spoken by
  `announce` once, in `openSlashIfTyped` (`9 choices`; `1 choice` for one): nothing per keystroke with no list, nothing
  as he filters. No `.screenChanged` or `.layoutChanged` is posted with the list.
- **The text size.** `rowHeight` and the rows are cached by size category, so a new category measures them again; the
  existing content size registration's next turn (`revealCaretAfterTextSizeChange`) lays the page out and places the
  list again. `a_text_size_change_while_open_places_it_again` passed before the change as well (the page's layout after
  the change placed it, `viewDidLayoutSubviews` seeing new inputs); the explicit placement is the brief's.
- **Carried from Task 7's review.** (1) `LineTextView.keyCommands` adds Escape only while the list takes keys
  (`listTakesKeys`: nothing marked): while he composes no Escape command is offered at all
  (`while_marked_the_line_offers_no_escape_command`). (2) `CaretList.show(_:keepingHighlight:)`: `readSlash` passes
  `keepingHighlight` when the query is the one shown (a redraw, `afresh`); the highlight stays when the rows' words are
  the same and the highlighted row can still be picked, and goes back to the first pickable row at any change of the
  query, even one listing the same rows (`/he` then `/hea`; `a_redraw_keeps_the_highlight_and_a_new_query_resets_it`).
- **Red:** the hosted command and `swift test` failed to compile, `extra argument 'rowsHeight' in call`
  (`CaretListAccessTests.swift:66`, `CaretListPlacementTests.swift:21`). Run with that argument removed (not
  committed): 6 of 24 failed: `opening_says_how_many_choices` (`spoken == ["9 choices"]`, at open and after `h`),
  `each_row_reads_its_title_and_a_refused_one_is_not_enabled` (no labels, no `.button`, no `.notEnabled`),
  `the_highlighted_row_is_selected`, `at_the_largest_size_a_title_that_wraps_makes_the_panel_taller` (the panel under
  its row's height), `while_marked_the_line_offers_no_escape_command`, `a_redraw_keeps_the_highlight_and_a_new_query_resets_it`
  (`highlighted == 2`); the focus test, the two size tests on width and the text size test passed already.
- **Counts:** `CaretListAccessTests` 9 tests; with `SlashKeyTests`, `CaretListTests`, `SlashOpenTests` and
  `SlashPickScreenTests` 67 tests in 6 suites, passed. All `DaythreadEditorTests` 588 tests in 41 suites before, 600 in
  42 after (1 known issue both times; the 12 new: 9 here, 2 in `SlashKeyTests`, 1 placement case);
  `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` green. The editor's `swift test` 67 in 8
  before, 68 in 8 after. The Mac Catalyst build succeeds. The cells' label and selected state are now the cell's own
  (`RowCell`), which the UI tests read: `SlashUITests` alone (`ui-test.sh -only-testing:DaythreadUITests/SlashUITests`)
  2 tests, passed. Nothing outside the editor package changed: no `DaythreadTests` run.
- **Fix round 1 (R18).** `LineTextViewDelegate.lineTextViewListActions` (one call from the line's
  `accessibilityCustomActions` getter) returns `slashListActions(at:)`: while the list shows rows in that line's row,
  one action per pickable row, named by its title, before the row's own actions and the chips' days; performed, it
  finds its item in the list as it is then (same row, still listed, still pickable) and calls `pickSlash` (now
  answering whether it picked), else answers false. Nothing is built on open, filter or keystroke. New tests (red
  against round 0's code): `while_open_the_line_offers_its_pickable_rows_first`, `after_a_query_only_the_listed_rows`,
  `closed_hidden_or_in_another_row_the_line_offers_none_of_the_list_s` (no list actions), `performing_a_row_s_action_picks_it`
  and `an_action_whose_row_is_gone_does_nothing` (no such action), `a_chip_s_day_still_follows_the_rows` failed;
  `the_announced_words_for_one_and_for_nine` passed (the words were right, only unreached). The two and a half rows
  check now takes its room in the visible bounds on the side placed. Counts: `CaretListAccessTests` 16; with
  `SlashKeyTests`, `SlashPickScreenTests`, `SlashOpenTests`, `RowActionsTests`, `ChipTapTests`, `RowVoiceOverTests`
  and `InputMethodTests` 130 tests in 9 suites, passed; all `DaythreadEditorTests` 607 in 42 (1 known issue); the
  editor's `swift test` 68 in 8; the Mac Catalyst build succeeds. No UI test reads the line's custom actions: no UI run.

### Task 9

- **`SlashCostTests`** (on request, the suite `.enabled(if: DAYTHREAD_FEEL_BUDGET == "1")`, as `LineMoveCostTests`
  and `PillCostTests`: without it the four tests are skipped). Each measures from the call to the page's list laid
  out (`layoutIfNeeded` returned), the caret at the end of `l150` (`Line 150`) of 300 paragraphs, scrolled to the
  middle.
- **M10** times `slashOpening(in:after:)` on a line that holds `Line 150/` with the caret after the `/` (his `/` typed,
  then `closeSlash()`), so the read of `/` passes every gate and returns 8; the read of `x` is turned away by the first.
- **M2's cells:** "its nine cells made" is false at the phone's width (seven rows in the panel); the test asserts nine
  rows listed and one cell for each row whose frame lies in the panel's list. The reopen on the same screen is printed
  beside it, unbudgeted, to tell the measuring lists from the rest.
- **M3** asserts the list open and shown through the 50 (rows five then nine, 50 applies, 50 filter runs) and closed
  through the second 50 (the `/` deleted, the same line).
- **The scroll** asserts 60 placements with the list open and none closed, and that no scroll closed it.
- **Misses, reported, not tuned around:** M2 (about 19 against 16; the one named change measured and reverted) and M3
  (3.57 to 4.11 against 2 in this round's runs; all eight runs under "Cost, measured", R20); figures and breakdowns
  under "Cost, measured". The M10 bar does not bite at 0.001 ms (the call costs under it); it was shown to bite at
  0.00001 ms.
- **Counts:** all `DaythreadEditorTests` without the budget variable 607 tests in 42 suites (1 known issue) before,
  611 in 43 after (1 known issue): the suite and its four tests are counted and skipped ("only when asked"), as
  `LineMoveCostTests` and `PillCostTests` are. The editor's `swift test` 68 in 8 before and after.
- **Ruled (controller, round 1).** The measurements, the seven cells at the phone's width and M10's bite at 0.00001 ms
  stand. **R19: the measured heights are one store for the process**, shared by every `CaretList`, keyed by the size
  category, the legibility weight (Bold Text, missing from Task 8's key, a minor of its review, closed here), the width
  and the row's title and secondary text; the same measuring code runs on a miss; Ruling 14 stands (no host before the
  first `/`). **M3: a bounded look** (the split, then three named changes tried one at a time, kept only at 0.3 ms or
  more off M3's difference with every hosted test green), then the controller rules on the bar.
- **R19 as built.** `CaretList.laidOutHeights` is a `private static` dictionary keyed by `LaidOut` (`Traits`: category
  and `legibilityWeight`; width; title; secondary); the one-word unit row (`rowHeight`) is a key of the same store at
  `CaretListPlacement.width`. `shownRowsHeight` stays the instance's, keyed by the same `Traits`.
  `measuringListsBuilt` (static, counted in `measure`) and `forgetMeasuredHeights()` (tests) are new.
  `CaretListHeightTests` (5 tests) empty the store first. **Red:** the hosted command failed to compile (`type
  'CaretList' has no member 'measuringListsBuilt'` / `'forgetMeasuredHeights'`). With the counter added and the caches
  still each list's (not committed): `a_second_screen_at_the_same_size_and_width_measures_nothing` failed
  (`second.built == 0`); the first-open, category, width and bold tests passed (each fresh screen measured anyway).
  Shown to bite against the shared store with a key part removed (not committed, put back, `cmp` equal): the weight
  out of the key failed `bold_text_measures_again`; the category and the width out failed
  `another_size_category_measures_again` and `another_width_measures_again`. **A test fix in the green commit:** the
  window's `traitOverrides.legibilityWeight` reaches its views only at a later turn (measured: the window bold, the
  page's list and the host regular in the same turn), so the bold case waits for the page's list to be bold before
  typing, and each open asserts the host's weight.
- **M3's look, as done.** The split and the two changes were measured with an uncommitted instrumentation
  (`DispatchTime` around each part; each candidate switched by a test-runner variable so one build alternated base and
  candidate in one sitting). Nothing kept (numbers under "Cost, measured"); (3) not tried, its inputs can change.
- **Counts (round 1):** all `DaythreadEditorTests` without the budget variable 611 tests in 43 suites (1 known issue)
  before, 616 in 44 after (1 known issue; the 5 new `CaretListHeightTests`), run after the feat commit and again at the
  end with the instrumentation removed; the editor's `swift test` 68 in 8; the Mac Catalyst build succeeds;
  `SlashUITests` alone (`ui-test.sh -only-testing:DaythreadUITests/SlashUITests`, on 3750, from 01:00) 2 tests,
  passed.
- **Ruled (controller, R20).** Correction 6's bar (a keystroke with the list open within 2 ms of one without) is not
  met: 3.57 to 4.26 over eight runs (4.11, 3.60, 3.57 at `9bae7a17`; 3.66, 3.83, 3.93 at `c24b64c6`; 4.22 at
  `fa237b13`; 4.26 at `9f7cfa6b`), with the open medians 7.00 to 7.58. The cost is the system list applying a changed
  set of rows and configuring their cells (the bounded look moved nothing); removing it means drawing the rows without
  the system's list cells, which this slice does not do. What he feels is the whole keystroke with the list open, about 7.0 to 7.6 ms on a loaded
  machine, under one frame at 120 Hz (8.33 ms). So the test is `a_keystroke_with_the_list_open_is_within_a_frame`,
  its bar the list-open median under 8.33 ms; the closed median and the difference are still measured and printed
  every run, and no longer fail it. *Cost if wrong:* on a slower device a keystroke in the list's query could drop a
  frame at 120 Hz; the remedy is rows drawn without the system's list cells, a slice of its own.
- **Counts (round 2):** all `DaythreadEditorTests` without the budget variable 616 tests in 44 suites (1 known issue)
  before and after (the test renamed, none added); the editor's `swift test` 68 in 8.
- **Fix round 3 (review).** **The horizontal size class is in the store's key** (a plain list cell's margins differ
  between compact and regular width, and the measuring list takes the host's traits; on an iPad at an accessibility
  size the panel is 360 wide in full screen and in a half split). Display scale stays out (under a point of rounding on
  Catalyst). **Red:** `another_horizontal_size_class_measures_again` (two fresh screens at `accessibilityLarge`, 390
  wide, the window's `traitOverrides.horizontalSizeClass` compact then regular, each waited for on the page's list; the
  panels equally wide) failed against `3b36480a`'s parent at `regular.built > 0` alone (`CaretListHeightTests.swift:96`).
  A hosted window takes another size class at the same width. **M2's test** now says what it times since R19 and
  asserts its 20 timed opens build no measuring list. **The store is unbounded but small today** (categories ×
  weights × size classes × widths × ten rows); a later list of his own words in `CaretList` must cap it (a comment
  beside it says so).
- **Counts (round 3):** all `DaythreadEditorTests` without the budget variable 616 tests in 44 suites (1 known issue)
  before, 617 in 44 after (1 known issue); `CaretListHeightTests` 6 and `CaretListAccessTests` 16, passed; the
  editor's `swift test` 68 in 8; the Mac Catalyst build succeeds.

### Task 10

- **The looks** (`SlashUITests.testTheSlashListLooks`, on request, `TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1`; one run from
  01:28, 525 s with the build, the test 406 s, passed; `iPhone 17, OS=26.5`, on 3750, the seed put back after each
  look): four looks at the default and the largest size (`-UIPreferredContentSizeCategoryName
  UICTContentSizeCategoryAccessibilityXXXL`), light and dark (`XCUIDevice.shared.appearance`, put back to `.light` in a
  synchronous teardown block), each a fresh launch, sixteen screenshots in `tests/evidence/native-phase-1f2/`. The
  placement is the rule's, not forced: a new line after `Long walk` lands right above the keyboard and the panel opens
  ABOVE it (as Task 6 measured); the panel BELOW its line is the new line after `Slept well` near the top of the
  screen. Frames in points (window 402 by 874, the keyboard's top 583 in every look) (round 0; superseded by Round 1
  below: x 32 and 112; the panel does clip):

  | look | default | largest |
  |---|---|---|
  | `after-long-walk-*`: `/` in a new line after `Long walk`, nine rows, `Task` highlighted | panel (57, 147, 280, 379) above the line at y 537; 7 rows shown whole | panel (42, 126, 360, 357) above the line at y 494; 3 rows whole (rows 93.33) |
  | `filtered-h-*`: then `h` | (57, 266, 280, 260), the five rows `Heading 2`, `Heading 1`, `Heading 3`, `Body`, `Separator`, `Heading 2` highlighted | (42, 126, 360, 357), 3 rows whole |
  | `after-slept-well-*`: `/` in a new line after `Slept well` | panel (57, 313.67, 280, 242.33) below the line at y 282.67; 4 rows whole | (42, 317.67, 360, 238.33) below the line at y 243.67; 2 rows whole |
  | `nested-basil-*`: `/` at `Basil`'s end | (112.67, 147, 280, 379) above `Basil/` at y 537; the three headings dimmed | (42, 126, 360, 357) above it at y 494; `Heading 2` dimmed |

  Each asserts the rows shown wholly inside the panel (top to bottom, the list's first ones, two at least) by their
  titles, the highlighted row selected, the panel inside the window and at least 10 points clear of the keyboard and
  of the `/`'s line; in `nested-basil` each shown heading row not enabled and the others enabled; at the largest size
  the panel at least 2.5 of its shortest row tall (357 and 238.33 against 233.33) and each shown row's title inside
  its row.
- **Seen, each file read** (round 0; superseded by Round 1 below: x 32 and 112; the panel does clip): light and dark alike, the panel is a rounded card with a soft shadow on the material, the
  highlighted row in the system's grey selection, titles only in the body style; the page's lines show beside it and
  around it, and the `/`'s line and its caret are never under it. In `nested-basil` the three heading rows are drawn
  in the tertiary grey, `Task`, `Bullet List`, `Quote` and `Numbered List` in the label colour. At the largest size the
  titles are large and whole (one line each; `Numbered List` is not among the rows shown), the panel 360 wide from
  x 42 to the window's right edge (the web's `shift()` with no padding). **Two things a person may notice:** (1) where
  the panel's last row is cut by its bottom edge (`after-slept-well-*`, the `filtered-h-largest-*` and
  `after-long-walk-largest-*` shots), that row's title is drawn past the panel's rounded bottom edge (the descenders
  of `Heading 3` at the default size, of `Heading 2`, `Heading 1` and `Body` at the largest), and in `after-slept-well`
  it meets the page's line just under the panel (`Cherry tomatoes`, `Garden`): the panel's list does not clip its rows
  to the panel's shape. Seen on the screenshots only, not measured; nothing was changed (product code, not this
  task's). (2) The panel at the largest size touches the window's right edge.
- **The bite** (not committed; `CaretListPlacement.swift` put back, `cmp` equal): the flip above made dead
  (`if false, roomBelow < roomWanted, …`): the first look's panel is placed below the line after `Long walk` with 6
  points of room, and the test failed at `SlashUITests.swift:300`, "the list's first row Task,
  after-long-walk-default-light": no row of the list could be shown.
- **`bringNearTheTop`** drags the page until the line is within 40 points under the navigation bar; at the default size
  `Slept well` stood at the frames Task 6 measured (the new line at 282.67).
- **The whole run** (Global Constraints), each run its own taking of the lock and its own watchdog, at
  `83ed025b` (the looks test committed; nothing of the app changed after it):
  - The app's unit tests (`-only-testing:DaythreadTests`, watchdog 30 minutes; 01:40 to 01:54): **13.9 minutes**
    (834 s), passed: 914 Swift tests in 65 suites (1 known issue) and 39 XCTests (6 skipped), as before. The known
    flake `DayLineTests.a_line_gone_by_the_jump_says_couldnt_find_that_line` did not fail.
  - `ui-test.sh --part a` (watchdog 50; 01:54 to 02:23): **29.1 minutes** (1748 s), passed: 72 tests, 1 skipped
    (`testTheSlashListLooks`, on request), 0 failures; `SlashUITests` 3 tests, 1 skipped, 42.0 s.
  - `ui-test.sh --part b` (watchdog 50; 02:24 to 02:50): **26.3 minutes** (1575 s), **failed**: 71 test cases, 60
    passed, 10 skipped (on request), **1 failed**: `DayRowSheetsUITests.test_day_row_sheets_looks` at
    `DayRowSheetsUITests.swift:378`, "upright" (the test runner restarted after it, as after any failure there, and
    ran the rest of the part: every other test passed).
  - **The failure, read** (the result bundle's log and screenshots): in `afterARotation` the app turned to landscape
    (`ROTATION: the app turned`, `Stop repeating`'s line 678 wide against 330 upright); `touchBothControls` then
    tapped `Sand the door`'s line, which jumps the page to `Fix the door`'s line (the screenshot `the line touched,
    landscape`: `Mount the mirror`, `Fix the door`, `Sand the door`, `Plan the trip` on screen, `Stop repeating`
    scrolled off above); back in portrait the test waits 15 s for `Stop repeating`'s line to exist at its upright
    width without bringing it on screen, and the list holds no row scrolled off, so `stop.exists` stays false (the
    log polls it 15 times, each "Checking existence"). Nothing of the `/` list is on that path (no `/` typed, no host
    made). **Run again alone** (`ui-test.sh -only-testing:DaythreadUITests/DayRowSheetsUITests`, 02:50 to 02:57,
    424 s): the same test failed the same way at `:378`; the class's other 7 tests passed. **On main** (`f415a912`, a
    detached worktree in the scratch folder with its own derived data, the test alone, 02:58 to 03:03, 308 s): the
    same failure at `:378`, the same `ROTATION` line. So it is not this slice's: the test fails on the base today
    (Friday, Dec 11, the seed's today); 1f.3a's whole run passed it. Nothing was changed for it (the test is not this
    task's, and the rule forbids changing the app to make a UI test pass). Main's worktree was removed afterwards.
  - The parts differ by 2.8 minutes (29.1 against 26.3): no rebalancing. The whole run's counts: 914 Swift tests and
    39 XCTests (6 skipped) in the unit run, and 143 UI test cases (72 + 71; 11 skipped, 1 failed).
- **Hand checks added while building** (for the controller to carry into Task 11):
  - A tap on a row of the list on a page of two lines: only the pick happens, no line added at the end.
  - Escape, the arrows and Return on a hardware keyboard, with and without a Chinese composition open over the list
    (Escape cancels the composition, the candidates take the arrows and Return).
  - A lone `/` dragged into a line opens the list (accepted).
  - VoiceOver: `9 choices` heard whole after the typed `/`, the rows where the panel sits, the line's custom actions
    picking.
  - Whether a paste of a lone `/` opens nothing on a device.
  - At the largest text size the panel 10 pt clear of the screen's right edge (R21).
  - The scroll indicators flashed once when the nine rows open (R22), not again as he types the query.
  - A cut last row above a page line (R24): does it read as one line?
- **The controller's rulings, round 1:**
  - **R21:** the panel keeps 10 pt from the bounds' left and right edges whenever it fits, in both writing directions
    (over the port of the web's `shift()` with no padding).
  - **R22:** when the list opens with rows taller than the panel, its scroll indicators are flashed once; at open only.
  - **R23:** `DayRowSheetsUITests.test_day_row_sheets_looks` fixed on this branch, test code only.
  - **R24:** the part-shown last row stays as the system list draws it, cut at the panel's edge; the panel's height is
    not snapped to whole rows (the web's menu cuts its last row the same way; the remedy if wrong is a height snapped to
    whole rows and a half, one function in `CaretListPlacement`).
  - **R25:** `c706f0a2` keeps its `fix(native):` prefix (main carries 76 `fix(native):` commits; history is not
    rewritten).
  - The two parentheses in Task 9's M3 bullet were authorised by the controller (Task 9's deferred minor, carried to
    this task), and now read "the first round's three runs".
- **Round 1, as built:**
  - **The cut row (concern 1) was not a clipping fault.** The panel's material clips (`clipsToBounds`, a 13 pt
    continuous corner) and so does the list inside it (read off the views in a hosted probe). Read pixel by pixel at
    3x, round 0's `after-slept-well-default-light` and `-largest-light` show `Heading 3`'s (and `Heading 2`'s) glyphs
    cut flat at the panel's bottom edge, with the page's `Cherry tomatoes` (`Garden`) cut flat just under it: the
    two halves meet at the faint border and read as one line drawn past the panel. Nothing changed for it; a hosted
    guard was added (`CaretListTests.the_rows_are_clipped_to_the_rounded_panel_and_its_shadow_is_not`), green from its
    first run: it proves the structure that clips (a view holding the list masks to its bounds with a 13 pt continuous
    corner and is the panel's bounds; the panel itself unclipped, drawing the shadow), not the drawn look, which the
    retaken screenshots show. The looks test can assert
    nothing more of it without pixels: the retaken screenshots are the proof.
  - **R21** in `CaretListPlacement.frame` (`sideMargin` 10). Cases changed: `shifted_inside_at_the_right_edge` 110 to
    100, `wide_shifted_inside` 744 to 734; added: the 360-wide panel in a 402 window anchored at 42 sits at 32, a panel
    that fits is unmoved (57; right to left 22), a `/` near the left edge pulled to 10 and no further (both directions,
    and 30 in bounds starting at 20), right to left at the right edge 100. Before, a panel wider than the bounds was
    pushed flush with the right edge; the panel's width leaves 20 each side, so the centring is a guard only, and it
    has no test: `frame` works the width out itself (at most the bounds' width less 40), so no input reaches it. The looks
    test asserts the panel at least 10 pt inside the window's sides.
  - **R22:** `showCaretList(opening:)`, passed by the typed `/`'s open only; when the rows as laid out are taller than
    the placed panel, `CaretList.flashIndicators()` flashes at the next layout (`indicatorFlashes` counts). Hosted:
    1 after `/` in 390x844, still 1 after `h` and after a redraw, nothing made by a keystroke with the list closed; 0
    for two rows opened in a 390x1200 window (nine rows never fit: every cap is 420 or less against 468).
  - **R23, the cause:** the rotation branch runs only when the simulator turns the app. In every recorded run before
    this slice it did not (1f.3a's whole run: `DraftUITests` landscape skipped in part a, "two landscape tests" in
    part b; 1e.3c: "the simulator did not turn the app"), so the `upright` wait was never reached. In this slice's
    runs the same simulator (`iPhone 17`, iOS 26.5, the only one of that name on 26.5) turns the app: `DraftUITests`
    and `RowUITests` landscape passed, only `MorningUITests`' skipped. Turned, the landscape touches open `Fix the
    door`'s line (the page's designed jump), `Stop repeating`'s row leaves the screen and is not kept, and back upright
    the wait never sees it. Not the seed (3749's dates change a tag's weekday word, no row), not the jump (1e.3c's
    rule), not a merged slice. Why the simulator turns now is not established. The test now waits for the window
    upright, scrolls to the top and `reach`es the row before reading its width; alone: passed, 520 s.
  - **Runs at `54e9478b`**, each inside the lock with its watchdog, the clock between 03:16 and 04:56, free disk 63 GB
    or more: all `DaythreadEditorTests` 624 tests in 44 suites passed (1 known issue, `PillTests`), 275 s; `swift
    test` 72 in 8 suites; the Catalyst build succeeded. `SlashCostTests` with the budget on: M10 median 0.0000 ms
    (none) and 0.0007 ms (`/`) against 0.1; M2 11.95 ms against 16 (no measuring list built, 7 cells each); M3 open
    7.06 ms against 8.33 (closed 3.37, difference 3.68, R20); the scroll 1.23 open, 0.89 closed, difference 0.34 against
    1. The looks again: passed, 471 s with the build; the default panel at x 57 (`nested-basil` 112, was 112.67), the
    largest at x 32 to 392; the sixteen screenshots replaced. The whole run: app unit tests 836 s (914 Swift tests in
    65 suites, 1 known issue; 39 XCTests, 6 skipped), passed; `--part a` 1751 s (72 tests, 1 skipped), passed;
    `--part b` 1907 s (71 tests, 10 skipped), passed, `test_day_row_sheets_looks` among them with the app turned.

### Task 11

### The fix wave

The whole-branch review found no Critical and no Important issue, and five minors: Return with the `/` line scrolled
out of view (F1), the panel's inner list answering a status-bar tap (F2), a test owed by Task 7 (F3), a dead centring
branch in the placement (F4), and four places in the docs (F5). Built on `d95bbc83`, behaviour tests first.

- **R26 (ruled with the fix wave):** Return with the list open picks the highlighted row whether or not the `/` line's
  cell is on screen, as the web's menu picks on Enter wherever the page is scrolled; the pick acts on the line holding
  the caret.
- **F1, measured: the premise is false; no product change.** `return_picks_with_the_slash_line_scrolled_out_of_view`
  (`SlashKeyTests`): 41 lines, `/h2` typed in the first, the page scrolled to its end (offset 1549 with a 62-point top
  inset; the line's row at y 0 to 52, the visible bounds from 1611). The first form of the test asserted, as the brief
  asked, that the line's index path had left `indexPathsForVisibleItems` and that `cellForItem` answered nil or a hidden
  cell: both failed. Measured: UIKit keeps the cell of the line that holds the keyboard after it scrolls away, still in
  `indexPathsForVisibleItems` (`[0, 29, …, 40]`), not hidden, at its frame, and still so after three seconds of
  run-loop turns. So `shownCell(at:)` answers with it, `lineView(for:)` finds the line, and `pickSlash` picks. The test
  now asserts the scroll by the row's frame against the visible bounds (and that the line keeps the keyboard and the list
  stays shown): Return makes the row a level-2 heading with no words, splits nothing, closes the list, one report.
  Green at once (`b631dbfd` says so); kept as R26's guard. The arrows and Escape in the same state
  (`the_arrows_and_escape_work_with_the_slash_line_scrolled_out_of_view`): ↓ ↓ ↑ move the highlight 0, 2, 1, Escape
  closes and keeps `/`; green at once, nothing swallowed.
- **F2.** `a_status_bar_tap_stays_the_page_s_with_the_panel_shown` (`CaretListTests`), red at `7fff2fa8`:
  `Expectation failed: !panel.list.scrollsToTop`. Green with `list.scrollsToTop = false` in `CaretList.init`
  (`32ee8226`); the page's list keeps `true`.
- **F3.** `after_escape_typing_on_keeps_it_closed_and_a_new_slash_opens_it` (`SlashKeyTests`): `/h`, Escape, `ead`
  typed (`/head`, `slash == nil`, panel hidden), then ` /` opens nine rows. Green at once, as expected.
- **F4.** `CaretListPlacement.frame`: the centring `else` and its comment removed; the side clamp is unconditional
  (`97c55edf`). `CaretListPlacementTests` unchanged and green (`swift test`: 72 tests in 8 suites).
- **F5.** `native-phase-1.md`, As built (1f.2): `changeIsPasted` is set for the length of a paste or a cleaned drop by
  `whilePasting`, which puts it back, and the trigger check only reads it (the original sentence kept); R26 beside the
  keys; F2 beside the regular-width placement. `native-system.md`: a pick while he composes saves twice, the commit
  then the pick (Ruling 10; `a_tap_while_he_composes_commits_then_picks` expects 2); R26; F2. `native-parity.md`,
  "Moving a line": no line drag on the Mac at all (§19.4's "No drag on the Mac", D76; `dragsLinesByDefault` turns
  the list's drag off there), not only no grip (`5c41930c`).
- **The runs** (each in the lock with its watchdog, alone):
  - `swift test` in the editor package: 72 tests in 8 suites passed.
  - All of `DaythreadEditorTests` hosted: 628 tests in 44 suites passed (1 known issue, `PillTests`, as before),
    `** TEST SUCCEEDED **`, 258 s.
  - The Mac Catalyst build: `** BUILD SUCCEEDED **`.
  - `SlashUITests` alone: 3 tests, 1 skipped (the looks, on request only), 0 failures, `** TEST SUCCEEDED **`;
    a first attempt stopped before building, at the seeded servers, for want of `node_modules` in the worktree (linked,
    as the rules say, and run again).
  - `SlashCostTests` with the budget on (the first run after the build): M10 median 0.0001 ms (none) and 0.0018 ms
    (`/`) against 0.1; M2 15.21 ms against 16 (7 cells each, no measuring list built; opened again 7.10); M3 open
    7.51 ms against 8.33, closed 3.81, difference 3.69 (R20's accepted miss); the scroll 1.05 open, 0.79 closed,
    difference 0.27 against 1. 4 tests in 2 suites passed.
- **Hand checks added for Task 11 (his):**
  - On the Mac, a click on a row picks it and the caret stays in the new line.
  - With VoiceOver, the actions rotor keeps its place while the list is open (the line's custom actions are made on
    every read).
  - A tap on the status bar with the panel shown scrolls the page to the top.
  - Return with the `/` line scrolled out of view picks the highlighted row (R26).
