# Native app, phase 1f.3a (chips drawn): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On the day page, edited or not, a date chip stored in a line's words (`@Dec 10 9:30am`) is drawn as the web's
pill: the `calendar` symbol and the web's `chipLabel` words (`Today · 9:30 AM`, `Tomorrow`, `Thu, Nov 20`,
`Tue, Jan 5, 2027`) on a quiet fill, as tall as the line, moving to the next line whole and cut only when wider than
the line. A tap on a pill opens its day (the keyboard put away, his composition kept); a tap on a chip of the day shown
does nothing. VoiceOver reads each chip as its pill's words and opens its day from a custom action. Copy and cut keep
the stored words. `Today` and `Tomorrow` are read again when the day turns. Typing in a line that holds chips draws no
image. The UI test run is split into two named parts, so no check depends on one 70-minute process.

**Architecture:** The web lifts `chipLabel`, `pickerLabel` and `relativeDay` out of its React file into a pure
`src/components/date-labels.ts` and exports `dates/chip-labels.json` (Task 1, its own pull request). `ui-test.sh`
learns `--part a|b`, two named lists of UI classes that together are every class (Task 2). The Core ports the three
functions as `DateLabels` and makes `DateMention` public (Task 3). The editor's words carry each chip's face (its day,
its label, the name of its VoiceOver action) as an attribute of the token's run, set only when the list has a today, on
both the edited and the shown path, so a new day redraws exactly the rows whose labels changed and VoiceOver reads the
labels (Task 4). The pill is drawn from the face into one attachment character, its images kept in a cache, and the
keystroke path draws no token image at all (Task 5). A seeded world of its own on port 3751 holds chips on other days
(Task 6). The tap goes through the text view's text-item API (the spike's path 1) to a new `onDateTapped`, which the day
screen answers as it answers a blocker's line; VoiceOver reaches the same through a custom action (Task 7). The cost is
measured turn about by paired differences (Task 8), the slice is seen end to end on the simulator and the whole run made
in its two parts (Task 9); Task 10 is his.

**Tech Stack:** As 1f.1: Swift 6 language mode, UIKit (TextKit 2 text views, `UITextItem`), Observation, Swift Testing,
XCTest. TypeScript in Task 1 only (`src/components/date-labels.ts`, `src/components/event-rows.tsx`,
`scripts/export-core-fixtures.ts`, `tests/date-labels.test.ts`). Shell and Node in Tasks 2 and 6 only
(`native/scripts/ui-test.sh`). No change to `src/` after Task 1; no new command; no new on-screen word that the web does
not draw.

**Spec:** `docs/design/native-phase-1.md` §19 (19.1, 19.2, 19.6's 1f.3a parts, D80 to D82, D85, D95, D96, 19.9's M1, M5
and M6 and the note on judging M1, 19.10's `dates/chip-labels.json`, 19.11, 19.12, 19.13's 1f.3a list, 19.14, 19.16;
every "As built" or "As measured" note overrules the sentence beside it), and `docs/plan/native-phase-1f-spike.md` (item
11 picks the tap's path on an edited row; where it and §19 differ, the spike wins). `docs/plan/native-phase-1f1.md`'s
Global Constraints, Corrections, "Cost, measured", "Decisions made while building" and "The fix wave" bind here too,
as copied and corrected below. Where any of these disagrees with the code, the code wins, and this plan says so under
Corrections.

**Branch:** this plan was written on `claude/native-1f3a-plan`, cut from `345c512c` (the head of slice 1f.1, whose tree
main holds once its pull request merges). **Two pull requests**: Task 1 alone (it touches `src/` and deploys), then
Tasks 2 to 9 on one branch cut from main once both slice 1f.1 and Task 1 are merged.

**Status (2026-12-10):** Tasks 1 to 9 built. The slice seen end to end on the simulator against 3751 and 3750 (Task 9,
`tests/evidence/native-phase-1f3a/`); the whole run in its three runs passed: the app's unit tests (913 Swift Testing
tests in 65 suites, one known issue by design, and 39 XCTest, 6 skipped, 12.8 minutes), `--part a` (69 UI tests, 1
skipped, 29.0 minutes) and `--part b` (71, 11 skipped, 30.1 minutes), no failure. The whole-branch review's fix wave
is built ("The fix wave": A1 to A4, B1 to B10): a dragged selection holding a token carries its stored words, a relabel
is drawn whatever the count of chips, and the shown day's chip gives VoiceOver no action; the whole run on its head is
the controller's. Task 10 (his checks) is next; a selection holding a pill dragged within its line joins them (not
reproducible by XCUITest).

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its tests are seen to fail before the code step and committed with it,
  as 1f.1's Task 1; the shared cases are generated); Task 2 (a script: its own check that every UI class is in exactly
  one part, seen to fail once with a class left out by hand, not committed, stands for the red); Task 6 (a seed: the
  seed's read-back, seen to fail once against a seed changed by hand, not committed); Task 8 (measurements: each new bar
  is shown to fail once with its limit turned to 0.001 ms, not committed); Task 9's UI tests and looks (green at once:
  each test seen to fail once against the rule it pins made dead, not committed, recorded); Task 10 (his checks). **The
  real-touch UI test of the task that builds the tap (Task 7) is NOT exempt: it is part of that task's red commit and
  fails there because the tap does nothing yet.** **A red commit that does not compile is the accepted form of red in
  the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what does
  not exist yet; its `feat(native): …` follows before anything else is built on the branch.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a save. **Nothing of the save path
  changes, and a chip's drawing writes nothing.** A tap on a pill commits his composition (reported through `onChange`
  as any commit is) and opens a day; opening a day writes nothing (a later day is not made by opening it, §6).
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: `DateLabels` is
  built from `DayWords` and `DateMention`'s clock. `DaythreadSync` never imports UIKit. **`ChipFace` and the
  `InlineDateChip` key live in the Foundation half of `InlineAttributedText.swift`, so `swift test` (CI's, no UIKit)
  runs the face and spoken-words tests on the Mac.**
- The server stays the authority. **No change under `src/` after Task 1**, and Task 1 changes no behaviour of the web.
- **A tap on a chip is not an action** (§15.6): it takes no Undo slot, begins nothing on `AppModel`, and opens another
  day only while no action is out (as `lineRequested`, `DayViewController.swift:866-874`).
- **The keystroke path, exactly.** With 1f.3a, a keystroke in a line that holds k chips adds: in `typed` and
  `setTypingAttributes`, two `make` calls that each read k chips' faces (`DateMention`'s read, `chipLabel`,
  `pickerLabel`: string work, no image); in `wordsWereTyped`, one walk of the line's runs for the spoken words and one
  compare of the chips' days (the VoiceOver actions are made again only when the days change). It REMOVES what each
  keystroke drew before: one token image per chip in `setTypingAttributes`' probe (`typingAttributes(for:at:)`, which now
  draws no token) and one blank per chip in `InlineTextStorage.measure` (now from the cache). **A keystroke draws no
  image** (M6, counted by `TokenImages.drawn`, pinned by a test). A line with no chip adds one check of its runs. Nothing
  else on the keystroke path changes; the cost is judged by M1 turn about (Task 8).
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).**
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** This slice moves no offset of its own.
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
- **NEW: the whole run is three runs, each its own taking of the lock with its own watchdog**: the app's unit tests
  (`-only-testing:DaythreadTests`, thirty minutes), `ui-test.sh --part a` and `ui-test.sh --part b` (fifty minutes
  each). It passes when all three pass; its counts are the three runs' counts summed, and its classes are every UI class
  (`ui-test.sh` refuses to start a part while a class is in neither part or in both, Task 2). No verification in this
  plan, the controller's included, depends on one process longer than fifty minutes.
- **Free disk is checked before every test phase**: `df -g /System/Volumes/Data | awk 'NR==2 {print $4}'`; under 20
  (GB), the builder stops and reports before building.
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour), nor runs into it: a builder who
  would start one that cannot end by 00:00 waits for 01:00. This binds each part, each class run, each looks run.
  **A chip's words depend on today: a UI test computes them from `DAYTHREAD_TODAY` (`Words`, `UITests/Launch.swift`),
  never the device's clock; a hosted test sets the list's `today` or the model's.**
- **CI's compiler is Xcode 26.6 (local 27.2).** It rejects a constant named after a function its own initialiser calls
  inside `#require` or `XCTUnwrap` (name the constant differently; `pill`, `face`, `label`, `chip`, `line`, `cell`,
  `action`, `words` are types', helpers' or fixtures' names in this slice); it refuses a detached task that takes a
  value bound by a loop's tuple pattern (bind through a function's parameter); it refuses a `Task.detached { … }.value`
  written inside a test function: the detached call goes in a function of its own. The controller reads CI after every
  merged task.
- **The Native CI job takes up to 69 minutes of its 90-minute limit and stops at its first failing step. A new push
  cancels the run in progress.** Push a head only when its own suites pass locally; do not push twice in a row to see a
  later step. CI runs no UI test (`.github/workflows/native.yml:83`); the split changes nothing there. If a push of this
  slice takes CI's job past 80 minutes, the builder reports it.
- **Hosted package tests cannot run on Mac Catalyst**: the Mac is the Catalyst build plus his hand checks (Task 10).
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
- **A count of work proves a cost rule, never a time.** `TokenImages.drawn` counts every token image, pill or blank
  drawn; `LineTextView.chipActionsMade` counts the VoiceOver action lists made. Tests bound them.
- **A menu's or action's item in a hosted test is run through `performWithSender(nil, target: nil)`, as
  `RowActionsTests` do. A hosted test that means "a tap" on a control drives `.touchDown` then `.touchUpInside`.** The
  pill is no control: its hosted tests run the `UIAction` the text-item delegate would return (`chipAction(in:at:)`);
  only the real-touch test proves the delegate is asked.
- **What UIKit does on screen is MEASURED on the simulator before it is fixed. A reviewer's or a brief's claim about a
  frame, a pixel or what VoiceOver reads is measured before it is fixed (this plan's own claims included); a builder
  who measures a premise false stops and reports the numbers**, changing nothing that rests on it.
- **An on-request test that measures an element asserts which element it measured** (its value, its label, the symbol
  or words it draws).
- **Every new control or gesture gets one real-touch UI test INSIDE the task that builds it** (Task 7's pill tap). It
  asserts the awaited state is NOT yet true before the touch, and is shown to bite by making the gesture dead once
  (`primaryActionFor` answering the default action), a change never committed, recorded. **A coordinate tap is preceded
  by bringing its row on screen by its frame; XCUITest cannot `reach` a label lying under a control. A UI test's layout
  must not depend on the weekday more than a chip's own words** (the chips seed puts each tapped pill at its line's
  start). Real-touch UI tests do not run in CI; the builder runs them on the shared simulator and records the run.
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift`** (`SeededServer.require`,
  `requireSoon`, `requireSave`) and a seed-changed mark. **The chips class (3751) writes nothing**: a tap opens a day,
  and every test launches with a store of its own (`Wrapper.storeName()`). A test that would write is not added to it
  without a restore. A UI test never types a date word.
- **Whatever a task sets on the shared simulator for the whole device (the text size, the appearance, the
  orientation) is put back (`content_size large`, `appearance light`, portrait) as its last step, inside the lock, pass
  or fail.** A UI test prefers the app's own launch arguments (`-UIPreferredContentSizeCategoryName …`).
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
  of seeded data only. Everything here runs against the tests' fake server and the seeded local servers (3751 is this
  slice's); nothing runs against production. The taps on his real pages are his (Task 10).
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
  sizes a test compares what is DRAWN, not only frames the code computed.** Every new thing on screen (the pill, a pill
  cut at the line's width, a pill moved to the next line, the caret beside a pill) is looked at on the real screen at the
  default and the largest text size, light and dark.
- "Today" is the app's today (`AppModel.today`, the list's `today`), never the device's clock.
- Every on-screen and spoken string is one that exists, verbatim (the table below). `docs/design/native-system.md` gains,
  in the task that first shows each, only the paragraph it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented.** The pill
  is the web's `.page-ref.date-ref` (`styles.css:916-918`, `:1783`) drawn with system materials (Ruling 3).
  **Real-screen screenshots: default and largest size, light and dark, compact width, of the seeded worlds only; iPad is
  not shown (one simulator only) and each such task says so plainly.**
- `SchemaV2` of the local store does not change. Nothing of a chip's drawing is stored.
- **Ids are compared by UTF-16 code units everywhere in this slice** (1e.1's rule). Days are `LocalDate`, compared as
  values (their ASCII strings).
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock, after the free-disk check:

- **The web:** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0, no output after the command line);
  `npm run fixtures`; **fixtures unchanged:** `node scripts/export-core-fixtures.ts --check`, also as CI runs it:
  `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check` (exit 0, no file listed as
  changed). **The web's look:** a dev server from this checkout started as `ui-test.sh`'s `start` does, on port 3761.
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData/editor" -only-testing:DaythreadEditorTests/OnScreen/<Suite>`;
  `-only-testing:DaythreadEditorTests` for all of them. This slice's suites: `ChipRelabelTests` (Task 4), `PillTests`
  (5), `ChipTapTests` (7), `PillCostTests` (5 and 8, on request). **Editor (as CI also runs it):**
  `cd "$ROOT/native/Packages/DaythreadEditor" && swift test` (no simulator; `ChipFaceTests`, Task 4's pure tests, run
  here).
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them (watchdog 30). This slice's
  suite: `ChipTapScreenTests` (Task 7).
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst" CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** one class: `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]` (watchdog
  30); a part: `"$ROOT/native/scripts/ui-test.sh" --part a` or `--part b` (watchdog 50); the parts listed, no server, no
  simulator: `"$ROOT/native/scripts/ui-test.sh" --list-parts`. This slice's class `ChipsUITests` (part b).
  **The seeds alone:** `"$ROOT/native/scripts/ui-test.sh" --serve` until it prints `ui-test: seeded the chips on 3751`,
  then Ctrl-C (no simulator, no lock).
- **The whole run:** the app unit tests (all), then `--part a`, then `--part b`, each its own taking of the lock.
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_a_150th_line_of_300_holding_a_chip`, always turn about.
  **This slice's bars (on request):** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/PillCostTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` with no `failed`; for `--check`, exit 0 with no file listed; for `npm test`, `# fail 0`; for the budget,
the paired rule above; for `PillCostTests`, each printed median under its bar.

### The strings this slice shows

No new words of the app's own. The middle dot is U+00B7, the ellipsis U+2026.

| Where | Words | Source |
|---|---|---|
| A pill | `Today`, `Tomorrow`, else `Thu, Nov 20` (`, 2027` when the year is not the page's, or on a page with no date not today's); then ` · 3 PM`, ` · 9:30 AM`, ` · 12 PM`, ` · 12:15 AM` when the chip has a time; cut with `…` when wider than the line | `chipLabel` (`event-rows.tsx:129-136`, lifted in Task 1) |
| Spoken: the line's value | the line's words with each chip read as its pill's words (`Call Sam Tomorrow · 3 PM`); a to-do's circle `Complete <the same>` | the web's chip is a `role="link"` span whose text is `chipLabel` (Correction 5) |
| Spoken: a VoiceOver custom action on the line, one per day its chips name, after the row's own actions | `Thu, Nov 20` (`, 2027` off the page's year, or today's on a page with no date) | `pickerLabel(date, pageDate ?? today)`, the web's `@` list row (`page-editor.tsx:1783`) (Ruling 2) |
| Copied or cut | the stored words, unchanged: `@Nov 20 3pm` | `InlineTextStorage.tokenWords` (`DateMention.text(pageDate:)`), as before |
| Kept | every string of 1c's to 1f.1's tables, unchanged | |

## Corrections to the spec made by this plan

Each with what it costs if it is wrong.

1. **§19.6 and §19.11: "a row only shown" with a chip does not exist in the app, so its tap and
   `testTappingAChipOnAShownPageOpensItsDay` are not built.** The editor is hosted only by `DayViewController`, which
   calls `show(page:)` only for the empty stand-in page of a day with none and a later day's empty page
   (`DayViewController.swift:596-600`, `emptyPage(on:)` at `:2222`, its document `[]`); every live page is `edit`ed
   (`:668`), where every text and to-do row is editable (`EditablePage.textBlocks`, `EditablePage.swift:123-133`) unless
   the page is unreadable, which draws no rows. The one other shown row, a repeated id's `x#2`, cannot be seeded: the
   server refuses a document that repeats an id (`workspace.ts:1011`, "Duplicate editor block identity"). **Built:** the
   JSON path marks a chip as a token, so a shown row draws the same pill (D95), and VoiceOver's action works there too
   (Task 4, Task 7). **Not built:** the cell's tap recogniser for a shown row. *Cost if wrong:* on a shown row (an old
   import's repeated id; phase 2's read-only page) a tap on the pill goes to the row as before; the recogniser
   (§19.6's second path, the spike's `SpikeChipTap` shape) and a seed for its real-touch test come with the first page
   that shows such a row.
2. **§19.6 and D95: "document pages".** The app draws no document page in phase 1 (Pages is phase 2,
   `native-app.md:316-317`); only day pages carry pills. The year rule for a page with no date (`chipLabel`'s
   `!pageDate` branch) is ported and tested by the shared cases (Task 3), and the editor passes `pageDate` nil for such a
   page (Task 4). *Cost if wrong:* none now.
3. **§19.6: "`Shown` gains the day" is not needed.** The label is part of the words: each chip's face (`ChipFace`, its
   label read against today) is an attribute of the token's run (Task 4). `draw` reconfigures exactly the rows whose
   drawn words changed (`DocumentViewController.swift:793-797`, `drawn[$0] != newDrawn[$0]`), and `applyWords` redraws
   when `Shown.words` changed (`BlockCell.swift:224-237`). `today`'s `didSet` already draws the page again
   (`:342-347`, `drawAgainForToday`), and the row being composed in is drawn once its composition ends
   (`composingRowFactsAreStale`). *Cost if wrong:* a chip reading `Tomorrow` on its own day until the next redraw;
   pinned by `a_new_day_relabels_tomorrow_s_chip` and its composing case (Review Focus 5).
4. **§19.9's M6 premise is false.** "`applyWords` runs because `Shown.words` changed" on a keystroke: it does not;
   `wordsWereTyped` sets `shown?.words` first (`BlockCell.swift:126-132`), so a keystroke redraws nothing there. What a
   keystroke draws today is elsewhere: `setTypingAttributes` (`DocumentViewController.swift:2042-2051`) displays a probe
   of the line, which renders one token image per chip (`InlineTextStorage.token`, a `UIGraphicsImageRenderer`), and
   `applyWords` passes `line.attributedText` to `InlineTextStorage.measure` (`BlockCell.swift:238`), which renders one
   blank per chip (`InlineTextStorage.swift:82-87`). So typing in a chip's line draws two images per chip per keystroke
   on main now. **M6 counts every image drawn per keystroke, all kinds, and its bar is 0** (Task 5): the probe draws no
   token, the blanks come from the cache. *Cost if wrong:* none; the bar is stricter than §19.9's.
5. **D85 and §19.6 VoiceOver ("the chip is not its own element (the web's is not either)"; "the line's value stays
   `words`, which speak a chip as its stored words").** On the web the chip is a `span role="link"` whose text is
   `chipLabel` (`event-rows.tsx:146-150`; the icon an SVG), so a screen reader reads the label, not `@Nov 20 3pm`.
   **The line's VoiceOver value reads each chip as its pill's words; so does a to-do's circle (`Complete …`,
   `TodoBlockCell.swift:698-700`).** Copy and cut keep the stored words (D96 stands). *Cost if wrong:* VoiceOver hears
   `Tomorrow · 3 PM` where Brian wanted `@Nov 20 3pm`; one function (`InlineAttributedText.spoken`) answers the
   characters instead.
6. **D96's "`mentionText` (`@Nov 20 3pm`, the web's copy text, `page-editor.tsx:178`)".** The web's copy passes `null`
   as the page date (`toExternalHTML`, `:178`), so it always carries the year (`@Nov 20, 2026 3pm`); the app's copy
   reads the line's page date (`InlineText.plain`). Pre-existing and unchanged here; recorded. *Cost if wrong:* a chip
   copied from the app and pasted elsewhere lacks its year on a page of the same year.
7. **§19.6's colours ("a tertiary fill, the secondary label colour").** The web's pill (`styles.css:916-918`): the words
   in `--ink` (the text's own colour), the icon in `--ink-3`, the fill `--fill`, `padding: 1px 4px`, radius
   `--radius-tight` (4 px), the icon 14 px with `margin-right: 3px`, never wrapping (`:1783`). **Ruled (Ruling 3).**
8. **§19.6's cache key "(words, font, scale, appearance, width)"** misses what else changes the picture: the words'
   colour (a finished to-do's is secondary and struck, a dimmed row's tertiary), the strike, the contrast setting and
   the writing direction. The key holds all of them (Task 5). Images are kept, not attachments: each use makes its own
   `NSTextAttachment` around a kept image. *Cost if wrong:* none.
9. **§19.9 M1's "one in every tenth row"**: rows not typed into are not on the keystroke path. M1 is judged on the
   existing three tests, the chip line's (`test_typing_into_a_150th_line_of_300_holding_a_chip`, 1f.1's) among them.
   *Cost if wrong:* a cost of chips in other rows on a keystroke unmeasured; M6's count (0 images) bounds the drawing.
10. **The 1f.1 report "a line that holds a date token cut with an ellipsis at the largest size"** is the token's image,
    not the row's words. A row's words never truncate: the text view does not scroll and has no line limit
    (`LineTextView.swift:43-58`), and the row's label is the list content configuration's with its default of no line
    limit (`BlockCell.swift:238-239`). Only a token's image is cut, at the line's width (`InlineTextStorage.swift:47-63`,
    `.byTruncatingTail`; the width from `BlockCell.swift:334-338`): `@Dec 10 9:30am` at the largest body size is wider
    than a phone's line. The pill is cut the same way when it is wider than the line (§19.6, "as now"); Task 9 looks at
    it. *Cost if wrong:* none in code.
11. **§19.13's order and count.** Seven estimated; ten here. The run's split is a task of its own (Task 2, the brief's);
    the chips' seed on 3751 is a task of its own (Task 6), because the lines world's chips (3750) are all on today, so
    a tap there opens the day already shown, and its tests read its page's order; the drawing is two tasks (the face in
    the words, Task 4; the picture and its cache, Task 5), because a reviewer can approve one and reject the other; the
    day in `Shown` is gone (Correction 3); the shown row's tap is not built (Correction 1).
12. **Line numbers §19 cites that have moved** (read at `345c512c`): `DayViewController.open(_:)` is `:2022` (§19.6 says
    `:1962`), `openEvent` `:851-865` (`:832-846`), `BlockCell`'s `Shown` `:55-62` (`:42-50`), `applyWords` `:223-240`
    (`:191`), `isUserInteractionEnabled = editable` `:111` (`:76`), the two paths of a row's words
    `DocumentViewController.swift:783-788` (`:736-741`), `native-system.md`'s undecided chips `:584` (`:563`),
    `LineTextView.words` `:34` (`:77`). What they say holds.

## Rulings (where §19 is silent; the controller may overrule any)

1. **A tap on a chip of the day shown does nothing**: no navigation, the caret and the keyboard left as they are. The
   web navigates to the route it is on (`DateChip`'s `onClick`, with `onMouseDown` prevented, `event-rows.tsx:145-147`),
   which changes nothing. *Cost if wrong:* a dead-feeling tap on `Today`'s pill.
2. **VoiceOver opens a chip's day from a custom action on the line**, one per day its chips name (in the words' order,
   each day once), after the row's own actions, named by `pickerLabel(date, pageDate ?? today)` (`Thu, Nov 20`). Not the
   pill's label: a to-do's own `Tomorrow` action (`RowMenu.anotherDayOptions`) moves it, and two actions named
   `Tomorrow` that do different things are a trap. The chip is not its own element (it is a character of the text view;
   making it one would split the line's value). *Cost if wrong:* the actions rotor names a date with no verb.
3. **The pill's look (D80, Correction 7):** an image as tall as the words' line (no vertical padding, so a line holding
   a chip is as tall as one without, and the caret beside it is the line's height); a rounded rectangle of radius 4 in
   `.tertiarySystemFill` (the web's `--fill`); 4 points each side (the web's 4 px); the `calendar` symbol configured
   with the words' font at `.small` scale, in `.secondaryLabel` (§19.6's colour; the web's `--ink-3`, Radix gray-9, is
   iOS's secondary by value), then 3 points, then `chipLabel` with the run's own attributes (font, colour, strike), so
   the pill's words are the line's ink as the web's are (a finished to-do's chip dims and strikes with its words; a row
   whose action is out dims its chip). In right to left the symbol is on the right. Cut with `…` at the line's width,
   the symbol kept. *Cost if wrong:* a colour or a padding, one constant each.
4. **With no today, a chip is drawn as before 1f.3a** (an image of its stored words), as `BlockRows` draws no facts
   without one (`BlockRows.swift:12-17`). The day screen always sets `today` before it draws (`DayViewController.swift:509`).
   *Cost if wrong:* none in the app.
5. **Another day is not opened while an action is out, under a sheet, or while one is coming** (as `lineRequested`,
   `DayViewController.swift:866-874`); the tap does nothing then, in silence. *Cost if wrong:* a tap that seems dead
   for the second an action is out.
6. **A long press on a pill keeps what it does today** (a pill is an attachment as the token image was). Task 7
   measures it once: in a line without the caret the row lifts (1f.1); in the caret's line the text view's edit menu.
   If an image's context menu (Copy, Save) shows instead, `textView(_:menuConfigurationFor:defaultMenu:)` answers nil
   for a date chip and it is measured again. *Cost if wrong:* a menu of image actions on a long press of a pill.
7. **The Mac:** the pill is drawn as on the iPhone; the pointer is the text's I-beam (no hover effect: the web's
   `cursor: pointer` has no system counterpart on a text view's character); a click on the pill goes through the same
   text-item primary action. Whether Catalyst asks for it on a click is his hand check (Task 10); if it does not, the
   click places the caret beside the chip and the fallback is the spike's recogniser. No key opens a chip (the web's
   chip has `tabIndex={-1}`). *Cost if wrong:* a click that does not open the day on the Mac.
8. **The UI test run is split by named class lists, not by a count or a hash** (`--part a`, `--part b`, Task 2), each
   part starting all eleven servers (about twenty seconds) rather than only those its classes need: one way to start,
   no per-class server map to keep. *Cost if wrong:* twenty seconds a part.
9. **A new seeded world on 3751 (`chips`), read only** (Correction 11). *Alternative*: a line written by each test on
   3750 and put back (the spike's way). *Cost if wrong:* one more server and seed script to keep.

## Review Focus

The five input classes or failure modes §19 implies that the tasks' main tests would not otherwise exercise, the most
likely to bite a person first. Each is pinned by the named test, added to the task that owns the code.

1. **A tap on a pill that types, moves the caret or raises the keyboard instead of opening the day.** He is typing in
   one line and taps a pill in another; the text view could take the tap as a caret placement. Pinned by
   `testTappingAChipOpensItsDay` (Task 7: the caret in another line before, tomorrow's title and no keyboard after) and
   `a_chip_s_action_asks_for_its_day_and_moves_no_caret` (Task 7).
2. **His words or an action's day lost to a tap.** He taps a pill while composing pinyin, or while a row's action is out.
   The composition must be committed and saved before the day changes, and another day not opened while an action is
   out. Pinned by `a_tap_while_he_composes_keeps_his_words` and `a_chip_opens_nothing_while_an_action_is_out` (Task 7).
3. **Typing in a line of chips that draws pictures on every key.** Pinned by
   `typing_in_a_row_of_ten_chips_draws_no_image` (Task 5, M6).
4. **A pill that changes its row:** taller than the words, a rewrap when the pill is drawn, a short caret beside it, or a
   pill split across lines. Pinned by `a_pill_keeps_its_row_s_height_and_the_caret_s` at the default and largest sizes
   and `a_pill_moves_to_the_next_line_whole` (Task 5).
5. **A label that lies after midnight:** `Tomorrow` still on a chip that is now today's, the row being composed in
   included. Pinned by `a_new_day_relabels_tomorrow_s_chip` and
   `a_chip_in_the_row_being_composed_is_relabelled_when_it_ends` (Task 4).

---

## Tasks

### Task 1: The web: `chipLabel`, `pickerLabel`, `relativeDay` lifted into `date-labels.ts`; `dates/chip-labels.json`

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints): the tests are seen to fail in Step 1 and committed with the code.

**Files:**
- Create: `src/components/date-labels.ts` (the three functions, bodies moved character for character from
  `src/components/event-rows.tsx:119-136`; imports `addDays`, `fromIso` from `./dates` and `LocalDate` from
  `../domain/types`)
- Modify: `src/components/event-rows.tsx` (the three bodies removed; `import { chipLabel } from './date-labels'` for
  `DateChip`; `export { chipLabel, pickerLabel, relativeDay } from './date-labels'`, so `page-editor.tsx:82` and
  `property-editors.tsx:23` import as before), `scripts/export-core-fixtures.ts` (a block after `dates/tags.json`, about
  line 600, importing from `../src/components/date-labels.ts` and `mentionText` from `../src/domain/date-chip.ts`, and
  one README line)
- Create: `tests/date-labels.test.ts`
- Create (generated): `fixtures/core/dates/chip-labels.json`; regenerated: `fixtures/core/README.md`
- Create (Swift, test only): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/DateLabelCaseCountTests.swift`
  (`the_chip_label_cases_are_twenty_two`), and in `Fixtures.swift` `chipLabelCases()` (`cases("dates/chip-labels.json")`)

**Interfaces:**

```ts
// src/components/date-labels.ts
export function pickerLabel(date: LocalDate, yearOf: LocalDate): string
export function relativeDay(date: LocalDate, today: LocalDate): string
export function chipLabel(date: LocalDate, time: string | null, today: LocalDate, pageDate: LocalDate | null): string
```

**The cases** (`dates/chip-labels.json`): `{ name, date, time, today, pageDate, chipLabel, pickerLabel, relativeDay,
mentionText }`, with `chipLabel(date, time, today, pageDate)`, `pickerLabel(date, pageDate ?? today)` (as the `@` list
calls it), `relativeDay(date, today)`, `mentionText({ date, time }, pageDate)`. `today` is the script's `TODAY`
(`2026-11-26`, a Thursday) and `pageDate` today's unless the name says. Twenty-two, the script asserting each
`chipLabel` against its literal and the count:

| name | date | time | today / pageDate | chipLabel |
|---|---|---|---|---|
| `today` | 2026-11-26 | null | | `Today` |
| `today-at-half-past-nine` | 2026-11-26 | 09:30 | | `Today · 9:30 AM` |
| `tomorrow-at-three` | 2026-11-27 | 15:00 | | `Tomorrow · 3 PM` |
| `yesterday` (no relative word on a chip) | 2026-11-25 | null | | `Wed, Nov 25` |
| `two-days-on` | 2026-11-28 | null | | `Sat, Nov 28` |
| `eight-days-ago` | 2026-11-18 | null | | `Wed, Nov 18` |
| `nine-o-clock` | 2026-11-28 | 09:00 | | `Sat, Nov 28 · 9 AM` |
| `noon` | 2026-11-28 | 12:00 | | `Sat, Nov 28 · 12 PM` |
| `a-quarter-past-midnight` | 2026-11-28 | 00:15 | | `Sat, Nov 28 · 12:15 AM` |
| `a-minute-to-midnight` | 2026-11-28 | 23:59 | | `Sat, Nov 28 · 11:59 PM` |
| `half-past-noon` | 2026-11-28 | 12:30 | | `Sat, Nov 28 · 12:30 PM` |
| `an-empty-time` | 2026-11-28 | `""` | | `Sat, Nov 28` |
| `next-year-on-this-year-s-page` | 2027-01-05 | null | | `Tue, Jan 5, 2027` |
| `next-year-on-next-year-s-page` | 2027-01-05 | null | page 2027-01-04 | `Tue, Jan 5` |
| `this-year-on-last-year-s-page` | 2026-12-01 | null | page 2025-12-31 | `Tue, Dec 1, 2026` |
| `a-page-with-no-date-this-year` | 2026-12-01 | null | page null | `Tue, Dec 1` |
| `a-page-with-no-date-next-year` | 2027-02-03 | 18:00 | page null | `Wed, Feb 3, 2027 · 6 PM` |
| `tomorrow-across-the-year` | 2027-01-01 | null | today and page 2026-12-31 | `Tomorrow` |
| `today-on-a-past-page` | 2026-11-26 | null | page 2026-11-20 | `Today` |
| `a-leap-day` | 2028-02-29 | null | | `Tue, Feb 29, 2028` |
| `a-month-on` | 2026-12-26 | null | | `Sat, Dec 26` (`relativeDay` `in 30 days`) |
| `across-a-clock-change` | 2027-03-17 | null | today and page 2027-03-10 | `Wed, Mar 17` (`relativeDay` `in 7 days`) |

The script also asserts: `relativeDay` of `yesterday` is `Yesterday`, of `eight-days-ago` `8 days ago`, of
`tomorrow-at-three` `Tomorrow`; `pickerLabel` of `next-year-on-this-year-s-page` is `Tue, Jan 5, 2027` and of
`tomorrow-across-the-year` `Fri, Jan 1, 2027`; `mentionText` of `a-page-with-no-date-this-year` is `@Dec 1, 2026` (no
page date: the year always).

- [ ] **Step 1:** `tests/date-labels.test.ts`: `chipLabel` (today, tomorrow with a time, yesterday with no relative
  word, the year off the page's and off today's on a page with no date, noon and midnight, an empty time),
  `pickerLabel` (with and without the year), `relativeDay` (`Today`, `Tomorrow`, `Yesterday`, `in 3 days`,
  `2 days ago`). `npm test`: fails (the module does not exist).
- [ ] **Step 2:** The module; `event-rows.tsx` imports and re-exports it. `npm test`, `npm run typecheck`. Expected:
  `# fail 0`, every existing test unchanged (counts quoted before and after).
- [ ] **Step 3:** The fixture block. `npm run fixtures`, both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only `?? fixtures/core/dates/chip-labels.json` and
  ` M fixtures/core/README.md`.
- [ ] **Step 4:** The Core's count test, then the Core's `swift test`. Expected: passed, N one more than before.
- [ ] **Step 5: Look**: on port 3761 at 390 wide: a day page with a chip on tomorrow reads `Tomorrow · 3 PM` in its
  pill, and the property editor's date list reads as before. Reported in the pull request.
- [ ] **Step 6: Commit** `feat(native): the words of a date chip as pure functions, with their shared cases`.

**Order:** first; its own pull request, merged before Task 3 starts.

### Task 2: The UI test run in two named parts (exempt)

**Exempt** (Global Constraints): a script. What stands for the red: the part check, seen to fail once with a class left
out of both lists by hand (not committed).

**Files:**
- Modify: `native/scripts/ui-test.sh` (the header's usage; `--part a|b` and `--list-parts`; the two class lists; the
  check; the part's classes passed as `-only-testing:DaythreadUITests/<Class>` arguments before any extra arguments)
- Modify: `native/README.md` (the run's paragraph at `:236-245` and the command list at `:47-54`: the parts, their
  watchdogs, "the whole run" as defined in Global Constraints)

**Interfaces** (the script's own):

```sh
native/scripts/ui-test.sh --list-parts      # prints "a: <classes>" and "b: <classes>", checks, starts nothing
native/scripts/ui-test.sh --part a [xcodebuild arguments]
native/scripts/ui-test.sh --part b [xcodebuild arguments]
```

**Rules:**
- The two lists are literal lines near the top of the script (`part_a="…"`, `part_b="…"`). **The check**, run first in
  every mode (`--serve` and a run with no part included): the classes are read from `native/UITests/*.swift` as every
  `final class <Name>: XCTestCase` whose name ends in `UITests`; the script exits 1, naming the class, when one is in
  neither list, in both, or a listed class is not found. So a new class cannot be left out of "the whole run".
- A part starts every server and seed as now (Ruling 8) and runs `xcodebuild test` with only that part's classes; a run
  with no `--part` is unchanged (every target, the app's unit tests included).
- **The first split** (Step 1 balances it): `a` = `DraftUITests MorningUITests CalendarUITests DayUITests TickUITests
  SignInUITests`; `b` = `LinesUITests LinesSeedUITests TasksUITests RepeatBlockerUITests RowUITests
  DayRowSheetsUITests WritingUITests` (Task 7 adds `ChipsUITests` to `b`, and the check makes it).

- [ ] **Step 1: Balance.** Read each class's time from the newest whole run's result bundle the controller names (an
  `.xcresult` under a checkout's `native/DerivedData/Logs/Test/`; `xcrun xcresulttool get test-results tests --path …`;
  no simulator). Move classes between the lists so the two parts' times differ by at most ten minutes, each under 40
  minutes. With no bundle, keep the first split; Task 9 balances from its own run. The per-class times go under
  "Decisions made while building, Task 2".
- [ ] **Step 2:** The script. `sh -n native/scripts/ui-test.sh` (no output); `--list-parts` prints both lists; the check
  seen to fail once with `TickUITests` removed from `a` (not committed), naming it.
- [ ] **Step 3:** One real part, the one Step 1 found shorter (inside the lock, watchdog 50): `** TEST SUCCEEDED **`;
  its class and test counts quoted; afterwards `lsof -nP -iTCP:3741-3751 -sTCP:LISTEN` prints nothing. The other part's
  first run is Task 9's.
- [ ] **Step 4: Commit** `feat(native): the UI test run in two named parts`.

### Task 3: Core: `DateLabels`, and `DateMention` public

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/DateLabels.swift`
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/DateMention.swift` (the struct, `eventId`, `date`,
  `time`, `init?(_:)` and `text(pageDate:)` public; nothing else changes)
- Create (tests): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/DateLabelCaseTests.swift`

**Interfaces:**

Consumes: `DayWords.longLabel(_:)` (`Thu, Nov 20`), `LocalDate.days(to:)`, `LocalDate.year`,
`DateMention.twelveHour(_:)` (`DateMention.swift:46-52`).

```swift
/// The web's words of a date chip (`src/components/date-labels.ts`): `en-US`, the Gregorian calendar, no device locale.
public enum DateLabels {
  /// `chipLabel`: `Today`, `Tomorrow`, else `Thu, Nov 20` with `, 2027` when the year is not `pageDate`'s (with no
  /// page date, not `today`'s); then ` · 3 PM` / ` · 9:30 AM` when `time` (`HH:mm`) is given. Nil or empty: no time.
  public static func chipLabel(date: LocalDate, time: String?, today: LocalDate, pageDate: LocalDate?) -> String
  /// `pickerLabel`: `Thu, Nov 20`, with `, 2027` when the year is not `yearOf`'s.
  public static func pickerLabel(_ date: LocalDate, yearOf: LocalDate) -> String
  /// `relativeDay`: `Today`, `Tomorrow`, `Yesterday`, `in 3 days`, `2 days ago`.
  public static func relativeDay(_ date: LocalDate, today: LocalDate) -> String
}
```

**Rules:** the time's words are `DateMention.twelveHour`'s clock then ` AM` or ` PM` (the chip's own spelling, not
`timeLabel`'s `3pm`). A `time` that is not `HH:mm` reads as none (the editor passes only `DateMention.time`, which is
validated; the web's arithmetic on a malformed time is not ported, and no case holds one).

**Tests** (Swift Testing; `@Test(arguments:)` over the file):
- `every_chip_label_case_reads_as_the_web`: `chipLabel(date:time:today:pageDate:)` equals `chipLabel` (time `""` read
  as nil). Count 22.
- `every_picker_label_case_reads_as_the_web`: `pickerLabel(date, yearOf: pageDate ?? today)` equals `pickerLabel`.
- `every_relative_day_case_reads_as_the_web`.
- `every_mention_text_case_reads_as_the_web`: `DateMention(<a dateMention item with eventId "e", date, time>)!
  .text(pageDate:)` equals `mentionText` (the copy's words, unchanged, Correction 6).
- `a_mention_made_from_json_reads_its_fields`: `DateMention(item)` from outside the module: `eventId`, `date`, `time`
  (`"25:00"` reads nil).

- [ ] **Step 1:** The tests. `swift test`: fails to compile. **Commit** `test(native): a date chip's words, by the
  web's cases (red)`.
- [ ] **Step 2:** The code. `swift test`: passed, N as before plus this task's (quoted). **Commit** `feat(native):
  DateLabels reads a chip's day as the web does`.

### Task 4: Editor: each chip's face in the words, read against today; the spoken words; the shown path marks chips

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/InlineAttributedText.swift` (Foundation half:
  `ChipFace`, `InlineDateChip`, `make`'s `today:`, the JSON path marking chips, `spoken(_:)`)
- Modify: `DocumentViewController.swift` (each of its five `make` calls, `:787`, `:788`, `:2034`, `:2049`, `:2055`,
  passes `today: today`)
- Modify: `Cells/BlockCell.swift` (`line.words = InlineAttributedText.spoken(words)` in `setWords`, `wordsWereTyped` and
  `redrawWords`), `Cells/TodoBlockCell.swift` (`wordsDidChange`'s circle label from `spoken(words)`)
- Create (tests): `Tests/DaythreadEditorTests/ChipFaceTests.swift` (pure), `ChipRelabelTests.swift`
  (`extension OnScreen`)
- Modify (tests): `EditingTests.swift` (`a_chip_on_a_shown_page_is_drawn_as_1a_drew_it`, `:853-873`, becomes
  `a_chip_on_a_shown_page_is_one_attachment`: it pinned the behaviour this task changes)

**Interfaces:**

Consumes: Task 3's `DateLabels.chipLabel`, `DateLabels.pickerLabel`, `DateMention`.

```swift
/// A date chip as it is drawn (D81): its day, the pill's words, and the name of VoiceOver's action that opens the day.
struct ChipFace: Hashable, Sendable {
  let date: LocalDate
  /// `chipLabel(date, time, today, pageDate)`: what the pill shows and VoiceOver reads.
  let label: String
  /// `pickerLabel(date, yearOf: pageDate ?? today)`: the name of the line's custom action (Ruling 2).
  let dayName: String
}

/// On a token's run that is a date chip, its face; set only when the words are made with a today.
enum InlineDateChip: AttributedStringKey {
  typealias Value = ChipFace
  static let name = "daythread.dateChip"
}

public enum InlineAttributedText {
  /// As before, and a `dateMention` that `DateMention` reads becomes one token run (`InlineToken`, numbered in the
  /// line's order, its characters `InlineText`'s stored words as before), with its face when `today` is given.
  public static func make(
    _ content: JSONValue?, pageDate: LocalDate?, today: LocalDate? = nil, in workspace: Workspace) -> AttributedString
  /// As before; a token that `DateMention` reads gets its face when `today` is given.
  static func make(
    _ content: InlineContent, pageDate: LocalDate?, today: LocalDate? = nil, in workspace: Workspace) -> AttributedString
  /// What VoiceOver reads (Correction 5): the characters, each run with a face read as its label. With no face in the
  /// words, `String(words.characters)`.
  static func spoken(_ words: AttributedString) -> String
}
```

**Rules:** the stored words of every chip stay the run's characters (D96), so the page, copy and every caret offset
are unchanged. A malformed chip (no event id, an impossible date) gets no face, on either path, and is drawn as now. A
page reference and any other token get no face. With no `today` nothing gets a face (Ruling 4). A chip inside a link
is marked as one outside it is.

**Tests** (`ChipFaceTests`, pure, `swift test`; `make` with `pageDate: 2026-11-26`, `today: 2026-11-26` unless said):
- `a_chip_carries_its_face_when_made_with_a_today`: `[run "Call "], chip(2026-11-27, "15:00")` on the edited path: the
  token run's `InlineDateChip` is `ChipFace(date: 2026-11-27, label: "Tomorrow · 3 PM", dayName: "Fri, Nov 27")`; its
  characters `@Nov 27 3pm`.
- `without_a_today_a_chip_has_no_face`; `a_page_reference_has_no_face`; `a_malformed_chip_has_no_face` (no event id).
- `the_shown_path_marks_a_chip_as_one_token`: the JSON path, two chips: two runs with `InlineToken` 0 and 1, each its
  face, characters as `InlineText.plain` reads them.
- `on_a_page_with_no_date_the_year_is_today_s`: `pageDate: nil`, chip on 2027-01-05: label `Tue, Jan 5, 2027`,
  `dayName` `Tue, Jan 5, 2027`.
- `spoken_words_read_each_chip_as_its_label`: `"Call Tomorrow · 3 PM"`; with no today, `"Call @Nov 27 3pm"`; words with
  no chip read as their characters.

**Tests** (`ChipRelabelTests`, on screen; the list's `today` set):
- `a_new_day_relabels_tomorrow_s_chip` (Review Focus 5): today 2026-11-26; rows `a` (`Call ` + chip 2026-11-27 15:00),
  `b` plain. `line(a).accessibilityValue == "Call Tomorrow · 3 PM"`; `today = 2026-11-27`: `redrawnRows == ["a"]`, the
  value `Call Today · 3 PM`.
- `a_chip_in_the_row_being_composed_is_relabelled_when_it_ends` (Review Focus 5): caret in `a`, `setMarkedText("ni", …)`;
  `today = 2026-11-27`: `a`'s value still reads `Tomorrow`; `unmarkText()`: it reads `Today`, and `ni` is in the page.
- `a_chip_on_a_shown_page_is_one_attachment` (replaces the 1a test): `show(page:)` with `Meet ` + chip + ` ok`:
  `line.text == "Meet \u{FFFC} ok"`, one attachment, value `Meet Tomorrow · 3 PM ok`.
- `the_circle_reads_the_chip_as_its_label`: a to-do row `Call ` + chip: the circle's label `Complete Call Tomorrow · 3 PM`.
- `typing_beside_a_chip_keeps_its_face`: type `x` at the line's end: the page's content still holds the chip as read;
  the drawn words' face unchanged; value `Call Tomorrow · 3 PMx`.
- `without_a_today_a_chip_reads_as_its_stored_words`: `today` nil: value `Call @Nov 27 3pm`.

- [ ] **Step 1:** The tests. `swift test` fails to compile; the on-screen suite likewise. **Commit** `test(native): a
  chip's face, read against today (red)`.
- [ ] **Step 2:** The code. `swift test`; the editor command with `ChipRelabelTests`, then all of `DaythreadEditorTests`
  (counts before and after quoted); `-only-testing:DaythreadTests` (counts quoted: a test that read a chip's stored
  words as a line's value is named in the report). **Commit** `feat(native): a chip's face in a line's words, and
  VoiceOver reads it`.

### Task 5: Editor: the pill, its images kept, and a keystroke that draws none (D80, M5, M6)

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/TokenImages.swift` (UIKit-gated)
- Modify: `InlineAttributedText.swift` (UIKit half: `display` draws a face's run as a pill, sets
  `InlineTextStorage.chipDate`, and takes `drawsTokens:`), `InlineTextStorage.swift` (`chipDate`; `token(drawing:)` and
  `measure`'s blanks through `TokenImages`), `Cells/BlockCell.swift` (`typingAttributes(for:at:)` displays with
  `drawsTokens: false`)
- Create (tests): `Tests/DaythreadEditorTests/PillTests.swift`, `PillCostTests.swift` (`extension OnScreen`, on request)
- Modify: `docs/design/native-system.md` (a paragraph **The chip** after **The drop line** under "Views built because
  the system has none"; "Not decided yet"'s `How date chips and page references are drawn` becomes `How page references
  are drawn`)

**Interfaces:**

Consumes: Task 4's `ChipFace`, `InlineDateChip`.

```swift
/// The pictures a line's tokens are drawn with, kept by everything that changes them, so a configure or a keystroke
/// that draws the same pill draws no image (M6). Main actor. Kept up to 16 MB of pixels (width × height × scale² × 4);
/// emptied whole when a new image would pass that, and on a memory warning.
@MainActor
enum TokenImages {
  /// A date chip's pill (Ruling 3): `label` in `attributes` (the run's font, colour, strike), the `calendar` symbol on
  /// the leading side of `direction`, at most `maxWidth` wide, as tall as the words' line.
  static func pill(
    _ label: String, attributes: [NSAttributedString.Key: Any], maxWidth: CGFloat, traits: UITraitCollection
  ) -> UIImage
  /// Another token's picture of its words (as before 1f.3a), kept the same way.
  static func words(_ words: NSAttributedString, maxWidth: CGFloat, traits: UITraitCollection) -> UIImage
  /// A clear image of `size`, for `InlineTextStorage.measure`.
  static func blank(_ size: CGSize, traits: UITraitCollection) -> UIImage
  /// Images drawn since launch, of every kind (tests read it).
  private(set) static var drawn: Int
  /// Forgets every kept image (tests, and M5's cold draws).
  static func forgetAll()
}

extension InlineTextStorage {
  /// On a date chip's attachment character: its day's `value`, for the tap (Task 7).
  static let chipDate = NSAttributedString.Key("daythread.chipDate")
}

// InlineAttributedText.display gains `drawsTokens: Bool = true`: false gives each token its U+FFFC and its attributes
// but no attachment (what `typingAttributes(for:at:)` reads drops the attachment anyway).
```

**The key** of a kept image: its kind (pill, words, blank), the label or words, the font's name and point size, the
foreground colour resolved in the traits (RGBA), the strike, `maxWidth` (rounded to the pixel), the display scale, the
interface style, the contrast and the layout direction. **The pill's geometry** is Ruling 3's; its bounds are as
today's token's (`y` = the font's descender, `InlineTextStorage.swift:62`).

**Tests** (`PillTests`; a line `Call ` + chip on tomorrow at 15:00 unless said, today set, 390 wide):
- `a_chip_is_drawn_as_a_pill_of_its_label`: the attachment's image is `4 + symbol + 3 + label + 4` wide (the label
  measured in the line's font, within 1 pt), as tall as the line's font's line height (within 1 pt); its corner pixel
  clear; a pixel in its trailing padding equals `.tertiarySystemFill` resolved light (within 2 per channel over the
  row's background).
- `the_symbol_stands_on_the_leading_side`: some pixel in the band 4 to 16 pt from the leading edge differs from the fill;
  in a right-to-left line (`semanticContentAttribute = .forceRightToLeft` on the list) the band is at the right.
- `a_heading_s_pill_takes_the_heading_s_font`: the same chip in a Heading 2 row draws a taller image than in a body row.
- `a_finished_to_do_s_pill_takes_its_words_look`: a done to-do row and an open one with the same chip: different
  images (their pixels differ), the done one's words struck.
- `a_pill_keeps_its_row_s_height_and_the_caret_s` (Review Focus 4; `@Test(arguments: [.large,
  .accessibilityExtraExtraExtraLarge])`): rows `Call ` + chip and `Call word`: equal cell heights (within 0.5 pt); the
  caret's rect beside the pill (offset after it) as tall as the caret's at the end of `Call word`; laid out again,
  unchanged.
- `a_pill_moves_to_the_next_line_whole` (Review Focus 4): words that fill most of the first line, then a chip: the
  attachment character's line fragment is the second (`textLayoutManager`), and its image is the full pill (not cut).
- `a_pill_wider_than_its_line_is_cut_to_the_line`: at the largest size a chip on 2027-01-05 at 23:59: the image's width
  equals the line's width (floored); the existing `a_long_chip_fits_its_line_at_the_largest_text_size` still passes.
- `a_pill_copies_its_stored_words_not_its_label` (D96): `pasteboardWords` over the line is `Call @Nov 27 3pm`; the value
  reads `Call Tomorrow · 3 PM`; the attachment character's `chipDate` is `2026-11-27`.
- `typing_in_a_row_of_ten_chips_draws_no_image` (Review Focus 3, M6): a row of ten chips (`a ` + chip, ten times), caret
  at its end, drawn once; `TokenImages.drawn` read; `x` typed three times (`insertText`): `drawn` unchanged.
- `the_same_pill_twice_is_drawn_once`: two rows with the same chip: `drawn` grows by one pill (and its blank).
- `a_change_of_appearance_draws_the_pill_again`: the window's style to dark: the row redrawn, `drawn` grows, the image's
  fill pixel is the dark one.
- `the_kept_images_stay_under_their_limit`: pills at the largest size for 200 different days: the kept bytes never pass
  16 MB.

**M5** (`PillCostTests`, `.enabled(if: DAYTHREAD_FEEL_BUDGET == "1")`): `a_cold_pill_costs_under_a_millisecond_at_the_largest_size`:
`forgetAll()` then one `pill` of `Tomorrow · 3 PM` at AX5, 100 times, the median under 1 ms (`ContinuousClock`), the
default size's printed beside it; the measured image asserted to be the pill (its width).

- [ ] **Step 1:** The tests. The editor command fails to compile. **Commit** `test(native): a chip drawn as a pill,
  its images kept (red)`.
- [ ] **Step 2:** The code. `PillTests`, all `DaythreadEditorTests` (counts quoted), `swift test`, the Catalyst build;
  M5 on request (median under "Cost, measured"). **Look** (real screen, default and AX5, light and dark, a hosted render
  kept as a PNG of a row with a chip): described plainly; kept for Task 9. **Commit** `feat(native): a chip is drawn as
  the web's pill`. `native-system.md` gains **The chip**: the pill (Ruling 3), what it reads, cut at the line's width,
  copy keeps the stored words, VoiceOver reads the label.

### Task 6: The chips seed on port 3751 (exempt)

**Exempt** (Global Constraints): a seed and a test helper, no behaviour of the app. What stands for the red: the
seed's read-back, seen to fail once against a seed changed by hand (a chip's time), not committed.

**Files:**
- Modify: `native/scripts/ui-test.sh` (the header's server list, `chips_port=3751`, the port check, `start chips
  $chips_port DAYTHREAD_AUTH=off`, `wait_for $chips_port 200`, the seed block after the lines', its today checked
  against 3741's as the lines' is, `--serve`'s words, `TEST_RUNNER_DAYTHREAD_CHIPS_SERVER_URL`). **Port 3751 is added to
  every place the script enumerates 3741 to 3750**, and the verification's check becomes `lsof -nP -iTCP:3741-3751
  -sTCP:LISTEN` (prints nothing after a run).
- Create: `native/UITests/ChipsSeed.swift`: `chipsServer() throws -> SeededServer` (`DAYTHREAD_CHIPS_SERVER_URL`),
  `chipsPage` (`day:<DAYTHREAD_TODAY>`), and `pillPoint(of line: XCUIElement) -> XCUICoordinate` (24 points in from the
  line's leading edge, at the middle of its frame: the tapped lines are one line long at the default size and start
  with their pill)
- Modify: `native/README.md` (the servers' list: 3751)

**The seed** (the server's own commands and one `save-editor`, as the lines' seed: built from the stored page so the
template's headings and empty `Events` bullet keep the server's ids; an empty draft written by hand, as 3741's and
3750's; `add-task` for the to-do, planned today). Top-level blocks, in order; `+N` is days after today; ids literal:

```
TODO                     (heading, the template's)
  <chip +1 15:00> Call the plumber    (task, chips-plumber; eventId chips-plumber)
Events                   (heading, the template's), and its empty bullet
Good Stuffs              (heading, the template's)
Notes                    (heading, the template's)
  <chip +1 15:00> Call Sam            (bullet, chips-call; eventId chips-call)
  <chip -1, no time> Review the notes (bullet, chips-review; eventId chips-review)
  Standup <chip +0 09:30>             (bullet, chips-standup; eventId chips-standup)
  Trip <chip +400, no time>           (heading 2, chips-trip; eventId chips-trip: always another year)
  Pack the tent, the stove and the lantern before <chip +1 09:30> and leave early
                                      (bullet, chips-long; eventId chips-long: wraps at the default size)
```

`Standup`'s chip makes one events row under `Events` (today, 9:30). The script reads the page back and fails unless
its outline (words as `inlineText` reads them against the page's date, chips' `{ eventId, date, time }`, and the
top-level types) is exactly this, and writes its today for the comparison with 3741's.

- [ ] **Step 1:** The seed and the helper; `ui-test.sh --serve` until `ui-test: seeded the chips on 3751`. The read-back
  seen to fail once with a chip's time changed by hand (not committed), then to pass.
- [ ] **Step 2:** `sh -n native/scripts/ui-test.sh` (no output); `--list-parts` passes its check; the app's UI test
  target builds (`xcodebuild build-for-testing` with the app command, in the lock). **Commit** `feat(native): the
  chips seed on 3751`.

### Task 7: The tap and VoiceOver's action open a chip's day (`onDateTapped`), and its real-touch test

**Files:**
- Modify: `DocumentViewController.swift` (`onDateTapped`, `chipAction(in:at:)`, `dayAsked(_:)`; `LineInput`'s
  `textView(_:primaryActionFor:defaultAction:)`, `lineTextView(_:asksForDay:)`, and, only if Step 1 measures an image
  menu, `textView(_:menuConfigurationFor:defaultMenu:)`)
- Modify: `Cells/LineTextView.swift` (`LineTextViewDelegate.lineTextView(_:asksForDay:)`; `chipDays`; the
  `accessibilityCustomActions` override; `chipActionsMade`), `Cells/BlockCell.swift` (sets `line.chipDays` from the
  words in `setWords`, `wordsWereTyped`, `redrawWords`), `InlineAttributedText.swift` (`chipDays(_:)`)
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`document.onDateTapped` wired in
  `viewDidLoad` beside `onLineRequested`, `:401`; `dateTapped(_:)`)
- Modify: `native/scripts/ui-test.sh` (`ChipsUITests` added to part `b`)
- Create (tests): `Tests/DaythreadEditorTests/ChipTapTests.swift`; `native/Tests/ChipTapScreenTests.swift`;
  `native/UITests/ChipsUITests.swift` (`testTappingAChipOpensItsDay`)
- Modify: `docs/design/native-system.md` (**The chip**: a tap, VoiceOver's action, the Mac)

**Interfaces:**

Consumes: Task 4's `ChipFace`; Task 5's `InlineTextStorage.chipDate`; Task 6's `chipsServer()`, `pillPoint(of:)`.

```swift
// DocumentViewController
/// A chip's day asked for: a tap on its pill, or VoiceOver's action. The host opens it; the list does nothing else.
public var onDateTapped: ((LocalDate) -> Void)?
/// The action a tap on the text item at `range` of `line` runs: the chip's day asked for. Nil when the character there
/// is not a date chip. Makes the action only: the delegate is asked several times per tap (spike, item 11).
func chipAction(in line: LineTextView, at range: NSRange) -> UIAction?
/// Hands `date` to `onDateTapped`.
func dayAsked(_ date: LocalDate)

// LineTextViewDelegate
func lineTextView(_ line: LineTextView, asksForDay date: LocalDate)

// LineTextView
/// The days the line's chips name, in order, each once; set by the cell when they change (never on a keystroke that
/// changes none). Its VoiceOver actions are made from it.
var chipDays: [ChipFace] { didSet }
/// How many times the chip actions were made (tests read it).
private(set) var chipActionsMade: Int
// `accessibilityCustomActions`: get answers what was set (a to-do's row actions) followed by one action per chip day,
// named `dayName`, whose handler asks for that day and answers true; set stores as before.

// InlineAttributedText
/// The faces of the chips in `words`, in order, each day once.
static func chipDays(_ words: AttributedString) -> [ChipFace]

// DayViewController
/// A chip's day asked for from the page: another day opened as a blocker's line opens one (`openLine`), his
/// composition committed and the keyboard put away first. Nothing for the day shown (Ruling 1), while an action is out,
/// a sheet is coming or anything is presented (Ruling 5).
func dateTapped(_ day: LocalDate)
```

**Rules of `LineInput`:** `textView(_:primaryActionFor:defaultAction:)` answers `chipAction(in:at: textItem.range)`
when the item's content is `.textAttachment` and that is not nil; otherwise `defaultAction`, so a page reference's
token does what it does today. **`dateTapped`:** `guard !sheetComing, presentedViewController == nil, day != date,
!model.actionIsOut`; then `document.commitComposition()`, `view.endEditing(true)`, `open(day == model.today ? nil :
day)`.

- [ ] **Step 1: Measure first** (Ruling 6; an uncommitted probe UI test on 3751, the shots taken as 1f.1's Task 12 took
  them): a 1.0 s still press on `Call Sam`'s pill with the caret in `Review the notes`, and one with the caret in `Call
  Sam`'s line. Recorded: the row lifts / the edit menu / an image menu. If an image menu shows, the menu delegate call
  joins this task (answering nil for a date chip) and the press is measured again with it.

**Tests** (`ChipTapTests`, on screen; rows `a` (chip on 2026-11-27 15:00, then ` Call Sam`), `b` plain, `r` a to-do
`Pay ` + chips on 2026-11-27 and 2026-11-28 and 2026-11-27 again; today 2026-11-26; `asked` collects `onDateTapped`):
- `a_chip_s_action_asks_for_its_day_and_moves_no_caret` (Review Focus 1): caret in `b` at 1; `chipAction(in: a's line,
  at: NSRange(location: 0, length: 1))` run: `asked == [2026-11-27]`; `b` still holds the keyboard, its selection 1.
- `making_the_action_asks_for_nothing`: `chipAction` called three times and not run: `asked` empty.
- `a_page_reference_is_no_chip`: a `pageRef` token at 0: `chipAction` nil; plain words at 2: nil.
- `each_chip_day_is_one_voiceover_action_after_the_row_s_own`: row `r`'s custom action names are its row actions'
  titles in order, then `Fri, Nov 27`, `Sat, Nov 28`; running `Sat, Nov 28`'s handler: `asked == [2026-11-28]`, answers
  true.
- `a_keystroke_makes_no_new_chip_actions`: caret at `a`'s end; `chipActionsMade` read; `x` typed three times:
  unchanged; a chip deleted (Backspace after it): the actions made again, none left.
- `on_a_page_only_shown_voiceover_s_action_still_asks`: `show(page:)` with row `a`: its action asks for its day.

**Tests** (`ChipTapScreenTests`, the day screen on today 2026-11-26 with a page `Walk`, `<chip 2026-11-27 15:00> Call
Sam`, `<chip 2026-11-26 09:30> Standup`; the chip's action reached through the list, `document.chipAction(…)`, and run):
- `a_chip_opens_its_day`: the screen shows 2026-11-27 (`date`), its header `Tomorrow`, once `soon`; no keyboard.
- `a_chip_of_the_day_shown_opens_nothing` (Ruling 1): caret in `Walk`: the date stays today, the caret stays in `Walk`.
- `a_tap_while_he_composes_keeps_his_words` (Review Focus 2): `Walk` composing `今`: the chip run: a save in
  `server.sent` holds `Walk今`, then the screen shows 2026-11-27.
- `a_chip_opens_nothing_while_an_action_is_out` (Review Focus 2): a row action held out (its command unanswered): the
  chip run: the date stays today; the action answered, the date still today.
- `a_chip_opens_nothing_under_a_sheet`: the day picker presented: nothing.
- `today_s_chip_on_another_day_follows_today`: on 2026-11-25's page a chip on today: after the run `shownDate == nil`.
- `voiceover_s_action_opens_the_chip_s_day`: `Call Sam`'s line's action `Fri, Nov 27` run: the screen shows it.

**UI test** (`ChipsUITests`, on 3751; writes nothing): `testTappingAChipOpensItsDay`: launch; today's title shown and
`app.buttons[dayHeader(today, adding: 1)]` does NOT exist (asserted first); tap the end of `Review the notes`'s line;
the keyboard up (asserted); `Call Sam`'s line (value ending ` Call Sam`) brought on screen by its frame; tap at
`pillPoint(of:)`; within 10 s tomorrow's title shows, today's does not; `app.keyboards.count == 0`. Shown to bite with
`primaryActionFor` answering `defaultAction` (not committed): tomorrow never shows.

- [ ] **Step 2:** The tests. The editor and app commands fail to compile; the UI class fails (no tap yet). **Commit**
  `test(native): a tap on a chip opens its day (red)`.
- [ ] **Step 3:** The code. `ChipTapTests`, all `DaythreadEditorTests` (counts quoted), `swift test`,
  `ChipTapScreenTests`, `-only-testing:DaythreadTests` (counts quoted), the Catalyst build, `ui-test.sh
  -only-testing:DaythreadUITests/ChipsUITests`, `--list-parts`. **Commit** `feat(native): a chip's pill opens its day`.
  `native-system.md`'s **The chip** gains its tap, its VoiceOver action and the Mac (Ruling 7).

### Task 8: The cost: M5, M6, M1 turn about (exempt)

**Exempt** (measurements): each new bar shown to fail once with its limit turned to 0.001 ms (not committed).

**Files:** `Tests/DaythreadEditorTests/PillCostTests.swift` (on request); nothing else.

- **M5:** Task 5's test run again here, alone in the lock: the AX5 median under 1 ms, the default's printed.
- **M6:** Task 5's count test, quoted (0 images per keystroke), with the figure main draws for the same row (twenty
  images for three keystrokes in a ten-chip row is the expectation from Correction 4; measured on main with the same
  test patched in, not committed).
- **M1, turn about** (Global Constraints' procedure): main at Task 1's merge (it holds 1f.1's chip-line test) in a
  detached worktree, the head; the three typing tests; nine pairs over three sittings at least. Per test: the mean of
  head minus main, its standard error, the signs, every median beside its bar. **Expected:** the chip line's mean below
  zero (the two images per chip per keystroke are gone), the other two within noise. A miss by the rule stops the plan;
  the suspects are `make`'s faces (two per chip per keystroke) and the spoken words' walk.

- [ ] **Step 1:** The bars shown to bite; M5 and the M6 figures; the turn about. Every number under "Cost, measured".
- [ ] **Step 2: Commit** `test(native): the cost of chips drawn`.

### Task 9: On the simulator against 3751 and 3750: the looks, the whole run in its parts, the record (exempt)

**Exempt** (Global Constraints): green at once; each test seen to fail once against the rule it pins made dead (not
committed), recorded.

**Files:** `native/UITests/ChipsUITests.swift` (one test and the looks), `tests/evidence/native-phase-1f3a/`
(screenshots), `docs/plan/native-parity.md` (`:67`, the date chip's row: built as pills, 1f.3a; made in 1f.3b),
`docs/design/native-phase-1.md` (§19.6, §19.9, §19.11, §19.13: an "As built (1f.3a)" note beside each sentence a
Correction overrules, naming it; no original sentence rewritten), `native/README.md` (the parts' measured times),
`native/scripts/ui-test.sh` (the parts rebalanced, if Step 3 says so).

**UI test:** `testTheChipsReadAsTheirLabels`: on 3751, the lines' values read, by `Words` from `DAYTHREAD_TODAY`:
`Tomorrow · 3 PM Call Sam`, `<Words.longLabel(today, adding: -1)> Review the notes`, `Standup Today · 9:30 AM`, the to-do's
circle `Complete Tomorrow · 3 PM Call the plumber`. Shown to bite with `spoken` answering the characters.

**Looks** (on request, `TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1`; real screen, iPhone 17, default and largest size, light
and dark; iPad not shown; each screenshot described plainly): on 3751, `Notes`' lines (pills at a line's start and end,
`Trip`'s heading pill with its year, the long line's pill on the line it wraps to, whole); the to-do row's pill; the
caret beside `Standup`'s pill (tap at the line's end) at its height; at the largest size a pill cut with `…` and none
split across lines. On 3750, `LinesSeedUITests`' own screenshots of `Standup` and `Dentist` at the default and largest
size (the 1f.1 report, Correction 10). Put back: `content_size large`, `appearance light`, inside the lock.

- [ ] **Step 1:** The UI test, shown to bite; `ChipsUITests` alone.
- [ ] **Step 2:** The looks; screenshots under `tests/evidence/native-phase-1f3a/` (seeded data only).
- [ ] **Step 3:** The whole run (Global Constraints): the app's unit tests, `--part a`, `--part b`, each its own taking of
  the lock and watchdog; each one's time and counts. If the parts differ by more than ten minutes, the lists are
  rebalanced (one commit) and the moved classes run again in their new part.
- [ ] **Step 4:** The docs. **Commit** `docs(native): slice 1f.3a seen on the simulator`; `Status` updated.

### Task 10: On his data

Rulings a person would notice, each his to overrule:
- **Correction 5**: VoiceOver reads a chip as its pill's words, not `@Nov 20 3pm`.
- **Ruling 1**: a tap on `Today`'s pill on today's page does nothing.
- **Ruling 2**: VoiceOver's way to a chip's day is a custom action named by the date.
- **Ruling 3**: the pill's look (its words in the line's ink, the symbol secondary, the fill tertiary, no vertical
  padding).
- **Correction 1**: on a row only shown (none in phase 1) a tap on a pill does not open its day.

Hand checks, each one line:
- On his iPhone: tap a chip on yesterday's page; tap one while typing in another line; a chip at the largest size.
- VoiceOver: a chip line read aloud; the actions rotor on it; a to-do with a chip on tomorrow (two different actions,
  `Tomorrow` and the date).
- A long press on a pill in a line without the caret (the row lifts) and in the caret's line.
- On the Mac: a chip drawn; a click on it (Ruling 7); the pointer over it.
- On an iPad: the same tap, and a trackpad's click.
- Midnight: a page left open across it reads `Today` where it read `Tomorrow`.

## Order and independence

- **Task 1** first, alone, its own pull request; merged before Task 3. No simulator (`npm`, the Core's `swift test`,
  about 5 minutes).
- **Task 2** may start at once, beside Task 1, from main after slice 1f.1's merge (it touches only the script and the
  README); merged into this slice's branch. The simulator: one part (about 35 minutes, watchdog 50).
- **Task 3** on main after Task 1's merge (the controller gives the commit). No simulator (`swift test`).
- **Task 4** on Task 3's `feat` commit. The simulator: the editor suites (about 15 minutes) and the app's unit tests
  (about 15).
- **Task 5** on Task 4's `feat` commit. The simulator: the editor suites (15 minutes), M5 (5), the Catalyst build (10).
- **Task 6** beside Tasks 3 to 5, on Task 2's commit (both change `ui-test.sh`). The simulator: the build-for-testing
  (5 minutes).
- **Task 7** on the merge of 5 and 6 (a commit id). The simulator: the editor suites (15), the app's unit tests (15), the
  Catalyst build (10), the probe (10) and one `ChipsUITests` run (10).
- **Task 8** after 7: three sittings, each one taking of the lock with nothing else running (about 90 minutes in all).
- **Task 9** after 8: the class and the looks (about 40 minutes) and the whole run in its three runs (about 75 minutes);
  never across 00:00 to 01:00.
- **Task 10** is his, after the pull request merges.
- **Beside slice 1f.2** (§19.2): 1f.2 adds the list host to `DocumentViewController.swift` and key routing to
  `LineTextView.swift`; this slice adds a delegate call and the custom actions there. Whichever lands second merges by
  hand.

## Not in 1f.3a, one line each

- Making a chip: `@`, the date list, `DateReading`, `insertToken` (1f.3b).
- A tap on a pill in a row only shown (Correction 1).
- Pills on Tasks and Calendar rows (D95).
- Page references drawn as pills (phase 2, D68).
- Changing a chip's date by tapping it (b27 §5: the web has none).
- A key that opens a chip (the web's chip takes no focus).
- The web's copy with the year (Correction 6).

## Cost, measured

### Task 5, M5 and M6

- **M5** (`PillCostTests`, alone in the lock, load average about 4.5): a cold pill of `Tomorrow · 3 PM`, the median of
  100: AX5 0.7238 ms and 0.7448 ms in two runs (bar 1 ms); the default size 0.1568 ms and 0.1601 ms. The measured image
  is the pill (its width Ruling 3's within 1 point). After fix round 1 (the pill's height to the pixel below): AX5
  0.7475 ms, default 0.1521 ms (load average about 5.7).
- **M6** (`typing_in_a_row_of_ten_chips_draws_no_image`): three keystrokes in a row of ten chips draw 0 images. With
  the probe drawing tokens and nothing kept (a mutation, not committed), the same three keystrokes drew 60 (10 pills and
  10 blanks a keystroke, what main draws).

### Task 8, M5, M6, M1 turn about

- **M5** (`PillCostTests`, alone in the lock, head `b7bd4f4c`): a cold pill of `Tomorrow · 3 PM`, the median of 100:
  in the logs' order, run 1 AX5 0.7297 ms and the default size 0.1565 ms, run 2 AX5 0.7366 ms and the default size
  0.1571 ms (bar 1 ms at AX5; load average about 23 and 21: owner's apps, no other build). The measured image is the
  pill (its width within 1 point). **Shown to bite:** with the bar turned to 0.001 ms (not committed) the test failed,
  `Expectation failed: largest.median < 0.001` (AX5 0.7393 ms that run); put back, the diff empty.
- **M6** (`typing_in_a_row_of_ten_chips_draws_no_image`, head): three keystrokes in a row of ten chips draw **0**
  images (passed, `TokenImages.drawn` unchanged). **Main (`5341c457`) measured with the same test patched in** (not
  committed anywhere): a counter at main's two image renders on a keystroke's path (`InlineTextStorage.token`'s
  renderer and `measure`'s blank, what `TokenImages.drawn` counts on the head), the head's test copied with its chip
  helper: **60 images for three keystrokes, 20 a keystroke** (`[20, 20, 20]`: ten tokens in `setTypingAttributes`'
  probe and ten blanks in `measure`), Correction 4's two images per chip per keystroke. The brief's "twenty for three
  keystrokes" was twenty for one.
- **M1, turn about** (head `b7bd4f4c` against main `5341c457`, a detached worktree with its own derived data; each
  built once, `build-for-testing`, then `test-without-building` with `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`; the three
  tests in one run per side; each sitting one taking of the lock, no other `xcodebuild` at any run's start; the order
  head first in sittings 1 and 3, main first in 2 and 4, alternating within, so a pair is runs 1-2, 3-4, 5-6; ten
  minutes or more between sittings). Every run passed; none restarted; no watchdog. Medians in ms per keystroke to the
  list laid out, load average (1 minute) at the run's start:

  | sitting | run | side | load | 300 (bar 10.56) | 10 (bar 4.0065) | chip line (no bar) |
  |---|---|---|---|---|---|---|
  | 1 | 1 | head | 10.19 | 8.393 | 3.749 | 8.621 |
  | 1 | 2 | main | 6.52 | 8.423 | 3.812 | 8.898 |
  | 1 | 3 | main | 7.48 | 8.141 | 3.565 | 8.719 |
  | 1 | 4 | head | 5.46 | 8.146 | 3.577 | 8.356 |
  | 1 | 5 | head | 5.43 | 8.037 | 3.687 | 8.439 |
  | 1 | 6 | main | 5.37 | 8.470 | 3.577 | 8.723 |
  | 2 | 1 | main | 4.25 | 8.062 | 3.419 | 8.124 |
  | 2 | 2 | head | 5.32 | 8.039 | 3.567 | 8.114 |
  | 2 | 3 | head | 7.56 | 8.011 | 3.495 | 8.088 |
  | 2 | 4 | main | 5.16 | 8.184 | 3.489 | 9.184 |
  | 2 | 5 | main | 9.70 | 8.176 | 3.534 | 8.386 |
  | 2 | 6 | head | 5.96 | 8.292 | 3.563 | 8.461 |
  | 3 | 1 | head | 4.02 | 7.922 | 3.559 | 8.422 |
  | 3 | 2 | main | 5.49 | 7.970 | 3.475 | 8.282 |
  | 3 | 3 | main | 4.46 | 8.004 | 3.470 | 8.210 |
  | 3 | 4 | head | 5.06 | 8.055 | 3.504 | 8.147 |
  | 3 | 5 | head | 4.16 | 8.006 | 3.492 | 8.123 |
  | 3 | 6 | main | 4.21 | 7.954 | 3.542 | 8.309 |
  | 4 | 1 | main | 4.43 | 7.830 | 3.370 | 8.082 |
  | 4 | 2 | head | 6.39 | 7.962 | 3.427 | 8.591 |
  | 4 | 3 | head | 5.58 | 8.352 | 3.586 | 8.326 |
  | 4 | 4 | main | 5.63 | 8.018 | 3.657 | 8.255 |
  | 4 | 5 | main | 4.58 | 8.081 | 3.465 | 8.336 |
  | 4 | 6 | head | 4.53 | 8.077 | 3.489 | 8.202 |

  Head minus main, twelve pairs in four sittings (the first nine, three sittings, in brackets):
  - **300 lines:** mean -0.002 ms, standard error 0.053, signs 6 + / 6 - (nine: -0.054, SE 0.055, 4 + / 5 -).
  - **10 lines:** mean +0.027 ms, standard error 0.019, signs 9 + / 3 - (nine: +0.034, SE 0.023, 7 + / 2 -).
  - **The chip line:** mean -0.135 ms, standard error 0.111, signs 4 + / 8 - (nine: -0.229, SE 0.123, 2 + / 7 -).

  **No miss:** no test's mean is over 0.1 ms. Every median is under its bar (the highest head medians 8.393 and
  3.749 ms, both in sitting 1's first run, load 10).
## Decisions made while building

### Task 1

### Task 2

- **The balance** (seconds per class from the newest whole run, made on this slice's base: CalendarUITests 215,
  DayUITests 55, DraftUITests 446, LinesSeedUITests 117, LinesUITests 317, MorningUITests 230, RepeatBlockerUITests 504,
  RowUITests 225, SignInUITests 7, TasksUITests 408, TickUITests 31, WritingUITests 242, DayRowSheetsUITests about 200,
  its last 3 tests after the runner's restart read 85). The brief's first split was about 16 minutes against 34. Now
  `a` = DraftUITests 446, RepeatBlockerUITests 504, TasksUITests 408, WritingUITests 242, DayUITests 55, TickUITests 31,
  SignInUITests 7 = 1693 s (28 min); `b` = CalendarUITests 215, MorningUITests 230, LinesUITests 317, LinesSeedUITests
  117, RowUITests 225, DayRowSheetsUITests 200 = 1304 s (22 min). The difference is 389 s (under ten minutes) and each
  part is far under 40 minutes; `ChipsUITests` (Task 7) joins `b`, the lighter part.
- **Part `b` measured** (this task's one real part run, 08:42 to 09:11, 29.5 minutes with the build; 64 tests, 7 skipped,
  0 failures, 1691.7 s of tests): `DayRowSheetsUITests` alone took 598.6 s, not 200 (its `test_day_row_sheets_looks`
  takes 436 s when it runs undisturbed; the morning's figure was of a run that restarted), so `b` is about 1692 s
  against the 1693 s counted for `a`: the two parts come out even, and `ChipsUITests` will make `b` the longer by its
  own time. Task 9's run balances again if the gap passes ten minutes.
- **The check** reads every `XCTestCase` subclass under `native/UITests/*.swift`, whatever its name ends in and
  whatever follows `XCTestCase` (`LinesUITests` and `DayRowSheetsUITests` also adopt a protocol); protocols and helpers
  that are not such a subclass are not classes of the run. It exits 1 naming a class in neither or both lists, or a
  listed name that is no such class.
- **The controller's ruling, `onScreen` hardened** (`RepeatsSeed.swift`): in the morning's whole run
  `DayRowSheetsUITests.test_mount_the_mirror_is_words` failed at `RepeatsSeed.swift:74` with XCUITest's own "Failed to
  determine hittability of "Mount the mirror" TextView: Activation point invalid and no suggested hit points based on
  element frame", the row lying half under the tab bar. `onScreen(_:in:)` asked `isHittable` before comparing the frame
  with the bars; it now compares the frame first and asks only for an element wholly between the bars (the same result
  for every element that was on screen before). The same order is applied in the two other helpers that already held
  both a frame comparison and `isHittable` (`RowUITests.reveal`, and the `drag(until:)` condition in
  `MorningUITests`); `waitUntilHittable` (`RepeatsSeed.swift`) and `scrollToTheTop` (`Launch.swift`) have no frame
  comparison and are unchanged.

### Task 3

### Task 4

- **The shown path marks only chips that `DateMention` reads.** A malformed chip on a shown line stays words among words
  (its words are empty, as before); a page reference there stays its title among the words. On the edited path every
  token is still a token, a malformed chip a blank one with no face.
- **Two existing pure tests pinned the shown path's merged runs** and now see the chip as a run of its own
  (`InlineAttributedTextTests.aDateMentionInsideABoldRunIsBold`: `a@Oct 22` bold becomes `a` and `@Oct 22`, both bold;
  `aPageRefInsideABoldRunAndALinkTakesTheirAttributes`: `@Oct 22Reading list` linked becomes `@Oct 22` and
  `Reading list`, both linked). What each pins (the bold, the link) is unchanged; the run boundary is Correction 1's
  "the JSON path marks a chip as a token".
- **The circle reads `line.words`** (set just before `wordsDidChange` on every path) rather than walking the runs a
  second time, so a keystroke walks a line's runs once for the spoken words.
- **The composing case relabels through `typed`, not a reconfigure.** When the composition ends, `typed` makes the
  line's words with the new today, so `wordsWereTyped` gives the line its new spoken words; the redraw that follows
  (`drawStaleFacts`) then finds `drawn` already equal and reconfigures nothing. `wordsWereTyped` also sets
  `shown?.words`, so `applyWords` will not redraw: Task 5's pill must compare the faces there (as its chips' days
  compare for the actions) or the pill keeps `Tomorrow` until the next draw.
- `a_chip_on_a_shown_page_is_one_attachment` stays in `EditingTests` (the file the brief names), in place of the 1a
  test.

### Task 5

- **A kept image's key holds its drawn size in pixels, not `maxWidth`.** The size is `min(the pill's natural width,
  maxWidth)` rounded up to the pixel, so a row configured once before its line has a width (no limit) and again after
  (the line's width) draws its pill once when it fits. Everything else is the brief's key, plus the underline (a page
  reference inside a link is drawn underlined). A blank's key is its size in pixels and the scale only.
- **The pill's height is the font's `ascender - descender` to the pixel below** (the words' line, as the text view
  lays it out without the font's leading), its bounds' `y` the descender, so the attachment never reaches above the
  line's ascender. (Fix round 1: unrounded, the renderer's image was a fraction taller, its pixels rounded up, and the
  attachment took the image's size.)
- **Fix round 1: a line holding only a pill is a point taller than a wrapped line of words at AX5.** Measured at 390
  points, AX5: `Call ` + pill wraps to `Call ` / pill, 156.33 points (156.67 before the pixel rounding); `Call someone
  soon` wraps to two lines, 155.33. TextKit gives a line holding only the attachment the attachment's height (63.0;
  63.33 before), while a later line of words takes the font's negative leading (-1.25: 62.0) and a first line does not
  (63.25). No one pill height matches both, so the gap is held by
  `a_row_its_pill_wraps_is_as_tall_as_two_lines_of_words` (at most 1 point) with the half-point claim as a known issue,
  for the controller to rule.
- **Fix round 1: a finished to-do's pill is struck once, in its label only (Ruling 3, the controller's reading).** The
  attachment character carries no strike (`display` clears it once the attachment is drawn), so the text view draws no
  line across the symbol and the fill; the image strikes its label. Typing after a chip that ends the line reads the
  words undrawn in `applyWords`, so it stays struck; the probe (`drawsTokens: false`) already was.
  `typing_after_a_finished_to_do_s_chip_is_struck` passed before the fix: the caret put at the end runs the probe.
- **The symbol's direction is the cell's, not the traits'.** Measured on the simulator: with the list's
  `semanticContentAttribute = .forceRightToLeft`, the list and the cell are right to left, but the text view laid over
  the cell and every trait collection stay left to right. `LineBlockCell` draws with its traits' `layoutDirection` set
  from its own `effectiveUserInterfaceLayoutDirection` (as the grip is placed), and `Shown` gains the direction and the
  contrast, so a change of either draws the line again.
- **The relabel after a composition (Task 4's obligation).** `LineBlockCell` keeps its words' faces; in
  `wordsWereTyped`, when the new faces are as many but differ, it leaves `Shown` stale and asks for a configuration
  update, so `applyWords` draws the pills again with the caret kept. A chip typed or deleted changes the count and draws
  nothing (the text view already shows it). Pinned by
  `ChipRelabelTests.the_pill_of_the_row_being_composed_takes_its_new_label_when_it_ends`, which failed with the compare
  turned off (not committed).
- **`InlineAttributedText.reading` gives the spoken words and the chips' faces from one walk of the runs** (fix round
  1; `spoken` reads through it), and reads a chip once whatever its runs (runs of one `InlineToken` side by side), so a
  later attribute that splits a chip's run cannot speak its label twice. A keystroke walks its line's runs once there.
- **The M6 count bites through the cache, not the probe alone.** With the probe drawing tokens again
  (`drawsTokens: true`) the typing test still passed: the probe's pills come from the cache. With the probe drawing and
  the cache keeping nothing, three keystrokes in the row of ten chips drew 60 images (10 probe pills and 10 blanks a
  keystroke, Correction 4's figure for main). Both mutations were put back, not committed.
- **`a_pill_keeps_its_row_s_height_and_the_caret_s` runs at the largest size in a window 1100 points wide**, so both
  rows are one line (at 390, `Call ` and the pill wrap to two lines while `Call word` is one, a difference of wrapping
  that `a_pill_moves_to_the_next_line_whole` covers).
- **`the_symbol_stands_on_the_leading_side` also asserts the band holds no ink of the words** (its darkest channel
  above 90 in light, the trailing band's below 60), since "differs from the fill" alone is true of the label too.
- **The look was a hosted render, not the real screen.** The editor package's tests run with no host app: nothing they
  show reaches the simulator's screen (a `simctl io screenshot` during the run showed the home screen). The real
  screen with a pill comes with Task 6's seed (Task 9's looks).
- `EditingTests.a_chip_on_a_shown_page_is_one_attachment` checks the shown line's font against `display(...)` again
  (Task 4's review).

### Task 6

### Task 7

- **Step 1, measured (Ruling 6), on 3751 with an uncommitted probe test (1.0 s still press at `pillPoint` of `Call
  Sam`, shots every 0.2 s through the hold and a second after the lift).** Before this task's code, with the caret in
  `Review the notes` and with it in `Call Sam`'s own line, the same: **an image's context menu**, `Copy Image` and `Save
  to Camera Roll`, over the pill lifted in a platter, the page dimmed, the keyboard gone while it shows, staying after
  the lift. Neither the row's lift (1f.1) nor the edit menu. So the menu delegate joined the task:
  `textView(_:menuConfigurationFor:defaultMenu:)` answers nil for a date chip (a character `chipAction` reads), the
  default menu with its default preview for any other text item (a page reference's token). **Measured again with it:**
  no menu of any kind, no row lift, no day opened (tomorrow's title absent). Caret elsewhere: during the hold a copy of
  the pill is drawn lifted a few points above it, and the caret goes into `Call Sam`'s line; after the lift the caret is
  at that line's end, the keyboard up. Caret in its line: during the hold the caret moves to the line's start (before
  the pill), after the lift it is at the end again, the keyboard up. Ruling 6's expectation (the row lifts in a line
  without the caret) does not hold on this OS either way: a press on a pill is the text view's, as a press on its
  words; for the controller to rule. Shots: `step1-*.png` and `step1-again-*.png` in the task's scratch folder.
- **The pill's own drag, measured (the coordinator's ask after review)**: that lifted copy was UITextView's drag of the
  attachment. Pressed 1.0 s and dragged (120 points down, 150 right, caret elsewhere or in its line), the pill alone
  followed the finger (no row, no drop line) and every drop cancelled (it flew back; the server's page unchanged). A
  press on `Call Sam`'s words dragged down lifted and moved the row as 1f.1 built it, written without `Done`. Shots
  `drag-*.png`.
- **Fix 1: a pill starts no drag of its own** (the controller's ruling on the review's Important finding: a drop of it
  would go through UITextView's drop path, past what pasting cleans). `LineTextView` is its own `textDragDelegate`;
  `dragItems(at:suggested:selected:)` answers no items when the request is not his selection and its range holds a date
  chip's character, the system's suggestion otherwise (a page reference's token, words, his selection with its chip).
  The decision is on the line, not the list's controller: it reads only the line's own text, as `chipDays` does, and
  needs no screen. **Measured with it** (uncommitted probe, shots `fix1-*.png`): caret in `Review the notes`, a 1.0 s
  press on the pill then 120 points down: the row lifts as from its words (keyboard down, drop line), drops below
  `Standup`, and the page is written without `Done`. Caret in `Call Sam`'s line, the same: no lift and no drag; during
  the hold the caret moves to the line's start, the keyboard stays, nothing written. A still 1.0 s press, caret
  elsewhere: the row lifts during the hold; let go, the caret is at the start of `Call Sam`'s line (before the pill), the
  keyboard up, nothing written, no menu. A still press, caret in its line: let go, **the day opens** (tomorrow's page,
  the keyboard down), the text item's primary action answering the long press as a tap once no drag takes it; for the
  controller to rule (left as measured). `testPressingAPillMovesItsLine` added on that measurement. Its red commit put
  the caret in `Review the notes` first, as measured; green with the delegate it still failed, the row lifted but
  dropped back where it was: the keyboard going down as the row lifts moves the list under a drag already aimed (the
  recording shows the drop line above `Review the notes`). The test now presses with no caret and no keyboard (asserted),
  which is the 1f.1 case of a line without the caret; it passed, and **bit** with `dragItems` answering the suggestion
  for a chip too (not committed, the diff byte for byte as before): `Call Sam stands after Review the notes` failed, the
  pill dragged alone and flew back.
- **The chips seed is now put back** (`ChipsSeed.swift`): `ChipsSeed.changedBy`, the mark page `chips-seed-changed`,
  `stopIfTheChipsSeedChanged` and `restoreTheChipsSeedWhenDone`, the throwing forms, as `LinesSeed`'s for the lines
  server (a fourth copy of that restore, beside the lines, repeats and calendar seeds; one shared over a server and a
  mark is a follow-up, not this task's). `testTappingAChipOpensItsDay` reads only its own lines by their words and moves
  nothing, so the class's order does not matter; a restore that does not land stops both.
- **`chipDays` is made from `reading`'s faces, not from the words** (`InlineAttributedText.chipDays(_ faces:)`, not the
  brief's `chipDays(_ words:)`): the cell already walks a line's runs once per keystroke for its spoken words and faces
  (Task 5), and the days are those faces each day once. `wordsWereTyped` makes the days only when the faces changed, and
  the line is given them only when they differ, so a keystroke beside a chip makes no action
  (`a_keystroke_makes_no_new_chip_actions`).
- **`accessibilityCustomActions` answers the row's actions alone (nil for none) when the line names no day**, so
  `RowActionsTests`' "no actions" reads are unchanged.
- **The seeded day under `Events`** (first real run): one events row, `9:30 AM, Standup, in Notes` (70 points), from
  `Standup`'s chip on today, between the heading and the template's empty bullet. Other chips are on other days and make
  no row. `Call Sam`'s line stands at y 642 at launch (frame 57, 642, 329 by 20.3) and is on screen with the keyboard up
  after the tap in `Review the notes`; the row does not change where its pill is across the line (24 points in).
- **The real-touch test, shown to bite** (not committed; the working tree's diff byte for byte as before it afterwards):
  with `primaryActionFor` answering `defaultAction` for a chip too, `testTappingAChipOpensItsDay` failed at `tomorrow's
  title` (no day opened in 10 s) after its assertions before the tap held.
- **A caret beside a chip (Task 5's parked minor):** the tap places no caret (the action runs, the caret stays where it
  was: `a_chip_s_action_asks_for_its_day_and_moves_no_caret`, and on the real screen the keyboard goes with the day).
  A long press puts the caret in the pill's line (above; after fix 1 at its start, before the pill), not directly
  after a chip ending a finished to-do's line; that case was not looked at, and nothing was changed for it.
- **The UI test's red run set `ChipTapScreenTests.swift` aside** (moved out, then back, not committed): `ui-test.sh`
  builds the app's unit tests too, which named what did not exist yet, so the UI class could not fail for its own reason
  otherwise. It failed at `tomorrow's title` after its first two assertions held.

### Task 8

- **`PillCostTests.swift` needed no change**: M5 ran as Task 5 left it; its bite was a change put back.
- **The chip line's mean is below zero but within noise** (-0.135 ms against twice its standard error, 0.221). What it
  saves, measured by count: the typed line holds ONE chip (`typingWorkspace(…, chipped: true)`, read from the test), so
  main draws 2 images a keystroke there (M6's 20 a keystroke is for ten chips), each a small one. What the head adds
  (read from the code, Tasks 4, 5 and 7's entries, not timed apart): `make`'s faces in `typed` and
  `setTypingAttributes`, one walk of the line's runs in `wordsWereTyped` for the spoken words and the faces, and one
  compare of the faces. The two come out about even on one chip; no time was taken per part.
- **The 10-line mean is above zero in 9 of 12 pairs** (+0.027 ms, 1.4 standard errors): under the rule's 0.1 ms, so
  not a miss; if it is real it is the walk and the faces' compare added to a line with no chip (a check of its runs),
  read from the code, not measured apart.
- **Turn about by `test-without-building`**: each side built once (`build-for-testing`), so no run carried a build;
  the three tests ran in one process per side, in xcodebuild's own order (the chip line first).
- **A fourth sitting** was run so that each side went first in two sittings; the nine-pair figures of the first three
  are given beside the twelve.
### Task 9

- **`testTheChipsReadAsTheirLabels`** (`ChipsUITests`, 3751) reads, by `Words` from `DAYTHREAD_TODAY`, the lines
  `Tomorrow · 3 PM Call Sam`, `<yesterday> Review the notes` and `Standup Today · 9:30 AM`, and the to-do's circle
  `Complete Tomorrow · 3 PM Call the plumber`. Yesterday's words are `Words.nextDayLabel(today, adding: -1)`, not the
  brief's `longLabel`: the two are the same but on January 1, when `chipLabel` adds the year and `nextDayLabel` does
  too. `ChipsUITests` alone passed (7 tests, 4 skipped: the looks, on request; 68.5 s). **Shown to bite** (not
  committed; the diff empty afterwards): with `InlineAttributedText.reading` speaking a chip's characters in place of
  its label, the test failed at its first line, `XCTAssertTrue failed - a line reads "Tomorrow · 3 PM Call Sam"`.
- **The looks are on-request tests** (`TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1`): `testLooksAt{TheDefault,TheLargest}Size
  In{Light,Dark}`, one launch each, the screen shot (`XCUIScreen.main`) with the to-do's row, `Notes`' lines, `Trip`,
  the long line, and the caret beside `Standup`'s pill three times (it blinks). Text size by the app's launch
  argument, appearance by `XCUIDevice`, put back to light in a teardown block; nothing typed, so nothing written. The
  shots were copied out of the result bundle (`-resultBundlePath`, `xcrun xcresulttool export attachments`).
- **At the largest size a tap at the end of `Standup`'s line lands on its pill** (first looks run: `the keyboard is up,
  largest-light` failed, as did dark): the pill, wrapped to a line of its own and cut with `…`, fills that line to its
  end, and a tap on today's pill does nothing (Ruling 1). Not a defect; the look now taps after `Standup` on the first
  line (the caret before the pill) and then presses the right arrow (the caret after it, at the line's end). The rerun
  passed. In the first run SpringBoard crashed once in the simulator (a crash log at 12:47:04 among the attachments,
  during the failing largest-dark look); the rerun showed none.
- **Measured from the shots (pixels, 3 to a point).** Default size: `Standup`'s pill is 20.0 points tall (rows 1612 to
  1671), the caret after it 22.0 points (rows 1608 to 1673), the same rows and height as the caret at the end of a
  plain line at the same place on 3750 (`tests/evidence/native-phase-1f1/full-line-grip-default-light.png`, rows 1608 to
  1673). AX5: the pill 63.0 points (rows 843 to 1031), the caret after it 64.33 (840 to 1032), the caret before it,
  after `Standup` on the line above, 64.67 (651 to 844). So the caret is the line's, about a point taller than the pill
  at both sizes, as beside words. Dark: the pill's fill reads rgb 37, 37, 41 on the page's black at both sizes, its
  label white, the symbol grey.
- **Seen on the real screen** (iPhone 17, default and largest size, light and dark; iPad not shown, one simulator), in
  `tests/evidence/native-phase-1f3a/`:
  - `page-default-light.png`, `page-default-dark.png`: the whole seeded page at the default size: the to-do's
    `Tomorrow · 3 PM` pill before `Call the plumber`; pills at a line's start (`Call Sam`, `Review the notes`, the
    latter `Wed, Dec 9`) and end (`Standup Today · 9:30 AM`); `Trip`'s heading pill at the heading's size with its
    year (`Fri, Jan 14, 2028`); the long line's `Tomorrow · 9:30 AM` pill whole on the line it wraps to.
  - `caret-after-standup-pill-default-light.png`: the caret right after `Standup`'s pill, the keyboard up.
  - `todo-largest-light.png`: AX5, the to-do's pill wraps nowhere: it fills the first line, cut `Tomorro…`, the words
    below it.
  - `todo-largest-dark.png` (the fix wave, B4: the largest-dark look as committed, 14:55): AX5 dark, the same row: the
    pill on its dark grey fill fills the first line beside the circle, the grey symbol then `Tomorro…` in white, `Call
    the plumber` on two lines below it.
  - `notes-largest-light.png`, `notes-largest-dark.png`: AX5, each pill cut with `…` to the line's width, the symbol
    kept (`Wed, D…`, `Today ·…`, `Fri, Jan 14…`), none split across lines; `Standup`'s pill on a line of its own.
  - `trip-and-long-largest-light.png`, `trip-and-long-largest-dark.png`: AX5, `Trip`'s heading pill cut, and the long
    line's pill on a line of its own between `before` and `and leave`, cut `Tomorr…`, the lines evenly spaced.
  - `caret-before-standup-pill-largest-light.png`, `caret-after-standup-pill-largest-light.png`: AX5, the caret after
    `Standup` (before the pill) and after the pill, each the line's height.
  - `lines-seed-standup-dentist-default-light.png`, `lines-seed-standup-dentist-largest-light.png`: 3750,
    `LinesSeedUITests`' own shot of the page's bottom: `Standup` and `Dentist` now carry pills (`Today · 9:30 AM`,
    `Today · 3 PM`), cut to `Today ·…` on lines of their own at AX5 (the 1f.1 report's cut token, Correction 10).
- **The 1-point row at AX5** (Task 5's known issue): in `trip-and-long-largest-light.png` the line holding only the
  long line's pill sits among lines of words with no gap a person can see; a point in a 63-point line is not visible.
- **The whole run, three runs** (this branch's tree with the test above, each its own taking of the lock and watchdog,
  no other build of mine beside them; each log names only this worktree; no runner restart; free disk 22 GB or more
  before each (22, 25, 23); the unit tests built into `native/DerivedData`, the derived data `ui-test.sh` uses, not
  `native/DerivedData/app`, so that a second full build did not take the disk near 20 GB):

  | Run | Wall | Tests | Failures | Skipped | Known issues |
  |---|---|---|---|---|---|
  | App unit tests (watchdog 30) | 766 s (12.8 min) | 913 Swift Testing in 65 suites, 39 XCTest | 0 | 6 (XCTest, on request) | 1 (`SoonTests`, by design) |
  | `--part a` (watchdog 50) | 1738 s (29.0 min); tests 1678.1 s | 69 | 0 | 1 (`DraftUITests` landscape: the simulator did not turn) | 0 |
  | `--part b` (watchdog 50) | 1805 s (30.1 min); tests 1746.9 s | 71 | 0 | 11 (the chips' and the lines' looks, on request; two landscape tests) | 0 |

  Summed: 1,092 tests, no failure. Per class (s): `a` Draft 434, RepeatBlocker 504, Tasks 405, Writing 241, Day 56,
  Tick 31, SignIn 7; `b` DayRowSheets 594, Lines 311, Morning 228, Row 223, Calendar 210, LinesSeed 114, Chips 66. The
  parts differ by 69 s of tests (67 s of wall), under ten minutes: **not rebalanced**. `DraftSuggestionTests`' timing
  test passed. The simulator's appearance read light at the end (part `b`'s last screenshot, 14:06).

### Task 10

### The fix wave

**What the whole-branch review found** (opus, on `d7cf87fe`): no Critical; one Important (A1) and three Minors (A2 to
A4) in the code, and a list of corrections to the record (B1 to B10). The controller ruled all of them fixed in one
wave, and triaged the task reviews' deferred list into "Carried to later slices" below.

- **A1 (Important). His selection holding a token carries its stored words.** `LineTextView.dragItems(at:suggested:
  selected:)`: a selected range holding any token (an attachment character with `tokenWords`: a date chip, a page
  reference) gives one `UIDragItem` whose provider holds `pasteboardWords(in:)` as plain text, what copy carries; a
  selection of words keeps the system's items; a drag begun on a chip outside a selection still carries nothing (Task
  7's fix 1). Tests (`ChipTapTests`): `a_dragged_selection_holding_a_chip_carries_its_stored_words` (red: `Expectation
  failed: items[0] !== offered[0]`, the system's item returned; green: one item reading `@Nov 27 3pm Call`),
  `a_dragged_selection_holding_a_page_reference_carries_its_stored_words` (red the same way; its range was one
  character short in the red commit, read `Untitled an`, and is corrected in the fix commit),
  `a_dragged_selection_of_words_carries_what_the_system_suggests` and
  `a_drag_begun_on_a_chip_outside_a_selection_still_carries_nothing` (green before and after: they pin what stays), and
  `a_pill_starts_no_drag_of_its_own`'s last expectation turned to the new rule (red: `selectionCarried.count == 1 &&
  selectionCarried != suggestion`).
- **A1, measured on the simulator (3751, `chips-call`), before and after the change, by an uncommitted probe test.**
  The caret put at the end of `Call Sam`'s line, then the left arrow four times and Shift-left six times: the pill and
  ` Call` selected (seen, handles at both ends). Before: (1) a 1.0 s press on the pill dragged to the line's end and held
  0.7 s; (2) a 1.5 s press on the selected ` Call` dragged the same way. After the change: (2) again, then a word
  selected by a double tap (`Sam`) pressed 1.5 s and dragged to the line's start. **In every case no drag lifted**: the
  press moved or extended the selection (to `Sam`, or to the whole line) and the edit menu came up (Cut, Copy, AutoFill,
  Look Up); the line read `Tomorrow · 3 PM Call Sam` after, and the server's `chips-call` was the seed's byte for byte
  (`dateMention` 15:00, then ` Call Sam`), before and after. So the loss the review read from the code was **not
  reproducible by XCUITest**, and a drop of the new item inside its line was not measured: no real-touch test is added
  (step 3), and the case goes to his hand checks (a selection holding a pill, dragged within its line and to another:
  the words and `@…` must stay). Each probe's page was put back by the class's restore; nothing of it is committed.
- **A2 (Minor). A relabel is drawn whatever the count of chips.** `LineBlockCell.wordsWereTyped`: the pills are drawn
  again when a face now in the line was not among the faces before (the faces compared, not their count). Test
  (`ChipRelabelTests.a_relabel_is_drawn_when_the_composition_also_removed_a_chip`: two chips, the second selected and
  replaced by a composition, the day turned while composing, the composition ended): red `Expectation failed:
  relabelled`, `the pill is 157.0 wide, Today's 126.07…` (the line's value and faces already `Today`); green.
- **A3 (Minor). No VoiceOver action for the shown day's chip.** The knowledge lives in the face: `ChipFace.isPageDay`
  (`mention.date == pageDate`, false with no page date), set where the face is made, and
  `InlineAttributedText.chipDays` leaves such faces out. Why there: the face is already made against the page's date
  (its `dayName` reads it), so no new path carries the page date to the cell, a keystroke compares nothing more, and the
  day screen always draws the page of the day it shows (`DayContent.content(for: date)`), so the page's date is the
  `date` that `dateTapped` compares: the two cannot disagree. The silent true while an action is out (Ruling 5) is
  unchanged. Tests: `ChipTapTests.a_chip_of_the_page_s_day_gives_no_voiceover_action` (a to-do on today's page with
  chips Friday, today, Saturday: red, the list held `Thu, Nov 26`; green: the row's own, then `Fri, Nov 27`,
  `Sat, Nov 28`; `Standup`'s line lists none), `on_a_page_with_no_date_today_s_chip_keeps_its_action` (green before and
  after), and `ChipTapScreenTests.every_listed_chip_action_opens_another_day` (red: `Standup`'s line listed
  `Thu, Nov 26`, which activated `Timed out waiting`, `Thu, Nov 26 on  Standup's line opened another day` failed;
  green: only `Fri, Nov 27` listed on today's page, and it opens tomorrow).
- **A4 (Minor).** `native/scripts/ui-test.sh`: three comment lines at the class check say what it sees (top-level
  `native/UITests/*.swift` files, a class declared on one line as a direct `XCTestCase` subclass). No behaviour change.
- **The record (B1 to B9).** `docs/design/native-phase-1.md`: "As built (1f.3a)" notes beside D85 (Correction 5), D95
  (Corrections 2 and 1) and D96 (Correction 6, and 5 for VoiceOver), and beside §19.16's items 5 and 6; §19.9's note
  reads M5 0.72 to 0.75 ms and "no mean increase over 0.1 ms (the head slower); the chip line's mean is -0.135 ms, the
  head faster"; Correction 12 cited once, in one note at §19's head, for every moved reference (the tap note no longer
  carries its own); a blank line before §19.6's **Dynamic Type.**; §19.6's notes and `docs/design/native-system.md`'s
  **The chip** say what A1 and A3 do. This plan: Task 9's free disk "22 GB or more before each (22, 25, 23)", Task 8's
  M5 runs in the logs' order. The evidence: `todo-largest-dark.png` (Task 9's entry).
- **Runs on the wave's head** (each its own taking of the lock and watchdog; free disk 20 to 24 GB before each; every
  log names only this worktree; no runner restart): the editor's `swift test` (43 tests in 6 suites), Core's (590 in
  75) and Sync's (279 in 23), all passed; the editor on the simulator, `-only-testing:DaythreadEditorTests` (508 tests in
  35 suites, 1 known issue, Task 5's AX5 point) passed; the app's unit tests, all (914 Swift Testing tests in 65 suites,
  1 known issue by design, and 39 XCTest, 6 skipped, 13.0 minutes) passed; `ChipsUITests` alone (7 tests, 4 skipped:
  the looks, on request; 70.5 s) passed; the largest-dark look passed; the Mac Catalyst build succeeded. **M6**
  (`typing_in_a_row_of_ten_chips_draws_no_image`) still draws 0 images; **M5** alone in the lock (load about 5.9): AX5
  0.7536 ms, the default size 0.1585 ms, under the bar and beside Tasks 5 and 8's figures. Neither moved, so M1 was not
  measured turn about again. The whole run (three runs) is the controller's.

**Carried to later slices**
  - 1f.3b: `tests/date-labels.test.ts` lacks `pickerLabel` across years and the 23:59 / 12:30 boundaries (the shared cases assert them).
  - 1f.3b: the mention test does not cover a mention with no time or an empty event id.
  - 1f.3b: `a_chip_opens_its_day` checks the heading's value and the header's accessibility label, not the drawn title; `a_tap_while_he_composes_keeps_his_words` does not prove the save came before the day changed; `sheetComing` alone is untested.
  - 1f.3b: undo of a chip's deletion does not bring the chip back (a re-inserted attachment character is cleaned); the line's undo is 1f.3b's (D97).
  - 1f.2: the keyboard-up case of a row's move from a pill is covered by measurement only; `heldForLift` has no sheet check (1f.1's); the four per-seed restore helpers (lines, repeats, calendar, chips) fold into one.
  - 1f.2: `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it` failed once on CI (moved 2.33 pt against 1; it reads the position after a fixed `settled`): wait on `soon { abs(after - before) <= 1 }` when the list is next touched.
  - When the script is next touched: `--part a -only-testing:…` widens the run (a README line); `DraftUITests.swift:400` and `:1167` take Task 2's ordering if either flakes; `testPressingAPillMovesItsLine`'s first "moved" check is weak.
  - No action (recorded): `--list-parts` only as the first argument; the cache key's `underlined`; a runtime change of `semanticContentAttribute` alone; a cache hit measures the label and `keptBytes` undercounts after a purge; the typing attributes after a chip ending a finished to-do's line; the label's sub-pixel rect; `dayName` on a page with no date; `DateMention` read twice per `make`; the 10-line typing mean's lean (+0.027 ms, under the rule; a fast path for a line with no chip exists in `reading` and was not taken).
  - Not this slice's (on main before it, seen in review): Writing Tools, Share, Translate and Look Up on a selection holding a token see the attachment character; the Bold Text setting is not part of what redraws a row; a chip inside a link is underlined across its pill; servers are left running when a watchdog kills the script; at the default size the system's list content view centres a wrapped row's bullet on the row.
