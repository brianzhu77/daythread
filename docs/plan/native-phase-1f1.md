# Native app, phase 1f.1 (moving lines): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On a day page he can edit, a long press on a line that does not hold the caret lifts it (a heading with its
section, any other line with what is nested under it), the caret's line lifts from a quiet grip at its trailing edge, a
2-pt line in the system tint shows where it will land at its depth, and letting go moves it in the page by the web's
rules (`moveInTree`, `sectionRange`, `dropAt`). The move is saved as any edit (`save-editor`), the keyboard stays down,
no caret is placed, and the day screen says `Moved '<words>'` with an `Undo` honoured while the page is still the one
the move made. A to-do's circle keeps its long press menu; guests, the Mac, a page only shown and a row while an
action is out start no drag. Typing is as fast as main's.

**Architecture:** The web lifts the two words of a move (`heldLabel`, `movedNotice`) into `src/domain/line-move.ts`
beside `moveInTree`, and exports three case files, `lines/move.json`, `lines/sections.json`, `lines/words.json` (Task
1, its own pull request). The Core ports `moveInTree` as `EditablePage.move(_:to:)`, `sectionRange` as
`EditablePage.held(by:)` and the two words (Task 2). The editor gains a pure landing over the rows' frames,
`LandingRows` (Task 3), the drop path `moveHeld(_:to:)` with `onMoved` and `restoreMove(to:ifStill:)` (Task 4), the
collection view's own drag and drop through one `LineDrag` delegate object (Task 6), the drop line (Task 7), the
frames' cache and its redraw rules (Task 8) and the grip (Task 9). The day screen shows the notice and answers its
`Undo` (Task 10). A seeded world of its own on port 3750 holds headings, nesting and guests for the real-touch tests
(Task 5). The cost is measured turn about (Task 11), the slice is seen end to end on the simulator and recorded (Task
12); Task 13 is his.

**Tech Stack:** As 1e.3c: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest. `UICollectionViewDragDelegate`
and `UICollectionViewDropDelegate` (the list's own drag; no `UIDragInteraction` of the app's own). TypeScript in Task
1 only (`src/domain/line-move.ts`, `src/components/page-editor.tsx`, `scripts/export-core-fixtures.ts`, `tests/`).
Shell and Node in Task 5's seed only (`native/scripts/ui-test.sh`). No change to `src/` after Task 1; no new command;
two new on-screen strings, both the web's (`Moved '<words>'`, the grip's `Drag current section or block`).

**Spec:** `docs/design/native-phase-1.md` §19 (19.4, D69 to D76, D92, D93, M1, M7, M8, 19.10's two `lines/` files,
19.11, 19.12, 19.13's 1f.1 list, 19.14, 19.16; delegated by the user to the controller and standing as revised; each
remains a ruling he may overrule, with its cost if wrong), and `docs/plan/native-phase-1f-spike.md` (the spike's
measured answers; where it and §19 differ, the spike wins, and the controller's rulings after it bind: below).
`docs/plan/native-phase-1e3c.md`'s Global Constraints, Corrections, "Cost, measured", "Decisions made while building"
and "Whole-branch review" bind here too. Where any of these disagrees with the code, the code wins, and this plan says
so under Corrections.

**Branch:** this plan was written on `claude/native-1f1-plan`, cut from `0cf59fd6` (main after slice 1e.3c, §19 as
revised after its builder check, and the spike's report). **Two pull requests**: Task 1 alone (it touches `src/` and
deploys), then Tasks 2 to 12 on a branch cut from main once Task 1 is merged.

**Status (2026-12-10):** Tasks 1 to 12 built. The slice seen end to end on the simulator against 3750 (Task 12): the
whole `ui-test.sh` run on the full tree (`c41ef166`) passed in 4,247 s (70.8 minutes, the watchdog 75): the app's unit
tests 902 Swift Testing tests in 64 suites (one known issue, by design) and 39 XCTest tests (6 skipped, on request),
the UI tests 133 (8 skipped, on request), no failure. D93's refused drop measured and ruled (Decisions, Task 12).
The whole-branch review's fix wave is built (Decisions, "The fix wave"): its suites, `LinesUITests` alone, the cost
bars and the Mac Catalyst build passed; the whole `ui-test.sh` run on it is the controller's. Task 13 (his checks) is
next.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its tests are seen to fail before the code step and committed with it,
  as 1e.3c's Task 1; the shared cases are generated); Task 5 (a seed: a shell script and two UI-test helpers with no
  behaviour of the app; the seed's own read-back assertions, seen to fail once against a seed changed by hand, a change
  not committed, stand for the red); Task 11 (measurements: each new bar is shown to fail once with its limit turned to
  0.001 ms, a change not committed); Task 12's UI tests and looks (green at once on the merge of 6 to 10: each UI test is
  seen to fail once against the rule it pins made dead, a change not committed, recorded); Task 13 (his checks). **The
  real-touch UI test of each task that builds a control or a gesture (Tasks 6, 9, 10) is NOT exempt: it is part of that
  task's red commit and fails there because the gesture does nothing yet.** **A red commit that does not compile is the
  accepted form of red in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a save. A drop and an Undo of a drop
  are edits of the page like a keystroke: each sets `editedPage` and goes out through `report()` (a `save-editor`, the
  merge path unchanged). **Nothing of the save path changes.** `restoreMove` puts back the page only while the editor's
  page is, byte for byte, the one the move made; any later report withdraws the `Undo` first.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`. `DaythreadSync`
  never imports UIKit. **`MovePlace`, `MoveTarget`, `EditablePage.move`, `held(by:)`, `heldLabel(_:)` and
  `movedNotice(_:)` hold strings and ids only. The editor's `LandingRows` imports Foundation and `DaythreadCore` only
  (no UIKit), so `swift test` runs its rules on the Mac.**
- The server stays the authority. **No change under `src/` after Task 1**, and Task 1 changes no behaviour of the web.
- **A move is not an action** (§15.6's one action at a time): it takes no Undo slot, begins nothing on `AppModel`, and
  is refused while an action is out (`actionsHeld`). Its `Undo` is local (`move-<uuid>`, `usesSlot: false`).
- **Nothing on a keystroke's path changes.** The grip changes no content configuration and no constraint: it is shown
  and placed in the cell's `layoutSubviews` only when the caret enters or leaves the line; the
  drag adds nothing that runs while no drag is held. **Nothing per row runs while no drag is held**; while one is held,
  the rows' frames are read once per cache and the landing is a search by halves (M7).
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).**
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** This slice moves no offset of its own: the drag's autoscroll is the system's.
- **The simulator (`name=iPhone 17,OS=26.5`) is shared: every `xcodebuild` invocation (a build, a test,
  `ui-test.sh`) runs between `until mkdir <lock> 2>/dev/null; do sleep 10; done` and `rmdir <lock>`, the lock being the
  directory
  `/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`,
  and is bounded by a watchdog (this Mac has no `timeout` command): ten minutes for a suite, thirty for one
  `ui-test.sh` class alone, **ninety for the whole `ui-test.sh` run (about 71 minutes with this slice's class; it should
  be split before it grows further, the next slice's plan deciding how)**: a failed async XCTest can hang holding the
  lock. A typing measurement counts only from a run during which
  no other build ran.** The lock's command is, in full:
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the `xcodebuild`,
  then `rmdir "$SIM_LOCK"` (pass or fail). `-project` and `-derivedDataPath` are absolute paths. **A UI test puts no
  wait, scroll or screenshot before a step that must happen while an alert or a notice shows.**
- **NEW: free disk is checked before every test phase**: `df -g /System/Volumes/Data | awk 'NR==2 {print $4}'`; under
  20 (GB), the builder stops and reports before building.
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour), nor runs into it: a builder who
  would start one that cannot end by 00:00 waits for 01:00.
- **A UI test taps `Undo` at once after the drop's notice shows**: its test asserts the notice and taps `Undo` with no
  other wait, scroll or screenshot between the two.
- **CI's compiler is Xcode 26.6 (local 27.2).** It rejects a constant named after a function its own initialiser calls
  inside `#require` or `XCTUnwrap` (name the constant differently; `held`, `landing`, `rows`, `moved`, `grip`, `line`,
  `cell`, `notice` are types', helpers' or fixtures' names in this slice); it refuses a detached task that takes a value
  bound by a loop's tuple pattern (bind through a function's parameter); it refuses a `Task.detached { … }.value` written
  inside a test function: the detached call goes in a function of its own. The controller reads CI after every merged
  task.
- **Hosted package tests cannot run on Mac Catalyst**, so the Mac's rule (D76) is pinned by a hosted test of the flag
  on the simulator and by the Catalyst build; nothing of a drag is tested on the Mac.
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`), which count the main actor's time;
  never a fixed sleep or a fixed count of run-loop turns. A UI test waits for a thing to be on screen with a bounded
  predicate expectation; it never reads a frame once right after `waitForExistence`.** The one exception: `turns()`
  asserts an ABSENCE only, and only after a positive wait in the same test. **`Task.sleep(for:)` is never used for a
  wait that may be cancelled**: `SyncEngine.sleep` is. The editor's tests wait with `Screen.wait(_:until:)`.
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives.** Script an answer
  only after every earlier call was sent and answered, or is deliberately held: wait for it in `server.sent` before
  scripting. **Fake sleeps and held readings are never numbered by arrival where two can race.**
- **A hosted test cannot see a presentation or an appearance inside a synchronous `layoutIfNeeded`.** It waits turn by
  turn for the screen's own flag, forces nothing, asserts in that turn, and is shown to bite with the rule turned off (a
  change not committed, recorded under "Decisions made while building").
- **A count of work proves a cost rule, never a time.** The editor keeps `landingRowsRead` (the times the rows'
  frames were read into a `LandingRows`) and the tests bound it.
- **A menu's item in an editor test is reached through `menuItem(_:_:)` and `performWithSender(nil, target: nil)`, as
  `RowActionsTests` do. A test's fixture that closes a window first dismisses what is presented.**
- **What UIKit does on screen is MEASURED on the simulator before it is fixed. A reviewer's or a brief's claim about a
  frame, a pixel or what VoiceOver reads is measured before it is fixed (this plan's own claims included); a builder who
  measures a premise false stops and reports the numbers**, changing nothing that rests on it.
- **An on-request test that measures an element asserts which element it measured** (its accessibility label or trait,
  the symbol or the words it draws).
- **NEW (1e.3c's lessons): every new control or gesture gets one real-touch UI test INSIDE the task that builds it.** A
  hosted test that sends a control's event by hand does not prove a touch reaches it; on a `UIButton` a
  `.touchUpInside` also runs the primary action's handlers after the `.touchUpInside` actions, so a hosted test of a
  button proves less than it seems. **A real-touch test asserts the state is NOT yet true before the touch**, and is
  shown to bite by making the control or the gesture dead once (`itemsForBeginning` answering `[]`, the grip hidden),
  a change never committed, recorded. **XCUITest cannot `reach` a label lying under a control: a row is brought on
  screen by its frame.** **A coordinate press or tap is preceded by bringing its row (and the drop's target row) on
  screen.** **A UI test's layout must not depend on the weekday** (the lines seed has no repeat and no weekday word in a
  row). Real-touch UI tests do not run in CI (the controller's M10 ruling); the builder runs them on the shared
  simulator and records the run.
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift` (`SeededServer.require`,
  `requireSoon`, and this slice's `requireSave`) and a seed-changed mark (`markSeedChanged(_:page:)`, the page
  `lines-seed-changed`), so a restore that does not land stops its class. A UI test never types a date word.** **NEW:
  this slice's class, `LinesUITests`, runs on its own seed (3750, Task 5); 1e.3c's "a new UI class uses 3749's seed
  unchanged" binds every other class. Every test of it that moves a line waits until the server holds the move (or its
  Undo) before it ends, so nothing of the app's is in flight, and then restores today's page to the seed's document.**
- **A measuring test releases its server on every exit path** (a `defer` or a teardown block, never only its last line).
- **Whatever a task sets on the shared simulator for the whole device (the text size, the appearance, the orientation)
  is put back (`content_size large`, `appearance light`, portrait) as its last step, inside the lock, pass or fail.** A
  UI test prefers the app's own launch arguments (`-UIPreferredContentSizeCategoryName …`).
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one (`endTheAppFirstWhenDone`'s pattern). A UI test that
  writes anything leaves the server as it found it and waits for the server to hold it so.**
- **`SyncState.workspace` is the drawn workspace: a test waits for the state that ends the sequence.**
- **The typing budget is judged turn about (§18.9), never from runs before and after.** Main (in a detached worktree,
  `git worktree add --detach`, carrying the same test-only patch where the head adds a fixture, never committed there)
  and the head are built once each, with their own derived data, and run alternately, main then head, three pairs, in
  one taking of the lock with nothing else running. **The spread** is the largest difference between main's three pair
  medians. A miss is the slice's only when the head's median exceeds its pair's main by more than the spread; main over
  a bar where the head is within the spread is the machine's, recorded with the numbers. A slice's miss stops the plan.
  **A builder who meets a missed bar anywhere runs this control BEFORE it stops: main in a detached worktree in its
  scratch folder with its own derived data, the same tests, three rounds turn about inside the lock, and reports
  both.** This machine runs at load 6 to 13; main itself misses a bar in some runs (the 10-line bar is 4.0065 ms, the
  300-line bar 10.56 ms per keystroke to the list laid out, Debug, simulator).
- **The Native CI job takes 35 to 55 minutes (limit 70) and stops at its first failing step. A new push cancels the
  run in progress.** Push a head only when its own suites pass locally; do not push twice in a row to see a later step.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **A move WRITES on the server (`save-editor`): everything in this plan runs against the tests'
  fake server (`TestServer`) and the seeded local servers only (3750 is this slice's); nothing runs against
  production. The moves on his real workspace are his to make (Task 13).**
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name** (Order and independence).
- **Two tasks built side by side never append to the same place in this plan**: each builder writes its entry under its
  own heading in "Decisions made while building" and "Cost, measured", already present and empty below, and nowhere
  else in this file.
- **A builder writes its report at its own worktree's root** (`REPORT-task-<n>.md`, not committed), and hands back its
  path with the summary.
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …`, English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after, quoted.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN, not only frames the code computed.** Every new thing on screen (the grip, the drop
  line, a lifted section, the notice) is looked at on the real screen at the largest text size.
- "Today" is the app's today (`AppModel.today`), never the device's clock. "Now" is the model's clock
  (`AppModel.now()`), which tests set.
- Every on-screen string is one that exists, verbatim (the table below). `docs/design/native-system.md` gains, in the
  task that first shows each, only the paragraph under the bullet or row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented.** The lift,
  its preview, its timing, the autoscroll and the cancel are the system's (D69, D75); the drop line is the web's
  (`styles.css:954`, 2 px, the tint); the grip is the web's handle (`page-editor.tsx:3086-3101`) as a system symbol in
  the secondary label colour. **Anything at the largest text size and anything translucent is judged on the simulator's
  real screen, by the builder AND described plainly. Real-screen screenshots: default and largest size, light and dark,
  compact width, of the seeded world only; iPad is not shown (one simulator only) and each such task says so plainly.**
- `SchemaV2` of the local store does not change. Nothing of a drag (held ids, the frames, the landing) is stored.
- **Ids are compared by UTF-16 code units everywhere in this slice** (1e.1's rule): in the Core through `CodeUnitKey`
  and `hasSameCodeUnits`, in the editor and the UI through `utf16.elementsEqual` / `utf8.elementsEqual` or the Core's
  answers, never `==` on `String`. Documents are compared the same way (`hasSameCodeUnits`).
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints), after the free-disk check:

- **The web:** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0, no output after the command line);
  `npm run fixtures` (regenerates `fixtures/core/`); **fixtures unchanged:** `node scripts/export-core-fixtures.ts
  --check`, also as CI runs it: `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts
  --check` (exit 0 with no file listed as changed). **The web's look:** a dev server from this checkout started as
  `ui-test.sh`'s `start` does, on port 3761 (never 3000).
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData/editor" -only-testing:DaythreadEditorTests/OnScreen/<Suite>`;
  `-only-testing:DaythreadEditorTests` for all of them. This slice's suites: `LandingOnScreenTests` (Task 3),
  `LineMoveTests` (4), `LineLiftTests` (6), `DropLineTests` (7), `LandingCacheTests` (8), `LineGripTests` (9),
  `LineMoveCostTests` (3 and 11, on request). **Editor (as CI also runs it):** `cd
  "$ROOT/native/Packages/DaythreadEditor" && swift test` (no simulator; the `OnScreen` suites are compiled out where
  UIKit is absent; `LandingTests`, Task 3's pure rules, run here).
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them. This slice's suite:
  `LineMoveScreenTests` (Task 10).
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog 30
  minutes); this slice's class `LinesUITests`; the whole run `"$ROOT/native/scripts/ui-test.sh"` (about 71 minutes,
  watchdog 90 minutes).
  **The seed alone:** `"$ROOT/native/scripts/ui-test.sh" --serve` until it prints `ui-test: seeded the lines on 3750`,
  then Ctrl-C (no simulator, no lock).
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10`, always turn about (Global
  Constraints). **This slice's bars (on request):** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/LineMoveCostTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` (Swift Testing's own line) with no `failed`; for `--check`, exit 0 with no file listed as changed; for
`npm test`, `# fail 0`; for a budget, every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`, judged turn
about; for a bar of `LineMoveCostTests`, its printed median under its bar.

### The strings this slice shows

Two new on screen, both the web's; one spoken. The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Where | Words | Source |
|---|---|---|
| The notice after a drop | `Moved '<words>'`; `Moved 'block'` when the first held line has no words. `<words>` is the first held block's inline text with no page date, NOT trimmed and NOT cut | `movedNotice` (lifted in Task 1 from `page-editor.tsx:2130`) |
| The notice's `Undo` (exists) | `Undo` | `NoticeView` |
| An `Undo` of a move the page no longer is (exists) | `Can't undo · edited since` | `DraftNotice.cantUndo` (the web editor's own refusal, `page-editor.tsx:1681`) |
| The grip's accessibility label | `Drag current section or block` | the web grip's `aria-label` (`page-editor.tsx:3086-3101`) |
| Spoken at the lift (VoiceOver announcement) | `<words>` cut to 40 characters (39 and `…`), then ` · 1 line` or ` · N lines` when more than one block is held; `Image`, `Synced block` or `Empty line` for a block with no words | `heldLabel` (lifted in Task 1 from `holdOf`, `page-editor.tsx:2104`): the web's drag chip |
| Kept | every string of 1c's to 1e.3c's tables, unchanged | |

## Corrections to the spec made by this plan

1. **§19.4 "a placeholder row does not [drag] (it is no block)."** It is a block: `BlockRows` draws a database, page
   link, image, file, button, smart note, synced block, table or code block as a `.placeholder(name:)` row under the
   block's own id (`BlockRow.swift:24`, `BlockRows.swift:128`), and the web both lifts one (`holdOf`'s `Image` and
   `Synced block` labels, `page-editor.tsx:2104`) and lands beside one (`dropAt`'s `landingOf`, `line-drag.ts:37`).
   **A placeholder row lifts and is a landing (before or after, never inside: its children are not listed)**, as the web.
2. **§19.4's "room for the grip" is overruled (the controller's ruling; §18.1's anti-goal holds, the web is the
   model).** The web's grip (`touchHandle`, `page-editor.tsx:3086-3101`; `styles.css:1053`, `position: fixed; right:
   12px`, 32 by 44, centred on the caret's first line; `:1001`, its backing transparent while a line holds the caret) is
   placed over the page and takes nothing from the words. On a 390-wide phone the editor's right padding
   (`styles.css:1087`, 20 px) does not hold all of it, so its leading part lies over the text column's last points: it
   is NOT wholly outside the text column. **The native grip likewise takes NO room: no row grows or rewraps when the
   caret enters it.** It stands at the row's trailing edge, in the row's own trailing margin as far as that reaches, and
   is drawn over the words where it does not, with no backing (Task 9).
3. **Spike item 2, ruled by the controller:** in the caret's line a long press gives the text view's edit menu on iOS
   26.5, not a selection. The rule is "no lift in the caret's line, the text view behaving as with the list's drag off".
4. **§19.4's VoiceOver "Moving <words>, N lines"** is invented words. The lift announces the web's own drag chip,
   `heldLabel` (`Good Stuffs · 2 lines`), which the web shows under the finger (D72 moved it to VoiceOver).
5. **D73's refusal "the web's 'Can't undo' words":** the web's move toast has no refusal; when the page is no longer the
   move's, its `Undo` closes the toast silently (`page-editor.tsx` notice fingerprint). The app keeps D73: `Can't undo ·
   edited since`, the web editor's own refusal words (an existing string). An `Undo` that lands dismisses the notice,
   as the web's `closeNotice`; no `Undone` is shown (D73 names none).
6. **`textDragInteraction` is enabled on the iPhone too** (spike, "UIKit behaviour" 1); §19.3 assumed the iPad only.
   Nothing turns it off (§19.14's 13 stands); a press on a selected range is a hand check (Task 13).
7. **The drop line under the lifted preview** (spike, point 8): the full-width preview covers the 2-pt line. Ruled by
   the controller: accepted as measured, no preview offset; a hand check.
8. **A repeated id.** `moveInTree` strips every node of a held id and puts what is held beside every node of the
   target's id, so on a page that (wrongly) repeats an id a drop would duplicate lines. The app's `move` answers nil
   when the page holds a held id or the target's id more than once (the drop refused in silence, D93); a shared case
   records the web's answer and the app's (`app: null`), as `calendar/preview.json` does. Rows the editor names `x#2`
   start no drag at all (no block has that id).
9. **19.13's order and count.** Ten estimated; thirteen here. The drop path (`moveHeld`) is built before the drag
   delegate, because the gesture's real-touch test (1e.3c's lesson) can only pass on a drop; the seed of the UI tests
   (port 3750) is a task of its own; the slice is seen end to end on the simulator (Task 12) before his task (13).
10. **`EditablePage.move(_:to:)`'s target** is a `MoveTarget` (`id`, `place`), the web's `{ id, place }`.
11. **`restoreMove` makes the page with the editor's `replacing(_:with:)`** (`DocumentViewController.swift:692`), which
    keeps the rows removed one at a time, not a bare `EditablePage(document:)`, which would drop them from the next save.
12. **D93's "the system's cancel animation home"** when `performDrop` does not drop is not measured (the spike only
    cancelled with no landing). Task 12 measures it once with an uncommitted hook and records what the system draws.
    **As measured (Task 12):** no flight home. The held line taken out at the drop: its row gone at once, the preview
    shrinking and fading where the finger let go (about 0.4 s); refused over an unchanged page: the row back at full
    strength at once, the preview shrinking and fading at the finger. Nothing saved, no notice. Ruled by the
    controller: this fade IS D93's silent refusal; no fallback drop at the row's own index (a hand check, Task 13).
13. **The grip's look:** §19.4 names a 28-by-44 control and no symbol. The web draws six dots (`GripIcon`, ink-2); the
    app draws the system's reorder symbol `line.3.horizontal` in `.secondaryLabel` (the system component, the web's
    ink-2 role), as the spike's grip.
14. **`dropSessionDidUpdate` keeps coming while the finger is still and the list autoscrolls** (spike, point 6): the
    landing follows the content with no timer. **`keyboardWillHide` / `keyboardDidHide` are posted at
    `dragSessionWillBegin` even with no keyboard up** (point 5): the editor's `followKeyboard` and the day screen's
    keyboard listeners must tolerate it; Task 6 asserts the offset does not move.

## Questions the plan raised (decided; the controller may overrule any)

1. **The UI tests' world: a new seed on port 3750, not additions to an existing one.** The tests move lines on today's
   page and restore it after each; every existing seed is read positionally by its classes (3741's rows by
   `RowUITests`, `TickUITests`, `DayUITests`; 3743's by `MorningUITests` and 3746 through its proxy; 3749's today page
   by `DayRowSheetsUITests` and `RepeatBlockerUITests`), and the guests (events rows) need a chip on today, which on
   3741 or 3749 would add the events line above the page and move every row their tests reach. Ports are allotted one
   by one from 3741 (`ui-test.sh:52-60`); 3750 is next; 3761 is the web's look. CI runs no UI test
   (`.github/workflows/native.yml:82`), so nothing in CI changes. *Alternative*: additions at the end of 3749's today
   page. *Cost if wrong*: one more server (about ten seconds of the run's start) and one more seed script to keep.
2. **Placeholder rows lift and are landings** (Correction 1). *Alternative*: §19.4's no drag. *Cost if wrong*: a
   database or image block he cannot move from the app; or, the other way, one he moves that he expected fixed.
3. **A move that changes nothing** (dropped where it was) is accepted at its row (the system animates it home), saves
   nothing and shows no notice, as the web's `JSON.stringify` compare (`page-editor.tsx:2129`). `move` marks the page
   changed only when its blocks differ, so the stored string is kept byte for byte. *Alternative*: refuse it. *Cost if
   wrong*: none seen.
4. **A repeated id refuses the drop** (Correction 8). *Alternative*: the web's duplication. *Cost if wrong*: a page
   with a repeated id (only an old import makes one) cannot be reordered around that line.
5. **The notice's `Undo` route is the day screen's own `moveOf`, not a new `UndoOf` case.** `Acted` needs an
   `ActionOrigin`, whose every case means a place an action dims; a move dims nothing. Every existing withdrawal sets
   `noticeOf = nil`, which `forget()`s the offer, so a move's `Undo` is inert after any of them (`take` answers false).
   *Alternative*: `UndoOf.lineMove(before:after:)` with an origin of `.row(<first held id>)`. *Cost if wrong*: one case.
6. **A successful `Undo` dismisses the notice, with no `Undone`** (Correction 5). *Alternative*: the existing `Undone`
   for 4 s. *Cost if wrong*: one notice.
7. **The grip shows wherever a line holds the caret and lines drag (not the Mac)**, iPad included, though the web's
   shows at phone width only (its desktop has no line drag at all). *Alternative*: compact width only. *Cost if wrong*:
   a grip on iPad's regular width he does not need.
8. **A tap on the grip does nothing** (the web's tap selects the block, a block selection the app does not have).
   *Alternative*: none in phase 1. *Cost if wrong*: a dead-feeling control on a tap.
9. **The grip takes no room from the words** (the controller's ruling, Correction 2): while the caret is in a line
   that fills its width, the line's last characters may lie under the grip (drawn with no backing, the symbol over the
   words). *Alternative*: §19.4's room, which rewraps the caret's line and may grow it. *Cost if wrong*: a few
   characters at the end of a full line partly hidden while he types there.
10. **No haptic of the app's own.** The system's at the lift, if the iPhone gives one (unknown on the simulator); a
    light impact at `dragSessionWillBegin` (`UIImpactFeedbackGenerator(style: .light)`, the day screen's tick) is the
    one-line fallback after his device check (Task 13). *Cost if wrong*: a silent lift until he says so.
11. **The lift's bars, set by this plan** (the design names M7 and M8 only): a lift (decision, composition committed,
    editing ended, rows dimmed) on a 300-line page under 16 ms (one frame) as the median of 10; one read of 300 rows'
    frames under 5 ms as the median of 10 (the spike measured 0.306 ms). *Cost if wrong*: a bar too loose to catch a
    regression, or too tight for this machine's load (turn about decides, as M1).
12. **The drop line's inset is read from a shown row**, not a constant: its leading edge is where a row at that depth
    starts its marker (the content's leading layout margin plus `depth × 20`), read once per cache, so it follows
    Dynamic Type and the safe area. *Alternative*: the spike's `layoutMargins.left + depth × 20`. *Cost if wrong*: a line
    a few points off the rows' edge at some sizes.
13. **The other held rows are dimmed by the cell's `alpha` (0.35)**, set at the lift, after every snapshot applied while
    held, and in `willDisplay`; the lifted row is left to the system's own dimming (spike, point 7). *Cost if wrong*: a
    held row drawn undimmed after a redraw.
14. **A drop while a resign's draw is pending (`redrawAfterResign != nil`) is refused in silence** (D93's path): the
    lift ends editing about 500 ms before any drop, so it is not expected to happen; refusing keeps the page from being
    drawn over by that draw's older workspace. *Cost if wrong*: a drop that flies home once.
15. **`dragsLines` is `!ProcessInfo.processInfo.isMacCatalystApp`** and also sets the list's `dragInteractionEnabled`
    (which must be set true on the iPhone, where it is false by default). An iPad with a trackpad is a hand check
    (a click and drag on an unfocused line may start the list's drag rather than select words); grip-only dragging on
    iPad (`heldForLift` answering only on the grip when the idiom is `.pad`) is the stated fallback, not built.
16. **The lines' words in two case files kept apart** (`lines/words.json` beside the design's two) rather than adding
    `label` and `notice` to `lines/sections.json`, whose shape the design fixed. *Cost if wrong*: one file.

**Flags: where §19, the spike and the code cannot all be satisfied.**

- **§18.1's anti-goal "no row grows for a control" against §19.4's room for the grip**: ruled by the controller for
  §18.1 and the web (Correction 2, Question 9); the grip takes no room.
- **D93's silent refusal is not observed by the spike**: what the system draws when `performDrop` does not call
  `coordinator.drop` is measured in Task 12 (Correction 12). If it is not an animation home, the builder stops and
  reports; the fallback is to drop the item at its own row's index (nothing saved), which looks like a cancel.
- **§19.11's "hosted landing tests over laid-out rows" cannot include a drop session** (hosted tests have none): they
  test `LandingRows` read from the list's layout and the editor's `dropHeld(atY:)`; the delegate's own calls are seen
  only by the real-touch tests.

## Review Focus

The five input classes or failure modes §19 implies that the tasks' main tests would not otherwise exercise, the most
likely to bite a person first. Each is pinned by the named test, added to the task that owns the code.

1. **An `Undo` that puts an old page back over his newer words.** He moves a line, then types, or the page is changed
   by a sync, then taps `Undo` before it is withdrawn. `restoreMove` must compare byte for byte and refuse; a report
   after the move must withdraw the `Undo`. Pinned by `undo_after_an_edit_is_refused` and
   `undo_after_a_change_from_outside_is_refused` (Task 4) and `typing_after_a_move_withdraws_its_undo` and
   `an_undo_after_a_sync_changed_the_page_says_cant_undo` (Task 10).
2. **What he composes, lost at the lift.** He types pinyin in one line, leaves it marked, and presses another line.
   The lift must commit the composition before editing ends, and that commit is reported. Pinned by
   `a_lift_while_he_composes_keeps_his_words` (Task 6).
3. **The keyboard or the caret back after a drop.** Any path through `restructure`, `place(caretIn:)`, or a draw that
   restores a focused line would raise the keyboard (D73). Pinned by `a_move_places_no_caret_and_leaves_the_keyboard_down`
   (Task 4) and, on the real screen, `testHoldingALineMovesIt`'s keyboard assertion (Task 6).
4. **A redraw during a drag: frames of rows that are gone.** A sync, the resign's deferred draw
   (`hideLinesTheCaretLeft`), or a held row deleted elsewhere while he holds. The landing must be read from the rows as
   they are now, and a drop whose held lines are gone must save nothing. Pinned by `a_redraw_during_a_hold_reads_the_rows_again`,
   `the_resign_s_draw_after_the_lift_reads_the_rows_again` and `a_drop_after_its_held_line_went_saves_nothing` (Task 8).
5. **A drop that writes a different page than it shows.** A target id the page repeats (duplicated lines), or a move
   that changes nothing but rewrites the stored string (a save he did not make). Pinned by `a_repeated_target_id_moves_nothing`
   and `a_move_that_changes_nothing_keeps_the_stored_string` (Task 2) and `a_move_that_changes_nothing_saves_nothing`
   (Task 4).

## Tasks

### Task 1: The web: `heldLabel` and `movedNotice` lifted; `lines/move.json`, `lines/sections.json`, `lines/words.json`

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints): the tests are seen to fail in Step 1 and committed with the code.

**Files:**
- Modify: `src/domain/line-move.ts` (two functions), `src/components/page-editor.tsx` (`holdOf`'s label, `:2104`, and
  `endDrag`'s notice text, `:2130`, call them), `tests/line-move.test.ts`, `scripts/export-core-fixtures.ts` (a `lines/`
  area after `documents/`, about line 160, and three README lines)
- Create (generated): `fixtures/core/lines/move.json`, `fixtures/core/lines/sections.json`,
  `fixtures/core/lines/words.json`; regenerated: `fixtures/core/README.md`
- Create (Swift, test only): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/LineCaseCountTests.swift` (the
  counts only: `the_move_cases_are_sixteen`, `the_section_cases_are_twelve`, `the_words_cases_are_twelve`), and in
  `Fixtures.swift` `moveCases()`, `sectionCases()`, `lineWordsCases()` (`cases("lines/move.json")` and so on)

**Interfaces** (no React; imports carry their `.ts` extension; `line-move.ts` imports `inlineText` from
`editor-document.ts`, which imports nothing of it):

```ts
// src/domain/line-move.ts gains
/** What a press holds, in words (the drag chip): the first held block's words trimmed, or Image / Synced block /
 *  Empty line; cut to 40 code points (39 and `…`, trimmed at the end); then ` · N line(s)` for the others held. */
export function heldLabel(held: readonly EditorNode[]): string
/** The notice of a drop: `Moved '<inlineText(first.content)>'`, or `Moved 'block'` when that is empty. */
export function movedNotice(first: EditorNode): string
```

The two bodies are `holdOf`'s and `endDrag`'s expressions as they are, character for character.

**The cases** (`document` and `after` are stored strings, `JSON.stringify` of the nodes; the nodes are built with the
script's helpers; ids are short and literal):

`lines/move.json`: `{ name, document, moving, target: { id, place }, after, app? }`, `after = moveInTree(...)`
stringified or `null`; `app` (only where the app answers otherwise) is the app's answer. Sixteen:
`a-line-before-a-line`, `a-line-after-a-line`, `a-line-with-its-children`, `a-heading-s-section` (`moving` is
`sectionRange`'s ids), `a-heading-landing-nested` (D74: a heading put before a nested line), `before-a-first-child`,
`a-nested-line-out`, `target-inside-what-is-held` (null), `target-is-held` (null), `nothing-of-it-on-the-page` (null),
`nothing-moving` (`moving: []`, null), `a-move-that-changes-nothing` (`after` equal to `document` as a string),
`a-to-do-keeps-its-props` (a `task` block with `taskId`, `role`, `plannedOn` props moved under another heading),
`out-of-a-synced-block` (a `syncedBlock`'s child moved to the top level: the web strips at every depth, of every type),
`two-held-in-document-order` (`moving: ['c', 'a']` lands `a, c`), `a-repeated-target-id` (the target's id twice on the
page: the web's `after` holds the moved line twice; `app: null`).

`lines/sections.json`: `{ name, document, id, held }`, `held = sectionRange(nodes, id).map(n => n.id)` (`[]` for
none). Twelve: `a-paragraph`, `a-heading-to-the-next-of-its-level`, `a-heading-over-deeper-headings`,
`a-deeper-heading-stops-at-a-higher`, `a-heading-to-the-end`, `a-heading-with-no-level` (level 1),
`a-level-that-is-not-a-number` (`level: "x"`: NaN, to the end), `a-heading-at-the-end` (itself), `a-nested-line`
(itself), `a-nested-heading` (itself), `inside-a-synced-block` (itself), `missing` (`[]`).

`lines/words.json`: `{ name, document, id, label, notice }`, `label = heldLabel(sectionRange(nodes, id))`, `notice =
movedNotice(sectionRange(nodes, id)[0])`. Twelve: `a-line` (`Long walk`), `a-heading-and-one-line` (`… · 1 line`),
`a-heading-and-two-lines` (`… · 2 lines`), `forty-exactly` (not cut), `forty-one` (39 and `…`), `a-space-at-the-cut`
(the 39th a space: trimmed before `…`), `an-astral-character-at-the-cut` (a character outside the BMP counted once),
`an-empty-line` (`Empty line`, `Moved 'block'`), `spaces-only` (`Empty line`, and the notice keeps the spaces:
`Moved '   '`), `an-image` (`Image`, `Moved 'block'`), `a-synced-block` (`Synced block`), `a-chip` (a `dateMention`
read by `inlineText` with no date).

The script asserts every `after`, `held`, `label` and `notice` against a literal (`expect('lines/move: …', …)`) and
each file's count (16, 12, 12).

- [ ] **Step 1:** Tests in `tests/line-move.test.ts`: `heldLabel` (one line, two and three held, 40 and 41 characters,
  a space at the cut, an image, a synced block, an empty and a spaces-only line) and `movedNotice` (words, empty,
  spaces kept). `npm test`: fails (the names do not exist).
- [ ] **Step 2:** The two functions; `page-editor.tsx` calls them. `npm test`, `npm run typecheck`. Expected: `# fail 0`,
  every existing test unchanged (counts quoted before and after).
- [ ] **Step 3:** The fixture area. `npm run fixtures`, both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only the three `?? fixtures/core/lines/…` files and
  ` M fixtures/core/README.md`.
- [ ] **Step 4:** The Core's count tests, then the Core's `swift test`. Expected: `Test run with N tests in M suites
  passed after …`, N three more than before, none failed.
- [ ] **Step 5: Look**: on port 3761 at 390 wide with the browser's touch emulation: hold `Notes` on a day page, the
  chip reads `Notes · N lines`, drop it, the notice reads `Moved 'Notes'`, as before. Reported in the pull request.
- [ ] **Step 6: Commit** `feat(native): the words of a line's move as pure functions, with the shared cases of moving lines`.

**Order:** first; its own pull request, merged before Task 2 starts.

### Task 2: Core: `EditablePage.move`, `held(by:)`, `heldLabel`, `movedNotice`

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/EditablePage+Moving.swift`
- Modify: `EditablePage.swift` (one internal mutating helper, `setMovedBlocks(_:)`, beside `blocks`, because
  `blocks`' setter and `changed` are private to that file), `JavaScriptSpace.swift` (`trimmedEnd(_:)`)
- Create (tests): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/LineMoveCaseTests.swift`,
  `LineMoveTests.swift`

**Interfaces:**

Consumes: `Block`, `Document.blocks`/`write`, `DraftPlanning.section(startingAt:in:)` and `level(_:)`
(`DraftPlanning.swift:26`, `:56`), `InlineText.plain(_:pageDate:)`, `JavaScriptSpace.trimmed`, `hasSameCodeUnits`.

Produces:

```swift
public enum MovePlace: String, Sendable, Hashable { case before, after }

public struct MoveTarget: Sendable, Hashable {
  public var id: String
  public var place: MovePlace
  public init(id: String, place: MovePlace)
}

extension EditablePage {
  /// What a press on the block `id` holds (`sectionRange`): a top-level heading's section; any other top-level block,
  /// or a block at any depth of any type, itself. Nil when the page is not readable, holds no block of that id, or
  /// holds that id more than once.
  public func held(by id: String) -> [String]?
  /// `moveInTree`: the page with `moving` (document order, each with its children) taken out at every depth and put
  /// before or after `target` as its siblings. Nil when nothing would move: `moving` empty, the target among them or
  /// inside what is held, no held block on the page, an id held or targeted that the page holds more than once, or an
  /// unreadable page. The page is marked changed only when its blocks differ, so an unchanged move keeps the stored
  /// string. `singleDeleteIds`, `pageDate` and `makeID` are kept.
  public func move(_ moving: [String], to target: MoveTarget) -> EditablePage?
  /// `heldLabel` over the blocks of `held` (the first one's words; `held.count - 1` others).
  public func heldLabel(_ held: [String]) -> String
  /// `movedNotice` of the first of `held`.
  public func movedNotice(_ held: [String]) -> String
}
```

**Rules:** an exact port of `moveInTree` (`line-move.ts`) and `sectionRange` (`editor-document.ts:134`), walking every
block's children (not only `drawnTypes`'), ids by code units; the repeated-id refusal (Correction 8) checked first over
the whole tree. `heldLabel`'s cut counts Unicode scalars (JavaScript's `[...words]`), takes 39, trims the end with
`JavaScriptSpace.trimmedEnd` and adds `…`; its words are `JavaScriptSpace.trimmed(InlineText.plain(content, pageDate:
nil))`. `movedNotice` is not trimmed.

**Tests** (Swift Testing; `@Test(arguments:)` over each file):
- `every_move_case_answers_as_the_web`: for each case, `EditablePage(document:pageDate: nil).move(moving, to:)`; nil
  when `app` (else `after`) is null; otherwise `JSON.parse(moved.document)` equals `JSON.parse(after)` as `JSONValue`
  (key order and code units). Count 16.
- `every_section_case_holds_what_the_web_holds`: `held(by: id)` equals `held` (`[]` read as nil). Count 12.
- `every_words_case_reads_as_the_web`: `heldLabel(held(by: id)!)` equals `label`; `movedNotice(held(by: id)!)` equals
  `notice`. Count 12.
- `a_moved_to_do_keeps_its_task_id_and_role` (F18): a `task` block with props `taskId: "t1"`, `role: "plan"`,
  `plannedOn: "2026-12-09"` moved after a heading: its `props` equal the props before, as a `JSONObject`.
- `a_move_that_changes_nothing_keeps_the_stored_string` (Review Focus 5): a document stored with spacing
  `Document.write` would not write (`[ {"id":"a", …}, {"id":"b", …} ]` with spaces after the commas); `move(["b"],
  to: MoveTarget(id: "a", place: .after))`: not nil, and `document.hasSameCodeUnits(stored)`.
- `a_repeated_target_id_moves_nothing` (Review Focus 5): blocks `a`, `d`, `x`, `d`; `move(["x"], to: d before)` is nil;
  `move(["d"], to: a before)` is nil; `held(by: "d")` is nil.
- `a_move_keeps_the_rows_removed_one_at_a_time`: a page after `carryRemovedRows(["gone"])`; the moved page's
  `singleDeleteIds == ["gone"]`.
- `an_unreadable_page_moves_and_holds_nothing`: `EditablePage(document: "not json", …)`: `move` nil, `held(by:)` nil.
- `ids_compare_by_code_units`: a page with a block id `é` written as U+00E9; `held(by:)` with U+0065 U+0301 is nil,
  with U+00E9 is that id.

- [ ] **Step 1:** The tests. `swift test`: fails to compile (the names do not exist). **Commit** `test(native): moving
  a line in the page, by the web's cases (red)`.
- [ ] **Step 2:** The code. `swift test`. Expected: `Test run with N tests …` passed, N as before plus this task's
  (quoted), none failed. **Commit** `feat(native): EditablePage moves and holds lines as the web does`.

### Task 3: Editor: the landing, pure over the rows' frames, and read from the list (M7)

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/LineLanding.swift` (Foundation and DaythreadCore
  only, not UIKit-gated)
- Modify: `DocumentViewController.swift` (`landingRows(holding:)`, UIKit)
- Create (tests): `Tests/DaythreadEditorTests/LandingTests.swift` (pure, runs under `swift test`),
  `LandingOnScreenTests.swift` (`extension OnScreen`), `LineMoveCostTests.swift` (`extension OnScreen`, on request)

**Interfaces:**

```swift
/// One listed line row as the landing reads it: its id, depth, its frame's top and bottom in the list's content
/// coordinates, and whether it is one of the held blocks (not their nested rows).
struct LandingRow: Equatable, Sendable {
  let id: String
  let depth: Int
  let minY: Double
  let maxY: Double
  let isHeld: Bool
}

/// Where a drop lands, and where its line is drawn: the target, the line's y and its depth.
struct Landing: Equatable, Sendable {
  let target: MoveTarget
  let lineY: Double
  let depth: Int
}

/// The rows in list order, with each row's parent and the last row of its subtree worked out once (O(n)).
struct LandingRows: Sendable {
  init(_ rows: [LandingRow])
  var count: Int { get }
  /// `dropAt` over the rows (`line-drag.ts:21-45`).
  func landing(atY y: Double) -> Landing?
}

// DocumentViewController
/// The listed line rows (guests skipped; separators and placeholders included) with their frames from the list's
/// layout, `held` marked; counts `landingRowsRead`.
func landingRows(holding held: [String]) -> LandingRows
private(set) var landingRowsRead = 0
```

**Rules of `landing(atY:)`** (the web's, over flattened rows; a row's frame is its own line, its children being rows of
their own):
1. No rows: nil.
2. The row is the first, in order, whose `maxY > y` (a search by halves); none: the last row.
3. If the row or any ancestor `isHeld`: nil.
4. Below = `y > (minY + maxY) / 2`.
5. Below, and the next row is its child (depth + 1) and not held: `before` that child, `lineY` its `minY`, its depth.
6. Below: `after` the row, `lineY` the `maxY` of its subtree's last row, the row's depth.
7. Otherwise `before` the row, `lineY` its `minY`, its depth.

**Tests** (`LandingTests`, rows of height 44 from 0: `a` d0, `a1` d1, `a2` d1, `a2x` d2, `b` d0; each
`@Test(arguments:)` row is `(y, held, expected)`):

| y | held | landing |
|---|---|---|
| 10 | none | `a` before, 0, d0 |
| 22 | none | `a` before, 0, d0 (the midline is not below) |
| 30 | none | `a1` before, 44, d1 (below a parent: its first child) |
| 44 | none | `a1` before, 44, d1 |
| 70 | none | `a1` after, 88, d1 |
| 120 | none | `a2x` before, 132, d2 |
| 170 | none | `a2x` after, 176, d2 |
| 200 | none | `b` after, 220, d0 |
| 500 | none | `b` after, 220, d0 (past the end) |
| -20 | none | `a` before, 0, d0 (above the first) |
| 100 | `a2` | nil (over what is held) |
| 140 | `a2` | nil (nested in what is held) |
| 30 | `a1` | `a` after, 176, d0 (the first child held) |
| 120 | `a2x` | `a2` after, 176, d1 |

and `no_rows_no_landing`.

**Tests** (`LandingOnScreenTests`, a page of five bullets, `p` with children `p1`, `p2`, a `syncedBlock` `s` with a
child, at 390 by 844): `the_landing_reads_the_rows_as_laid_out` (`count` equals the listed line rows; each `minY` is
`layoutAttributesForItem`'s), `a_finger_on_a_line_s_upper_half_lands_before_it`,
`a_finger_on_a_line_s_lower_half_lands_after_it`, `a_finger_below_a_parent_lands_before_its_first_child`,
`a_finger_on_a_synced_block_lands_beside_it` (before or after `s`, never its child), `a_finger_over_what_is_held_lands_nowhere`,
`a_guest_row_is_no_landing` (a guest `.after(lineID: "b")`: a finger on it lands `before` the line after `b`), each y
read from the row's frame (its `midY - 5` or `+ 5`).

**M7** (`LineMoveCostTests`, `.enabled(if: DAYTHREAD_FEEL_BUDGET == "1")`):
`the_landing_over_300_rows_costs_under_a_millisecond`: 300 synthetic rows (depths cycling 0, 1, 2, 1), 100 heights
evenly over them; the median per call under 1 ms (`ContinuousClock`), the runs printed; and
`reading_300_rows_frames_is_printed` (a laid-out 300-line page, `landingRows(holding: [])` ten times, median printed,
bar 5 ms; Question 11).

- [ ] **Step 1:** The tests. `swift test` fails to compile; the on-screen suite likewise. **Commit** `test(native): the
  landing of a held line, by the web's rule (red)`.
- [ ] **Step 2:** The code. `swift test`; the editor command with `-only-testing:DaythreadEditorTests/OnScreen/LandingOnScreenTests`;
  the M7 test on request. Expected: passed; the medians printed and under their bars. **Commit** `feat(native): the
  landing of a held line over the rows' frames`.

### Task 4: Editor: `moveHeld`, `onMoved`, `restoreMove`; the refused drop (D93)

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift`
- Create (tests): `Tests/DaythreadEditorTests/LineMoveTests.swift` (`extension OnScreen`)

**Interfaces:**

Consumes: Task 2's `move`, `movedNotice`; `editedPage`, `redraw(pageID:pageDate:in:)`, `report()`, `replacing(_:with:)`,
`dataSource`, `redrawAfterResign`, `shownPageID`, `workspace`.

```swift
// DocumentViewController
/// A drop's move was saved: the notice's words (`Moved '…'`), the page as stored before and after. Called after the
/// move's `report()`.
public var onMoved: ((_ label: String, _ before: String, _ after: String) -> Void)?

/// The drop: the page moved, drawn, reported; no caret, the keyboard as it is. Answers the moved first row's index
/// path for `coordinator.drop(_:toItemAt:)`, or nil when the drop is refused (D93: nothing saved, nothing said).
func moveHeld(_ held: [String], to target: MoveTarget) -> IndexPath?

/// The notice's Undo: when the page is, byte for byte, `after`, it becomes `before` again (with the rows removed one
/// at a time kept), is drawn and reported; no caret. False, and nothing changes, otherwise.
public func restoreMove(to before: String, ifStill after: String) -> Bool
```

**Rules of `moveHeld`:** refused (nil) when there is no `editedPage`, it is not readable, `redrawAfterResign != nil`
(Question 14), or `move` answers nil. When the moved page's `document` has the same code units as the page's, the
drop is accepted at the first held row's index path and nothing is saved or said (Question 3). Otherwise: `label =
page.movedNotice(held)`, `before = page.document`, `editedPage = moved`, `redraw`, `report()`, then `onMoved?(label,
before, moved.document)`; never `restructure`, `place(caretIn:)` or `becomeFirstResponder`.

**Tests** (a page `a`, `b`, `c` bullets unless said; `reports` collects `onChange`'s documents, `moves` `onMoved`'s
arguments):
- `a_move_saves_the_page_once_with_the_line_moved`: `moveHeld(["c"], to: a before)` answers `IndexPath(item: 0,
  section: 0)`; `screen.words() == ["c", "a", "b"]`; `reports.count == 1`; `words(of: reports[0]) == ["c", "a", "b"]`.
- `a_move_tells_the_host_its_words_and_both_pages`: `moves == [("Moved 'c'", <the stored string>, reports[0])]`,
  called after the report.
- `a_move_places_no_caret_and_leaves_the_keyboard_down` (Review Focus 3): no line focused before; after the move and
  `screen.wait(1) { false }`: `!screen.holdsKeyboard`, `focusedLine == nil`.
- `a_heading_moves_with_its_section`: `H Good`, `x`, `y`, `H Notes`, `z`; `moveHeld(held(by: Good), to: z after)`:
  words `Notes, z, Good, x, y`.
- `a_move_whose_held_lines_are_gone_is_refused_in_silence` (D93): `moveHeld(["gone"], to: a before)` is nil; no report,
  no `onMoved`, words unchanged.
- `a_move_onto_what_is_held_is_refused`: `p` with child `p1`; `moveHeld(["p"], to: p1 before)` is nil, nothing reported.
- `a_move_that_changes_nothing_saves_nothing` (Review Focus 5): `moveHeld(["b"], to: a after)` is `IndexPath(item: 1,
  section: 0)`; no report; no `onMoved`.
- `a_page_only_shown_moves_nothing`: `controller.show(page:in:)`; `moveHeld` is nil.
- `a_moved_to_do_keeps_its_row`: a to-do row `t` (taskId `t1`) moved after `b`: its row is still `.todo(taskId: "t1", …)`
  and the saved block's props are unchanged.
- `undo_of_a_move_puts_the_page_back_byte_for_byte`: move, then `restoreMove(to: before, ifStill: after)` is true; the
  last report `hasSameCodeUnits` the stored string; words `a, b, c`; no line focused.
- `undo_after_an_edit_is_refused` (Review Focus 1): move; focus `a`, type `x`; `restoreMove` is false; words as
  edited; no new report.
- `undo_after_a_change_from_outside_is_refused` (Review Focus 1): move; `replace(document:in:)` with another line
  added; `restoreMove` is false; no report.

- [ ] **Step 1:** The tests. The editor command fails to compile. **Commit** `test(native): a drop moves the page with
  no caret, and its undo (red)`.
- [ ] **Step 2:** The code. The editor command with `-only-testing:DaythreadEditorTests/OnScreen/LineMoveTests`, then
  all of `DaythreadEditorTests` (counts before and after quoted), `swift test`. **Commit** `feat(native): moveHeld,
  onMoved and restoreMove`.

### Task 5: The lines seed on port 3750 (exempt)

**Exempt** (Global Constraints): a seed and test helpers, no behaviour of the app. What stands for the red: the
seed's read-back assertions, seen to fail once against a seed changed by hand (a line's words), a change not committed.

**Files:**
- Modify: `native/scripts/ui-test.sh` (the header's list of servers, `lines_port=3750`, the port check, `start lines
  $lines_port DAYTHREAD_AUTH=off`, `wait_for $lines_port 200`, the seed block after the repeats', its today checked
  against 3741's as the repeats' is, `--serve`'s words, and `TEST_RUNNER_DAYTHREAD_LINES_SERVER_URL`). **Port 3750 is
  added to every place `ui-test.sh` enumerates 3741 to 3749** (the header's list, the `*_port` variables, the
  port-in-use loop, `start` and `wait_for`, `--serve`'s words, the test runner's environment), **and to the
  verification's "ports listening" check**: after a run, `lsof -nP -iTCP:3741-3750 -sTCP:LISTEN` prints nothing.
- Create: `native/UITests/LinesSeed.swift` (`LinesSeed.changedBy`, protocol `LinesSeedTests: XCTestCase` with
  `linesServer()`, `seedDocument()`, `restoreTheSeedWhenDone(_ seed: String)`, `bringOnScreen(_:in:)` by frame,
  `drag(_:to:at:in:)`)
- Modify: `native/UITests/Launch.swift` (`SeededServer.requireSave(pageId:document:)`, the throwing form of `save`, in
  the throwing extension beside `require`)

**The seed** (the server's own commands and one `save-editor`, as the repeats' seed; ids literal where the seed makes
the block): today's page, ensured; `Pack the bags` and `Hold my circle` added (`add-task`, planned today); an empty
draft written by hand (`set-draft`, ready, no items, as 3741's) so no draft line shows; then one save whose top-level
blocks are, in order:

```
TODO                (heading, the template's)
  Pack the bags     (task)
  Hold my circle    (task)
Events              (heading, the template's)
  (empty)           (the template's empty bullet; it stays a row, below the events rows, which stand after the
                    Events heading: corrected by Task 12, which first read "the events rows take its place")
Good Stuffs         (heading, the template's)
  Slept well        (bullet, lines-slept)
  Long walk         (bullet, lines-walk)
Notes               (heading, the template's)
  Garden            (bullet, lines-garden), children: Tomatoes (lines-tomatoes, child: Cherry tomatoes,
                    lines-cherry), Basil (lines-basil)
  Kitchen           (bullet, lines-kitchen), child: Fix the tap (lines-tap)
  Standup <chip>    (bullet, lines-standup; a dateMention on today at 09:30, eventId lines-standup)
  Dentist <chip>    (bullet, lines-dentist; a dateMention on today at 15:00, eventId lines-dentist)
```

The indentation above is the page's order, not nesting, except where `children` says so. The two chips make two events
rows (guests) under `Events`. The script reads the page back and fails unless its outline (words and depth, chips read
as their text) is exactly this, and writes its today for the comparison with 3741's.

**Helpers:** `seedDocument()` reads today's page's stored document (`document(of: "day:<today>")`) in `setUp`;
`restoreTheSeedWhenDone(seed)` ends the app first, then (nonisolated) saves `seed` back with `requireSave` when the
server's document differs, `requireSoon` until it holds it byte for byte, and on failure marks `lines-seed-changed`
and sets `LinesSeed.changedBy` (every later test stops in `setUp`, naming it). `drag(_ words: String, to target:
String, at fraction: CGFloat, in app:)` brings both rows on screen by their frames, then from the middle of `words`'
text view `press(forDuration: 1.0, thenDragTo: <target's text view at (0.5, fraction)>, withVelocity: 400,
thenHoldForDuration: 0.5)`.

- [ ] **Step 1:** The seed and helpers; `ui-test.sh --serve` until `ui-test: seeded the lines on 3750`. The read-back
  seen to fail once with a word changed by hand (not committed), then to pass.
- [ ] **Step 2:** `sh -n native/scripts/ui-test.sh` (no output); the app's UI test target builds (`xcodebuild
  build-for-testing` with the app command, in the lock). **Commit** `feat(native): the lines seed for moving lines`.

### Task 6: Editor: the list's drag and drop, the lift (D69, D70, D92), and its real-touch tests

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/LineDrag.swift` (UIKit-gated; one
  `UICollectionViewDragDelegate` and `UICollectionViewDropDelegate`)
- Modify: `DocumentViewController.swift` (install in `viewDidLoad`; `dragsLines`, `heldIDs`, `heldForLift(at:point:)`,
  `beginHold(_:lifting:)`, `endHold()`, `dropHeld(atY:)`, `announce`; `ListTouches.collectionView(_:willDisplay:forItemAt:)`
  setting the held rows' alpha)
- Create (tests): `Tests/DaythreadEditorTests/LineLiftTests.swift`; `native/UITests/LinesUITests.swift`
  (`testHoldingALineMovesIt`, `testHoldingTheCircleStillOpensTheMenu`)

**Interfaces:**

```swift
// DocumentViewController
/// Whether lines drag: false on the Mac (D76). Sets the list's `dragInteractionEnabled`. Tests set it.
var dragsLines: Bool = !ProcessInfo.processInfo.isMacCatalystApp { didSet }
/// What is held while a drag is out; empty otherwise.
private(set) var heldIDs: [String] = []
/// What a press at `point` (the list's coordinates) on the row at `indexPath` holds, or nil (no drag starts).
func heldForLift(at indexPath: IndexPath, point: CGPoint) -> [String]?
/// The lift: what he composes committed, editing ended, `heldIDs` set, the other held rows dimmed to 0.35, the held
/// words announced.
func beginHold(_ held: [String], lifting indexPath: IndexPath)
/// The drag ended, dropped or not: nothing held, nothing dimmed, no drop line, no frames kept.
func endHold()
/// The drop at a finger's height: the landing, then `moveHeld`; nil when there is none or it is refused.
func dropHeld(atY y: CGFloat) -> IndexPath?
/// How the lift's words are spoken (tests replace it).
var announce: @MainActor (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) }

// LineDrag (the delegates; each call goes to the controller)
// itemsForBeginning: heldForLift, then beginHold, then one UIDragItem(itemProvider: NSItemProvider()) whose
//   localObject is the held ids; [] when heldForLift is nil.
// itemsForAddingTo: []. dragSessionIsRestrictedToDraggingApplication: true. dragSessionAllowsMoveOperation: true.
// dragSessionDidEnd: endHold(). dragPreviewParametersForItemAt: nil (the system's preview, Correction 7).
// canHandle: session.localDragSession != nil and heldIDs not empty.
// dropSessionDidUpdate: .move / .unspecified when the landing is not nil, else .cancel.
// performDropWith: dropHeld(atY: session.location(in: list).y); on an index path,
//   coordinator.drop(item.dragItem, toItemAt:); on nil, nothing (D93).
```

**Rules of `heldForLift`** (each a refusal, in this order): `dragsLines` false; no `editedPage` or not readable;
`actionsHeld`; the item is a guest (D92); the row's cell hit-tested at the point gives a `UIControl` that is not the grip
(the circle, a mark; spike: the circle's menu pre-empts the list anyway, this is the safeguard); the row holds the caret
and the point is not on the grip (Correction 3); `editedPage.held(by: id)` is nil (a row `x#2`, a repeated id).
Otherwise its answer. Separators and placeholders lift (Correction 1).

**Tests** (`LineLiftTests`; a point is the row's text view's centre, or its frame's centre for a separator or a
placeholder):
- `a_press_on_a_line_without_the_caret_holds_it`: caret in `a`; `heldForLift(row b)` is `["b"]`.
- `a_press_in_the_caret_s_line_holds_nothing`: caret in `b`; `heldForLift(row b)` is nil.
- `a_press_on_a_heading_holds_its_section`: `["h", "x", "y"]`.
- `a_press_on_a_nested_line_holds_it_alone`: `["p1"]`.
- `a_press_on_a_guest_holds_nothing`.
- `a_press_on_a_separator_or_a_placeholder_holds_it`: `["div"]`, `["img"]`.
- `a_press_on_a_to_do_s_circle_holds_nothing`: the point at the circle's centre.
- `a_press_on_a_repeated_id_s_rows_holds_nothing`: blocks `d`, `e`, `d`: rows `d` and `d#2` both nil.
- `a_page_only_shown_holds_nothing`; `a_press_while_an_action_is_out_holds_nothing` (`actingRow = "a"`).
- `on_the_mac_nothing_lifts`: `dragsLines = false`: `heldForLift` nil, `collectionView.dragInteractionEnabled == false`;
  `dragsLines = true` sets it true.
- `the_lift_ends_editing`: caret in `a`; `beginHold(["b"], lifting: row b)`: `!screen.holdsKeyboard`.
- `a_lift_while_he_composes_keeps_his_words` (Review Focus 2): caret in `a`, `setMarkedText("ni", …)`;
  `beginHold(["b"], …)`: the last report's words hold `a` with `ni` committed; `isComposing == false`.
- `the_other_held_rows_are_dimmed_and_undimmed`: section `h`, `x`, `y` lifted at `h`: cells `x`, `y` alpha 0.35, `h`
  alpha 1, others 1; `endHold()`: all 1, `heldIDs` empty.
- `the_lift_speaks_the_held_words`: `announce` records `["Good · 2 lines"]` for a heading `Good` with two lines.
- `the_lift_moves_no_offset` (Correction 14): `contentOffset` before `beginHold` equals it after
  `NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, …)` with no keyboard up.
- `a_drop_at_a_finger_moves_the_line`: `beginHold(["c"], …)`; `dropHeld(atY: <row a's minY + 5>)`: words `c, a, b`.

**UI tests** (`LinesUITests: LinesSeedTests`, on 3750; each: `seedDocument()` in `setUp`, `restoreTheSeedWhenDone`):
- `testHoldingALineMovesIt`: the server's top-level order has `Slept well` before `Long walk` (asserted first: NOT yet
  moved); tap the end of `Slept well` (the keyboard up, asserted); `drag("Long walk", to: "Slept well", at: 0.25)`; the
  server holds `Long walk` right before `Slept well` within 10 s (`waitForLines`); `app.keyboards.count == 0`.
- `testHoldingTheCircleStillOpensTheMenu`: `Repeat…` not shown (asserted first); `app.circle("Hold my circle")`
  `press(forDuration: 1.2)`; `Repeat…` shown; dismissed by a tap outside it; the server's document is the seed's.
  Both shown to bite: `itemsForBeginning` answering `[]` fails the first; the circle's menu turned off fails the second
  (changes not committed, recorded).

- [ ] **Step 1:** The tests. The editor command fails to compile; the UI class fails (no drag yet). **Commit**
  `test(native): a held line lifts and drops, the circle keeps its menu (red)`.
- [ ] **Step 2:** The code. `LineLiftTests`, all `DaythreadEditorTests` (counts quoted), `swift test`, the Catalyst
  build, `ui-test.sh -only-testing:DaythreadUITests/LinesUITests`. **Commit** `feat(native): lines lift and drop by the
  list's own drag`.

### Task 7: Editor: the drop line (D71), right to left included

**Files:**
- Modify: `LineDrag.swift` (the update and the drop hide or place it), `DocumentViewController.swift` (`dropLine`,
  `showDropLine(_:)`, the leading inset read per cache)
- Create (tests): `Tests/DaythreadEditorTests/DropLineTests.swift`

**Interfaces:**

```swift
// DocumentViewController
/// A 2-pt view in the list, `tintColor`, `layer.zPosition = 1000` (over every cell), hidden unless a landing shows.
private(set) lazy var dropLine: UIView
/// Places the line at `landing` (hidden for nil): `y = lineY - 1`, height 2; its leading edge where a row at that depth
/// starts (Question 12: the content's leading layout margin of a shown line cell in the list's coordinates, less its
/// indentation, plus `depth × indentationWidth`), its trailing edge at the list's trailing layout margin; mirrored in a
/// right-to-left layout (`effectiveUserInterfaceLayoutDirection`).
func showDropLine(_ landing: Landing?)
```

**Tests:**
- `the_drop_line_sits_at_the_landing_inset_to_its_depth`: a landing at depth 0 and at depth 2: the line's `minX` is
  the `minX` of a shown row at that depth's content leading edge (read from its cell), `midY == lineY`, `height == 2`.
- `in_a_right_to_left_layout_the_inset_is_on_the_right`: `semanticContentAttribute = .forceRightToLeft` on the list;
  the line's `maxX` is the row's content trailing edge at that depth.
- `the_drop_line_is_the_tint_over_the_rows`: `backgroundColor == list.tintColor`, `layer.zPosition == 1000`.
- `no_landing_hides_the_drop_line`; `the_end_of_a_hold_hides_it`.
- `at_the_largest_size_the_inset_follows_the_rows`: at `.accessibilityExtraExtraExtraLarge`, as the first test.

- [ ] **Step 1:** The tests (red, `DropLineTests`). **Commit** `test(native): the drop line at the landing's depth (red)`.
- [ ] **Step 2:** The code. `DropLineTests`, all editor tests, `swift test`. **Commit** `feat(native): the drop line`.
  The looks of the line are Task 12's.

### Task 8: Editor: the frames' cache and the redraw rules (D93)

**Files:**
- Modify: `DocumentViewController.swift` (`landingCache: (rows: LandingRows, width: CGFloat)?`, built at the first
  landing asked while held, dropped in `snapshotApplied()`, in `endHold()` and when the list's width changes; the held
  rows' dimming applied again after each snapshot applied while held), `LineDrag.swift` (updates and the drop read
  through the cache)
- Create (tests): `Tests/DaythreadEditorTests/LandingCacheTests.swift`

**Interfaces:**

```swift
// DocumentViewController
/// The landing at a finger's height while held, from the cached rows (read once per cache).
func landing(atY y: CGFloat) -> Landing?
```

**Tests:**
- `the_frames_are_read_once_while_nothing_is_redrawn`: held; `landing(atY:)` five times: `landingRowsRead == 1`.
- `a_redraw_during_a_hold_reads_the_rows_again` (Review Focus 4): held `c`; one landing; `replace(document:in:)` with
  `n` above `a`; the next landing reads again (`landingRowsRead == 2`) and a finger on `n`'s row lands `before n`.
- `the_resign_s_draw_after_the_lift_reads_the_rows_again` (Review Focus 4): a guest `.replacing(lineID: "e")` with the
  caret in the empty line `e`; lift `b`; one landing; `screen.wait { deferredHidingDraws == 1 }`; the next landing reads
  again and no landing row is `e`.
- `a_drop_after_its_held_line_went_saves_nothing` (Review Focus 4, D93): held `b`; `replace` with a page without `b`;
  `dropHeld(atY:)` over `a` is nil; no report after the replace; no `onMoved`.
- `the_dimming_survives_a_redraw`: a section held; `replace` with one more line at the end; the shown held rows still
  alpha 0.35.
- `a_wider_list_reads_the_rows_again`: the window resized to 844 by 390; the next landing reads again.

- [ ] **Step 1:** The tests (red). **Commit** `test(native): a hold reads the rows again after any redraw (red)`.
- [ ] **Step 2:** The code. `LandingCacheTests`, all editor tests, `swift test`. **Commit** `feat(native): the frames
  of a hold, cached and dropped on any redraw`.

### Task 9: Editor: the grip, placed as the web's, and its real-touch test

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/Cells/LineGrip.swift`
- Modify: `Cells/BlockCell.swift` (`LineBlockCell.grip`, `gripShown`, its place in `layoutSubviews`),
  `Cells/TodoBlockCell.swift` (the grip leading of the plan button, in its `layoutSubviews`; its content configuration
  unchanged), `DocumentViewController.swift` (`LineInput`'s begin and end of editing set `gripShown`; `heldForLift`'s
  grip rule). `TextBlockCell.swift` and every `updateConfiguration` are NOT changed.
- Create (tests): `Tests/DaythreadEditorTests/LineGripTests.swift`; in `native/UITests/LinesUITests.swift`
  `testTheGripMovesTheCaretsLine`

**Interfaces:**

```swift
/// The caret's line's handle (the web's `editor-touch-handle`): 28 by 44, the system's `line.3.horizontal` in
/// `.secondaryLabel`, no backing (clear, as the web's while a line holds the caret), an accessibility element labelled
/// `Drag current section or block` with the button trait. No target, no action: a tap does nothing (Question 8). A
/// `UIControl`, so `LineBlockCell.hitTest` leaves it its touch.
final class LineGrip: UIControl { static let size = CGSize(width: 28, height: 44) }

// LineBlockCell
let grip: LineGrip
/// Shown while the row's line holds the caret and lines drag; set from `LineInput`. Its change only hides or shows
/// the grip and calls `setNeedsLayout`: never `setNeedsUpdateConfiguration`, no constraint, no margin.
var gripShown: Bool { didSet }
```

**Rules:** the grip takes no room from the words (Correction 2). Its centre is on the caret's first line
(`line.frame.minY + firstLineMidline(traits:)`), as the web's `firstLineCenter`. Its trailing edge is the row's
trailing edge inside the safe area (`bounds.maxX - safeAreaInsets.right`; the leading edge, mirrored, in right to
left), so it lies in the row's trailing layout margin as far as that reaches and over the words' last points beyond
it. On a to-do row whose plan button shows beside the words, its trailing edge is the plan button's leading edge (the
plan button keeps its own room; the grip adds none); where the plan button stands under the words (accessibility
sizes), at the row's trailing edge. It is above the text view in z-order (brought to front after the line). Hidden
when `gripShown` is false. A press on it lifts the caret's line (Task 6's rule).

**Tests:**
- `only_the_caret_s_line_shows_the_grip`: caret in `b`: `b`'s grip shown, every other row's hidden; caret leaves: none.
- `the_grip_is_the_web_s_handle`: 28 by 44; its image view's symbol `line.3.horizontal`; tint `.secondaryLabel`;
  `accessibilityLabel == "Drag current section or block"`; traits contain `.button`; `allTargets.isEmpty`.
- `the_caret_s_row_keeps_its_height_and_its_wrap_when_the_grip_shows` (`@Test(arguments: [.large,
  .accessibilityExtraExtraExtraLarge])`): a line whose words fill the row to its last few points, and one that wraps
  to two lines. Before and after the caret enters it: the cell's frame height, the text view's frame, the text view's
  line count (its text layout manager's line fragments) and the character index each line starts at are equal; the
  grip is shown after. Laid out once more, still equal (no layout loop).
- `the_grip_sits_at_the_row_s_trailing_edge`: its `maxX == bounds.maxX - safeAreaInsets.right` (at a safe area of 0
  and of 44), its `midY` the line's first-line midline, over the text view in z-order.
- `with_the_plan_button_the_grip_stands_leading_of_it`: a reference row with `planForToday`: `grip.maxX ==
  planButton.minX`, and the words' frame equal to the frame before the caret entered.
- `at_the_largest_size_the_grip_is_at_the_trailing_edge`: the same row at AX5 (the plan button under the words): the
  grip's trailing edge at the row's, on the first line; the row's height unchanged by the caret.
- `in_a_right_to_left_layout_the_grip_is_on_the_left`.
- `a_press_on_the_grip_holds_the_caret_s_line`: caret in `b`; `heldForLift(row b, grip centre) == ["b"]`.
- `on_the_mac_no_grip_shows`: `dragsLines = false`; caret in `b`: hidden.

**UI test** `testTheGripMovesTheCaretsLine`: before: `app.buttons["Drag current section or block"]` does not exist
(NOT yet); tap the end of `Long walk`; the grip exists, and `Long walk`'s text view frame is the one read before the
tap (the row neither grew nor moved); from the grip's centre `press(forDuration: 0.6, thenDragTo:
<Slept well at 0.25>, withVelocity: 400, thenHoldForDuration: 0.5)`; the server holds `Long walk` right before `Slept
well`; no keyboard. Shown to bite with the grip hidden (not committed).

- [ ] **Step 1:** The tests (red). **Commit** `test(native): the caret's line moves from its grip (red)`.
  **Look** (real screen, default and AX5, light): a full-width line with the caret at its end, the grip over its last
  points; described plainly, kept for Task 12.
- [ ] **Step 2:** The code. `LineGripTests`, all editor tests, `swift test`, the Catalyst build,
  `ui-test.sh -only-testing:DaythreadUITests/LinesUITests`. **Commit** `feat(native): the grip on the caret's line`.

### Task 10: UI: the day screen's `Moved '…'` and its `Undo` (D73)

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`document.onMoved` wired in
  `viewDidLoad` beside `onChange`; `moveOf`; `moved(_:_:_:)`; `undo(_:)`'s first branch; `wrote` withdraws)
- Create (tests): `native/Tests/LineMoveScreenTests.swift`; in `native/UITests/LinesUITests.swift`
  `testUndoPutsTheMoveBack`

**Interfaces:**

```swift
// DayViewController
/// The move the notice's `Undo` puts back: its local operation id (`move-<uuid>`), the page and account it was made
/// on, and the page before and after it.
private struct MovedLines { let operationId: String; let pageId: String; let owner: String; let before: String;
  let after: String }
private var moveOf: MovedLines?
```

**Rules:**
- `moved(label, before, after)`: only with an open page that has an owner (as `wrote` saves); `noticeOf = nil`, then
  `screenNotice.show(Notice(text: label, kind: .done, undoing: id), offering: Offer(operationId: id, usesSlot:
  false))`, then `moveOf = MovedLines(…)`.
- `undo(_ operationId:)`: first, when `moveOf` names it: `moveOf = nil`; `screenNotice.take(operationId, committing:
  document.commitComposition)` or return; unless `openPage?.id` is its page, return; `document.restoreMove(to: before,
  ifStill: after)` true: `screenNotice.dismiss()`; false: `screenNotice.said(Notice(text: DraftNotice.cantUndo, kind:
  .failed, undoing: nil))`. The existing branches are unchanged.
- `wrote(_:_:)`: when `moveOf` is set and `screenNotice.offer?.operationId` is its id, `notice.withdrawUndo()`,
  `screenNotice.forget()`, `moveOf = nil`. (The move's own report comes before `onMoved`, so it withdraws only an
  earlier move's.)

**Tests** (`LineMoveScreenTests`, `RowScreen` on today's page `Walk`, `Swim`, `Read`):
- `a_move_says_moved_with_undo`: `document.moveHeld(["Read"'s id], to: Walk before)`: `notice.shown == Notice(text:
  "Moved 'Read'", kind: .done, undoing: <id>)`, the id starts `move-`; `screenNotice.offer?.usesSlot == false`; the save
  is in `server.sent` with the moved document.
- `undo_puts_the_page_back_and_closes_the_notice`: `screen.undo()`: a save whose document `hasSameCodeUnits` the page
  before; `notice.shown == nil` once `soon`; words `Walk, Swim, Read`.
- `typing_after_a_move_withdraws_its_undo` (Review Focus 1): type `x` at the end of `Walk`: `notice.shown?.undoing ==
  nil`; the notice's words stay.
- `an_undo_after_a_sync_changed_the_page_says_cant_undo` (Review Focus 1): after the move, a state with another line on
  the page is drawn (`replace`); `Undo`: `notice.shown == Notice(text: "Can't undo · edited since", kind: .failed,
  undoing: nil)`; no save after the move's.
- `an_action_withdraws_a_move_s_undo`: a tick of a to-do on the page after the move: `undoing == nil`.
- `another_day_drops_a_move_s_undo`: the next day shown: no notice; back on today: no `Undo`.
- `a_second_move_withdraws_the_first_s_undo_only`: two moves: the notice is the second's with its `Undo`.

**UI test** `testUndoPutsTheMoveBack`: before: no `Moved 'Long walk'` (NOT yet); `drag("Long walk", to: "Slept well",
at: 0.25)`; the notice `Moved 'Long walk'` shows; `Undo` tapped at once (no other wait); the server holds the seed's
order (`Slept well` before `Long walk`) within 10 s; the notice gone. Shown to bite with `restoreMove` answering false
(not committed).

- [ ] **Step 1:** The tests (red; `onMoved` unwired). **Commit** `test(native): the day screen says a move and undoes it
  (red)`.
- [ ] **Step 2:** The code. `LineMoveScreenTests`; `-only-testing:DaythreadTests` (counts quoted); the Catalyst build;
  `ui-test.sh -only-testing:DaythreadUITests/LinesUITests`. **Commit** `feat(native): Moved, with Undo, on the day
  screen`. `docs/design/native-system.md` gains the paragraph under the notice's row for `Moved '<words>'`.

### Task 11: The cost: M8, the lift and the frames on 300 lines, M1 turn about (exempt)

**Exempt** (measurements): each new bar shown to fail once with its limit turned to 0.001 ms (not committed).

**Files:** `Tests/DaythreadEditorTests/LineMoveCostTests.swift` (on request, `DAYTHREAD_FEEL_BUDGET == "1"`).

**Tests:**
- `a_drop_on_300_lines_costs_under_50_ms` (M8): a 300-line page (30 headings, nesting to depth 2); `moveHeld` of a
  heading's section to the page's end and back, ten times; the median under 50 ms; runs printed.
- `a_lift_on_300_lines_costs_under_16_ms` (Question 11): caret in line 150; `heldForLift` then `beginHold` of line
  200, then `endHold()`, ten times (the caret put back between); median under 16 ms.
- Task 3's M7 and the frames' read, run again here, printed beside them.
- **M1, turn about:** the two typing tests (Global Constraints' procedure: main at Task 1's merge in a detached
  worktree, three pairs, one taking of the lock). The head's medians within main's plus the spread.

- [ ] **Step 1:** The tests; each shown to bite. The editor command with `-only-testing:DaythreadEditorTests/OnScreen/LineMoveCostTests`
  and `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`; the typing budget turn about. Every number under "Cost, measured".
- [ ] **Step 2: Commit** `test(native): the cost of moving lines`.

### Task 12: On the simulator against 3750: the seeded world end to end, the looks, the record (exempt)

**Exempt** (Global Constraints): green at once; each test seen to fail once against the rule it pins made dead (not
committed), recorded.

**Files:** `native/UITests/LinesUITests.swift` (four tests), `tests/evidence/native-phase-1f1/` (screenshots),
`docs/design/native-system.md` (the grip's and the drop line's paragraphs).

**UI tests:**
- `testHoldingAHeadingMovesItsSection`: `drag("Notes", to: "Events", at: 0.25)`: the server's top level reads `TODO`,
  its two to-dos, `Notes`, `Garden`, `Kitchen`, `Standup …`, `Dentist …`, `Events`, its empty line, `Good Stuffs`,
  `Slept well`, `Long walk`.
- `testDroppingBelowALineWithChildrenNestsItFirst`: `drag("Long walk", to: "Garden", at: 0.75)`: `Garden`'s children
  `Long walk`, `Tomatoes`, `Basil`.
- `testALineMovesWithItsChildrenToADepth`: `drag("Kitchen", to: "Cherry tomatoes", at: 0.75)`: `Tomatoes`' children
  `Cherry tomatoes`, `Kitchen`; `Kitchen`'s child `Fix the tap`.
- `testADropOnAGuestLandsAfterItsLine` (D92): `drag("Slept well", to: <the events row Standup>, at: 0.5)`: `Slept
  well` right after `Events`, before its empty line and `Good Stuffs` (corrected by Task 12: first written "right
  before `Good Stuffs`", on the false premise that the events rows take the empty line's place); both events rows
  still drawn.

**Looks** (real screen, iPhone 17, default and AX5, light and dark; screenshots taken during a hold by `xcrun simctl io
booted screenshot` from the builder's shell while an on-request test, `TEST_RUNNER_DAYTHREAD_LINES_LOOKS=1`, holds 4 s;
described plainly): `Notes` lifted (its lines dimmed); the drop line at depth 0 (between `Slept well` and `Long walk`)
and at depth 2 (below `Cherry tomatoes`); the grip on `Long walk`; a full-width line with the caret in it and the
grip shown (Question 9: its last characters under the grip, the row's height as without the caret; a line typed to
the row's width on the seeded page, put back by the class's restore); the notice `Moved 'Notes'`. Put back: `content_size large`, `appearance light`, inside the lock.

**Measured once, recorded:** D93's refused drop (Correction 12), with an uncommitted hook that empties the page's held
line during a hold: what the system draws.

**The record:** the whole `ui-test.sh` run (watchdog 75; 90 after the fix wave), its time, every class's counts;
`Status` updated.

- [ ] **Step 1:** The four tests, each shown to bite; the class.
- [ ] **Step 2:** The looks and D93's measurement.
- [ ] **Step 3:** The whole run. **Commit** `docs(native): slice 1f.1 seen on the simulator`.
- No seeded UI run of this task (the class, the looks' holds, the whole run) starts between local 00:00 and 01:00, or
  runs into it: a run that cannot end by 00:00 waits for 01:00.

### Task 13: On his data

Rulings a person would notice, each his to overrule:
- **D70**: a to-do's circle keeps its long press menu; a to-do moves by a press on its words.
- **D69**: the system's lift (about 500 ms on a line, 330 ms on the grip) and its preview, not the web's chip and 400 ms.
- **D73**: after a drop the keyboard stays down and no caret is placed.
- **D71**: a 2-pt line shows the landing; rows do not slide apart; the lifted preview covers the line partly.
- **D76**: no line drag on the Mac.
- Question 9: the grip takes no room; a full line's last characters may lie under it while the caret is there.

Hand checks the spike left, each on one line:
- The haptic at the lift, on his iPhone (if none: Question 10's one line).
- iPad's own text drag on a selection (not run on the simulator; grip-only dragging is the fallback).
- A press on an existing selection in another line: the text view's own drag, or the list's lift?
- A hand's drift during the 500 ms, a thumb near the edge, a quick press on the grip.
- The drop line under the lifted preview (Correction 7).

Also on an iPad:
a press on an unfocused line, and a trackpad's click and drag on a line (Question 15). §19.12's: drag `Notes` with its
lines to the top of a long day page and back with `Undo`; drag a to-do between sections and see it stay the same to-do
on Tasks. VoiceOver: the rotor's drag on a line, and the lift's words.

## Order and independence

- **Task 1** first, alone, its own pull request; merged before anything else. Starts on `0cf59fd6`'s main. No simulator.
- **Task 2** on main after Task 1's merge (the controller gives the commit). No simulator (`swift test`, about 2 min).
- **Tasks 3, 4 and 5** side by side, each on Task 2's `feat` commit. 3 and 4 both add to `DocumentViewController.swift`
  in different places (the merge is by hand, the controller's). 3 and 4 each need the simulator for one editor suite
  (about 10 minutes each); 5 needs none but the build-for-testing (5 minutes).
- **Task 6** on the merge of 3, 4 and 5 (a commit id). The simulator: the editor suites (15 minutes) and one
  `LinesUITests` run (about 10 minutes, watchdog 30).
- **Tasks 7 and 9** side by side on Task 6's `feat` commit (7: `LineDrag.swift` and the drop line; 9: the cells and
  `LineInput`); **Task 8** after 7 (both change `LineDrag.swift`'s update). **Task 10** beside 7 to 9 on Task 6's commit
  (the day screen and the UI class only). Each needs the simulator for its suites (10 to 15 minutes) and 9 and 10 for
  one class run (10 minutes).
- **Task 11** on the merge of 7 to 10: one taking of the lock with nothing else running (about 60 minutes with main
  turn about).
- **Task 12** after 11: the class, the looks (about 40 minutes) and the whole run (about 71 minutes as measured,
  watchdog 90 after the fix wave); never across 00:00 to 01:00.
- **Task 13** is his, after the pull request merges.
- **Beside slice 1f.3a** (§19.13): 1f.3a touches `LineTextView`, `LineInput`'s text-item delegate call, the cells'
  `Shown` and `InlineAttributedText`. Task 9 (the cells, `LineInput`'s begin and end of editing) is the one place they
  meet; whichever lands second merges by hand.

## Not in 1f.1, one line each

- The web's grip moving after 6 px with no hold (§19.12): the grip takes the system's press.
- F5's caret at the end of the moved block (D73), F5a's heading hint (D74).
- A preview of the app's own or an offset preview (Correction 7).
- Dragging lines on the Mac (D76); grip-only dragging on iPad (Question 15's fallback, not built).
- Moving several separate lines at once (D72: one drag holds one thing).
- A drop on another page, or from another app (the drag is local only).
- Block selection by a tap on the grip (Question 8).
- A haptic of the app's own (Question 10), unless his check asks for it.

## Cost, measured

### Task 3, M7 and the frames' read

`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `-only-testing:DaythreadEditorTests/OnScreen/LineMoveCostTests`, Debug, the
iPhone 17 / iOS 26.5 simulator, alone inside the lock (`ContinuousClock`; measured, not read from the code).

| Run | Load (1 min) | Heights | Landing over 300 rows, 100 heights: median | its first call (the slowest) | 300 rows' frames read, 10 reads: median | its first read |
|---|---|---|---|---|---|---|
| 1 | 9.9 | each row's midline (`+ 22`), a variant not kept | 0.0003 ms (bar 1 ms) | 0.2772 ms | 0.3182 ms (bar 5 ms) | 0.8021 ms |
| 2 | 12.2 | lower halves (`+ 30`), as committed | 0.0003 ms | 0.0218 ms | 0.3218 ms | 1.5490 ms |
| 3 | 12.0 | lower halves (`+ 30`), as committed | 0.0003 ms | 0.0088 ms | 0.3133 ms | 0.8038 ms |
| 4 (fix round 1: the read also counts the page's ids) | 5.8 | lower halves (`+ 30`) | 0.0003 ms | 0.0056 ms | 0.5035 ms | 1.4355 ms |

Both bars hold with room on every run: the landing is about 3,000 times under its bar, the read about 15 times under
its bar (the spike's 0.306 ms read agrees). The first call or read of each run is the slowest (a cold start); each
median is over every call, the first included.

### Task 8, the frames' cache (measured; not built)

`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `LineMoveCostTests`, Debug, the iPhone 17 / iOS 26.5 simulator, alone inside
the lock (`ContinuousClock`; measured). A 300-line page with `l299` held, 100 updates for each case, the list laid out
first, as `landing(atY:)` does.

| Run | Load (1 min) | Cached, the list still: median (first) | Read again after each 5-pt scroll: median | Live, no cache: median | 300 rows' frames read (M7): median |
|---|---|---|---|---|---|
| 1 (the cache built, `063917f8`) | 12.5 | 0.0005 ms (1.0180 ms, 1 read for 100 updates) | 0.5297 ms (100 reads) | 0.5219 ms | 0.5060 ms (bar 5 ms) |
| 2 (read live, `a_held_landing_read_live_is_printed`) | 5.0 | (none) | 0.5141 ms | 0.5085 ms, the list still (first 1.0121 ms) | 0.4916 ms |

The cache saved about 0.52 ms per update while the list stood still and nothing while it scrolled (every autoscroll
update was a miss), so the worst case was unchanged and stays about 10 times under the read's 5 ms bar. Ruled: the rows
are read live (Decisions, Task 8).

### Task 11, M8, the lift, M1 turn about

**The slice's bars.** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `LineMoveCostTests`, Debug, the iPhone 17 / iOS 26.5
simulator, alone inside the lock (`ContinuousClock`; measured). A user's browser renderer held about three cores the
whole evening (load about 6.5 with nothing of ours running).

| Run | Load (1 min) | M8 drop, 20 moves: median (bar 50 ms) | Lift of `l200`, 10: median (bar 16 ms) | Lift of `h10`'s section, 10: median (bar 16 ms) | `endHold`: median, line / section | M7 landing: median (bar 1 ms) | 300 rows' frames read: median (bar 5 ms) | Held landing read live: still / after a scroll |
|---|---|---|---|---|---|---|---|---|
| bite (bars at 0.001 ms) | 10.2 | 24.1026 ms, failed as meant | 11.4159 ms, failed as meant | (not yet built) | 0.0019 ms / – | 0.0003 ms | 0.4989 ms | 0.5160 / 0.5276 ms |
| 1 | 7.1 | 30.7179 ms | 8.9868 ms | (not yet built) | 0.0017 ms / – | 0.0003 ms | 0.4976 ms | 0.5122 / 0.5260 ms |
| 2 (log overwritten by run 3; read from the screen) | 7.3 | 31.1794 ms | 8.4706 ms | (not yet built) | 0.0017 ms / – | 0.0003 ms | 0.5064 ms | 0.4886 / 0.5195 ms |
| 3 | 7.9 | 23.9178 ms | 11.8805 ms | (not yet built) | 0.0020 ms / – | 0.0003 ms | 0.5182 ms | 0.5203 / 0.5221 ms |
| fix round 1, bite (the section's bar at 0.001 ms) | 8.4 | 31.3831 ms | 9.1834 ms | 9.7155 ms, failed as meant | 0.0015 / 0.0054 ms | 0.0003 ms | 0.5012 ms | 0.4897 / 0.5380 ms |
| 4 (fix round 1, the tree as committed) | 9.4 | 24.2495 ms | 11.6270 ms | 12.8845 ms | 0.0022 / 0.0064 ms | 0.0003 ms | 0.5179 ms | 0.5330 / 0.5464 ms |

M8 (`a_drop_on_300_lines_costs_under_50_ms`): `h10`'s section (the heading and nine rows, nesting to depth 2) moved
after `s29-z` and back before `h11`, ten times, each `moveHeld` to the list laid out. The first move of every run is the
fastest (9.5 to 12.3 ms); most others are 22.7 to 33.6 ms, a few 13.6 to 19.2 ms, and the slowest single moves were 41.8,
53.2 and 82.3 ms (one each in three runs). Every median holds its bar with about 1.6 times room or more. **Not timed:**
the day screen's `onMoved` (its `Moved '…'` notice and Task 10's `wrote(_:_:)`, none of which the editor's test has)
and the save itself (the engine's `save-editor` after `report()`).

The lifts (`a_lift_on_300_lines_costs_under_16_ms`, `a_section_s_lift_on_300_lines_costs_under_16_ms`) are each
`heldForLift`, `beginHold` and the layout after, in a 3,000-point window (59 rows shown): a proxy, not a lift a person
can make (Decisions, Task 11). `l200` is a lone paragraph, so nothing is dimmed; `h10`'s section dims its nine rows
below the heading (counted, `heldAlpha` set). Both hold their bar with 1.2 to 1.9 times room, the closest of the slice's
bars. **Not timed:** the system's drag session start and its lifted preview, and the keyboard's relayout as it goes
down (later turns of the run loop). Task 3's and Task 8's figures, run again beside them, are unchanged.

**M1, turn about** (Global Constraints' procedure): main `0276ae15` in a detached worktree carrying the chip test below
uncommitted, the head (`d6481dec` and this task's tests), each built once with its own derived data, then
`test_typing_into_the_150th_line_of_300` and `test_typing_into_the_5th_line_of_10`, main then head, a warm pair (not
counted) and three pairs, one taking of the lock; then, twice more, the same three pairs (no rebuild). Median ms per
keystroke to the list laid out; the load is the 1-minute average at the start of each pair's main run.

| Sitting, pair | Load | 300 lines: main / head (head − main) | 10 lines: main / head (head − main) |
|---|---|---|---|
| 1, warm | 32.4 (the builds) | 8.182 / 8.253 | 3.632 / 3.596 |
| 1, 1 | 11.3 | 8.240 / 8.259 (+0.019) | 3.581 / 3.579 (−0.002) |
| 1, 2 | 8.2 | 8.156 / 8.100 (−0.056) | 3.592 / 3.607 (+0.015) |
| 1, 3 | 8.7 | 8.198 / 8.101 (−0.097) | 3.590 / 3.684 (+0.094) |
| 1, spread of main | | 0.084 | 0.011 |
| 2, warm | 8.0 | 8.806 / 8.218 | 3.940 / 3.619 |
| 2, 1 | 10.5 | 8.247 / 8.211 (−0.036) | 3.754 / 3.647 (−0.107) |
| 2, 2 | 8.8 | 8.204 / 8.530 (+0.326) | 3.670 / 3.597 (−0.073) |
| 2, 3 | 8.9 | 8.439 / 8.144 (−0.295) | 3.651 / 3.655 (+0.004) |
| 2, spread of main | | 0.235 | 0.103 |
| 3, warm | 8.7 | 8.152 / 8.336 | 3.618 / 3.946 |
| 3, 1 | 8.5 | 8.151 / 8.446 (+0.295) | 3.640 / 3.675 (+0.035) |
| 3, 2 | 7.8 | 8.217 / 8.774 (+0.557) | 3.656 / 3.711 (+0.055) |
| 3, 3 | 7.8 | 8.443 / 8.189 (−0.254) | 3.688 / 3.562 (−0.126) |
| 3, spread of main | | 0.292 | 0.048 |

By the letter of the rule, each sitting has pairs where the head exceeds its main by more than that sitting's spread:
sitting 1 the 10-line pairs 2 and 3 (by 0.004 and 0.083 ms), sitting 2 the 300-line pair 2 (by 0.091 ms), sitting 3 the
300-line pairs 1 and 2 (by 0.003 and 0.265 ms) and the 10-line pair 2 (by 0.007 ms). Which test misses changes from one
sitting to the next, and in every sitting the head is below main in other pairs. Over the nine pairs the head's mean
difference is +0.051 ms on 300 lines (0.6 %) and −0.012 ms on 10 lines; main's own five runs inside one test vary by
0.3 to 1.2 ms. Every median, main's and the head's, is under section 18's 10.56 and 4.0065 ms. The verdict is the
controller's (Decisions, Task 11).

**Typing in a to-do row and in a line with a chip** (neither of the two tests above does: they type into a plain
paragraph): one run each side, at the end of sitting 1 (load 8.4 at main's start, 9.7 at the head's), 300 lines, printed, no bar.

| Test | Main | Head |
|---|---|---|
| `test_typing_into_a_marked_150th_line_of_300` (a to-do row with its repeat mark and `Blocked by 2`, linked) | 8.759 | 8.634 |
| `test_typing_into_a_150th_line_of_300_holding_a_chip` (new: a date chip before the words) | 9.010 | 8.694 |

**How the turn about is judged from now on (the fix wave).** One sitting's spread of three main medians understates
this machine's noise (main's spread in a sitting was 0.011 to 0.292 ms; its own five runs inside one test vary by 0.3
to 1.2 ms). The next slices judge M1 by the paired differences, head minus main, each pair run back to back, over at
least nine pairs across at least three sittings, reported as the mean difference and its standard error with the count
of signs, every median still printed beside its bar. This slice under that rule: on 300 lines a mean of +0.051 ms
(standard error 0.095; 4 up, 5 down), on 10 lines -0.012 ms (5 up, 4 down); every median under its bar (the highest
8.774 of 10.56 and 3.711 of 4.0065); the to-do row 8.634 against main's 8.759, the line holding a chip 8.694 against
9.010. Ruled by the controller not a miss of the slice; cost if wrong: at most about 0.3 ms a keystroke on a 300-line
page, still 1.8 ms under the bar. The tables above are the raw numbers, unchanged. Recorded in the spec too (§19.9).

## Decisions made while building

### Task 1

### Task 2

- `held(by:)` counts ids over the whole tree (every depth, every block kind, a synced block's inside too) by code
  units (`CodeUnitKey`) and answers nil unless the id is held exactly once; so the web's "missing" (`[]`) and the
  repeated-id refusal are both nil. A nested id answers `[id]`.
- `move` refuses a repeated held or target id before anything is stripped (Correction 8). A held id the page lacks, next
  to one it holds, is ignored as the web does (it strips what it finds).
- `setMovedBlocks(_:)` compares the new blocks with the old (`Block` equality, `raw` included) and marks the page
  changed only when they differ, and clears `lastShortcut`; the copy `move` returns is a value copy, so `self` is
  untouched and `singleDeleteIds`, `pageDate` and `makeID` come along.
- `heldLabel` / `movedNotice` find the first block of the first held id at any depth; with no such block `heldLabel`
  answers `""` and `movedNotice` answers `Moved 'block'` (the web would throw). Both read words with
  `InlineText.plain(_, pageDate: nil)`. The cut counts Unicode scalars; `JavaScriptSpace.trimmedEnd` is the new
  `trimEnd()`, beside `trimmed`.

### Task 3

- `LandingRows` also keeps `rows` (internal, read-only) beside the brief's `count`, so
  `the_landing_reads_the_rows_as_laid_out` compares each row's `minY` and `maxY` with `layoutAttributesForItem`'s.
- Rule 5's "the next row is its child (depth + 1)" is read as "the next row's parent is this row", the parents built
  once from the depths with a stack (as the spike). For rows drawn from a document the two are the same: a nested block
  is always one deeper than its parent.
- `landingRows(holding:)` compares held ids by code units (a set of each id's UTF-8 bytes, the same test as
  `utf16.elementsEqual`). It reads `orderedItems` (the snapshot's items, one section) with each index as its index path,
  and does not lay the list out first: a row far off reads its estimated frame until the list measures it. A row whose
  layout attributes are missing is skipped.
- **Rule 2 corrected (review, fix round 1):** below the last row (no row's `maxY > y`) the row is NOT the last row
  but the last row's top-level ancestor, as the web's `dropAt` falls back to the last top-level block
  (`line-drag.ts:27-30`, `.bn-editor > .bn-block-group > .bn-block-outer`) and descends only into a nested line whose
  box holds the finger's height (`:32-36`; none below the end). Rules 3 to 7 then apply to that row unchanged: below the
  end of `a`, `b`, `b1` (nested) the landing is `before b1` at depth 1; with `b1` held, `after b` at `b1`'s bottom,
  depth 0 (before the fix: `after b1`, and nil).
- **A row whose id the page holds more than once is no landing (the controller's ruling):** `landingRows(holding:)`
  counts the edited page's ids once per read (every block at every depth, by code units) and leaves out every row
  whose id is not held exactly once, the editor's `x#2` included; so the drop line never promises a landing `move`
  refuses. Rows nested under a left-out row stay, their parent then read as the nearest shallower row before them; a
  page with a repeated id (only an old import makes one) may draw an `after` line off by that row there. A page only
  shown yields no rows.
- **For Task 8:** the list self-sizes, so a row not yet measured reports its estimated frame. This task reads the
  layout live on each call; whatever caches these frames must drop the cache when the content size changes or the list
  has scrolled since the read.
- The pages of the on-screen tests: bullets `a` to `e`, then a bullet `p` with bullets `p1`, `p2`, then a synced block
  `s` with a paragraph `s1` (not listed); every held set but the held test's is `["a"]`, so the landings tested are
  ones a drag could make.
- M7's suite is gated as a whole (`@Suite(.enabled(if: DAYTHREAD_FEEL_BUDGET == "1"))`), and
  `reading_300_rows_frames_is_printed` asserts its 5 ms bar as well as printing, since the bar is named (Question 11).
  The 100 heights are in the lower halves of every third row (`step × 132 + 30`), where the landing also reads the
  next row; the held row `r7` is never under them, so all 100 land (asserted).

### Task 4

- `moveHeld` is drawn as a change from outside is (`replace(document:in:)`: `editedPage` set, `redraw`, no caret) and
  reported as a key the page takes is (`pageTakes`: `report()` after the draw). It never calls `restructure`,
  `place(caretIn:)` or `becomeFirstResponder`; a line that holds the keyboard at a drop keeps it (`draw`'s own rules),
  one that does not is not given it.
- After a move and after an Undo of one, every line the list holds a cell for has its text view's undo emptied (as
  `restructure` empties the line's and the focused line's), so a shake or Command-Z cannot put old words back over
  the moved rows. It runs on a drop only, never on a keystroke.
- The index path answered is the first held line's row; when a guest is in that line's place (an empty line the caret
  left), the guest's row; else the list's first item. So an accepted drop always answers a path.
- `restoreMove` also answers false while he composes: his marked words are not in the page yet, and their commit would
  be read over a page put back under them. While a resign's draw is pending it sets the page and reports, and leaves
  the drawing to that draw (as `replace`), rather than refusing.
- `rowsByID` became `private(set)` (internal read) so `a_moved_to_do_keeps_its_row` reads the row's kind.
- **Fix round 1 (review).** `moveHeld` is also refused in silence (D93's path) while he composes: with marked text
  and a change from outside held, `commitHeld` merges from the page before the move, which would draw the unmoved
  page and save it after the move was told. Pinned by `a_move_while_he_composes_is_refused`.
- **The controller's ruling on `restoreMove` while he composes: it stays refused.** Task 10's day screen calls
  `commitComposition()` before `restoreMove`, so the byte check then refuses only when the commit changed the page.
  Pinned by `undo_while_he_composes_is_refused`. **For Task 10:** the save's echo handed back through
  `replace(document:in:)` must be byte-identical to the document sent, or the `Undo` is refused though nothing
  changed; Task 10 must pin this with a test.
- `a_moved_to_do_keeps_its_row` reads a day page with a today: the moved row keeps its status, its marks (`Due
  tomorrow`), its `Blocked by Buy paint` line, every fact of its row, its circle's symbol and its saved plan props
  (`role`, `planDate`).

### Task 5

- **The seed's layout does not read the weekday or the date.** No repeat, no tag, no deadline and no weekday word in any
  row. The one date-dependent text is each chip's own words (`@Dec 9 9:30am`), whose month and day change only a few
  characters of a row that is one line long; the events rows below `Events` are drawn from the two chips, always two,
  timed 9:30 and 15:00, the same order on every day.
- **The page is built from the stored one**: the template's own headings and its empty `Events` bullet and the two
  to-dos' rows as `add-task` wrote them are taken from today's stored document (so their ids are the server's), and the
  other lines are new blocks with the literal ids of the brief. The read-back compares the outline (words and indentation,
  chips as `inlineText` reads them against the page's date; the expected chip words are made from today's month and day)
  and the top-level block types.
- **`seedDocument()` reads the page named by `DAYTHREAD_TODAY`** (3741's today, checked against 3750's by the script), not
  the device's clock.
- **`requireSave`** repeats `save`'s request rather than change `save`, which every existing class uses (it asserts and
  records; `requireSave` throws, with its own operation id prefix). The duplicated body is a smell the plan accepts for a
  restore that must never share a path with the helper whose failures it cannot see.
- **The restore compares by UTF-8 bytes** (`utf8.elementsEqual`), not `String ==` (canonical equivalence), as the plan's
  "byte for byte". The app is ended in a synchronous teardown block added after the restore's, so it runs first.
- **`bringOnScreen` looks for an element that does not exist yet by dragging the list upwards** (further down the page),
  and for one above the bar by dragging down; it reads the element's frame against the navigation bar and the tab bar,
  never `isHittable` (a line lies under its circle or grip).
- **`stopIfTheSeedChanged()`** is added to the protocol (not named in the brief) so a class's `setUp` is one call.

### Task 6

- **`heldForLift` refuses when the row has no shown cell** (`shownCell(at:)` nil): a press always has one, and the
  control and caret rules need it. The control rule walks from the cell's own `hitTest` at the point up to the cell and
  refuses on any `UIControl` (the circle, a mark, a guest's button); there is no grip yet, so the caret's line never
  lifts until Task 9 makes the grip the one control that does.
- **What is dimmed is every row that moves with the held blocks, their nested rows included**, but the lifted row: a
  nested line's children go with it (`moveInTree` moves the block whole), so they are drawn held too. Read from the
  listed rows' depths once per lift; ids by code units. A cell dimmed is kept in a list and set back to 1 at `endHold`
  (a cell the list keeps off screen among them); `willDisplay` dims a held row's cell and undims a reused cell that was
  dimmed, and does nothing while no drag is out. The lifted row's cell is never touched (the system dims it).
- **`dropSessionDidUpdate` reads the rows' frames on every update** (`landingRows(holding:)`, then the search by
  halves) until Task 8 caches them; `landingRowsRead` counts each read.
- **`beginHold` commits the composition before it ends editing** (the coordinator's ruling on Task 4's review):
  `a_drop_after_a_lift_while_composing_moves_the_line` pins that the drop after such a lift moves the line over the
  page holding the committed words. The announcement is skipped when `heldLabel` answers `""` (no such block).
- **The seed's helpers (`LinesSeed.swift`) keep a row "on screen" only above the keyboard when one is up**, and the
  search's own drags start and end inside that span: the first red run pressed `Long walk` where the keyboard lay over
  it and typed a `y` into `Slept well` (the server read `Slept welly`). `drag(_:to:at:in:)`'s press (1.0 s), velocity
  (400) and hold (0.5 s) were kept: they lifted and landed on the first green run.
- **Shown to bite (not committed, `git diff` clean afterwards):** `itemsForBeginning` answering `[]` failed
  `testHoldingALineMovesIt` (the server's page unmoved after 10 s); the circle's `menu` set to nil failed
  `testHoldingTheCircleStillOpensTheMenu` (`Repeat…` never shown).
- **A view's `alpha` reads back as its layer's `Float` opacity**: `the_other_held_rows_are_dimmed_and_undimmed`
  compares 0.35 within 0.001 (an exact `==` failed while the dimming was in place).
- **Fix round 1: what is held is set when the drag begins, not at the press.** Measured by a real touch (a 1.5 s still
  press on `Garden`, logged): `itemsForBeginning`, the cell `.lifting`, then on release the cell `.none`; no
  `dragSessionWillBegin`, no `dragSessionDidEnd`. So `itemsForBeginning` only reads the lifted row
  (`prepareLift(at:)`, before the composition is committed) and ends editing; the held ids and that row ride on the
  item's `localObject` (`LineDrag.HeldLines`), and `dragSessionWillBegin` holds, dims and speaks them;
  `dragSessionDidEnd` clears. `canHandle` takes only the session the list lifted whose one item holds what is held now
  (`LineDrag.isOwnLift`, ids by code units). A cell this list dimmed is undimmed when reused for any row that is not
  held, the lifted row's included. `dragsLines` is off for `isiOSAppOnMac` too (`dragsLinesByDefault`, tested with the
  two flags since no test runs on a Mac).
- **The text view's own text drag** of selected words in the caret's line lifts a preview, but the list's `canHandle`
  is never asked and nothing takes the drop: the words stay, the page on the server is unchanged
  (`testAPressOnSelectedWordsMovesNoLine`). Driven by XCUITest, the preview stays where it lifted and the drag is
  cancelled; with `canHandle` answering true for any local session the list was still never asked (a 0.6 s press to an
  events row, a 1.5 s press at 120 pt/s to the list's left margin). No real-touch sequence found makes the list see a
  text drag, so that test is a guard; `only_the_lists_own_lift_is_a_drop` pins `canHandle`.
- **That test reads the selection from the line's picture**, the highlight's pale blue (about 210, 234, 252), not
  from the edit menu: a double tap whose first tap makes the line first responder selected the word but showed no
  menu in 2 of 3 runs alone. The caret is put in the line first, and the test waits on the highlight.

### Task 7

- **The line is shown, moved and hidden only by the drag's callbacks.** `dropSessionDidUpdate` places it at each update's
  landing (the autoscroll's too) and hides it when there is none (the `.cancel` answer); `dropSessionDidExit` and
  `dropSessionDidEnd` hide it; `dropHeld(atY:)` hides it first (so a drop, accepted or refused, has it gone before the
  page is drawn again); `endHold` hides it (a cancelled drag, a session the system ended). Nothing in the list's redraw,
  a keystroke or a cell's layout knows of it.
- **The line lives in the list as a subview, in content coordinates**, so it scrolls with the rows as the landing's
  `lineY` does; `isUserInteractionEnabled` is false (a touch goes through it). Its colour is read from the list's
  `tintColor` at each show.
- **The leading edge is read from a shown block cell** (any kind, the first the list reports): the content view's
  leading layout margin in the list, less that cell's own indentation, plus `depth x indentationWidth`; with no cell
  shown, the list's own leading layout margin. The trailing edge is the list's trailing layout margin (the brief).
- **A right-to-left list draws what is put in it mirrored (measured on the simulator, the app launched with
  `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`).** A line given the physical frame (its start at
  the right) came out flipped, and `contentView.convert(_:to: list)` answers in the same flipped space (a point 374 in
  a 390-wide row came back 16, `convert(to: nil)` gave 374). The line is therefore worked out in the list's own space,
  where its start is on the left whatever the direction: start = the shown cell's content leading margin edge converted
  into the list, less the cell's indentation, plus `depth x 20`; end = the list's width less the margin of the side
  the trailing edge is on (`layoutMargins.left` in right-to-left). Seen on the screen: a nested landing starts at the
  right, moved in by its depth, and ends at the left margin. The tests read the line and the row's edge in the
  window's points (`convert(to: nil)`), which is what is seen.
- **A hosted window does not lay its rows out again when the list's `semanticContentAttribute` changes** (the text view
  stayed at its left-to-right place after `reloadData`), so the right-to-left test pins the line against the cells'
  content margins and indentation, which do follow; the picture of a real layout is the simulator's, taken in this
  task.
- **The line starts at the row's content margin plus its depth, where the row's marker slot starts (Question 12), not
  where its words start:** on the screen a depth-2 line starts 39 points left of the words of a depth-2 row. Left as
  the brief and its tests say; a concern, for the controller.
- **The line is shown only while a lift that really began is held** (Task 6's fix round): `dropSessionDidUpdate` gives
  no landing, and answers `.cancel`, when nothing is held.

- **Fix round 1.** The drag's own callbacks are tested through stand-ins: `UIDragSession` and `UIDropSession` are
  protocols, so a hosted test conforms two small classes to them (`items`, `location(in:)`, `localDragSession`, and
  `progress` for `ProgressReporting`) and calls `LineDrag`'s methods itself (`lineDrag` is no longer private):
  `dragSessionWillBegin`, `dropSessionDidUpdate` over a landing and over none, `dropSessionDidExit`,
  `dropSessionDidEnd`, `dragSessionDidEnd`. Shown to bite: the update's `showDropLine` removed failed three tests;
  the exit and end hides removed failed `the_drop_leaving_or_ending_hides_it` (not committed).
- **The line is snapped to the screen's pixel grid** (origin and width, by the display scale), so a fractional row
  edge at a large text size is not drawn on half a pixel.
- **A real-touch test of the line** (`testTheDropLineShowsWhileALineIsHeldOverALanding`). The line is no accessibility
  element, so it is looked for in the pixels: the press blocks the test (and the main actor: a `Task` started before
  it ran only after the finger lifted), so `XCUIScreen` is photographed from a thread of its own every 0.7 s from 3 s
  into a 7-second hold, and a shot counts when, in the band from 24 points above the held-over row's frame to 4
  below, one pixel row has blue clearly over red across half the page's width. A shot before the press and one after
  the drop must hold none. The row's frame is the text view's, a little under the row's edge, hence the band. Shown to
  bite with the update's call removed (not committed).
- **A real right-to-left language cannot be had by launch arguments here:** the app is localized in English only, so
  `-AppleLanguages (ar) -AppleLocale ar` leaves it left to right (seen on the screen; the line there is the left-to-right
  one, 36 to 386 points). The forced direction (`-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`) is
  the nearest real right-to-left layout, and was looked at in the first round.

### Task 8

- **The controller's ruling: the rows of a hold are read LIVE on every update; section 19's frames' cache is not
  built.** Built first (`063917f8`), the cache saved about 0.52 ms per update on a 300-line page only while the list
  stood still (0.0005 ms against 0.52 ms), and nothing while it scrolled: to be exact it had to be keyed on the list's
  bounds and content size, so every autoscroll update missed (0.53 ms), the worst case unchanged and about 10 times
  under the read's 5 ms bar; every rule that dropped it was a place to be wrong. Removed by `refactor(native): the rows
  of a hold are read live; no cache`. *Cost if wrong:* 0.5 ms per drop update on a 300-line page, measured; revisit only
  if a drag is seen to stutter on a device.
- **The evidence that a cache must be dropped on a scroll, kept as a test of the live read.** The brief's cache
  (dropped at a snapshot, at the hold's end and on a new width), built uncommitted, failed
  `a_scroll_that_measures_rows_lands_on_them`: on a 300-line page of rows of differing heights, after a lift and a
  scroll far down with no snapshot (as the autoscroll does), a finger over `l150`'s upper half landed `before l154`,
  the line at y 8399 (the rows there were estimated at the read and measured by the scroll). Read live, it lands
  `before l150` with the line at its edge. Tests that counted reads became tests of the landing after each kind of
  change (a redraw, the resign's draw, a wider list, a scroll).
- **`landing(atY:)` lays the list out before it reads** (Task 3's read did not): the autoscroll moves the offset, and
  an update can come before the layout pass that measures the rows it brought on, which are the rows at the edge,
  under the finger. The pass is the one the list would run anyway that turn; with nothing pending it is a flag's check.
- **The landing is nil when the page no longer holds every held id exactly once** (read with the rows, by code units):
  a sync that took a held line away hides the drop line and answers `.cancel` rather than promise a drop `move` would
  refuse; `dropHeld` goes through the same landing, so the drop is refused in silence (D93), nothing reported, no
  `onMoved`, and `endHold` leaves nothing dimmed or drawn. A sync that changes other lines leaves the drag going, and
  the landing and the drop follow the new rows.
- **The drop line after a redraw while held is placed again at once from the new rows** (Task 7's review): the drop
  session's update goes through `holdMoved(toY:)`, which keeps the finger's place on the list's frame (`y` less the
  offset), and a snapshot applied while held places the line again at that place in the new rows, or hides it when
  there is no landing there now. Chosen over hiding until the next update: a still finger gets no update while the list
  does not scroll, so a hidden line would stay hidden over a drop that still lands. The machinery is one stored value.
- **The held rows are dimmed again after each snapshot applied while held, from the new rows** (`rowsMoving`, the
  lifted row left out): measured, an animated snapshot's layout puts every cell's alpha back to 1 (the brief's test
  failed on it, alpha 1 for `x` and `y`). A line a sync nests under the held one moves with it and is dimmed too.
- **Nothing runs while nothing is held:** `snapshotApplied` gains one check of `heldIDs` (no observer, no work per
  row); the keystroke path, a cell's layout and ordinary scrolling are untouched.
- ~~Not measured, a concern: whether a layout pass during the autoscroll also puts a dimmed cell's alpha back to 1.~~
  Measured in fix round 1 (below): it does.

**Fix round 1 (review).**

- **The drop line is not brought back once the finger's height is no longer the drag's.** `holdLeft()` forgets the
  finger's height and hides the line; it is called by `dropSessionDidExit`, `dropSessionDidEnd`, `dropHeld` (before the
  move, so the move's own redraw, or a sync's before the session ends, draws no line over the drop's animation) and
  `endHold`. `beginHold` starts with no height; `holdMoved(toY:)` records nothing, and hides the line, when nothing is
  held. Pinned by `after_a_drop_the_line_stays_hidden_through_the_redraw`, `after_the_finger_left_a_redraw_brings_no_line`
  and `a_new_hold_starts_with_no_line_until_its_first_update` (each failed before the fix, with `holdLeft` only hiding the line: the line shown again).
- **A sync that takes part of what is held** (a held section loses one line) refuses the drop for all of it: the page no
  longer holds every held id, so there is no landing, no line, no report, no `onMoved`, and after `endHold` nothing is
  dimmed (`a_sync_that_removes_one_held_line_refuses_the_drop`).
- **The layout pass inside `landing(atY:)` is pinned** by `the_landing_lays_the_list_out_before_it_reads`, which asks
  the landing after a scroll with no layout pass: shown to bite with the `layoutIfNeeded` removed (not committed; the
  landing read `before l150` at 8191 from the estimated rows, the measured rows give another), then put back.
- **The dimming survives the list's own layout passes, applied at the cell.** Measured by a hosted test
  (`a_dimmed_row_stays_dimmed_when_the_list_lays_it_out_again`: the window 400 wide, then the layout invalidated and
  laid out, no `willDisplay`): the held rows `x` and `y` came back at alpha 1. So `BlockCell` keeps `heldAlpha` and
  sets it again in `apply(_:)` after the list's attributes; `dimIfHeld` and `endHold` set `heldAlpha`, not `alpha`. The
  cost while nothing is held is one check of an optional each time the list applies a row's attributes; no observer of
  scrolling.
- **`replace` in `the_dimming_survives_a_redraw` takes the animated path** (`draw` animates a redraw of the same page,
  and no line holds the keyboard after the lift). The not-animated path, an action's reconfigure (`actingRow`), is
  pinned by `the_dimming_survives_a_redraw_without_animation`.
- **`LandingCacheTests` is renamed `HoldRedrawTests`.** `landingRowsRead` stays: the Global Constraints name it as the
  count of work that proves a cost rule, Task 3's M7 tests bound it, and `each_landing_reads_the_rows_as_laid_out_now`
  uses it to pin that no cache comes back.
- **Where the task text above still speaks of a cache as built (left as written; what is true):**
  - the Architecture's "the frames' cache and its redraw rules (Task 8)", the Global Constraints' "the rows' frames are
    read once per cache", Question 12's "read once per cache" and Task 7's "the leading inset read per cache": there is
    no cache; the rows' frames, and the drop line's leading inset, are read on every update;
  - Review Focus 4's `a_redraw_during_a_hold_reads_the_rows_again` and `the_resign_s_draw_after_the_lift_reads_the_rows_again`
    are `a_redraw_during_a_hold_lands_on_the_new_rows` and `after_the_resign_s_draw_the_line_it_took_out_is_no_landing`
    in `HoldRedrawTests`;
  - Task 8's own text (`landingCache`, "updates and the drop read through the cache", `landing(atY:)` "from the cached
    rows (read once per cache)", `the_frames_are_read_once_while_nothing_is_redrawn`, `a_wider_list_reads_the_rows_again`,
    the commit `the frames of a hold, cached and dropped on any redraw`): `landing(atY:)` reads the rows live after a
    layout pass; the tests are `each_landing_reads_the_rows_as_laid_out_now` and
    `a_wider_list_lands_on_its_rows_as_laid_out_now`; that commit was followed by `refactor(native): the rows of a hold
    are read live; no cache`;
  - Task 3's Decision "whatever caches these frames must drop the cache…" and Task 6's "reads the rows' frames on every
    update … until Task 8 caches them": the rows are read on every update, and Task 8 caches nothing.

### Task 9

- **The grip is made when first asked for**, hidden, and added to the cell then (`LineBlockCell.grip` is a lazy
  `private(set) var`, not the brief's `let`): a row the caret never enters holds no grip. Built first as a `let` made in
  `init`, it put one more image view under every row, and `aNestedRowIsIndentedTwentyPointsPerDepth` (which reads a
  bullet's marker as the cell's first image view) read the grip's symbol instead and failed three times.
- **Where the grip stands is one overridable answer, `gripTrailingEdge()`**, read in `LineBlockCell.layoutSubviews`
  after the list cell's own layout (so the plan button's frame is current): the row's trailing edge inside the safe area
  (the leading edge in right to left); `TodoBlockCell` answers the plan button's leading edge while the button stands
  beside the words (`planBeside` active), its own edge otherwise. So the to-do row's change is that override, not a line
  in its `layoutSubviews`; its `updateConfiguration` is unchanged. The grip is placed only while `gripShown`.
- **VoiceOver reaches the grip after the row's elements while it shows**, through an override of the cell's
  `accessibilityElements` getter in `LineBlockCell` (the text row sets `[line]` in `configure`, the to-do row its list in
  `updateConfiguration`; neither is changed). Without it UI automation found no `Drag current section or block` button.
  The to-do row's compare of its elements (the read list, the grip added, against its own) always differs while the
  grip shows, so it sets its list on each keystroke; `LineBlockCell`'s setter does not store a list whose elements
  are the ones already stored (fix round 1; a test counts the stores). What VoiceOver can do with the grip: it is read as `Drag current section or block, button` after the
  line; a double tap does nothing (no action, Question 8); no VoiceOver drag is built in this slice.
- **The grip is placed only when what places it changed** (fix round 1): `layoutSubviews` keeps the last placement's
  inputs (the row's bounds, the words' frame, the safe area, the text size, the direction and `gripTrailingEdge()`)
  and places it again only when one differs, or when it is shown again. Before, each keystroke placed it, as a test
  counted (once per keystroke on a text row, a chip row and a to-do row), reading the first line's midline (a walk of
  the laid-out text when the words hold a chip). The words and the grip are raised in z-order only when out of
  order. *Not caught:* a keystroke that changes the first line's midline without changing the words' frame (none
  known: a taller chip on the first line grows the frame).
- **The symbol is drawn at its default size whatever the text size** (the control is a fixed 28 by 44, as the web's
  32 by 44); its glyph is an image view filling the control, centred. The symbol is checked by the image's description
  (`symbol(system: line.3.horizontal)`): two `UIImage(systemName:)` of the same name are not `==`.
- **The grip is shown whatever an action out holds** (`actionsHeld`): `heldForLift` refuses then anyway, so a press on it
  lifts nothing; hiding it would add a path from the actions' state to the cells. *Cost if wrong:* a grip that does
  nothing while an action is out.
- **A tap at a line's very end (`tapAtTheEnd`, 98 % of its width) in the line that already holds the caret now lands on
  the grip** and does nothing, by design (Correction 2); a first tap is unaffected (no grip yet).
- **`testTheGripMovesTheCaretsLine` first drags the list so `Long walk` stands in the upper part of the screen** before
  the tap: brought on screen at the bottom (y 537 of 874), the keyboard came over it and the list scrolled the caret's
  line into view (to y 760), which is the keyboard's doing, not the grip's. Its frame is then the one read before the
  tap. **Shown to bite (not committed, the files put back):** with the grip never shown it failed at `the grip on the
  caret's line`; with `heldForLift`'s grip rule answering nil it failed at the server's page (not moved after 10 s).
- **Seen on the real screen (default and AX5, light, iPhone 17; iPad not shown):** the symbol stands at the row's
  right edge level with the first line, no backing; over a full line it lies over the last letter and the caret; on a
  reference row it stands just left of `Plan for today`; at AX5 it is the same small symbol at the edge, on the first
  line (the control does not grow with the text, as the web's).

### Task 10

- **The move's branch of `undo(_:)` is `undoMove(_:)`**, called first when `moveOf` names the operation, before the
  `model.actionIsOut` guard (as the brief orders it): the move's `Undo` takes no slot and sends no command, it is an edit
  of the page. `undoMove` also checks the page's owner (by code units) beside its id, as every other site of the screen
  compares an open page.
- **`an_action_withdraws_a_move_s_undo` drives a row's action (`Not today` from the circle's menu), not a tick.** A tick
  (`tick(_:)`) changes a to-do's status, not the page, sends no row action and reports nothing from the editor, so by
  the brief's rules it withdraws nothing, and the page is still byte for byte the move's: the `Undo` stays right. A
  row's action withdraws it through `run`'s own `notice.withdrawUndo()` and `noticeOf = nil` (whose `didSet` forgets the
  offer). `moveOf` is then left set but harmless: `take` refuses an operation no longer offered.
- **The ordinary round trip does not break `Undo`, measured in a hosted test**
  (`undo_after_the_save_s_echo_is_drawn_still_puts_the_page_back`): the save of the move answered with the document
  sent, the state drawn, then that echo handed through `replace(document:in:)` by hand: `Undo` puts the page back. The
  screen itself does not call `replace` for that echo (`edit` replaces only a page that differs from the editor's), so
  the hand-off is the test's. On the real server the echo is the same bytes: `save-editor` stores
  `JSON.stringify(nodes)` of the parsed document, and the app writes documents as `JSON.stringify` does
  (`JSONWriter`), the moved blocks unedited; `testUndoPutsTheMoveBack` ends on the server holding the seed's page
  byte for byte after the move and its Undo.
- **Undo while a line composes** (`undo_while_a_line_composes_commits_it_first`): `take(_:committing:)` commits the
  composition first; his committed `今` changed the page, so `restoreMove` refuses, the notice says `Can't undo · edited
  since`, and his words are kept and saved. Composing alone reports nothing, so the `Undo` stands until tapped.
- **Hosted taps of `Undo` drive `.touchDown` then `.touchUpInside`** (the slice's rule), through a helper of the suite's
  own; `RowScreen.undo()` (`.primaryActionTriggered`) is left as other suites use it.
- **`testUndoPutsTheMoveBack` ends only once nothing of the move is on its way:** after the seed's order is back it waits
  until the server's revision has moved past the one read before the drag and the page is the seed's byte for byte (the
  lines server has no proxy to ask whether it is idle).

### Task 11

- **M8 is timed to the list laid out** (`moveHeld`, then `layoutIfNeeded`), as the typing budget is, over the 20 moves
  (ten to the page's end, ten back), the median of all 20. The run loop turns for 0.3 s between moves, untimed, so one
  move's animated snapshot is not laid under the next. The page's 300 rows are 30 sections of a heading and nine rows
  (three paragraphs, a bullet with a child and a grandchild, a bullet with a child, a paragraph); each pair of moves is
  checked to put the page back byte for byte.
- **The lift's window is 3,000 points tall.** In a phone-high window the caret's line is kept in view
  (`followKeyboard` reveals the caret at each layout), so after a scroll to `l200` the list came back to `l150` and
  `l200` had no cell to press (the first bite run failed there: `list.cellForItem(at: liftedRow)` nil). Tall, both rows
  are shown at once (59 rows), so `heldForLift` decides on a shown cell as a press would. Timed: `heldForLift`,
  `beginHold` and the layout after; `endHold` apart (0.002 ms). **It is a proxy, not a lift a person can make, and it
  errs both ways (corrected in fix round 1; the first wording said the lift dims every shown row, which is wrong):**
  `beginHold` dims only the rows that move with what is held, less the lifted row, so `l200`, a lone paragraph, dims
  nothing (the cheapest held set, cheaper than a real lift of a nested line or a section), while the 59 shown rows make
  the loop over the shown cells and the layout longer than a phone's 19 or so (dearer).
- **Fix round 1: the lift of a section, measured and barred** (`a_section_s_lift_on_300_lines_costs_under_16_ms`):
  on the 300-line page of sections, the caret in row 150 (`h15`), `h10`'s section lifted (7 held ids, its nine rows
  below the heading dimmed, counted by `heldAlpha` on the shown cells), the same 3,000-point window, ten times. Its
  median (9.72 and 12.88 ms in the two runs) was under 16 ms, so it got the same bar. Both lifts share one helper,
  `timeLifts(on:caretIn:lifting:)`, whose `defer` ends the hold and editing when a lift throws before its `endHold`.
- **Shown to bite (not committed; `git diff` clean afterwards):** both bars turned to 0.001 ms failed only their own
  tests (`median < 0.001`), the three earlier bars passing in the same run; in fix round 1 the section's bar turned to
  0.001 ms failed only its own test.
- **Fix round 1: what the test files were when measured.** `TypingFeelTests.swift` was last changed at 01:57 and
  `LineMoveCostTests.swift` at 02:02 (the bars put back after the bite run), both before the turn about's head build at
  02:10; neither changed again before the commit `22c6cc0b`, so the turn about, runs 1 to 3 and that commit are the same
  tests. Run 4 is of the tree as committed in fix round 1.
- **The chip line for M1 is a test of its own, `test_typing_into_a_150th_line_of_300_holding_a_chip`**
  (`typingWorkspace(…, chipped: true)`): line 150 holds a date chip dated the day before (so no events row of today
  is added) then a space and its words, so each keystroke grows the text after the chip by one byte, as the test's wait
  counts. It is found by its row id, and asserts that its text begins with the chip's attachment (U+FFFC) and ends in
  its words; `typed` starts from the line's own text, the same value as before for the other tests. Printed, never
  budgeted; main got the same file uncommitted. **On request only** (fix round 1): it skips unless
  `DAYTHREAD_FEEL_BUDGET` is `1`, as the budget pair is only judged then, so an ordinary run neither waits on it nor
  fails on a main-thread stall there (seen skipped without the flag, passing with it: 9.013 ms, load 9.9). The to-do
  row's case is the existing `test_typing_into_a_marked_150th_line_of_300`.
- **The controller's ruling on M1 (fix round 1): not the slice's miss.** No direction over nine pairs (mean +0.051 ms
  with a standard error of 0.095 on 300 lines, signs split); the misses move between tests; the head was faster on the
  to-do and chip rows. Not run again.
- **M1: not judged by me; for the controller.** Three sittings of three pairs each (the second and third being the two
  repeats the controller allowed): by the letter, every sitting has a pair where the head exceeds its main by more than
  main's spread, but a different test misses in each, by 0.003 to 0.265 ms, while the head is below main in other
  pairs; the mean difference over nine pairs is +0.051 ms on 300 lines and −0.012 ms on 10 lines. Main's spread in a
  sitting (0.011 to 0.292 ms) is far narrower than the variation of its own runs inside one test (up to 1.2 ms), so the
  rule's margin is smaller than the machine's noise on this load. Read as noise, the head types as main does. **If the
  controller reads it as the slice's:** the suspects on a plain paragraph's keystroke are the grip's per-keystroke check
  of its placement's inputs in `LineBlockCell.layoutSubviews` (Task 9's fix round; the typed line holds the caret, so
  its grip shows) and Task 10's check in the day screen's `wrote(_:_:)` on every saved change. Nothing was loosened and
  no product code changed.

### Task 12

- **D93, measured once (Correction 12), with uncommitted hooks and probe test; ruled by the controller.** Recorded at
  30 fps (`simctl io recordVideo`). (a) The held line taken out of the page at the drop (a `replace` as a sync would,
  then the real `dropHeld` answering nil): the `Long walk` row is gone at once and the preview shrinks toward a chip
  where the finger let go and fades in about 0.4 s. (b) The drop refused over an unchanged page (`performDrop` hides the
  line and returns without `coordinator.drop`): the row is back at full strength at once and the preview shrinks and
  fades at the finger the same way. Neither flies home; nothing is saved, no notice. **Ruling:** this fade is D93's
  silent refusal; no fallback drop at the row's own index (in (a) there is no row to drop at). *Cost if wrong:* he finds
  the fade abrupt over an unchanged page; the fallback is a few lines in `performDrop`. A hand check (Task 13). Frames:
  `tests/evidence/native-phase-1f1/d93-refused-drop-frames.png`, `d93-held-line-gone-at-the-drop-frames.png`; a
  sentence "As measured (Task 12)" added under D93 in `native-phase-1.md`.
- **D92 on the seed: the events rows do not take the empty line's place.** They are placed `.after(lineID:)` the
  `Events` heading (`DayGuests.eventGuests`), and the template's empty bullet stays a row below them (seen in every
  screenshot). A drop over an events row therefore lands after `Events` (before its empty line), D92's "after the
  line": `testADropOnAGuestLandsAfterItsLine` asserts `Events`, `Slept well`, `""`, `Good Stuffs`, both events rows still
  drawn (ruled right by the controller). Task 5's seed text and this task's text corrected above.
- **A finger held still near the list's top or bottom edge autoscrolls, and the drop lands on what is under the finger
  then.** `testHoldingAHeadingMovesItsSection`'s first run, `Events` standing near the top edge, put `Notes` before
  `TODO`. The test now starts from the page's top and scrolls only as far as `Notes` needs, so `Events` is held low on
  the screen. A hand check (Task 13).
- **Shown to bite (not committed, `git diff` clean afterwards), one run, the four mutations together (independent:
  each test's landing goes through its own rule only):** `heldForLift` answering `[id]` failed the heading test
  (`Notes` alone before `Events`); rule 5 of `LandingRows` off failed the nesting test (`Long walk` after `Garden`'s
  subtree, at the top level); an `after` landing at the top-level ancestor failed the depth test (page unchanged); no
  landing over a guest's frame failed the guest test (page unchanged).
- **The looks are on-request tests** (`TEST_RUNNER_DAYTHREAD_LINES_LOOKS=1`): `testLooksAt{TheDefault,TheLargest}Size
  In{Light,Dark}` and `testLooksOfTheAutoscrollAtTheLargestSize`. The shots are taken by `HoldCamera`, a thread shooting
  every 0.25 s from before the helper's queries and keeping only the shots inside the hold's window, timed back from
  when the press returns (the queries before a press last seconds and are never timed). Each look is a fresh launch,
  the seed put back after it. Text size by launch argument, appearance by `XCUIDevice` with a teardown block; no
  `simctl ui`. The simulator was light at the end (a screenshot).
- **The depth-0 and depth-2 looks hold `Notes` over `Long walk` and `Basil` below `Cherry tomatoes`**: rows next to each
  other. `Kitchen` and `Long walk` could not share the screen at the largest size (the helper's search failed there).
- **The typed full line reads the wrap right after each key** (the value awaited first): a predicate wait polls once a
  second, and a one-second wait per key never saw the frame grow.
- **The autoscroll look is shot from the press on** (`lead`): at the largest size the scroll reaches the page's end in
  about 2 s, so a window of the hold's last seconds showed only where it stopped. Seen: `Slept well` and `Long walk`
  dimmed all through the scroll, the rows it brings at full strength, in light and dark.
- **Not shot: the grip while a row action is out.** 3750 has no slow proxy and a row's action completes at once, so one
  cannot be held out without a model call. A hand check (Task 13).
- **Seen on the real screen** (iPhone 17, default and largest, light and dark; iPad not shown): see the report and
  `tests/evidence/native-phase-1f1/`. The lifted preview is the full-width see-through band, the drop line pale through
  it (dim blue in dark); the grip is not in the preview and no grip stays on the row; the notice wraps to two lines
  with `Undo` under them at the largest size.

### Task 13

### The fix wave

The whole-branch review's items, as the fix wave's brief ruled them (Important 1 to 5, Minor 6 to 8, open items 6, 7,
8, 11, 13, 15). Behaviour tests first: `c9290da0` (red), then a commit per fix.

- **F1, what is held is read after the lift's commit.** `prepareLift(at:)` now answers the row's item and its held ids
  read from the page after the composition's commit (`editedPage.held(by:)`), or nil, and no drag begins, when the
  commit's redraw listed another row at the pressed index path (ids by code units). The eligibility checks stay in
  `heldForLift`, before editing ends. Tests drive the list's own delegate through a stand-in drag session
  (`PressSession`, as `DropLineTests`' stand-in): he composes in a line whose words the server changed meanwhile, so
  the merge puts his words in a new line below the server's (the merge's own rule, no stand-in merge).
  `a_lift_carries_the_section_as_the_commit_left_it` (the new line is in `Good`'s section: four ids carried, three
  before) and `a_lift_whose_row_the_commit_moved_begins_no_drag` (his new line listed at the pressed index: no item).
- **F2, one lift at a time.** `itemsForBeginning` answers none while a lifted session is out; `dragSessionWillBegin`
  never replaces the hold; `dragSessionDidEnd` ends it only for `session === liftedSession`. A still press still holds
  nothing (no session begins, `liftedSession` stays nil). The delegate itself is driven (a stand-in `UIDragSession`
  compiles on CI already, `DropLineTests`), so no pure function was needed:
  `a_second_press_while_a_lift_is_out_lifts_nothing`, `another_session_s_end_leaves_the_hold`.
- **F3, no drop while an action is out.** `moveHeld`'s guard begins with `!actionsHeld`.
  `a_drop_while_an_action_is_out_moves_nothing` (a row's action, and the host's pause): nothing moves, the stored string
  is kept, no report, no `onMoved`, the hold ends clean.
- **F4, the day screen's Undo.** *Departure, measured:* the review's premise that the owner or page mismatch in
  `undoMove` leaves a dead `Undo` is false. `NoticeView.undo(_:of:)` withdraws the `Undo` before it calls `onUndo`, so
  every tap of it leaves no button, whatever the screen then does.
  `an_undo_under_another_account_puts_nothing_back_and_withdraws_itself` (the engine's copy becomes account `two`'s,
  its today the very page the move made) passed at the red commit; no `withdrawUndo()` was added (nothing to fix).
  It is kept as a pin of the owner check: with that check taken out (a change not committed), it failed at
  `day.words == ["Read", "Walk", "Swim"]` (the page was put back under the other account).
  **`moveOf` cleared unconditionally in `wrote` and in `noticeOf`'s `didSet` (any assignment).** Checked first: no
  report of his reaches `wrote` between a move and an `Undo` that should work. The move's own report comes before
  `moved`; a sync, a save's echo and a tick report nothing (`replace` does not report); any report while the move's
  offer stands already withdrew it. So clearing it there cannot break an `Undo` that would have worked; the existing
  `LineMoveScreenTests` passed unchanged. `noticeOf` is set (to nil or to another action) by every path that takes
  the notice from the move, and `moved` sets it before it keeps the move. `keepsAMove` (read-only, tests read it):
  `a_move_s_undo_withdrawn_keeps_no_pages` and `another_day_keeps_no_pages_of_a_move`, red at `d20f6f67` (no such
  property, then, with only the property added, failing at `!keepsAMove`), green at `28d406af`. Not covered: a notice
  that simply times out leaves `moveOf` until the next notice, the next change he writes, or the next move.
  `a_tick_keeps_a_move_s_undo` passed as built (the ruling pinned: the tick leaves the offer and the page's bytes,
  and `Undo` puts the move back).
- **F5.** `the_lift_moves_no_offset` waits until whatever a listener deferred to the run loop has run (a flag raised by
  its own listener from a run loop block and a timer of no delay), then compares the offset; no fixed sleep. A flag
  raised through `DispatchQueue.main.async` never came during `Screen.wait` (measured: the test runs inside a main
  queue block, which a nested run of the run loop does not drain). Shown to bite: an uncommitted listener in the
  editor that sets the offset to 0 from a run loop block on the keyboard's hiding failed it at
  `list.contentOffset == before`.
- **F6, F7.** The CI comment (57 to 69 minutes); the spec's §19.4, §19.9, §19.12 and its summary of gaps, each with
  an "As built (1f.1)" note naming what overrules it, no original sentence rewritten; `native-system.md`'s grip; the
  turn about's rule (this plan's "Cost, measured", Task 11, and §19.9); the whole run's figures here and in
  `native/README.md` (about 71 minutes, watchdog 90, to be split).
- **The keystroke path is untouched by F1 to F4**: the lift's and the drop's code run only at a press or a drop, and
  `wrote`'s change is one assignment. The typing turn about was not run again.
- **Runs (2026-12-10, on `28d406af` and the F5 commit, each alone inside the lock):** `swift test` Core 582 tests in
  73 suites, Editor 35 in 5; the editor's hosted tests 464 in 30 suites; the app's unit tests 906 Swift Testing tests
  in 64 suites (one known issue, by design) and 39 XCTest tests (6 skipped, on request); `LinesUITests` through
  `ui-test.sh` 18 tests (5 skipped, the looks on request), no failure; the Mac Catalyst build succeeded. The cost bars
  (load 8.8): M7 landing 0.0003 ms, frames read 0.5077 ms, M8 24.0167 ms, the lift of `l200` 12.0440 ms and of
  `h10`'s section 12.1978 ms (bar 16), all under their bars. They time `heldForLift` and `beginHold`, not
  `prepareLift`, whose commit and second `held(by:)` the fix wave adds at a press (once, off the keystroke path).
