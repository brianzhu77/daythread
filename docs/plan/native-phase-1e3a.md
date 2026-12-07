# Native app, phase 1e.3a (the account reset from the tab bar, and `Repeat…`): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An account change resets the Tasks screen and the Calendar at once, whichever tab is shown. From any Tasks
row he can set, change or turn off its repeat with the web's choices, order and words: `Repeat…` in the row's menu (its
third group, `⋯`, the context menu, the swipe's `More`, VoiceOver's custom actions) and the repeat mark, now a button,
open the repeat editor, which sends each change as `set-todo-repeat`, waits for it, holds its form until a reading shows
the answer, and says it in the Tasks notice with `Undo`.

**Architecture:** The web makes both parts' functions pure and writes both parts' shared cases (Task 1, its own pull
request). The tab bar calls each screen's `accountShown(_:)` from its own update (Task 2). The Core reads a repeat
record whole (`TodoRepeat`), ports the schedule, and holds the editor's rules (`RepeatEditor`) and the command
(`Command.setTodoRepeat`) (Task 3); `TaskLists` gains the row's `repeatLabel` and `menu(of:)` with its third group
(Task 4). `AppModel.change` lifts `plan`'s generic step and answers the published number (Task 5). The Tasks reading
carries a sheet's reading, and `OffMainReader` hands its `ReadAt` (Task 6). The editor (Task 7) is presented by the
screen; Task 8 opens it from the menu's four ways in and from the mark. Task 9 sees it on the simulator against a
seeded server of its own (3749) and records it; Task 10 is his.

**Tech Stack:** As 1e.2: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest. SwiftUI for the editor's form
(`RepeatEditorView`, a `Form` inside a `UIHostingController`, `native-app.md` §4) and the Tasks row (as now). TypeScript
only in Task 1's files and Task 9's seed.

**Spec:** `docs/design/native-phase-1.md` §17 (17.1 to 17.17; D36 to D51 and the rulings R1 to R7, delegated by the user
to the controller and standing as designed and revised), with §15 (slice 1e.1) and §16 (slice 1e.2) behind it.
`docs/plan/native-phase-1e1.md`'s and `native-phase-1e2.md`'s Global Constraints, Corrections, "Cost, measured" and
"Decisions made while building" bind here too. This plan holds 1e.3a only (§17.12's first list); where a task makes
something 1e.3b extends it gives it the shape §17 gives it for both. Where any of these disagrees with the code, the code
wins, and this plan says so under Corrections.

**Branch:** this plan was written on `claude/native-1e3a-plan`, cut from `457dfea6` (main after slice 1e.2, `cb9b35ba`,
plus the design of slice 1e.3 as revised). The slice is built on a branch cut from main once this plan is merged.

**Status (2026-12-07):** Tasks 1 to 9 built; Task 9 saw `Repeat…` and the editor on the simulator against 3749 and
recorded it (its screenshots in `tests/evidence/native-phase-1e3a/`). Task 10, his checks on his data, is open.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. **Exempt here, each named with its reason and
  what stands in for the red:** Task 1 (the web: its files are the expectations later tasks fail against; it holds no
  red commit; its one Swift edit is a test pin that would otherwise fail on the new case); Task 3's fold of the index's
  trash-stamp copies (code moved, answers unchanged: its pin is green at once, and the existing `TodoIndex*Tests` and
  `DaysTests` with their counts before and after stand for the red; every other test of Task 3 is red first); Task 6's
  proof that the reader's change leaves the Tasks list and the Calendar as they were (the suites named there, their
  sources byte for byte and their counts before and after; the reader's new tests ARE red first, since they name an
  argument that does not exist); Task 7's first step (a check on the simulator, recorded; nothing committed but its
  record); Task 10 (his checks); and within Task 9 the looks (screenshots a person looks at, recorded) and the UI tests
  (green at once, since Tasks 1 to 8 built what they read: each is seen to fail once against the rule it pins turned the
  other way, a change not committed, as 1e.2's Task 9). **A red commit that does not compile is the accepted form of red
  in the Swift packages here.**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what
  does not exist yet; its `feat(native): …` follows before anything else is built on the branch. A task whose tests
  cannot fail first is NAMED in the plan as exempt, with the reason and what stands in for the red.**
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load. The editor's
  sends name the to-do's own page (`sourcePageId`), so a to-do typed in a stored draft is saved before the server is
  asked about it (§17.9); nothing of the save path changes.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names are
  the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never imports
  UIKit. **`TodoRepeat`, `RepeatSchedule` and `RepeatEditor` hold strings, dates, ids and numbers only: nothing of UIKit
  or SwiftUI**, as `TaskLists`.
- The server stays the authority. **The only change under `src/` is Task 1's**, and it changes nothing the web shows.
  Task 9's seed is a script in `native/scripts/ui-test.sh` that talks to a local server.
- **Nothing predicted is stored as the server's** (D36): every repeat change is sent and waited for, not through the
  outbox; the form shows the server's rule from the next reading (R1). The changed control shows its new value while the
  change is out; nothing else of the form is drawn ahead.
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under. The editor is made under the owner shown, and every one of its controls checks that owner before it
  sends (1e.2's prompt).
- **One action at a time, for the whole app (§15.6, D8)**: a repeat change goes through `model.beginAction`; while any
  action is out the editor's controls are held.
- **Nothing on a keystroke's path, and nothing per row or per day when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first; a new reading goes through `TodoIndex`, built once per state, off the main actor.
  The main actor never compares workspaces** (1e.1's ruling): an ask is keyed by `ReadAt` (two `Int` values and an
  `[Int]`), today, the screen's `Asked` and the owner. The editor's value at the tap is two index lookups and one
  schedule walk over the shown reading's index (§17.5).
- **`DayGuests.place` parses the shown page at most once per state, and not at all when there is nothing to place.** No
  task here touches it.
- **In the editor every lookup of a row's cell goes through `shownCell(at:)` (or `cell(for:)`).** No task here touches
  the day page's editor.
- **A jump a third of the way down is made without animation; anything new that moves the day list's offset goes
  through `setContentOffset(clamped:)`.** No task here moves it.
- **The Tasks screen works its lists (and now a sheet's reading) out off the main actor, only while it is on screen.**
  A sheet presented over it (a popover, or a popover adapted to a sheet) does not take it off its window
  (`viewDidDisappear` is not called), so readings go on while the editor is up.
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
  named after a helper function the same test or its fixtures call, however it is made (`item`, `look`, `menu`,
  `value`, `editor`, `rule`, `fields`, `notice` are fixtures' or types' names in this slice). **It also refuses a
  detached task that takes a value bound by a loop's tuple pattern (`for (name, value) in … { Task.detached { use(value)
  } }`): bind through a function's parameter.**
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
- **NEW (this slice): a hosted test cannot see a tab switch, a presentation or an appearance inside a synchronous
  `layoutIfNeeded`.** It waits turn by turn (`soon`) for the screen's own flag (`reader.inWindow`, `accountResets`,
  `presentedViewController`, the editor's `phase`), forces nothing (no `updatePropertiesIfNeeded()` on the tab bar, no
  `layoutIfNeeded()` inside the wait where the thing waited for is UIKit's to do), asserts in that turn, and is shown
  to bite with the rule turned off (a change not committed, recorded under "Decisions made while building").
- **NEW: a count of work proves a cost rule, never a time.** A search from the first removed is pinned by a counter the
  type keeps and a test that bounds it, and the report says what the counter read before. (No task here removes one;
  `RepeatSchedule` keeps `walked` for its 40,000-step bound.)
- **NEW: an alert's or a sheet's action is reached in a hosted test through the shared helper beside `select` in
  `native/Tests/CalendarScreenTests.swift`** (`alertAction(_:on:)`, `chooseInAlert(_:on:)`: it fails on a non-cancel
  action without a handler). `More`'s sheet is read that way. **A test's fixture that closes a window first dismisses
  what is presented** (`TasksScreen.close()` does; a fixture added here does the same).
- **What UIKit does on screen is MEASURED on the simulator before it is fixed** (an open swipe slides the row's layout
  attributes; a SwiftUI keyboard toolbar inside a `UIHostingController`, Task 7's first step). A cause read off a
  screenshot is a guess.
- **A UI test's restore uses the throwing forms in `native/UITests/Launch.swift` (`SeededServer.require`,
  `requireSoon`) and the seed-changed mark (`markSeedChanged(_:page:)`, the page `repeats-seed-changed`), so a restore
  that does not land stops its class even across a test-runner restart. A UI test never types a date word: every
  expected word comes from the server's today (`Wrapper.today()`, `Words`), year-free where the app's words are; the
  system calendar's day is picked through the one shared helper in `Launch.swift` added by the pull request
  `claude/ui-tests-year-proof-days` (Task 9 uses it, and starts from a main that holds it).**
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
  10-line median reads up to 0.4 ms higher on this Mac and has read over its limit with no regression. A task that
  touches the index or anything the day page draws (Task 3) runs it alone and writes both medians into "Cost,
  measured".
- **The Native CI job takes 35 to 55 minutes (limit 70) and stops at its first failing step: a head's later steps are
  unseen until the earlier ones pass. A new push cancels the run in progress.** Push a head only when its own suites
  pass locally; do not push twice in a row to see a later step.
- **No model is ever called from a test: `ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL` from every server, and that stays. Never port 3000; never `.daythread-local/`.** Screenshots are
  of seeded data only. **`set-todo-repeat` WRITES on the server: everything in this plan runs against the tests' fake
  server (`TestServer`) and the seeded local servers only (3749 is this slice's; Task 7's look reads 3747 and writes
  nothing); nothing runs against production. The writes on his real workspace are his to make (Task 10).**
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name** (Order and independence).
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `docs(native): …` (Task 1's too), English only.
- **A second report from a resumed builder is sent with SendMessage to "main"; a builder gets one hand-back per run.**
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after.**
- **A render or screenshot a builder returns is looked at by the builder AND described plainly; at the accessibility
  sizes a test compares what is DRAWN (pixels with a clip on and off, or ink present), not only frames the code
  computed.**
- "Today" is the app's today (`AppModel.today`, the workspace's zone), never the device's clock. "Now" is the model's
  clock (`AppModel.now()`), which tests set: the command's `at` is `isoTime(model.now())`.
- Every on-screen string is one of §17.14's (1e.3a), verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows; each task adds only its own
  paragraph under the bullet or table row it names.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). **The native UI
  mirrors the web's PHONE layout, rebuilt with native components; controls are quiet; no layout is invented. Anything
  at the largest text size, a menu, a sheet, a popover, and anything translucent is judged on the simulator's real
  screen, by the builder AND described plainly**, not on an offscreen render.
- `SchemaV2` of the local store does not change. Nothing of a list, a reading or the editor is stored.
- **A web pull request that extends a shared fixture runs the Core's `swift test` before it is pushed**, and Task 1
  makes the one test-only Swift edit that keeps `TaskListsTests` green with the new case (Corrections).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints):

- **Web:** `npm test`, `npm run typecheck`, `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`, the
  last also as CI runs it: `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check`.
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`.
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>[/<test>]`.
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests`. **The Tasks reading's measurement:** the app unit test command with
  `-only-testing:DaythreadTests/TypingFeelTests/test_the_tasks_reading_on_a_large_workspace` (not budgeted; read from
  its printed medians).

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests in M suites
passed after …` (Swift Testing's own line) with no `failed`; for `npm test`, `# fail 0`; for `--check`, exit 0 with no
file listed as changed; for the budget, every `TypingFeel:` median under its limit and `** TEST SUCCEEDED **`.

### The strings this slice shows

Each once, with its source (§17.14, 1e.3a). The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Where | Words | Source |
|---|---|---|
| A Tasks row's third group; `More`'s sheet; VoiceOver's last custom action | `Repeat…`, `Repeat · Every week…` | `repeatMenuLabel`, `todo-repeat-view.ts:26-28` |
| The repeat mark's button label (exists as its name) | `Repeats every week` | `repeatMarkName`, `todo-repeat-view.ts:30-32` |
| The editor's title, its subtitle for a blank title, its bar button | `Repeat`, `Untitled`, `Done` | `todo-repeat.tsx:76`, `property-editors.tsx:180-183` |
| The editor's rows | `Repeat`, `Every`, `From`, `Ends` | `todo-repeat.tsx:78, 85, 89, 95` |
| `Repeat`'s values | `Off`, `Daily`, `Weekly`, `Monthly`, `Yearly` | `todo-repeat.tsx:80`, `everyNames` |
| After the `Every` field | `day`, `days`, `week`, `weeks`, `month`, `months`, `year`, `years` | `unitOf`, `todo-repeat.tsx:44` |
| The field's accessibility label | `Every how many` | `repeat-fields.tsx:11` |
| The number pad's keyboard toolbar (new, D50) | `Done` | the sheet's own `Done` |
| The weekday toggles, their labels, their group | `S`, `M`, `T`, `W`, `T`, `F`, `S`; `Sunday` … `Saturday`; `On these days` | `repeat-fields.tsx:4, 25, 29` |
| `From`'s values | `Its day`, `When it's done` | `todo-repeat.tsx:91-92` |
| `Ends`'s values; the date's label | `Never`, `On a date`; `Ends on` | `todo-repeat.tsx:97-98, 102` |
| The form's footer | `Next Mon, Dec 7`, `Next Sun, Nov 29 if done today`, `Next Wed, Nov 24, 2027`, `Ends after this one` | `nextLine`, `todo-repeat-view.ts:35-51` |
| The notice after a repeat change | `Repeats every week`, `Repeats every 2 weeks on Mon, Thu`, `Repeat off` | the receipt, `workspace.ts:1112, 1148`; else `RepeatEditor.notice` |
| The notice (exist) | `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | §11.5 |
| Kept | every string of 1c's, 1d's, 1d.3a's, 1d.3b's, 1e.1's and 1e.2's tables, unchanged | |

## Corrections to the spec made by this plan

- **The reader's hold can wait for ever as §17.5 writes it.** §17.5 releases the form when "a reading whose
  `ReadAt.published` is at or past [the answer's] is **applied** to the sheet". `OffMainReader.returned` applies nothing
  for a reading whose `ReadFrom` equals the shown one (`.unchanged`, `OffMainReader.swift:189-193`): it only moves
  `shown`. Two real paths reach it: an `already-applied` answer whose change the copy already drew, and an answer whose
  `published` is "the state published last before the answer" because the load that would bring it failed
  (`SyncState.swift:160-163`). The form would stay held with no reading to come. **Settled here:** the reader gains a
  fourth closure, `moved: @MainActor (ReadAt) -> Void` (default `{ _ in }`), called after an `.unchanged` reading
  moves `shown`; the Tasks screen hands it to the editor as a reading of the same value (`RepeatEditorModel.shown(at:)`).
  And the editor checks, when the answer arrives, whether a reading at or past it was already handed to it (the state
  holding the answer can be read and applied before `performWaited` returns): then it opens at once. Both are pinned
  (Task 6, Task 7; Review Focus 1 and 2). Behaviour of the Tasks list and the Calendar unchanged: the Calendar passes
  no `moved`.
- **`tasks/lists.json`'s cases are pinned at 12** (`TaskListsTests.swift:52`, `#expect(cases.count == 12)`; the
  script's `expect('tasks/lists: the cases', cases.length, 12)`). §17.11's rows with "a blank-titled to-do that repeats,
  one that does not, a blocker on a day page and one on a document page" go into one new case,
  `the-third-group`, so no existing case's rows move: Task 1 makes the pin 13 in both places (its one test-only Swift
  edit).
- **A Tasks row never has a blank title.** `getDayView` lists only `!isBlankTask(t)` (`workspace.ts:1956`), as
  `TaskLists.isListed` does: §17.4's "shown when it repeats or its title is not blank" and §17.8's "`repeatLabel` nil
  when it does not repeat and its title is blank" cannot be reached through the lists. `repeatLabel: String?` is built
  as designed (its rule is the web's, and 1e.3c's day rows have blank titles); its nil branch is pinned by
  `RepeatEditor.menuLabel(rule:title:)`'s own test (Task 3), and the new list case asserts the blank-titled repeating
  to-do is absent from the rows.
- **`Row.spoken` without the repeat's name moves from §17.12's step 4 to step 8** (Task 8 here): until the mark is its
  own VoiceOver element (Task 8), the words' label is the only place VoiceOver hears the repeat; taking it out in Task 4
  would leave a merged state where he hears it nowhere. `spoken(showingRepeat:)` becomes `spoken` in the same commit as
  the mark's button.
- **`RowAction` is matched exhaustively in the app** (`TasksViewController+Actions.swift:39-52`), and in the Core
  (`Command.forRow`, `RowNotice.text`): Task 4 adds `.editRepeat` to all three, the app's as "never in a Tasks row's
  menu yet" (`sayNotDone()`, beside `.planForTodayButton`), so the app compiles while the menu the screen draws still
  holds no third group; Task 8 replaces it.
- **`RepeatRule` holds no `until`** (`RepeatRule.swift:1-11`, its words never name the end): the rule `ruleAfter` sends
  is the Core's `RepeatEditor.Rule` (`every`, `interval`, `from`, `weekdays`, `until`), and the record read whole is
  `TodoRepeat` (its `rule` the existing `RepeatRule`, its `until` beside it).
- **A repeat record without a `slot` or `start` that reads as a date is no longer in force** (it was, by its rule
  alone, `TodoIndex.swift:216-227`): the editor needs both. The server writes both on every record (`todo-repeats.ts:8-23`;
  stored as rows, `workspace-rows.ts:120`), so only hand-made data changes; pinned by
  `TodoIndexRepeatTests.a_record_without_its_days_is_not_in_force` (Task 3). **Overruled in review (Task 3's
  round):** the rule stays in force for the row's mark and menu label (`repeatRule(of:)` answers from the rule alone,
  as the web's `repeatsIn`); only `todoRepeat(of:)`, the editor's reading, needs the whole record. The test is now
  `a_record_whose_days_do_not_read_keeps_its_rule_and_has_no_whole_record` (Decisions, Task 3, "The review's round").
- **`AppModel.change` answers a struct, `Changed { acted: RowActed; published: Int? }`**, not the tuple §17.9 writes:
  tests compare it (`Equatable`), and a tuple is not.
- **The tests' `changes(from:to:pages:tasks:undo:)` carries no `todoRepeats`** (`DayScreenFixtures.swift:70-80`): Task 6
  adds `todoRepeats: [JSONValue]? = nil` (written whole when given; `WorkspaceChanges` reads it whole, `:53-59`), every
  existing call unchanged.
- **`TasksScreen.choose(_:on:)` reads `menus[row.menuKey]`** (`TasksFixtures.swift:326`) and `TasksActionTests.firstItem`
  the same (`:126`): Task 8 points both at `TaskLists.menu(of:)` so `Repeat…` can be chosen; every existing use finds the
  same items first.
- **The anchor rule is not this slice's** (§17.7, settled by 1e.3b): `anchorRect(of:)` (private in
  `TasksViewController+Actions.swift:114`) is made internal, unchanged, and the editor's popover uses it.
- **`AppTabBarTests.an_account_changed_while_another_tab_shows_holds_no_day_of_the_last_on_return`** is renamed
  `an_account_changed_while_another_tab_shows_empties_the_calendar_before_it_is_selected_again` and gains, before
  `tabBar.selectedTab = calendarTab`, a turn-by-turn wait for `screen.accountResets == 1` and the same five
  expectations it makes after (hidden, `[.controls]`, `from == nil`, `appliedOwner == nil`) plus
  `screen.reader.inWindow == false`; everything after the selection is kept as it is (Task 2).
- **The shared year-proof helper is not on `457dfea6`** (`Launch.swift` has `Words.calendarLabel`, `:534`, and no
  shared picker of a calendar's day): Task 9 starts from a main that holds `claude/ui-tests-year-proof-days`, merged, and
  uses its helper by the name it has there.
- **`TaskLists.dayPageId`'s inline trash stamp** (`TaskLists.swift:124`) is a fourth copy in a file Task 4 touches; §17
  takes up only the index's three (§17.8), so it stays (Not in 1e.3a).
- A correction found while building is written here with its reason before the code that follows it.

## Questions the plan raised (decided; the controller may overrule any)

Each names the option taken, the other, and what it costs if wrong.

1. **`moved`, a fourth closure on `OffMainReader`** (Corrections). The other: report an `.unchanged` reading through
   `applied` (the Tasks list and the Calendar would apply equal lists again: their "reports nothing" tests change). If
   wrong: one closure.
2. **The form opens at once when the answer arrives with a reading at or past it already handed** (Corrections). The
   other: wait for one more reading. If wrong: the form held one reading longer, or (with the other) for ever.
3. **The presentation's hold waits for `readAtNow.published` at the tap**, released by the first reading handed (applied
   or moved) at or past it; a reading whose only difference is the replayed records (a tick pending) has the same
   published number and releases it. The other: wait for `ReadAt` equality. If wrong: a form held through a tick's
   prediction that changes nothing of this to-do.
4. **`Row.spoken`'s change in Task 8** (Corrections). If wrong: one line moves between tasks.
5. **A new `tasks/lists.json` case, the pin moved to 13** (Corrections). The other: the world of an existing case
   extended (every view's rows of that world move, and `tasks/tree.json` with it). If wrong: one case.
6. **`TodoRepeat` needs `slot` and `start`** (Corrections). The other: a record with a readable rule and no days draws
   its mark and opens the editor with `Its day` unknown. If wrong: a hand-made record loses its mark. **Overruled in
   review (Task 3's round):** a record whose rule reads keeps its mark and menu label without its `slot` or `start`
   (`repeatRule(of:)` from the rule alone); only the whole record, `todoRepeat(of:)`, needs them, and the editor shows
   Off for such a record (Decisions, Task 3, "The review's round", and "The fix wave after the whole-branch review").
7. **`Changed` is a struct** (Corrections). If wrong: one type.
8. **The editor's model is driven by methods the view calls** (`choose(_:)`, `beginEditingEvery()`, `everyText`,
   `commitEvery()`, `endEditingEvery()`) and its rows are a value (`rows: [RepeatEditorModel.Row]`), so hosted tests
   read and drive what the form shows without a SwiftUI element (a hosted SwiftUI view hands a unit test none, 1e.1's
   Task 7); the controls themselves are tapped by Task 9's UI tests. If wrong: the same tests through UI automation
   only.
9. **`Every` accepts every Unicode decimal digit** (`RepeatEditor.interval(from:)`: whitespace trimmed, every scalar of
   `numericType == .decimal`, its `numericValue`, so `٣` and `007` read 3 and 7; anything else, a sign, a point, a
   group separator, nothing). The number pad types the locale's digits; the web's `Number(text)` reads ASCII only, but
   its `type=number` field never hands it others. If wrong: an Arabic-digit device's number not committed.
10. **The mark stands beside `⋯` at every size**, its own element in the row's line, centred on the words' first line
    as `⋯` is (§17.4's "level with the words' first line"); from the accessibility sizes the tag still goes under the
    words (D6), the mark no longer with it. The other: the mark under the words with the tag, where its 44-point target
    would add a line's height under every repeating row. If wrong: one view moved. **Overruled in Task 8's review:**
    built beside `⋯`, at the largest size the two targets took some 146 of a 402-point row and a repeating row's words
    wrapped a word a line (`row-largest.png`), where the web's mark costs about 34 pixels at any zoom. So beside `⋯`
    below the accessibility sizes only; from them the mark goes under the words after the tag, on its line (alone at
    the words' leading edge with no tag), a button still, its own VoiceOver element after the words (Task 8's entry).
11. **The popover is `RepeatEditorController.popoverSize`, 320 by 480 points** (§17.5 gives the width; the height is
    the form's at the default size with `Ends on` shown, rounded up; the form scrolls beyond). The other: the hosting
    controller's `preferredContentSize` from its content. If wrong: one size; the iPad and the Mac only.
12. **At the accessibility text sizes the sheet starts at its large detent** (§17.10: "go to their large detent when
    their content does not fit the medium one": at those sizes it never does). If wrong: one condition.
13. **A guard that refuses a send from the open editor**: another owner says nothing (what was chosen was another
    account's); no copy says `Not done · your text is kept`; an action out (a race the held controls make unreachable)
    says nothing. If wrong: one word said or not.
14. **The editor's sends go out from the Tasks screen** (`sendRepeat(_:editor:)`), whose `acting` dims the row behind;
    the editor's model knows nothing of `AppModel`, only an `actionIsOut` closure and an `onEdit` closure the screen
    sets. If wrong: the model holds the app model.
15. **The keyboard toolbar's form is chosen by a check on the simulator** (Task 7's first step): SwiftUI's
    `ToolbarItemGroup(placement: .keyboard)` inside the editor's `UIHostingController` (no SwiftUI navigation stack), or
    a `UIViewRepresentable` `UITextField` with a `UIToolbar` as its input accessory. If wrong: the other form.
16. **The editor's file layout**: `RepeatEditorModel.swift`, `RepeatEditorView.swift`, `RepeatEditorController.swift`
    and `TasksViewController+Repeat.swift` (the screen's side), so Task 8's menu work and Task 7's editor touch
    different files. If wrong: none.
17. **`TasksAsked.sheet` compares task ids as Swift strings** (canonical equivalence): two ids that differ only by
    normalisation ask the same reading, which then reads the first by code units. If wrong: a reading not asked for an
    id no command makes.
18. **The 3749 seed's restores**: every UI test that writes leaves `Repeat me` with no repeat and `Stop repeating` daily
    (interval 1, from its day, no end), checked through the server's `todoRepeats`. If wrong: a test reads a seed
    another left.
19. **`AppTabBarTests` holds the reset's tests** (§17.3 names them there), the model's `drawnOwner` test included. If
    wrong: a suite of its own.
20. **Task 2's Tasks test makes the notice by `screenNotice.say(.notDone)`** and does not hold a tick (the tab bar's
    screens hold for a real second): the holds' reset is the same `accountChanged()`, pinned by
    `TasksScreenTests.an_account_change_goes_back_to_today_and_drops_the_holds`, unchanged. If wrong: a hold not
    re-proved through the tab bar.

**Of §17.17's decisions, those a person would notice** (D36, D42, D45, D37, D50, D39, D38, D46, D48, D47, D49; with R1's
hold and R2's held controls) stand as designed; Task 10 lists them as rulings he may overrule, with Questions 10, 12 and
13 above.

**Where §17 and the code as built cannot both be satisfied, flagged:**

- §17.5's release "a reading … applied to the sheet": an `.unchanged` reading applies nothing (Corrections; Question 1).
- §17.11's `tasks/lists.json` rows "with a blank-titled to-do that repeats": no Tasks list holds a blank title
  (Corrections).
- §17.12's step 4 "`Row.spoken` without the repeat's name" before the mark is an element (Corrections; Question 4).
- §17.9's `Changed` as a tuple compared by tests (Corrections).

## Review Focus

The five failure modes §17 implies that no test would otherwise exercise, most likely to bite a person first, each with
the test that pins it in the task that owns the code:

1. **The answer's reading is found unchanged**: an `already-applied` answer, or one whose load failed, leaves no
   reading to apply; the form must still open. Task 6
   (`OffMainReaderTests.a_reading_found_unchanged_reports_the_state_it_moved_to`) and Task 7
   (`RepeatEditorTests.an_answer_whose_reading_finds_nothing_new_releases_the_form`).
2. **The answer's state is read and applied before the answer reaches the editor** (the state arrives, the reader
   applies it, then `performWaited` returns): waiting for "a reading at or past" from then on would wait for a
   reading already gone by. Task 7
   (`RepeatEditorTests.a_reading_of_the_answers_state_handed_before_the_answer_releases_it_at_once`).
3. **What he types in `Every`**: an empty field, `0`, `1000`, `2.5`, `-1`, `1,000`, letters, `007`, `٣`, the stored
   value again; each either one send of a whole number from 1 to 999 that differs from the stored one, or the stored
   value shown again and nothing sent. Task 3 (`RepeatEditorRulesTests.every_reads_only_a_whole_number_of_decimal_digits`
   in the Core) and Task 7 (`RepeatEditorTests.an_empty_or_out_of_range_every_shows_the_stored_value_and_sends_nothing`).
4. **Midnight with the editor open**: `Ends` → `On a date` counts its 28 days from the new today, and the command's
   `today` is the new one. Task 7
   (`RepeatEditorTests.ends_on_a_date_after_midnight_counts_from_the_new_today`).
5. **A week that starts on Monday**: the toggles' order, the schedule's calendar weeks (`every 2 weeks on Sun, Mon`
   differs by week start), and the slot's own weekday alone sent as no weekdays. Task 3 (`repeats/next.json`'s
   week-start pairs in `RepeatScheduleTests.the_next_line_is_the_webs`; `RepeatEditorRulesTests.fields_and_week_order_are_the_webs`)
   and Task 7 (`RepeatEditorTests.a_week_starting_on_monday_orders_the_toggles_from_monday`).

---

### Task 1: The web: both parts' pure functions and every shared case of §17.11

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Create: `src/components/repeat-words.ts`, `tests/repeat-words.test.ts`
- Modify: `src/components/repeat-fields.tsx` (imports `weekdayNames`, `inWeekOrder`, `everyNames` and the labels),
  `src/components/todo-repeat-view.ts` (`unitOf`, the labels), `src/components/todo-repeat.tsx` (uses them),
  `src/components/blockers-view.ts` (`linkedBlockers`, `loopsFor`, `blockedByLabel` moved in; `blockerOptions`,
  `blockerChange`, `blockerPicker` new), `src/components/blockers.tsx` (calls them; re-exports what it exported),
  `src/components/task-lists.ts` (`listRowThirdGroup`; rows gain `repeatLabel`, `blockedByLabel`, `blockers`),
  `src/components/tasks-screen.tsx` (calls `listRowThirdGroup`), `tests/todo-repeat-view.test.ts`,
  `tests/task-lists.test.ts`, `tests/dependencies.test.ts` (the new functions' tests), `scripts/export-core-fixtures.ts`
  (the areas below; README lines)
- Create (generated): `fixtures/core/repeats/{editor,fields,next}.json`, `fixtures/core/repeats/actions/*.json`,
  `fixtures/core/blockers/{picker,search,change}.json`, `fixtures/core/blockers/actions/*.json`; regenerated:
  `fixtures/core/repeats/words.json`, `fixtures/core/tasks/lists.json`, `fixtures/core/README.md`
- Modify (test only, Swift): `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/TaskListsTests.swift` (`:52`, 12 →
  13)

**Interfaces** (no React; imports carry their `.ts` extension; no `.tsx` file is imported by a `.ts` one):

```ts
// src/components/repeat-words.ts (moved out of repeat-fields.tsx, unchanged)
export const weekdayNames: readonly string[]          // 'Sunday' … 'Saturday'
export const inWeekOrder: (days: readonly number[], weekStart: number) => number[]
export const everyNames: { day: 'Daily'; week: 'Weekly'; month: 'Monthly'; year: 'Yearly' }

// src/components/todo-repeat-view.ts gains (moved, unchanged words)
export const unitOf: (every: keyof typeof everyNames, interval: number) => string   // `${every}${interval === 1 ? '' : 's'}`
export const repeatEditorWords: {
  title: 'Repeat'; every: 'Every'; from: 'From'; ends: 'Ends'; off: 'Off'; endsOn: 'Ends on'
  onTheseDays: 'On these days'; everyHowMany: 'Every how many'
  fromNames: { schedule: 'Its day'; done: "When it's done" }; endsNames: { never: 'Never'; date: 'On a date' }
}

// src/components/task-lists.ts gains
export function listRowThirdGroup(o: { blockedByLabel: string; repeatLabel: string | null }):
  { items: { label: string; intent: 'blockers' | 'repeat' }[] }   // Blocked by… then Repeat… (when not null)
// TaskListRow gains: repeatLabel: string | null (repeatMenuLabel(repeat) when repeat || task.title.trim(), else null);
//   blockedByLabel: string (blockedByLabel(ws, id)); blockers: { taskId: string; words: string;
//   line: { pageId: string; lineId: string } | null }[] (blockedIn(ws).get(id)?.by, in order; line from todoLine)

// src/components/blockers-view.ts gains (the first three moved out of blockers.tsx, unchanged)
export const linkedBlockers: (ws: Workspace, taskId: string) => Task[]
export function loopsFor(ws: Workspace, taskId: string): Map<string, string>
export const blockedByLabel: (ws: Workspace, taskId: string) => string
/** BlockerPickerHost's offer rule (blockers.tsx:73-75), as to-dos in the workspace's order. */
export function blockerOptions(ws: Workspace, taskId: string): Task[]
/** commit's diff (blockers.tsx:80-82): add the picked not linked, in picked order; remove the linked not picked. */
export function blockerChange(linked: readonly string[], picked: readonly string[]): { add: string[]; remove: string[] }
/** One picker case: { title, label, linked, options: [{ taskId, words, why }] }, `why` from loopsFor or null. */
export function blockerPicker(ws: Workspace, taskId: string): { title: string; label: string; linked: string[];
  options: { taskId: string; words: string; why: string | null }[] } | null
```

`tasks-screen.tsx`'s third group becomes `listRowThirdGroup({ blockedByLabel: blockedByLabel(workspace, task.id),
repeatLabel: repeat || task.title.trim() ? repeatMenuLabel(repeat) : null })` mapped to its items (`blockers` →
`openBlockerPicker`, `repeat` → `openRepeatEditor`); the JSX and every element drawn stay as they are.

**The cases** (today `TODAY`, Thursday 2026-11-26, unless said; worlds built with `harness()` and the server's own
commands, written into `h.ws` directly only where no command reaches a state; the script asserts each case's chosen
values against a literal the web gives, as the other areas do; a `TodoRepeat` written by hand is `{ id: 'r1', taskId:
't1', slot, start, every, interval, from, createdAt: '2026-11-20T09:00:00.000Z' }` plus what the case says):

- **`repeats/editor.json`**: `[{ name, repeat, edit, today, rule }]` from `ruleAfter`, `rule` absent for "nothing" and
  `null` for off. `weekly` is slot and start `2026-11-26`, every `week`, interval 1, from `schedule`. Cases:
  `off-to-daily` (no repeat, every `day`: `{ every: 'day', interval: 1, from: 'schedule' }`); `off-and-an-interval`
  (no repeat, interval 2: absent); `to-off` (`null`); `to-monthly-drops-weekdays` (weekly on `[1, 4]`, every
  `month`); `the-same-every` (absent); `interval-2`; `interval-999`; `interval-0`, `interval-1000`, `interval-2.5`
  (absent); `weekdays-mon-thu` (edit `[4, 1, 1]`: `[1, 4]`); `weekdays-the-slots-own-alone` (weekly on `[1, 4]`, edit
  `[4]`: the rule with no weekdays); `weekdays-none` (edit `[]`: absent); `weekdays-on-a-daily` and
  `weekdays-from-when-done` (absent); `from-done-drops-weekdays` (weekly on `[1, 4]`); `ends-on-a-date` (until
  `2026-12-24`); `ends-on-a-date-slot-after-today` (slot `2026-12-10`: until `2027-01-07`);
  `ends-on-a-date-keeps-a-stored-end` (until `2027-02-01` stored: absent, the rule equal); `ends-never` (until stored:
  the rule without it); `until-a-day` (`2027-01-15`); `until-before-a-later-slot` (slot `2026-12-10`, `2026-12-01`:
  absent); `until-before-today` (slot `2026-11-20`, `2026-11-25`: absent); `until-today` (slot `2026-11-20`,
  `2026-11-26`). `expect('repeats/editor: the cases', cases.length, 24)`.
- **`repeats/fields.json`**: `[{ repeat, weekStart, fields, weekOrder }]` from `repeatFields(repeat)` and
  `inWeekOrder([0, 1, 2, 3, 4, 5, 6], weekStart)`, for weekStart 0 and 1 each: no repeat; weekly from its day; weekly
  from when it's done; monthly with an end. `expect(…, cases.length, 8)`.
- **`repeats/next.json`**: `[{ name, repeat, today, weekStart, line }]` from `nextLine`: `daily`;
  `weekly-mon-thu-week-start-sunday` and `…-monday`; `every-2-weeks-sun-mon-week-start-sunday` and `…-monday` (start
  `2026-11-22`, today `2026-11-23`: the two week starts give different lines; the script asserts they differ);
  `every-2-weeks-across-a-week-boundary`; `monthly-from-the-31st-across-february` (start `2027-01-31`, today
  `2027-01-31`: `Next Sun, Feb 28`); `yearly-from-feb-29` (start `2028-02-29`, today `2028-02-29`: `Next Wed, Feb 28,
  2029`); `from-when-its-done` (`… if done today`); `finished-early` (from done, slot after today); `until-reached`
  (`Ends after this one`); `the-next-in-another-year` (today `2026-12-30`, weekly). `expect(…, cases.length, 12)`.
- **`repeats/words.json`** gains `menuLabel` (`repeatMenuLabel(rule)`) beside `words` and `markName` in each of its 8
  cases (`Repeat · Every 5 days, from when it's done…` among them); nothing else of the file moves.
- **`repeats/actions/<name>.json`**: `{ before, taskId, today, at, action, receipt, refusal, after }`, applied by the
  server's own code with `operationId` `cmd-<name>` and `at` `2026-11-26T18:04:05.123Z`, the Undo marker in `after`
  (`receipt` null and `after` equal to `before` for a refusal): `set-weekly` (`Repeats every week`);
  `weekdays-of-the-slots-day-alone-stored-as-none` (weekly, `weekdays: [4]` on a Thursday slot: stored with no
  weekdays, `Repeats every week`); `off` (`Repeat off`); `a-done-to-do-refused` (`Reopen it first`);
  `a-set-aside-to-do-with-no-line-accepted` (set aside by `not-today`, its line gone: applied). The script throws unless
  there are exactly five.
- **`tasks/lists.json`**: every row of every case gains `repeatLabel`, `blockedByLabel` and `blockers` (`line` `{
  pageId, lineId }` or `null`); one new case, `the-third-group` (view `today`): today's page with plan rows `Water
  daily` (repeats daily), `Plain`, a row of two spaces that repeats, `Hang the shelf`, `Order tiles`; a document
  `Errands` holding `Buy paint`; `Hang the shelf` blocked by `Order tiles` then `Buy paint`. Asserted: `Water daily`'s
  `repeatLabel` `Repeat · Every day…`, `Plain`'s `Repeat…`, no row of the blank one, `Hang the shelf`'s
  `blockedByLabel` `Blocked by 2…` and its `blockers` in link order with `Order tiles`' line on today's page and `Buy
  paint`'s on `Errands`. `expect('tasks/lists: the cases', cases.length, 13)`.
- **`blockers/picker.json`, `blockers/search.json`, `blockers/change.json`, `blockers/actions/`**: exactly §17.11's
  table's shapes and cases, written now and read by 1e.3b (`picker.json`'s two to-dos of one id carry `app`, the first
  only; `search.json`'s `app` where `lowercased()` answers otherwise, read by the script with Node's own
  `toLowerCase()` as a stand-in and asserted for `İ`).
- The README gains every new file's shape and the three new row keys.

- [ ] **Step 1:** Tests: `tests/repeat-words.test.ts` (the three moved values, unchanged); `tests/todo-repeat-view.test.ts`
  (`unitOf('week', 1)` `week`, `unitOf('week', 2)` `weeks`; the labels); `tests/task-lists.test.ts`
  (`listRowThirdGroup` with and without a repeat label; rows' new keys on a small world; the blank-titled to-do absent);
  `tests/dependencies.test.ts` (`blockerOptions`, `blockerChange`, `blockerPicker` agree with what `BlockerPickerHost`
  computes inline). `npm test`: fail (the names do not exist).
- [ ] **Step 2:** Move and add the functions; the `.tsx` files call them. `npm test`, `npm run typecheck`. Expected: all
  pass, every existing test unchanged.
- [ ] **Step 3:** The fixture areas. `npm run fixtures`, then both `--check` commands, `npm test`, `npm run typecheck`.
  Expected: all pass; `git status --short -uall fixtures/` lists only the files named above (new ones `??`,
  `repeats/words.json`, `tasks/lists.json` and `README.md` ` M`); every other fixture file unchanged, which `--check`
  proves.
- [ ] **Step 4:** The Core's `swift test`. Expected first: `TaskListsTests.the_lists_are_the_webs` fails on `cases.count
  == 12`. Then the edit (`13`, with the comment `// the-third-group (slice 1e.3a, Task 1)`). Expected: `Test run with N
  tests in M suites passed after …`, none failed, N the count before (no test added).
- [ ] **Step 5: Look**: the web's phone layout on a dev server from this checkout started as `ui-test.sh`'s `start`
  does (port 3761, never 3000), at a phone's width: `/tasks`, a row's `⋯` (the third group), the repeat editor from it
  and from the mark, the blocker picker, as before. Report it in the pull request.
- [ ] **Step 6: Commit** `feat(native): the repeat editor's and the blocker picker's rules as pure functions, with their
  shared cases`.

### Task 2: UI: the account reset from the tab bar (behaviour unchanged but for when it runs)

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/AppModel.swift` (`drawnOwner`), `…/DaythreadUI/TasksViewController.swift`,
  `…/DaythreadUI/CalendarViewController.swift` (`accountShown`, `accountResets`), `…/DaythreadUI/AppTabBarController.swift`
  (`updateProperties`), `native/Tests/AppTabBarTests.swift` (five tests added, one renamed and extended),
  `docs/design/native-system.md` (the account reset's paragraph: "at once, whichever tab is shown")
- Not modified (byte for byte): `native/Tests/TasksScreenTests.swift`, `CalendarScreenTests.swift`,
  `TasksActionTests.swift`, `OffMainReaderTests.swift`

**Interfaces:**
- Consumes: `AppModel.receive(_:)`, each screen's `accountChanged()` (private, unchanged).
- Produces:

```swift
// AppModel (class body; an @Observable class takes no stored property in an extension):
/// The account whose copy is drawn: `state.workspace == nil ? nil : state.owner`, the screens' own rule. Observed; set in
/// `receive(_:)` only when it differs, so an update that reads it runs again only on an account change. (Not the
/// private `shownOwner`, which keeps the last owner through a state with no copy.)
public private(set) var drawnOwner: String?

// TasksViewController and CalendarViewController, each:
/// Another owner than the one last drawn, or none, resets the screen (`accountChanged()`); then it is recorded. Called
/// by the screen's own `updateProperties` and by the tab bar's; the second to see a change finds it recorded.
func accountShown(_ owner: String?)
/// How many times `accountChanged()` ran (tests).
private(set) var accountResets = 0
private(set) var drawnOwner: String?          // was `private var`; tests read it

// AppTabBarController.updateProperties, after the Today tab's symbol:
//   let owner = model.drawnOwner; tasksScreen.accountShown(owner); calendarScreen.accountShown(owner)
```

  Each screen's `updateProperties` replaces its two lines (`TasksViewController.swift:190-191`,
  `CalendarViewController.swift:97-98`) with `accountShown(owner)`, its window gate first as now. `accountChanged()`
  adds `accountResets += 1` as its first line; nothing else of it changes (Tasks' `toTop` already guards
  `isViewLoaded`, the Calendar's `toTop` itself).

- [ ] **Step 1: Counts before.** Run `TasksScreenTests`, `CalendarScreenTests`, `AppTabBarTests`, `TasksActionTests`,
  `OffMainReaderTests` and the app's unit tests in full; write the counts under "Decisions made while building",
  "Task 2".
- [ ] **Step 2: Write the failing tests** (`AppTabBarTests`, hosted, each through a `RootViewController` in
  `testWindow(width: 402)` as `appShown` makes it; the account change made as the renamed test makes it: the world at
  revision 7 under owner `two`, its load scripted once `engine.settled()` and `server.sent` show every earlier call
  answered; every wait turn by turn with `soon`, nothing forced on the tab bar):
  - `the_models_drawn_owner_changes_only_with_the_account`: `withObservationTracking { h.model.drawnOwner }` armed; a
    state that changes only `offline` (as `TasksScreenTests.a_state_with_the_same_workspace_applies_no_lists` makes it):
    not fired, `drawnOwner == "one"`; armed again; the state under `two`: fired, `drawnOwner == "two"`.
  - `an_account_change_resets_tasks_at_once_while_the_calendar_shows`: the Tasks tab selected, its lists applied,
    `tasksScreen.select(.open)`, `tasksScreen.screenNotice.say(.notDone)`; the Calendar tab selected; soon
    `!tasksScreen.reader.inWindow`; the change: soon `tasksScreen.accountResets == 1`; in that turn
    `!tasksScreen.reader.inWindow`, `tasksScreen.screenNotice.notice.shown == nil`, `tasksScreen.reader.shown == nil`,
    `tasksScreen.appliedOwner == nil`, `tasksScreen.selectedView == .today`, `tasksScreen.list.lists?.sections.isEmpty
    == true`, `tasksScreen.list.collectionView.isHidden`.
  - `an_account_change_resets_the_calendar_at_once_while_tasks_shows`: the Calendar's `later()` applied (from
    `2026-12-06`); the Tasks tab selected; the change: soon `calendarScreen.accountResets == 1`; in that turn
    `!calendarScreen.reader.inWindow`, `calendarScreen.from == nil`,
    `calendarScreen.list.dataSource.snapshot().itemIdentifiers == [.controls]`, `calendarScreen.reader.appliedOwner ==
    nil`.
  - `a_screen_never_shown_is_reset_without_loading_its_view`: only the Today tab ever selected; soon both screens'
    `drawnOwner == "one"`, and `!tasksScreen.isViewLoaded`, `!calendarScreen.isViewLoaded`; the change: soon both
    `accountResets == 1`; both views still not loaded.
  - `the_first_copy_resets_nothing`: a harness not started (`starts: false`), the app shown; `h.model.start()`; soon
    both screens' `drawnOwner == "one"`; then `turns()`: both `accountResets == 0`.
  - `one_change_resets_once`: the Tasks tab selected and shown (its own update and the tab bar's both see the change);
    the change: soon `tasksScreen.accountResets == 1` and `calendarScreen.accountResets == 1`; `turns()`: both still 1.
  - The renamed `an_account_changed_while_another_tab_shows_empties_the_calendar_before_it_is_selected_again`: as
    Corrections say.
  App unit test command with `AppTabBarTests`. Expected: fails to compile (the accepted red). Commit `test(native): the
  account reset runs from the tab bar, at once, once (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`, the account reset's lines (1e.2's fix wave wrote "when the screen is
  next shown"): "at once, whichever tab is shown, by the tab bar".
- [ ] **Step 4:** `AppTabBarTests`; then, a change not committed, the tab bar's two `accountShown` calls removed: the
  three "at once" tests and the renamed one fail (recorded); put back. Then the five suites of Step 1 and the app's unit
  tests in full; the Mac Catalyst build. Expected: pass; the four suites not modified at their Step 1 counts; the whole
  count Step 1's plus 6.
- [ ] **Step 5: Commit** `feat(native): an account change resets Tasks and the Calendar from the tab bar, whichever tab
  shows`.

### Task 3: Core: `TodoRepeat`, its schedule, `RepeatEditor`, `Command.setTodoRepeat`, and the index's trash stamp folded

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/TodoRepeat.swift` (`TodoRepeat`, `RepeatSchedule`),
  `…/DaythreadCore/RepeatEditor.swift`, `…/Tests/DaythreadCoreTests/RepeatScheduleTests.swift`,
  `…/Tests/DaythreadCoreTests/RepeatEditorRulesTests.swift` (named apart from the app's hosted
  `RepeatEditorTests`), `…/Tests/DaythreadCoreTests/RepeatActionTests.swift`,
  `…/Tests/DaythreadCoreTests/TodoIndexRepeatTests.swift`
- Modify: `…/DaythreadCore/TodoIndex.swift` (`repeatRules` → `repeatRecords`; `todoRepeat(of:)`; the three stamps),
  `…/DaythreadCore/LocalDate.swift` (`init?(year:month:day:)`, internal), `…/DaythreadCore/Command.swift`
  (`setTodoRepeat`), `…/Tests/DaythreadCoreTests/RepeatTests.swift` (reads `menuLabel`), `…/Tests/DaythreadCoreTests/Fixtures.swift`
  (`repeatActionNames()`, `repeatActionCase(_:)`), `docs/plan/native-phase-1e3a.md` ("Cost, measured")

**Interfaces:**
- Consumes: Task 1's `repeats/` files and `repeats/words.json`'s `menuLabel`; `RepeatRule`, `DayWords.nextDayLabel`,
  `LocalDate.adding(days:)`, `LocalDate.weekday`, `Workspace.isBlankInJavaScript`.
- Produces:

```swift
// TodoRepeat.swift
/// A repeat record (`TodoRepeat`, `todo-repeats.ts:8-23`) read whole. Nil when `taskId` is not a string, `slot` or
/// `start` does not read as a date, `RepeatRule(record)` is nil, or `until` is present (not null) and not a date; `id`
/// absent reads as "".
public struct TodoRepeat: Hashable, Sendable {
  public let id: String
  public let taskId: String
  public let slot: LocalDate
  public let start: LocalDate
  public let rule: RepeatRule
  public let until: LocalDate?
  public var every: RepeatRule.Every { rule.every }
  public var interval: Int { rule.interval }
  public var weekdays: [Int]? { rule.weekdays }
  public var from: RepeatRule.From { rule.from }
  public init?(_ record: JSONValue)
  /// `nextDay` (`todo-repeats.ts:49-54`): from its day, the first occurrence after the later of `slot` and
  /// `finishedOn`; from when it's done, `finishedOn` plus one step of the interval, or `slot` plus one step when that is
  /// not after `slot` (finished early); nil past `until` or when the walk ends.
  public func nextDay(finishedOn: LocalDate, weekStartsOnMonday: Bool) -> LocalDate?
}

/// The schedule (`repeats.ts:9-43`): `occurrence(n)` (a month keeps its day where it can, from the 31st February's last;
/// a year the same from Feb 29), weekdays by calendar week from the week holding `start` (its first day by
/// `weekStartsOnMonday`), at most 40,000 steps of n.
public enum RepeatSchedule {
  /// `firstOccurrenceAfter`: the first schedule day strictly after `after`; nil when the walk ends or a date leaves
  /// `LocalDate`'s range. `walked` (out) counts the occurrences looked at (tests bound it).
  public static func firstOccurrence(
    every: RepeatRule.Every, interval: Int, start: LocalDate, weekdays: [Int]?, after: LocalDate,
    weekStartsOnMonday: Bool, walked: inout Int
  ) -> LocalDate?
}

// RepeatEditor.swift
public enum RepeatEditor {
  /// A rule as `ruleAfter` sends it; `json`'s keys in its order: every, interval, from, then weekdays, until when present.
  public struct Rule: Hashable, Sendable {
    public let every: RepeatRule.Every
    public let interval: Int
    public let from: RepeatRule.From
    public let weekdays: [Int]?
    public let until: LocalDate?
    public var json: JSONValue
  }
  /// What a change sends: `null` (off) or a rule. `init?` reads a fixture's or a command's `repeat`.
  public enum Sent: Hashable, Sendable {
    case off
    case rule(Rule)
    public init?(_ json: JSONValue)
    public var json: JSONValue
  }
  public enum Ends: Hashable, Sendable { case never, onADate }
  /// One control's change (`RepeatEdit`): `every(nil)` is `Off`.
  public enum Edit: Hashable, Sendable {
    case every(RepeatRule.Every?), interval(Int), weekdays([Int]), from(RepeatRule.From), ends(Ends), until(LocalDate)
  }
  /// `repeatFields` (`todo-repeat-view.ts:57-63`), plus the days on (stored, else the slot's weekday; [] when none).
  public struct Fields: Hashable, Sendable {
    public let every: RepeatRule.Every?     // nil: Off
    public let interval: Int
    public let showsWeekdays: Bool          // weekly and from its day
    public let from: RepeatRule.From
    public let ends: Ends
    public let until: LocalDate?
    public let daysOn: [Int]
    public static func of(_ repeat: TodoRepeat?) -> Fields
    /// What the form draws while `sent` is out: its fields as stored, the days on from its weekdays, else `slot`'s.
    public static func of(_ sent: Sent, slot: LocalDate?) -> Fields
  }
  public struct WeekdayToggle: Hashable, Sendable {
    public let day: Int            // 0 is Sunday
    public let letter: String      // `S`, `M`, …
    public let name: String        // `Sunday`, …
    public let isOn: Bool
    public let isEnabled: Bool     // false for the last one on
  }
  /// What the editor shows for a to-do (§17.8).
  public struct Value: Hashable, Sendable {
    public let taskId: String
    public let words: String             // as stored
    public let title: String             // `words`, or `Untitled` when blank after JavaScript's trim()
    public let repeat: TodoRepeat?
    public let fields: Fields
    public let weekdays: [WeekdayToggle] // in week order
    public let untilFrom: LocalDate?     // the later of `slot` and today; nil with no repeat
    public let nextLine: String?         // nil with no repeat
    /// Nil when `index` has no to-do of that id or it is not open. Two lookups (`task`, `todoRepeat(of:)`) and one walk.
    public static func of(taskId: String, index: TodoIndex, today: LocalDate, weekStartsOnMonday: Bool) -> Value?
    /// The days on after a tap on `day`: without it when on, else appended (`RepeatWeekdays`' `set`).
    public func weekdays(toggling day: Int) -> [Int]
  }
  /// `ruleAfter` (`todo-repeat-view.ts:75-105`), case for case; nil sends nothing.
  public static func ruleAfter(_ repeat: TodoRepeat?, _ edit: Edit, today: LocalDate) -> Sent?
  /// `nextLine`: `Next <nextDayLabel>`, ` if done today` from when it's done; `Ends after this one` with no next day.
  public static func nextLine(_ repeat: TodoRepeat, today: LocalDate, weekStartsOnMonday: Bool) -> String
  /// `repeatMenuLabel` behind the row's rule (`tasks-screen.tsx:125-126`): `Repeat · Every week…` when `rule`; else
  /// `Repeat…` unless `title` is blank after JavaScript's trim(), then nil.
  public static func menuLabel(rule: RepeatRule?, title: String) -> String?
  /// The notice for an answer with no receipt: `Repeat off`, or `Repeats ` and the rule's words.
  public static func notice(_ sent: Sent) -> String
  /// A whole number from `Every`'s text (Questions 9); nil for anything else. Range is not checked here.
  public static func interval(from text: String) -> Int?
  /// `unitOf`.
  public static func unit(_ every: RepeatRule.Every, interval: Int) -> String
  /// `inWeekOrder([0…6], weekStart)`.
  public static func weekOrder(weekStartsOnMonday: Bool) -> [Int]
  public static func everyName(_ every: RepeatRule.Every?) -> String   // Off, Daily, Weekly, Monthly, Yearly
  public static func fromName(_ from: RepeatRule.From) -> String       // Its day, When it's done
  public static func endsName(_ ends: Ends) -> String                  // Never, On a date
  public static let title = "Repeat", untitled = "Untitled", done = "Done", everyLabel = "Every", fromLabel = "From",
    endsLabel = "Ends", endsOn = "Ends on", onTheseDays = "On these days", everyHowMany = "Every how many"
}

// TodoIndex:
/// The open to-do's current repeat, whole (`repeatsIn`: of two naming one to-do, the later that reads wins). A record
/// that does not read (`TodoRepeat.init?`) is not in force.
public func todoRepeat(of taskId: String) -> TodoRepeat?
public func repeatRule(of taskId: String) -> RepeatRule?        // unchanged signature: `todoRepeat(of:)?.rule`

// Command:
/// `{ type, taskId, repeat, today, at }` (`todo-repeat.tsx:73`); `repeat` is `null` for off; `at` as `isoTime`.
public static func setTodoRepeat(taskId: String, repeat: RepeatEditor.Sent, today: LocalDate, at: Date) -> JSONValue
```

  The index's three trash-stamp reads (`TodoIndex.swift:90`, `:125`, `:189`, each `page.trashedAt?.isEmpty ?? true`)
  become `!page.isInTrash`. `LocalDate.init?(year:month:day:)`: nil outside years 1 to 9999 or a day the month does not
  have; it writes the four-two-two digits itself (no formatter).

- [ ] **Step 1: Write the failing tests** (Swift Testing, the Core):
  - `RepeatEditorRulesTests.the_rule_after_each_edit_is_the_webs`: every `repeats/editor.json` case (`cases.count == 24`);
    the edit read as `Edit` (`every` `"off"` → `.every(nil)`; an `interval` whose JSON number is not a whole number →
    `RepeatEditor.interval(from: token) == nil` and the case's `rule` absent; an `until` that is not a date → absent);
    `JSON.write(ruleAfter(repeat, edit, today: today)?.json)` equals the case's `rule` written, absent as nil.
  - `RepeatEditorRulesTests.fields_and_week_order_are_the_webs`: every `repeats/fields.json` case (8): `Fields.of(repeat)`'s
    every, interval, shows-weekdays, from, ends and until as the case's (`until` `""` as nil); `weekOrder` as the case's.
  - `RepeatEditorRulesTests.the_menu_label_is_the_webs`: every `repeats/words.json` case's `menuLabel` ==
    `menuLabel(rule:title: "x")`; `menuLabel(rule: nil, title: "Pack")` `Repeat…`; `menuLabel(rule: nil, title: " \t")`
    nil; `menuLabel(rule: nil, title: "\u{3000}")` nil (JavaScript's whitespace); with a rule and a blank title, the
    rule's label.
  - `RepeatEditorRulesTests.every_reads_only_a_whole_number_of_decimal_digits`: `interval(from:)` for `"12"` 12, `" 3 "` 3,
    `"007"` 7, `"٣"` 3, `"0"` 0, `"1000"` 1000; nil for `""`, `"2.5"`, `"-1"`, `"+1"`, `"1,000"`, `"1e3"`, `"abc"`,
    `"½"` (numeric, not decimal), `"Ⅻ"`.
  - `RepeatEditorRulesTests.the_value_reads_the_to_do_and_its_repeat`: on `TestWorkspace` worlds today Thursday
    2026-11-26: an open `Take out the bins` repeating weekly from slot `2026-11-26`: `title`, `fields.every == .week`,
    `weekdays.map(\.letter) == ["S","M","T","W","T","F","S"]`, only Thursday on and not enabled, `untilFrom ==
    2026-11-26`, `nextLine == "Next Thu, Dec 3"`; with `weekStartsOnMonday`, letters `["M","T","W","T","F","S","S"]`; a
    blank title `Untitled`; a done to-do and an unknown id nil; `weekdays(toggling: 1) == [4, 1]`, and on `[1, 4]`
    `weekdays(toggling: 4) == [1]`.
  - `RepeatEditorRulesTests.the_notice_for_no_receipt_is_the_servers_words`: `.off` `Repeat off`; weekly interval 2 on `[1,
    4]` `Repeats every 2 weeks on Mon, Thu`; daily 5 from done `Repeats every 5 days, from when it's done`.
  - `RepeatEditorRulesTests.fields_while_a_change_is_out`: `Fields.of(.off, slot:)` every nil; a weekly rule from its day
    with no weekdays on a Thursday slot: `daysOn == [4]`, `showsWeekdays`.
  - `RepeatScheduleTests.the_next_line_is_the_webs`: every `repeats/next.json` case (12), `nextLine` equal.
  - `RepeatScheduleTests.the_walk_stops_at_forty_thousand_steps`: daily, interval 1, start `2026-01-01`, `after`
    `2200-01-01`: nil, `walked == 40_000`; a weekly walk on three days: `walked <= 120_000`.
  - `RepeatScheduleTests.a_month_keeps_its_day_where_it_can`: monthly from `2026-01-31`: after `2026-01-31` →
    `2026-02-28`, after `2026-02-28` → `2026-03-31`; yearly from `2028-02-29` after it → `2029-02-28`.
  - `RepeatActionTests.the_commands_are_written_as_the_web_writes_them`: `Fixtures.repeatActionNames().count == 5`; for
    each, `JSON.write(Command.setTodoRepeat(taskId:repeat: Sent(action["repeat"]), today:, at: <parsed>))` ==
    `JSON.write(action)`; for each applied case but `weekdays-of-the-slots-day-alone-stored-as-none`,
    `RepeatEditor.notice(sent) == receipt.message`; for that one, `after`'s record has no `weekdays`; the Undo marker's
    operation `cmd-<name>` at `after`'s revision; the refused case's `refusal == "Reopen it first"`.
  - `TodoIndexRepeatTests.the_record_is_read_whole`: `todoRepeat(of: "bins")` equals the record's fields;
    `repeatRule(of:)` equals its `rule`; of two records naming one open to-do the later wins; a later one that does not
    read leaves the earlier.
  - `TodoIndexRepeatTests.a_record_without_its_days_is_not_in_force`: a readable rule with no `slot`: `todoRepeat` and
    `repeatRule` nil (Corrections).
  - `TodoIndexRepeatTests.an_empty_trash_stamp_is_live_at_each_of_the_three_reads` (exempt from red: the fold changes no
    answer; green at once): a template page stamped `""` lends its ancestors; a draft page stamped `""` is read; a page
    stamped `""` holds rows; each stamped `"2026-11-20T…"` does none of those.
  - `RepeatTests.words_are_the_webs` reads `menuLabel` too (`cases.count == 8` unchanged).
  Core: `swift test`. Expected: fails to compile (the accepted red). Commit `test(native): a repeat read whole, its
  schedule, the editor's rules and set-todo-repeat (red)`.
- [ ] **Step 2: Counts before**, then implement. `swift test`. Expected: pass; the count before plus the tests above.
  Write both under "Decisions made while building", "Task 3".
- [ ] **Step 3:** The app's unit tests in full; the Mac Catalyst build. Then, **alone, inside the lock**, the typing
  budget twice and the Tasks reading's measurement once on this commit; then the same three on the task's start commit
  (the index without the records kept whole), in the same sitting. Expected: pass; every median under its limit (10.56,
  4.0065). Write both trees' medians, the Tasks reading's `Open` and `Upcoming` medians and the date under "Cost,
  measured", "### Task 3". A Tasks reading at `Open` over 150 ms, or a budget median over its limit on this commit
  alone and not on the start commit, stops the plan here for the controller.
- [ ] **Step 4: Commit** `feat(native): a repeat read whole with its schedule, the editor's rules and set-todo-repeat`.

### Task 4: Core: a Tasks row's `repeatLabel`, its menu with the third group, and `RowAction.editRepeat`

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskLists.swift` (`Row.repeatLabel`, `menu(of:)`),
  `…/DaythreadCore/RowMenu.swift` (`RowAction.editRepeat`), `…/DaythreadCore/Command.swift` (`forRow`: nil),
  `…/DaythreadCore/RowNotice.swift` (`text`: `""`), `…/Tests/DaythreadCoreTests/TaskListsTests.swift`,
  `…/Tests/DaythreadCoreTests/TaskMenuTests.swift`, `…/Tests/DaythreadCoreTests/TaskWordsTests.swift` (its memberwise
  `Row` gains `repeatLabel: nil`), `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksViewController+Actions.swift`
  (`case .editRepeat` beside `.planForTodayButton`: `sayNotDone()`; Corrections)

**Interfaces:**
- Consumes: Task 3 (`RepeatEditor.menuLabel`).
- Produces:

```swift
// RowAction gains: case editRepeat     // `Repeat…`: the screen presents the editor; never sent (`Command.forRow` nil)

// TaskLists.Row gains, after `repeatName`:
/// `Repeat…` or `Repeat · Every week…` (`RepeatEditor.menuLabel(rule: index.repeatRule(of:), title:)`); nil when it does
/// not repeat and its title is blank (unreachable in a list, Corrections).
public let repeatLabel: String?

// TaskLists:
/// The row's menu: its key's menu (`menus[row.menuKey]`, or `RowMenu.tasks(…)` for that key when these lists have
/// none), then the third group, untitled, holding `Repeat…` (`repeatLabel`, action `.editRepeat`) when `repeatLabel` is
/// not nil; `more` gains that item after `Pick date…`; `swipe` unchanged. Built when asked (a menu opening), never
/// stored per row.
public func menu(of row: Row) -> RowMenu
```

- [ ] **Step 1: Write the failing tests:**
  - `TaskListsTests.the_lists_are_the_webs` also reads `repeatLabel` per row (`shown.repeatLabel ==
    expected["repeatLabel"]?.stringValue`).
  - `TaskMenuTests.a_rows_menu_holds_repeat_in_its_third_group`: on `tasks/lists.json`'s `today-in-document-order`:
    `Take out the bins`' `menu(of:)` groups' titles `[nil, "Another day", nil]`, its last group's items
    `[("Repeat · Every week…", .editRepeat, destructive false)]`; `Pack the bag`'s `Repeat…`; its `more` titles `["Tomorrow
    · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Repeat…"]`; its `swipe` equal to
    `menus[row.menuKey]!.swipe`; the first two groups equal to `menus[row.menuKey]!.groups`.
  - `TaskMenuTests.the_four_menus_by_key_are_unchanged`: `lists.menus` holds no `.editRepeat` item.
  - `RowCommandTests.edit_repeat_sends_nothing`: `Command.forRow(.editRepeat, …) == nil`; `RowNotice.text(after:
    .editRepeat, …) == ""`.
  Core: `swift test`. Expected: fails to compile. Commit `test(native): a Tasks row's Repeat… in its menu's third
  group (red)`.
- [ ] **Step 2:** Implement. Core: `swift test`; the app's unit tests in full (the app compiles with the placeholder
  case; nothing it draws changes: `TasksListTests` and `TasksActionTests` at their counts); the Mac Catalyst build.
  Expected: pass.
- [ ] **Step 3: Commit** `feat(native): a Tasks row's repeat label and its menu with Repeat…`.

### Task 5: UI: `AppModel.change`, with `plan` moved onto it (behaviour unchanged)

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/AppModel.swift` (`Changed`, `change`, `plan`)
- Create: `native/Tests/AppModelChangeTests.swift`
- Not modified (byte for byte): `native/Tests/TasksActionTests.swift`, `DayFactsActionTests.swift`

**Interfaces:**
- Consumes: `handOverHisWords`, `performWaited`.
- Produces:

```swift
/// What a change came to, and the published number of the state holding the answer (§17.5's hold waits for a reading
/// at or past it); nil when not done.
public struct Changed: Sendable, Equatable {
  public let acted: RowActed
  public let published: Int?
}

extension AppModel {
  /// §17.9: his words handed over, `still()`, the to-do in the drawn workspace, `performWaited(command, notOvertaking:,
  /// owner:)`, then `.done(text: notice(answer.receipt), operationId:)` with `answer.published`. `.notDone` and nil
  /// otherwise (another owner, `still` false, no such to-do, refused, failed, not sent). `notice` is handed the receipt,
  /// nil for an `already-applied` answer.
  public func change(
    _ command: JSONValue, taskId: String, notOvertaking pageId: String?, owner: String,
    notice: (JSONValue?) -> String, still: @MainActor () -> Bool
  ) async -> Changed
  // `plan(_:on:notOvertaking:owner:notice:still:)`: signature unchanged; its body
  //   `await change(Command.planTask(taskId:date:from: nil, today: today), taskId:, notOvertaking:, owner:,
  //   notice: { _ in notice }, still:).acted`, `today` read first as now.
}
```

- [ ] **Step 1: Counts before**: `TasksActionTests`, `DayFactsActionTests`; under "Decisions made while building",
  "Task 5".
- [ ] **Step 2: Write the failing tests** (`AppModelChangeTests`, hosted, `@MainActor`, `TasksScreen.harness()`; the
  command `Command.planTask(taskId: "read", date: 2026-11-26, from: nil, today: 2026-11-26)` unless said; answers
  scripted after `engine.settled()`):
  - `change_answers_the_published_number_of_the_state_holding_the_answer`: answered `applied(changes(from: 1, to: 2,
    …), receipt: {"message": "Planned"})`: `changed.published == n` with `n` such that `h.model.state.published >= n`
    and the first state numbered `n` or more draws the answer (its workspace's revision 2); `changed.acted ==
    .done(text: "notice", operationId: <the op>)` with `notice` `{ _ in "notice" }`.
  - `the_notice_is_handed_the_receipt`: the closure records its argument: `["message": "Planned"]` as sent.
  - `an_already_applied_answer_hands_the_notice_no_receipt`: `.outcome(.alreadyApplied(owner: "one"))` then what the
    engine asks next (read `SyncEngine+Outbox.swift:198, 532` first and script that: a full copy at revision 2): the
    closure handed nil; `.done`.
  - `still_false_sends_nothing`: `still` false: `Changed(acted: .notDone, published: nil)`; then `turns()`:
    `server.sent` holds no `plan-task`.
  - `a_to_do_not_drawn_sends_nothing`: taskId `nope`: `.notDone`, nil, nothing sent.
  - `a_refusal_is_not_done_with_no_number`: `.outcome(.refused(…))`: `.notDone`, nil.
  - `his_words_go_before_the_command`: a line typed on today's page (as `TasksActionTests`' `Answer.typed` makes it)
    and its save answered: `server.sent` types `["save-editor", "plan-task"]`.
  App unit test command with `AppModelChangeTests`. Expected: fails to compile. Commit `test(native): AppModel.change
  answers the state holding the answer (red)`.
- [ ] **Step 3:** Implement. `AppModelChangeTests`, `TasksActionTests`, `DayFactsActionTests`, the app's unit tests in
  full, the Mac Catalyst build. Expected: pass; the two unmodified suites at their Step 1 counts.
- [ ] **Step 4: Commit** `feat(native): AppModel.change, plan's generic step, answering the published number`.

### Task 6: UI: the reading's plumbing: `TasksSheet`, `TasksReading`, and the reader's `ReadAt`

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksReading.swift`, `native/Tests/TasksSheetReadingTests.swift`
- Modify: `…/DaythreadUI/OffMainReader.swift` (`applied`'s third argument; `moved`), `…/DaythreadUI/TasksViewController.swift`
  (`TasksAsked.sheet`, the reader's types and adapter, `sheet`, `sheetReading`), `…/DaythreadUI/CalendarViewController.swift`
  (its `applied` closure takes a third argument it ignores), `native/Tests/OffMainReaderTests.swift` (the closure's
  third argument; two tests), `native/Tests/DayScreenFixtures.swift` (`changes(…, todoRepeats:)`, Corrections)
- Not modified (byte for byte): `native/Tests/TasksScreenTests.swift`, `TasksActionTests.swift`, `TasksListTests.swift`,
  `CalendarScreenTests.swift`, `AppTabBarTests.swift`, `TasksFixtures.swift`

**Interfaces:**
- Consumes: Task 3 (`RepeatEditor.Value.of`), `Workspace.weekStartsOnMonday`.
- Produces:

```swift
// TasksReading.swift
/// A sheet over the Tasks screen whose reading rides on the lists' (§17.8). 1e.3b adds `.blockerPicker(taskId:)`.
enum TasksSheet: Equatable, Sendable { case repeatEditor(taskId: String) }
/// That sheet's part of a reading: nil value, the to-do gone or not open (the editor closes).
enum TasksSheetReading: Equatable, Sendable {
  case repeatEditor(RepeatEditor.Value?)
  /// Off the main actor, from the reading's index.
  static func of(_ sheet: TasksSheet, index: TodoIndex, today: LocalDate, weekStartsOnMonday: Bool) -> TasksSheetReading
}
struct TasksReading: Sendable {
  let lists: TaskLists
  let sheet: TasksSheetReading?
}

// OffMainReader:
//   applied: @MainActor (_ lists: Lists, _ owner: String?, _ readAt: ReadAt) -> Void   // the reading's state
//   init(model:read:applied:needsUpdate:moved:), moved: @escaping @MainActor (_ readAt: ReadAt) -> Void = { _ in }
//   `returned`'s `.unchanged` branch: after `shown` moves (only when it did), `moved(readAt)`.

// TasksViewController:
//   struct TasksAsked { let view; let held; var sheet: TasksSheet? = nil }    // `var` with a default: the memberwise
//                                                                              // init keeps its two-argument form
//   typealias ReadAt = OffMainReader<TasksAsked, TasksReading>.ReadAt
//   private(set) lazy var reader: OffMainReader<TasksAsked, TasksReading>      // read: readReading; applied: the
//                                                                              // lists as now, then the sheet's part
//   /// The five-argument `read` (unchanged), then the sheet's reading from the same index, off the main actor.
//   @concurrent nonisolated static func readReading(
//     _ from: OffMainReader<TasksAsked, TasksReading>.ReadFrom, _ previous: TodoIndex?, _ read: Read) async
//     -> (TodoIndex, TasksReading)
//   /// The sheet whose reading is asked; a change asks a reading (`setNeedsUpdateProperties()`).
//   var sheet: TasksSheet? { didSet }
//   /// The last sheet reading handed and the state it is of (applied, or moved on by a reading found unchanged).
//   private(set) var sheetReading: (reading: TasksSheetReading, readAt: ReadAt)?
//   `updateProperties` asks `TasksAsked(view:, held:, sheet: sheet)`; `accountChanged()` sets `sheet = nil` and
//   `sheetReading = nil`. `shown`'s forward and `ReadFrom` are unchanged.
```

**Overruled in review (Task 6's round):** as built, `TasksReading.sheet` is `TasksReading.Sheet { asked; reading }?`
(the sheet the reading was asked for beside its reading) and `sheetReading` is `(sheet: TasksSheet, reading:
TasksSheetReading, readAt: ReadAt)?`, kept only for the sheet open now (Decisions, Task 6, "The review's round").

- [ ] **Step 1: Counts before**: the six suites named "not modified" and `OffMainReaderTests`; under "Decisions made
  while building", "Task 6".
- [ ] **Step 2: Write the failing tests:**
  - `OffMainReaderTests`: the harness's `applied` records `Applied(lists:owner:readAt:)`; its existing ten tests keep
    their assertions on `lists` and `owner`. New:
    `applied_hands_the_reading_its_state`: asked and released: `applied.last?.readAt == reader.readAtNow` read in the
    ask's turn. `a_reading_found_unchanged_reports_the_state_it_moved_to`: applied once; an `offline`-only state; asked:
    soon `moved == [reader.readAtNow]`, `applied.count` unchanged.
  - `TasksSheetReadingTests` (hosted, `TasksScreen` over the Tasks world, its reader the screen's own unless said):
    - `a_sheet_asked_is_read_with_the_lists`: lists applied; `screen.sheet = .repeatEditor(taskId: "bins")`: soon
      `sheetReading?.reading == .repeatEditor(value)` with `value.fields.every == .week`, `value.nextLine == "Next Thu,
      Dec 3"`, `value.title == "Take out the bins"`, and `sheetReading?.readAt == screen.readAtNow`; `readingsApplied`
      one more; the lists still `today`'s.
    - `opening_and_closing_a_sheet_asks_a_reading_and_reuses_the_index`: a reader wrapping `readOffMain` that records
      `previous != nil`: `sheet` set: one reading more, lent an index; `sheet = nil`: one more, lent one.
    - `a_sheet_of_a_to_do_not_open_reads_nil`: `.repeatEditor(taskId: "garage")` (done): `.repeatEditor(nil)`;
      `"nope"`: the same.
    - `no_sheet_asked_hands_no_sheet_reading`: lists applied, `sheetReading == nil`.
    - `a_reading_found_unchanged_moves_the_sheets_state`: sheet read; an `offline`-only state: soon
      `sheetReading?.readAt == screen.readAtNow`, its reading unchanged, `readingsApplied` unchanged.
    - `an_account_change_forgets_the_sheet`: sheet read; the state under `two`: `sheet == nil`, `sheetReading == nil`.
  App unit test command with the two suites. Expected: fails to compile. Commit `test(native): a sheet's reading rides
  on the Tasks reading, with its state (red)`.
- [ ] **Step 3:** Implement. `git diff --stat <this task's start commit> --` the six "not modified" files prints nothing.
- [ ] **Step 4:** The two suites, the six, the app's unit tests in full, the Mac Catalyst build. Expected: pass; the six
  at their Step 1 counts; `OffMainReaderTests` 12. Then, inside the lock, the Tasks reading's measurement once:
  unchanged within the spread (this task adds nothing to a reading with no sheet asked); write it under "Cost,
  measured", "### Task 6".
- [ ] **Step 5: Commit** `feat(native): the Tasks reading carries a sheet's reading, and the reader hands its state`.

### Task 7: UI: the repeat editor, presented by the Tasks screen

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/RepeatEditorModel.swift`,
  `…/DaythreadUI/RepeatEditorView.swift`, `…/DaythreadUI/RepeatEditorController.swift`,
  `…/DaythreadUI/TasksViewController+Repeat.swift`, `native/Tests/RepeatEditorTests.swift`
- Modify: `…/DaythreadUI/TasksViewController.swift` (`repeatEditor`, `repeatNavigation` stored; the sheet's reading
  handed to the editor in `applied` and `moved`; `accountChanged()` dismisses it), `…/DaythreadUI/TasksViewController+Actions.swift`
  (`anchorRect(of:)` internal), `native/Tests/TasksFixtures.swift` (`TasksScreen.editor`, below),
  `docs/design/native-system.md` (the editor's strings, D36 to D39, D42, D47, D48, D50),
  `docs/plan/native-parity.md` (the commands list: `set-todo-repeat` from Tasks' editor; `:172` loses "repeat")

**Interfaces:**
- Consumes: Tasks 3, 5, 6; `ScreenNotice`, `RowNotice.notDone`, `undo(_:)`.
- Produces:

```swift
// RepeatEditorModel.swift
@MainActor @Observable
final class RepeatEditorModel {
  enum Phase: Equatable { case open, editingEvery, sending, awaitingShow(published: Int) }
  enum Row: Equatable { case repeat, every, weekdays, from, ends, endsOn, next }
  let taskId: String
  let owner: String
  private(set) var value: RepeatEditor.Value
  private(set) var phase: Phase
  /// The change out, drawn on its control until a reading shows the answer.
  private(set) var pending: RepeatEditor.Sent?
  /// The published number of the last reading handed.
  private(set) var shownAt: Int
  /// `Every`'s text: the shown interval, except while it is edited.
  var everyText: String
  /// `Fields.of(pending, slot:)` while a change is out, else `value.fields`.
  var shownFields: RepeatEditor.Fields { get }
  /// `value.weekdays` with `isOn` from `shownFields.daysOn` and the last one on not enabled.
  var shownWeekdays: [RepeatEditor.WeekdayToggle] { get }
  /// [.repeat], then, when `shownFields.every != nil && value.repeat != nil`: .every, .weekdays (when
  /// `shownFields.showsWeekdays`), .from, .ends, .endsOn (when `shownFields.ends == .onADate`), .next.
  var rows: [Row] { get }
  /// phase == .open and no action out.
  var controlsEnabled: Bool { get }
  /// The field: (.open or .editingEvery) and no action out. `Done` is always enabled.
  var everyEnabled: Bool { get }
  /// Set by the screen: send this edit.
  var onEdit: ((RepeatEditor.Edit) -> Void)?
  init(taskId: String, owner: String, value: RepeatEditor.Value, shownAt: Int, awaiting published: Int?,
       actionIsOut: @escaping @MainActor () -> Bool)
  /// A control changed: in .open, `onEdit(edit)`; in .editingEvery, `commitEvery()` only (one gesture never both
  /// commits the number and fires another control); otherwise nothing.
  func choose(_ edit: RepeatEditor.Edit)
  func beginEditingEvery()                       // .open → .editingEvery
  /// Ends the field's editing; `onEdit(.interval(n))` when its text reads a whole number 1…999 other than shown.
  func commitEvery()
  /// Ends the field's editing and returns that edit instead of sending it (the sheet going: sent once it has gone);
  /// otherwise `everyText` back to the shown interval, nil.
  func endEditingEvery() -> RepeatEditor.Edit?
  func sent(_ sent: RepeatEditor.Sent)           // → .sending, `pending`
  /// `.done` with `published`: .open at once when `shownAt >= published`, else .awaitingShow(published). `.notDone`:
  /// .open, `pending` nil, `everyText` the shown interval.
  func answered(_ changed: Changed)
  /// A reading handed: `value`, `shownAt`; `.awaitingShow(p)` with `published >= p` → .open, `pending` nil.
  func show(_ value: RepeatEditor.Value, at published: Int)
  /// A reading found unchanged: the same release, `value` kept.
  func shown(at published: Int)
}

// RepeatEditorController.swift
/// The editor's root: the form in a hosting controller; its navigation item `Repeat`, the subtitle `value.title`, and
/// one plain bar button `Done` (D38), read in `updateProperties` from the model.
final class RepeatEditorController: UIHostingController<RepeatEditorView> {
  static let popoverSize = CGSize(width: 320, height: 480)
  let editor: RepeatEditorModel
  var onDone: (() -> Void)?
  init(editor: RepeatEditorModel)
}

// RepeatEditorView.swift: a SwiftUI `Form` over `editor.rows` (§17.5's table): `Repeat` a menu `Picker` (Off, Daily,
// Weekly, Monthly, Yearly); `Every` a `TextField` (number pad, label `Every how many`, `@FocusState` calling
// `beginEditingEvery()` / `commitEvery()`) then `RepeatEditor.unit`; the seven `Toggle`s in the `.button` style in
// week order (letter shown, name as label, `isOn`, disabled when not `isEnabled`; group label `On these days`), a row
// until they do not fit, then two lines of four and three (`ViewThatFits`, D48); `From` and `Ends` menu `Picker`s;
// `Ends on` a compact `DatePicker` in `untilFrom…`; the section's footer `nextLine`. Every control is disabled unless
// `controlsEnabled` (the field: `everyEnabled`), each change through `editor.choose(_:)`; the number pad's keyboard
// toolbar holds `Done` (`commitEvery()`) in the form Step 1 settles.

// TasksViewController+Repeat.swift
extension TasksViewController: UIAdaptivePresentationControllerDelegate {
  /// §17.5: the value from the shown reading's index (`reader.shown`, under `appliedOwner` == the owner shown) by
  /// `RepeatEditor.Value.of(…, today: model.today, weekStartsOnMonday: shown.from.workspace.weekStartsOnMonday)`; nil
  /// says `Not done · your text is kept` and presents nothing. Held (`awaiting: readAtNow.published`) when
  /// `shown.readAt != readAtNow`. A `UINavigationController` (no large title) holding a `RepeatEditorController`,
  /// `.popover` from `anchorRect(of:)` in the list, `preferredContentSize` `popoverSize`; its
  /// `adaptiveSheetPresentationController`: detents `[.medium(), .large()]`, selected `.medium` (`.large` at the
  /// accessibility sizes, Questions 12), grabber shown, dimmed; this screen its presentation delegate. Then `sheet =
  /// .repeatEditor(taskId:)`. Nothing when something is presented or an action is out (the gate, silent).
  func presentRepeatEditor(for itemID: TaskLists.ItemID)
  /// The sheet's `Done`: a pending `Every` taken (`endEditingEvery()`), dismissed animated, the edit sent once gone.
  func closeRepeatEditor()
  /// A swipe down or a tap outside: the pending `Every` sent; the editor forgotten.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController)
  /// The editor's own guard (§17.9): no action out, a copy shown, the owner the editor was made under.
  func sheetStartable(owner: String) -> Bool
  /// `ruleAfter(editor.value.repeat, edit, today: model.today)`; nil sends nothing. Else, through `sheetStartable`
  /// (Questions 13) and `beginAction`: `editor.sent(sent)`, the notice's `Undo` withdrawn, `acting = taskId`, then
  /// `model.change(Command.setTodoRepeat(taskId:, repeat: sent, today:, at: model.now()), taskId:, notOvertaking:
  /// <the to-do's sourcePageId in model.workspace>, owner:, notice: { receipt's non-empty message, else
  /// RepeatEditor.notice(sent) }, still: { same owner, the to-do open in model.workspace, words or editor.value.repeat })`;
  /// then `endAction`, `acting = nil`, `editor.answered(changed)` (when it is still the one up), and the notice said as
  /// `send` says it (same owner and `inWindow`), its `Acted` recorded for `undo(_:)`.
  func sendRepeat(_ edit: RepeatEditor.Edit, editor: RepeatEditorModel)
}

// TasksViewController (class body): `private(set) var repeatEditor: RepeatEditorModel?`, `private(set) weak var
// repeatNavigation: UINavigationController?`. In `applied`: a `.repeatEditor(value)` sheet reading of the editor's
// to-do: nil value → dismissed animated, nothing sent or said, the editor and `sheet` forgotten; else
// `editor.show(value, at: readAt.published)`. In `moved`: `editor.shown(at: readAt.published)`. `accountChanged()`:
// the editor dismissed (animated) and forgotten before anything else; nothing sent.

// TasksFixtures.swift, TasksScreen:
//   /// The repeat editor presented over the screen, once presented (soon), its model and its controller.
//   func editor() async throws -> (model: RepeatEditorModel, controller: RepeatEditorController)
```

- [ ] **Step 1: The keyboard toolbar, on the simulator, first** (no red; a scratch branch of its own, not merged, its
  record written here). A Debug-only scratch: `RepeatEditorView`'s `Every` field alone in a `Form` in a
  `UIHostingController` in a `UINavigationController`, presented from the Tasks screen as a popover adapted to a sheet,
  and a scratch UI test through `ui-test.sh` against 3747 that opens it from `Take out the bins` (a hidden scratch
  button or a launch argument of the scratch build) and taps the field. Measured on the real screen, its frame read from
  the accessibility tree: does a `Done` stand over the number pad with `ToolbarItemGroup(placement: .keyboard)`? Yes:
  that form. No: the fallback, `EveryField: UIViewRepresentable` around a `UITextField` (`.numberPad`, label `Every how
  many`) whose `inputAccessoryView` is a `UIToolbar` with a flexible space and a plain `Done`; its editing events call
  the same model methods. Screenshots light and dark kept as the record. Write which form, with what was measured,
  under "Decisions made while building", "Task 7", and set Steps 2 and 3 to it.
- [ ] **Step 2: Write the failing tests** (`RepeatEditorTests`, hosted, `@MainActor`, through `TasksScreen` over the
  Tasks world (`bins` weekly from Thursday 2026-11-26; `pack` none; `pack` and `bins` given `sourcePageId`
  `day:2026-11-26` by `changing`), the editor opened by `screen.presentRepeatEditor(for: tasks.item(…))` once the lists
  are applied; each answer scripted after the earlier calls were sent; readings held where said by a reader of the
  test's (`HeldReadings`' pattern, released by number once asked); `tasks.close()` dismisses first):
  - `presented_filled_from_the_shown_reading`: `bins`: soon `presentedViewController` a `UINavigationController` whose
    root is a `RepeatEditorController`; `modalPresentationStyle == .popover`; `preferredContentSize == CGSize(width:
    320, height: 480)`; `popoverPresentationController?.sourceView === list.collectionView` and its `sourceRect ==
    list.sourceRect(of: item)`; `adaptiveSheetPresentationController.detents` identifiers `[.medium, .large]`,
    `selectedDetentIdentifier == .medium`, `prefersGrabberVisible`; navigation item `title == "Repeat"`, `subtitle ==
    "Take out the bins"`, `rightBarButtonItem?.title == "Done"`, `.style == .plain`; `model.phase == .open`,
    `model.value.fields.every == .week`, `screen.sheet == .repeatEditor(taskId: "bins")`.
  - `at_the_accessibility_sizes_it_starts_large`: the screen at `.accessibilityExtraExtraExtraLarge`:
    `selectedDetentIdentifier == .large`.
  - `presented_held_when_the_shown_reading_is_older`: readings held; an `offline`-only state drawn and its reading held:
    presented: `phase == .awaitingShow(published: readAtNow.published)`, `controlsEnabled == false`; the reading
    released: soon `.open`.
  - `a_to_do_not_open_in_the_shown_reading_presents_nothing`: `pack` ticked (held, drawn done, its reading applied):
    `presentRepeatEditor(for: pack)`: `presentedViewController == nil`, the notice `Not done · your text is kept`.
  - `the_forms_rows_follow_the_rule`: `pack`: `rows == [.repeat]`; `bins`: `[.repeat, .every, .weekdays, .from, .ends,
    .next]`; a world whose `bins` repeats from when it's done with an end: `[.repeat, .every, .from, .ends, .endsOn,
    .next]`.
  - `a_change_sends_after_his_words_naming_the_to_dos_own_page`: a line typed on today's page, its save held; `pack`'s
    editor, `choose(.every(.week))`: `phase == .sending`; the save answered; soon `server.sent` types
    `["save-editor", "set-todo-repeat"]` and the last written exactly
    `{"type":"set-todo-repeat","taskId":"pack","repeat":{"every":"week","interval":1,"from":"schedule"},"today":"2026-11-26","at":"2026-11-26T12:00:00.000Z"}`.
  - `two_edits_in_quick_succession_the_second_waits_for_the_first_shown` (R1, §17.11): `bins`, readings held from here;
    `beginEditingEvery()`, `everyText = "2"`, `commitEvery()`: the rule `{"every":"week","interval":2,"from":"schedule"}`
    sent; answered (`todoRepeats` with interval 2, receipt `Repeats every 2 weeks`): soon `phase ==
    .awaitingShow(published: n)`; `choose(.weekdays([4, 5]))`: nothing sent (`turns()`, `server.sent.count` unchanged),
    phase unchanged; the reading released: soon `.open`, `value.fields.interval == 2`; `choose(.weekdays(
    value.weekdays(toggling: 5)))`: sent `{"every":"week","interval":2,"from":"schedule","weekdays":[4,5]}`.
  - `a_reading_of_the_answers_state_handed_before_the_answer_releases_it_at_once` (Review Focus 2), on the model
    alone, since the order of the state's reading and `change`'s return cannot be held from a test: an editor model
    in `.sending` (`sent(_:)`), `show(value, at: 7)`, then `answered(Changed(acted: .done(text: "x", operationId:
    "op"), published: 7))`: `phase == .open`, `pending == nil`; with `show(value, at: 6)` first instead:
    `.awaitingShow(published: 7)`, then `shown(at: 7)`: `.open`.
  - `an_answer_whose_reading_finds_nothing_new_releases_the_form` (Review Focus 1): an `already-applied` answer to
    `choose(.every(.day))`, then the copy the engine loads next scripted equal to the workspace the editor already
    shows (read `SyncEngine+Outbox.swift:198, 532` for what it asks): soon `.open` (by `moved`; `readingsApplied`
    unchanged), the notice `Repeats every day` (the fallback).
  - `a_refusal_releases_the_form_at_once_unchanged_and_says_not_done`: refused (`Reopen it first`): `.open` at once,
    `pending == nil`, `shownFields == value.fields` (every `.week`), the notice `Not done · your text is kept` with no
    `Undo`.
  - `while_every_is_edited_every_other_control_is_held`: `beginEditingEvery()`: `phase == .editingEvery`,
    `controlsEnabled == false`, `everyEnabled == true`, the controller's `Done` enabled.
  - `a_control_tapped_while_every_is_edited_only_ends_the_editing`: `everyText = "3"`, `choose(.from(.done))`: one
    send, the interval 3 rule; no `from`.
  - `the_toolbars_done_commits_once`: `everyText = "12"`, `commitEvery()`: one send, interval 12; `everyText = "1"`
    (the stored) and `commitEvery()` on a fresh editor: nothing sent.
  - `an_empty_or_out_of_range_every_shows_the_stored_value_and_sends_nothing` (Review Focus 3): for each of `""`, `"0"`,
    `"1000"`, `"2.5"`, `"-1"`, `"1,000"`, `"abc"`: `beginEditingEvery()`, the text, `commitEvery()`: `everyText ==
    "1"`, `phase == .open`, nothing sent, no notice.
  - `closing_with_every_focused_commits_once_after_the_sheet_is_gone`: `everyText = "4"`; `screen.closeRepeatEditor()`:
    soon `presentedViewController == nil`, then one send, interval 4; its answer (receipt `Repeats every 4 weeks`): the
    Tasks notice says it with `Undo`. Again by `presentationControllerDidDismiss` (a swipe down): the same.
  - `a_change_is_said_with_undo_and_undo_undoes_it`: `choose(.every(.day))` answered `Repeats every day`: the notice
    `Notice(text: "Repeats every day", kind: .done, undoing: op)`; the editor closed; `tasks.undo()`: sent
    `{"type":"undo","targetOperationId":"<op>"}`, answered: `Undone`.
  - `a_second_change_withdraws_the_first_ones_undo`: two changes answered: the notice offers the second's `Undo` only.
  - `a_reading_saying_the_to_do_is_no_longer_open_closes_it_sending_nothing`: `pack`'s editor; a state with `pack`
    done (made elsewhere): soon nothing presented, `screen.repeatEditor == nil`, `screen.sheet == nil`; `turns()`:
    nothing sent, no notice.
  - `an_account_change_closes_it_and_every_control_does_nothing`: `bins`' editor, its model kept; the state under `two`:
    soon nothing presented; `model.choose(.every(.day))` and `screen.sendRepeat(.every(.day), editor: model)`: nothing
    sent, no notice.
  - `its_rule_changed_elsewhere_is_read_again`: a state whose `bins` repeats every 3 weeks: soon `value.fields.interval
    == 3`, `everyText == "3"`, `phase == .open` throughout.
  - `while_another_action_is_out_the_controls_are_held`: `model.beginAction(for: other)`: `controlsEnabled == false`,
    `everyEnabled == false`; ended: both true.
  - `ends_on_a_date_after_midnight_counts_from_the_new_today` (Review Focus 4): the clock to 2026-11-27 00:00:01 UTC,
    `checkToday()`, the reading of the new today applied; `choose(.ends(.onADate))` on `bins`: sent `"until":"2026-12-25"`
    and `"today":"2026-11-27"`.
  - `a_week_starting_on_monday_orders_the_toggles_from_monday` (Review Focus 5): a world with `weekStart` 1:
    `shownWeekdays.map(\.name).first == "Monday"`, `.last == "Sunday"`.
  App unit test command with `RepeatEditorTests`. Expected: fails to compile. Commit `test(native): the repeat editor,
  its sends, its hold and its sheet (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: every string of the editor where it shows; D36 (sent and waited,
  the hold), D37 (`Every` committed once), D38, D39, D42, D47 (`Ends on` from the later of its day and today), D48,
  D50; the editor closing on an account change and when its to-do is no longer open. `native-parity.md`'s commands
  list and `:172`.
- [ ] **Step 4:** `RepeatEditorTests`; then, each a change not committed: the hold off (`answered` opens at once) fails
  the R1 test; `moved` not handed to the editor fails Review Focus 1's; the release check at `answered` removed fails
  Review Focus 2's (recorded). The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: The look, on the real screen** (a scratch UI test, not committed, through `ui-test.sh` against 3747,
  which writes nothing: the editor opened on `Take out the bins` and on a to-do with no repeat by a scratch way in, as
  Step 1, then `Done` with nothing changed; the server's `todoRepeats` read before and after, equal). Screenshots kept
  for the controller: compact width at the default size and at `accessibilityExtraExtraExtraLarge` (launch argument),
  light and dark, the medium detent and the large; the `Repeat` picker's menu open; the keyboard and its `Done`. The
  popover at regular width is **not shown** (the one simulator is an iPhone and does not turn the app); its presentation
  is the hosted test's. Each described plainly under "Decisions made while building", "Task 7": the web's phone sheet
  in arrangement (title over the to-do's words, the rows in order, the footer), what the largest size draws (the
  toggles in two lines), anything that cannot be told apart. Inside the lock after: `content_size large`, `appearance
  light`.
- [ ] **Step 6: Commit** `feat(native): the repeat editor, sent and waited for change by change, held until it shows the
  answer`.

### Task 8: UI: `Repeat…` in its four ways in, and the repeat mark as a control

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/TasksList.swift` (`offeredMenu`, the cell's `menu`: `lists.menu(of:)`),
  `…/DaythreadUI/TaskRowView.swift` (the mark a button, its own element, beside `⋯`), `…/DaythreadUI/TaskRowLook.swift`
  (`repeatItem`, `markEnabled`, `repeatMarkWidth(glyph:)`, `spoken`), `…/DaythreadUI/TasksViewController+Actions.swift`
  (`choose`: the third group matched on its action; `.editRepeat` presents; `presentMore` from `menu(of:)`),
  `native/Packages/DaythreadCore/Sources/DaythreadCore/TaskLists.swift` (`Row.spoken`, Corrections),
  `…/Tests/DaythreadCoreTests/TaskListsTests.swift` (`:218-231`), `native/Tests/TasksFixtures.swift`
  (`TasksScreen.choose` from `menu(of:)`), `native/Tests/TasksActionTests.swift` (`firstItem` from `menu(of:)`; tests
  added), `native/Tests/TasksListTests.swift`, `native/Tests/TaskRowLookTests.swift` (`:35`),
  `native/Tests/TasksVoiceOverTests.swift`, `docs/design/native-system.md` (`Repeat…`, the mark's row: a button),
  `docs/plan/native-parity.md` (the Tasks row: D16 goes; D36 to D39, D42, D45 to D50)

**Interfaces:**
- Consumes: Tasks 4 and 7.
- Produces:

```swift
// TaskLists.Row: `public var spoken: String` (`under …`, the words, the tag, `Not today` in Upcoming, `Blocked by …`;
// never the repeat's name): replaces `spoken(showingRepeat:)`.

// TaskRowLook:
/// The menu's `Repeat…` item (the last group's, action `.editRepeat`), which the mark's tap chooses; nil when none.
func repeatItem(of menu: RowMenu) -> RowMenu.Item?
/// The mark's button is enabled when the row's actions are.
var markEnabled: Bool { actionsEnabled }
/// The mark's target width: the `repeat` glyph at the footnote's size and `moreInset` each side (D46).
static func repeatMarkWidth(glyph: CGFloat) -> CGFloat     // glyph + 2 * moreInset
var spoken: String { row.spoken }

// TaskRowView: when `showsRepeat`, a `Button` before `more` in the row's HStack (Questions 10): the `repeat` symbol at
// `.footnote` in the tertiary colour, padded `moreInset` each side, `.frame(minHeight: 44)`, aligned `.wordsLine` at
// its centre plus `halfCap` (as `more`); `.disabled(!look.markEnabled)`; label `row.repeatName`; its action
// `choose(item)` with `look.repeatItem(of: menu)`. The tag's `marks` keep the tag and ` · Not today` only.

// TasksViewController.choose: the menu is `lists.menu(of: shownRow)`; an item whose action is `.editRepeat` is held
// when that menu holds an item of that action (its title not compared); every other item as now. `.editRepeat` →
// `presentRepeatEditor(for: itemID)`.
```

- [ ] **Step 1: Write the failing tests:**
  - `TasksListTests.the_context_menu_holds_repeat_in_its_third_group`: `bins`' `contextMenu(of:)` children: two inline
    menus and `Another day` as now, then an inline menu of one action titled `Repeat · Every week…`; `pack`'s `Repeat…`.
  - `TasksListTests.the_custom_actions_end_with_repeat`: `look.customActions(of: lists.menu(of: row)).map(\.title).last
    == "Repeat…"` for `pack`; none for a held row.
  - `TasksListTests.the_marks_target_is_drawn_44_tall_and_its_glyph_plus_eight_each_side`: `bins` drawn (the
    `ListDrawing` and `Ink` helpers), at the default size and at `accessibilityExtraExtraExtraLarge`: the row at least
    44 points tall; on the band of the words' first line, the mark's ink and `⋯`'s ink stand at least `2 * moreInset -
    2` points apart (the glyphs' side bearings) and the mark's ink starts at least `moreInset` after the tag's at the
    default size; the mark's ink vertical middle within the words' first line band at both sizes.
  - `TaskRowLookTests`: `drawn(bins).spoken == "Take out the bins"` (was with `, Repeats every week`);
    `drawn(bins).repeatItem(of: lists.menu(of: bins))?.action == .editRepeat`; `markEnabled` false for a held row and
    while `actionsEnabled` is false.
  - `TasksActionTests.repeat_chosen_presents_the_editor`: `tasks.choose("Repeat…", on: "pack")`: soon a
    `RepeatEditorController` for `pack` presented.
  - `TasksActionTests.more_holds_another_day_pick_date_and_repeat`: `presentMore(pack)`: the sheet's titles `["Tomorrow
    · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Repeat…", "Cancel"]`;
    `chooseInAlert("Repeat…", on: screen)`: soon the editor presented.
  - `TasksActionTests.repeat_from_a_menu_whose_title_changed_is_taken`: `pack`'s `Repeat…` item taken from the lists
    drawn; a state where `pack` repeats weekly applied (its label now `Repeat · Every week…`); `list.perform(oldItem, on:
    pack)`: soon the editor presented, no `Not done`.
  - `TasksActionTests.a_menu_item_of_another_title_still_needs_its_title`: a `Tomorrow · Fri 11/27` item kept across a
    midnight still says `Not done · your text is kept` (unchanged rule, now beside the new one).
  - `TasksActionTests.the_mark_chooses_repeat_through_the_one_entry_point`: `list.perform(look.repeatItem(of:)!, on:
    bins)`: the editor presented; with an action out: nothing, silent.
  - `TaskListsTests` (Core): `fence.spoken == "Paint the fence, Unscheduled, Blocked by Buy paint"`, `bins.spoken ==
    "Take out the bins"`, `plants.spoken == "Water the plants, Due, Not today"`, `boxes.spoken == "under Clean the
    garage, Sort the boxes"`.
  - `TasksVoiceOverTests` (on request): `Pack the bag`'s words' actions end `;Pick date…;Repeat…}`; a second test,
    `voiceover_is_handed_the_repeat_mark_as_a_button`: `Take out the bins`' cell hands four elements, the third
    `Repeats every week` with the button trait, then `Actions for Take out the bins`.
  App unit test command with `TasksListTests`, `TaskRowLookTests` and `TasksActionTests`; the Core's `swift test`.
  Expected: fails to compile. Commit `test(native): Repeat… in its four ways in, and the repeat mark a button (red)`.
- [ ] **Step 2:** Implement. In `native-system.md`: `Repeat…` and `Repeat · Every week…` where they show; the mark's
  rows (`:102`'s day page row unchanged, 1e.3c's; the Tasks row's mark a button, beside `⋯`, `Repeats every week`);
  D46, D49. `native-parity.md`'s Tasks row.
- [ ] **Step 3:** The app's unit tests in full; the Core's `swift test`; on request, `TasksVoiceOverTests` (its switch
  set and the app's accessibility put back); the Mac Catalyst build. Then, each a change not committed: `choose`
  matching the whole item fails `repeat_from_a_menu_whose_title_changed_is_taken`; the mark's padding removed fails the
  drawn test (recorded). Expected: pass.
- [ ] **Step 4: Commit** `feat(native): Repeat… from a Tasks row's menu, swipe, context menu and VoiceOver, and the
  repeat mark opens the editor`.

### Task 9: On the simulator against 3749, and the record

**Files:**
- Modify: `native/scripts/ui-test.sh` (the header's comment and its list: seven servers and two proxies on nine ports;
  `repeats_port=3749` beside the others; the port-in-use loop; `start repeats $repeats_port DAYTHREAD_AUTH=off`,
  `wait_for $repeats_port 200`; the seed's heredoc `REPEATS` after `CALENDAR`, writing its today to
  `$work/repeats-today`, checked equal to `$today` as the Calendar's is, echoing `ui-test: seeded the repeats on
  $repeats_port`; the `--serve` banner; `TEST_RUNNER_DAYTHREAD_REPEATS_SERVER_URL`), `native/UITests/Launch.swift`
  (`Words.nextDayLabel(_:adding:)`: `EEE, MMM d`, with `, yyyy` when that day's year is not today's: the app's footer),
  `native/README.md`, `docs/plan/native-parity.md`, `docs/design/native-system.md`, `PRODUCT.md`,
  `docs/plan/native-phase-1e3a.md` (Status)
- Create: `native/UITests/RepeatBlockerUITests.swift` (1e.3b adds its blocker tests to it), `tests/evidence/native-phase-1e3a/*.png`
- `endTheAppFirstWhenDone` and `restoreWhenDone` are copied into the class (1e.2's Question 19), its own
  `seedChangedBy`, the mark's page `repeats-seed-changed`.

**The seed** (3749, sign-in off, the 3748 seed's helpers exactly: `read`, `post`, `send`, `taskId`, `save`; `today` from
the workspace's zone): `ensure-day` for today; `add-task` on today's page (`plannedOn` today) `Repeat me` and `Stop
repeating`; `set-todo-repeat` on `Stop repeating`, `{ every: 'day', interval: 1, from: 'schedule' }`, `today`, `at` now;
`create-document` `Errands` (`pageId` `repeats-errands`); `add-task` `Errand 01` … `Errand 40` there. The seed reads
`workspace.todoRepeats` back and stops unless exactly one names `Stop repeating`. Nothing else; 1e.3b extends it
(§17.11).

- [ ] **Step 1: Write the UI tests** (`RepeatBlockerUITests`; expected words from `Wrapper.today()` and `Words`; every
  restore through `require` / `requireSoon`, the server's `todoRepeats` checked back: `Repeat me` with none, `Stop
  repeating` daily, interval 1, from its day, no end):
  - `test_repeat_from_the_menu_then_undo`: Tasks, `Repeat me`'s `⋯`, `Repeat…`: the editor's title `Repeat` and
    subtitle `Repeat me`; the `Repeat` picker, `Weekly`; the rows `Every`, `On these days`, `From`, `Ends` appear;
    `Done`; the notice `Repeats every week` with `Undo`; the row's mark `Repeats every week`; `Undo`: `Undone`, the mark
    gone; the server: no repeat on `Repeat me` (`requireSoon`).
  - `test_the_mark_opens_the_editor_and_off_stops_it`: `Stop repeating`'s mark (button `Repeats every day`): the editor
    with `Daily`; `Off`; `Done`; the notice `Repeat off`; no mark; restore.
  - `test_every_typed_and_committed_by_the_toolbars_done`: `Stop repeating`'s editor; `Every how many` tapped, its text
    replaced by `3`; the keyboard's `Done`: the field `3`, `days`; the footer `Next <Words.nextDayLabel(today, adding:
    3)>`; `Done`; the notice `Repeats every 3 days`; restore.
  - `test_a_weekday`: `Repeat me` to `Weekly`, then the toggle named `Words.fullWeekday(today, adding: 1)`: once shown,
    `Done`, the notice `Repeats every week on <the two days' short names, Sunday first>`; restore.
  - `test_ends_on_a_date`: `Stop repeating`'s `Ends`, `On a date`: `Ends on` appears; its button, then the system
    calendar's day 35 days on through the shared year-proof helper; the footer still a `Next …` line; restore.
  - `test_the_editor_as_it_looks`: screenshots: light, the editor from the mark (medium detent), the `Repeat` menu
    open, the large detent with `Ends on`, the keyboard and its `Done`, the row with its mark and `⋯`'s menu showing
    the third group, `More`'s sheet; dark, the editor; `accessibilityExtraExtraExtraLarge`, light, the editor at its
    large detent (the toggles in two lines) and the row (the mark beside `⋯`). A test that sets the appearance puts it
    back in a synchronous teardown block of its own.
- [ ] **Step 2:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/RepeatBlockerUITests`. Expected: pass
  at once; each test is then seen to fail once against the rule it pins turned the other way, a change not committed
  (`Repeat…` left out of the menu; the mark not a button; the toolbar's `Done` not committing; a weekday toggle sending
  its day alone; `Ends` sending no `until`), each failure recorded. Then `ui-test.sh` in full: every earlier UI test
  passes. Commit `test(native): the repeat editor on the simulator, by real touches`.
- [ ] **Step 3:** A defect found here in an earlier task's code is fixed with its own failing unit test first, in
  commits of its own.
- [ ] **Step 4:** The screenshots into `tests/evidence/native-phase-1e3a/`; each looked at and described plainly; whether
  the editor matches the web's phone sheet in arrangement (D38, D39, D48, D50), the mark (D46) and the menu (D49), what
  the largest size draws.
- [ ] **Step 5:** The documents: every string of the table above in `native-system.md` (checked against §17.14);
  `native-parity.md` (the Tasks row and the commands list); `native/README.md` (the server on 3749,
  `RepeatBlockerUITests`, the measurements); `PRODUCT.md`; this plan's Status. Inside the lock after: `content_size
  large`, `appearance light`, read back. Commit `docs(native): what phase 1e.3a holds, with screenshots`.

### Task 10: On his data

Nothing here is code, and Brian does the tapping: a repeat change writes to his real workspace, and those writes are
his to make. Nothing in Tasks 1 to 9 runs against production.

- [ ] A Debug build against production, signed in by him, beside the web's phone layout (`/tasks`): an account change
  (sign out, sign in as another) while Calendar shows, then Tasks: nothing of the last account's.
- [ ] (His to make) a repeat set in the app from `Repeat…`: the web shows the same rule, mark and next line; changed
  from the mark; turned off; `Undo`. VoiceOver on a row (the mark its own button after the words) and in the editor;
  the largest text size; the editor's hold felt as he changes two fields in a row on his year of data.
- [ ] **Rulings he may overrule** (§17.17 and this plan's Questions): D36 (each change sent and waited for, the form held
  until it shows the answer; the notice under the sheet), D42 (`Not done · your text is kept` for every refusal), D45
  (the day page's row has neither until 1e.3c), D37 (`Every` committed once when its editing ends, the other controls
  held meanwhile), D50 (the number pad's `Done`), D39 (a popover at regular width, a sheet with two detents on a phone),
  D38 (a plain `Done`), D46 (the mark's target), D48 (two lines of toggles at the accessibility sizes), D47 (`Ends on`
  from the later of its day and today), D49 (`Repeat…` in the swipe's `More`); R1 and R2; and Questions 10 (the mark
  beside `⋯` at every size), 12 (the large detent at the accessibility sizes), 13 (what a refused send says). Record
  the results here and set the Status line.

## Order and independence

- **Task 1 first, alone, as its own pull request** (it touches `src/` and deploys), from main as it is when this plan is
  merged (given by commit ID). No simulator (the Core's `swift test` only). Task 3 needs its fixture files; a builder of
  Task 3 is given the COMMIT ID of Task 1 as merged on main.
- **Tasks 2 and 5** are UI only and need nothing of Task 1: each can be built beside Task 1, from main as it is when
  this plan is merged. Both edit `AppModel.swift` (Task 2 the class body, Task 5 the row actions' extension at its end),
  so a merge of the two is by commit ID and takes both.
- **Task 3** is the Core: after Task 1, beside Tasks 2 and 5. It holds the simulator longest of the early tasks (the
  app's suite, then the typing budget twice and the Tasks reading on two trees, alone: about 40 minutes in one taking of
  the lock).
- **Task 4** needs Task 3 (Core); it edits one line of `TasksViewController+Actions.swift`.
- **Task 6** needs Tasks 2 and 3 (it edits the Tasks and Calendar screens Task 2 edits, and reads `RepeatEditor.Value`).
- **Task 7** needs Tasks 5 and 6; it can be built beside Task 4 (Task 7's screen side is a file of its own; both touch
  `TasksViewController+Actions.swift`, Task 4 one case, Task 7 `anchorRect`'s access: a merge by commit ID). Its Step 1
  (about 15 minutes) and Step 5 (about 20) run `ui-test.sh` against 3747, inside the lock.
- **Task 8** needs Tasks 4 and 7. **Task 9** needs all, and a main holding `claude/ui-tests-year-proof-days` (merged
  into the slice's branch by commit ID); its whole `ui-test.sh` holds the lock about 45 minutes. **Task 10** is his.
- **Every merge between tasks is named by commit ID**, never by branch name.
- **"Cost, measured" has one sub-heading per task** (`### Task 3, …`, `### Task 6, …`); **"Decisions made while
  building"** one entry per task, in task order; Task 9 sets the Status. Each task writes only its own section.
- **`docs/design/native-system.md`** is edited by Tasks 2, 7, 8 and 9 and **`docs/plan/native-parity.md`** by Tasks 7, 8
  and 9: each adds only its own paragraph under the entry it names. **`TasksViewController.swift`** by Tasks 2, 6, 7 in
  that order; **`TasksFixtures.swift`** by Tasks 7 then 8; **`native/README.md`** by Task 9.
- **"Beside" means editing.** Every verification runs on the one shared simulator inside the lock, so the steps of tasks
  built side by side run one after another; tasks built side by side are in worktrees of their own (they share
  `native/DerivedData/{app,catalyst}` otherwise).
- **Two pull requests**: Task 1 alone, then Tasks 2 to 9.

## Not in 1e.3a, one line each

- **`Blocked by…`, the blocker picker, the `Blocked by` line as a control, `openLine` and the anchor where rows are
  inset**: 1e.3b (§17.6, §17.7); the line stays words.
- **The day page's `Repeat…`, `Blocked by…`, repeat mark and `Blocked by` line**: 1e.3c (§17.15, D45).
- **The server's refusal words in the notice** (D42).
- **A time of day, or an end after a count**: the web's to-do repeat has neither.
- **The notice after a tick of a repeating to-do** (D4 stands).
- **The `aria-live` of the editor's last line**: VoiceOver reads the footer when he reaches it.
- **The next to-do of a repeat drawn before the server makes it**, and anything of 1f or 1g (`run-repeats` on opening).
- **1e.2's other leftovers** ("Left after the fix wave"): the system calendar's year-proof match (its own pull request,
  which Task 9 uses), the other four inline trash stamps (`LineTarget`, `SkippedDays`, `DayDraft`, `TaskLists`), the
  test gaps and the web's `CalendarScreen` composing from `calendarDays`: not touched. §17 takes up only the account
  reset and the index's three stamps.
- **1e.1's leftovers** (`More`'s anchor where rows are inset, settled by 1e.3b; the Undo record given up as said; the
  anchor test; `ScreenNotice`'s screen-shown unit test): not touched.

## Cost, measured

(Written by the builders: `### Task 3, the typing budget and the Tasks reading`; `### Task 6, the Tasks reading`;
`### Task 9, read inside the whole unit suite`.)

### Task 3, the typing budget and the Tasks reading

2026-12-06, Debug, the iPhone 17 simulator (iOS 26.5), this Mac. `TypingFeelTests` whole with
`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` (it holds `test_the_tasks_reading_on_a_large_workspace` too), twice on each tree, in
one taking of the lock, `build-for-testing` once per tree then `test-without-building`. Every run ALONE: a watcher
checked `pgrep -x xcodebuild` every 15 s through each run and saw no other build. The load average read 7 to 8 through
every run (other work on this Mac, not a build).

| Tree | Run | 300 lines (limit 10.56) | 10 lines (limit 4.0065) | Tasks state `Open` | `Upcoming` | Spread `Open` / `Upcoming` |
|---|---|---|---|---|---|---|
| This commit (`d8ac5a58`) | 1 | 8.621 | 3.898 | 127.929 | 167.897 | 131.308 / 167.415 |
| This commit | 2 | 8.652 | 3.956 | 126.194 | 167.974 | 128.563 / 165.928 |
| Start (`b2718e12`, 5241f5b8 plus Task 1's merge) | 1 | 8.681 | **4.073** (failed its budget) | 125.292 | 166.465 | 127.635 / 164.347 |
| Start | 2 | 8.664 | 3.928 | 123.241 | 164.455 | 127.233 / 165.404 |

Medians in ms (keystroke to the list laid out; the Tasks reading's "a state: index reusing plus the list"). On this
commit every budget median is under its limit and `Open` is at most 131 ms. The start commit's first run went over
the 10-line limit with no change of this task in it: the 10-line figure reads 3.9 to 4.1 on both trees under this
load, so the records kept whole cost nothing measurable there. The index reusing the last (with ancestry) read 77 to
80 ms on both trees.

### Task 6, the Tasks reading

2026-12-06, Debug, the iPhone 17 simulator (iOS 26.5), this Mac, on the merged head (`a63849ec` plus this task's
change). `TypingFeelTests/test_the_tasks_reading_on_a_large_workspace` alone, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`,
twice, in one taking of the lock right after the unit suite and the Catalyst build. A watcher sampled `pgrep -x
xcodebuild` and the load every 15 s: one build (this one) in every sample; the load average 8.3 / 10.4 / 11.6 in the
first run and 7.7 / 10.2 / 11.5 in the second (other work on this Mac).

| Run | Index whole | Index reusing | Tasks state `Open` | `Upcoming` | Spread `Open` / `Upcoming` |
|---|---|---|---|---|---|
| 1 | 192.320 | 76.233 | 122.444 | 162.032 | 123.918 / 160.440 |
| 2 | 191.085 | 75.202 | 121.171 | 160.125 | 122.234 / 159.572 |

Medians in ms ("a state" is the index reusing plus the list). At or a little under Task 3's figures (`Open` 123 to 131
ms, `Upcoming` 164 to 168 ms, index reusing 77 to 80 ms), and as expected: the test times `TodoIndex` and `TaskLists.of` directly, which this task does not
change; what it adds to a reading with no sheet asked (one `Optional.map` on nil in `readReading`) is read from the
code, not measured.

### Task 9, read inside the whole unit suite

2026-12-07 01:59 to 02:07 local, Debug, the iPhone 17 simulator (iOS 26.5), this Mac, on `7614eeea` (the defect fix
below): `TypingFeelTests` as part of the app's unit suite in full, budget not enforced, NOT alone (the suite's other
tests around it; the load average 12.6 at the start falling to 5.6). Medians in ms: a keystroke 8.091 (300 lines, limit
10.56) and 3.580 (10 lines, limit 4.0065), runs 3.147 to 3.752; the Tasks reading's state `Open` 113.506 / `Upcoming`
153.602, spread 119.875 / 154.651; index whole 180.285, reusing 70.346. All at or under Task 3's and Task 6's. Nothing
of Task 9 is on these paths (UI tests, the seed, one guard in `RepeatEditorModel.choose`).

## Decisions made while building

Each with its reason and what it costs if it is wrong.

(Written by the builders, each task its own entry, in task order.)

### Task 2

**Counts.** Before (Step 1): not run on the base; the figure of the base's tree is 1e.2's fix wave's (`Test run with
731 tests in 56 suites passed` with 1 known issue; 28 XCTest, 5 skipped), trusted rather than taking the lock twice for
it. The suites by their `@Test` count on the base (none parameterised): `TasksScreenTests` 21, `CalendarScreenTests` 17,
`AppTabBarTests` 18, `TasksActionTests` 34, `OffMainReaderTests` 10. After the `feat` commit: `AppTabBarTests` alone 24
(18 + 6), passed; the app's unit suite in full `Test run with 737 tests in 56 suites passed` with 1 known issue (731 + 6),
28 XCTest with 5 skipped and 0 failures; the Mac Catalyst build succeeds. `TasksScreenTests.swift`,
`CalendarScreenTests.swift`, `TasksActionTests.swift` and `OffMainReaderTests.swift`: `git diff --stat 622b4c88` empty.

**Decisions the brief left open:**

- **`drawnOwner` is set in `receive(_:)` right after `state`**, in the same turn, compared before it is written. If
  wrong: none; an observer reading both in one update sees them agree.
- **The tests' account change** (`changeAccount(_:to:)`): the world at revision 7 under `two`, scripted after
  `engine.settled()` and `#expect(server.sent.isEmpty)`; each test then waits for its own flag (`accountResets`), not for
  the owner, so the turn asserted is the first in which the reset is seen. If wrong: one helper.
- **The Tasks and Calendar tests also expect the list hidden** (beside the brief's expectations), and the Tasks test
  expects its notice still shown before the change, so the notice's expectation cannot pass because its 6 seconds ran
  out. If wrong: two expectations more than asked.
- **Selecting a tab before the change is waited for with `soon { !reader.inWindow }`, nothing forced**; the selection
  helper (`selectTasks`, as `selectCalendar`) still lays the window out while it waits for the first lists, as the
  suite's existing helpers do: that is before the change, never in the reset's wait.
- **`the_first_copy_resets_nothing` builds its root by hand** (`appShown` requires the tab bar, which a model not
  started does not show) and finds the tab bar in the wait once the copy is drawn.
- **`one_change_resets_once` also expects the Tasks screen in its window**, so both resets' callers did see the change.
- **`OffMainReader`'s doc comment gains two sentences** (no behaviour change): `accountChanged()` may come while the screen
  is off its window; a reading out across it was made under the last owner and is applied only if the state shows that
  owner again when it returns; `lastAsked` being cleared, the next update in the window asks again. Read from the code:
  `returned` checks the reading's owner against the state's, and `start()` off the window clears `lastAsked`. Two things
  left as they are: an A, B, A change while a reading of A is out applies that older reading of A off the window (the
  next appearance asks again, as for any reading out when a screen leaves); and `returned` stores that reading's index
  as `lastIndex` with its owner after the reset, reused only under that owner and replaced by the next reading. If wrong:
  the reader's own change, not this task's.

**Mutation (not committed, put back):** the tab bar's two `accountShown` calls removed (the read of
`model.drawnOwner` kept). `AppTabBarTests`: 6 of 24 failed, 19 issues:
`an_account_changed_while_another_tab_shows_empties_the_calendar_before_it_is_selected_again` (the wait for
`accountResets == 1` timed out, `:209`; `offWindowThen`, `hiddenBefore`, `itemsBefore == [.controls]`, `:218-220`);
`an_account_change_resets_tasks_at_once_while_the_calendar_shows` (`:331` timed out; `offWindowThen`, `shownWasNil`,
`viewThen == .today`, `emptyThen`, `hiddenThen`, `:342-348`); `an_account_change_resets_the_calendar_at_once_while_tasks_shows`
(`:372`; `offWindowThen`, `itemsThen == [.controls]`, `hiddenThen`, `:381-385`);
`a_screen_never_shown_is_reset_without_loading_its_view` (the waits for both screens' `drawnOwner == "one"`, `:394`, and
for both resets, `:400`, timed out); `the_first_copy_resets_nothing` (its wait for both `drawnOwner == "one"`, `:419`,
timed out); `one_change_resets_once` (`:441` timed out; `calendarScreen.accountResets == 1`, `:444`). The
expectations whose captured value starts as nil (`from`, `appliedOwner`, the notice) pass vacuously when the wait times
out; the timed-out wait fails the test in every case.

**The review's round** (approved; small things before the merge):

- **Nothing is applied across a reset, by the reader's own rule.** The case left above (one, another, one while a
  reading of one is out) applied, off the window, a reading of the screen's choice before the reset and un-hid the list
  until the fresh reading landed; and `returned` kept that reading's index as `lastIndex` after the reset. Now
  `OffMainReader` counts its resets (`resets`, bumped by `accountChanged()`); `start()` captures the count for the
  reading it starts; `returned` drops a reading of an earlier count whole (nothing applied, its index not kept), then
  starts the waiting ask if there is one, else forgets the last ask and asks an update, as for a reading of an owner no
  longer shown. The owner check is unchanged. The type's doc comment says a reading started before a reset is never
  applied. Red first (`OffMainReaderTests`, three new tests; the existing tests' source unchanged), the reader's
  `accountChanged()` called while a reading of `one` is out and `one` still shown:
  `a_reading_started_before_an_account_change_is_never_applied` failed on `applied.isEmpty`, `readingsApplied == 0`,
  `shown == nil`, `appliedOwner == nil`, `updatesNeeded == 1`; `…_lends_its_index_to_none` on `gate.lent == [false,
  false]` (the dropped reading's index was lent); `after_a_reading_dropped_by_an_account_change_the_next_ask_is_read`
  timed out waiting for the second reading to be asked (the stale reading, applied, had become `shown`, so the same ask
  was found unchanged off the main actor and never read) and failed on `applied == [Applied(lists: 2, owner: "one")]`.
  If wrong: a reading of the same account dropped and read again, one reading's time.
- **The held tick off the window: not tested through the tab bar.** The tab bar makes its Tasks screen with the
  defaults, so its hold is a real one-second sleep and the tab bar's harness has no way to make it never end; a test
  would race that second against the tab switch, the settle and the load. Left: the drop of the holds is the same
  `accountChanged()`, pinned in the window by `TasksScreenTests.an_account_change_goes_back_to_today_and_drops_the_holds`
  (Question 20).
- **Words.** `AppModel`: `shownOwner` keeps the last owner through a state with no owner (it is set from every state
  that names one, with or without a copy), in `drawnOwner`'s parenthesis and in its own line. `AppTabBarController`: the
  reset rides on the tab bar's own update, which runs only while its view is in a window; a full-screen presentation
  over the tab bar would delay the reset to its dismissal. `native-system.md`: the Calendar paragraph re-wrapped at 120.
- **Counts after the round.** The app's unit suite in full: `Test run with 740 tests in 56 suites passed` with 1 known
  issue (737 + 3), 28 XCTest with 5 skipped and 0 failures; the Mac Catalyst build succeeds.
- **Order.** The two doc-comment edits in `AppModel.swift` were made before the red commit (comments only); the reader's
  change after it.

### Task 3

**Counts.** Core before (5241f5b8 plus Task 1's merge `ffa6048b`, no edit): `Test run with 493 tests in 61 suites
passed`; the fold's proof suites by `@Test` count: `TodoIndexTests` 12, `TodoIndexAncestryTests` 10, `TodoIndexLookupTests`
5, `TodoIndexDueTests` 3, `IndexReuseTests` 3, `DaysTests` 5, `RepeatTests` 6, each passed. After: `Test run with 510
tests in 65 suites passed` (493 + 17: `RepeatScheduleTests` 3, `RepeatEditorRulesTests` 9, `RepeatActionTests` 2,
`TodoIndexRepeatTests` 3); the suites above unchanged in source but `RepeatTests` (one expectation more in
`words_are_the_webs`), and each passed with the same count. `DaythreadSync`: `Test run with 279 tests in 23 suites
passed`. The app's unit suite in full: `Test run with 748 tests in 57 suites passed` with 1 known issue, 28 XCTest with 5
skipped and 0 failures (the brief's 740 plus Task 5's 8 `AppModelChangeTests`); the Mac Catalyst build succeeds.

**Decisions the brief left open:**

- **`RepeatSchedule`'s `walked` counts the occurrences yielded**: each `n` of a plain walk, and each weekday on or
  after `start` of a weekday walk (a day before `start` is skipped uncounted, as the web's generator never yields it).
  The daily walk past its end reads 40,000; a walk on three weekdays at most 120,000. If wrong: one counter.
- **`nextDay` from when it's done walks `step` with no weekdays and the week starting Sunday**, as the web's `step`
  calls `firstOccurrenceAfter` with neither. If wrong: none, the week's start is unused without weekdays.
- **`RepeatEditor.Sent.init?` refuses an interval over 999 and an `until` present and not a date**, beside what
  `RepeatRule.init?` refuses: what `ruleAfter` never sends is not read as a rule. If wrong: a command read back with
  an interval the server refuses (`Invalid repeat`).
- **`Ends` → `On a date` sends nothing when the later of the slot and today plus 28 days leaves year 9999**, rather than
  a rule with no end. If wrong: unreachable but by a hand-made slot.
- **`RepeatRule` gains an internal memberwise `init`**, so `Rule`'s words come from the one `words` without a JSON
  round trip; `LocalDate.daysIn(month:year:)` became internal for the month's clamp. If wrong: none.
- **Three tests beyond the brief's**: `a_to_do_with_no_repeat_shows_the_form_off`, `the_words_of_the_controls`
  (`unit`, the `Every`, `From` and `Ends` names) and `off_is_written_as_null` (the command for off, written whole).
- **Fixture cases the brief words differently**: none answered otherwise. `weekdays-of-the-slots-day-alone-stored-as-none`'s
  receipt says `Repeats every week` where `RepeatEditor.notice` of the sent rule says `Repeats every week on Thu` (the
  server drops the slot's own weekday); the brief already leaves that case out of the notice's comparison.
- **The red commit, then two edits to its tests before the green** (compile fixes the compiler showed only once the
  types existed): `allSatisfy(\.isEnabled)` inside `#expect` became a closure (the key path's `rethrows` call needed
  `try` in the macro), and two `#require`s inside an optional context gained an explicit non-optional type (the
  compiler had inferred the optional and warned the require was redundant). No expectation changed.
- **The trash-stamp fold** (`TodoIndex.swift`, the template walk, `isLive`, the draft walk) is exempt from red as the
  plan says; `an_empty_trash_stamp_is_live_at_each_of_the_three_reads` pins each read with `""` and with a real stamp.
- **`Every` against the web's number field** (`RepeatEditor.interval(from:)` against `Number(text)` behind
  `type=number`), as the review found them: `1e2` is 100 on the web and nothing here; `2.0` and `5.00` are 2 and 5 on
  the web and nothing here; a value with spaces around it is nothing on the web and the number here; digits of another
  numbering system (`٣`) cannot be held by the web's field and are read here. Both send nothing for a sign (`-1`,
  `+1`), a trailing point (`2.`), a thousands separator (`1,000`), `0` and `1000` (the range is `ruleAfter`'s).

**The review's round** (approved; small things before the merge):

- **The mark and the menu label stand on the rule alone, as the web's.** This reverses the plan's Correction "A repeat
  record without a `slot` or `start` that reads as a date is no longer in force" (and Question 6): the web's
  `repeatsIn` keeps any record of an open to-do, so its row draws the mark and `Repeat · Every week…`. The index now
  keeps `repeatRules` (the rule, as before this task: of two naming one open to-do the later whose rule reads wins) and
  beside it `repeatRecords` (the same record read whole, absent when its `slot`, `start` or `until` does not read);
  `repeatRule(of:)` answers from the first, `todoRepeat(of:)` from the second. Per record the index reads the rule once
  and hands it to `TodoRepeat.init?(_:rule:)`, so the work per record is what it was plus one dictionary write; no
  typing run was taken for this round. **The editor's value for such a record shows Off** (its `repeat` nil): the design
  says nothing of a record the editor cannot walk, and Off is what the form shows for no record; a choice there sends a
  fresh rule, which the server writes over the record it finds by to-do (`existing`, keeping its slot). If wrong: the
  form offers Off for a to-do whose row shows a mark, for hand-made data only. **Corrected after the whole-branch
  review:** the server (`src/domain/workspace.ts:1124`, `:1142-1143`) updates the record it finds, keeps its other
  fields and sets `start` from the existing `slot` (or keeps the existing `start`), so a record whose days do not read
  STAYS unreadable and the form shows Off again after the answer; choosing Off from Off sends nothing, so that repeat
  cannot be turned off from the app; choosing the same rule is refused (`Nothing to change`); no second record is made.
  Hand-made data only. Left for later: allow Off for a record whose rule reads but whose days do not ("The fix wave
  after the whole-branch review").
- **`until: ""` is no end** (falsy on the web) in `TodoRepeat` and in `RepeatEditor.Sent`, through one reader
  (`TodoRepeat.end`).
- **The walk is checked to the end of `Int` on every path.** The weekday walk's `weeks * 7 + offset` was unchecked and
  trapped for a weekly record with weekdays and an interval of `Int.max / 2`. Now every multiply and add is checked,
  and no step wider than 3,700,000 days (more than years 0 to 9999 hold) reaches `LocalDate.adding(days:)`, whose
  sum after its first is not checked; `LocalDate` itself is unchanged. "Nil when an `Int` would overflow" now holds on
  every path (day, week, weekday walk, month, year; from its day and from when it's done).
- **Red, then green.** `a_record_whose_days_do_not_read_keeps_its_rule_and_has_no_whole_record` (renamed from
  `a_record_without_its_days_is_not_in_force`; its `repeatRule` expectation inverted, an unreadable `until` and a later
  rule-only record added) failed on `built.repeatRule(of: "bins") == RepeatRule(written)` for each of five records and
  on the later record's two expectations; `an_empty_end_is_no_end` failed on `TodoRepeat(written)`;
  `an_interval_past_any_date_ends_the_walk_without_a_trap` trapped the test process (`signal code 5`; the crash report:
  `Swift runtime failure: arithmetic overflow` in `RepeatSchedule.firstOccurrence` at `TodoRepeat.swift:90`, from
  `TodoRepeat.nextDay`). `the_record_is_read_whole`'s "a later one that does not read" now uses a rule that does not
  read (`every: "decade"`), since a later record with a readable rule is now in force.
- **Coverage read from the web's functions, not from a shared case** (each passed at once): a schedule repeat and a
  from-when-done repeat finished late; monthly from the 29th and the 30th across February in 2027 and 2028 and back to
  the start's day in March; a rule with both `weekdays` and `until`, written in `every, interval, from, weekdays,
  until` order.
- **Counts.** Core `Test run with 515 tests in 65 suites passed` (510 + 5); Sync 279 in 23, passed; the app's unit
  suite in full `Test run with 748 tests in 57 suites passed` with 1 known issue, 28 XCTest with 5 skipped and 0
  failures.

### Task 5

- **`change` keeps `plan`'s order of guards.** His words handed over, then `still()`, then the to-do read in the drawn
  workspace, then the send; `plan` only builds the command (reading `today` first, as before) and takes `.acted`. If
  wrong: a to-do typed a moment ago would be refused by a read made before his words are in, and `plan`'s tests (kept
  byte for byte) would show it.
- **`Changed` carries `answer.published` as the engine answered it**, not a later state's number: the repeat editor's hold
  (§17.5) waits for a reading at or past it, so a number taken from whichever state the model holds on resuming could
  be higher than the answer's and hold the form longer than needed. If wrong: the hold lets go too early or too late by
  one reading.
- **`notice` is a non-escaping closure handed `answer.receipt`** (nil for `already-applied`), called once and only for a
  done answer; `plan` passes `{ _ in notice }`, so its words are unchanged. If wrong: a notice built from a receipt
  would be built for answers that are not done.
- **`Changed`'s memberwise initialiser stays internal** (the tests reach it through `@testable`); no caller outside the
  module builds one. If wrong: a later task in another module needs a public `init`.
- **The words-first test names today's page as the page not to overtake** (`notOvertaking: day:2026-11-26`) and hosts
  the Tasks screen as `TasksActionTests` do: with `nil` there is no page for the command to wait behind, so the engine
  sends the command without saving his words and the test would pass for the wrong reason or fail on a misordered fake
  server. If wrong: the test no longer proves the order for a caller with a page.
- **Review round (the published number pinned).** Test 1 and the already-applied test now read `state.published` before the
  call and assert `number > before` and `number == state.published` (the already-applied answer is the state the whole
  load publishes, so the same holds); the words-first test compares the whole `.done` (text and operation id); a new
  test, `still_is_asked_once_his_words_are_handed_over`, reads `wordsOnTheirWay` inside `still` (true before the call,
  false when asked). Mutations, each alone and put back (source diff empty afterwards):
  - `published: answer.published - 1`: `AppModelChangeTests.swift:31` (`number > before`) and `:32`
    (`number == h.model.state.published`) failed; the already-applied test failed at `:83` and `:84`.
  - `still()` not consulted: `:95` (`still_false_sends_nothing`, a `plan-task` was sent) and `:176` (`waitedWhenAsked == false`).
  - To-do check removed: `:106` (`a_to_do_not_drawn_sends_nothing`).
  - Extra: `still()` asked before his words are handed over: `:176` (`waitedWhenAsked == false`).

### Task 4

- **`menu(of:)` builds the third group when asked** from `menus[row.menuKey]` (or `RowMenu.tasks` for that key when
  these lists have none), so the four menus by key stay as the web's two groups and nothing is stored per row. If wrong:
  a menu opened for a row would show the first two groups alone.
- **`repeatLabel` is `RepeatEditor.menuLabel(rule: index.repeatRule(of:), title:)`** and is the only new field read from
  `tasks/lists.json`'s rows; `blockedByLabel` and `blockers` are left to the slice that builds `Blocked by…`. If wrong:
  the label would be worded a second way.
- **`Row.spoken` is unchanged** (the plan moved that change to Task 8, so VoiceOver keeps hearing the repeat's name
  until the mark becomes a control); the brief's mention of it was not followed.
- **`TasksViewController+Actions.swift`'s `case .editRepeat` does nothing yet** (a bare `break`, commented as wired in
  Task 7/8), the smallest edit that keeps the `switch` exhaustive. The menu's own guard already refuses an item that is
  not in `menus[row.menuKey]`, which `Repeat…` never is; Task 7 changes that where it wires the case.

### Task 6

**Counts.** Before (Step 1, on `9d882b68`: the integration head `b6eec7ab` plus Task 3's `67c375ea`), by `@Test` count,
none parameterised: `TasksScreenTests` 21, `TasksActionTests` 34, `TasksListTests` 27, `CalendarScreenTests` 17,
`AppTabBarTests` 24, `OffMainReaderTests` 13 (the brief's "ten" plus Task 2's review round's three); `TasksFixtures.swift`
holds none. The app's unit suite on the base: 748 tests in 57 suites with 1 known issue (the figure given, not re-run).
After: the five suites above at the same counts, their files and `TasksFixtures.swift` unchanged (`git diff --stat` against
`9d882b68` and against the merged `613afb3a` prints nothing for the six); `OffMainReaderTests` 16 (13 + 3);
`TasksSheetReadingTests` 6. The app's unit suite: before merging `613afb3a`, `Test run with 757 tests in 58 suites passed`
with 1 known issue (748 + 9), 28 XCTest with 5 skipped. On the merged head (`a63849ec` plus this task's change): the
first run, the first after the session's restart, failed with 62 issues in suites this task does not touch
(`DayFactsActionTests`, `DayFactsViewTests`, `DraftAskTests`, `DraftHoldTests`, `DraftSuggestionTests`,
`EventJumpTests`: ten-second waits timing out, and two ink-band reads of the day strip at the accessibility sizes), in
703 s against 384 s before, the load average 8 to 11; the same tree run again at once passed: `Test run with 757 tests
in 58 suites passed` with 1 known issue, 28 XCTest with 5 skipped, 0 failures, in 396 s, every one of the seven suites
named here passing. Read as the restarted simulator's first run under load, not measured further. The Mac Catalyst
build succeeds.

**Which number a reading's state compares with the answer's.** `ReadAt.published` (`OffMainReader.swift:36-37`), made by
`readAtNow` (`:125`) from `model.state.published`, read in the same turn as the workspace a reading reads (`:174`).
`Changed.published` (`AppModel.swift:738`) is `answer.published` (`:801`), `Performed.Answer.published`: the
`SyncState.published` of the first state holding the answer. Both are the one counter the engine numbers its states with
(`SyncState.swift:250-252`: one past the current at every publish that says something new), so a reading at or past
the answer is `readAt.published >= changed.published`. `ReadAt.replayed` is not comparable with it (records replayed,
not states).

**Decisions the brief left open, or the code changed under it:**

- **`OffMainReaderTests` keeps `Applied(lists:owner:)`**; the state each `applied` hands is recorded in `appliedAt`
  beside it, and `moved` in `moved`. The brief had `Applied` gain `readAt`, which would have changed the expectations of
  the existing tests (`probe.applied == [Applied(lists: 2, owner: "one")]`); the controller's dispatch allows only what
  the new signature forces. So the existing tests' bodies are byte for byte; the forced edit is the harness's closure
  (`lists, owner, readAt in`, the third recorded into `appliedAt`) and its `moved:` argument, plus the struct's comment.
  The new tests assert `appliedAt == [asked]` for the brief's `applied.last?.readAt == reader.readAtNow`.
- **A reading dropped by a reset moves nothing**, pinned by a third new test,
  `a_reading_dropped_by_an_account_change_moves_nothing`: a reading that would be found unchanged (an `offline`-only
  state after one applied) is started and the reset made in the ask's turn, so it returns after it; `moved` stays empty,
  `applied` at one, `shown` nil. The code's order gives it: `returned` drops a reading of an earlier reset count before
  either closure (`OffMainReader.swift:190`), and the overtaken and wrong-owner paths return before the `.unchanged`
  branch too. `moved` is called only where `shown` moved (`:219`).
- **The sheet is part of what is asked** (`TasksAsked.sheet`), so `ReadFrom.asked` differs when only the sheet does and
  the off-main comparison (`OffMainReader.swift:80`, `from == shown`) does not find it unchanged: opening a sheet over
  an unchanged workspace starts a reading (the ask's key holds `asked`) and is applied, lists and all. Equal lists
  re-applied cost no snapshot (`TasksList.apply` reconfigures changed rows only, none here). Pinned by
  `opening_and_closing_a_sheet_asks_a_reading_and_reuses_the_index` (one reading more each way, lent the index) and
  `a_sheet_asked_is_read_with_the_lists` (`readingsApplied` one more).
- **`moved` on the Tasks screen keeps the sheet's reading and moves its state** only when there is one: an unchanged
  reading's `asked`, sheet included, is the shown one's, so the last sheet reading applied is still the reading of that
  sheet. With no sheet reading it does nothing.
- **`applied` sets `sheetReading` to nil when the reading asked no sheet**, so closing a sheet ends its reading at the
  next reading; `sheet`'s `didSet` asks only when the value changes. **Changed in review (Task 6's round):** the clear
  is in `sheet`'s `didSet`, at once (a `sheetReading` of another sheet is dropped when `sheet` changes), not at the
  next reading ("The review's round", below).
- **The cost rule, read from the code:** `readReading` calls the five-argument `read` once (one index built, reusing
  `previous`) and reads the sheet from that index only when `asked.sheet` is set (`from.asked.sheet.map`). Counted for
  the first half: in `opening_and_closing_…` the recorder sees exactly one call per reading started, each after the
  first lent an index. No counter was added for "no sheet read with no sheet asked": the screen's `read` is injected,
  `RepeatEditor.Value.of` is not, and the brief asks no such test.
- **The `changes(…, todoRepeats:)` fixture** writes the list whole when given and nothing otherwise; no test of this
  task uses it yet (Task 7 does). Every existing call is unchanged.
- **Merge.** `613afb3a` (Task 3's review round and Task 4) merged into this branch after the red commit and before the
  `feat` commit, by the controller's message; no conflict.

**The review's round.**

- **The sheet's reading is keyed by the sheet it was asked for.** `TasksReading.sheet` is a `TasksReading.Sheet {
  asked: TasksSheet; reading: TasksSheetReading }` (a struct: `Equatable`, where a tuple is not); `sheetReading` is
  `(sheet:, reading:, readAt:)?`. A reading's sheet part is kept only when `asked` is the screen's `sheet` now (its
  lists are applied as before); a change of `sheet` drops a `sheetReading` of another sheet at once, so closing clears
  it and a reading out returns into nothing; `moved(to:)` moves only a reading of the open sheet, and only when the
  shown reading was asked for it (`reader.shown?.from.asked.sheet`). Before, a reading out across a change handed the
  last sheet's value (nil included) as the new one's. Pinned by `a_reading_of_the_last_sheet_is_not_kept_for_the_new_one`,
  `a_sheet_closed_with_its_reading_out_gets_no_reading_back` and `the_last_sheets_to_do_gone_is_not_the_new_sheets`: each
  takes the screen off its window with the reading held (off the window no ask follows the change, so the held
  reading is applied, not overtaken), changes the sheet, releases it. If wrong: the editor waits one reading longer
  after its sheet changes. `opening_and_closing_a_sheet_asks_a_reading_and_reuses_the_index` waited for the closing
  reading by `sheetReading == nil`, true at once now: it waits by `readingsApplied` and expects the nil at once (its
  counts unchanged). Mutation (not committed, put back): the key check in `sheetApplied` and the clear in `sheet`'s
  `didSet` removed: the three new tests failed (`:203`, `:233` and `:236`, `:249`, each `sheetReading == nil`), and
  `opening_and_closing…` at `:79`.
- **`OffMainReader`'s `.unchanged` branch says why `shown` is never nil there** (only a reset clears it, and a reading
  started before one is dropped first). Comment only.
- **The state `moved` hands is the reading's own**, now told apart: in
  `a_reading_found_unchanged_reports_the_state_it_moved_to` a tick is made in the ask's turn (its record is replayed at
  once, `AppModel.tick`), so `readAtNow` has moved on before the reading can return; `moved == [asked]`, the state read
  with the workspace. The code already handed that one (`start()` reads it beside the workspace); nothing changed.
- **`moved` with no sheet reading hands none**: `a_reading_found_unchanged_with_no_sheet_hands_no_sheet_reading`.
- **Counts after the round.** `OffMainReaderTests` 16 and `TasksSheetReadingTests` 10: 26 in 2 suites passed. The app's
  unit suite in full: `Test run with 761 tests in 58 suites passed` with 1 known issue (757 + 4), 28 XCTest with 5
  skipped and 0 failures; the Mac Catalyst build succeeds. The six suites kept byte for byte still are.

**Found by the review, for Task 7's builder** (not built here):

- Present the editor so the Tasks screen gets no `viewDidDisappear`: a full-screen presentation stops every reading
  (`disappeared()`) and the hold would never end; the planned popover, adapted to a sheet, keeps the screen in its window.
- The hold compares against `sheetReading.readAt` at the moment it starts as well as in later `applied` / `moved`
  calls: a reading at or past the answer's number may have landed before `change` returns (Review Focus 2).
- When the load after an answer failed, `Changed.published` is the state published last before the answer
  (`SyncState.swift`, `Performed.Answer.published`), so the hold ends with the form showing the old rule until a later
  load brings the change.

### Task 7

**Order.** Step 1 (the keyboard toolbar on the simulator) was taken after the red and green commits' code, not
before: the check needs the editor's own `Every` field in its own sheet, and a scratch built for it alone would have
been the same view written twice. Its scratch (a launch argument `-ScratchRepeatEditor <title>` read by an extension of
the Tasks screen, presenting the editor on that to-do once its lists were applied, and a UI test
`ScratchRepeatEditorUITests` against 3747) was never committed and is deleted; nothing of it ships. The red commit was
made before any source file was edited.

**The keyboard toolbar (Step 1): SwiftUI's `ToolbarItemGroup(placement: .keyboard)` works inside the editor's
`UIHostingController` with no SwiftUI navigation stack.** Measured on the real screen (iPhone 17, iOS 26.5, light and
dark, from the accessibility tree): the number pad's frame `(0, 583, 402, 233)`, a `Done` button at `(318.7, 524,
62.3 × 36)`, its bottom 23 points above the pad, drawn by iOS 26 as a floating glass capsule at the trailing edge with
no bar behind it; tapped, the pad goes and nothing is sent (the text was the stored `1`). That form is built; the
`UITextField` fallback was not needed. Screenshots `bins-keyboard-light.png`, `bins-keyboard-dark.png`.

**Decisions the brief left open, or the code changed under it:**

- **The keyed reading (Task 6's review round) replaces the brief's `(reading:, readAt:)?`.** The editor is handed a
  reading only where the screen keeps one for its sheet: `sheetApplied` (a reading asked for the open sheet) calls
  `repeatEditorRead(reading, at:)`, and `moved(to:)` (only when the shown reading was asked for the open sheet) calls
  `repeatEditorRead(nil, at:)`, which is `editor.shown(at:)`. `.repeatEditor(nil)` of the editor's own sheet is the only
  thing that closes it; a nil `sheetReading` (the first reading of the sheet not landed yet) is never read as "gone".
  If wrong: a reading of another sheet would be handed (it cannot: both paths check the key).
- **The hold compares against the last reading handed, whenever it was handed.** The model keeps `shownAt`, the
  published number of the last reading handed to it (at presentation, the shown reading's); `answered` opens at once
  when `shownAt >= published`, else waits for `show`/`shown` at or past it. So a reading at or past the answer that
  landed before `change` returned (Task 6's finding a), or a sheet reading landing while the send is out, is counted.
  Readings handed during `.sending` update `value` and `shownAt` but do not release (the answer is not in). If wrong:
  the form opens one reading late or early.
- **Before the sheet's first keyed reading** (about one reading's time after presentation), a change is built from the
  value presented, its hold ends at the first reading of this sheet at or past the answer (the sheet's first reading
  is asked when `sheet` is set, and every later one is keyed). Presented over an older reading, the form is held until
  the first reading handed at or past `readAtNow.published` (Questions 3), not compared with `shownAt` at
  presentation (a reading equal in published number but not in replayed records still waits for one reading).
- **When the load after an answer failed** (Task 6's finding b), `published` is the last state before the answer: the
  check at `answered` finds a reading at or past it already handed and opens at once, showing the old rule; no second
  wait. Read from the code, not tested.
- **Presented as a popover adapted to a sheet, never full screen** (finding c), pinned by
  `the_tasks_screen_stays_in_its_window_under_the_editor` (the reader's `inWindow` after the presentation and a turn).
- **`popoverSize` is set on the root `RepeatEditorController`, not on the navigation controller.** Measured in the
  hosted test: a navigation controller given 320 × 480 reported 320 × 534 once presented (UIKit adds its bar's
  height). So the form is 320 × 480 and the navigation controller's width 320; the test asserts those two instead of
  the brief's `navigation.preferredContentSize == 320 × 480` (changed after the red commit). If wrong: the popover is
  54 points taller than planned, iPad and the Mac only.
- **`RepeatEditor.WeekdayToggle` gained a public memberwise `init`** (Core): `shownWeekdays` redraws the toggles with
  the days a change out sends. No other Core change.
- **`sayNotDone()` and `anchorRect(of:)` are internal** (were private in `TasksViewController+Actions.swift`), used by
  the new extension. `repeatEditor` is `var` (not `private(set)`), set by that extension; `repeatNavigation` is weak.
- **Left for Task 8:** `case .editRepeat: break` in `TasksViewController+Actions.swift`'s `choose`, and its guard that
  refuses an item not in `menus[row.menuKey]` (which never holds `Repeat…`), are unchanged. The editor is reached only
  through `presentRepeatEditor(for:)`.
- **`still`** reads the same owner, the to-do open in the drawn workspace, and `RepeatEditor.menuLabel(rule: the
  editor's rule, title: the to-do's title now) != nil` (words or a repeat), so no Core internals are exposed. If wrong:
  a blank to-do with a repeat could not be turned off (it can).
- **The notice's `Acted.view`** is the list selected at the send (the editor belongs to no list); `undo(_:)` does not
  read it.
- **A tap on a held row while `Every` is edited** ends the editing through a clear overlay on each held row, present only
  in `.editingEvery` (a disabled SwiftUI control takes no tap of its own); hidden from VoiceOver. Not testable hosted
  (a SwiftUI view hands a unit test no elements); the model's `choose` in `.editingEvery` commits only, which is.
- **`Ends on`** is a compact `DatePicker` counting days in UTC (a `LocalDate`'s start is its midnight in UTC), so its
  days are the dates' own whatever the device's zone; its range starts at the earlier of `untilFrom` and the stored end.
- **Tests beyond the brief's:** `the_tasks_screen_stays_in_its_window_under_the_editor`. The Review Focus 1 test first
  makes an offline state (a refresh the server does not answer) so that the already-applied answer's state is
  numbered past every reading handed: with the copy loaded equal and nothing else differing, the engine publishes no
  new number, the check at `answered` releases the form, and the test would pass with `moved` not handed (the first
  mutation run below showed exactly that). It also asserts the answer's state is a new number.
- **The mutation that first did not bite.** Hold off written as `release(); return` before the `switch`: Swift read
  `return` followed by the `switch` on the next line as `return switch …`, so the switch still ran; the run reported
  only `:371`. Rewritten as `release()` inside the case.

**Mutations (each not committed, put back; the source diff checked after):**

- The hold off (`answered` releases a done answer at once): `two_edits_in_quick_succession_the_second_waits_for_the_first_shown`
  failed at `:305` (the wait for `.awaitingShow` timed out); `a_reading_of_the_answers_state_handed_before_the_answer_releases_it_at_once`
  at `:370` (`phase == .awaitingShow(published: 7)`) and `:371` (`pending == sent`).
- `moved` not handed to the editor (`repeatEditorRead(nil, at:)` removed): `an_answer_whose_reading_finds_nothing_new_releases_the_form`
  failed at `:397` (the wait for `.open` timed out) and `:402` (`pending == nil`). Before the test's offline step was
  added, it passed (above).
- The release check at `answered` removed (a done answer always waits): `a_reading_of_the_answers_state_handed_before_the_answer_releases_it_at_once`
  failed at `:362` (`phase == .open`) and `:363` (`pending == nil`).
- Extra, both at once: the dismissal in `accountChanged()` and the one for `.repeatEditor(nil)` removed:
  `a_reading_saying_the_to_do_is_no_longer_open_closes_it_sending_nothing` failed at `:622` (nothing presented, timed
  out), `:624`, `:625`; `an_account_change_closes_it_and_every_control_does_nothing` at `:640` (timed out), `:641`. Its
  "nothing sent" held throughout (the controls' owner check).

**The look (Step 5), on the real screen** (scratch UI test through `ui-test.sh` against 3747; the server's `todoRepeats`
read before and after, byte for byte equal; nothing sent: the editor opened, the pad's `Done` and the bar's `Done`
with the text unchanged, the `Repeat` menu opened and `Weekly`, the value held, chosen again, which `ruleAfter` sends
nothing for). Seen, described plainly:

- *Medium detent, light and dark* (`bins-medium-light.png`, `bins-medium-dark.png`): the sheet takes the lower half
  over the dimmed Tasks list, the grabber at its top; the bar reads `Repeat` over `Take out the bins` (smaller, grey),
  `Done` in iOS 26's glass capsule at the trailing side; then one grouped section: `Repeat … Weekly ⌃⌄` (a pop-up in the
  tint), `Every … 1 week`, the seven letters `S M T W T F S` with `S` (the slot's Sunday) on, drawn as a pale tinted
  circle and dimmed (the last one on, disabled), the others plain tinted letters; `From … Its day`, `Ends … Never`; the
  footer `Next Sun, Dec 13` in grey. The web's phone sheet in arrangement: header of the property's name over the
  to-do's words with `Done`, the rows in the web's order, the footer line. Two things beside the web: the form starts
  some 50 points under the bar (the grouped `Form`'s own top margin), and the weekday row's separator is inset further
  than the others (the system's for a row without a leading label). Off (`pack-off-light.png`): the bar over
  `Pack the bag`, one row `Repeat … Off`.
- *The keyboard* (`bins-keyboard-light.png`, `-dark.png`): the sheet goes to its large height; the field's caret
  before `1`; every other control dimmed (held); `Done` floats over the pad at the trailing edge.
- *The `Repeat` menu* (`fixed-bins-repeat-menu-light.png`): the system's menu over the sheet, `Off, Daily, Weekly
  (checked), Monthly, Yearly`.
- *The large detent* (`bins-large-light.png`): the same form at the top of a full-height sheet, the rest empty.
- *The largest text size* (`-UIPreferredContentSizeCategoryName` AccessibilityXXXL; it starts at the large detent):
  first build (`bins-largest-1.png`): **wrong**: `Every` stood flush at the cell's edge, the `1` far right with a
  large empty band and `week` gone off the row (the field had been sized to its text, `.fixedSize()`). Fixed: the
  field is `@ScaledMetric` 44 points wide at the body style; retaken (`fixed-bins-largest-1.png`): each row stacks its
  label over its value (`Repeat` / `Weekly ⌃⌄`, `Every` / `1 week`), the value centred under `Every` rather than at the
  leading edge, and the toggles in two lines, `S M T W` then `T F S` (D48); `fixed-bins-largest-2.png`,`-3.png` scroll
  to `From`, `Ends` and the footer, nothing cut.
- *Not caught:* the form held mid-send (3747 has no slow proxy, and the look writes nothing); the popover at regular
  width (the iPhone does not turn the app); its presentation is the hosted test's.

Inside the lock after each run: `content_size large`, `appearance light`, read back as `large` and `light`.

**The review's round** (approved; small things before the merge):

- **`1 week` at the accessibility sizes:** the field's text is leading-aligned there (`dynamicTypeSize.isAccessibilitySize`),
  trailing below them. Retaken (`r2-bins-largest-1.png`): `Every` over `1` at the row's leading edge; the field's own
  width (44 points scaled, room for three digits) still stands between `1` and `week`, so the unit sits well to its
  right. Below the accessibility sizes unchanged.
- **The weekday row's separator** starts where the others do (`.alignmentGuide(.listRowSeparatorLeading)` on the row).
  Retaken (`r2-bins-medium-light.png`): the line under the letters begins at the rows' text inset, as `Every`'s and
  `From`'s do.
- **The gap under the bar** is left as the system draws it (the controller's ruling), listed for his eye.
- **`closeRepeatEditor` sends a pending `Every` at once when nothing presents the sheet any more** (the dismissal's
  completion would never run), and in the completion only when no account change came meanwhile (the screen's reset
  count, so an account going away and back inside the 0.3 s dismissal sends nothing) and no other editor is up. Red
  first: `closing_after_the_sheet_has_gone_still_sends_every` (the sheet dismissed from code, which tells the screen
  nothing, then `closeRepeatEditor()`) failed at `:579`, nothing sent. The reset-count check is not tested: an account
  change through the fake server cannot be held inside a dismissal's animation; the owner check (`sheetStartable`) was
  already there for a plain change.
- **The load-failed path, tested** (`an_answer_whose_load_failed_opens_the_form_on_the_old_rule`): an applied answer
  whose changes the copy cannot apply (from a revision it does not hold), so the engine loads the copy whole, and that
  load unanswered. Passed at once on the form: `.open`, `pending` nil, the old rule shown (`every == .week`), the
  notice `Repeats every day`; a later full copy holding the day rule is read, and the next change is built from it
  (`{"every":"day","interval":3,"from":"schedule"}`). **The notice offers no `Undo` there** (the review expected one):
  `offersUndo` reads the copy's slot, and the copy did not get the answer; the test records that (`undoing == nil`).
- **The date picker's zone, on the simulator as it is** (its zone America/Vancouver, UTC−7; no device setting
  changed; scratch hook and UI test not committed): `Ends` → `On a date` on `Take out the bins` (seed slot 2026-12-06)
  stored `until` 2027-01-03 (28 days on, as expected); the compact picker drew `Jan 3, 2027`; a day picked in its
  calendar, 2027-01-05, sent `until` 2027-01-05. None off by one. The seed was put back with the throwing helpers
  (`require` a `set-todo-repeat` of the seed's rule, `requireSoon` the server's `todoRepeats` byte for byte as before
  the run): it landed.
- **Recorded:** a swipe down commits `Every` when the keyboard resigns, while the sheet is still up (the focus change
  reaches the model before UIKit's dismissal ends), so a swipe abandoned halfway still commits; D37 allows it.
  `repeatEditor` is an internal `var` because the extension that sets it is in another file. `turns()` is used only
  for "nothing more happened" checks, after a positive wait.

### Task 8

**Counts.** Core: `Test run with 518 tests in 65 suites passed` (the base's count: the four `spoken` expectations
changed in place, no test added). The app's unit suite in full: `Test run with 798 tests in 59 suites passed` with 1 known
issue (787 + 11: `TaskRowLookTests` 2, `TasksListTests` 3, `TasksActionTests` 5, `TasksVoiceOverTests` 1, the last
skipped unless asked), 28 XCTest with 5 skipped and 0 failures, in 410 s, the load average 6.4 to 7.1. On request
(`TEST_RUNNER_TASKS_VOICEOVER_ORDER=1`): `TasksVoiceOverTests` 2 passed, the app's accessibility read `false` before
each and put back to `false`. The Mac Catalyst build succeeds.

**What was left by Tasks 4 and 7, gone.** `case .editRepeat: break` is now `presentRepeatEditor(for: itemID)`
(`TasksViewController+Actions.swift`, `choose`); the guard that required the chosen item to be in
`menus[row.menuKey]` is now `Self.offers(lists.menu(of: shownRow), item)`, which matches an `.editRepeat` item on its
action and every other item whole.

**Decisions the brief left open, or the code changed under it:**

- **The menu a cell draws is `lists.menu(of: row)`, built as the cell is configured** (a lookup of its key's menu and one
  group appended), and again by `offeredMenu` for the swipe and the context menu, by `presentMore` and by `choose`: nothing
  is stored per row, the lists keep their four keyed menus, nothing per row searches the workspace. No counter was added:
  `menu(of:)` reads no workspace and no index, so there is no search to bound. If wrong: a menu built a few times per
  row drawn, each a few items.
- **`repeatItem(of:)` looks in the menu's last group only**, as the brief words it; the keyed menu (no third group)
  answers nil. If wrong: none while the third group is last (1e.3b puts `Blocked by…` before `Repeat…` in the same group).
- **The mark's button is `.borderless` with `.tint(Color(uiColor: .tertiaryLabel))`**, as `⋯`'s menu is tinted
  `secondaryLabel`, so the disabled state is the system's dimming of a tinted control, not an opacity of ours; the brief's
  "in the tertiary colour" holds. Its action does nothing when the menu holds no `Repeat…` (unreachable: a row with a
  repeat always has a label). If wrong: the mark's ink a shade off the web's, one modifier.
- **The tag and the mark.** `marks` keeps the tag and ` · Not today` (still `.padding(.leading, 8)` before the tag); the
  mark is its own view after it, its 8 points of padding making the gap from the tag's ink. (As first
  built the mark stayed beside `⋯` at the accessibility sizes, Questions 10; the review round below moved it under the
  words there.) If wrong: one view moved.
- **`a_menu_item_of_another_title_still_needs_its_title` chooses two items kept across midnight**: the brief's
  `Tomorrow · Fri 11/27` and Thursday's `This weekend · Sat 11/28`. The first is refused under either rule (Friday's menu
  holds no `.move(11/27)`), so it cannot tell a whole-item match from an action match; the second can, since Friday's
  menu holds the same action as `Tomorrow · Sat 11/28` (asserted in the test). The notice is dismissed between the two.
  If wrong: one item more than asked.
- **The drawn test reads the mark's ink at a fainter threshold.** `Ink` counts a pixel as ink under a luminance of 0.75,
  which the tertiary colour on a light page is not (about 0.77); `inkRows` and `inkColumns` gained `darkerThan:` (default
  0.75, every existing caller unchanged) and the test reads at 0.95. **It also checks the mark's ink ends at least
  `moreInset` before `⋯`'s target** (`content.maxX - moreWidth`), beside the brief's "the two inks at least `2 *
  moreInset - 2` apart": the mutation below showed the brief's check alone does not bite, since `⋯`'s own target keeps
  14 points before its dots at the default size and 12 at the largest (measured: without the mark's padding the inks
  stood 16 and 17 points apart). Changed after the red commit; no expectation of the brief's was dropped.
- **Existing tests the third group changes**, updated with it: `TasksListTests.the_context_menu_holds_the_menus_groups`
  (three children now, `Another day` the second) and `perform_is_the_one_entry_point` (`Another day` read as the second
  child); `TasksActionTests.more_holds_another_day_and_pick_date_then_cancel`, renamed
  `more_holds_another_day_pick_date_and_repeat_then_cancel` (`Repeat…` before `Cancel`).
- **`TasksVoiceOverTests`' on-request switch moved from the test to the suite** (`.enabled(if:)` on `@Suite`), so both
  tests run only when asked, through one helper that sets and puts back the app's accessibility per test. The words'
  strings are compared as before; the mark's button trait is read beside them.
- **Words changed for VoiceOver.** The words of a repeating row no longer end `, Repeats every week`
  (`Take out the bins, Repeats every week` is now `Take out the bins`); the mark is its own element labelled
  `Repeats every week` with the button trait. Used by: `native/Tests/TaskRowLookTests.swift` (changed) and the Core's
  `TaskListsTests.spoken_words` (changed); nothing in `native/UITests` read the old label (the UI tests find rows by
  `Pack the bag`, `Call the bank, Due today`, `Fix the bike, Unscheduled` and the like, none repeating).

**Mutations (each not committed, put back; the source diff checked after):**

- `choose` matching the whole item for `Repeat…` too (`offered == item`): `TasksActionTests` 1 of 39 failed,
  `repeat_from_a_menu_whose_title_changed_is_taken` (the wait for the editor in `TasksScreen.editor()` timed out,
  `TasksFixtures.swift:349`, then its `#require` of the presented navigation controller, `:353`; the call at
  `TasksActionTests.swift:1103`).
- Extra: every item matched on its action alone (`offered.action == item.action`): `TasksActionTests` 1 of 39 failed,
  `a_menu_item_of_another_title_still_needs_its_title` at `:1140` (`server.sent.isEmpty`: Thursday's `This weekend · Sat
  11/28` was sent on Friday). The old midnight test (`a_choice_from_a_menu_made_before_midnight_says_not_done`) passed
  under it, as read above.
- The mark's padding removed: first with the brief's checks only, `the_marks_target_is_drawn_44_tall_…` failed only on
  the tag's gap at the default size (`markInk.lowerBound - tagInk.upperBound >= 8`: 2 points); with the check against
  `⋯`'s target added, it failed at that check at both sizes (`TasksListTests.swift:646`) and on the tag's gap (`:651`).

**`TasksUITests` through `ui-test.sh`.** First run (00:08 local): the first three tests failed at `openTasks`' wait for
`Mark Pack the bag done` (`TasksUITests.swift:479`), and the run was stopped. Measured, not this task's: between local
midnight and 01:00 the simulator's (and macOS's) America/Vancouver is UTC−7 (`MST`, permanent) while the seeding
server's Node reads it as UTC−8 (`11 p.m. PST`), so the seed's today was Dec 6 and the app's Dec 7 (the scratch look,
run then, saw `Book the flights`, seeded on the server's tomorrow, in `Today`). Rerun at 01:02, when both read Dec 7:
`Executed 12 tests, with 0 failures`, `** TEST SUCCEEDED **`, the load average 4.4 to 5.7. Any seeded UI run between
00:00 and 01:00 local meets this until the two tzdata agree.

**The look, on the real screen** (scratch UI test through `ui-test.sh` against 3747, not committed and deleted; the
server's to-dos and repeat records read before and after, equal; nothing sent: menus opened and dismissed, the editor
opened four ways and closed with `Done`, nothing changed). Measured from the accessibility tree at the default size: the
mark's target 33 × 44 at x 309 to 342, `⋯`'s 44 × 44 from 342 (the two targets abut; the glyphs stand about 20 points
apart); at the largest size the mark's target 72.7 × 44.7 at x 239.7 to 312.3, `⋯`'s 73.7 wide from 312.3, both level
with the words' first line, the words (`Take out the bins`) in their column to the left, four lines. Seen:

- *The row, light and dark* (`row-light.png`, `row-dark.png`): `Take out the bins`, then at the line's end the `repeat`
  glyph in a pale grey, then `⋯` in the secondary grey; the mark sits a little to the left of where `Due today` ends
  on `Call the bank` above, so the line's end is the mark's target, as the web's phone row puts its quiet repeat button
  before `⋯`. In dark the glyph is a dim grey on black. Nothing else of the list moved.
- *`⋯`'s menu* (`menu-bins-light.png`, `menu-pack-light.png`): `Not today`; a separator; `Another day` (small grey
  title), `Tomorrow · Tue 12/8`, `This weekend · Sat 12/12`, `Next week · Mon 12/14`, `Pick date…`; a separator; then
  `Repeat · Every week…` on `Take out the bins`, `Repeat…` on `Pack the bag`.
- *The swipe's `More`* (`swipe-pack-light.png`, `more-pack-light.png`): the action sheet drawn as iOS 26's menu of
  rounded buttons over the list, its arrow at `Pack the bag`'s `⋯`: the three days, `Pick date…`, `Repeat…`.
- *The context menu* (`context-bins-light.png`): the row lifted as its preview (circle, words, mark, `⋯`), then `Not
  today`, `Another day >` (a submenu, as before), `Repeat · Every week…` inline. Chosen, it opened the editor
  (`editor-from-context-light.png`).
- *The editor from the mark* (`editor-from-mark-light.png`, `-dark.png`): the sheet at its medium detent over the
  dimmed list, `Repeat` over `Take out the bins`, `Done`; `Weekly`, `Every 1 week`, the toggles with `M` (the seed's
  slot today, a Monday) on, `Its day`, `Never`, `Next Mon, Dec 14`. At the largest size (`row-largest.png`,
  `editor-from-mark-largest.png`): the mark, at about the size of `⋯`'s dots, stands beside `⋯` on the words' first
  line while `Due today` on the row above goes under its words; the words of `Take out the bins` wrap a word a line in
  the column the two targets leave; the editor starts at its large detent.
- *Beside the web's phone layout:* the arrangement is the web's (the quiet mark before `⋯`). Two things for his eye:
  the anchor of a popover opened from the mark is still `⋯`'s square (`anchorRect(of:)`; on the phone it is a sheet,
  so unseen here; 1e.3b's anchor work); and at the largest size the two targets take some 146 points of a 402-point
  row, so a repeating row's words wrap more than another's.

Inside the lock after each run: `content_size large`, `appearance light`, read back as `large` and `light`.

**The review's round** (approved; one round before the merge):

- **From the accessibility sizes the mark goes under the words, on the tag's line, after the tag** (the controller's
  ruling, overruling Questions 10, above): the words' column holds the words' VoiceOver element (the parent line, the
  words, `Blocked by …`, and the tag when the row does not repeat) and, under it, a line of the tag (hidden from
  VoiceOver, its words in `spoken`) and the mark, a button still, 44 points tall and its glyph plus `moreInset` each side
  wide; with no tag the mark stands alone at the words' leading edge. Below those sizes nothing changed. The tag drawn
  on the mark's line is outside the words' element's frame (VoiceOver's focus ring covers the words, not the tag); its
  words are still read with them. **VoiceOver orders a hosted SwiftUI row's elements by place**: with the mark under the
  words it read circle, words, `⋯`, mark at the largest size; `⋯` now carries `.accessibilitySortPriority(-1)`, and the
  on-request test reads circle, words, `Repeats every week` (button), `Actions for Take out the bins` at the default
  size and at AccessibilityXXXL. If wrong: one layout branch.
- **`repeatMarkWidth(glyph:)` is the drawn test's expected target width** (the `repeat` symbol measured at the
  footnote style for the size), not used by the view, which pads by `moreInset`: at the default size the mark's ink lies
  inside a target of that width ending at `⋯`'s; at the accessibility sizes inside one starting at the words' leading
  edge.
- **The target's 44 points, pinned from the ink** at the accessibility sizes: the mark alone under the words has its
  middle 2 + 22 points under the words' last line. Mutation (`.frame(minHeight: 44)` dropped, put back): the test
  failed at `TasksListTests.swift:734` (the middle), at AccessibilityMedium only; at AccessibilityXXXL the glyph alone
  is about 40 points tall and the middle moves under 2 points. Beside `⋯` below the accessibility sizes the target's
  height is not pinned (the row's height is the circle's; a hosted test gets no accessibility frame); listed.
- **`every_row_that_draws_its_mark_offers_the_item_it_chooses`** (`TaskRowLookTests`): over every row of the four
  fixture lists that draws its mark, `repeatItem(of: menu(of:))` is `.editRepeat` (green at once: a guard for 1e.3b).
- **Red** (`f31ec334`): `the_marks_target_is_drawn_…` failed at the accessibility sizes, 8 issues: `:679` (the mark
  after the tag, at both sizes), `:711` (the words' rightmost ink against the same words on a row with no repeat),
  `:722` (the mark's ink in its target from the words' leading edge), `:734` (the target's middle), each at
  AccessibilityMedium and XXXL; the default size passed. `parity`'s note on `closeOpenSwipe` names the mark.
- **Counts.** Core 518 in 65, passed. The app's unit suite: `Test run with 799 tests in 59 suites passed` with 1 known
  issue (798 + 1), 28 XCTest with 5 skipped, in 409 s, the load 5.6 to 6.1. On request, `TasksVoiceOverTests` 2 (the
  mark's test with two cases) passed, the app's accessibility `false` before and after. Mac Catalyst succeeds.
  `TasksUITests` through `ui-test.sh` at 01:30 local: 12 tests, 0 failures (beside one scratch look, not committed).
- **Retaken** (`row-largest-r2.png`, AccessibilityXXXL, 3747, nothing sent): `Call the bank` / `Due today` under it /
  `⋯`; `Take out the bins` now on two lines (`Take out`, `the bins`), as wide as `Call the bank`'s column, the `repeat`
  glyph in pale grey alone under them at their leading edge (its target at x 94 to 167, 44 points tall), `⋯` on the
  first line; tapped, the editor opened at its large detent. A row with a tag and a repeat is not in 3747's seed: seen
  only in the hosted drawing (the tag, then 8 points or more, then the mark, on one line).

### Task 9

**The seed as built** (3749, sign-in off, the 3748 seed's helpers; `today` from the workspace's zone): the brief's
`Repeat me` (no repeat) and `Stop repeating` (daily, interval 1, from its day, no end), both planned today, and
`Errands` (`repeats-errands`) with `Errand 01` to `Errand 40`. **Added, for the looks only (no test writes them):**
`Call mum`, due three days ago (its tag `Was due <weekday>`, red), monthly, so a row with both a tag and a mark is on
the screen at the largest size (Task 8's retake found none in 3747's seed); `Water the fern`, weekly on today's and the
next day's weekdays, for the editor with two toggles on; `Take vitamins`, daily until two weeks on, for a rule with an
end. The read-back stops unless `Stop repeating` has exactly the seed's record, `Repeat me` none, the other three one
each and `Water the fern` two weekdays. A set-aside repeating to-do (§17.11 lists none for this seed) is not seeded.

**Decisions the brief left open, or the code changed under it:**

- **The notice is read while the sheet is up, before `Done`** (D36: it stands over the sheet), in every test that
  checks one. Read after `Done`, two runs of the class missed it: the notice lives 8 s, and the sheet's dismissal and
  XCUI's waits took most of that under load. If wrong: none; it is the same notice, read earlier.
- **The `Every` field's text is replaced by a tap at its trailing end, three deletes and `3`**, then the field's value
  asserted `3` before the toolbar's `Done`: a tap at the middle put the caret before `1` and typed `31`.
- **The date picker's calendar** (the compact `DatePicker`'s popover) labels its days `Friday, January 1`, opens at the
  selected day's month and has `Next Month` / `Previous Month`: the shared `calendarDay(_:adding:in:)` works on it
  unchanged, no new helper. It closes on a tap outside it (its dismiss region covers the form; the test taps `Ends on`).
  The field's value always carries the year (`Jan 4, 2027`); it is a button while closed and another element while
  open, so it is found by its name `Date Picker` among any descendants.
- **Elements as the system names them** (read from the tree on the simulator): the pickers are buttons
  `Repeat, Weekly`, `From, Its day`, `Ends, Never` (matched by `BEGINSWITH "<row>, "`); the weekday toggles are switches
  named by the full day, value `1` or `0`, the last one on disabled; the field `Every how many`; the unit a text
  `Every, days`; the footer `Next Tue, Dec 8`; the bar `Repeat` with the title as its subtitle; the keyboard's `Done` in
  `app.toolbars`; the mark a button with identifier `repeat`, labelled `Repeats every day`.
- **Restores** (`putTheSeedBackWhenDone`): `set-todo-repeat` `null` on `Repeat me` when it has records, the seed's rule
  on `Stop repeating` when its record is not the seed's, then `requireSoon` on both; any failure marks
  `repeats-seed-changed` and the class stops.
- **Not between midnight and 01:00 local.** As Task 8 measured: macOS reads America/Vancouver as UTC−7 (permanent)
  and the seeding server's Node as UTC−8, so between 00:00 and 01:00 the seed's today is the app's yesterday and every
  seeded UI test fails. Not fixed (the README says it). Every run of this task was at 01:50 or later.

**A defect in Task 7's code, fixed** (`8b7aea27` red, `7614eeea` fix). Choosing the value a picker already shows (a
menu picker hands it back) sent a change: `Weekly` chosen again on a weekly repeat with weekdays sent the rule without
them (`ruleAfter` reads `.every(.week)` as a new weekly rule). Seen on the simulator: `Water the fern` showed `M` and
`T` on, then only `M` after the looks test re-opened the `Repeat` menu and chose `Weekly`. The web's `<select>` fires
only on a change. The red test `a_pickers_value_chosen_again_sends_nothing` (`RepeatEditorTests`) failed at
`RepeatEditorTests.swift:290` (a `set-todo-repeat` sent); the fix, `guard !shows(edit)` in `RepeatEditorModel.choose`
for `every`, `from` and `ends`, passes it. The app's unit suite in full on the fix: `Test run with 800 tests in 59
suites passed` with 1 known issue, 28 XCTest with 5 skipped and 0 failures, 412 s, the load 12.6 to 5.6; Mac Catalyst
`** BUILD SUCCEEDED **`. `native-system.md` (the `Repeat` row) and `native-parity.md` say it.

**The class through `ui-test.sh`** (`-only-testing:DaythreadUITests/RepeatBlockerUITests`): the first two runs (01:50,
02:23) failed on the caret and the notice's timing, above; the third, 02:34 to 02:38 local, the load 6.2 to 6.8:
`Executed 6 tests, with 0 failures`, `** TEST SUCCEEDED **`.

**Mutations** (each not committed, run alone through `ui-test.sh`, put back with `git checkout`, the source diff
checked after):

- `Repeat…` left out of the menu (`TaskLists.menu(of:)`'s third group never added):
  `test_repeat_from_the_menu_then_undo` failed at `RepeatBlockerUITests.swift:392` (`⋯'s menu holds Repeat…`, in
  `choose`).
- The mark not a button (a bare `Image` in `TaskRowView`): `test_the_mark_opens_the_editor_and_off_stops_it` failed at
  `:67` (`the mark`).
- The toolbar's `Done` not committing (`Button(RepeatEditor.done) {}`): `test_every_typed_and_committed_by_the_toolbars_done`
  failed at `:104` (`days`: the field kept its focus, nothing committed).
- A weekday toggle sending its day alone (`.weekdays([day.day])`): `test_a_weekday` failed at `:136` (the next day,
  now the only one on, held).
- `Ends` sending no `until` (`case .ends(.onADate)` setting `until = nil`): `test_ends_on_a_date` failed at `:156`
  (`Ends on` never appeared).

**`ui-test.sh` in full** (02:49 to 03:30 local, the load average 6.7 at the start, 5.4 at the end): the unit suite
first, `Test run with 800 tests in 59 suites passed` with 1 known issue and 28 XCTest with 5 skipped; then the UI tests,
`Executed 99 tests, with 1 test skipped and 0 failures` (`MorningUITests.test_the_strip_in_landscape`, skipped as
before), `** TEST SUCCEEDED **`; every class passed, `RepeatBlockerUITests` 6 of them (03:13 to 03:17). The whole run now
takes about 41 minutes: the forty-minute watchdog sent its TERM at 03:29, while `xcodebuild` was still in
`WritingUITests`; the shell held it until `xcodebuild` ended at 03:30:22 with every result in, then exited 130.
Afterwards no port from 3741 to 3749 was listening and no wrapper or `xcodebuild` was left. Its `TypingFeel` keystroke
medians (not alone, inside the run): 8.123 ms (300 lines) and 3.882 ms (10 lines; runs 3.194 to 4.153).

**The screenshots** (`tests/evidence/native-phase-1e3a/`, from the third class run, 3749, light at the default size
unless named):

- *`rows-light.png`, `rows-dark.png`*: Tasks' `Today` with `Repeat me` (no mark), `Stop repeating`, `Call mum` (`Was due
  Fri` in red), `Water the fern`, `Take vitamins`, each repeating row with the pale `repeat` glyph before `⋯`; in dark a
  dim grey on black. D46: the web's quiet mark before `⋯`.
- *`menu-repeat-every-week-light.png`*: `⋯`'s menu: `Not today`; `Another day` with its days and `Pick date…`; then
  `Repeat · Every week…` in its own group. D49 (the third group).
- *`swipe-light.png`, `more-light.png`*: the swipe's `More` and `Not today` (drawn pale, as the system draws a swipe's
  actions under the row), then `More`'s sheet: the three days, `Pick date…`, `Repeat · Every week…`. D49.
- *`context-menu-light.png`*: the row lifted, `Not today`, `Another day >`, `Repeat · Every week…`.
- *`editor-off-light.png`*: the sheet at its medium detent over the dimmed list: `Repeat` over `Repeat me`, `Done` as a
  plain bar button (D38), the one row `Repeat`, `Off`. D39 (a sheet with two detents at compact width).
- *`editor-weekly-two-days-light.png`*: `Water the fern`: `Weekly`, `Every 1 week`, the seven toggles one line with
  today's and tomorrow's on, `Its day`, `Never`, the footer `Next …`. The web's rows in its order.
- *`editor-repeat-menu-light.png`*: the `Repeat` menu open over the form, `Off`, `Daily`, `Weekly` (checked),
  `Monthly`, `Yearly`.
- *`editor-ends-on-large-light.png`*: the large detent, `Ends` `On a date`, `Ends on` with its date and the footer.
  D47 (its range) is not visible in a still.
- *`editor-number-pad-light.png`*: the number pad up, the other rows dimmed (held, D37), a floating `Done` above the
  pad (D50).
- *`notice-undo-light.png`*: the notice at the top over the sheet, `Repeats every week · Undo` (D36).
- *`editor-dark.png`*: `Water the fern`'s editor in dark, `M` and `T` on (after the fix).
- *`rows-largest.png`, `row-with-tag-largest.png`* (AccessibilityXXXL): the words a few to a line; the mark under the
  words (Task 8's review ruling); on `Call mum` the tag, wrapped onto two lines (`Was` / `due Fri`), then the mark on the
  tag's line; `⋯` on the words' first line.
- *`editor-largest.png`*: the large detent; each row's label over its value; the toggles in two lines (four, then
  three; D48), `M` and `T` on.
- *Beside the web's phone layout:* the editor's arrangement (rows, order, footer, `Done` in the header) is the web's
  sheet; the mark and the menu's third group are where the web puts its quiet button and its item. D40 (the blocker
  picker's chips) is 1e.3b's: nothing of it here. For his eye: the tag wrapping on two lines beside the mark at the
  largest size.

**Not proved here:** the popover at regular width (D39; the iPhone only); the form held while a change is out, which
passes too fast on a local server to see (pinned by Task 7's unit tests); the date picker refusing a day before its
range (D47; a still shows no range).

**The review's round** (approved, three Minors): the looks test's `Weekly` chosen again on `Water the fern` now reads its
repeat back from the server (weekly, two weekdays) with `requireSoon`; `Repeat, Off` is an `XCTAssertEqual`; in
`test_repeat_from_the_menu_then_undo` `Undo` is tapped right after `Done` (its `Undo` reachable only once the sheet
goes, D36), the mark's `Repeats every week` read in the looks test instead, outside the notice's 8 seconds. Every 1e.3a
string of §17.14 was compared with `native-system.md`'s table: all there, nothing added.

Inside the lock after every run: `content_size large`, `appearance light`, read back as `large` and `light`.

### The fix wave after the whole-branch review

**What the review found.** No Critical. Important: statements of the plan and the design that review rounds reversed
with no note beside them, settled by the notes added in this wave (the plan's Correction on a record without its days,
Question 6, Task 6's interface block, Task 6's and Task 3's Decisions; the design's §17.4, §17.6, §17.8 and §17.11).
Minor: the words' VoiceOver frame (A1), `askWaiting` across a reset (A2), and words (B3).

**What this wave did.**

- **A1, the words element's VoiceOver frame: the review's premise was wrong.** It held that Task 8's round, moving
  `.padding(.vertical, 9)` outside the element that carries `.accessibilityElement(children: .ignore)`, made that
  element's frame 18 points shorter. Measured: SwiftUI frames such an element by its text, wherever the padding sits:
  20.33 tall at the default size and 125.33 at AccessibilityXXXL, for `Pack the bag` and for `Take out the bins`, with
  the padding inside the element or outside it (the layout before Task 8's round had it inside too, so nothing was
  lost). The padding was put back inside the element as the brief asked (nothing drawn moved); then, its place
  changing no frame, `TaskRowView.swift` was put back exactly as at `ccf9028b` (`9559eb54`), so this wave leaves that
  view unchanged. **Tried:** `.contentShape(.accessibility, Rectangle())` on the element made its frame the
  padded column (38.33 at the default size, 143.33 at AccessibilityXXXL for `Pack the bag`), but UI automation then
  read the words' text with the whole column's frame and `TasksUITests.test_tasks_as_it_looks` failed at `:435` (the
  tag under the words); it was taken out (`b2012c10`). **What stands** (the controller's ruling): the words element's
  frame is the text's own; the repeat mark's frame is 44.0 tall at the default size (beside `⋯`) and 44.33 at
  AccessibilityXXXL (under the words), parked item 23 pinned. Pinned on request by
  `TasksVoiceOverTests.the_words_element_holds_its_words_and_the_marks_target_is_44_tall` (the words' frame at least
  their drawn height, the mark's at least 44, at both sizes). If wrong: VoiceOver's focus ring on a row's words is the
  text's height, as it was before this slice. Commit `88358144`'s message (the frame holding the padding) is
  overtaken by `b2012c10`. No A1 red exists, the premise being wrong: `0e3afb7a`'s A1 expectations (the frame
  holding the padding) were replaced in `cce92487` by the ones above, which name what they measure (the words'
  element by the row's title, the mark by its name and button trait) from `964b918a`. Code: `88358144` and
  `b2012c10`, then `9559eb54` (the file as at `ccf9028b`).
- **A2, `OffMainReader.accountChanged()` clears `askWaiting`**, so a reading dropped by the reset goes to the branch
  that forgets the last ask and asks an update, instead of starting the forgotten waiting ask (which started nothing
  and asked nothing). Pinned by `an_ask_waiting_across_an_account_change_is_dropped_and_an_update_asked`, which failed
  before on `soon { probe.updatesNeeded == 1 }` (timed out). Red `0e3afb7a`, feat `d91af9a3`.
- **B1 to B4**, the notes named above, "trashed" dropped from what closes the editor from elsewhere
  (`native-system.md` and `repeatEditorRead`'s comment: a to-do whose page goes to Trash stays open, and the web's
  editor does not close either), and `TaskMenuTests.the_four_stored_menus_hold_no_repeat` (renamed from
  `the_four_menus_by_key_are_unchanged`, body unchanged): `48d32a52`.

**Left after the fix wave**, one line each:

- A repeat record whose rule reads but whose slot or start does not (hand-made data): the row shows its mark and label,
  the editor shows Off and cannot turn it off; allowing Off there is left.
- The tab bar's reset rides on its own update, which needs its view in a window; a full-screen presentation over the
  tab bar would delay it.
- Untested: a held tick dropped by a reset off the window; the A, B, A guard in `closeRepeatEditor`'s completion; the
  load-failed test does not assert the load was attempted.
- By design: a `Done`'s pending `Every` is dropped silently when another action is out or another editor is up; a swipe
  down commits `Every` when the keyboard resigns; when the load after a successful change fails the notice offers no
  `Undo`.
- Not proven on a real screen: the form held mid-send; the regular-width popover; the mark's disabled look.
- `presentRepeatEditor` has no off-window guard (no reachable path); `repeatItem` searches the menu's last group (slice
  1e.3b must keep `Repeat…` findable when it adds `Blocked by…`); the date picker pins its time zone but not its
  calendar.
- A full app-suite run right after a session restart once failed with timeouts in six day-screen suites and passed on
  the rerun; nothing in this slice touches the day screen's path; watch CI.
- Zone data: between local midnight and 01:00 the simulator and macOS treat America/Vancouver as UTC-7 while Node
  treats it as UTC-8; seeded UI runs fail in that hour; a server on the same Node data would compute "today" an hour
  off the device's.
- For 1e.3b's planning: the picker's search matches as the web does (lowercased strings by UTF-16 code units, a query
  trimmed as JavaScript's `trim`), which corrects §17.6 and §17.11's expected `app` difference; the `blockers/actions/`
  case names in the fixtures are the reference.
