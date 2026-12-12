# Native app, phase 1f.4 (the formatting bar and styles): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** While a line of a day page has the keyboard, the phone shows the web's phone bar as the keyboard's own
`UIToolbar`: Aa (the eight line styles, the line's own checked, the rest off where the page would refuse), `+` (the `/`
list at the caret, nothing typed, off in a to-do), outdent and indent (off where the page would refuse), undo and redo
(off when the line has nothing to undo or redo), and hide keyboard. iPad puts Aa, `+`, outdent and indent in the
keyboard's shortcuts bar; the Mac has a Format menu with the eight line styles and five text styles. ⌘B, ⌘I, ⌘U,
⇧⌘S and ⌘E toggle bold, italic, underline, strike and code over a selection exactly as the web's editor does
(BlockNote's `toggleStyles`, held by shared cases), and ⌥⌘0 to ⌥⌘3, ⇧⌘7, ⇧⌘8, ⇧⌘9 and ⌥⌘Q set the line's kind by
the page's rules. The edit menu over a selection gains Strike and Code. Before any of it, the `@` list keeps its
highlighted day when the width crosses 900 points.

**Architecture:** The web's export script gains `fixtures/core/styles/toggle.json`, made by BlockNote's own
`toggleStyles` run headless (Task 2, its own pull request, no change under `src/`). The Core gets `InlineStyle` and
`InlineContent.toggle(_:in:)`, tiptap's `toggleMark` over the stored runs, and `EditablePage.toggleStyle(_:of:in:)`
(Task 3); `LineStyle`, `lineStyle(of:)`, `canSetKind(_:of:)`, `canPress(_:at:)` and the `/` list's pick with no `/`
(Task 4). The editor gets the style and block actions on `LineTextView` (B/I/U by overriding the system's actions) and
the edit menu's items (Task 5), the Mac's Format menu built from `AppDelegate` (Task 6), the phone's bar (Task 7), Aa's
menu and `+` (Task 8), and iPad's groups, VoiceOver and the large-content viewer (Task 9). The cost is measured (Task
10), the slice looked at and recorded (Task 11); Task 12 is his.

**Tech Stack:** As 1f.3b: Swift 6 language mode, UIKit (`UIToolbar`, `UIBarButtonItem`, `UIMenu`,
`UIDeferredMenuElement`, `UIKeyCommand`, `UIMenuBuilder`, `UITextInputAssistantItem`, TextKit 2 text views), Swift
Testing, XCTest. TypeScript in Task 2 only (`scripts/export-core-fixtures.ts`). No change under `src/`; no word on
screen that the web does not show.

**Spec:** `docs/design/native-phase-1.md` §19 (19.7 in full; D86, D87, D88, D89, D90, D94, D97, D98, D99; 19.9's M1
and M10; 19.11's 1f.4 tests; 19.12's hand checks; 19.13's 1f.4 list; 19.14's three open questions; the "As built"
notes at lines 5263, 5337 and 5430; every "As built" note overrules the sentence beside it), and
`docs/plan/native-phase-1f-spike.md` (it measured nothing of the bar; its item 8 binds: `keyboardWillHide` is posted at
a drag's begin with no keyboard up). `docs/plan/native-phase-1f3b.md`'s Global Constraints, Rulings, Decisions and fix
wave bind as copied and corrected below. Where any of these disagrees with the code, the code wins, and this plan says
so under Corrections.

**Branches:** this plan was written on `claude/native-1f4-plan`, cut from `42562165` (main after slice 1f.3b). **Two
pull requests**: Task 2 alone, on `claude/native-1f4-web` cut from main (it touches the web's script and `fixtures/`),
and Tasks 1 and 3 to 12 on `claude/native-1f4` cut from main; that branch merges main (a merge commit, never a rebase)
once Task 2 is merged, before Task 3.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the `feat(native): …` or
  `fix(native): …` that makes them pass. The tests state what a person or a client of the code observes. **Exempt,
  each with what stands in for the red:** Task 2 (the web's script: no web code changes; the cases are BlockNote's own
  output, checked by the script's counts and by `--check`); Task 10 (measurements: each new bar shown to fail once with
  its limit turned to 0.001 ms, not committed); Task 11 (looks and docs: the looks test seen to fail once against the
  rule it pins made dead, not committed, recorded); Task 12 (his). **A red commit that does not compile is the accepted
  form of red in the Swift packages.** **A test that is green at once because an earlier task built its rule is a
  guard test: its commit message says so, and it is shown to bite with the rule it guards made dead (not committed,
  recorded under its task's Decisions).**
- **Every commit compiles, except a `test(native): … (red)` commit, which may fail to compile because it names what does
  not exist yet; its `feat` follows before anything else is built on the branch.**
- **Every new control or gesture gets a real-touch UI test INSIDE the task that builds it**, and the test asserts the
  awaited state is NOT yet true before the touch (or the key), and is shown to bite by making the touch or key dead
  once (not committed, recorded). This slice's: `testCommandBMakesTheSelectionBold` (Task 5), `testIndentAndOutdent`,
  `testUndoAndRedo`, `testHideKeyboard`, `testTheSlashListStandsAboveTheBar` (Task 7), `testAaTurnsALineIntoAHeading`,
  `testPlusOpensTheSlashList` (Task 8). **A coordinate tap is preceded by bringing its target on screen by its frame;
  a test aims after the keyboard has settled and asserts that it has (`waitForTheKeyboardToSettle`).** Real-touch UI
  tests do not run in CI; the builder runs them on the shared simulator and records the run.
- **No fixed-time waits where a condition can be waited on.** Tests wait with `soon` / `eventually`
  (`native/Tests/DayScreenFixtures.swift`) or, in the editor's tests, `Screen.wait(_:until:)`; a UI test waits with a
  bounded predicate expectation and never reads a frame once right after `waitForExistence`. `turns()` asserts an
  ABSENCE only, and only after a positive wait in the same test.
- **A count of work proves a cost rule, never a time.** This slice's counts: `DocumentViewController.barRowReads` (the
  row facts read: Aa's style, `+`'s row rule, and `press` asked twice on a copy), `barRefreshes` (the cheap refresh),
  `CaretList.applies`, 1f.2's `caretListPlacements`, and the reports a test counts through `controller.onChange` (as
  `SlashPickScreenTests.swift:160` does).
- **A premise about what the system does is MEASURED in the task's FIRST step, before anything is built on it; a
  builder who measures a premise false stops building on it, does what the task's "on no" line says, and records the
  numbers.** Known and binding (1f.2): `typeKey(.downArrow, modifierFlags: [])` is delivered with the software keyboard
  up, Escape and Delete are not; a system list row of the caret list is 52 pt at `.large`, never 44.
- **Ids and offsets are UTF-16 code units everywhere in this slice**; a date chip, a page link or any token is one
  unit; a link's words count, the link itself takes none (as ProseMirror's positions do).
- **The simulator is shared and only ever `name=iPhone 17,OS=26.5`.** Every `xcodebuild` invocation (a build, a test,
  a `ui-test.sh` part or class) runs inside the lock: `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock;
  mkdir -p "$(dirname "$SIM_LOCK")"; until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10; done`, then the command, then
  `rmdir "$SIM_LOCK"` (pass or fail). Each is bounded by a watchdog (this Mac has no `timeout` command): **ten minutes
  for one suite, twenty-five for all of `DaythreadEditorTests`, thirty for all of `DaythreadTests` or for one
  `ui-test.sh` class alone, fifty for one `ui-test.sh` part.** A failed async XCTest can hang holding the lock. A
  typing measurement counts only from a run during which no other build ran. `-project` and `-derivedDataPath` are
  absolute paths.
- **Nothing on the simulator's own settings is changed: never its date, time, zone, language, keyboards or settings;
  no `simctl ui`; no orientation; the shared pasteboard neither written nor read.** Text size only by the launch
  argument `-UIPreferredContentSizeCategoryName <category>`; appearance only by `XCUIDevice.shared.appearance`, put
  back to `.light` in a synchronous teardown block, pass or fail. The software keyboard is turned to English with the
  app's own `useKeyboard(.english)`.
- **No seeded UI run starts between local 00:00 and 01:00** (the zone data's hour), nor runs into it: each part, each
  class run, each looks run. **Evidence pictures only from the seeded worlds.**
- **CI's compiler is Xcode 26.6 (the builders' is 27.2), and it refuses:** a test constant named after a function its
  own initialiser calls inside `#require` or `XCTUnwrap` (this slice's names to avoid: `toggle`, `style`, `bar`,
  `items`, `menu`, `press`, `kind`, `rows`, `line`); an `await` inside an `XCTUnwrap`, `XCTAssert…` or `#expect`
  autoclosure (await into a constant first); `Task.detached { … }.value` written inside a test function (the detached
  call goes in a function of its own); an async `@MainActor` teardown in a UI test (end the app in a synchronous block
  and talk to the server from a nonisolated one, `endTheAppFirstWhenDone`'s pattern). The controller reads CI after
  every merged task.
- **`-test-iterations N` does not repeat a Swift Testing suite.** To repeat one: build once with `build-for-testing`,
  then loop `test-without-building` with the same `-only-testing:` and derived data, inside one taking of the lock.
- **The whole run is five runs, each its own taking of the lock with its own watchdog**: all of
  `DaythreadEditorTests` (about 5 minutes; 25), the app's unit tests (about 14; 30), `ui-test.sh --part a` (29.5 before
  this slice, about 8 more with `BarUITests`; 50), `ui-test.sh --part b` (32.3; 50), and the cost suites on request
  (25). **It is the controller's, once, on the slice's final head (1f.3b's P26), never a builder's.** Its counts are the
  runs' counts summed. **`ui-test.sh --part a -only-testing:…` runs the whole part AND the named ones; one class is run
  with `-only-testing:` and no `--part`.**
- **Free disk is checked before every test phase**: `df -g /System/Volumes/Data | awk 'NR==2 {print $4}'`; under 20
  (GB), the builder stops and reports. **Every `xcodebuild` builds into ONE derived data folder,
  `"$ROOT/native/DerivedData"`**; the one exception is Task 10's main worktree, deleted once its numbers are recorded.
- **A fresh worktree has no `node_modules`:** the builder links the main checkout's,
  `ln -s /Users/dogrod/Developer/daythread/node_modules "$ROOT/node_modules"` (never `npm install` into the main
  checkout; `git status --short` shows nothing for the link, else stop and report).
- **The Native CI job takes 45 to 80 minutes of its 90-minute limit and stops at its first failing step; a new push
  cancels the run in progress.** Push a head only when its own suites pass locally. **The draft pull request of
  `claude/native-1f4` is opened at Task 1's `fix` commit** so CI runs on every pushed head; a push that takes the job
  past 80 minutes is reported.
- **Hosted package tests cannot run on Mac Catalyst**: the Mac is the Catalyst build, Task 5's menu probe and his hand
  checks. **One simulator, an iPhone:** iPad's groups are proven as far as a hosted test can (Task 9); the hardware
  keys by the line's own key commands performed (`Screen.press`, asked first by `Screen.takesKey`) and by one real key
  (Task 5); iPad and the Mac are his.
- **A menu's or action's item in a hosted test runs through `performWithSender(nil, target: nil)`; a bar item through
  its `primaryAction`'s `performWithSender(nil, target: nil)`; Aa's items through `FormattingBar.lineStyleMenu(for:)`'s
  actions.** Only the real-touch tests prove a touch reaches them.
- **The tests' fake server (`TestServer`) hands its next scripted answer to WHICHEVER call arrives**; script an answer
  only after every earlier call was sent and answered.
- **A UI class added by a task is added to a part of `ui-test.sh` in that task's RED commit.** This slice adds
  `BarUITests` (Task 5's red) to **part a**: part a 29.5 minutes and part b 32.3 (1f.3b's whole run), and seven tests of
  about a minute each bring part a to about 37.5, within ten minutes of b. Task 11 rebalances if the measured parts
  differ by more than ten.
- **`BarUITests` writes on the lines seed (3750)** with `LinesSeedTests`' `stopIfTheSeedChanged()`, `seedDocument()`
  and `restoreTheSeedWhenDone(_:)`, as `SlashUITests` does; a restore uses the throwing forms in
  `native/UITests/Launch.swift`. No UI test types a date word.
- **Merging, not overwriting (Brian, 2026-11-26).** Nothing of the save path changes. A toggle, a kind set from Aa or a
  key, an indent or outdent from the bar, and a `+` pick are each one change of the page, reported through `onChange`
  once (twice when a composition is committed first and the commit changed the words).
- **Every item of the bar, every style or kind action and every key of this slice commits his composition first**
  (`commitComposition()`, `DocumentViewController.swift:907`), reads the words waiting (`applyPendingReplacement`, then
  `absorb`, as `pageTakes` does at `:2511`), then acts. The keys are not offered while text is marked
  (`canPerformAction` false), as ⌘/ is not.
- **The line's undo is emptied after a style toggle and after a kind change** (D97, the note at
  `native-phase-1.md:5430`): `restructure` already does it for a kind (`DocumentViewController.swift:2580-2581`); the
  toggle does it as `drawMadeChip` does (`:2435`).
- **The keystroke path, exactly.** With 1f.4, a keystroke adds only the bar's cheap refresh (`refreshBar`: the focused
  line's `canUndo` and `canRedo`, and whether words are selected, each item's `isEnabled` set only when it changes).
  The row facts (Aa's style, whether `+` may open, and `press(.shiftTab)` and `press(.tab)` asked on a copy of the
  page) are read when the caret enters another row and after a `redraw(pageID:pageDate:in:)`, never on a keystroke
  that stays in its row (Correction 3). Judged by M1 turn about and M10 (Task 10).
- **The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only.** Minimum iOS 26 and
  macOS 26; Swift 6 language mode; no `@unchecked Sendable` or `nonisolated(unsafe)`. Mac Catalyst keeps building.
  `DaythreadCore` imports Foundation only.
- **The server stays the authority. No change under `src/`**; Task 2 changes nothing the web shows or saves. **A web
  pull request that extends a shared fixture runs the Core's `swift test` before it is pushed** (1e.3a).
- **The typing budget is judged turn about by paired differences.** Main (in a detached worktree, `git worktree add
  --detach`, its own derived data) and the head are built once each, then run alternately, main then head, each pair
  back to back, **at least nine pairs over at least three sittings** (a sitting is one taking of the lock with nothing
  else running). For each test: the mean of head minus main, its standard error, the count of signs, every median
  printed beside its bar (300 lines 10.56 ms, 10 lines 4.0065 ms; the chip line has none). **A miss is the slice's
  when, on any test, the mean difference is above 0.1 ms AND above twice its standard error.** A miss stops the plan;
  **a builder who meets a missed bar anywhere runs main's control BEFORE it stops**, and reports both.
- **No model is ever called from a test** (`ui-test.sh` removes `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
  `OPENROUTER_BASE_URL`). **Never port 3000; never `.daythread-local/`.** Everything runs against the tests' fake
  server and the seeded local servers (3750 is this slice's); nothing against production.
- **A builder told to merge another task's work is given a COMMIT ID, never a branch name.** **Two tasks built side by
  side never append to the same place in this plan**: each builder writes under its own heading in "Cost, measured" and
  "Decisions made while building", and nowhere else in this file. **A builder writes its report at its worktree's
  root** (`REPORT-task-<n>.md`, not committed) and hands back its path. **A second report from a resumed builder is
  sent with SendMessage to "main".**
- **Commit messages end with the Co-Authored-By line the builder's own session instructions give; the plan names no
  model.** `feat(native): …`, `test(native): …`, `fix(native): …`, `docs(native): …`, English only.
- **A task whose proof is "the existing tests pass unchanged" records the suites' counts before and after, quoted.**
  The counts before this slice: `DaythreadEditorTests` 703 tests in 50 suites (one known issue, `PillTests`); the Core
  643 tests in 85 suites.
- **A render or screenshot a builder returns is looked at by the builder AND described plainly.** Every new thing on
  screen (the bar; Aa's menu open; the `/` list from `+` above the bar) is looked at on the real screen at the default
  and the largest text size, light and dark.
- Every on-screen and spoken string is one that exists, verbatim (the table below). `docs/design/native-system.md`
  gains, in the task that first shows each, only the paragraph it names. **Use the system component with its default
  appearance; configure, never restyle. The native UI mirrors the web's PHONE layout, rebuilt with native components;
  controls are quiet; no layout is invented.**
- `SchemaV2` of the local store does not change; nothing of the bar is stored.
- **Carried, standing:** if `DraftUITests.swift:400` or `:1167` flakes in any run, it takes 1f.3a Task 2's ordering;
  `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it`'s CI flake (1f.2) is not this slice's
  unless a task touches how the list keeps a line in place.

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock, after the free-disk check. **Every `-derivedDataPath` is `"$ROOT/native/DerivedData"`.**

- **The web (Task 2):** `npm test` (pass: `# fail 0`); `npm run typecheck` (exit 0); `npm run fixtures`; **fixtures
  as CI checks them:** `node scripts/export-core-fixtures.ts --check` and
  `TZ=America/Vancouver FUTURE_DAYS_CONTRACT=1 node scripts/export-core-fixtures.ts --check` (exit 0, no file listed).
- **Core:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`. This slice's suites: `StyleCaseCountTests`,
  `StyleToggleCaseTests`, `StyleToggleTests` (Task 3); `LineStyleTests`, `CanPressTests`, `ButtonPickTests` (Task 4).
  `SetKindTests`, `SlashPickTests`, `NestingTests`, `InlineContentTests` stay green unchanged.
- **Editor (on the simulator):** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme
  DaythreadEditor -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath
  "$ROOT/native/DerivedData" -only-testing:DaythreadEditorTests/OnScreen/<Suite>` (watchdog 10);
  `-only-testing:DaythreadEditorTests` for all (watchdog 25). This slice's suites: `DateListAccessTests` (Task 1),
  `StyleKeyTests`, `EditMenuTests` (5), `FormatMenuTests` (6), `FormattingBarTests` (7), `LineStyleMenuTests`,
  `InsertBlockTests` (8), `BarAccessTests` (9), `BarCostTests` (10, on request). 1f.2's and 1f.3b's `SlashOpenTests`,
  `SlashPickScreenTests`, `SlashKeyTests`, `KeyTests`, `InputMethodTests`, `CaretListTests`, `DateListKeyTests` stay
  green unchanged (counts quoted). **As CI also runs it:** `cd "$ROOT/native/Packages/DaythreadEditor" && swift test`.
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all (watchdog 30). This slice changes no
  app suite.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread -destination
  'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData" CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** one class: `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/BarUITests[/<test>]`
  (watchdog 30, no `--part`); a part: `"$ROOT/native/scripts/ui-test.sh" --part a` (watchdog 50); the parts listed, no
  server, no simulator: `"$ROOT/native/scripts/ui-test.sh" --list-parts` (`BarUITests` in part a only).
- **The typing budget:** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app unit test command and
  `-only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_150th_line_of_300
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_the_5th_line_of_10
  -only-testing:DaythreadTests/TypingFeelTests/test_typing_into_a_150th_line_of_300_holding_a_chip`, always turn about.
  **This slice's bars (on request):** `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the editor command and
  `-only-testing:DaythreadEditorTests/OnScreen/BarCostTests`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`); for `swift test`, `Test run with N tests in M suites
passed after …` with no `failed`; for `--check`, exit 0 with no file listed; for `npm test`, `# fail 0`; for the budget,
the paired rule; for `BarCostTests`, each count asserted and each printed median under its bar.

### The strings this slice shows

- **The bar's items' labels** (VoiceOver, the large-content viewer, iPad's groups): `Line style`, `Insert block`,
  `Outdent`, `Indent`, `Undo`, `Redo`, `Hide keyboard`. Source: the `aria-label`s at `page-editor.tsx:3104-3114`.
- **Aa's menu and the Mac's Format menu (line styles), in this order:** `Body`, `Heading 1`, `Heading 2`,
  `Heading 3`, `Bullet`, `Numbered`, `To-do`, `Quote`. Source: `lineStyles`' labels, `page-editor.tsx:196-200`.
- **The edit menu's added items and the Mac's Format menu (text styles), in this order:** `Bold`, `Italic`,
  `Underline`, `Strike`, `Code`. Source: BlockNote's `en` tooltips,
  `node_modules/@blocknote/core/src/i18n/locales/en.ts:252-268`.
- **Spoken when `+` opens the list:** `9 choices` (1f.2's form, `DocumentViewController.choices`).
- **The `/` list's rows from `+`:** 1f.2's nine titles, unchanged (`SlashList`).
- **Kept:** every string of 1c's to 1f.3b's tables, unchanged; the menus' own titles (`Format`) are the system's.

The bar's items show symbols, no words: `textformat`, `plus`, `decrease.indent`, `increase.indent`,
`arrow.uturn.backward`, `arrow.uturn.forward`, `keyboard.chevron.compact.down` (§19.7). The key commands carry no
`discoverabilityTitle` (`LineTextView.swift:367`'s rule); on the Mac the menu's items carry the titles above.

## Corrections to the spec made by this plan

Each with its reason and what it costs if it is wrong.

1. **§19.7's `editMenu(for:suggestedActions:)` is the text view delegate's
   `textView(_:editMenuForTextIn:suggestedActions:)`**, implemented by the lines' delegate (`LineInput`,
   `DocumentViewController.swift:1286`); a `UITextView` has no overridable `editMenu(for:)`. *Cost if wrong:* none to
   a person; a builder hunting the wrong name.
2. **Quote has a key: ⌥⌘Q.** §19.7 lists the block keys without one, but BlockNote 0.56 binds `Mod-Alt-q` to quote
   (`node_modules/@blocknote/core/src/blocks/Quote/block.ts:60`). The phone and iPad take it; the Mac keeps it only
   if Task 5's probe finds it free (macOS offers ⌥⌘Q as the alternate of Quit in many apps), as D99 keeps ⇧⌘S. *Cost if
   wrong:* one key the web has and the app lacks, or one more key to drop on the Mac.
3. **The bar's row facts are read when the caret enters another row and after every page redraw, not at every caret
   move.** §19.7 and M10 ask `press` on a copy "at each caret move"; §19.9's own Missed line names this as the fallback.
   It is taken up front because it is exact: `press(.tab)` and `press(.shiftTab)` read only the caret's block, never
   its offset (`indent(at:)` and `unindent(at:)`, `EditablePage+Nesting.swift:8-29`), and every change of the page's
   structure ends in `redraw(pageID:pageDate:in:)` (`DocumentViewController.swift:967`; a keystroke in a row redraws
   nothing). A Core guard test pins the premise (`CanPressTests.nesting_reads_no_offset`, Task 4). *Cost if wrong:* a
   later nesting rule that reads the offset would leave the buttons stale inside a row; the guard test then fails.
4. **§19.7's line references are stale:** `takeKeyboard` is at `DocumentViewController.swift:1193` (it copies the bar
   at `:1212`), `pageTakes` at `:2511`, `press(_:at:)` at `EditablePage.swift:83`. *Cost if wrong:* none.
5. **§19.14's third open question is answered yes: BlockNote's `toggleStyles` runs headless in node** (measured while
   this plan was written: `BlockNoteEditor.create` with no `document`, a stand-in `dateMention` spec, links, then
   `toggleStyles`), so the style toggle's shared cases come from BlockNote itself, as `styles/toggle.json`, a file
   §19.10 does not list (Task 2). *Cost if wrong:* Task 2's Step 1 measures it again; on no, the cases are written by
   hand from tiptap's rules, each naming its line of `@tiptap/core`.
6. **The style toggle is tiptap's `toggleMark`, which §19 states only as "toggle":** a style is on over a selection when
   the text carrying it, plus the text carrying a style that excludes it (code excludes every style), covers all the
   selected text, counting only text and marked inline nodes (`isMarkActive`, `@tiptap/core/dist/index.js:2124-2160`);
   if on, it is removed; else it is added wherever it may be (`setMark`, `:2676`), and code added clears every other
   style and a link (`code`'s `excludes: '_'`). The cases pin each clause. *Cost if wrong:* the cases fail first.

## Rulings where section 19 is silent

Each with what it costs if it is wrong.

1. **`+`'s query starts at the caret.** The web's `+` sets the query's start one unit after the caret
   (`SuggestionMenu.ts`: `queryStartPos = trackedPosition() + trigger.length` with no trigger inserted), so its list
   filters from the second letter typed and its pick leaves the first letter; that is not brought across. *Cost if
   wrong:* the app's list narrows one letter sooner than the web's.
2. **`+` is off while words are selected**; the other items act as with a caret (outdent and indent keep the
   selection). The web hides its whole bar then (`styles.css:1131`); a keyboard accessory cannot hide without the
   keyboard's frame jumping. *Cost if wrong:* one disabled item.
3. **`+` closes any list open at the caret first**, then opens the `/` list at the caret; Backspace past its start, a
   selection, another row or the keyboard going closes it, as a typed `/`'s list closes (1f.2's Ruling 9). *Cost if
   wrong:* a second list cannot open over the first anyway.
4. **Aa's checked item stays enabled and does nothing** (the web's `setStyle` returns when the line already has the
   style, `page-editor.tsx:2424`); a heading of level 4 to 6 reads as `Heading 3` checked (`styleOf`'s clamp,
   `:203`). A line with no style (`lineStyle(of:)` nil) disables Aa (`disabled={!lineStyle}`). *Cost if wrong:* a
   level-5 heading cannot become level 3 from Aa, as on the web.
5. **A toggle over a selection holding no text (only chips) changes nothing and reports nothing; a toggle that changes
   no run's styles keeps the stored words as they were** (no join, no rewrite). *Cost if wrong:* none seen.
6. **A toggled line's runs are written as the web writes them:** each text run `{"type":"text","text":…,"styles":{…}}`,
   the styles in the schema's order (bold, italic, underline, strike, code, textColor, backgroundColor, then any other
   key as read), equal neighbours joined across the line, links' and tokens' own keys kept. *Cost if wrong:* a text
   run's key the web would also drop on its next save.
7. **A token never takes a style.** The web's `setMark` puts a mark on an atom in its editor state, but the stored chip
   carries no styles (BlockNote writes custom inline content without them), so the stored result is the same. *Cost if
   wrong:* none in the stored words.
8. **After a toggle the selection is kept exactly and the typing attributes are read again** (`setTypingAttributes`,
   `DocumentViewController.swift:2827`), as after a chip. *Cost if wrong:* the caret's look.
9. **The bar's placement goes by the idiom:** `.phone` the accessory; `.pad` the assistant groups; `.mac` nothing.
   `DocumentViewController.barPlacement` is a seam tests set. iPad's groups are added to the system's own (its undo,
   redo and paste stay), leading `[Aa, +]` after the system's leading group, trailing `[outdent, indent]` before its
   trailing group. *Cost if wrong:* the order of iPad's items.
10. **Undo and redo are enabled from the focused line's `undoManager`** (`canUndo`, `canRedo`), refreshed at every text
    change, selection change, `NSUndoManagerDidUndoChange`, `DidRedoChange` and `DidCloseUndoGroup` of that manager,
    and after each place this code empties it. The web never disables them (`page-editor.tsx:3110-3111`); D88 does.
    *Cost if wrong:* a button that looks on and does nothing, or the reverse, for one turn.
11. **Hide keyboard is `view.endEditing(true)`**; whatever a resign does (the list closes, the line saves) follows.
    *Cost if wrong:* none.
12. **The block keys are ⌥⌘0 Body, ⌥⌘1 to ⌥⌘3 the headings, ⇧⌘7 Numbered, ⇧⌘8 Bullet, ⇧⌘9 To-do, ⌥⌘Q Quote,
    applied by `setKind`'s rules** (the web's BlockNote applies them to any line, a to-do and a nested line included;
    D90 and D94 bind here). BlockNote's ⌥⌘4 to ⌥⌘6 and ⇧⌘6 (toggle list) are not given: the app draws no such kinds.
    *Cost if wrong:* three keys the web has.
13. **On the Mac, the system's Format menu's children are replaced** by two inline groups, the eight line styles then
    the five text styles: the system's Font and Text submenus set attributes the Core never sees (D89). The line's
    style is checked there as in Aa. *Cost if wrong:* the system's Show Fonts and alignment items, which did nothing.
14. **The edit menu's style items are offered over a non-empty selection with nothing marked** (D89's empty caret does
    nothing), on every device, on the Mac's context menu too. *Cost if wrong:* none.
15. **The keys and the Mac's items call one set of actions on `LineTextView`** (`toggleBoldface(_:)`,
    `toggleItalics(_:)`, `toggleUnderline(_:)`, `toggleStrike(_:)`, `toggleCode(_:)`, `setLineStyle(_:)`), gated by
    `canPerformAction`; on Catalyst the line's own key commands for them are compiled out and the menu's carry the keys,
    so no key is bound twice. *Cost if wrong:* a key bound twice warns in the console.
16. **The bar's row facts while the keyboard holder holds the keyboard are left as they were; the items act on
    `focusedLine` and do nothing without one** (§19.7). *Cost if wrong:* none (the hold is within one restructure).

## Review Focus

1. The toggle equals BlockNote's on every shared case, tokens and links included:
   `StyleToggleCaseTests.the_toggle_writes_what_blocknote_writes` (Task 3).
2. A keystroke reads no row facts and a move to another row reads them once:
   `FormattingBarTests.a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once` (Task 7).
3. Every item and key commits his composition first and then acts once:
   `FormattingBarTests.an_item_commits_his_composition_first` (Task 7) and
   `StyleKeyTests.a_style_key_is_not_offered_while_he_composes` (Task 5).
4. A toggle and a kind change report once and empty the line's undo, and Undo goes off:
   `StyleKeyTests.a_toggle_reports_once_and_empties_the_undo` (Task 5),
   `FormattingBarTests.undo_is_off_after_a_change_of_kind` (Task 7).
5. `+` inserts no `/`, picks from an empty query, and is off in a to-do and over a selection:
   `InsertBlockTests.plus_opens_the_list_with_nothing_typed_and_picks` and
   `InsertBlockTests.plus_is_off_in_a_to_do_and_over_a_selection` (Task 8).

## Tasks

### Task 1: The `@` list keeps its highlighted day across 900 points

Carried from 1f.3b's fix wave, item 4 (ruling P36). `CaretList.show(_:keepingHighlight:)`
(`CaretList.swift:271`) keeps the highlight only while `sameWords` holds (`:286`); a width crossing changes every
badge, so the highlight returns to row 0. The fix keeps it by title for that call.

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/CaretList.swift` (`show`, `sameWords`).
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift`
  (`viewDidLayoutSubviews` `:567-568`, `showCaretList` `:666`, `showSlashRows` `:2143`, `readSlash` `:2234`,
  `showDateRows` `:2335`, `readDateList` `:2469`).
- Test: `native/Packages/DaythreadEditor/Tests/DaythreadEditorTests/DateListAccessTests.swift`.

**Interfaces:**
- Consumes: `CaretList.show(_ rows: [Row], keepingHighlight: Bool = false)`.
- Produces (replacing it; every caller changed in this task):
  ```swift
  /// How `show` places the highlight.
  enum Highlight: Equatable {
    /// The first row that can be picked (Ruling 6 of 1f.2: a new query).
    case first
    /// Kept while the rows' words are the same (a redraw of the same query).
    case kept
    /// Kept while the rows' titles are the same, in order (the width crossed 900 points: only the badges changed).
    case keptByTitle
  }
  func show(_ rows: [Row], highlight: Highlight = .first)
  ```
  `showCaretList(_:anchor:in:highlight:opening:onPick:)`, `showSlashRows(_:in:highlight:opening:)`,
  `showDateRows(_:in:highlight:opening:)`; `:568` passes `.keptByTitle`; `readSlash` and `readDateList` pass
  `queryChanged ? .first : .kept` and `changed ? .first : .kept`. Kept in every case only when the kept row is still
  pickable.

- [ ] **Step 1: The red test.** In `DateListAccessTests`, delete the two `#expect(shown.highlighted == 0)` of
  `at_regular_width_the_rows_carry_their_badge` (`:221`, `:228`: one row, they cannot fail) and add:
  ```swift
  @Test func the_highlighted_day_stays_across_900_points() throws {
    let screen = try editing(width: 1024, height: 768)
    screen.window.traitOverrides.horizontalSizeClass = .regular
    #expect(screen.wait { screen.list.traitCollection.horizontalSizeClass == .regular })
    let typedIn = try screen.focus(Row.p.rawValue)
    typedIn.insertText("@")
    let shown = try panel(screen)
    try screen.press(typedIn, UIKeyCommand.inputDownArrow)
    try screen.press(typedIn, UIKeyCommand.inputDownArrow)
    #expect(shown.highlighted == 2)
    #expect(shown.rows.map(\.title) == fourDays)
    // narrow to 390 (compact), wait for `screen.list.bounds.width == 390`
    #expect(shown.rows.map(\.secondary) == [nil, nil, nil, nil], "the badges went")
    #expect(shown.highlighted == 2, "Sat, Nov 28 stays highlighted")
    // widen to 1024 (regular), wait for 1024
    #expect(shown.rows.map(\.secondary) == ["Today", "Tomorrow", "in 2 days", "in 3 days"])
    #expect(shown.highlighted == 2)
  }
  ```
  Run `DateListAccessTests`: the new test fails at the first `highlighted == 2` after narrowing (it is 0). Commit
  `test(native): the highlighted day stays when the width crosses 900 points (red)`.
- [ ] **Step 2: The fix** as in Interfaces. Run `DateListAccessTests`, `DateListKeyTests`, `SlashKeyTests`,
  `CaretListTests`: pass, counts quoted. Then `swift test` in the editor package. Commit
  `fix(native): the date list keeps its highlighted day when the width crosses 900 points`. Open the draft pull
  request of `claude/native-1f4`.

### Task 2: The web: `styles/toggle.json` from BlockNote's own `toggleStyles` (its own pull request)

**Exempt** (Global Constraints). **Why a web task:** the shared cases are the only way the app's toggle is held to
the web's editor rather than to a reading of tiptap; BlockNote runs headless (Correction 5), so the cases are its
output, made by the export script that already makes every other shared case. Nothing under `src/` changes: the web's
toggle is BlockNote's, not the app's code, so there is nothing of the web to lift. First among the tasks that need it
(Task 3).

**Files:**
- Modify: `scripts/export-core-fixtures.ts` (a section `styles/toggle.json`, before `// ---- README`, `:3926`; the
  README's list gains one line).
- Create (generated): `fixtures/core/styles/toggle.json`; modify (generated): `fixtures/core/README.md`.

**Interfaces:**
- Produces: `fixtures/core/styles/toggle.json`, an array of `{ name, content, range: [start, end], style, after }`:
  `content` a line's stored words (an array of inline content, or a string), `range` UTF-16 units in the line's words
  (a token one unit), `style` one of `bold`, `italic`, `underline`, `strike`, `code`, and `after` the line's content as
  `editor.document[0].content` after `toggleStyles({ [style]: true })` over that range, or `null` when the document did
  not change (compared as JSON before and after). Made in a `BlockNoteSchema` of `defaultBlockSpecs` and
  `defaultInlineContentSpecs` plus stand-in `dateMention` and `pageRef` specs made with `createInlineContentSpec`, with
  the same `type`, `propSchema` and `content: 'none'` as `page-editor.tsx:168` and `:178` (a comment names those lines;
  the render returns a stub, never drawn). The selection is set with `_tiptapEditor.commands.setTextSelection({ from: 3
  + start, to: 3 + end })` on a document of one paragraph (its words start at position 3).
- The README line: ``- `styles/toggle.json`: `{ name, content, range, style, after }`, BlockNote's `toggleStyles` over
  `range` (UTF-16 units, a token one unit) in a line holding `content`; `after` the line's content written after it,
  `null` when nothing changed.``

The 22 cases, by name (each `content` as BlockNote writes it, `{"type":"text","text":…,"styles":{…}}`):
`bold-part-of-plain-words` (the string `plain words`, 0..<5); `bold-off-a-bold-run`; `bold-over-half-bold`;
`bold-over-bold-plain-italic`; `bold-over-italic-and-plain`; `bold-over-bold-and-italic`; `bold-off-bold-beside-code`
(bold `a`, code `b`: removed, code counting as covered); `bold-skips-code` (code `a`, plain `b`: only `b` bold);
`code-clears-other-styles` (strike and textColor `ab`, plain `cd`: one code run `abcd`); `code-off`;
`code-over-code-and-bold`; `code-drops-a-link` (`go ` and a link `site`: one code run `go site`);
`strike-inside-a-link` (2 units inside the link's words: the link kept, its words split); `italic-over-words-a-chip-
and-a-link`; `bold-over-a-chip-alone` (`after` null); `bold-off-bold-beside-a-chip`; `italic-keeps-a-colour`
(`{"italic":true,"textColor":"red"}`); `underline-orders-the-styles` (bold and italic, then underline: written
bold, italic, underline); `bold-on-unjoined-runs` (`ab` and `cd` stored apart, bold over `cd`: `ab` then bold `cd`);
`empty-range` (`after` null); `bold-over-an-emoji` (`a😀b`, 1..<3); `italic-over-a-page-link` (words, a `pageRef`,
words).

- [ ] **Step 1: Measure the premise** (§19.14's third question, the first task it binds): a scratch run of the section
  alone (`node scripts/export-core-fixtures.ts` with the section's expectations) makes all 22 without a DOM. **On yes:**
  as above. **On no:** stop and report; the controller then rules hand-written cases (Correction 5's cost).
- [ ] **Step 2:** The section, with `expect('styles/toggle: the cases', cases.length, 22)` and one `expectRows` line per
  case (`name`, `after` null or not) as `chips/made` does (`:828`); `npm run fixtures`; both `--check` forms;
  `npm test`; `npm run typecheck`; the Core's `swift test` (unchanged: no Core test reads the file yet). Commit
  `test(core): the shared cases of a style toggled, from BlockNote's own toggleStyles`.
- [ ] **Step 3:** Push `claude/native-1f4-web` and open its pull request to main; the controller merges it when CI is
  green.

### Task 3: Core: a style toggled over a selection (D89)

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/InlineStyle.swift`,
  `native/Packages/DaythreadCore/Sources/DaythreadCore/InlineContent+Styles.swift`,
  `native/Packages/DaythreadCore/Sources/DaythreadCore/EditablePage+Styles.swift`.
- Modify: `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/Fixtures.swift` (`toggleCases()` beside `madeCases()`,
  `:189`).
- Test: `StyleCaseCountTests.swift`, `StyleToggleCaseTests.swift`, `StyleToggleTests.swift` in
  `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/`.

**Interfaces:**
- Consumes: `InlineContent` (`InlineContent.swift:7`; `Item.text(String, raw: JSONObject)`, `.link(items:raw:)`,
  `.token(JSONValue)`; `json`, `wholeCharacters`), `EditablePage.editablePath(of:)`, `markChanged()`, `isReadable`.
- Produces:
  ```swift
  public enum InlineStyle: String, CaseIterable, Sendable {
    case bold, italic, underline, strike, code
    /// BlockNote's `en` tooltip: "Bold", "Italic", "Underline", "Strike", "Code".
    public var title: String { get }
  }
  extension InlineContent {
    /// BlockNote's `toggleStyles({ [style]: true })` over `range` (Correction 6, Rulings 5 to 7): true when a run's
    /// styles changed; false, the words untouched, for an empty range or one that changes nothing.
    public mutating func toggle(_ style: InlineStyle, in range: Range<Int>) -> Bool
  }
  extension EditablePage {
    /// The toggle in a line of the page: false, the page unchanged, when the page is unreadable, the block is not one
    /// of its lines, or nothing changed; else the line's content is the toggled words and the page is changed.
    public mutating func toggleStyle(_ style: InlineStyle, of block: String, in range: Range<Int>) -> Bool
  }
  ```
  The range is clamped to the words and snapped outward to whole characters (`wholeCharacters`), as `replace` does.

- [ ] **Step 1: The red tests.**
  - `StyleCaseCountTests.the_shared_cases_are_all_there`: `try Fixtures.toggleCases().count == 22`.
  - `StyleToggleCaseTests.the_toggle_writes_what_blocknote_writes` (`@Test(arguments: try Fixtures.toggleCases())`):
    `var words = InlineContent(case["content"])`; `let changed = words.toggle(style, in: start..<end)`;
    `#expect(changed == (after != nil))`; when `after` is non-null, `#expect(words.json == after)`; when null,
    `#expect(words.json == case["content"])` (kept as stored, Ruling 5).
  - `StyleToggleTests`: `a_toggle_changes_the_page_once` (`toggleStyle(.bold, of: "p", in: 0..<5)` true, `document`
    holds `"bold":true` on `plain`, the other lines' bytes unchanged); `a_toggle_in_a_to_do_s_words_is_allowed`
    (a task line's words bold, its `taskId` and props kept); `nothing_changes_where_the_page_refuses` (an unreadable
    page, an unknown block, an empty range: false, `document` byte-equal); `a_range_inside_a_pair_takes_the_whole_
    character` (`a😀b`, 2..<3: the emoji bold).
  Run the Core: the suites do not compile. Commit `test(native): a style toggled over a selection, held to BlockNote's
  cases (red)`.
- [ ] **Step 2:** The port. Read the line's runs flattened to (text, styles, link) pieces in UTF-16 units; tokens
  carry no styles and count toward nothing (Ruling 7); decide on or off by Correction 6; set or remove; write back with
  Ruling 6. Run the Core: all pass, 643 before plus the new. Commit `feat(native): a style toggled over a selection,
  as the web's editor does`.

### Task 4: Core: the line's style, the page's answers for the bar, and a pick with no `/`

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/LineStyle.swift`.
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/EditablePage+Kinds.swift` (`setKind` `:10`, `canPick`
  `:23`, `pick` `:39`, `removing` `:78`), `EditablePage.swift` (`canPress` after `press`, `:83`).
- Test: `LineStyleTests.swift`, `CanPressTests.swift`, `ButtonPickTests.swift` in the Core's tests.

**Interfaces:**
- Consumes: `NewBlock.Kind` (`paragraph, heading(level:), bullet, numbered(start:), quote, divider, todo`), `holds`,
  `canHoldHeading(at:)`, `press(_:at:)`.
- Produces:
  ```swift
  /// The web's eight line styles (`page-editor.tsx:196-200`), in its order.
  public enum LineStyle: String, CaseIterable, Sendable {
    case body, heading1, heading2, heading3, bullet, numbered, todo, quote
    /// "Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote".
    public var title: String { get }
    /// .paragraph, .heading(level: 1...3), .bullet, .numbered(start: nil), .todo, .quote.
    public var kind: NewBlock.Kind { get }
  }
  extension EditablePage {
    /// The web's `styleOf`: a heading by its level clamped to 3, a task as To-do, nil for any other type or block.
    public func lineStyle(of block: String) -> LineStyle?
    /// Whether `setKind(kind, of: block)` would change the page; `setKind` asks it first.
    public func canSetKind(_ kind: NewBlock.Kind, of block: String) -> Bool
    /// Whether `press(key, at: caret)` would answer a caret, asked on a copy; the page is not changed.
    public func canPress(_ key: Key, at caret: Caret) -> Bool
    /// How the `/` list was opened: by a typed `/` (the range starts at it) or by the bar's `+` (Ruling 1: the range
    /// is the query alone, empty at first).
    public enum SlashOpener: Sendable { case typed, button }
  }
  // canPick(_:in:removing:opener:) and pick(_:in:removing:opener:), `opener` defaulting to `.typed`; with `.button`
  // the range may be empty and need not start at a `/`.
  ```

- [ ] **Step 1: The red tests.**
  - `LineStyleTests`: `the_eight_styles_in_the_web_s_order` (`allCases.map(\.title) == ["Body", "Heading 1",
    "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote"]`); `a_line_reads_as_the_web_reads_it` (a
    paragraph `.body`, heading level 2 `.heading2`, level 5 `.heading3`, a task `.todo`, a numbered list item with
    `start` 4 `.numbered`, a divider nil, an unknown id nil); `can_set_kind_answers_as_set_kind_does` (for each of the
    eight kinds on a paragraph, a nested bullet, a heading with a nested line and a task: `canSetKind(k, of:)` equals
    `setKind(k, of:) != nil` on a copy, and the page `canSetKind` was asked of is byte-equal after).
  - `CanPressTests`: `can_press_answers_as_press_does` (`.tab`, `.shiftTab` on every line of a page with a heading, a
    line under it, a first bullet, a second bullet, a nested bullet: equal to `press` on a copy; the page asked is
    byte-equal); `nesting_reads_no_offset` (guard of Correction 3: for every line and every offset 0...length,
    `canPress(.tab, …)` and `canPress(.shiftTab, …)` are the same as at offset 0; green at once, its commit says so, and
    it is shown to bite with `indent` made to refuse at offset > 0, not committed).
  - `ButtonPickTests`: `a_button_pick_needs_no_slash` (`canPick(.heading(level: 2), in: "p", removing: 4..<4, opener:
    .button)` true on `Long walk`-like words; `pick` inserts the heading after it, the words unchanged);
    `a_button_pick_takes_its_query` (`hea` typed at 4..<7: removed, the line's words back to what they were);
    `a_button_pick_is_refused_in_a_to_do`; `a_typed_pick_still_needs_its_slash` (`.typed` with `4..<4` false).
  Run the Core: does not compile. Commit `test(native): the line's style, the page's answers for the bar, a pick with no
  slash (red)`.
- [ ] **Step 2:** Build them; `setKind` asks `canSetKind` (one rule, not two). Run the Core: all pass; `SetKindTests`,
  `SlashPickTests`, `NestingTests` unchanged (counts quoted). Commit `feat(native): the line's style, canSetKind,
  canPress and a pick with no slash`.

### Task 5: The style and block keys, B/I/U through the system's actions, the edit menu (the first task on keys)

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/Cells/LineTextView.swift` (`LineTextViewDelegate`
  `:7-37`, `keyCommands` `:358-377`, `canPerformAction` `:382-391`; the overrides and actions below; `validate(_:)`).
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/StyleKeys.swift` (each `LineStyle`'s and
  `InlineStyle`'s key input and modifiers, and which of them the Mac keeps, from Step 1).
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift` (`toggle(_:in:)`,
  `setLineStyle(_:in:)`, `editMenu(for:suggested:)`, the `LineInput` methods, `:1286`).
- Test: `StyleKeyTests.swift`, `EditMenuTests.swift` in `Tests/DaythreadEditorTests/`; create
  `native/UITests/BarUITests.swift`; modify `native/scripts/ui-test.sh` (`part_a` gains `BarUITests`).

**Interfaces:**
- Consumes: Task 3's `toggleStyle(_:of:in:)`, Task 4's `LineStyle`, `canSetKind`, `setKind`; `restructure`
  (`:2558`), `redrawLine` (`:2838`), `setTypingAttributes` (`:2827`), `report()` (`:2584`), `commitComposition()`.
- Produces:
  ```swift
  // LineTextViewDelegate gains:
  func lineTextView(_ line: LineTextView, toggles style: InlineStyle)
  func lineTextView(_ line: LineTextView, canSet style: LineStyle) -> Bool
  func lineTextView(_ line: LineTextView, sets style: LineStyle)
  func lineTextViewStyle(_ line: LineTextView) -> LineStyle?
  // LineTextView:
  override func toggleBoldface(_ sender: Any?)   // and toggleItalics(_:), toggleUnderline(_:)
  @objc func toggleStrike(_ sender: Any?)
  @objc func toggleCode(_ sender: Any?)
  @objc func setLineStyle(_ sender: UICommand)   // `propertyList` is the LineStyle's rawValue
  override func validate(_ command: UICommand)   // `.on` for the line's own style
  // DocumentViewController (internal):
  @discardableResult func toggle(_ style: InlineStyle, in line: LineTextView) -> Bool
  @discardableResult func setLineStyle(_ style: LineStyle, in line: LineTextView) -> Bool
  func editMenu(for line: LineTextView, suggested: [UIMenuElement]) -> UIMenu?
  ```
  `canPerformAction`: the five toggles when `isEditable`, nothing marked and `selectedRange.length > 0`; `setLineStyle`
  when nothing is marked and the delegate's `canSet` (a checked style answers true and does nothing, Ruling 4). The
  toggle: commit, read the words waiting, `toggleStyle`, then (as `drawMadeChip`, `:2412-2435`) `redrawLine`, the
  selection put back, `setTypingAttributes`, `undoManager?.removeAllActions()`, `report()` once, `onTyped`. The kind:
  `setKind`, `restructure` with the selection kept, `report()` once, `onTyped`.
- Keys (not on Catalyst, Ruling 15; each `wantsPriorityOverSystemBehavior`, no title): ⇧⌘S `toggleStrike`, ⌘E
  `toggleCode`, and Ruling 12's eight block keys `setLineStyle`. ⌘B, ⌘I, ⌘U are the system's (Step 1).

- [ ] **Step 1: Measure §19.14's open questions before anything is built** (probes, none committed; each result under
  "Decisions, Task 5"):
  - **(a) What Catalyst's default menus bind (D99).** A probe in `AppDelegate.buildMenu(with:)` walks
    `builder.menu(for: .root)` and prints every `UIKeyCommand`'s menu, title, input, modifiers and action, then
    `exit(0)`; built for Catalyst and run once as
    `"$ROOT/native/DerivedData/Build/Products/Debug-maccatalyst/Daythread.app/Contents/MacOS/Daythread"
    -DaythreadServerURL http://127.0.0.1:9 -DaythreadStoreName probe-<uuid>` (no server answers there). For ⌘B, ⌘I,
    ⌘U, ⇧⌘S, ⌘E, ⌥⌘0 to ⌥⌘3, ⇧⌘7 to ⇧⌘9 and ⌥⌘Q: bound or free, and to what. **On free:** the Mac's item carries
    the key (Task 6). **On bound:** that key is not given on the Mac (D99's rule for ⇧⌘S, now for each); ⌘E stays
    without a key on the Mac either way (D99). ⌘B, ⌘I, ⌘U bound to `toggleBoldface:` and the others is the expected
    yes; bound to anything else, Task 6 gives them through its own items.
  - **(b) Whether ⌘B reaches the overridden `toggleBoldface(_:)` on the phone** with `allowsEditingTextAttributes`
    false and `canPerformAction` answering true over a selection. A probe UI test: the override (probe) inserts `⌘B`;
    a word of `Long walk` selected by a double tap; `typeKey("b", modifierFlags: .command)`; the line's value read.
    **On yes:** no key command of the app's own for B/I/U. **On no:** `LineTextView` adds ⌘B, ⌘I, ⌘U as its own key
    commands with the system's selectors (not on Catalyst), and `StyleKeyTests` presses them as it does the others.
  - **(c) Whether the system's B/I/U come into the edit menu** under the same conditions: the probe delegate prints
    `suggestedActions`' tree (titles, identifiers) when the menu shows over a double-tapped word. **On yes:** Strike
    and Code go into the submenu that holds `Bold`, after `Underline`. **On no:** the app adds one inline group at the
    menu's end: `Bold`, `Italic`, `Underline`, `Strike`, `Code`.
  - **(d) Whether ⇧⌘7 reaches a key command whose input is `"7"` with `[.shift, .command]`, and ⌥⌘1 one of `"1"` with
    `[.alternate, .command]`**, by the same probe's `typeKey`. **On no:** the shifted or optioned character (`&`, `*`,
    `(`; `¡`, `™`, `£`, `º`) is added as a second input of the same command.
  - **(e) Whether two lines' `undoManager` are the same object** (a hosted probe). Recorded; the bar reads the focused
    line's either way (Ruling 10).
- [ ] **Step 2: The red tests.**
  - `StyleKeyTests` (hosted, `Screen.editing` with a paragraph `p` holding `plain words`, a bullet, a heading, a task):
    `the_style_keys_are_the_line_s_over_a_selection` (`takesKey(line, "s", [.shift, .command])` and `"e", .command`
    true with 0..<5 selected; false with an empty caret); `command_shift_s_strikes_the_selection` (pressed:
    `blocks()` holds `"strike":true` on `plain`, `focus`'s selection still 0..<5); `bold_through_the_system_s_action`
    (`line.toggleBoldface(nil)`: `"bold":true` on `plain`; again: gone); `a_toggle_reports_once_and_empties_the_undo`
    (`x` typed then the selection made and toggled: one report counted for the toggle, `undoManager?.canUndo == false`);
    `a_style_key_is_not_offered_while_he_composes` (`setMarkedText("ni", …)` then `takesKey` false for ⇧⌘S and
    `canPerformAction(#selector(UIResponderStandardEditActions.toggleBoldface(_:)))` false);
    `the_block_keys_set_the_line_s_kind` (⌥⌘2 on `p`: a heading of level 2; ⇧⌘8 then a bullet; ⌥⌘Q a quote; ⇧⌘9 a
    to-do with `taskId` `editor-task:<id>`; ⌥⌘0 on a bullet: a paragraph); `a_block_key_keeps_the_page_s_rules`
    (⌥⌘1 on a nested bullet: not taken, the page byte-equal, D94; any block key on the task: not taken, D90);
    `a_block_key_reports_once_and_empties_the_undo`.
  - `EditMenuTests` (hosted): `the_edit_menu_gains_strike_and_code_over_a_selection` (calls the delegate's
    `textView(_:editMenuForTextIn:suggestedActions:)` with a stand-in system menu shaped as Step 1 (c) measured; the
    titles of the added items `["Strike", "Code"]` in the measured place, or the five on no; an action performed through
    `performWithSender(nil, target: nil)` toggles the selection); `nothing_is_added_at_an_empty_caret`.
  - `BarUITests.testCommandBMakesTheSelectionBold` (real key, 3750): a double tap on `walk` in `Long walk`; asserts the
    server's `Long walk` line holds no bold run (before the key); `typeKey("b", modifierFlags: .command)`; waits for the
    server's line to hold a run `walk` with `"bold":true` (`server.document(of:)` parsed). `BarUITests` joins `part_a`.
  Commit `test(native): the style and block keys and the edit menu's styles (red)`.
- [ ] **Step 3:** Build them. Run `StyleKeyTests`, `EditMenuTests`, `KeyTests`, `InputMethodTests`, `SlashKeyTests`,
  `DateListKeyTests`, then all of `DaythreadEditorTests` (counts quoted), the Catalyst build, and
  `BarUITests/testCommandBMakesTheSelectionBold` (shown to bite with the override made empty, not committed). Commit
  `feat(native): style and block keys, and Strike and Code in the edit menu`.

### Task 6: The Mac's Format menu

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/FormatMenu.swift`.
- Modify: `native/App/AppDelegate.swift` (`override func buildMenu(with builder: UIMenuBuilder)`, its body only under
  `#if targetEnvironment(macCatalyst)`).
- Test: `FormatMenuTests.swift` in `Tests/DaythreadEditorTests/` (hosted on the phone: the menu is a value).

**Interfaces:**
- Consumes: Task 5's selectors and `StyleKeys` (which keys the Mac keeps).
- Produces:
  ```swift
  public enum FormatMenu {
    /// Two inline groups: the eight line styles (`UIKeyCommand`s, action `setLineStyle(_:)`, `propertyList` the
    /// style's rawValue, the Mac's keys from `StyleKeys`), then the five text styles (B/I/U the system's selectors).
    public static func groups() -> [UIMenuElement]
    /// `builder.replaceChildren(ofMenu: .format) { _ in groups() }` (Ruling 13).
    public static func build(into builder: UIMenuBuilder)
  }
  ```
- [ ] **Step 1: The red tests.** `FormatMenuTests.the_format_menu_holds_the_web_s_styles_in_order` (titles `Body` …
  `Quote`, then `Bold` … `Code`; both groups `.displayInline`); `each_item_carries_its_key_where_the_mac_keeps_it`
  (⌥⌘2 on `Heading 2`; no key on `Code`; ⇧⌘S on `Strike` only if Task 5 found it free; ⌥⌘Q likewise);
  `a_line_style_item_sets_the_kind` (the `Heading 2` command's `propertyList` sent to the focused line through
  `setLineStyle(_:)`: a heading). Commit `test(native): the Mac's Format menu (red)`.
- [ ] **Step 2:** Build it; `AppDelegate` calls `FormatMenu.build(into:)` on Catalyst only. Run `FormatMenuTests`, the
  Catalyst build, and the probe of Task 5 (a) once more, printing the Format menu: the two groups and no `Font` or
  `Text` submenu. Commit `feat(native): the Mac's Format menu with the line and text styles`.

### Task 7: The phone's bar

**Files:**
- Create: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/FormattingBar.swift`.
- Modify: `LineTextView.swift` (`override var inputAccessoryView: UIView?`, asked of the delegate);
  `DocumentViewController.swift` (the bar's owner and state; `redraw` `:967` marks the row facts stale;
  `lineTextDidChange` `:2003` and `lineSelectionDidChange` `:2021` refresh; `restructure` `:2558`, `drawMadeChip`,
  `flatten` `:2847` refresh after their clears; `textViewDidBeginEditing` `:1315`).
- Test: `FormattingBarTests.swift`; `native/UITests/BarUITests.swift`.

**Interfaces:**
- Consumes: Task 4's `canPress`, `lineStyle(of:)`; `pageTakes(_:in:)` (`:2511`); `focusedLine` (`:2865`);
  `keyboardHolder` (`:1173`).
- Produces:
  ```swift
  /// What the bar shows; the row facts are read at a new row or after a redraw, the rest at every refresh.
  struct BarState: Equatable {
    var style: LineStyle?       // nil: Aa off (Ruling 4)
    var canInsert: Bool         // `+`: not in a to-do (D98), not over a selection (Ruling 2)
    var canOutdent: Bool        // canPress(.shiftTab, at:)
    var canIndent: Bool         // canPress(.tab, at:)
    var canUndo: Bool
    var canRedo: Bool
  }
  enum BarPlacement { case accessory, assistantItem, none }   // Ruling 9
  @MainActor final class FormattingBar {
    struct Actions {
      var lineStyle: (LineStyle) -> Void
      var insert, outdent, indent, undo, redo, hideKeyboard: () -> Void
    }
    init(actions: Actions)
    let toolbar: UIToolbar        // Aa, +, flexible space, outdent, indent, flexible space, undo, redo, flexible space,
                                  // hide keyboard (D86)
    func show(_ state: BarState)  // each item's isEnabled set only when it changes
    func lineStyleMenu(for state: BarState) -> UIMenu   // Task 8 fills it
  }
  // DocumentViewController (internal):
  var barPlacement: BarPlacement          // from the idiom at load; tests set it
  private(set) var barState: BarState?    // nil while no line has the keyboard
  private(set) var barRowReads: Int
  private(set) var barRefreshes: Int
  lazy var formattingBar: FormattingBar
  // LineTextViewDelegate gains: func lineTextViewAccessory(_ line: LineTextView) -> UIView?
  ```
  Each item is a plain `UIBarButtonItem(primaryAction:)` with the symbol and the label of the strings table; outdent and
  indent run `pageTakes(.shiftTab)` and `pageTakes(.tab)` after the commit; undo and redo the focused line's manager
  after the commit; hide keyboard `view.endEditing(true)`. `+` and Aa come in Task 8 (here placeholders: off).

- [ ] **Step 1: Measure the premises** (probes not committed): (a) with `inputAccessoryView` a `UIToolbar` on iOS 26.5,
  `app.toolbars.buttons["Indent"]` exists once a line is tapped, and the toolbar's height as the system sizes it; (b)
  `keyboardLayoutGuide`'s top includes the bar (the note at `native-phase-1.md:5263`): the guide's `layoutFrame.minY`
  in the window equals the toolbar's `frame.minY` within 1 pt. **On no to (b):** the caret list's placement takes the
  bar's top as `keyboardTop` (`DocumentViewController.swift:754`), and Step 2's UI test pins it. (c) whether a
  `UIToolbar` given to `takeKeyboard`'s holder (`:1212`) stays shown through a restructure (Tab from a hardware key).
- [ ] **Step 2: The red tests.**
  - `FormattingBarTests` (hosted; a page of a heading `h`, bullets `a` and `b`, a nested bullet `c` under `b`, a
    task `t`; `barPlacement = .accessory`): `the_focused_line_shows_the_bar` (`line.inputAccessoryView ===
    formattingBar.toolbar`; items' labels in order `["Line style", "Insert block", "Outdent", "Indent", "Undo",
    "Redo", "Hide keyboard"]`); `the_nesting_items_follow_the_row` (on `a`: indent off, outdent off; on `b`: indent on;
    on `c`: outdent on; on `h`: both off); `indent_and_outdent_act_on_the_line` (`b`'s Indent performed: `b` nested
    under `a`, one report, the caret kept, the keyboard kept; Outdent: back); `undo_and_redo_follow_the_line_s_manager`
    (fresh: both off; `x` typed: Undo on; performed: the words back, Redo on);
    `undo_is_off_after_a_change_of_kind` (`x` typed in `a`: Undo on; ⇧⌘7 pressed: a numbered line, Undo off);
    `hide_keyboard_ends_editing` (`focusedLine == nil`, `barState == nil`);
    `a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once` (on `b`: `barRowReads` n; three keystrokes: n,
    `barRefreshes` +3; caret moved inside `b`: n; caret to `c`: n + 1; back to `b`: n + 2; Tab, `b` nested and the
    page redrawn: n + 3); `an_item_commits_his_composition_first` (`setMarkedText("ni")` in `b`, Indent performed:
    the words commit as typed, then `b` nests; two reports); `the_items_do_nothing_while_the_holder_has_the_keyboard`;
    `there_is_no_bar_on_the_mac_placement` (`.none`: `inputAccessoryView == nil`).
  - `BarUITests` (real touch, 3750; each asserts the awaited state false before its touch):
    `testIndentAndOutdent` (caret in `Slept well`: `Indent` not enabled; caret at the end of `Long walk`: enabled;
    tapped: the server's `Slept well` holds `Long walk` among its children; `Outdent` tapped: `Long walk` top level
    again, after `Slept well`); `testUndoAndRedo` (`s` typed at the end of `Long walk`; the server has `Long walks`;
    `Undo` tapped: the server has `Long walk`; `Redo`: `Long walks`); `testHideKeyboard` (the keyboard up and settled;
    `Hide keyboard` tapped: no keyboard, waited for); `testTheSlashListStandsAboveTheBar` (Return at the end of `Long
    walk`, `/` typed: the panel's frame is inside the window and its `maxY` at least 10 pt above the toolbar's
    `minY`).
  Commit `test(native): the phone's bar: nesting, undo, redo, hide keyboard, the list above it (red)`.
- [ ] **Step 3:** Build it. Run `FormattingBarTests`, `SlashOpenTests`, `DateListOpenTests`, `KeyTests`, all of
  `DaythreadEditorTests` (counts), the Catalyst build, `BarUITests` (each new test shown to bite with its item's action
  made empty, not committed). `docs/design/native-system.md` gains the bar's paragraph under "Views built because the
  system has none" (what it holds, where, its labels). Commit `feat(native): the phone's formatting bar with nesting,
  undo, redo and hide keyboard`.

### Task 8: Aa and `+`

**Files:**
- Modify: `FormattingBar.swift` (Aa's `UIMenu` through `UIDeferredMenuElement.uncached`, `lineStyleMenu(for:)`; `+`);
  `DocumentViewController.swift` (`SlashState` `:603` gains `opener`; `openSlashFromButton(in:)`; `readSlash` `:2203`,
  `showSlashRows` `:2143`, `pickSlash` `:2163` read the opener).
- Test: `LineStyleMenuTests.swift`, `InsertBlockTests.swift`; `native/UITests/BarUITests.swift`.

**Interfaces:**
- Consumes: Task 4's `LineStyle`, `canSetKind`, `SlashOpener`; Task 5's `setLineStyle(_:in:)`; 1f.2's `closeSlash`,
  `closeDateList`, `showSlashRows`, `announce`, `choices`.
- Produces: `SlashState.opener: EditablePage.SlashOpener` (`.typed` from `openSlashIfTyped`); with `.button` the query
  is the words from `trigger` to the caret (no `/` read, Ruling 1), the list closes when the caret is before `trigger`,
  and `pick` passes `opener: .button`. `func openSlashFromButton(in line: LineTextView) -> Bool`.
  `lineStyleMenu(for:)`: eight `UIAction`s titled as the strings table, `state: .on` for `state.style`, `.disabled`
  where `canSetKind` refuses unless it is the checked one (Ruling 4; on a to-do every other item off, D90).

- [ ] **Step 1: The red tests.**
  - `LineStyleMenuTests` (hosted): `aa_lists_the_eight_styles_with_the_line_s_checked` (on a bullet: titles in order,
    `Bullet` `.on`, the others `.off`); `aa_turns_a_line_into_a_heading` (`Heading 2` performed: the line a heading of
    level 2, one report, the keyboard kept); `aa_refuses_a_heading_where_it_cannot_stand` (on a nested bullet and on a
    bullet with a nested line: the three headings `.disabled`, D94); `aa_on_a_to_do_shows_only_to_do`
    (`To-do` `.on`, every other `.disabled`, D90); `the_checked_style_does_nothing` (no report);
    `aa_is_off_on_a_line_with_no_style`.
  - `InsertBlockTests` (hosted): `plus_opens_the_list_with_nothing_typed_and_picks` (at the end of `plain words`:
    `slash?.opener == .button`, the line's words unchanged, nine rows, `9 choices` announced; `Heading 2` picked: a
    heading after the line, the words unchanged, one report); `typing_after_plus_filters_from_the_first_letter` (`h`
    typed: the rows the query `h` lists; picked: the `h` removed); `backspace_past_plus_closes_the_list`;
    `plus_is_off_in_a_to_do_and_over_a_selection` (D98, Ruling 2); `plus_closes_the_date_list_first` (Ruling 3);
    `plus_commits_his_composition_first`.
  - `BarUITests`: `testAaTurnsALineIntoAHeading` (caret at the end of `Long walk`; the server's line a
    `bulletListItem`; `Line style` tapped, `Heading 2` tapped in the menu: the server's line a `heading` of level 2);
    `testPlusOpensTheSlashList` (caret at the end of `Long walk`; no `caretList` panel; `Insert block` tapped: the
    panel shows `Heading 2`, the line's value still `Long walk`; `Heading 2` tapped: the server has an empty heading
    line right after `Long walk`, `Long walk` unchanged).
  Commit `test(native): Aa's menu and the bar's plus (red)`.
- [ ] **Step 2:** Build them. Run the two suites, `SlashOpenTests`, `SlashPickScreenTests`, `SlashKeyTests`,
  `FormattingBarTests`, all `DaythreadEditorTests` (counts), the Catalyst build, `BarUITests` (the two new shown to
  bite). Commit `feat(native): Aa's line styles and the bar's plus`.

### Task 9: iPad's shortcuts bar, VoiceOver, the large-content viewer

**Files:**
- Modify: `FormattingBar.swift` (`func assistantGroups() -> (leading: UIBarButtonItemGroup, trailing:
  UIBarButtonItemGroup)`, its own item instances); `DocumentViewController.swift` (`textViewDidBeginEditing` puts the
  groups in the line's `inputAssistantItem` with `.assistantItem`, Ruling 9).
- Test: `BarAccessTests.swift`.

- [ ] **Step 1: Measure the premises** (probe, not committed): whether a `UIToolbar`'s items expose an accessibility
  element each with the label and `.notEnabled` when off, found by walking the toolbar after layout; whether the toolbar
  shows the large-content viewer by itself at `.accessibilityExtraExtraExtraLarge` (a `UILargeContentViewerInteraction`
  among its or its buttons' interactions). **On no:** the bar adds one `UILargeContentViewerInteraction` to the toolbar
  and each item's `largeContentSizeImage` is its symbol; the label the strings table's.
- [ ] **Step 2: The red tests.** `BarAccessTests`: `the_items_say_their_names` (the elements' labels in order, as the
  strings table); `an_item_that_is_off_says_so` (on `a`, `Indent`'s element carries `.notEnabled`; on `b`, not);
  `at_the_accessibility_sizes_the_bar_shows_the_large_content_viewer` (as Step 1 measured);
  `ipad_gets_the_groups_and_no_accessory` (`.assistantItem`: `inputAccessoryView == nil`; the line's
  `inputAssistantItem` holds the system's groups plus `[Line style, Insert block]` leading and `[Outdent, Indent]`
  trailing; their enabled states as the bar's). Commit `test(native): iPad's shortcuts bar and the bar's accessibility
  (red)`.
- [ ] **Step 3:** Build them. Run `BarAccessTests`, `FormattingBarTests`, all `DaythreadEditorTests` (counts), the
  Catalyst build. Commit `feat(native): iPad's shortcuts bar, and the bar for VoiceOver and the large sizes`.

### Task 10: The cost: M10, the counts, M1 turn about (exempt)

**Files:** `Tests/DaythreadEditorTests/BarCostTests.swift` (on request, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, as
`DateListCostTests`); nothing else.

- **M10, the row facts** (`the_bar_s_row_facts_cost_under_a_millisecond`): the 300-line page, the caret in line 150;
  the median of 100 reads of the row facts (`press` on a copy twice, the style, `+`'s rule); bar 1 ms. Asserts the line
  measured holds line 150's words and `barRowReads` rose by 100.
- **M10, the keystroke's refresh** (`the_bar_s_refresh_costs_under_a_tenth_of_a_millisecond`): the median of 100
  refreshes; bar 0.1 ms (the spec's trigger-check bar, applied to the keystroke's addition). Beside it, in the same
  run, 100 pairs taken turn about: one keystroke into line 150 with `barPlacement = .accessory`, then one with `.none`,
  each pair back to back; the median of the differences printed against the same 0.1 ms. Asserts `barRefreshes` rose
  by one per keystroke with the bar and by none without, and `barRowReads` by none.
- **The toggle**, printed with no bar: the median of 50 toggles of bold over line 150's first word.
- **The counts** asserted again here: Task 7's `a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once`, quoted.
- **M1 turn about** (Global Constraints): main (the commit the branch last merged) in a detached worktree with its
  own derived data (free disk checked first), the head; the three typing tests with a line focused (the bar shown);
  nine pairs over three sittings at least. Per test: the mean of head minus main, its SE, the signs, every median
  beside its bar. **Expected:** within noise; the suspects on a miss are `refreshBar`'s `isEnabled` writes and the
  undo notifications.

- [ ] **Step 1:** The bars shown to bite; M10; the toggle; the turn about. Every number under "Cost, measured, Task 10".
  The main worktree and its derived data removed.
- [ ] **Step 2: Commit** `test(native): the cost of the formatting bar`.

### Task 11: The looks and the record (exempt)

**Files:** `native/UITests/BarUITests.swift` (`testTheBarLooks`, on request, `TEST_RUNNER_DAYTHREAD_BAR_LOOKS=1`),
`tests/evidence/native-phase-1f4/` (screenshots), `docs/plan/native-parity.md` (`:70` text styles set from the keys,
the edit menu and the Mac's menu; `:96` the phone's buttons; `:102` the formatting bar and styles from the keyboard no
longer absent; `:103` undo's bar buttons), `docs/design/native-system.md` (the bar's paragraph checked against what
was built), `docs/design/native-phase-1.md` (§19.7, §19.9, §19.10, §19.11, §19.14: an "As built (1f.4)" note beside
each sentence a Correction or Ruling overrules, naming it; no original sentence rewritten), `native/README.md` (the
parts with `BarUITests`; the parts' times stay `TO FILL` until the controller's run).

**Looks** (iPhone 17, real screen, on 3750, the seed put back; default and `UICTContentSizeCategoryAccessibilityXXXL`
by launch argument; light and dark by `XCUIDevice.shared.appearance`, put back to `.light` in a synchronous teardown):
the bar under a line of `Long walk`; Aa's menu open on it (`Bullet` checked); the `/` list from `+` above the bar.
**Asserts** the seven labels and, in each, that the toolbar's frame is inside the window and above the keyboard, and
the panel 10 pt above the bar. Shown to bite with the bar's accessory made nil (not committed). iPad and the Mac are not
shown (one simulator).

- [ ] **Step 1:** The looks; screenshots under `tests/evidence/native-phase-1f4/` (seeded data only), each described.
- [ ] **Step 2:** The docs. **The whole run is the controller's, once, on the final head (Global Constraints), never
  this builder's;** the README's times wait for it. Commit `docs(native): slice 1f.4 seen on the simulator`.

### Task 12: On his devices

Rulings a person would notice, each his to overrule: Ruling 1 (`+` filters from the first letter); Ruling 2 (`+` off
over a selection, the bar stays); Ruling 4 (Aa's checked style does nothing); Correction 2 and Ruling 12 (⌥⌘Q quote;
no ⌥⌘4 to ⌥⌘6); Ruling 13 (the Mac's Format menu holds only the app's styles); D88 (undo stops at a change of kind or
a toggle; the web's does not).

Hand checks, each one line:
- iPhone: Heading 2 from Aa (§19.12); indent a bullet from the bar (§19.12); `+` then `Quote`; undo and redo; hide
  keyboard; at the largest text size a long press on an item shows the viewer.
- iPad with a hardware keyboard: ⌘B over a word (§19.12); ⇧⌘S, ⌘E; ⌥⌘2, ⇧⌘8, ⇧⌘9, ⌥⌘Q; the shortcuts bar's four
  items, and the floating bar with the keyboard attached.
- Mac: the Format menu on a selection (§19.12); its keys; the context menu's Strike and Code.
- VoiceOver: each item's label; `Indent` read as dimmed on a first line; Aa's menu read with `Bullet` selected.
- The web on the same day: a word bolded, struck and coded in the app shows the same on the web.

## Order and independence

- **Task 1** first on `claude/native-1f4` (editor; `CaretList.swift`, `DocumentViewController.swift`). The simulator:
  the editor suites (about 10 minutes), `swift test`. The draft pull request opened at its `fix`.
- **Task 2** on `claude/native-1f4-web`, beside Task 1 (no file in common, no simulator). Merged before Task 3.
- **Task 3** on `claude/native-1f4` after main (with Task 2) is merged into it. Core only.
- **Task 4** beside Task 1 or Task 3 (Core only; Task 3's files and Task 4's do not meet: `EditablePage+Styles.swift`
  against `EditablePage+Kinds.swift` and `EditablePage.swift`).
- **Task 5** on Tasks 3 and 4. The simulator: the probes (about 30 minutes, the Catalyst run included), the editor
  suites (25), the Catalyst build (10), one `BarUITests` test (10).
- **Task 6** on Task 5 (`FormatMenu.swift`, `AppDelegate.swift`, its test). It may run beside Task 7: no file in
  common.
- **Task 7** on Task 5 (`LineTextView.swift`, `DocumentViewController.swift`). **Task 8** on Task 7 and **Task 9** on
  Task 8: they edit `FormattingBar.swift` and `DocumentViewController.swift`, so never side by side with each other,
  with Task 5, or with Task 1.
- **Task 10** after Task 9: three sittings, nothing else running (about 90 minutes).
- **Task 11** after Task 10 (about 40 minutes of looks); never across 00:00 to 01:00. Then the controller's whole run.
- **Task 12** is his, after the pull request merges.

## Not in 1f.4, one line each

- Comment on the bar, and the bar's unsaved dot (D86, non-goals).
- A style set at an empty caret for the words typed next (D89).
- Text and background colour, and links, from the app.
- A to-do turned into another kind from Aa or a key (B42, D90).
- The web's selection bar on the phone, and selecting across lines.
- BlockNote's ⌥⌘4 to ⌥⌘6 and ⇧⌘6 (Ruling 12).
- `[[` and page references.

## Carried to later slices

From 1f.3b's list (`native-phase-1f3b.md:1199-1223`), those this slice's tasks do not touch, unchanged:
- The keyboard-up case of a row's move from a pill is covered by measurement only.
- `heldForLift` has no sheet check (1f.1's).
- The four per-seed restore helpers (lines, repeats, calendar, chips) fold into one (this slice adds none).
- `testPressingAPillMovesItsLine`'s first "moved" check is weak.
- `a_chip_opens_its_day` checks the heading's value, not the drawn title; `a_tap_while_he_composes_keeps_his_words`
  does not prove the save before the day changes; `sheetComing` is untested.
- Undo of a chip's deletion does not bring the chip back.
- 1f.2's Task 5, 6 and 7 minors as listed there.
- `DraftSuggestionTests.the_slot_he_is_in_stays_and_the_suggestion_follows_it`'s CI flake (Global Constraints).
- 1f.3a's "No action (recorded)" and "Not this slice's" lists stand as written there.
- M4 undetermined on this machine (1f.3b's P29): the check on a device stays on his list.

Taken into this slice: 1f.3b's fix wave item 4, the highlight kept by title across a width crossing (Task 1).

## Cost, measured

### Task 1

### Task 2

### Task 3

### Task 4

### Task 5

- Runs (each alone inside the lock): the two new suites with the four key suites, 38.2 s of tests
  (`✔ Test run with 88 tests in 7 suites passed after 38.211 seconds.`); all of `DaythreadEditorTests` 4 min 31 s
  (19:06:30 to 19:11:01, `passed after 261.726 seconds`); the Catalyst build 6 s (warm); one `BarUITests` run alone
  about 1 min 7 s with its servers, the test itself 17.9 s (`passed (17.907 seconds)`). Nothing of the keystroke path
  changed: `keyCommands` returns ten more commands made once (`styleKeyCommands`, lazy), no reading on a keystroke.

### Task 6

- Runs (each alone inside the lock): `FormatMenuTests` red 16 s (compile error); green 19 s
  (`✔ Test run with 3 tests in 2 suites passed after 4.960 seconds.`); the Catalyst build about 20 s, then 3 s warm
  (`** BUILD SUCCEEDED **`); the probe about 3 s from launch to its own exit; all of `DaythreadEditorTests` 4 min 35 s
  (19:26:35 to 19:31:10, `Test run with 724 tests in 53 suites passed after 264.001 seconds with 1 known
  issue.`: 721 in 52 before, and this task's 3 in one new suite); `swift test` in the editor package
  `✔ Test run with 79 tests in 9 suites passed after 0.069 seconds.` Nothing of the keystroke path changed: the menu is
  built once by the system in `buildMenu`, on the Mac only.

### Task 7

- Runs (each alone inside the lock): `FormattingBarTests` 7.5 s of tests (`✔ Test run with 10 tests in 2 suites passed
  after 7.521 seconds.`); with `SlashOpenTests`, `DateListOpenTests` and `KeyTests`, `✔ Test run with 79 tests in 5
  suites passed after 31.224 seconds.`; all of `DaythreadEditorTests` 5 min 23 s (20:20:13 to 20:25:36, `passed after
  305.357 seconds`); the Catalyst build 19 s; `BarUITests` alone 2 min 59 s with its servers (the five tests 17.3 s to
  30.1 s each, about 1 min 57 s together: part a grows by about 1 min 40 s with this task's four). The keystroke path
  gains one cheap refresh (the focused line's `canUndo`, `canRedo`, its selection's length, a `BarState` compared, no
  item set when nothing changed) and no row read: pinned by `a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once`
  (three keystrokes, `barRowReads` unchanged, `barRefreshes` + 3).

- Fix round 1: all of `DaythreadEditorTests` 5 min 14 s (`passed after 304.577 seconds`); `BarUITests` alone 3 min 13 s
  with its servers (six tests, 16.1 s to 30.5 s each). The redraw now ends with one bar refresh while a line has the
  keyboard: one row read per redraw, none per keystroke (the keystroke test's counts unchanged).

### Task 8

- Runs (each alone inside the lock): the two new suites 7.1 s of tests (`✔ Test run with 13 tests in 3 suites passed
  after 7.052 seconds.`); with `SlashOpenTests`, `SlashPickScreenTests`, `SlashKeyTests`, `FormattingBarTests` and
  `StyleKeyTests`, `✔ Test run with 86 tests in 8 suites passed after 25.146 seconds.`; all of `DaythreadEditorTests`
  5 min 30 s (21:16:42 to 21:22:12, `passed after 319.673 seconds`); the Catalyst build 20 s; `BarUITests` alone 3 min
  54 s with its servers (eight tests, 16.1 s to 30.8 s each; the two new 20.5 s and 19.0 s: part a grows by about 40 s).
  Nothing is read per keystroke for Aa: its eight items and their `canSet` answers are made when the menu opens. The
  keystroke path gains nothing: `show` sets Aa's and `+`'s `isEnabled` only when they change, and the selection
  report's new branch runs only while the words differ from `syncedText` (text marked) and only refreshes when the
  selection turns `+` on or off.

- Fix round 1: the named suites `✔ Test run with 79 tests in 7 suites passed after 20.678 seconds.`; all of
  `DaythreadEditorTests` 5 min 27 s (21:39:43 to 21:45:10, `passed after 318.798 seconds`); the Catalyst build 6 s. A
  keystroke with a list from `+` open now also takes the line's words before `trigger` as a substring and compares it
  with the anchor (the line's length at most); with no list open nothing is added.

### Task 9

- Runs (each alone inside the lock): `BarAccessTests` with `FormattingBarTests`, `LineStyleMenuTests` and
  `InsertBlockTests` `✔ Test run with 35 tests in 5 suites passed after 11.499 seconds.`; all of
  `DaythreadEditorTests` 5 min 31 s (21:49:07 to 21:54:38, `Test run with 760 tests in 57 suites passed after 317.639
  seconds with 1 known issue.`, 751 in 56 before: this task's 9 in one new suite); `swift test` in the editor package
  `✔ Test run with 79 tests in 9 suites passed after 0.061 seconds.`; the Catalyst build 19 s `** BUILD SUCCEEDED **`;
  `BarUITests` `testTheBarFitsTheScreen` `passed (16.058 seconds)` and `testIndentAndOutdent` `passed (32.996
  seconds)` (2 min 20 s with its servers; part a unchanged: no UI test added). The keystroke path gains nothing: the
  refresh is the same, `show` sets iPad's four items only once they are made and only where they change. On the phone
  nothing more is made; on iPad the phone's toolbar and its container are not made at all. UIKit's layout feedback
  loop line (Task 7) in the whole editor run: 352 (334 at Task 7's fix round; the viewer tests put a bar in a window).
- Fix round 1 (each alone inside the lock): the bar's four suites `✔ Test run with 35 tests in 5 suites passed after
  12.191 seconds.`; all of `DaythreadEditorTests` 5 min 30 s (23:25:34 to 23:31:04, `Test run with 760 tests in 57
  suites passed after 318.400 seconds with 1 known issue.`: two viewer tests out, two tests in); `swift test` `✔ Test
  run with 79 tests in 9 suites passed after 0.061 seconds.`; the Catalyst build `** BUILD SUCCEEDED **`;
  `testTheBarFitsTheScreen` `passed (15.859 seconds)` (with the probe, not committed, in the same run). The three
  probe runs at the largest size each about 2 min 20 s with their servers. Feedback-loop lines in the whole editor
  run: 352, the same as before the round. Nothing per keystroke changed; a line asked whether it may begin editing
  places iPad's groups (one comparison on the phone).

### Task 10

`BarCostTests` (on request, `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`; hosted, iPhone 17 on iOS 26.5, `.large`, Debug; the
300-line page, `barPlacement = .accessory`, the caret at the end of line 150). Load averages (`sysctl -n vm.loadavg`)
before and after each run, 2026-12-11. The base first: all of `DaythreadEditorTests` on `4b9bc49e`, `Test run with 768
tests in 57 suites passed after 311.483 seconds with 1 known issue.` (22:02 to 22:08, load 2.33 → 3.47).

**M10, the row facts** (100 refreshes that each read the row facts; bar 1 ms): **met in every run.** **M10, the
keystroke's refresh** (100 refreshes with the row known; bar 0.1 ms): **met in every run.** **M10, a keystroke with the
bar against one without** (100 pairs, `.accessory` then `.none` in every pair, each keystroke `insertText("x")` to the
page laid out; the median of the differences; bar 0.1 ms): **the bar sits at the noise floor.** Fixed-order medians
0.0739, 0.1207, 0.0044, 0.0395, 0.0968; with the order alternating (round 2, below) 0.0217, 0.0631, 0.1363, 0.0880,
−0.1399. Either way one run in five is over it, and the spread (−0.14 to 0.14 ms) is wider than the bar. The
keystroke's span is `insertText("x")` and `layoutIfNeeded`. The typing group's close notification fires in `settle`,
outside the span, and it is what makes the bar's `refreshBar` run through `hearUndo` when the undo state changed. So
the 0.1 ms pair bar leaves out one refresh per typing burst. In the app's 10-line test that is one refresh setting an
item in 250 keystrokes (Part 1 of round 2).

| Run | Load before → after | Row facts (bar 1) | The four reads alone | Refresh (bar 0.1) | Keystroke with / without | With − without, median of pairs (bar 0.1) |
|---|---|---|---|---|---|---|
| 1 | 3.35 8.16 13.01 → 13.85 10.66 13.66 | 0.5968 | 0.5885 | 0.0025 | 5.1402 / 4.9803 | 0.0739 |
| bite | 8.03 9.58 13.09 → 28.02 15.58 15.17 | 0.4465 | 0.2530 | 0.0025 | 4.9328 / 4.8036 | **0.1207** |
| 2 | 50.23 25.91 19.17 → 41.17 27.52 20.14 | 0.5740 | 0.5192 | 0.0011 | 4.4836 / 4.4978 | 0.0044 |
| 3 | 41.17 27.52 20.14 → 38.77 29.14 21.07 | 0.6454 | 0.5400 | 0.0010 | 4.3273 / 4.3608 | 0.0395 |
| 4 | 38.77 29.14 21.07 → 39.98 31.43 22.33 | 0.5773 | 0.5282 | 0.0025 | 4.9596 / 4.8377 | 0.0968 |

The row read is almost all `press` asked twice on a copy of the 300-line page: the four reads alone (the style, two
`canPress`, `+`'s rule, on an `EditablePage` made from the controller's document) take 0.25 to 0.59 ms of the 0.45 to
0.65. The refresh with the row known is 1 to 2.5 µs and sets no item. The keystroke pairs' differences (0.004 to 0.12 ms)
are larger than the refresh itself; what makes up the rest was not measured.

**The counts, asserted in every run:** the 100 timed row-fact refreshes read the row facts 100 times (and the 100
untimed ones between them, which name the line `l151` for one refresh so the next reads again, 100 more); the 100
refreshes with the row known read none; the 200 keystrokes refreshed the bar 100 times with it and 0 without, and read
no row facts. Task 7's counts again on the 300-line page: three keystrokes 0 reads and 3 refreshes, a caret move in the
row 0, another row 1, back 1. Task 7's own test in the same runs: `✔ Test
a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once() passed after 0.219 seconds.` (runs 2 to 4).

**The toggle** (50 toggles of bold over `Line`, each to the page laid out; no bar): 7.76, 8.25, 7.91, 7.94 ms (runs 1
to 4); every toggle changed the line and kept the selection. The toggle runs with `barPlacement = .accessory`, so each
toggle also pays the bar's refresh. Its "(no bar)" means no budget, not no formatting bar.

**The reviews' three counts** (no bar of their own; printed and recorded):

1. *Return reads the row facts twice.* One Return at the end of line 150: **2 reads** (redraw's refresh, then the new
   row's); one Tab: **1** (redraw's; `restructure`'s own refresh finds it). Asserted in every run, and in each of the
   50 timed Returns with the bar (0 without). A Return with the bar against one without, 50 pairs turn about (the
   first dropped), each to the page laid out and joined back untimed by a Backspace: **6.17, 6.35, 6.25, 6.13 ms**
   median of pairs (runs 1 to 4; run 1 with `.accessory` always first, runs 2 to 4 with the order alternating);
   medians with / without 36.97 / 30.80, 35.36 / 29.75, 36.00 / 29.71, 36.79 / 31.10 ms. The two row reads account for
   about 1.2 ms of it (0.6 each, above); the other 5 ms was not measured. Read from the code, the likeliest place is
   the new line taking the keyboard with an input accessory (`place(caretIn:)` makes the new row's text view first
   responder, which installs the accessory again), but that is not proven. **Round 2 corrects this: the 5 ms was the
   harness.** The suite's earlier tests left their windows up. Run alone, or with each window put away, a Return with
   the bar costs 1.2 to 1.7 ms over one without (below).
2. *A keystroke with a list from `+` open* compares the words before the list with its anchor. `h` typed into the open
   list, 100 pairs turn about (order alternating, the first dropped), against the same into a typed `/`'s list. Line
   150 of 8 characters: `+` 4.57 / 4.60 / 4.54 / 4.63 ms, `/` 4.44 / 4.45 / 4.42 / 4.52 ms, median of pairs **0.132,
   0.138, 0.127, 0.132 ms**. Line 150 of 2,008 characters: `+` 10.61 / 10.60 / 10.65 / 10.69, `/` 10.37 / 10.38 /
   10.47 / 10.47, median of pairs **0.216, 0.210, 0.207, 0.215 ms**. So about 0.13 ms is there at 8 characters (not
   the comparison of 8 units) and about 0.08 ms more at 2,000; what the 0.13 is was not measured.
3. *Aa's menu.* 50 builds of `lineStyleMenu(for:)` in line 150: **1.17, 1.14, 1.22, 1.19 ms** median. `canSet` is
   asked seven times per build (the line's own style is checked and not asked), each `canSetKind` on the 300-line
   page. Round 2 counts this with a counting `canSet` closure and asserts it (`[7]` in all five runs). Paid once per
   opening of the menu, never per keystroke.

**Each new bar shown to bite** (one run, not committed; the file put back, `shasum` the same before and after,
`01987cca…`): the three limits turned to 0.001 ms. `✘ Test the_bar_s_row_facts_cost_under_a_millisecond() recorded an
issue at BarCostTests.swift:103:9: Expectation failed: median(runs) < 0.001`; `✘ Test
the_bar_s_refresh_costs_under_a_tenth_of_a_millisecond() recorded an issue at BarCostTests.swift:172:9: Expectation
failed: median(refreshes) < 0.001`; `… at BarCostTests.swift:173:9: Expectation failed: median(pairs) < 0.001`;
`✘ Test run with 2 tests in 2 suites failed after 7.819 seconds with 3 issues.`

**The layout feedback loop line** (`Observation tracking feedback loop detected`): 0 lines in each of the five cost
runs and in every M1 run below.

**M1, turn about** (`TypingFeelTests`, the three typing tests, ms per keystroke to the list laid out; main `7b0027ea`
in a detached worktree in the scratch folder with its own derived data, the head `f5bfb9de` (this task's test on
`4b9bc49e`) with its own; each built once (`build-for-testing`), then `test-without-building` main then head, each
sitting one taking of the lock with nothing else of ours running; the head with a line focused shows the bar, its
default on the phone). Five sittings of three pairs: 15 pairs run, **10 valid**. Five pairs lost a side to the
simulator refusing the launch (`Simulator device failed to launch app.daythread.Daythread.` … `Busy ("Application
failed preflight checks")`, exit 65, no test run). The sides lost were s3-p1 head, s3-p2 main, s4-p1 head, s4-p2 main
and s5-p1 main: three main, two head, so the loss was not one-sided. A 20-second pause before each launch in sitting 5
did not stop it. A pair with a side lost is dropped whole. Every log names only its own tree; no restart.

| Test (bar) | Pairs | Mean head − main | SE | Signs + / − | Miss rule (> 0.1 AND > 2 SE) |
|---|---|---|---|---|---|
| 300 lines, line 150 (10.56) | 10 | +0.020 ms | 0.009 | 8 / 2 | no (0.020 ≤ 0.1) |
| 10 lines, line 5 (4.0065) | 10 | **+0.109 ms** | 0.033 | 10 / 0 | **yes** (0.109 > 0.1 and > 0.066) |
| 300 lines with a chip (none) | 10 | +0.009 ms | 0.041 | 5 / 5 | no |

| Sitting-pair | 300 main / head | 10 main / head | chip main / head | Load before main → after head |
|---|---|---|---|---|
| s1-p1 | 8.199 / 8.180 | 3.599 / 3.713 | 8.516 / 8.401 | 13.41 24.77 21.58 → 7.07 18.23 19.82 |
| s1-p2 | 8.165 / 8.220 | 3.609 / 3.638 | 8.530 / 8.483 | 7.07 18.23 19.82 → 9.79 17.54 19.43 |
| s1-p3 | 8.212 / 8.220 | 3.552 / 3.640 | 8.458 / 8.509 | 9.79 17.54 19.43 → 8.01 16.04 18.61 |
| s2-p1 | 8.129 / 8.123 | 3.557 / 3.614 | 8.565 / 8.367 | 17.61 19.51 19.78 → 8.13 16.42 18.65 |
| s2-p2 | 8.168 / 8.176 | 3.519 / 3.676 | 8.488 / 8.470 | 8.13 16.42 18.65 → 7.42 14.66 17.63 |
| s2-p3 | 8.112 / 8.187 | 3.578 / 3.956 | 8.425 / 8.510 | 7.42 14.66 17.63 → 7.55 13.17 16.40 |
| s3-p3 | 8.154 / 8.156 | 3.557 / 3.689 | 8.465 / 8.500 | 9.77 16.72 17.41 → 7.12 14.32 16.52 |
| s4-p3 | 8.159 / 8.181 | 3.608 / 3.652 | 8.429 / 8.419 | 10.88 21.40 20.26 → 5.77 15.62 18.27 |
| s5-p2 | 8.174 / 8.185 | 3.603 / 3.652 | 8.272 / 8.558 | 6.80 15.81 18.20 → 10.31 16.13 17.87 |
| s5-p3 | 8.094 / 8.135 | 3.589 / 3.634 | 8.438 / 8.455 | 9.40 15.54 17.62 → 7.12 13.33 16.30 |

Per-sitting means (head − main): 300 lines +0.015, +0.026, +0.002, +0.022, +0.026 (mean of the five +0.018, SE
0.005); 10 lines +0.077, +0.197, +0.132, +0.044, +0.047 (mean +0.099, SE 0.029); chip −0.037, −0.044, +0.035, −0.010,
+0.151 (mean +0.019, SE 0.036). The pairs cluster by sitting. The miss stands by the rule, which is applied per pair.

Every median is under its bar (the highest, 3.956 against 4.0065). **The 10-line test meets the plan's miss rule:
+0.109 ms, 3.3 SE, every pair positive.** One pair (s2-p3, +0.378) carries part of it: without it the nine read
+0.079 ms, SE 0.015, all positive, under the rule's 0.1 floor. Not loosened, not rerun to pass. The suspects the
brief names: the refresh measured above sets no item and costs 1 to 2.5 µs, so `refreshBar`'s `isEnabled` writes fit
only if the undo state flips on every keystroke, which was not measured in the app; the undo notifications arrive
when the typing group closes, on the run loop's turn after the keystroke, outside the timed span. Neither is proven.
The hosted pairs above (a keystroke with the bar against one without, 0.004 to 0.12 ms) are of the same size as this
difference, and point at having an accessory at all rather than at the refresh's reads.

The main worktree and both derived-data folders were removed once these were recorded (see Decisions).

**Which file each run used.** Round 1's cost run 1 used `f5bfb9de`'s first version, with Return pairs in fixed order.
Runs 2 to 4 and the bite run used the committed `f5bfb9de`, with Return pairs alternating and keystroke pairs fixed.
Round 2's five runs used `92a50366`: keystroke pairs alternating with the first dropped, the state-changing refresh,
`canSet` counted, and each window put away.

#### Round 2: the cause of the 10-line miss

Round 2 looked for the cause before any cure. Instrumentation and variants were probes, not committed: counters at
each suspect, and a variant switch read from the environment in one build. The app's typing tests ran head against
head, V<n> against V1, the order alternating per pair. The probe was saved as a patch in the scratch folder and the
sources were put back (`git status` clean but the commits). 2026-12-11/12, iPhone 17 on iOS 26.5.

**Part 1, the counts per keystroke** (`.accessory` against `.none`). Hosted: 100 keystrokes on 10 and 300 lines. App:
the three typing tests, 250 keystrokes each, counted inside the span (`insertText`, then `layoutIfNeeded`) and after
it (to the engine's state drawn, which takes in the typing group's close).

| Counted | Hosted, with / without | App 10 lines, inside, with / without | App 10 lines, after, with / without |
|---|---|---|---|
| `inputAccessoryView` getter | 0 / 0 | 0 / 0 | 0.04 / 0.03 |
| `refreshBar` calls | 1 / 1 (returns at the guard without) | 1 / 1 | 0 / 0 |
| `isEnabled` writes, `show` | 0 / 0 | 0 / 0 (1 keystroke of 250 set an item, the first: `canUndo` flips once, not every keystroke) | 0 / 0 |
| `hearUndo` | **1 / 0** | **1 / 0** | 0 / 0 |
| undo notices heard | 0 / 0 | 0 / 0 | ≤ 0.004 / 0 |
| container and toolbar `layoutSubviews` / `setNeedsLayout` | 0 / 0 | 0 / 0 | 0.01 and 0.02 / n.a. |
| accessory `didMoveToWindow` / `willMove(toSuperview:)`, `reloadInputViews` | 0 / 0 | 0 / 0 | 0 / 0 |
| list `layoutSubviews`, `viewDidLayoutSubviews` | 0.08 / 0.08 | 2 / 2 | 0.39 / 0.24 |
| content inset changed (`followKeyboard`) | 0 / 0 | 0 / 0 | 0.01 / 0.01 |

The 300-line tests read the same, except the list's layout after the span (0.46 to 0.54 with, 0.25 to 0.33 without).
Inside the span, only `hearUndo` runs with the bar and not without. It is one identity check of the undo manager,
registering nothing after the first keystroke.

**Part 2, the variants** (app, one build, mean of V<n> − V1 in ms per keystroke; pairs lost to `Busy` launches dropped
whole):

| Variant | Pairs | 10 lines: mean, SE, signs | 300 lines | chip | Per-sitting means, 10 lines |
|---|---|---|---|---|---|
| V0 the head | 8 | **+0.097**, 0.018, 8 / 0 | −0.003, 0.025, 4 / 4 | +0.034, 0.032, 5 / 3 | +0.086, +0.054, +0.135 |
| V2 an empty plain `UIView` accessory, 48 pt, refresh running | 6 | **+0.068**, 0.030, 5 / 1 | +0.005, 0.019, 3 / 3 | −0.001, 0.038, 3 / 3 | +0.057, +0.028, +0.120 |
| V3 `refreshBar` returns at once | 5 | **+0.062**, 0.031, 4 / 1 | +0.028, 0.022, 3 / 2 | −0.036, 0.035, 1 / 4 | +0.056, +0.070 |
| V4 no undo observers | 5 | **+0.055**, 0.016, 5 / 0 | +0.033, 0.029, 4 / 1 | −0.011, 0.031, 3 / 2 | +0.063, +0.049 |

Read as the brief asks: V3 and V4 do not bring V0 down to V1. V2, an accessory with no toolbar, no items and no
refresh of its own, costs about what V0 does (+0.068 against +0.097, inside each other's 2 SE). V5 was not run (Part
1's layout counts show nothing inside the span). The lost sides were v0b-p1 V0, v2a-p2 V2, v2b-p2 V1, v2c-p3 both,
v3b-p3 V1 and v4a-p3 V1. V3 and V4 have five valid pairs each, one short of the six asked.

**Part 3, the Return** (hosted, 50 pairs turn about against V1, 300 lines, median of pairs, ms). Round 1's 6 ms does
not reproduce in a run of its own. The suite's earlier tests left their windows (and keyboards) up, and the next
test ran beside them. The same Return test alone reads 1.45 ms. With each window put away (`92a50366`) it reads 1.63,
1.17, 1.47, 1.56, 1.69 ms over five runs.

| Variant | Median of pairs, reload in the harness | Median of pairs, the placement's own reload awaited | Row reads per Return |
|---|---|---|---|
| V0 | 1.41 | 1.37 | 2 |
| V2 empty accessory | 1.08 | 1.51 | 2 |
| V3 no refresh | 0.58 | 0.96 | 0 |
| V4 no undo observers | 1.26 | 1.89 | 2 |
| V6 row facts read once | 0.97 | 1.24 | 1 |

Per Return, with the bar against without: 3 refreshes in both (3 `hearUndo` and 1 registration with the bar), 2 row
reads against 0, 1 `show`, the same 2 accessory getters and 1 `reloadInputViews`. The division, read across the
variants: about 0.5 to 0.6 ms per row read (V0 − V6, as M10's row facts), so about 1.1 ms for the two. The remaining
0.3 to 0.6 ms is the accessory's own share (V3 with no refresh at all still costs that). The undo observers cost
nothing measurable (V4 ≈ V0).

**Part 4, `+` against a typed `/`** (hosted, 20 keystrokes `h` into each list, with the bar and without). Each runs the
same calls the same number of times: 1 `readSlash`, 1 `isAnchored`, 1 `showSlashRows`, 1 `showCaretList`, 1
placement, 1 `refreshBar`, list layout 1, and no filter difference. Only the first keystroke after the opening
differed by an undo group opened (0.05 per keystroke). Measured apart, `isAnchored` costs 0.14 µs (plus) against
0.10 µs (typed). The five rows' `canPick` costs 431 against 426 µs per 1,000 keystrokes, under 0.01 ms either way.
**The 0.13 ms is not in our counted code.** It grows with the line's length (0.20 to 0.22 ms at 2,008 characters).
One untested likeliness: the `h` after `+` is the first keystroke of a typing run (the `+` opened the list without a
keystroke), while after a typed `/` it is the second. So it would pay UIKit's start of a typing run. Not proven.

**The state-changing refresh** (round 2, in M10's test): 100 refreshes that each turn Insert block, each setting **one
item**. Medians 0.0851, 0.0896, 0.0863, 0.0839, 0.0886 ms, under the 0.1 ms bar in all five but close to it. Setting
one `isEnabled` is most of the cost of the refresh that sets it. The refresh that sets nothing stays at 0.001 to
0.0025 ms.

**The round's five runs of `BarCostTests`** (`92a50366`): `✔ Test run with 6 tests in 2 suites passed after 26.782
seconds.`, `… 27.026 seconds.`, run 3 `✘ Test the_bar_s_refresh_costs_under_a_tenth_of_a_millisecond() recorded an
issue at BarCostTests.swift:215:9: Expectation failed: median(pairs) < 0.1` (0.1363), `… 26.868 seconds.`, `… 26.560
seconds.` Row facts 0.70, 0.70, 0.56, 0.56, 0.58 ms. Toggle 8.99, 8.18, 10.88, 9.70, 7.76 ms. `+` against `/`: 0.126,
0.123, 0.129, 0.120, 0.128 ms (8 characters); 0.212, 0.200, 0.213, 0.195, 0.223 ms (2,008). Aa 1.09 to 1.12 ms. The
feedback-loop line 0 in each.

**The cause, in one sentence:** the system's, shown by V2. Having any input accessory above the keyboard costs about
0.06 to 0.1 ms per keystroke on the 10-line page. A plain empty view costs about what the bar does, and turning off
the bar's refresh (V3) or its undo observers (V4) leaves the cost where it is. **No cure:** the cause is not in our
code, and removing it would mean no bar above the keyboard, which changes the bar's look and behaviour. Accepted as
Ruling P23 (Decisions).

**Part 4 stays unexplained:** the `+` list's 0.13 ms is not in the slice's code. Both lists make the same calls the
same number of times.

#### The Return after Ruling P25's cure

`e0200393`, one run of `BarCostTests` on request, 02:11 to 02:12 (load 31.60 → 28.83): `✔ Test run with 6 tests in 2
suites passed after 26.932 seconds.` A Return at the end of line 150 now reads the row facts **once** (2 before),
asserted in the counts and in each of the 50 timed Returns with the bar.

| | Row reads per Return | Return with / without, medians | With − without, median of pairs |
|---|---|---|---|
| Before (round 2, `92a50366`, five runs) | 2 | 31.53 / 30.55 to 32.32 / 30.83 ms | 1.63, 1.17, 1.47, 1.56, 1.69 ms |
| After (`e0200393`, one run) | 1 | 30.77 / 30.12 ms | **0.54 ms** |

The 0.6 to 1.1 ms saved is about one row read (0.56 ms in the same run's M10 row facts) and the refresh calls held
back. The rest is the accessory's own share, as V3 showed. The same run: row facts 0.5583 ms, the refresh 0.0025 ms,
the refresh setting an item 0.0890 ms, and the keystroke pairs' median −0.0730 ms (printed, not asserted, P24).

### Task 11

### Task 12

### Fix wave

## Decisions made while building

### Task 1

- **Built.** `CaretList.Highlight` (`.first`, `.kept`, `.keptByTitle`) replaces `keepingHighlight: Bool` in
  `CaretList.show`, `showCaretList`, `showSlashRows` and `showDateRows`. `.kept` keeps the highlight while
  `sameWords` holds (unchanged); `.keptByTitle` while the rows' titles are the same, in order; either only while the
  kept row can still be picked. `viewDidLayoutSubviews` passes `.keptByTitle` at a width crossing; `readSlash` and
  `readDateList` pass `queryChanged ? .first : .kept` and `changed ? .first : .kept`. The one test caller,
  `CaretListTests.swift:340` (a redraw that flashes nothing), changed its argument only (`highlight: .kept`).
- **The test.** `the_highlighted_day_stays_across_900_points` in `DateListAccessTests` resizes and waits as
  `at_regular_width_the_rows_carry_their_badge` does (the window's frame and size class set, then `screen.wait` for
  `screen.list.bounds.width`); that test's two `#expect(shown.highlighted == 0)` (one row) are gone.
- **Red** (`DateListAccessTests`, `DateListKeyTests`, `SlashKeyTests`, `CaretListTests` together):
  `✘ Test the_highlighted_day_stays_across_900_points() recorded an issue at DateListAccessTests.swift:245:9:
  Expectation failed: shown.highlighted == 2` (`shown.highlighted → 0`), and again at `:251:9`;
  `✘ Test run with 55 tests in 5 suites failed after 13.731 seconds with 2 issues.` The other three suites passed.
- **Counts.** Before (base `3e5554e3`): `DateListAccessTests` 8, `DateListKeyTests` 8, `SlashKeyTests` 18,
  `CaretListTests` 20 (read from the files). After: 9, 8, 18, 20; `✔ Test run with 55 tests in 5 suites passed after
  12.044 seconds.` `** TEST SUCCEEDED **`. `swift test` in the editor package: `✔ Test run with 79 tests in 9 suites
  passed after 0.063 seconds.`

### Task 2

- **Step 1's premise holds: `toggleStyles` runs headless.** `BlockNoteEditor.create({ schema })` in node (no DOM, no
  `document` global), `replaceBlocks` with one paragraph, `_tiptapEditor.commands.setTextSelection({ from: 3, to: 8 })`
  and `toggleStyles({ bold: true })` gave `plain` bold and ` words` plain. All 22 cases are made by the script itself.
- **Every case's output is what its name and the brief promise; nothing differed.** The section asserts per case only
  whether `after` is `null` (as the brief asks); the table below is the real output, read from the generated file.
- **The stand-in tokens' render throws** (`styles/toggle: a stand-in token is never drawn`): nothing headless draws them.
- **A case's `content` is held to be exactly what BlockNote writes back for it** (an `expect` before the toggle), so a
  case cannot quietly start from words BlockNote rewrites. Two cases are exempt: `bold-part-of-plain-words` (its
  content is a string) and `bold-on-unjoined-runs` (`ab` and `cd` stored apart on purpose; BlockNote reads them joined).
  This is why the page link is given with all five props of its schema (`newTitle`, `lineId`, `taskId` `""`).
- **`after` is `null` when `editor.document` is the same JSON before and after** (block ids included, which do not
  change); else it is `editor.document[0].content`.

In short: `B` bold, `I` italic, `U` underline, `S` strike, `C` code, `red` textColor red; `@` the date chip
(`e1`, 2026-11-27), `[[p]]` the page link, `link(…)` a link to `https://example.com`. Ranges are `[start, end)`.

| Name | Content | Range | Style | `after` |
|---|---|---|---|---|
| `bold-part-of-plain-words` | `"plain words"` (a string) | 0..<5 | bold | B`plain`, ` words` |
| `bold-off-a-bold-run` | B`bold`, ` words` | 0..<4 | bold | `bold words` (joined) |
| `bold-over-half-bold` | B`ab`, `cd` | 0..<4 | bold | B`abcd` |
| `bold-over-bold-plain-italic` | B`ab`, `cd`, I`ef` | 0..<6 | bold | B`abcd`, BI`ef` |
| `bold-over-italic-and-plain` | I`ab`, `cd` | 0..<4 | bold | BI`ab`, B`cd` |
| `bold-over-bold-and-italic` | B`ab`, I`cd` | 0..<4 | bold | B`ab`, BI`cd` |
| `bold-off-bold-beside-code` | B`a`, C`b` | 0..<2 | bold | `a`, C`b` (code counted as covered) |
| `bold-skips-code` | C`a`, `b` | 0..<2 | bold | C`a`, B`b` |
| `code-clears-other-styles` | S+red`ab`, `cd` | 0..<4 | code | C`abcd` |
| `code-off` | C`abcd` | 0..<4 | code | `abcd` |
| `code-over-code-and-bold` | C`ab`, B`cd` | 0..<4 | code | C`abcd` |
| `code-drops-a-link` | `go `, link(`site`) | 0..<7 | code | C`go site` (no link) |
| `strike-inside-a-link` | link(`site`) | 1..<3 | strike | link(`s`, S`it`, `e`) |
| `italic-over-words-a-chip-and-a-link` | `see `, @, ` and `, link(`site`) | 0..<14 | italic | I`see `, @, I` and `, link(I`site`) |
| `bold-over-a-chip-alone` | `a `, @, ` b` | 2..<3 | bold | null |
| `bold-off-bold-beside-a-chip` | B`ab`, @ | 0..<3 | bold | `ab`, @ |
| `italic-keeps-a-colour` | red`ab` | 0..<2 | italic | `{"italic":true,"textColor":"red"}` `ab` |
| `underline-orders-the-styles` | BI`ab` | 0..<2 | underline | `{"bold":true,"italic":true,"underline":true}` `ab` |
| `bold-on-unjoined-runs` | `ab`, `cd` (apart) | 2..<4 | bold | `ab`, B`cd` |
| `empty-range` | `plain words` | 2..<2 | bold | null |
| `bold-over-an-emoji` | `a😀b` | 1..<3 | bold | `a`, B`😀`, `b` |
| `italic-over-a-page-link` | `see `, [[p]], ` now` | 0..<9 | italic | I`see `, [[p]], I` now` |

### Task 3

- **The port, as built.** The words are flattened to pieces (a text run with its styles in the schema's order, or a
  token; each with the link it sits in), cut at the range's two ends (clamped, then widened to whole characters by
  `InlineContent.wholeCharacters`, now internal). Over the selected text pieces: on when some carry the style and
  those plus the ones carrying code (for any style but code) cover all of them (`isMarkActive`); no selected text
  is no change (Ruling 5); tokens count toward nothing (Ruling 7). On: the key is removed. Off: `addToSet`'s rule per
  piece: a piece already carrying the style is untouched; code replaces every style with `{"code":true}` and drops
  the link; a code piece takes no other style. No piece changed: false, the words untouched (Ruling 5). Else the
  whole line is written as Ruling 6 says: consecutive pieces of one link (equal fields besides `content`) gathered in
  it with its own object kept, equal text neighbours joined, each run `{"type","text","styles"}`, empty runs dropped.
- **All 22 cases pass with no case-specific rule.** `bold-on-unjoined-runs` comes out `ab`, B`cd` because the two
  runs now differ; untouched equal neighbours elsewhere in a changed line are joined (Ruling 6).
- **How the tests compare JSON.** `JSONValue`'s `==` is already sensitive to key order (`JSONObject` compares its
  `keys` array), and the case test also compares the bytes `JSON.write` gives; `StyleToggleTests` compares
  `JSON.write` bytes (or, on a page, the block's written bytes and `document`). Shown to bite, not committed: the
  schema order with `italic` before `bold` failed 4 cases (`underline-orders-the-styles` among them) on both
  comparisons.
- **The red's page tests called a mutating toggle inside `#expect`**, which does not compile even once the API
  exists; the `feat` moved each call into a constant first (the CI-safe form). Two tests added beyond the brief:
  `a_range_that_begins_after_a_chip` and `a_range_that_begins_after_an_emoji`.
- **Counts:** the Core 654 tests in 88 suites at the base (59352f45), 662 in 91 after.

### Task 4

- **One rule for a kind change.** `setKind`'s refusals were all pure guards before its write, so they moved whole into
  `canSetKind(_:of:)` and `setKind` now opens with `guard canSetKind(kind, of: block)`; nothing of the rule is written
  twice. `LineStyleTests.can_set_kind_answers_as_set_kind_does` asks the eight styles' kinds, `.divider` and
  `.heading(level: 4)` of a paragraph with a nested bullet, the nested bullet, a heading with a nested line, a to-do, a
  lone paragraph and an unknown id.
- **`canPress(_:at:)`** is `press` on a copy (`var copy = self`), so it cannot drift from `press`.
- **`lineStyle(of:)`** reads only lines that hold a caret (`editablePath`), so a divider, a block the app does not draw
  and an unknown id are nil; a heading's level is clamped to 1...3, a missing level reading 1 (the web's `|| 1`).
  `checkListItem`, which the web's `styleOf` reads as To-do, holds no caret in the app, so it is nil here.
- **The opener.** `SlashOpener` is nested in `EditablePage` (`EditablePage.SlashOpener`); `canPick` and `pick` take
  `opener:` defaulting to `.typed`, so 1f.2's callers in `DocumentViewController` compile unchanged. With `.button`
  the range need only lie inside the words (it may be empty, and need not start at a `/`); `.typed` keeps the old rule
  (non-empty, starting at a `/`). `ButtonPickTests` adds two cases beyond the brief: a pick from `+` on an empty line
  turns the line, and a range outside the words is refused.
- **The guard `CanPressTests.nesting_reads_no_offset`** was named as a guard in the red commit's message (the red did
  not compile, as `canPress` did not exist; it was green with the `feat`). Its bite: `indent(at:)`'s first guard made
  `guard let path = editablePath(of: caret.block), caret.offset == 0 else { return nil }` (not committed, put back,
  `git diff` clean) failed it with 11 issues, the first
  `✘ Test nesting_reads_no_offset() recorded an issue at CanPressTests.swift:48:11: Expectation failed: page.canPress(key, at: Caret(block: block, offset: offset)) == atStart`
  with `↳ b1 .tab 1` (offsets 1 to 5 of `b1` and 1 to 6 of `b2`).
- **Counts.** The Core before: `Test run with 643 tests in 85 suites passed`; after: `Test run with 654 tests in 88
  suites passed`. `SetKindTests` 8, `SlashPickTests` 18, `NestingTests` 7 before and after, unchanged; the new
  `LineStyleTests` 3, `CanPressTests` 2, `ButtonPickTests` 6.

### Task 5

- **Step 1, measured before anything was built** (probes not committed; `git diff` clean after each).
  - **(a) Catalyst's default menus** (`AppDelegate.buildMenu(with:)` walking `builder.menu(for: .root)`, built for
    Catalyst, run once as the brief says with `-DaythreadStoreName probe-03883050-CCCB-4534-A214-4CC12B64F66A`; it
    exited by itself inside `buildMenu` within 1 s; its three store files `probe-03883050-….store`, `-shm`, `-wal` were
    then removed by their full paths, nothing else touched). The printed lines for the keys asked about:
    `PROBE-KEY /com.apple.menu.root/Format/Font/com.apple.menu.text-style | "Bold" | cmd+b [U+0062] | toggleBoldface:`,
    `… | "Italic" | cmd+i [U+0069] | toggleItalics:`, `… | "Underline" | cmd+u [U+0075] | toggleUnderline:`;
    `PROBE-KEY /com.apple.menu.root/File/com.apple.menu.document | "Duplicate" | shift+cmd+S [U+0053] | duplicate:`;
    `PROBE-KEY /com.apple.menu.root/Edit/com.apple.menu.dynamic.…/Find | "Use Selection for Find" | cmd+e [U+0065] |
    useSelectionForFind:`. No line holds ⌥⌘0 to ⌥⌘3, ⇧⌘7 to ⇧⌘9 or ⌥⌘Q (the only `q` is
    `"Quit Daythread" | cmd+q | terminate:`; every `opt+cmd` key is `h`, `f`, `c`, `v` or `opt+shift+cmd+v`). So:
    ⌘B, ⌘I, ⌘U the expected yes (the system's actions; the Mac keeps them); ⇧⌘S **bound** (Duplicate): strike has no
    key on the Mac; ⌘E bound (Use Selection for Find), no key on the Mac either way (D99); the eight block keys
    **free**: the Mac's items carry them (Task 6). `StyleKeys` holds exactly this (`keptOnMac`). Hand check left: AppKit
    may add "Quit and Keep Windows" (⌥⌘Q) as Quit's alternate outside `UIMenuBuilder`'s tree, which this probe cannot
    see.
  - **(b) ⌘B reaches the overridden `toggleBoldface(_:)` on the phone: yes.** The probe override inserted `[CB]`,
    `canPerformAction` answered true for B/I/U over a selection (`allowsEditingTextAttributes` false); a double tap on
    `walk`, then `typeKey("b", modifierFlags: .command)`: `PROBE start value=Long walk`, then
    `PROBE after cmd-B value=Long [CB]`. The line binds no key of its own for B/I/U.
  - **(c) The system's B/I/U come into the edit menu: yes.** `suggestedActions` over the double-tapped `walk`
    (`PROBE-MENU range {5, 4}`) holds, after the `standard-edit`, `replace` and `open` groups,
    `menu title="Format" id=com.apple.menu.format inline=false` with `menu title="Text Style"
    id=com.apple.menu.text-style inline=true` (`command title="Bold" action=toggleBoldface:`, `"Italic"
    toggleItalics:`, `"Underline" toggleUnderline:`), `Writing Direction` and `"More…" _showTextFormattingOptions:`;
    then `lookup`, `learn`, `Speech`, `share`. The first page of the menu on screen read `["Cut", "Copy", "Replace…",
    "AutoFill"]`. So Strike and Code go into the group that holds Bold, after Underline.
  - **(d) ⇧⌘7 and ⌥⌘1 reach key commands of input `"7"` with `[.shift, .command]` and `"1"` with
    `[.alternate, .command]`: yes.** `PROBE after shift-cmd-7 value=Long [CB][S7]`,
    `PROBE after opt-cmd-1 value=Long [CB][S7][A1]`. No second input is added.
  - **(e) Two lines' `undoManager` are not the same object.** `PROBE-E focused first: first=_UITextUndoManager
    -1596074887623322068 second=_UITextUndoManager -5005364118994107736 window=NSUndoManager -4522168829067104481
    same=false`, and the same after the second line took the keyboard: each line has its own. The bar reads the
    focused line's (Ruling 10).
- **Built.** `LineTextView` overrides `toggleBoldface(_:)`, `toggleItalics(_:)`, `toggleUnderline(_:)` and adds
  `@objc toggleStrike(_:)`, `toggleCode(_:)`, `setLineStyle(_ sender: UICommand)` (the style from the command's
  `propertyList`, a `LineStyle.rawValue`) and `validate(_:)` (`.on` for the line's own style). `canPerformAction`: the
  five toggles when `isEditable`, nothing marked and a non-empty selection; `setLineStyle` when editable, nothing
  marked and the delegate's `canSet`. Off Catalyst the line binds ⇧⌘S, ⌘E and the eight block keys (each
  `wantsPriorityOverSystemBehavior`, no title), made once (`styleKeyCommands`). The actions themselves do not refuse a
  composition: the screen commits it first, so a Mac item reached while he composes commits then acts
  (`a_block_key_while_he_composes_commits_first`).
- **The screen.** `toggle(_:in:)` and `setLineStyle(_:in:)` share `readyForChange` (commit, `applyPendingReplacement`
  held, `absorb`, as `pickSlash` does). The toggle draws the line in place through `drawWordsInPlace`, the part of
  `drawMadeChip` it shares (the row learns its words, `redrawLine`, the height), keeps the selection exactly, sets the
  typing attributes, empties the line's undo, reports once. The kind goes through `setKind` and `restructure` with the
  selection kept. `canSetLineStyle` is `lineStyle(of:) == style || canSetKind(style.kind, of:)` (Ruling 4: the line's
  own style is taken and does nothing; on a to-do only ⇧⌘9 is taken).
- **The edit menu's items are `UIAction`s, not `UICommand`s.** A `UICommand` performed with
  `performWithSender(nil, target: nil)` in the hosted test changed nothing (measured: the first run of
  `the_edit_menu_gains_strike_and_code_over_a_selection` failed at `EditMenuTests.swift:86` and `:91`, the line still
  `plain words`); each `UIAction` calls the line's own action (`line.perform(StyleKeys.action(style))`), so the menu,
  the keys and the Mac's items still call one set of actions (Ruling 15). Where no menu holds the system's Bold, the
  five go in one inline group at the menu's end (`without_the_system_s_styles_the_five_go_at_the_end`).
- **`StyleKeys` is public** (`StyleKey`'s `input`, `modifiers`, `keptOnMac`; `key(_:)` for each `InlineStyle` and
  `LineStyle`; `action(_:)`; `setLineStyle`), so Task 6 builds the Format menu from it in the app's `AppDelegate`.
- **Tests beyond the brief:** `command_e_codes_the_selection`, `italic_and_underline_through_the_system_s_actions`,
  `the_block_keys_are_the_line_s`, `a_block_key_while_he_composes_commits_first`, `the_line_s_own_style_is_checked`,
  `the_keys_each_style_has` (`StyleKeyTests`, 14 tests); `without_the_system_s_styles_the_five_go_at_the_end`
  (`EditMenuTests`, 3). `a_block_key_keeps_the_page_s_rules` also presses ⌥⌘1 on a heading of level 1 (Ruling 4).
  `InputMethodTests`' `RefusesOneResign` passes the four new delegate methods on.
- **Red.** The editor's tests did not compile (first errors: `InputMethodTests.swift:788:82: error: no exact matches in
  call to instance method 'lineTextView'`, `:793:73: error: value of type 'any LineTextViewDelegate' has no member
  'lineTextViewStyle'`). `BarUITests.testCommandBMakesTheSelectionBold` failed:
  `Launch.swift:578: error: … failed: caught error: "the server does not hold walk bold on the server after 10.0 s"`.
- **Green.** `StyleKeyTests`, `EditMenuTests`, `KeyTests`, `InputMethodTests`, `SlashKeyTests`, `DateListKeyTests`:
  `✔ Test run with 88 tests in 7 suites passed after 38.211 seconds.` All of `DaythreadEditorTests`:
  `Test run with 721 tests in 52 suites passed after 261.726 seconds with 1 known issue.` (before this slice 703 in 50;
  Task 1's one, and this task's 17 in two new suites). `swift test` in the editor package:
  `✔ Test run with 79 tests in 9 suites passed after 0.061 seconds.` The Catalyst build: `** BUILD SUCCEEDED **`.
  `BarUITests/testCommandBMakesTheSelectionBold`: `passed (17.907 seconds)` (a first run was discarded: `The test
  runner crashed before establishing connection`, before any test began).
- **The bite** (the override made `override func toggleBoldface(_ sender: Any?) {}`, not committed, put back):
  `failed: caught error: "the server does not hold walk bold on the server after 10.0 s"`.
- **Fix round 1.**
  - *A key naming the line's clamped style changed it.* A heading of level 5 under ⌥⌘3, or one with no level under
    ⌥⌘1, became level 3 or 1 with a report: `lineStyle(of:)` clamps, `setKind` compares the exact level. Red:
    `a_block_key_keeps_the_page_s_rules` gained both lines and failed at `StyleKeyTests.swift:237:9: Expectation
    failed: screen.controller.document?.utf8.elementsEqual(before.utf8) == true` and `:238:9: … reports == 0`. Fix:
    `setLineStyle(_:in:)` refuses when `page.lineStyle(of:) == style`, before `setKind`.
  - *What the edit menu's Format shows on the phone* (a probe UI test, not committed: the double tap on `walk`, then
    the menu's `Forward`, then `Format`). The first page: `PROBE top menuItems: ["Cut", "Copy", "Replace…",
    "AutoFill"]`. After `Forward` the list's buttons, in order: `Cut`, `Copy`, `Replace…`, `AutoFill`, `Format`,
    `Look Up`, `Translate`, `Search Web`, `Share…` (its scroll bar read `Vertical scroll bar, 2 pages`). After
    `Format`: `Format`, then `Bold`, `Italic`, `Underline`, `Strike`, `Code` (`Vertical scroll bar, 1 page`). Neither
    `Writing Direction`'s items nor `More…` show (the text view's `canPerformAction` refuses them with
    `allowsEditingTextAttributes` false): nothing changed.
  - *A block key with the `/` list open* is pinned by `a_block_key_with_the_slash_list_open` (green at once): `/he` in
    an empty paragraph, ⌥⌘2: the line a heading of level 2 holding `/he`, the caret at 3, one report, the list still
    open on the same rows (`Heading 2`, `Heading 1`, `Heading 3`, each pickable). Nothing there breaks the plan's rules.
  - *The UI test's double tap* now asserts the edit menu offers `Cut` (offered only over a selection) before the key.
  - Runs: `StyleKeyTests`, `EditMenuTests`, `SlashKeyTests`, `KeyTests`: `✔ Test run with 53 tests in 5 suites passed
    after 19.759 seconds.`; all of `DaythreadEditorTests`: `Test run with 722 tests in 52 suites passed after 263.007
    seconds with 1 known issue.`; the Catalyst build `** BUILD SUCCEEDED **`; `BarUITests`: `passed (18.652 seconds)`.

### Task 6

- **Built.** `FormatMenu` (`DaythreadEditor/FormatMenu.swift`): `groups()` gives two inline `UIMenu`s
  (`app.daythread.format.line-styles`, `app.daythread.format.text-styles`), the eight line styles (action
  `StyleKeys.setLineStyle`, `propertyList` the style's `rawValue`) then the five text styles (action
  `StyleKeys.action(_:)`: Bold, Italic, Underline the system's `toggleBoldface:`, `toggleItalics:`,
  `toggleUnderline:`). Each item is a `UIKeyCommand` with `StyleKeys`' key where `keptOnMac`, else a plain
  `UICommand`: Strike and Code carry no key on the Mac, the other eleven do. `build(into:)` is
  `builder.replaceChildren(ofMenu: .format) { _ in groups() }`. `AppDelegate.buildMenu(with:)` calls super, then, on
  Catalyst only and for `builder.system == .main` only, `FormatMenu.build(into:)`. The check of the line's own style
  is the line's `validate(_:)` (Task 5); nothing of `LineTextView`, `StyleKeys` or `DocumentViewController` changed.
- **The item in the hosted test.** `UIApplication.shared.sendAction(_:to:from:for:)` delivers nothing in the hosted
  package test (measured: `false` with a nil target, the first green run failing at `FormatMenuTests.swift:77`
  `Expectation failed: sent`; `false` again with the line as the target, `:79`), as Task 5 found for a `UICommand`'s
  `performWithSender`. So `a_line_style_item_sets_the_kind` asks the focused line's `target(forAction:withSender:)`
  for the item's action with the item as sender (the responder chain's own question, through `canPerformAction`),
  expects the line, and performs the item's action on it with the item as sender. Changed in the `feat` commit, after
  the red.
- **Red.** `FormatMenuTests.swift:15:21: error: cannot find 'FormatMenu' in scope`, `** TEST FAILED **`.
- **The probe (Step 2), run once, not committed** (`git checkout` of `AppDelegate.swift` after, `git status` clean):
  the feat's `buildMenu` printing the Format menu's tree after `FormatMenu.build`, then a one-shot block on the main
  queue two seconds after launch walking AppKit's main menu by key-value coding (`NSClassFromString("NSApplication")`,
  `sharedApplication`, `mainMenu`, `itemArray`, `title`, `keyEquivalent`, `keyEquivalentModifierMask`, `alternate`,
  `action` through its getter, `submenu`; no AppKit import), then `exit(0)` (a five-second backstop on another queue
  never fired). Launched directly with `-DaythreadServerURL http://127.0.0.1:9 -DaythreadStoreName
  probe-1F8EFC6F-EB8B-4CC8-83CF-D85994453776`; it exited by itself, status 0, about 3 s after launch. Its three store
  files (`~/Library/Application Support/Daythread/probe-1F8EFC6F-EB8B-4CC8-83CF-D85994453776.store`, `-shm`, `-wal`)
  and the `default.profraw` it wrote into the worktree were then removed by their full paths; nothing else touched.
  - **The UIKit tree:** the root's children `["Daythread", "File", "Edit", "Format", "View", "Window", "Help"]`;
    `Format` (`com.apple.menu.format`) holds exactly the two inline groups, no `Font` or `Text` submenu:
    `key "Body" input=0 mods=1572864 action=setLineStyle: plist=body`, `"Heading 1" input=1`, `"Heading 2" input=2`,
    `"Heading 3" input=3` (each `mods=1572864`, ⌥⌘), `"Bullet" input=8 mods=1179648` (⇧⌘), `"Numbered" input=7`,
    `"To-do" input=9` (⇧⌘), `"Quote" input=q mods=1572864`; then `key "Bold" input=b mods=1048576
    action=toggleBoldface:`, `"Italic" input=i … toggleItalics:`, `"Underline" input=u … toggleUnderline:`,
    `command "Strike" action=toggleStrike:`, `command "Code" action=toggleCode:`.
  - **AppKit's main menu** (`UINSHostMenu`), every item with a key equivalent, as printed (modifiers decoded for ⌃⌥⇧⌘ only; an
    empty `mods=` is the Globe key's bit, not decoded):
    ```
    /Daythread/Hide Daythread | key="h" [U+0068] mods=cmd alternate=false action=hide:
    /Daythread/Hide Others | key="h" [U+0068] mods=opt+cmd alternate=false action=hideOtherApplications:
    /Daythread/Quit Daythread | key="q" [U+0071] mods=cmd alternate=false action=terminate:
    /File/Close | key="w" [U+0077] mods=cmd alternate=false action=performClose:
    /File/Close All | key="w" [U+0077] mods=opt+cmd alternate=true action=closeAll:
    /File/Duplicate | key="s" [U+0073] mods=shift+cmd alternate=false action=duplicate:
    /Edit/Undo | key="z" [U+007A] mods=cmd alternate=false action=undo:
    /Edit/Redo | key="z" [U+007A] mods=shift+cmd alternate=false action=redo:
    /Edit/Cut | key="x" [U+0078] mods=cmd alternate=false action=cut:
    /Edit/Copy | key="c" [U+0063] mods=cmd alternate=false action=copy:
    /Edit/Paste | key="v" [U+0076] mods=cmd alternate=false action=paste:
    /Edit/Paste and Match Style | key="v" [U+0076] mods=opt+shift+cmd alternate=false action=pasteAndMatchStyle:
    /Edit/Select All | key="a" [U+0061] mods=cmd alternate=false action=selectAll:
    /Edit/Find/Find… | key="f" [U+0066] mods=cmd alternate=false action=find:
    /Edit/Find/Find & Replace | key="f" [U+0066] mods=opt+cmd alternate=false action=findAndReplace:
    /Edit/Find/Find Next | key="g" [U+0067] mods=cmd alternate=false action=findNext:
    /Edit/Find/Find Previous | key="g" [U+0067] mods=shift+cmd alternate=false action=findPrevious:
    /Edit/Find/Use Selection for Find | key="e" [U+0065] mods=cmd alternate=false action=useSelectionForFind:
    /Edit/Spelling and Grammar/Show Spelling and Grammar | key=":" [U+003A] mods=cmd alternate=false action=showGuessPanel:
    /Edit/Spelling and Grammar/Check Document Now | key=";" [U+003B] mods=cmd alternate=false action=checkSpelling:
    /Edit/Emoji & Symbols | key=" " [U+0020] mods=cmd alternate=false action=orderFrontCharacterPalette:
    /Edit/Emoji & Symbols | key=" " [U+0020] mods=ctrl+cmd alternate=false action=orderFrontCharacterPalette:
    /Edit/Emoji & Symbols | key="e" [U+0065] mods= alternate=false action=orderFrontCharacterPalette:
    /Format/Body | key="0" [U+0030] mods=opt+cmd alternate=false action=setLineStyle:
    /Format/Heading 1 | key="1" [U+0031] mods=opt+cmd alternate=false action=setLineStyle:
    /Format/Heading 2 | key="2" [U+0032] mods=opt+cmd alternate=false action=setLineStyle:
    /Format/Heading 3 | key="3" [U+0033] mods=opt+cmd alternate=false action=setLineStyle:
    /Format/Bullet | key="8" [U+0038] mods=shift+cmd alternate=false action=setLineStyle:
    /Format/Numbered | key="7" [U+0037] mods=shift+cmd alternate=false action=setLineStyle:
    /Format/To-do | key="9" [U+0039] mods=shift+cmd alternate=false action=setLineStyle:
    /Format/Quote | key="q" [U+0071] mods=opt+cmd alternate=false action=setLineStyle:
    /Format/Bold | key="b" [U+0062] mods=cmd alternate=false action=toggleBoldface:
    /Format/Italic | key="i" [U+0069] mods=cmd alternate=false action=toggleItalics:
    /Format/Underline | key="u" [U+0075] mods=cmd alternate=false action=toggleUnderline:
    /View/Show Sidebar | key="s" [U+0073] mods=ctrl+cmd alternate=false action=toggleSidebar:
    /View/Enter Full Screen | key="f" [U+0066] mods= alternate=false action=toggleFullScreen:
    /View/Enter Full Screen | key="f" [U+0066] mods=ctrl+cmd alternate=false action=toggleFullScreen:
    /Window/Minimize | key="m" [U+006D] mods=cmd alternate=false action=performMiniaturize:
    /Help/Daythread Help | key="?" [U+003F] mods=cmd alternate=false action=showHelp:
    ```
    **⌥⌘Q on the Mac: free.** The only items on `q` are Quit (⌘Q, `terminate:`) and the menu's own Quote
    (⌥⌘Q); no alternate is on `q`. No other item holds ⌥⌘0 to ⌥⌘3 or ⇧⌘7 to ⇧⌘9, and none of the Format items' keys is
    bound twice. Left for the hand checks: the menu was read two seconds after launch with no window closed and no
    modifier held; AppKit could still add an item later (for example on the menu's opening), which this probe cannot
    see.

### Task 7

- **Step 1, measured before anything was built** (probes not committed; `git status` clean after: a `UIToolbar` subclass
  given as every line's `inputAccessoryView`, logging `didMoveToWindow`, its seven items labelled as the strings table
  says; a hosted probe suite and one probe UI test).
  - **(a) Yes.** Caret at the end of `Long walk` on the lines seed: `PROBE-A indent exists=true toolbars=1`;
    `PROBE-A toolbar frame=(0.0, 518.0, 402.0, 48.0) keyboard frame=(0.0, 583.0, 402.0, 233.0) window=(0.0, 0.0,
    402.0, 874.0)`: the system sizes the bar 48 pt tall at the screen's width (402), whatever frame it is given, and
    `app.keyboards`' frame does not include it. Its seven buttons read `Line style`, `Insert block`, `Outdent`,
    `Indent`, `Undo`, `Redo`, `Hide keyboard`, each 38 pt tall at y 523.
  - **(b) Yes: `keyboardLayoutGuide`'s top is the bar's top.** Hosted, the system's keyboard: `PROBE-B system
    keyboard: guide minY=535.0 height=309.0; bar in window=true minY=535.0 height=48.0 width=402.0` (screen
    coordinates; the same before and after a Tab and a change of kind). So the caret list's `keyboardTop` is
    unchanged; `testTheSlashListStandsAboveTheBar` pins it. (With a 300-pt `inputView` standing for the keyboard, the
    first probe test of the process, the bar never reached a window in 3 s: `bar in window=false`, the guide at the
    input view's top, 574.)
  - **(c) Yes: the bar stays through a restructure.** Tab on `b` (no hold: the row is reconfigured):
    `PROBE-C tab: moves during=[] after=[] focused=b bar in window=true dropped=0`. ⇧⌘9 on the heading `h` (text
    cell to to-do cell, so `draw` reloads the row and `holdKeyboard` gives the holder the line's accessory, the same
    toolbar): `PROBE-C todo: moves during=[] after=[] focused=h bar in window=true dropped=0
    types=["task", "bulletListItem", "task"]`. The toolbar never left its window and the keyboard never went down,
    so `takeKeyboard`'s existing copy of `inputAccessoryView` is the branch taken; nothing new for the holder.
- **Built.** `FormattingBar` (`FormattingBar.swift`) holds `BarState`, `BarPlacement` and the toolbar: seven
  `UIBarButtonItem(primaryAction:)`, each a `UIAction` titled with the label and the symbol of the strings table and
  `accessibilityLabel` the label, three flexible spaces (D86's order). `show` sets each item's `isEnabled` only when it
  changes; Aa and `+` are made off and stay off (Task 8); `lineStyleMenu(for:)` returns an empty menu. The items are
  internal `let`s (`lineStyleItem` … `hideKeyboardItem`) for the tests. `LineTextView.inputAccessoryView` is asked of
  the delegate (`lineTextViewAccessory`); the controller answers the toolbar for `.accessory`, else nil.
  `barPlacement` is set in `viewDidLoad` from `UIDevice.current.userInterfaceIdiom` (`.phone` accessory, `.pad`
  assistant groups, anything else and every Catalyst build none); a change reloads the focused line's input views.
- **The refresh.** `refreshBar(for:)` runs for a line with the keyboard: from `lineTextDidChange`, from
  `lineSelectionDidChange` only while `line.text == line.syncedText` (a typed change reports its selection before its
  words are read, and its own report refreshes: one refresh a keystroke), after each place this code empties a line's
  undo (`restructure`, `drawMadeChip`, `toggle`, `flatten`, `forgetLinesUndo`), and from the focused line's undo
  manager's `DidUndoChange`, `DidRedoChange` and `DidCloseUndoGroup` (only when its `canUndo` or `canRedo` differs from
  what the bar shows). The row facts (`BarRowFacts`: style, `canPress(.shiftTab)`, `canPress(.tab)`) are read when the
  row differs from the one read last, or after `redraw` cleared them. `canInsert` is style not nil, not To-do, and an
  empty selection. `barState` goes nil at `lineDidEndEditing` when no line has the keyboard.
- **The actions.** Outdent and Indent: `readyForChange`, then `pageTakes(.shiftTab / .tab)`; when the page did not
  change, what was read is reported alone; when it did, `onTyped`. Undo and Redo: `readyForChange`, what was read
  reported, then the focused line's manager's `undo()` / `redo()` when it can. Hide keyboard: `view.endEditing(true)`.
  All do nothing without `focusedLine` (Ruling 16). Aa's action is wired to `setLineStyle(_:in:)` on the focused line
  (nothing calls it yet); `+` does nothing. `holdKeyboard(from:)` and `releaseKeyboardHold()` are internal now (the
  holder test).
- **An existing test changed.** `EditingTests.the_line_being_typed_is_not_under_the_keyboard` required the guide's
  top to be its 300-pt input view's top; with the bar shown on it the guide is the bar's top (the first full run:
  `↳ the keyboard layout guide starts at 721.0, the input view at 574.0`, read while the keyboard still moved). It now
  takes the bar's top when the bar is in a window, else the input view's.
- **The UI tests, as built.** The caret helper drags the page up until the line is clear of the bar before its tap at
  the line's end (the first green run's `testIndentAndOutdent` tapped `Long walk` lying under the bar, on `Hide
  keyboard`: `XCTAssertTrue failed - the keyboard up and settled`). `testTheSlashListStandsAboveTheBar` brings
  `Slept well` near the top and opens the list on a new line after it, so the panel opens below the line and down to
  the keyboard's top: after `Long walk` (the red commit's form) it opened above the line and could not tell (its bite
  passed). `bringNearTheTop` moved from `SlashUITests` to `LinesSeed.swift`, unchanged.
- **Red.** `FormattingBarTests.swift:31:43: error: cannot find type 'BarPlacement' in scope`, `:37:50: error: cannot
  find type 'FormattingBar' in scope`, `** TEST FAILED **`. `BarUITests`: `testIndentAndOutdent` `XCTAssertTrue
  failed - the bar's Indent`, `testUndoAndRedo` `- the bar's Undo`, `testHideKeyboard` `- the bar's Hide keyboard`,
  `testTheSlashListStandsAboveTheBar` `- the bar shown with the list`.
- **Green.** `FormattingBarTests`: `✔ Test run with 10 tests in 2 suites passed after 7.521 seconds.`; with
  `SlashOpenTests`, `DateListOpenTests`, `KeyTests`: `✔ Test run with 79 tests in 5 suites passed after 31.224
  seconds.`; all of `DaythreadEditorTests`: `Test run with 735 tests in 54 suites passed after 305.357 seconds with 1
  known issue.` (725 in 53 before; this task's 10 in one new suite); `swift test` in the editor package `✔ Test run
  with 79 tests in 9 suites passed after 0.063 seconds.`; the Catalyst build `** BUILD SUCCEEDED **`; `BarUITests`:
  `testCommandBMakesTheSelectionBold` `passed (18.951 seconds)`, `testHideKeyboard` `(17.286 seconds)`,
  `testIndentAndOutdent` `(30.125 seconds)`, `testTheSlashListStandsAboveTheBar` `(28.884 seconds)`,
  `testUndoAndRedo` `(22.027 seconds)`, `** TEST SUCCEEDED **`.
- **The bites** (one run, not committed, put back, the controller's file byte-identical to the green one after): the
  five items' actions made `{}`, and the caret list's `keyboardTop` made `+ 48`. `testIndentAndOutdent`: `caught
  error: "the server does not hold Long walk under Slept well after 10.0 s"`; `testUndoAndRedo`: `"the server does not
  hold Long walk again after 10.0 s"`; `testHideKeyboard`: `XCTAssertTrue failed - the keyboard still up`;
  `testTheSlashListStandsAboveTheBar` (its final form): `XCTAssertLessThanOrEqual failed: ("555.9999999999998") is
  greater than ("508.0") - the panel (57.0, 313.67, 280.0, 242.33) clear of the bar at 518.0`.
- **Seen, left for the looks (Task 11).** On the real screen (default size, light) the bar is the system's glass
  groups, `[Aa +]`, `[outdent indent]`, `[undo redo]`, `[hide keyboard]`, the off items dimmed; the first group's
  capsule meets the screen's left edge and the last one's runs past the right edge, cut (the toolbar laid out by the
  system at the keyboard's width; no frame or margin of ours). And UIKit logs `Observation tracking feedback loop
  detected! … Object receiving repeated [layout] invalidations: <UIKeyboardItemContainerView …>` in the hosted tests
  whenever a `UIToolbar` is the accessory as keyboards come and go (1904 lines in the whole editor run, 0 before this
  task; `KeyTests` alone 110 with the bar, 110 with `show` doing nothing, 110 with one item, 110 with an empty
  toolbar, 0 with a plain `UIView` as the accessory): the system's toolbar's own, no test fails.

- **Fix round 1: the bar cut at the screen's edges.** Measured (hosted, the system keyboard, iPhone 17 402 x 874,
  not committed): the toolbar as the accessory sat at `(0.0, 535.0, 402.0, 48.0)`, layout margins 16, safe area 0, in
  `UIKeyboardItemContainerView (0.0, 535.0, 402.0, 339.0)` (margins 8) in `UITrackingWindowView` and
  `UITextEffectsWindow (0, 0, 402, 874)`; inside it, `UICoreHostingView<RootView>` at the toolbar's frame and the four
  glass groups at x `-9..101`, `113..231`, `243..351`, `363..411`, the buttons at `Line style (-3.67, w 46.67)` …
  `Hide keyboard (367.67, w 38)`. XCUI read the same: `Line style (-3.6666666666666643, 523.0, 46.666666666666664,
  38.0)`, `Hide keyboard (367.6666666666667, 523.0, 38.0, 38.0)`, bar `(0.0, 518.0, 402.0, 48.0)`. So the toolbar fits
  the screen and its margins are not zero: its items are laid out wider than it. The groups did not move for anything
  done to the toolbar: in a plain container with margins 16 (toolbar `(16, 535, 370, 48)`) or 60 (`(60, 535, 282,
  48)`), with toolbar margins 24, with fixed spaces of 12 at both ends, every group stayed at `-9..101` … `363..411`.
  They moved with what the items need: without Hide keyboard `21..131`, `143..261`, `273..381`; at the medium symbol
  scale `6..108`, `120..224`, `236..336`, `348..396`; at the small `9..109` … `345..393`. **Cause:** the toolbar sets its
  glass groups at their natural width (the groups and 12-pt gaps, 419.33 wide here; flexible spaces add nothing) centred
  on itself, and does not shrink them; 419.33 on 402 overflows 8.67 on each side.
- **The fix.** Every item's symbol at the medium scale (`UIImage.SymbolConfiguration(scale: .medium)`): the seven
  are 390 wide, the groups 6 points clear of each edge. The accessory is now a plain view (`FormattingBar.accessory`,
  the toolbar's height, flexible width) holding the toolbar at its full size (`toolbar` is unchanged, Task 8 reads it
  and its items): the container does not move the groups, it is kept for the feedback loop (below). Not tried:
  merging groups (a merge saves about 8 points, a 12-pt gap and two 5-pt paddings less the 14 between two items).
- **Red** (`4ec857a7`): `testTheBarFitsTheScreen`: `XCTAssertGreaterThanOrEqual failed: ("-3.6666666666666643") is
  less than ("8.0") - Line style at (-3.6666666666666643, 523.0, 46.666666666666664, 38.0) within 8 of the window's
  left (bar (0.0, 518.0, 402.0, 48.0): …; Hide keyboard (367.6666666666667, 523.0, 38.0, 38.0))`; with the container
  alone (no change of scale) the same line with `bar (16.0, 518.0, 370.0, 48.0)`; `the_focused_line_shows_the_bar`
  did not compile (`accessory`). **Green:** `testTheBarFitsTheScreen` `passed (16.136 seconds)`. Seen on the screen
  after: the four capsules whole, the first's left edge and the last's right edge each a few points in from the
  screen's sides; before, the `Aa` capsule ran off the left edge and the hide-keyboard capsule off the right.
- **The layout feedback loop.** `Observation tracking feedback loop detected! … repeated [layout] invalidations:
  <UIKeyboardItemContainerView …>`: `KeyTests` alone 110 before, 0 after; `EditingTests` alone 131 before, 0 after;
  `FormattingBarTests` alone 0; all of `DaythreadEditorTests` 1904 before, 334 after. What is left comes one a test as
  the keyboard comes back between tests in a long run (`SlashOpenTests`, `DateListOpenTests`, `KeyTests` and
  `EditingTests` together: 67 with the container, 0 with no accessory at all). Not per keystroke: a hosted test that
  types twenty characters into the focused line and one that only focuses it log none. The running app logs none: its
  own log (`log stream --level debug`, the Daythread process only) through `testIndentAndOutdent` held 367,796 lines,
  1,552 of them UIKit's, and no loop line. Not silenced.
- **Probes (b) and (c) again, with the container:** `focused b: accessory (0.0, 535.0, 402.0, 48.0) … guide
  minY=535.0`: the guide's top is the accessory's top. Tab on `b`: `after tab: accessory (0.0, 535.0, 402.0, 48.0)`
  and in its window; ⇧⌘9 on the heading: `PROBE-CLIP todo: in window during=true after=true focused=h types=["task",
  "bulletListItem"]` (the holder copies the container). `testTheSlashListStandsAboveTheBar` passes.
- **Review, Important 1: a redraw from outside left the bar stale.** `redraw` now ends with `refreshBar()` while a line
  has the keyboard. Red (`b38b147a`, the refresh taken out): `a_change_from_outside_reads_the_row_facts_again`:
  `Expectation failed: screen.controller.barState?.canOutdent == true`, `shown.outdentItem.isEnabled`,
  `screen.controller.barState?.canIndent == false`, `!shown.indentItem.isEnabled`. The reviewer's two questions: a
  `replace` that nests the focused row and keeps its words sets neither its text nor its selection (the test pins
  both), so nothing refreshed the bar before; one that changes its words sets its text (`redrawLine`), which empties
  the line's undo and refreshes the bar: after `x` typed and other words from outside, `undoManager.canUndo` is false
  and `undoItem.isEnabled` is false (`words_from_outside_in_the_focused_line_leave_undo_as_the_line_has_it`, which
  passed before the fix too). The keystroke test's counts did not move: the Tab step's redraw reads the row once and
  `restructure`'s own refresh after it finds that read.
- **Review's test notes, both made:** the seed's `Long walk` read as `seeded.dropFirst(slept + 1).first`; the caret
  helper stops dragging when the line did not move and asserts the line is clear of the bar before its tap.
  `EditingTests.the_line_being_typed_is_not_under_the_keyboard` takes the bar's branch: printed `EDIT-BRANCH bar` for
  both of its measures.
- **Runs.** `FormattingBarTests`, `SlashOpenTests`, `DateListOpenTests`, `KeyTests`, `EditingTests`: `✔ Test run with
  117 tests in 6 suites passed after 48.820 seconds.`; all of `DaythreadEditorTests`: `Test run with 737 tests in 54
  suites passed after 304.577 seconds with 1 known issue.`; `swift test`: `✔ Test run with 79 tests in 9 suites passed
  after 0.056 seconds.`; Catalyst `** BUILD SUCCEEDED **`; `BarUITests`: the six tests passed, `** TEST SUCCEEDED **`.
- **Left open:** on a 375-point phone the seven items at the medium scale (390) would overflow again, and at the small
  scale (384) too; this simulator is the only one allowed, so it is not measured.

### Task 8

- **Built.** `FormattingBar.Actions` gains `canSet: (LineStyle) -> Bool` (the controller's `canSetLineStyle` on the
  focused line; false without one). Aa is `UIBarButtonItem(title: "Line style", image:, primaryAction: nil, menu:)`,
  the same `textformat` symbol at the medium scale (no title shown, no wider: `testTheBarFitsTheScreen` passes), whose
  menu is one `UIDeferredMenuElement.uncached` that hands over `lineStyleMenu(for:)`'s children for the state shown
  last (`show` keeps it). `lineStyleMenu(for:)`: eight `UIAction`s in `LineStyle.allCases`' order titled by
  `LineStyle.title`, `.on` for `state.style`, `.disabled` where `canSet` says no unless checked; each calls
  `actions.lineStyle`, which is `setLineStyle(_:in:)` on the focused line. `show` now sets Aa on for any style and `+`
  from `canInsert`.
- **`+`.** `SlashState` gains `opener` (default `.typed`) and `queryStart` (`trigger + 1` typed, `trigger` from `+`).
  `openSlashFromButton(in:)`: `readyForChange`, then refused (what was read reported) over a selection or where the
  line's style is nil or To-do, read after the commit; else the `@` list and any `/` list closed, the list opened at the
  caret (`trigger` = caret, nothing inserted), `9 choices` announced, what was read reported. `readSlash` reads the
  query from `queryStart` and, with `.button`, checks no `/` and closes when the caret goes before `trigger`;
  `showSlashRows` and `pickSlash` pass the opener to `canPick` and `pick`. A typed `/` list is unchanged.
- **Aa with a list from `+` open** keeps it, as a block key keeps a typed `/`'s list: the kind changes through
  `restructure`, the redraw reads the list again from the same `trigger` and caret, the rows stay (the opener `.button`).
  Pinned by `InsertBlockTests.aa_with_the_list_from_plus_open_keeps_it`. On the real screen the Aa test does not open a
  list first; whether the system menu's presentation takes the keyboard from the line was not seen to (the Aa test's
  line kept its words and the server's kind changed; no assertion on the keyboard).
- **Task 7's review finding, measured.** Text differs from `syncedText` at a selection report in two cases: inside a
  typed change, before its read (its own text report refreshes right after, with the caret's final selection), and
  while text is marked (`read` does not absorb marked words). The second leaves `+` stale: a probe (not committed)
  with the focused line composing `nihao`, then `selectedRange = {11, 3}` set while still marked, read
  `canInsert=Optional(true) item=true` with nothing refreshed (`refreshes=5` before and after); `setMarkedText` with a
  selected range refreshes through its own text report. So `lineSelectionDidChange` now also refreshes when the words
  are not read yet and the selection turns `+` on or off (`canInsert(style:selection:)`, one rule for both). Pinned by
  `a_selection_while_he_composes_turns_plus_off_and_on` (committed red on its own after the probe; with the new branch
  made `else if false`, not committed: `✘ … recorded an issue at InsertBlockTests.swift:188:9: Expectation failed:
  !shown.insertItem.isEnabled` and `:189:9: … barState?.canInsert == false`). A selection made right after typing is
  pinned in `plus_is_off_in_a_to_do_and_over_a_selection` (off, then on once collapsed), which also shows a stale `+`
  shown on over a selection opens nothing: `openSlashFromButton` refuses by itself.
- **Aa's menu on the real screen** exposes its items as buttons: `app.buttons["Heading 2"]` found it.
- **Tests beyond the brief:** `aa_with_the_list_from_plus_open_keeps_it`,
  `a_selection_while_he_composes_turns_plus_off_and_on` (`InsertBlockTests`, 8 tests); `aa_lists_…` also checks that
  Aa's menu is one deferred element. `aa_is_off_on_a_line_with_no_style` drives `show` with `style: nil`: every line
  the app edits has a style (`lineStyle(of:)` is nil only for a block that holds no caret).
- **Red** (`cee50d88`): `InsertBlockTests.swift:84:24: error: value of type 'DocumentViewController.SlashState' has no
  member 'opener'`, `:148:36: error: value of type 'DocumentViewController' has no member 'openSlashFromButton'`,
  `** TEST FAILED **`. `BarUITests`: `testAaTurnsALineIntoAHeading` `XCTAssertTrue failed - Line style off in Long
  walk`; `testPlusOpensTheSlashList` `XCTAssertTrue failed - Insert block off in Long walk`.
- **Green.** The two suites `✔ Test run with 13 tests in 3 suites passed after 7.052 seconds.` (before the second red);
  with `SlashOpenTests`, `SlashPickScreenTests`, `SlashKeyTests`, `FormattingBarTests`, `StyleKeyTests`: `✔ Test run with
  86 tests in 8 suites passed after 25.146 seconds.`; all of `DaythreadEditorTests`: `Test run with 751 tests in 56
  suites passed after 319.673 seconds with 1 known issue.` (737 in 54 before; this task's 14 in two new suites);
  `swift test` in the editor package `✔ Test run with 79 tests in 9 suites passed after 0.067 seconds.`; the Catalyst
  build `** BUILD SUCCEEDED **`; `BarUITests` all eight passed, `testAaTurnsALineIntoAHeading` `(20.453 seconds)`,
  `testPlusOpensTheSlashList` `(18.956 seconds)`, `testTheBarFitsTheScreen` `(16.072 seconds)`, `** TEST SUCCEEDED **`.
- **The bites** (Aa's item handler made `{ _ in _ = lineStyle }` and `+`'s action `{}`, not committed, put back,
  `FormattingBar.swift` byte-identical after): `testAaTurnsALineIntoAHeading`: `caught error: "the server does not hold
  Long walk a heading of level 2 after 10.0 s"`; `testPlusOpensTheSlashList`: `XCTAssertTrue failed - the list's
  Heading 2 row`.
- **Seen on the real screen** (`testTheBarFitsTheScreen`'s screenshot, default size, light, caret at the end of `Long
  walk`): the four glass capsules whole, `[Aa +]` with both drawn on, `[outdent indent]` with outdent dimmed,
  `[undo redo]` both dimmed, `[hide keyboard]` on; the first capsule's left edge and the last's right edge a few points
  in from the screen's sides, nothing cut. Aa's open menu, the list from `+` above the bar, the largest size and dark
  were not looked at here (Task 11's looks).
- **Fix round 1.**
  - *A list from `+` had no anchor* (review, Important 1): after a redraw from outside it kept only its offsets, so
    words put before it made its query words he never typed (`plain wordsh` with `a ` put before: the query read `d`,
    and `pickSlash(0)` removed it). The controller ruled that the list closes, as a typed list closes when its `/`
    moved. `SlashState` gains `prefix: String?` (the line's words before `trigger` when `+` opened it, UTF-16, a chip
    one unit) and `isAnchored(in:)` (typed: the `/` at `trigger`; `+`: the words before `trigger` equal to `prefix`).
    `readSlash` closes a list that is not anchored and `pickSlash` refuses one. Red (`9d5c492f`):
    `✘ … words_put_before_the_list_from_outside_close_it() recorded an issue at InsertBlockTests.swift:277:9:
    Expectation failed: isClosed(screen)` (`↳ the list open on Optional("d")`), `:278:9: … pickSlash(0) == false`
    (`→ true`), `:279:9`; `✘ … an_emoji_and_a_chip_before_the_list() recorded an issue at InsertBlockTests.swift:351:9:
    Expectation failed: isClosed(screen)` (an emoji before the list replaced by another of the same length).
  - *What the list does, pinned (guards, green at once):* words after the caret changed from outside, the words before
    `trigger` the same: the list stays, the caret kept at 6 and the query `h`, and a pick removes only the `h`; right,
    because what lies between `trigger` and the caret is still what he typed after `+`, all a pick removes. The line
    removed from outside: the list closes (`readSlashAfterRedraw` finds no line). His own replacement before
    `trigger` (`replace(_:withText:)` of `plain` by `PLAIN`): the caret goes to 5, before `trigger`, and the caret's
    rule closes it; a paste or a deletion that reaches before `trigger` moves the caret there too or needs a selection,
    which closes it first, so the anchor is what catches changes from outside.
  - *Pins:* crossing 900 points with a list from `+` and `h` typed: placed again (`caretListPlacements` grows) inside
    the narrow window, `slash` equal to before (opener `.button`, `trigger` 11, query `h`), the same rows. Escape
    with `he` typed: closed, the words `plain wordshe` kept, nothing reported, the line keeps the keyboard. A `/` typed
    after `+` is a letter of the `+` list's query (no second list): query `/`, nothing listed, the list hidden and its
    keys the line's, `pickSlash(0)` false; `hea` after it closes the list at the fourth character past the last query
    that listed something (1f.2's Ruling 3), the words `plain words/hea` kept.
  - *Minor:* the selection report's `+` refresh now also requires `line.markedTextRange != nil`, so a keystroke typed
    over a selection gets one refresh (its own text report's, with the undo state after the change) instead of two;
    the bar is right in both cases.

### Task 9

- **Step 1, measured** (a hosted probe suite, not committed; `git status` clean after): the bar as the accessory of
  `b` on a two-bullet page, walked after layout through every view's `isAccessibilityElement`, label, traits,
  `accessibilityElements`, interactions and gesture recognizers, at `.large` and at
  `.accessibilityExtraExtraExtraLarge` (the screen's window AND the accessory given the category: the accessory lives
  in `UITextEffectsWindow`, which does not take the screen window's traits; without the override the toolbar read
  `UICTContentSizeCategoryL` at XXXL).
  - **(a) No, in a hosted test.** The toolbar's seven `_UIButtonBarButton`s (each holding a `_UIModernBarButton`) read
    `label=nil isElement=false traits=[]`, the toolbar `accessibilityElements` nil and count 0, the items'
    own traits without `.notEnabled` when off (`item Indent … notEnabled=false` with Outdent off): the process has no
    accessibility runtime, which builds those elements from the items. The runtime does: XCUI reads the seven
    buttons by these labels (`BarUITests.testTheBarFitsTheScreen`) and an off item as not enabled
    (`testIndentAndOutdent`'s `waitUntil(indent, isEnabled: false)`). **Branch taken:** no element is read in the
    hosted tests; they read what the runtime reads from, each item's `accessibilityLabel` in the toolbar's order and
    its `isEnabled`, on both the phone's and iPad's items, and the UI run of Task 9 re-runs `testIndentAndOutdent`
    for the runtime's side.
  - **(b) No.** At XXXL no `UILargeContentViewerInteraction` on the toolbar, the accessory or any button
    (`toolbar interactions=[]`; the buttons' `_UISelectionInteraction`, `_UIClickPresentationInteraction` …), no
    view with `showsLargeContentViewer` true, no large-content gesture among the 34 recognizers; the buttons' own
    category clamped to `UICTContentSizeCategoryXXL`. `UILargeContentViewerInteraction.isEnabled` read false in the
    test process (the process's own category is unset: a window's trait does not turn it on), so whether UIKit adds a
    viewer of its own when the whole app is at an accessibility size is not seen here. **Branch taken ("on no"):**
    the toolbar gets one `UILargeContentViewerInteraction` whose delegate is the bar; it answers the item under the
    point with the strings table's label and `largeContentSizeImage` (its symbol at the default configuration; the
    bar's own image stays at the medium scale, so no item is wider). A lift on an item that is on runs its action, as
    on the system's bars; Aa (a menu, no action) and an off item do nothing. The item under a point is found from the
    outermost controls the toolbar draws, left to right, one per item (no private class named); none while their
    count differs from the items'.
- **Built.** `FormattingBar` is an `NSObject` (the viewer's delegate). `toolbar` and `accessory` are made when first
  asked (only `accessory(for:)` under `.accessory` asks), so under `.assistantItem` the phone's toolbar is never made
  or laid out: `hasToolbar` stays false (pinned). The seven phone items are still made (seven bar items, no view) and
  `show` keeps setting them: one `show` for both placements. `assistantGroups()` makes iPad's four items once (their
  own instances, Aa with the same deferred menu), shows the state shown last, and returns the same two groups after.
  `placeGroups(in:)` puts them after the system's leading groups and before its trailing ones (removing any earlier
  copy first); `removeGroups(from:)` takes them out, the system's left. The controller places them in
  `textViewDidBeginEditing` before the selection report (whose refresh then shows the row's state on them), takes
  them off the line at `lineDidEndEditing` (an item is in one shortcuts bar at a time), and gives them to the keyboard
  holder at `holdKeyboard` (as the holder takes the phone's accessory), taking them off it under another placement.
- **A change of placement after load** (tests only): `barPlacementChanged(from:)` clears `barState` and the row facts,
  takes iPad's groups off the focused line when leaving `.assistantItem`, places them when entering it, reloads the
  line's input views and refreshes. The holder is not touched there (making it would add a view): it takes the
  placement's accessory and groups afresh at every hold. Pinned by `a_change_of_placement_leaves_nothing_of_the_old_one`
  (`.accessory` → `.assistantItem` → `.none` → `.accessory`).
- **Tests beyond the brief** (`BarAccessTests`, 9 tests): `lifting_on_an_item_in_the_viewer_acts_and_on_an_off_one_does_nothing`,
  `the_items_on_ipad_act_on_the_line`, `the_placement_goes_by_the_idiom` (`.phone`, `.pad`, `.mac`, the first pin of
  `barPlacement(for:)`), `a_change_of_placement_leaves_nothing_of_the_old_one`, `the_holder_keeps_ipad_s_groups`. The
  viewer's tests put a bar of their own in the screen's window at XXXL (the keyboard's window has its own traits and
  the first test of a process never saw the accessory reach a window in 20 s).
- **Red** (`a4080089`): `BarAccessTests.swift:58:31: error: value of type 'FormattingBar' has no member
  'assistantGroups'`, `:121:84: … no member 'buttonFrames'`, `:163:27: … no member 'hasToolbar'`, `** TEST FAILED **`.
  The first green build then refused three `$0??.` in the viewer test (`cannot use optional chaining on
  non-optional value of type 'any UILargeContentViewerItem'`: an optional protocol method returning an optional
  gives one level); fixed in the `feat` commit, no assertion changed.
- **The bites** (two runs, not committed, both files byte-identical after): the viewer interaction not added, the
  groups not placed at begin editing, the holder not given them, `barState`/`barRow` not cleared at a change of
  placement: `at_the_accessibility_sizes_…`: `Expectation failed: viewers.count == 1`; `lifting_…`: `… .first`
  (`#require`); `ipad_gets_the_groups_and_no_accessory`: `leading.last === groups.leading`, `trailing.first ===
  groups.trailing` and three more; `a_change_of_placement_…`: `…leadingBarButtonGroups.last === groups.leading`,
  `screen.controller.barState == nil`; `the_holder_keeps_ipad_s_groups`: `holder.inputAssistantItem
  .leadingBarButtonGroups.last === groups.leading`, `….trailingBarButtonGroups.first === groups.trailing`. Then the
  removal at end of editing dead and a lift run on an off item: `ipad_gets_…`: `!typedIn.inputAssistantItem
  .leadingBarButtonGroups.contains { $0 === groups.leading }` (and trailing); `lifting_…`: `acted == ["indent",
  "hide"]`.
- **Left to the hand checks (an iPad is not a simulator this slice may use; VoiceOver cannot be switched on here):**
  on an iPad, the shortcuts bar shows Aa and `+` after the system's undo/redo/paste group and outdent and indent
  before its trailing group, from the first line he taps; Aa opens the eight styles; the items' off states follow the
  row; with a hardware keyboard, the floating bar the system draws; nothing of the phone's bar above the keyboard.
  With VoiceOver on the phone: each item says its label, an off item "dimmed". At an accessibility text size on the
  phone: a long press on an item shows ONE viewer (ours; a second would mean UIKit adds its own at that size) with
  the label and symbol, and lifting on an item that is on acts. (Superseded by fix round 1: the viewer is the
  system's.)

- **Fix round 1, Important 1: Step 1(b) measured again with the whole app at the size.** A probe UI test (not
  committed) launched the app with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` on the
  lines seed, put the caret at the end of `Long walk`, and long-pressed `Indent`, then `Undo` (after `x`, a caret tap,
  `s`), then `Line style`, each for 6 s, then tapped `Line style`. XCUI's press holds the main thread and XCUI refuses
  any other thread (`Must be called on the main thread. (NSInternalInconsistencyException)` from a press on a
  second thread), so XCUI cannot read the screen or its tree while a press is held: the screen was taken by the host
  (`xcrun simctl io … screenshot` every 1.2 s), matched to the printed hold times.
  - **(i) Ours compiled out:** the system shows its own viewer. `PROBE-HOLD indent frame=(179.33, 523.0, 46.0, 38.0)
    enabled=true start 1797052528.85` … `end 1797052535.92`; the screen at 533.2 (`viewer-system.png`): the rounded
    panel in the middle of the screen, the indent symbol and `Indent` under it. After the lift: `PROBE-AFTER indent
    outline=[… "Slept well[Long walk]" …]`, `outdentEnabled=true`: the lift acted, as a tap. `Aa`'s hold
    (`viewer-aa.png`): the panel with `Aa` and `Line style`; after the lift `PROBE-AFTER aa-hold menu=true` (the menu
    opened); the quick tap `aa-tap menu=true`.
  - **(ii) Ours as committed:** one panel, ours (the symbol drawn large, `viewer-ours.png`); no second panel and no
    change between panels in the shots through the hold. The lift on Indent nested once (the same outline). But the
    lift on `Aa` opened nothing: `PROBE-AFTER aa-hold menu=false` (ours took the press and does nothing for Aa).
  - **(iii)** The quick tap on Aa opens the menu in both builds (`aa-tap menu=true`). The Undo check did not tell one
    action from two in either build: `PROBE-AFTER undo words=Optional(Long walk) redoEnabled=true undoEnabled=false`
    in both: `x` and `s` were one typing group (the caret tap at the line's end moved nothing), so one undo removes
    both.
  - **Branch taken: the system's.** Ours is dropped whole: the interaction, the delegate conformance (`FormattingBar`
    is a plain class again), `BarItemLargeContent`, `buttonFrames()`, `hasToolbar` kept. And each item's
    `largeContentSizeImage`: the fixed build's hold (`viewer-fixed.png`) shows the system's panel drawing the symbol
    large from the item's own image, where with `largeContentSizeImage` set (i) it drew it small. What the system reads:
    the item's title (the `UIAction`'s, the label) and its image. The hosted viewer tests are removed; XCUI cannot
    see the panel, so it stays on the hand checks with the screenshots as the record.
- **Fix round 1, Important 2: the system's groups.** The phone's defaults are not empty: `PROBE-DEFAULTS leading=1
  trailing=2 items=["Bold", "Italic", "Underline", "Format"]` (printed once, not committed). The tests now put a group
  standing for the system's into the line's leading and trailing groups first and check it stays, before Aa and after
  indent, and in `a_change_of_placement_…` that it stays when ours are taken out. Bite (the reviewer's mutation,
  `assistant.leadingBarButtonGroups = [groups.leading]`): `BarAccessTests.swift:97:9: Expectation failed:
  leading.count == systemLeading.count + 1 && zip(leading, systemLeading).allSatisfy { $0 === $1 }`, `:101:9: …
  leading.dropLast().contains { $0 === leadingSentinel }`, `:168:9: …
  typedIn.inputAssistantItem.leadingBarButtonGroups.contains { $0 === leadingSentinel }`.
- **Fix round 1, where the groups are placed.** UIKit's documentation of `UITextInputAssistantItem` says nothing on
  whether a change to the first responder's groups is shown at once, so the groups are now placed in
  `textViewShouldBeginEditing`, before the line is first responder (nothing on the phone: the placement returns at
  once). `placeGroups(in:)` takes them out of the shortcuts bar they were in first (`groupsShownIn`), so an item is in
  one bar at a time: the line before, or the keyboard holder, which gives them back when a line takes the keyboard.
  `lineDidEndEditing` no longer removes them. A change of placement takes them out wherever they are. The Mac's
  placement makes no bar: `formattingBar` is made on first use (`hasFormattingBar`), and a hold touches it only under
  `.assistantItem`. Bites (one run): removal clearing all of the system's groups, the placement back in
  `textViewDidBeginEditing`, no move out of the bar before, and `_ = formattingBar` on the Mac's hold:
  `the_groups_are_on_the_line_before_it_takes_the_keyboard`: `:214:9 … leadingBarButtonGroups.last ===
  groups.leading`; `the_holder_keeps_ipad_s_groups`: `:198:9 … !holder.inputAssistantItem.leadingBarButtonGroups
  .contains { $0 === groups.leading }`; `ipad_gets_…`: `:120:9 … !typedIn…contains { $0 === groups.leading }`;
  `on_the_mac_s_placement_a_hold_makes_no_bar`: `:227:9 … !screen.controller.hasFormattingBar`;
  `a_change_of_placement_…`: `:168:9 … contains { $0 === leadingSentinel }`.
- **Seen in the probe, not fixed here:** at the largest size `Line style` lies at x -1.33 (`PROBE-HOLD aa
  frame=(-1.3333333333333384, 523.0, 46.0, 38.0)`): the bar is wider at that size and Aa's capsule is cut at the
  screen's left edge, the hide-keyboard capsule at its right (the screenshots). `testTheBarFitsTheScreen` checks the
  default size only. For Task 11's looks.
- **Left to the hand checks:** at an accessibility size on the phone, a long press on each item shows one panel
  (the system's) with its symbol and label, a lift on an item that is on acts once (one indent; one undo taken from
  two separate typing groups), a lift on Aa opens its menu. On an iPad: Aa and `+` appear the first time a line gets
  the caret, and stay through a change of kind (the holder).

### Task 10

- **Built:** `BarCostTests.swift` alone (seven test cases in six tests, on request as `DateListCostTests`); no app code
  changed. The figures are in "Cost, measured, Task 10".
- **How a row read is forced without a seam.** The row facts are read when the row differs from the one read last
  (`barRow`, file-private), so before each timed refresh one untimed refresh runs with the focused line's `rowID` set
  to `l151` and then back to `l150`. This takes 100 extra row reads, which are counted apart, and adds no hook to the
  controller. The figure is a whole refresh that reads (what the app pays at a new row). The four reads alone, on an
  `EditablePage` made from the controller's document, are printed beside it.
- **The keystroke pairs change the placement untimed** (`barPlacement` `.accessory` ↔ `.none`, which reloads the line's
  input views). Between keystrokes the run loop turns until the typing group closes, as between his.
- **Return's pairs are joined back** by an untimed Backspace on the new empty line, so every timed Return is at the end
  of `Line 150`. From the second run on, the order inside a pair alternates; the first run had `.accessory` always first
  (its 6.17 ms agrees with the rest).
- **`+` beside `/`**: each list is opened untimed just before its keystroke and closed after it (`closeSlash`, then
  Backspace). The words are asserted back each time and no measure ran. The long line is `Line 150 ` and `word`
  repeated, 2,008 UTF-16 units.
- **The M1 turn about** used `build-for-testing` once per tree, then `test-without-building`, with the three tests
  named by `-only-testing:`. The head's editor runs and its app build share one derived data folder
  (`t10-1f4/dd-head`), and main's is `t10-1f4/dd-main` (the dispatch's names, in place of `native/DerivedData`).
  Five sittings, not three: launches refused by the simulator (`Application failed preflight checks`) cost five pairs,
  and the plan asks for nine valid.
- **A miss, recorded, not fixed:** the 10-line typing test meets the miss rule (+0.109 ms, SE 0.033, 10 of 10 positive),
  and one run of five read the M10 keystroke pair over its 0.1 ms bar (0.1207). By the plan, a miss stops the plan:
  the controller's to rule.
- **Round 2, the cause before any cure.** Counters and variant switches were probes in a single build (an environment
  variable picks the variant, so no build differs between the sides). They were saved as a patch in the scratch
  folder and taken back out, and none was committed. The cause is the system's (V2, Cost, measured), so no cure was
  made and no M1 re-run was owed. One harness change came out of it, committed in `92a50366`. Each test puts its
  window away, because a window left up made round 1's Return read 6 ms where it reads 1.2 to 1.7 ms alone. The M10
  keystroke pairs alternate, which leaves the 0.1 ms bar at the noise floor (one run in five over it either way).
  The state-changing refresh and Aa's `canSet` count are asserted.
- **Ruling P23.** "The 10-line miss is accepted as the system's cost of any input accessory, and the bar stays an input
  accessory as D87 has it: nothing of ours on the keystroke path cures it (V2, V3, V4), and the only way out is a bar
  that is not an accessory (pinned by us to the keyboard's guide), which is another design and not this slice's. Cost
  if wrong: about 0.06 to 0.1 ms on a 3.6 ms keystroke on short pages, every median still under 4.0065, until a later
  slice tries the pinned bar. The plan goes on."
- **Ruling P24.** The keystroke pair difference is printed, not asserted. The brief's own words are "the median of the
  differences printed against the same 0.1 ms"; over the five alternating runs it read from −0.14 to +0.14, wider
  than the bar, and it failed one run in five. The `#expect(median(pairs) < 0.1)` is removed and the print kept, with
  the bar beside it and a line saying it is not asserted and why (`9d05ce2c`). The two refresh assertions stay (a
  refresh that sets nothing, and one that sets an item, each under 0.1 ms), and every count assertion stays.
- **Ruling P25: a restructure reads the row facts once, after the caret is placed** (red `45255a50`, fix `e0200393`).
  `restructure` sets `barHeldForRestructure` at its start and clears it just before its own closing `refreshBar()`.
  `refreshBar` returns at once while it is set. So the target line taking the keyboard (a join), the redraw's own
  refresh and the placement's refresh no longer read. The one refresh at the end reads the row facts of the row the
  caret is placed on, with the placed selection (`redraw` has emptied `barRow`). The keystroke path is unchanged: a
  keystroke still reads nothing and refreshes once. A redraw from outside a restructure still ends with its refresh
  (Task 7's fix), and its test stayed green. No cache keyed on anything new. The tests, in `FormattingBarTests` beside
  Task 7's: a Return at the end of `c` (nested under `b`) reads once, and the bar shows the new row's facts read from
  the page as it is with the placed caret (Indent on, where it was off in `c`). A Tab reads once (pinned; it already
  did). A Backspace joining two paragraphs reads once. On the head before the fix, the Return and the join each read
  twice: `✘ Test a_return_reads_the_row_facts_once_and_shows_the_new_row_s() recorded an issue at
  FormattingBarTests.swift:206:9: Expectation failed: controller.barRowReads == reads + 1` (3 against 2), and `✘ Test
  a_backspace_joining_two_lines_reads_the_row_facts_once() recorded an issue at FormattingBarTests.swift:250:9:
  Expectation failed: controller.barRowReads == reads + 1` (3 against 2). The Tab test and Task 7's passed there.
  `BarCostTests`' asserted Return count went from 2 to 1 in the fix. The M1 turn about was not run again: the
  keystroke's path is unchanged, as Task 7's always-on count test shows. On the fix, merged with Task 9's fix round
  (`bb1eb99a`):
  - all of `DaythreadEditorTests`: `Test run with 777 tests in 58 suites passed after 317.714 seconds with 1 known
    issue.` The known issue is `PillTests`' `a_row_its_pill_wraps_is_as_tall_as_two_lines_of_words()`.
  - Mac Catalyst: `** BUILD SUCCEEDED **`.
  - `BarCostTests` on request: `✔ Test run with 6 tests in 2 suites passed after 26.932 seconds.`
  - On the real screen, 02:16 to 02:19: `Test Case '-[DaythreadUITests.BarUITests testIndentAndOutdent]' passed
    (33.831 seconds).`, `Test Case '-[DaythreadUITests.BarUITests testUndoAndRedo]' passed (21.964 seconds).`,
    `** TEST SUCCEEDED **`. That UI run used a `node_modules` link to the coordinator's worktree, as Task 9's does; the
    link and `native/DerivedData` were removed after it.
- **Removed at the end** (once the numbers were written): the detached worktree
  `…/scratchpad/t10-1f4/main-wt` by `git worktree remove` on its path, and `…/scratchpad/t10-1f4/dd-main` and
  `…/scratchpad/t10-1f4/dd-head` by their paths. Nothing else.

### Task 11

- **Part A, measured before anything was built** (a hosted probe suite, not committed; `git status` clean after): a
  `FormattingBar` of its own per reading, its accessory laid out at the full width of a `UIWindow` of 375, 390, 393
  and 402 points with the window's `preferredContentSizeCategory` overridden (the keyboard's window takes neither a
  width nor traits from a test), the toolbar's items regrouped (no space between two items puts them in one glass
  capsule; a flexible space parts capsules) and, for the small scale, each item's image at
  `SymbolConfiguration(scale: .small)`. The capsules are the toolbar's `UIPlatformGlassInteractionView`s (read by the
  probe only; the tests name no private class); each reaches 5 points past its outer buttons. The system's buttons are
  38 by 38 at the least (40 wide for Aa, outdent and indent at the medium scale; 38.67 to 46 above L), 38 tall at
  every width, size and scale: no remedy makes one smaller, and none reaches the 44 points the dispatch named (the
  system's own bar buttons are 38 tall in the bar as it was too). **Natural widths** (the capsules and their 12-point
  gaps end to end, read where they overflow; when they fit, the toolbar keeps 8 points at each side and spreads them):

  | Capsules (medium scale unless said) | L | XL | XXL, XXXL, AX M, AX XXXL |
  |---|---|---|---|
  | 4 `[Aa +][out in][undo redo][hide]` | 390 | 400.67 | 414.67 |
  | 3 `[Aa +][out in][undo redo hide]` | 385.33 | 399 | 416.33 |
  | 3 `[Aa + out in][undo redo][hide]` (and `[Aa +][out in undo redo][hide]`) | 382.00 to 382.34 | 392.34 | 406.67 |
  | 2 `[Aa + out in][undo redo hide]` (and `[Aa +][out in undo redo hide]`) | 377.33 | 391 | 408.33 |
  | 2 `[Aa + out in undo redo][hide]` | 374 | 384.34 | 398.67 |
  | 1 | 369.33 | 383 | 400.33 |
  | 1, small scale | 360 | 360.67 to 361 | 367.33 |

  A merge of two capsules of buttons saves 7.67 points (the 12-point gap less the padding the merged capsule keeps);
  hide keyboard joining undo and redo saves only 4.67, and from XXL it costs 1.67. The system clamps the items at XXL:
  every reading from XXL to AX XXXL is the same.
- **Remedy 1, the text sizes: the cap.** The largest size each width takes with no cap, at the layout it now has:
  402 (four capsules) L (XL leaves 0.67); 393 (three) L (XL 0.33); 390 (two) L (XL 2.67); 375 (one, small) XL (XXL and
  up leave 3.67 on the right). So the cap must be `.large`: the accessory's `maximumContentSizeCategory = .large` (the
  probe's toolbar read `UICTContentSizeCategoryL` with its window at AX XXXL). Sizes below L were not measured: the
  cap is a ceiling, and their symbols are no larger.
- **The viewer with the cap, on the real screen** (a probe UI test, not committed: the app at
  `UICTContentSizeCategoryAccessibilityXXXL` by launch argument, the cap in the accessory and nothing else changed, the
  caret at the end of `Long walk`, `Indent` then `Line style` held 6 s each, the host taking `xcrun simctl io …
  screenshot` every ~1.2 s; scratch `t11-1f4/`). The bar at that size: `Line style (11.0, 523.0, 40.0, 38.0)` …
  `Hide keyboard (353.0, 523.0, 38.0, 38.0)`, bar `(0.0, 518.0, 402.0, 48.0)`: the default size's frames.
  `PROBE-HOLD Indent start 1797066669.68` … `end 1797066676.70`: the shot at 1797066673.1 (`viewer-cap-indent.png`)
  shows the system's panel in the middle of the screen, the indent symbol drawn large and `Indent` under it; after the
  lift `outdentEnabled=true` (the lift acted, nesting `Long walk`). `Line style` held 1797066676.72 to 1797066683.96:
  the shot at 1797066679.9 (`viewer-cap-aa.png`) shows the panel with `Aa` and `Line style`; after the lift
  `PROBE-AFTER aa-hold menu=true`. **The cap keeps the viewer.** Seen in the Aa shot: while held, Aa's capsule swells
  (the system's press effect) to the screen's left edge; it is the press's own look and ends with the lift.
- **Remedy 2, the widths.** The first layout, fewest merges first, whose widest natural width at L leaves 4 points at
  each side: 402: four capsules (6 and 6). 393: four leave 1.67 and 1.33, `[Aa +][out in][undo redo hide]` 4.00 and
  3.67, so three `[Aa + out in][undo redo][hide]` (5.67 and 5.33). 390: that three leaves exactly 4.00 there, but 3.83
  by its 375-point reading (382.34), at the floor with no room for a pixel's rounding, so it is not counted enough: two
  `[Aa + out in undo redo][hide]` (8 and 8). 375: one capsule leaves 3.00 and 2.67, so one at the small scale (7.67 and
  7.33). The capsules merge from the left, outdent kept with indent and undo with redo, hide keyboard apart until one
  capsule (it acts on the keyboard, not the line, and its merge saves least). `BarLayout.fitting(_:)` takes the first
  of four, three, two, one whose natural width (390, 382.34, 374, 369.34) plus 8 is at most the width, else one small:
  four from 398 points, three from 390.34, two from 382, one from 377.34. It is chosen in the accessory's
  `layoutSubviews` when its width differs from the one it last chose at (`layoutChoices` counts), which the keyboard
  sets to the window's on show, on rotation and on a resized window; the items are set on the toolbar, and the symbol
  scale on the seven items, only when the layout differs.
- **What each phone now shows** (hosted, `BarFitTests`, the same at L and at AX XXXL): 375: one capsule, small symbols,
  drawn 7.67 to 367.67; 390: `[Aa + outdent indent undo redo] [hide keyboard]`, 8.0 to 382.0; 393: `[Aa + outdent
  indent] [undo redo] [hide keyboard]`, 5.67 to 387.67; 402: the four capsules, 6.0 to 396.0, and on the real screen
  at the default and the largest size the buttons from `Line style (11.0, 523.0, 40.0, 38.0)` to `Hide keyboard
  (353.0, 523.0, 38.0, 38.0)`.
- **Red** (`31d120d9`; for this one run the two count tests were taken out so the file compiled on the base; as
  committed it does not compile, `layoutChoices` not built). `BarFitTests`, as printed: `✘ … width → 375.0, category →
  … "UICTContentSizeCategoryL") at BarFitTests.swift:109:9: Expectation failed: left >= 4` and `:110:9: … right >= 4`
  (`BAR-FIT 375 UICTContentSizeCategoryL drawn -7.333333333333333...382.6666666666667`); the same two at 375 AX XXXL
  (`drawn -19.666666666666668...394.99999999999994`), 390 L (`6.66e-15...390.0`), 390 AX XXXL (`-12.33...402.33`),
  393 L (`1.67...391.67`), 393 AX XXXL (`-10.67...404.0`) and 402 AX XXXL (`-6.3333333333333375...408.3333333333333`);
  402 L passed (`6.0...396.0`). Three more were the test's own (a width of `37.99999999999997` read under 38,
  `:117:11`); it now allows 0.01. `✘ Test run with 1 test in 2 suites failed after 4.082 seconds with 17 issues.`
  `BarUITests`: `testTheBarFitsTheScreen` `passed (17.527 seconds)`; `testTheBarFitsTheScreenAtTheLargestSize`:
  `XCTAssertGreaterThanOrEqual failed: ("-1.3333333333333384") is less than ("9.0") - Line style at
  (-1.3333333333333384, 523.0, 46.0, 38.0) within 9 of the window's left (bar (0.0, 518.0, 402.0, 48.0): …; Hide
  keyboard (365.3333333333333, 523.0, 38.0, 38.0))`.
- **Green** (`2136af89`). `BarFitTests`, `FormattingBarTests`, `BarAccessTests`, `LineStyleMenuTests`,
  `InsertBlockTests`: `✔ Test run with 46 tests in 6 suites passed after 13.695 seconds.`; all of
  `DaythreadEditorTests`: `Test run with 771 tests in 58 suites passed after 322.095 seconds with 1 known issue.`;
  `swift test` in the editor package: `✔ Test run with 79 tests in 9 suites passed after 0.059 seconds.`; the Catalyst
  build `** BUILD SUCCEEDED **`; `BarUITests`, the whole class: nine passed (`testTheBarFitsTheScreenAtTheLargestSize`
  `(26.348 seconds)`), `testTheBarLooks` skipped (on request), `** TEST SUCCEEDED **`. The cost rule:
  `a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once` and `show` are unchanged;
  `a_keystroke_chooses_no_layout` (three keystrokes, `layoutChoices` unchanged) and
  `the_layout_is_chosen_when_the_width_changes` (a layout pass at the same width chooses nothing, 402 to 375 chooses
  once) pin the new rule.
- **The tests' rule for "uncut".** Hosted: everything the toolbar draws under its full-width hosting layer (the
  capsules, the buttons, their symbols) lies at least 4 points inside the window's sides, so the capsules themselves
  are checked. On the real screen XCUI sees only the buttons: each at least 9 points inside (the capsule's 5 plus 4).
- **Left to the hand checks:** a phone narrower than 402 points (this simulator is the only one allowed): the layouts
  at 375, 390 and 393 are proven hosted only; landscape and a resized window were not seen.
- **Part B, the looks** (`testTheBarLooks`, on request; `tests/evidence/native-phase-1f4/` and its README): run
  2026-12-12 02:41 to 02:46 MST, `passed (277.602 seconds)`, `** TEST SUCCEEDED **`; twelve shots, the bar, Aa's menu
  and the `/` list from `+`, at the default and the largest size, light and dark. In every shot the toolbar was at
  `(0.0, 518.0, 402.0, 48.0)`, the keyboard's top at 583, the seven buttons from `Line style (11.0, 523.0, 40.0, 38.0)`
  to `Hide keyboard (353.0, 523.0, 38.0, 38.0)`. **A finding:** at the largest size Aa's menu (the system's, not capped)
  draws its items 126 points tall and opens scrolled to `Body`, nearest the bar: only `Heading 2`, `Heading 1` and
  `Body` are drawn, and `Bullet`, the checked one, is neither drawn nor in the accessibility tree. The first run failed
  on that (`XCTAssertTrue failed - Aa's menu shows no Bullet, largest-light`); a swipe on the menu to scroll it landed
  on the keyboard (`Failed to swipe down CollectionView at {{8.0, 154.0}, {370.0, 874.0}}`), so the test asserts the
  drawn items are a run of the menu's order from `Body` and that `Bullet` is the only one checked where drawn (all
  eight drawn at the default size). Whether the menu should show the line's style at that size is for Brian. Also seen:
  while Aa's menu is open the `[Aa +]` capsule is not drawn.
- **The bite** (not committed; `git diff` clean after): `accessory(for:)` returning `nil`, the looks run:
  `BarUITests.swift:432: error: -[DaythreadUITests.BarUITests testTheBarLooks] : XCTAssertTrue failed - no bar,
  bar-default-light`, `failed (19.968 seconds)`, `** TEST FAILED **`.
- **The controller's rulings for this task**, in their words. "P16: the bar shows all its items uncut with at least
  4 pt clear at each side at window widths 375, 390, 393 and 402 pt at every text size; remedies in order: a text-size
  cap, fewer capsules, the small scale. P27: Aa's menu at the largest text size is left as the system draws it (three
  rows visible, opened at Body, the checked row reached by scrolling); cost if wrong: at AX5 the line's style is not
  seen without a scroll. P28: nothing is cut at 320 pt and at 347 pt either (Display Zoom's widths), with the same
  4 pt clear each side. If all seven fit 320 pt with 4 pt clear by the system toolbar's own means: do that below
  368 pt. If they cannot: below the width where seven fit, the bar shows five: Line style, Insert block, Outdent,
  Indent, Hide keyboard, and leaves out Undo and Redo (the system's own undo gestures, shake and the three-finger
  swipe, still work there, and the hardware keys). This is the one case where items are left out." (P28 promotes the
  review's Minor 1: below 368 points the bar was cut, -20 to 340 at a 320-point window.)
- **Fix round 1, P28 measured first** (a hosted probe, not committed): the seven in one capsule, laid out in a window
  of 320, 347, 360 and 375 points at L, regrouped and re-imaged after the first layout. Natural width, points:

  | The seven in one capsule, by | width drawn | clear at 320 | at 347 | at 360 | at 375 |
  |---|---|---|---|---|---|
  | small scale (as built) | 360 | -20 | -6.33 | 0 | 7.67 |
  | small scale, `.light` or `.ultraLight` weight | 360 | -20 | -6.33 | 0 | 7.67 |
  | `pointSize: 11`, small scale | 360 | -20 | -6.33 | 0 | 7.67 |
  | small scale, each item's `width` 30 or 38 | 360 | -20 | -6.33 | 0 | 7.67 |
  | small scale, a `fixedSpace(0)` or `fixedSpace(-8)` between items | 408 | -44 | -30.33 | -24 | -16.33 |
  | medium scale | 369.33 | -24.67 | -11 | -4.67 | 3 |
  | five, medium, one capsule `[Aa + out in hide]` | 265.33 | 27.33 | 41 | 47.33 | 55 |
  | five, medium, `[Aa + out in] [hide]` | 270 | 8 (spread) | 8 | 8 | 8 |
  | five, small, one capsule | 256 | 32 | 45.67 | 52 | 59.67 |

  The buttons stay 38 by 38 with the system's spacing whatever the symbol, and a fixed space only widened the bar (by
  8 points a gap, whatever its width), so one capsule of seven is never under 360 points: the seven fit from 368 only. **The
  branch taken: five below 368 points**, `[Aa + outdent indent] [hide keyboard]` at the medium scale (`BarLayout
  .fiveItems`, 270 wide, read in a 200- and a 240-point window; it fits from 278), keeping hide keyboard apart as every
  other layout does. `BarLayout.fitting` takes it when no layout of seven fits. `show` still sets Undo's and Redo's
  state while they are out of the toolbar; VoiceOver then reads five.
- **Fix round 1, the widths the real keyboard lays the accessory out at** (a probe, not committed: the accessory's
  `layoutSubviews` and `chooseLayout` logged into the toolbar's accessibility identifier, read by a UI test on the
  screen: `Long walk` focused first, then `Slept well`, Hide keyboard, `Long walk` again). Printed:
  `L402.0/w402.0/UITextEffectsWindow C402.0->fourCapsules#1 L402.0/w402.0/UITextEffectsWindow` after the first focus,
  and at the end `… L402.0/w402.0/UITextEffectsWindow` six layout passes in all, every one at 402 in the keyboard's
  `UITextEffectsWindow`, one layout chosen (four capsules), no symbols swapped. The real keyboard never laid it out at
  the 320 points it is made at. The accessory now chooses only when it is in a window (`layoutSubviews`, `window !=
  nil`), from its own width there (the keyboard's: the window's); `the_first_show_chooses_once_from_the_window_s_width`
  pins it: laid out outside a window at 320 it chooses nothing and the symbols stay medium, then in a 402-point window
  one choice, four capsules, medium symbols.
- **Fix round 1, the review's Minor 4**: `a_regroup_keeps_each_item_s_state_and_402_restores_the_four_capsules`: from
  402 through 393, 390, 375, 347 and 320, Outdent turned off stays off (the item and its drawn control), Indent stays
  on, Undo on and Redo off stay so; Undo off and Redo on are shown at 320 (both out of the toolbar), and back at 402
  the seven are in four capsules at the medium scale, Outdent, Undo and Redo drawn as last shown. The fit test asserts
  at each width the items shown, their order, the capsules and the symbols' scale (`expected(at:)`).
- **Fix round 1, the review's Important 1**: the Aa-menu looks now run `checkTheBar` with the menu open (the seven
  labels in order, the toolbar inside the window, its bottom at most 0.5 above the keyboard's top). XCUI lists all
  seven with the menu open, though the `[Aa +]` capsule is not drawn: printed in every look, `the look
  aa-menu-default-light: XCUI lists ["Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide
  keyboard"]`, the same at each size and appearance; bar `(0.0, 518.0, 402.0, 48.0)`, keyboard top 583. The bite (not
  committed; `git diff` clean after): the toolbar moved 600 points down when Aa's menu opens, the looks run:
  `BarUITests.swift:441: error: -[DaythreadUITests.BarUITests testTheBarLooks] : XCTAssertTrue failed - the bar (0.0,
  1118.0, 402.0, 48.0) outside the window (0.0, 0.0, 402.0, 874.0), aa-menu-default-light`, `failed (40.134
  seconds)`. The four Aa-menu pictures were not taken again: the flow shows the same screen.
- **Fix round 1, red** (`e368c719`, on the merged head `d9c32f8f`): `BarFitTests`, 42 issues, as printed, e.g. `✘ …
  width → 320.0, category → … "UICTContentSizeCategoryL") at BarFitTests.swift:145:9: Expectation failed:
  toolbarNow.labels == wanted.labels`, then `:146:9 buttons.count == wanted.labels.count`, `:147:9
  toolbarNow.capsules == wanted.capsules`, `:148:9 symbolsAre(…)`, `:152:9 left >= 4`, `:153:9 right >= 4`
  (`BAR-FIT 320 … 7 items in 1 drawn -20.0...340.0`); the same six at 347 (`drawn -6.33...353.67`) and 367 (`drawn
  3.67...363.67`), at L and AX XXXL; `the_first_show_chooses_once_from_the_window_s_width`: `:191:9 Expectation
  failed: shownBar.layoutChoices == 0`, `:192:9 symbolsAre(.medium, in: shownBar)`, `:199:9 shownBar.layoutChoices ==
  1`; `a_regroup_…`: `:218:11 Expectation failed: buttons.count == Self.expected(at: width).labels.count` (at 347 and
  320). Also, once: `a_keystroke_chooses_no_layout` at `:261:9 Expectation failed: screen.wait { … layoutChoices > 0
  }`; it passed in every run after (the green suites and all of `DaythreadEditorTests`), and on the base before; not
  explained. `✘ Test run with 6 tests in 3 suites failed after 15.932 seconds with 42 issues.` (the probe's suite in
  the same run).
- **Fix round 1, green** (`5205b3c4`): `BarFitTests` (`BAR-FIT 320 … 5 items in 2 drawn 8.0...312.0`, 347 `8.0...339.0`,
  367 `8.0...359.0`, 369 `7 items in 1 drawn 4.67...364.67`, the rest as before) with `FormattingBarTests`,
  `BarAccessTests`, `LineStyleMenuTests`, `InsertBlockTests` and `BarCostTests`: `✔ Test run with 57 tests in 7 suites
  passed after 15.647 seconds.`; all of `DaythreadEditorTests` on the merged tree: `Test run with 782 tests in 59
  suites passed after 322.086 seconds with 1 known issue.`; the Catalyst build `** BUILD SUCCEEDED **`; `BarUITests`,
  the whole class: `Executed 10 tests, with 1 test skipped and 0 failures`, `** TEST SUCCEEDED **`; `testTheBarLooks`
  on request: `passed (292.887 seconds)`, `** TEST SUCCEEDED **`.
- **Fix round 1, the notes**: `native-system.md`'s thresholds now the code's (390.34, 377.34, 368 and the five below);
  the Dynamic Type "As built" note in `native-phase-1.md` names P16, P27 and P28 and its run-on sentence is two; the
  constant `drawnFrames` in `BarFitTests` is `drawn` (no other constant in `BarFitTests` or `BarUITests` takes the
  name of a function its initialiser calls inside `#require` or `XCTUnwrap`; `BarUITests` has `let document = try
  await server.document(of:)` and `let runs = try Self.runs(…)` in a polling closure, outside them, left); the
  evidence README says what the Aa-menu shots were checked for, that the menu covers `Long walk`, and that the tops of
  `Notes` show crisp under the bar at the largest size.

### Task 12

### Fix wave
