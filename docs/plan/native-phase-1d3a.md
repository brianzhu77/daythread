# Native app, phase 1d.3a (The screen made smaller, and the events rows): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On any day page the app draws, the day's events are rows of the page's list under its `Events` heading (or,
with none, after the carried to-dos and brought lines under a quiet `Events` label), each with its time, its title and
where its line is; a tap goes to that line, on this page or on another day's, scrolled a third of the way down and
tinted for a moment; the strip's events line lands on the first of them. Every guest row tapped as a whole answers a
press with the system's list highlight. And first, the day screen gives up the two pieces it has grown: the hold of
suggestions (`SuggestionHold`) and the composing of the page's guest rows (`DayGuests`), behaviour unchanged.

**Architecture:** The web moves the events rows' pure words (`rowsFor`, `eventsAnchor`, `rowTime`, `backLabel`,
`sectionTitleOf`) out of `event-rows.tsx` into `event-words.ts`, and the fixture script writes `events/rows.json` and
`events/targets.json` (Task 1, its own pull request). The day screen's hold and guest composing move into two values in
`DaythreadUI` with tests of their own (Tasks 2, 3). The editor's list lets a guest with a tap take the list's own
highlight (Task 4, checked first on the simulator), gains a scroll position, a scroll to a guest and a tint (Task 6),
and two more guest looks (Task 7). The Core reads each event's holder's to-do and section in the walk the index already
makes, resolves a line as the web's `resolveLine` does, and works a day page's events rows out from the index alone
(Task 5). The day screen composes the rows through `DayGuests`, on every day page (Task 8), and answers their tap and
the events line (Task 9). The cost is measured (Task 10), the slice is seen on the simulator (Task 11), and he checks it
on his data (Task 12).

**Tech Stack:** As 1d.2b: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest; SwiftUI for `DayFactsView`
only. TypeScript only in Task 1's files.

**Spec:** `docs/design/native-phase-1.md` §14, the half §14.11 calls 1d.3a: §14.2 (the two values), §14.3 (the press),
§14.7 (the events rows), and of §14.8 and §14.10 the parts named for them. Behind them §12.4 (the events line), §13.5
(guest rows), §11.5 (the notice). The builder's check with the rulings §14 now holds is
`/Users/dogrod/Developer/daythread/.claude/worktrees/zealous-jones-f129d4/.superpowers/sdd/native-phase-1d3/builder-check.md`
(outside the checkout). The plans of 1d.2a and 1d.2b (`docs/plan/native-phase-1d2a.md`, `docs/plan/native-phase-1d2b.md`)
record what exists: their Global Constraints, Corrections, "Cost, measured" and "Decisions made while building" bind
here too. Where any of these disagrees with the code, the code wins.

**Needs on the branch before Task 2 is built:** the lookup fix (reviewed, on the integration branch:
`TodoIndex.task(_:)` at `TodoIndex.swift:205`, the first to-do of an id by code units; the index handed to
`BlockRows.rows(…, index:)` at `BlockRows.swift:30`; the typing fixture's to-dos last). Task 5 and Task 8 consume
`TodoIndex.task(_:)`.

**Status (2026-11-29):** Tasks 1 to 11 built, with the whole-branch review's fix wave; the events rows seen on the
simulator against the seeded morning server (`MorningUITests`, screenshots in `tests/evidence/native-phase-1d3a/`); the
cost measured ("Cost, measured"). Task 12 (his data) is Brian's, by hand.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. Exempt here: Task 1 (the web: its files are
  the expectations later tasks fail against), Tasks 2 and 3 (code moved unchanged, then tests of what it already does:
  each new test is seen to fail once against the rule it pins turned the other way, and that change is not committed),
  Task 10 (a measurement), Task 12 (his checks), and within Task 4 the simulator check (a look, recorded).
  **A red commit that does not compile is the accepted form of red in the Swift packages here**: the tests name what
  does not exist yet, and the task's `feat(native)` commit follows before anything else is built on the branch.
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names
  are the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never
  imports UIKit. **`DayFacts` holds strings and ids only: nothing of UIKit or SwiftUI.** Nor do `DraftView`,
  `DraftLine` and `DraftTicket`. Nor do `EventRows` and `LineTarget`. `SuggestionHold` and `DayGuests` import no UIKit
  (Foundation, the Core and the editor's `GuestRow` value).
- **The editor knows nothing of drafts.** `DaythreadEditor` gains no word, type or rule about a draft, a suggestion or
  `N more open`: it draws guest rows the host describes, and the words VoiceOver reads come from the host. Nor of
  events: an events row is a guest with a leading text column, a small text with a symbol, inks and a tap; the label
  row a guest of the label kind.
- The server stays the authority. **The only change under `src/` is Task 1's**, and it changes nothing the web shows.
- Nothing predicted is stored as the server's, and **a row action or a strip action is never drawn ahead**: it is
  sent and waited for. Nor is a draft's decision, nor `N more open`'s `plus`. (1d.3a sends no new command.)
- **An action never sends while the page it writes has a draft** (§11.4 step 3).
- **An Undo is never shown that the app already knows the server would refuse** (§11.5).
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under, and is not sent under another.
- **The strip's facts are read when a state is drawn, never on a keystroke** (§12.1's anti-goal). So is `DraftView`,
  so are the guests, and so is the hold's decision. **Nothing new on the keystroke path**: a keystroke compares the
  lines' ids, never the list's items or the guests; the one thing a keystroke does on the day screen is the host
  noting the time (`DocumentViewController.onTyped`), with no timer, redraw or read. So are the events rows, their
  words, their places and their targets: worked out when a state is drawn, never on a key.
- **Nothing on a keystroke's path, and nothing per row when a state is drawn, searches `workspace.tasks` or
  `workspace.pages` from the first**; a new reading goes through `TodoIndex` (the lookup fix, `claude/native-lookup-t1`:
  `TodoIndex.task(_:)` is the first to-do of an id, by code units). After that fix the budgeted typing medians on this
  Mac read about 8.2 ms (300 lines) and 3.5 ms (10 lines); the limits stay 10.56 and 4.01.
- A keystroke awaits nothing. While a text view holds marked text, its row is not reconfigured, reloaded or changed
  from outside (the input-method rule of §10.4), and is never taken out of the list.
- Never rely on the order in which an actor's published state and the return of the call that published it arrive:
  count or version it (`SyncState.published`).
- Anything that waits and may be cancelled uses `SyncEngine.sleep` (`Task.sleep(nanoseconds:)`), in code and tests.
  The hold's wait is injected (`holdSleep`), and so is the tint's (`tintSleep`, the same `Task.sleep(nanoseconds:)`
  form, Task 6), so tests drive them.
- "Today" is the app's today (`AppModel.today`, the workspace's time zone), never the device's clock. "Now" is the
  model's clock (`AppModel.now()`), which tests set.
- Every on-screen string is one of §11's, §12's, §13's or §14's, verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). SwiftUI is
  used for `DayFactsView` only; the page's list stays UIKit and is not touched by it. **The native UI mirrors the web's
  phone layout, rebuilt with native components; controls are quiet; no layout is invented.** A translucent or floating
  thing, and anything at the largest text size, is judged on the simulator's real screen (screenshots a person looks
  at), not on an offscreen render.
- `SchemaV2` of the local store does not change. Nothing of the hold, the fold, a pending jump or a tint is stored.
- **What 1d.3b needs stays possible** (one line each): the menu of days needs nothing of 1d.3a (a Core reading and a
  `UIMenu` built in the UI); `snooze-draft` needs `Acted`'s `.reopen` ticket kept as it is and `ActionOrigin` open to a
  `.notice` case; `move-draft` needs `DayGuests.Meaning` open to a case for a menu's item (`DayGuests` owns reading a
  guest's report back, Task 3); the notice's second control needs `Notice` and `NoticeView` changed by nothing here but
  the new 4-second kind (Task 9); the guest's menu button needs `GuestRow.Action` kept a struct and the small text
  where the spike of §14.6 found it can stay (`secondaryAttributedText`; 1d.3a moves nothing).
- **1d.3b's menu button relies on a guest's small text being ONE attributed string in the content configuration's
  `secondaryAttributedText`, to whose end it may append** (an invisible attachment, found through
  `UIListContentView.secondaryTextLayoutGuide`): Task 7's symbol goes at the START of that string, and nothing of
  Task 7 puts the small text anywhere else or splits it.
- **The Editor's on-screen tests wait with `Screen.wait` (`ScreenFixtures.swift`), which counts the run loop's own
  passes and never ends on a held one; a test never reads a position right after a fixed number of seconds by the
  clock. A block given to the main queue is not served by a run loop turned from inside a main-actor job: what a test
  schedules for 'a later turn' goes on the run loop (`RunLoop.main.perform`, a timer).**
- Never start anything on, or point a test at, port 3000, and never read `.daythread-local/`. Never set a model
  variable (`OPENROUTER_API_KEY`, `OPENROUTER_MODEL`, `OPENROUTER_BASE_URL`) for a server a test starts: `ui-test.sh`
  removes them from every server's environment, and that stays. Simulator: only `name=iPhone 17,OS=26.5`,
  never launched against production. Screenshots are of seeded data only. **Every `xcodebuild` invocation (a build, a
  test, `ui-test.sh`) runs inside the simulator's lock**: before it `until mkdir "$SIM_LOCK" 2>/dev/null; do sleep 10;
  done`, after it (pass or fail) `rmdir "$SIM_LOCK"`, with
  `SIM_LOCK=/private/tmp/claude-501/-Users-dogrod-Developer-daythread--claude-worktrees-zealous-jones-f129d4/2613d5df-9c23-4c3a-8789-11b015fa9fe2/scratchpad/ctl/sim.lock`
  (two `pgrep` waits started runs in the same second three times on 2026-11-29). The one simulator is shared; a typing
  measurement counts only from a run during which no other build ran. `-project` and
  `-derivedDataPath` are absolute paths. **A UI test puts no wait, scroll or screenshot before a step that must happen
  while a notice shows.**
- **An async `@MainActor` teardown block in a UI test hangs the run when the test fails: end the app in a synchronous
  block of its own and talk to the server from a nonisolated one** (`DraftUITests`' `endTheAppFirstWhenDone` is the
  pattern).
- **A UI test that types leaves the page as it found it and waits for the server to hold it so.**
- **Tests wait with `soon` / `eventually` (`native/Tests/DayScreenFixtures.swift`), which count the main actor's time;
  never a fixed sleep for "one turn".**
- **`SyncState.workspace` is the drawn workspace (outbox ticks and drafts on it): a test waits for the state that ends
  the sequence (no draft left, or a number), never for "the to-do looks done".**
- Commit messages: `feat(native): …`, `test(native): …`, `docs(native): …`, English only, each ending with the
  Co-Authored-By line the builder's own session instructions give (this plan names no model).

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path), and each `xcodebuild` and `ui-test.sh` run inside the
simulator's lock (Global Constraints):

- **Web:** `npm test`, `npm run typecheck`, `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`.
- **Core / Sync:** `cd "$ROOT/native/Packages/DaythreadCore" && swift test`; the same in `DaythreadSync`.
- **Editor on screen:** `cd "$ROOT/native/Packages/DaythreadEditor" && xcodebuild test -scheme DaythreadEditor
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/editor"
  -only-testing:DaythreadEditorTests/OnScreen/<Suite>`; without `-only-testing` for the whole suite.
- **App unit tests:** `xcodebuild test -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath "$ROOT/native/DerivedData/app"
  -only-testing:DaythreadTests/<Suite>`; `-only-testing:DaythreadTests` for all of them.
- **Mac Catalyst:** `xcodebuild build -project "$ROOT/native/Daythread.xcodeproj" -scheme Daythread
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath "$ROOT/native/DerivedData/catalyst"
  CODE_SIGNING_ALLOWED=NO`.
- **UI tests:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/<Class>`.

Pass means: `** TEST SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and, for `swift test`, `Test run with N tests passed`
with no `failed`; for `npm test`, `# fail 0`; for `--check`, exit 0 with no file listed as changed.

### The strings this slice shows

| Where | Words | Source |
|---|---|---|
| The label row, when the page has no top-level `Events` heading | `Events` (footnote, secondary colour; VoiceOver reads it as a header) | `event-rows.tsx` (`event-rows-label`), §14.7 |
| An events row's time | `10:30 AM`, `3:00 PM`, `12:00 PM`, `12:15 AM` (always the minutes), and `All day` (tertiary colour) for an event with no time | `rowTime` (Task 1), §14.7 |
| An events row's title | the line's words; `Untitled event` (tertiary colour) for none; secondary colour when the chip is on this same page | `EventRows` (`is-here`, `is-untitled`) |
| An events row's place, after the `arrow.turn.down.right` symbol (the web's line-link icon) | `Thu, Oct 22 · Notes`, `Thu, Oct 22` (another day page, with and without a section); `Trip notes`, `Untitled` (a page that is not a day page); `in Notes`, `on this page` (this page) | `backLabel`, `displayPageTitle` (Task 1) |
| An events row for VoiceOver | `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`; a button when it has a tap; no word before it | §14.7 |
| The notice when a tap finds no line | `Couldn't find that line` (ASCII apostrophe), 4 s, no button | `line-ref-chip.tsx`, §14.7 |
| The events line | its 1d.1 words, unchanged; now a button (with the chevron) whenever today's live page is drawn | §14.7 |
| Kept | every string of 1d.2a's and 1d.2b's tables, unchanged | 1d.2a, 1d.2b |

The middle dot is U+00B7 everywhere.

## Corrections to the spec made by this plan

- **`event-words.ts` exists since 1d.1** (`shortTime`, `eventsHeading`, `eventsLine`): §14.8's five functions join it;
  `event-rows.tsx` imports them and re-exports `rowsFor`, `eventsAnchor` and `rowTime`, so `page-editor.tsx:81` is
  unchanged.
- **`displayPageTitle` is in `page-title.tsx`, which imports React** (`backLabel` calls it): it moves to a new
  `src/components/page-title-words.ts`, and `page-title.tsx` re-exports it, so no other importer changes.
- **`events/cases.json` is not touched**: `EventTests.events_are_the_webs` pins its 14 cases and builds each expected
  `DayEvent` with the memberwise call `DayEvent(id:title:date:time:pageId:lineId:)` (`EventTests.swift:10`). So
  `taskId` is a stored property of the struct with an **explicit** initialiser whose last parameter, `taskId: String? =
  nil`, defaults (a `let` with no default gives no defaulted memberwise parameter); every case's chip (none is in a
  to-do row) reads nil. The rows' cases are a new file.
- **`Fixtures.cases(_:)` reads arrays only** (`Fixtures.swift:166-168`): `events/rows.json` is an object (`times`,
  `cases`), so Task 5 adds `Fixtures.object(_:)` beside it.
- **`DayRowPlace` is not a third copy**: the web's `dayRowInsertIndex` (`editor-document.ts:170-182`) and
  `planningEndIndex` (`day-draft.ts:229-234`) give the same index, and `EventRows`' own-section scan is
  `planningRange`'s heading loop. Task 5 gives `DraftPlanning.end` and `range` a to-do predicate and calls them from
  the events rows; the draft's shared cases prove them unchanged.
- **The section, the holder's page date and its page's title are kept by the index beside the events**
  (`TodoIndex.linePlace(ofEvent:)`, Task 5), not on `DayEvent`: the web's `DayEvent` has no section, and the Core's
  event tests compare whole values.
- **The web's rows pass `e.line` alone to `LineRefChip`** (no `taskId`), and `resolveLine` finds the to-do by reading
  the line's row; the app takes the to-do from the walk (`DayEvent.taskId`). The same answer; the app reads no page.
- **`EventRows.of` takes the page's blocks, not the page** (§14.8 writes `EventRows.of(page:in:index:)`): the rows are
  placed on the words the guests are placed on, which are his when his typing is ahead of the state
  (`DayViewController.edit`, `mine`). "Parses no page" (§14.7) means no other page: the page shown is parsed once per
  state for the guests' places, as it is today for the suggestions (`placedGuests`).
- **An events row's target is resolved by the index alone** (`TodoIndex.target(ofEvent:)`, which takes no workspace and
  so cannot read or search a page), at composing and at the tap: the line is one the index's walk met holding the
  chip, on a live page whose kind and date the walk knew (`linePlace(ofEvent:)`); a to-do's rows come from the index.
  The general `LineTarget.resolve(in:index:)`, for any target, shares the to-do path and parses pages only on its line
  path (the shared cases' plain, moved, trashed and gone lines); no per-row search of `workspace.pages` is made when a
  state is drawn.
- **At the tap the event is read again by its id** (`TodoIndex.event(_:)`, by code units) from the index of the
  workspace drawn then, and its target resolved from that (§14.7's "resolved again"): the web draws its rows again
  from the workspace on every change, so its target is always the current holder. An event no longer in the index
  reads `Couldn't find that line`.
- **The index's rows of a to-do are on live pages only** (no Trash, no template, no draft: `TodoIndex.isLive`); the
  web's `rowsOf` also holds rows on a page in Trash and on the day template. The answers differ only where neither leads
  to a tap the app offers (the app taps only a live day page); a to-do whose only row is in Trash resolves alike
  (`events/targets.json` pins it).
- **The resolve sorts the index's rows as the web does with the rows' place in the index's list as the last key**:
  Swift's `sort` is not documented as stable, and the web's comparator answers 0 for two rows of one page in document
  order and for two pages of one kind in stored order.
- **"Where his rows' words start" (§14.7) is read as a to-do row's words column** (the web indents its rows by
  `--event-rows-indent: 45px`, its rows' text column, past the box): the time column and the label row start where a
  to-do's words start. Task 1's look confirmed it on the web's phone layout (b575a40b, `task-1-report.md`): a to-do's
  words at 65 px, a paragraph's at 20, the label at 65 too, the time column 76 px wide and the title 8 px after it.
- **At one position the draft's rows come before the events rows** (§14.7 says the events come first): Task 1's look
  of the web's phone layout drew the to-dos, the suggestion, then the `Events` label and the events rows. The app
  follows the web: at one position the suggestions, then `N more open`, then the `Events` label and the events rows.
- **The place's symbol is `arrow.turn.down.right`** (§14.7 says `arrow.up.right`): the web's line-link icon is a
  corner-down-right arrow, seen in Task 1's screenshot (the controller's ruling).
- **The place's ink is the tertiary colour** (§14.7 is silent; the web's `.line-ref-where` is `--ink-3`), its symbol
  too.
- **Two of the web's values the Core reproduces** (`fixtures/core/events/rows.json` as the web wrote it): a chip in a
  heading line is in its own section, worded as `inlineText` words a chip with no page date (`Wed, Nov 25 · Standup with
  Lu @Nov 26, 2026 10:30am`), so the Core's section title is `InlineText.plain(_:pageDate: nil)`'s; and a later day's
  page with a heading and no to-do row anchors after its first heading (`afterId: "h0"`, `dayRowInsertIndex`), not at
  the top.
- **A title on this page that has no words is in the secondary colour, not the tertiary** (the web's
  `.day-event.is-here .day-event-title` outranks `.day-event-title.is-untitled`).
- **The time column is as wide as the wider of `12:00 PM` and `All day` at the text size** (§14.7 names `12:00 PM`):
  `All day` sits in the same column, and is not to be cut at any size.
- **The host's `widest` names `12:00 AM` too** (found building Task 7): with tabular figures every time of one half of
  the day is as wide as `12:00` of it, but `AM` is wider than `PM` in the system font (`10:30 AM` measured 76 points at
  the default size, `12:00 PM` 75), so with `12:00 PM` and `All day` alone a morning row's column widened by a point
  and its title stood out of line. Task 7's tests pass `["12:00 AM", "12:00 PM", "All day"]`; Task 8 passes the same.
- **At the accessibility sizes the time is above the title** (the column would leave the title one letter wide; the
  controller's ruling on Task 7): from the threshold at which a guest's buttons go under its words, the time is on a
  line of its own, starting where a to-do's words start, and the title and the place take the whole words column.
- **The events line is a button whenever today's live page is drawn**: the screen says so (`DayFactsModel.eventsGo`,
  Task 9), and `DayFacts` and its shared cases do not change (`eventsHeadingId` stays the fallback's target).
- **The events line's fallback to the `Events` heading stays 1d.1's** (the heading at the top, animated), as §14.7's
  "as now" says; the web's `TodayEvents` puts the heading a third of the way down and tints it too.
- **The jump's scroll is not animated** (§14.7 is silent): the web's `scrollBy` is instant, and only the unanimated
  `scroll` is exact (`DocumentViewController.scroll(toRow:)`'s doc).
- **"A third of the way down what the list shows" does not count the keyboard**: the area is the list's frame under its
  top inset and above its bottom safe area. A row's tap puts the keyboard away first, and the events line leaves it
  as 1d.1 does; on a phone in portrait the third lies above the keyboard.
- **A jumped row is kept where the jump put it through the header's later layouts until he scrolls** (§14.7 is silent;
  found reading `DayViewController.stripHeightChanged`): another day's strip changes height on the run loop's next turn
  after its draw, which would move the row off its third. The list keeps it as it keeps the typed line
  (`headerDidChange`), until a drag, another scroll, or another page.
- **`Couldn't find that line` is a notice kind of its own**, `Notice.Kind.notFound`, 4 s and no button (the kinds have
  `undone` for 4 s, whose name would mislead).
- **A row's tap commits his composition and puts the keyboard away** with `view.endEditing(true)` after
  `document.commitComposition()`; the editor gains no call for it.
- **`SuggestionHold.cameBack` and `visitEnded` take today** (and whether a copy is shown): the hold's visit is checked
  against today (`DayViewController.swift:479-485, 1749`), which §14.2's signatures leave out.
- **`SuggestionHold.draw` answers `.everything` or `.held(keepingMoreOpen:)`**: the branch of today's `letThrough` where
  suggestions are ready but none can be placed reads as one of these two, with nothing withheld, so no third answer is
  needed.
- **`withheld` moves to `DayGuests` in Task 3**: in Task 2 it stays on the screen, which composes as today.
- **The press check (§14.3, "the first task of 1d.3a") is numbered Task 4**: it touches only the editor and can start
  first, beside Task 1; Tasks 2 and 3 touch only the day screen.
- **The tap recognizer goes, `GuestRowCell.rowWasTapped()` stays** as the one entry a press ends in (the list's
  selection, or the fallback's tracking, calls it), so the app's tests that call it (`DraftMoreOpenTests.swift:192,203`)
  are unchanged; `GuestTapTests`' helper `tap(_:at:)` (`:85-91`, used at `:115`, `:146`, `:151`, `:218`, `:227`, `:317`)
  drives the chosen path instead.
- **The list's delegate object (`ListTouches`) is made on both of Task 4's paths** (the list has no delegate today:
  nothing in `DocumentViewController.swift` sets one): on the fallback it answers no highlight and no selection, and it
  is where Task 6 hears a drag begin.
- **The Xcode project is not edited for a new test file**: `Tests`, `UITests` and `App` are file-system-synchronized
  groups.
- **Tests that need another file's `private` fixtures get them moved, unchanged, into a namespace of a shared fixtures
  file** (`DraftFixtures`, `EventFixtures`): a module-level helper of the same name as a file's `private` one would be
  ambiguous there, so the files they come from keep their names as `private` one-line aliases of the moved ones; no
  assertion changes.
- **The events rows are composed for the page the list is handed through `edit`**: a day's live page. None on the
  stand-in page of a day being made, on a day without a page, or on a page in Trash (§14.7).
- **The typing fixture already holds two or three chips dated today** (`chipsToday: 3` at `TypingFeelTests.swift:317-318,
  363-364`, `chipsToday: 2` at `:1193`): from
  Task 8 they are events rows on the typed page, so the feel test's "no guest" checks (`:515`, `:557`) read "no
  suggestion and no fold" (only `event:` and `events-label` guests). The old fixture on the new code is Task 10's first
  measurement.
- **The 1d.1 hosted test `with_no_events_heading_the_events_line_is_not_a_button`** (`DayFactsActionTests.swift:782`)
  is rewritten in Task 9: its page now has an events row (the chip is on this page, under no heading), so the line goes
  to the label.
- **The morning server's seed (3743)**: `Lunch with Kathy` is the all-day row (§14.10's "an all-day event"); the three
  new chips are timed after 10:30, so the events line keeps its first two and reads `+4 more` where it read `+1 more`
  (`MorningUITests.swift:10, 98, 308, 309`). And the day after tomorrow gains a page with its `Events` heading taken
  out and a chip dated that day, so the label row is seen on the simulator (beyond §14.10's list; it adds no event to
  today); the test reaches it through the calendar, since `Next day` is off on today (`DayContent.swift:33`).
- **The typing budget's "skipped suggestion with `Another day`"** (§14.10) is 1d.3b's: 1d.3a measures twenty events
  rows.
- **`DayFactsViewTests` gains a scroll, and no assertion changes** (found building Task 8): `AllThree`'s yesterday holds
  `Lunch with Kathy`, all day today, so today's page draws its events row under `Events`, and on the 874-point window
  `Notes` (the page's last line) moves under the window's bottom. The seven tests that type into it or read it
  (`the_facts_are_not_worked_out_on_a_keystroke`, `typing_builds_no_index`, `a_state_his_words_are_ahead_of_builds_one_index`,
  `a_merge_builds_the_states_index_and_the_merged_pages`, `the_strip_takes_the_headers_width_inside_the_rows_margins`,
  `the_line_being_typed_stays_when_the_strip_changes`, `the_line_being_typed_stays_when_the_fold_opens_and_closes`)
  first scroll the list no further than it takes to bring `Notes` on screen (`notesOnScreen`, to the list's bottom),
  so the strip stays above it where they measure the line under it.
- A correction found while building is written here with its reason before the code that follows it.

## Questions the plan raised (decided; the controller may overrule any)

Each names the option taken, the other, and what it costs if wrong.

1. **Settled: the small text of a guest stays the content configuration's `secondaryAttributedText`.** The spike of
   §14.6 found the menu button can be had with it there (an invisible attachment at its end, through
   `UIListContentView.secondaryTextLayoutGuide`); 1d.3a moves nothing.
2. **Settled: the time column starts at a to-do's words column**, as Task 1's look measured on the web (65 px against a
   paragraph's 20).
3. **The place in the tertiary colour** (the web's `--ink-3`); the other, the secondary of a suggestion's small text.
   If wrong: words of colour.
4. **The time column as wide as `12:00 PM` or `All day`, whichever is wider**; the other, `12:00 PM` alone (§14.7). If
   wrong: none, unless `All day` is wider at some size, when the other would cut it.
5. **The jump is not animated**; the other, animated as 1d.1's heading scroll. If wrong: a far row would land off its
   third.
6. **A third down does not count the keyboard**; the other counts it. If wrong: in landscape with the keyboard up, the
   events line could put the first row under the keyboard.
7. **The events line's fallback to the heading stays 1d.1's** (top, animated), as §14.7 says "as now"; the other is the
   web's (a third down, tinted). If wrong: one call.
8. **A jumped row is kept through the header's layouts until he scrolls**; the other runs the jump after the strip's
   layout on a later turn. If wrong: one editor rule more than needed.
9. **At the tap the event is read again by its id** from the index drawn then; the other resolves the target the row was
   composed with. If wrong: a chip moved between the draw and the tap is followed to its new line.
10. **`Notice.Kind.notFound`** for the 4-second notice with no button; the other reuses `.undone`'s time. If wrong: a
    name.
11. **Twelve tasks, not eleven**: the editor's three (press, jump, looks) are kept apart so the press (which every line's
    tap passes through) can be rejected alone, and Task 7 (the looks) apart from Task 6 (the jump).
12. **An events row's target from the index alone** (pre-flight ruling 7): `TodoIndex.target(ofEvent:) ->
    LineTarget.Resolved?`, with no workspace parameter, beside the general `LineTarget.resolve(in:index:)`; the index
    keeps each holder's page kind and date in `EventLinePlace`. The other: an index page lookup by id
    (`TodoIndex.page(_:)`) that `resolve` reads. If wrong: one more dictionary in the index, and "reads no page" pinned
    by a counter instead of by the signature.
13. **`DayGuests`' placing cache, once events are placed** (ruling 3): the key is the words (code units), the draft view
    (`DraftView` is `Hashable`) and the workspace drawn (`Workspace` is `Hashable`; the screen already compares it in
    `readDraft`) with the page id and the day. The other: the day's events from the index compared by value, which
    misses a to-do replanned (a target changes, the events do not). If wrong: a comparison of the workspace per state,
    already paid by `readDraft` on today.
14. **Fixtures moved into namespaces** (ruling 9): `enum DraftFixtures` in `native/Tests/DraftFixtures.swift` (Task 3)
    and `enum EventFixtures` in `native/Tests/EventFixtures.swift` (Task 8), the source files keeping `private` aliases.
    The other: module-level helpers in `DayScreenFixtures.swift`, ambiguous beside the files' own `private` ones of the
    same names. If wrong: longer names at call sites.
15. **"The next turn" observed through a count** (ruling 16): `DayViewController.headerLayouts` (a `private(set)` count
    of `layOutHeader` runs) for the strip's later layout; `pendingJump` internal and settable, so a test can pin the
    draw's check of a missing line alone if a state cannot be landed between the tap and the draw. If wrong: one more
    test-facing member each.
16. **Tabular figures pinned by what is seen** (scan part 3): `11:11 AM` and `10:00 AM` drawn at the time's font are of
    one width, instead of reading the font's feature settings. If wrong: a test that passes for a font whose digits
    happen to be of one width.
17. **The events are added after Task 3's composed value with its existing `adding(_:)`** (ruling 4, and the web's
    order from Task 1's look): `guests` is the suggestions, then `N more open`'s fold and rows, then the events;
    `suggestionIDs`, made by `Handed.suggestions(_:)` from the suggestions alone, is untouched by `adding`. The other: a
    `Handed(suggestions:others:events:)` initialiser. If wrong: a name.
18. **`Fixtures.object(_:)`** (ruling 1) beside `cases(_:)`, answering the file's top-level object; the other, `rows.json`
    written as two files (`row-times.json`, `rows.json` an array). If wrong: one loader more than needed.
19. **The press's predicate is `takesPress(_:)`, on both of Task 4's paths** (ruling 10): the selection path's delegate
    answers with it, the fallback's cell asks it before tracking. If wrong: a name.

## Review Focus

1. **The list's selection against the lines' own touches**: a tap in a line's words (the caret where it lands), the
   tap under the last line, a touch and hold on a line's words, a to-do row's swipe, a guest's button, a held guest, a
   line during a composition. Only a guest with a tap is highlighted, nothing stays selected, and no line's touch
   changes. Task 4 (the simulator check; `a_line_is_never_highlighted_or_selected`,
   `a_guest_with_only_buttons_is_never_highlighted`, `a_held_guest_is_never_highlighted`,
   `a_press_reports_the_tap_and_leaves_nothing_selected`, `the_keyboard_stays_with_his_line_through_a_press`).
2. **Where a tap on a to-do's chip goes**: an open to-do planned on another day, a done one, one with rows on several
   pages and none on its planned or finished day, two rows on one page, two pages of one date, the to-do gone, a
   cut-and-pasted line, a page in Trash. Task 5 (`targets_are_the_webs`, `rows_of_a_to_do_are_taken_in_the_webs_order`,
   `two_rows_on_one_page_keep_document_order`, `an_events_target_is_the_general_resolves`) and Task 9 (`a_to_do_rows_chip_goes_to_its_row_on_the_day_it_is_planned`).
3. **The anchor and the own section as his typing moves the page**: the heading renamed or removed, a line nested in
   the section, no heading (after the carried and brought rows, at the start of the page), the rows after the
   suggestions and `N more open` on one line (the web's order), a hidden fill slot, rows arriving above the line he types in. Task 5
   (`rows_are_the_webs`), Task 8 (`the_rows_follow_the_anchor_only_when_a_state_is_drawn`,
   `removing_the_heading_draws_the_rows_nowhere_until_the_next_state`, `suggestions_then_the_fold_then_the_events_on_one_line`,
   `rows_arriving_above_the_typed_line_keep_it_where_it_is`).
4. **The jump to another day**: the draw that resets the offset and dismisses the notice, the strip's later height
   change, leaving the day first, the line gone by the draw, the day with no page by then, a tap while an action is out
   or a merge is handed over. Task 6 (`a_header_change_after_a_jump_keeps_the_row_where_it_was_put`) and Task 9
   (`a_row_on_another_day_opens_that_day_and_jumps_after_its_draw`, `a_line_gone_on_another_day_says_so_after_its_draw`,
   `leaving_the_day_first_forgets_the_jump`, `that_day_with_no_live_page_shows_its_empty_state_and_nothing_more`,
   `a_tap_while_a_merge_is_handed_over_is_answered_on_the_page_drawn_after_it`).
5. **The two values changing nothing**: the hold's edges (2.9 and 3.0 seconds, a key during the hold, the background,
   midnight, leaving today, the account, a draft replaced while held, a release while his draft is behind) and the
   fold's. The screen's tests unchanged and the values' own: Task 2 (`DraftHoldTests` whole;
   `SuggestionHoldTests.a_release_while_the_list_cannot_draw_is_due_at_the_next_draw`,
   `three_seconds_exactly_is_not_held`) and Task 3 (`DraftMoreOpenTests`, `DraftSuggestionTests` whole;
   `DayGuestsTests.a_reported_action_reads_as_what_it_means`).

---

### Task 1: The web: the events rows' words in `event-words.ts`, as shared cases

**Built and reviewed** (`claude/native-1d3a-web`, b575a40b): `rows.json` holds 16 cases (these and `a day with no
events`, `anchor` null), `targets.json` 14. A follow-up may add a case (a row whose resolved day page is in Trash,
`tap: null`); Task 5's tests run every case and pin no count.

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Modify: `src/components/event-words.ts` (new exports), `src/components/event-rows.tsx` (imports them; `rowsFor`,
  `eventsAnchor`, `rowTime` re-exported, `RowsAnchor` defined from `EventsAnchor`), `src/components/page-title.tsx`
  (re-exports `displayPageTitle`), `tests/event-words.test.ts`, `scripts/export-core-fixtures.ts` (two new areas
  after the block that ends with `put('events/headings.json', …)` at `:1142-1153`; the README's list at `:2160`)
- Not this plan file: Step 4's look is reported to the controller, and the web pull request holds no plan edit.
- Create: `src/components/page-title-words.ts`
- Create (generated): `fixtures/core/events/rows.json`, `fixtures/core/events/targets.json`; regenerated:
  `fixtures/core/README.md`

**Interfaces:**
- Produces (in `event-words.ts`, each the body that is in `event-rows.tsx` today, moved unchanged):

```ts
/** Where the rows go: after the block `afterId` (null: the top of the page); `labelled` when not under an Events heading. */
export type EventsAnchor = { afterId: string | null; labelled: boolean }
/** The rows a page shows: the day's events, less any whose chip sits under this page's own Events heading. */
export function rowsFor(page: Page, events: DayEvent[]): DayEvent[]
/** Under the Events heading; with none, right after the carried to-dos and brought lines, labelled. */
export function eventsAnchor(doc: readonly EditorNode[], tasks: ReadonlySet<string>): EventsAnchor
/** "10:30 AM", "3:00 PM"; null: "All day". */
export const rowTime: (time: string | null) => string
/** The nearest top-level heading above a line, its words trimmed; '' for none. */
export function sectionTitleOf(page: Page, lineId: string): string
/** "Thu, Oct 22 · Notes", "Trip notes", "in Notes", "on this page". */
export function backLabel(ws: Workspace, page: Page | null, line: EventLine): string
```

  and in `page-title-words.ts`: `export function displayPageTitle(page: Pick<Page, 'title'>): string` (moved; `page.title
  || 'Untitled'`).

- Produces (fixtures), each value computed by the web's functions, never written by hand; the script asserts each
  case's chosen values against a literal, as the other areas do:
  - `events/rows.json`: `{ times: [{ time, text }], cases: [{ name, workspace, pageId, day, anchor, rows }] }`.
    `times` is `rowTime` of `null`, `00:00`, `00:15`, `09:05`, `10:30`, `12:00`, `12:01`, `15:00`, `23:59` (`All day`,
    `12:00 AM`, `12:15 AM`, `9:05 AM`, `10:30 AM`, `12:00 PM`, `12:01 PM`, `3:00 PM`, `11:59 PM`). In a case, `rows` is
    `rowsFor(page, dayEvents(ws, day))`, each `{ eventId, time: rowTime(e.time), title: e.title || 'Untitled event',
    here, untitled: !e.title, place: backLabel(ws, page, e.line), taskId: e.taskId ?? null, tap }`; `anchor` is
    `eventsAnchor(pageNodes(page), new Set(ws.tasks.map(t => t.id)))` when there are rows, else `null` (the web's
    `page-editor.tsx:534`). `tap` is the app's rule over the web's resolve: `r = resolveLine(ws, e.line)`; when
    `r.state` is `live` or `moved`, `r.blockId` is set and the page of `r.pageId` is a day page not in Trash, `{ pageId:
    r.pageId, blockId: r.blockId, date: <that page's date> }`, else `null`.
    Cases (today `TODAY`, at least these): `under the Events heading` (two chips on yesterday's page, rows after the
    heading); `a chip in this page's own section is left out` (and one nested under a bullet in that section, left out
    too); `a chip elsewhere on this page` (`in Notes`, and one above every heading: `on this page`); `no Events heading:
    after the carried to-dos and brought lines, labelled` (the page holds to-do rows of workspace to-dos, a
    `brought:`-prefixed line, then a heading of his); `no Events heading and no carried or brought to-do rows: at the
    start of the page` (a page of plain lines with no heading and no to-do row; one events row; `anchor` `{ afterId:
    null, labelled: true }`); `another day page with a section and without` (`Wed, Nov 25 · Notes`, and the chip above every
    heading: `Wed, Nov 25`); `a document page` (`Trip notes`, no section, `tap: null`); `a document page with no title`
    (`Untitled`); `untitled` (a chip alone on its line: `Untitled event`, `untitled: true`); `untitled on this page`
    (`here` and `untitled` both); `all-day and timed, in the day's order`; `a chip in a to-do row` (its `taskId`; the
    to-do open and planned today, so `tap` is its row on today's page); `a chip in a to-do row whose to-do is planned
    on another day` (`tap` that day's row); `a chip in a heading line` (its section is its own words, as
    `sectionTitleOf` reads it); `on a later day's page`.
  - `events/targets.json`: `[{ name, workspace, target: { pageId, lineId, taskId? }, resolved: { state, pageId,
    blockId, day } }]`, `resolved` from `resolveLine(ws, target)` with `blockId` `null` when absent and `day` the
    resolved page's date when it is a day page (`type === 'daily'`), else `null`. Cases: `a plain line` (`live`); `a
    line moved by cut and paste` (its target names the old page: `moved` to the page holding it); `a line on a page in
    Trash` (`trashed`); `a line gone` (`line-not-found`); `a page gone` (`page-not-found`); `an open to-do planned on
    another day` (`moved` to its plan row there); `a done to-do` (its row on the day it was done); `a done to-do with
    no doneOn` (its planned day's row); `a cancelled to-do` (its planned day's row); `a to-do that is gone` (the line
    path: `live` on the target's page); `a to-do with rows on several pages and none on its planned or finished day`
    (the pages in stored order: a document page, an older day page, a newer day page; it lands on the newer day page's
    row, before the document page); `two rows of one to-do on one page` (the first in document order); `a to-do whose
    only row is on a page in Trash` (`trashed`); `a target naming its to-do` (`taskId` given, the line elsewhere).

- [ ] **Step 1:** `tests/event-words.test.ts` gains: `rowTime(null)` is `All day`, `rowTime('15:00')` is `3:00 PM`,
  `rowTime('00:15')` is `12:15 AM`; `displayPageTitle({ title: '' })` is `Untitled`; `rowsFor` leaves out a chip under
  the page's own `Events` heading and keeps one under `Notes`; `eventsAnchor` with no heading is `{ afterId: <the last
  brought line's id>, labelled: true }`; `backLabel` for this page is `in Notes` and `on this page`, for another day
  page `Wed, Nov 25 · Notes`, for a document page its title.
- [ ] **Step 2:** Move the functions; `event-rows.tsx` and `page-title.tsx` import and re-export. `npm test`, `npm run
  typecheck`. Expected: all pass, every existing test unchanged.
- [ ] **Step 3:** The two fixture areas. `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`, `npm test`,
  `npm run typecheck`. Expected: all pass; `git diff --stat fixtures/` shows `rows.json` and `targets.json` new and the
  README changed, no other file.
- [ ] **Step 4: Look**: the web's phone layout (a dev server from this checkout on a port that is not 3000, sign-in off,
  a scratch SQLite file, no model variable), today's page with a chip dated today on yesterday's page and a
  hand-written `set-draft` whose one suggestion has no anchor on a page with no `Events` heading: the rows as before;
  **record two things in the pull request and report them to the controller** (this plan is not edited in the web
  pull request): (a) at one position, whether the events rows come before the draft's suggestions (§14.7), (b) whether
  an events row's time starts where a to-do's words start or where a paragraph's do (measured against a to-do row and
  a paragraph of the same page). **Done (b575a40b, `task-1-report.md`)**: (a) the suggestion comes first, then the
  `Events` label and the rows; (b) a to-do's words (65 px; a paragraph's at 20). Both are in Corrections and Tasks 7
  and 8 are written to them.
- [ ] **Step 5: Commit** `feat(native): the events rows' words in event-words.ts, with their shared cases`.

### Task 2: UI: `SuggestionHold` out of the day screen, behaviour unchanged

The code moves as it is first, with every test unchanged; then the value's own tests. No red commit (Global
Constraints).

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/SuggestionHold.swift`, `native/Tests/SuggestionHoldTests.swift`
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`lastTyped`, `holdVisit`, `revealed`,
  `held`, `holdKeepsMoreOpen`, `releaseDue`, `letThrough`, `holdLeft`, `waitOutTheHold`, `releaseHold`, `endHold`,
  `forgetHold`, `becameActive`, the visit check at the top of `showDay`, `document.onTyped`). The Xcode project is not
  edited: `Tests` is a file-system-synchronized group.

**Interfaces:**
- Consumes: the screen as it is (`DayViewController.swift:180-204, 477-485, 778-878, 1743-1754`).
- Produces (internal, `DaythreadUI`, no UIKit):

```swift
/// §13.6 and 1d.2b's Corrections: whether today's suggestions wait while he types. A value; the wait itself (a task
/// sleeping on the injected `holdSleep`) is the screen's, which cancels it whenever `held` is false after a call.
struct SuggestionHold: Equatable {
  /// §13.6, the web's `HOLD_MS`; `DayViewController.holdAfterTyping` reads it.
  static let after: TimeInterval = 3
  /// The visit to today a hold belongs to: the today and account it was drawn under.
  struct Visit: Equatable { let day: LocalDate; let owner: String? }
  /// What a draw may hand: everything, or (held) nothing of the draft but `N more open` when it was on screen as the
  /// hold began.
  enum Answer: Equatable { case everything, held(keepingMoreOpen: Bool) }

  private(set) var lastTyped: Date?
  private(set) var visit: Visit?
  private(set) var revealed: Bool
  private(set) var held: Bool
  private(set) var keepsMoreOpen: Bool
  private(set) var releaseDue: Bool

  /// The one thing a keystroke does.
  mutating func typed(at now: Date)
  /// The one place the hold is decided, when a state is drawn (today's `letThrough` less its composing). `began`: a hold
  /// began here, and the screen starts the wait.
  mutating func draw(ready: Bool, placesSuggestions: Bool, moreOpenOnScreen: Bool, visit: Visit, now: Date)
    -> (answer: Answer, began: Bool)
  /// The seconds still to wait since his last key; zero or less once `after` passed. A clock gone back counts his last
  /// key as `now`.
  mutating func left(now: Date) -> TimeInterval
  /// `Show`, or the wait ran out. True: draw now (the hold ended). False: not held, or the list cannot draw now and the
  /// release is due at the next draw.
  mutating func release(listCanDrawNow: Bool) -> Bool
  /// Back from the background: true when a hold of this today's visit has run out (the screen then releases it).
  mutating func cameBack(now: Date, today: LocalDate) -> Bool
  /// The visit is over (no copy shown, another day drawn, today moved on, the account changed): the hold is forgotten
  /// and true is answered (the screen then folds `N more open`). `day` nil: no copy is shown.
  mutating func visitEnded(drawing day: LocalDate?, today: LocalDate, owner: String?) -> Bool
  mutating func forget()
}
```

  **The rules, as today's code has them** (each a test below): `draw` first notes whether this is the visit's first
  draw (`visit == nil`); not `ready` forgets the hold (and the visit); then sets `visit`; a held hold that is due or has
  run out ends (`revealed` true); with nothing placed it answers `.held(keepingMoreOpen: keepsMoreOpen)` while held,
  else `.everything`; otherwise, neither revealed nor held: on a later draw with `left(now:) > 0` it holds
  (`keepsMoreOpen = moreOpenOnScreen`, `began` true), else it reveals; then it answers by `held`. `release` ends a held
  hold when `listCanDrawNow`, else sets `releaseDue`. The screen keeps `holdSleep`, `holdWait`, `withheld`,
  `suggestionsHeld` (now `hold.held`) and `holdAfterTyping` (now `SuggestionHold.after`); it passes
  `listCanDrawNow: !(keepsHandedGuests || merging)` and `moreOpenOnScreen:` the last `handed` holding `more-open`.

- [ ] **Step 1: Move** the state and the rules into `SuggestionHold`, the screen calling it; `holdWait` cancelled
  whenever `hold.held` is false after a call. The app unit tests with `-only-testing:DaythreadTests/DraftHoldTests`,
  `DraftLineViewTests`, `DraftSuggestionTests`, `DraftMoreOpenTests`, `DraftDecisionTests`, then all of
  `DaythreadTests`; the Mac Catalyst build. Expected: pass, no test file changed. Commit `feat(native): SuggestionHold
  out of the day screen, behaviour unchanged`.
- [ ] **Step 2: Its own tests** (`SuggestionHoldTests`, hosted, `now` from `2026-11-26T12:00:00Z`, the visit
  `(2026-11-26, "one")`), each seen failing once against its rule turned the other way, that change not kept:
  - `nothing_ready_forgets_the_hold`: held, then `draw(ready: false, …)`: `.everything`, `held` and `revealed` false.
  - `the_first_draw_of_a_visit_shows_at_once`: typed 1 s before; the first draw, ready and placed: `.everything`,
    `began` false, `revealed`.
  - `suggestions_after_a_draw_with_none_within_three_seconds_are_held`: `draw(ready: false)`, typed at −1 s, then ready
    and placed: `.held(keepingMoreOpen: false)`, `began` true.
  - `a_fold_on_screen_as_the_hold_begins_stays`: the same with `moreOpenOnScreen: true`: `.held(keepingMoreOpen: true)`;
    a later draw with `moreOpenOnScreen: false` still answers `keepingMoreOpen: true`.
  - `three_seconds_exactly_is_not_held` (typed at −3.0 s: `.everything`); `two_point_nine_seconds_is_held`.
  - `a_hold_ends_at_the_first_draw_after_its_time`: held at 0; `draw` at +3 s: `.everything`, `revealed`.
  - `a_release_while_the_list_cannot_draw_is_due_at_the_next_draw`: held; `release(listCanDrawNow: false)` is false,
    `held` still, `releaseDue`; the next draw (at +1 s): `.everything`.
  - `a_release_the_list_can_draw_draws_now` (true, `held` false); `a_release_when_not_held_does_nothing` (false).
  - `left_counts_from_the_last_key_and_a_clock_gone_back_is_now`: typed at 0, `left(now: −5 s)` is 3, and `lastTyped`
    is −5 s.
  - `came_back_after_its_time_releases`: held; `cameBack(now: +5 s, today: 2026-11-26)` true; at +1 s false; with
    today `2026-11-27` false.
  - `the_visit_ends_when_he_leaves_today_today_moves_or_the_account_changes`: each of `drawing: 2026-11-25`, `drawing:
    nil`, `today: 2026-11-27`, `owner: "two"` answers true and forgets; the same visit answers false.
  - `revealed_stays_while_suggestions_stand`: shown; typed at −1 s; a draw ready and placed: `.everything`.
  - `while_held_suggestions_that_cannot_be_placed_keep_the_answer`: held with `keepingMoreOpen` false, then
    `placesSuggestions: false`: `.held(keepingMoreOpen: false)`; not held: `.everything`.
- [ ] **Step 3:** The app unit test command with `-only-testing:DaythreadTests/SuggestionHoldTests`, then all of
  `DaythreadTests`. Expected: pass. Commit `test(native): SuggestionHold's own tests`.

### Task 3: UI: `DayGuests` out of the day screen, behaviour unchanged

The code moves as it is first, with every test unchanged; then the value's own tests. No red commit.

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayGuests.swift`, `native/Tests/DayGuestsTests.swift`
- Modify: `…/DaythreadUI/DayViewController.swift` (`Handed`, `handed`, `drawnSuggestions`, `draftGuests`, `withheld`,
  `moreOpenIsOpen`, `drawnMoreOpen`, `moreOpenID`, `moreOpenRowPrefix`, `moreOpenRowID`, `placedGuests`, both
  `moreOpenGuests`, `isMoreOpen`, `guestTapped`, `toggleMoreOpen`, `letThrough`'s composing, `readDraft`'s forgetting,
  the `DraftView` and `DraftView.Suggestion` extensions at `:1797-1836`, which move into `DayGuests.swift` as the same
  extensions with the same signatures, so `TypingFeelTests.swift:437`'s `$0.guest(on: blocks)` is unchanged),
  `native/Tests/DraftMoreOpenTests.swift` (Step 2's fixtures move out; its `private` names stay as one-line aliases)
- Create: `native/Tests/DraftFixtures.swift` (`enum DraftFixtures`). The Xcode project is not edited.

**Interfaces:**
- Consumes: Task 2 (`SuggestionHold.Answer`).
- Produces (internal, `DaythreadUI`, no UIKit):

```swift
/// The composer of the page's guest rows: their ids, where they go on a page's words, every `GuestRow` the page shows,
/// and what a guest's reported action means. Handed what the screen reads (the draft's view, the line's state, the
/// page's words, the hold's answer); the screen keeps handing to the list and every action.
struct DayGuests {
  static let moreOpenID = "more-open"
  static func moreOpenRowID(_ taskId: String) -> String        // `more-open:<taskId>`
  /// The guests handed, and of them the suggestions' item ids in order: what the line counts and what `Apply all` and
  /// `Dismiss` name.
  struct Handed: Equatable {
    var guests: [GuestRow]
    var suggestionIDs: [String]
    static let none: Handed
  }
  /// The suggestions and where `N more open` goes, placed on one page's words.
  struct Placed: Equatable {
    let suggestions: [GuestRow]
    let moreOpenAt: GuestRow.Place?
    var placesSuggestions: Bool { !suggestions.isEmpty }
  }
  enum Meaning: Equatable { case apply(itemId: String), skip(itemId: String), toggleFold, add(taskId: String), nothing }

  /// The fold of `N more open`: folded at first, forgotten when its list empties or the visit ends.
  private(set) var moreOpenIsOpen: Bool
  /// `view`'s suggestions and `N more open`'s place on `document`'s words; kept for the same words and view, so a draw
  /// that changes neither parses no page again. (Task 8 changes this signature; see there.)
  mutating func place(on document: String, view: DraftView?) -> Placed
  /// How many times `place` parsed a page's words (tests read it, as `draftReads`).
  private(set) var placings: Int
  /// A new draft view was read: what was placed on the last one is forgotten.
  mutating func viewChanged()
  /// From the hold's answer: what is handed (the suggestions, then `N more open`'s fold and, open, its rows; `N more
  /// open` only while not `preparing`) and what is withheld (what the line counts while held).
  mutating func compose(_ placed: Placed, view: DraftView?, preparing: Bool, answer: SuggestionHold.Answer)
    -> (handed: Handed, withheld: Handed)
  /// The fold's tap: `handed` again with the fold flipped, from what it was last drawn with; nil when it is not handed.
  mutating func toggleFold(in handed: Handed) -> Handed?
  mutating func visitEnded()
  /// A guest's report as what it means, against what was handed (a suggestion's only while it is among
  /// `handed.suggestionIDs`).
  func meaning(of guestID: String, _ actionID: String, in handed: Handed) -> Meaning
}
```

  The screen keeps `readDraft`, `draftReads`, `showDraft`, `handGuests`, `replaceList`, `keepsHandedGuests`, every
  action, and `handed: DayGuests.Handed` (the last it gave), with `drawnSuggestions` and `moreOpenIsOpen` as properties
  reading the values. `suggestionGuests` becomes: place, `hold.draw`, start the wait if it began, compose.

- [ ] **Step 1: Move** the composing into `DayGuests`. The app unit tests with `-only-testing:` `DraftSuggestionTests`,
  `DraftMoreOpenTests`, `DraftDecisionTests`, `DraftHoldTests`, `DraftLineViewTests`, `GuestRowScreenshots`, then all of
  `DaythreadTests`; the Mac Catalyst build. Expected: pass, no test file changed. Commit `feat(native): DayGuests out of
  the day screen, behaviour unchanged`.
- [ ] **Step 2: The fixtures, moved.** Out of `native/Tests/DraftMoreOpenTests.swift`, unchanged, into `enum
  DraftFixtures` in `native/Tests/DraftFixtures.swift`: `today`, `yesterday`, `todayId`, `slotId`, `emptySlot`,
  `fixRow`, `dentistRow`, `heading`, `bullet`, `draftItems`, `draft(status:items:moreOpen:)` (its default `moreOpen`
  `["t-fix", "t-water"]`), `withCreatedOn`, `todayLines`, `todayPage`; `DraftMoreOpenTests.swift` keeps each name as a
  `private` alias (`private let fixRow = DraftFixtures.fixRow`, `private func draft(…) -> … { DraftFixtures.draft(…) }`).
  The app unit test command with `-only-testing:DaythreadTests/DraftMoreOpenTests`. Expected: pass, no assertion
  changed. Commit `test(native): the draft's fixtures shared, unchanged`.
- [ ] **Step 3: Its own tests** (`DayGuestsTests`, hosted; `DraftFixtures`' draft: the empty slot `slotId` it fills, the
  suggestions after it, `moreOpen` `["t-fix", "t-water"]` with `Fix the bike` made `2026-11-19` through `withCreatedOn`;
  `DraftView.of` over a workspace of `DraftFixtures.todayPage()` and those to-dos), each seen failing once against its
  rule turned the other way:
  - `a_suggestion_follows_its_anchors_last_row_and_a_fill_takes_its_slots_place`: the fill's place `.replacing(lineID:
    slotId)`; one anchored after a block, `.after(lineID: <that block's last row>)`; a suggestion whose anchor is not in
    the words: absent.
  - `n_more_open_goes_after_the_planning_part_and_at_the_start_with_neither`.
  - `the_same_words_are_placed_once`: `place` twice on the same words: the second returns the first's value without
    parsing (`placings` an internal counter, 1); `viewChanged()` then `place`: 2.
  - `everything_hands_the_suggestions_then_the_fold`: the four suggestions' ids in the draft view's order, then
    `more-open` (as handed today), the fold `2 more open` folded, `suggestionIDs` the suggestions only; `withheld` `.none`.
  - `held_hands_nothing_and_withholds_the_suggestions`: `.held(keepingMoreOpen: false)`: handed `.none`, `withheld`'s
    `suggestionIDs` the four.
  - `held_keeping_the_fold_hands_the_fold_alone`.
  - `the_fold_is_not_drawn_while_preparing`, and `is_forgotten_when_its_list_empties` (`moreOpenIsOpen` false).
  - `open_the_fold_hands_a_row_per_to_do`: after `toggleFold`: `more-open:t-fix` `kind .todo`, words `Fix the bike`,
    detail `Thu 11/19`, one action `add` (`plus`, `Add Fix the bike to today`, `Add to today`); another toggle folds it.
  - `a_reported_action_reads_as_what_it_means` (with `i2` a handed suggestion's item id): `("i2", "apply")` →
    `.apply(itemId: "i2")`, `("i2", "skip")` → `.skip`, `("more-open", "toggle")` → `.toggleFold`, `("more-open:t-fix", "add")` → `.add(taskId: "t-fix")`,
    `("i9", "apply")` (not handed) → `.nothing`, `("more-open", "add")` → `.nothing`.
  - `the_visit_ending_folds_it`.
- [ ] **Step 4:** The app unit test command with `-only-testing:DaythreadTests/DayGuestsTests`, then all of
  `DaythreadTests`. Expected: pass. Commit `test(native): DayGuests' own tests`. (These tests stand as written until
  Task 8, which changes `place`'s signature and edits the ones it names.)

### Task 4: Editor: a guest row tapped whole answers a press (checked first)

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift` (`collectionView`'s
  `allowsSelection` at `:320`; a private delegate object `ListTouches` beside `TapsUnderLines`, set as
  `collectionView.delegate` on both paths: the list has no delegate today), `…/Cells/GuestRowCell.swift` (the
  recognizer goes; `backgroundConfiguration`; `rowWasTapped()` kept), `…/Tests/DaythreadEditorTests/GuestTapTests.swift`
  (its `tap(_:at:)` helper at `:85-91`, which reads `cell.rowTap` and `cell.takesRowTap`, rewritten for the path chosen;
  every use of it keeps its assertion: `:115` in `a_tap_on_the_row_reports_its_tap`, `:146` and `:151` in
  `a_tap_on_a_button_reports_only_the_button`, `:218` and `:227` in `while_actions_are_held_a_tap_reports_nothing`,
  `:317` in `on_typed_is_called_for_each_way_he_types`), `docs/design/native-system.md` (the press)
- Create: `…/Tests/DaythreadEditorTests/GuestPressTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: 1d.2b's `GuestRow.Tap`, `GuestRowCell.rowWasTapped()`, `reportGuestAction(_:of:)`.
- Produces: no public API. Internal, on both paths: `ListTouches` (a private `NSObject, UICollectionViewDelegate`, the
  list's delegate, where Task 6 adds `scrollViewWillBeginDragging`) and `DocumentViewController.takesPress(_ item:
  ListItem) -> Bool` (a `.guest` whose guest has a `tap`, while the actions are not held; never a `.line`).

  **The selection path (built when the check passes):** `allowsSelection = true`; `ListTouches` answers `shouldHighlightItemAt` and `shouldSelectItemAt` with `takesPress`, and in
  `didSelectItemAt` deselects the item at once, animated (`deselectItem(at:animated: true)`), then calls the cell's
  `rowWasTapped()` (which reports through `reportGuestAction`, refused while held or for a guest no longer drawn). The
  cell's `backgroundConfiguration = .listPlainCell()`, so the highlight is the system's colour and timing; the
  `UITapGestureRecognizer`, `rowTap` and `takesRowTap(at:)` go. `accessibilityActivate()` stays the cell's.
  **The fallback (built when the check fails):** `allowsSelection` stays false and `ListTouches` answers no highlight
  and no selection; the cell tracks its own touch (began over no button and while its guest `takesPress`, moved out,
  ended inside, cancelled) and sets `isHighlighted` while it is pressed and inside, so the same `.listPlainCell()`
  background draws the system's highlight; ended inside calls `rowWasTapped()`. Its tracking goes through an internal
  `func press(_ phase: PressPhase)`, `enum PressPhase { case began(at: CGPoint), moved(inside: Bool), ended, cancelled }`.

  **What a hosted test can see, per path.** Selection: the delegate's answers
  (`list.delegate?.collectionView?(list, shouldHighlightItemAt:)`, `shouldSelectItemAt`), `didSelectItemAt` called as a
  touch's end would, the list's `indexPathsForSelectedItems`, and the cell's `backgroundConfiguration` resolved for the
  state UIKit gives a highlighted item (a copy of `cell.configurationState` with `isHighlighted` true). Fallback:
  `press(_:)` driven by the test, and `cell.isHighlighted` and its background resolved for `cell.configurationState`.

- [ ] **Step 1: The check, on the simulator** (a throwaway branch, nothing of it committed): the selection path built
  on the fold of `N more open`. Run `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/RowUITests` (the
  to-do row's swipe), `-only-testing:DaythreadUITests/WritingUITests` (a tap in a line's words, the tap under the last
  line), `-only-testing:DaythreadUITests/DraftUITests/test_n_more_open_then_add_then_undo` (the fold's tap and the
  `plus`); then by hand on the draft's server (3744), the app launched by `ui-test.sh`'s environment: a touch and hold
  on a line's words (the text's loupe and its menu), a press on `1 more open` held (screenshot while held if the tool
  allows, else say it was seen by eye), a press on `plus`. Record in "Decisions made while building" what was seen and
  which path is built. Expected: every listed UI test passes; nothing of the lines' touches changed.
- [ ] **Step 2: Write the failing tests, for the path Step 1 chose** (`GuestPressTests`, on screen, 390 × 844, the page
  of `GuestTapTests`: `h1` `TODO`, `t1` with `n1` under it, `t2` empty, `b1`, `h2` `Notes`, `p1`…`p40`; `f1` the fold
  after `b1` with `Tap(id: "toggle", disclosure: .folded)`; `g1` a suggestion after `t1` with `apply` and `skip`, no
  tap). Two helpers, written for that path: `press(_:)` (selection: the delegate asked `shouldHighlightItemAt`; fallback:
  `cell.press(.began(at: <the words' centre>))`) and `letGo(_:)` (selection: `shouldSelectItemAt` then `didSelectItemAt`;
  fallback: `cell.press(.ended)`); `tap(_:at:)` of `GuestTapTests` becomes `press` then `letGo`, answering false where
  the press is refused:
  - `a_guest_with_a_tap_draws_the_systems_highlight`: `f1` takes the press (selection: the delegate answers true;
    fallback: `cell.isHighlighted` true after `press`, false after `.moved(inside: false)`); its
    `backgroundConfiguration` is `.listPlainCell()`, and resolved for a highlighted state its colour equals
    `UIBackgroundConfiguration.listPlainCell()`'s for that state and differs from the unhighlighted one, light and dark.
  - `a_press_reports_the_tap_and_leaves_nothing_selected`: `press` then `letGo`: `onGuestAction` gets `("f1",
    "toggle")` once; `soon { list.indexPathsForSelectedItems?.isEmpty ?? true }`; `cell.isSelected` false.
  - `a_line_is_never_highlighted_or_selected`: `t1`, `p3`, `h2`: `takesPress` false (selection: neither delegate answer
    true).
  - `a_guest_with_only_buttons_is_never_highlighted`: `g1`: not allowed; its `checkmark` button reports `apply` as
    before.
  - `a_held_guest_is_never_highlighted`: `pausesRowActions = true`, and `actingRow = "f1"`: `f1` not allowed; nothing
    reported.
  - `the_keyboard_stays_with_his_line_through_a_press`: the caret in `p3`; `f1` pressed and let go: `p3` still first
    responder, `onChange` never called.
  - `a_guest_no_longer_drawn_reports_nothing`: `setGuestRows([])` between the press and the let-go: nothing reported.
  - `voiceover_activation_is_the_cells`: `accessibilityActivate()` reports `toggle`, as before.
  - The four `GuestTapTests` tests above, through the new helper, assertions unchanged.
- [ ] **Step 3:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestPressTests` and
  `…/GuestTapTests`. Expected: fail to compile (`takesPress`, and `press(_:)` on the fallback, do not exist; the
  accepted red here). Commit
  `test(native): a guest row tapped whole answers a press, and only such a row (red)`.
- [ ] **Step 4:** Implement the path Step 1 chose. In `native-system.md`, the guest rows' entry: a row tapped whole
  takes the list's own highlight while pressed (the system's colour and timing), a row with only buttons and a held row
  none, and nothing stays selected.
- [ ] **Step 5:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full (`DraftMoreOpenTests`
  unchanged); the Mac Catalyst build; the three UI test runs of Step 1 again. Expected: pass.
- [ ] **Step 6: Commit** `feat(native): a guest row tapped whole takes the list's highlight while pressed`.

### Task 5: Core: where each event's line is, where a tap on it goes, and a day page's events rows

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/DayEvent.swift` (`DayEvent.taskId` and its explicit
  init, `EventCollector.Holder`, `EventCollector.read`, `events(pages:)`), `…/TodoIndex.swift` (the walk hands each
  block its top-level heading; `event(_:)`, `linePlace(ofEvent:)`, `target(ofEvent:)`), `…/DraftPlanning.swift`
  (`range(of:)` and `end(of:tasks:)` take a to-do predicate, the `Set<CodeUnitKey>` callers passing theirs; `level`
  internal), `…/Tests/DaythreadCoreTests/Fixtures.swift` (`Fixtures.object(_:)` beside `cases(_:)` at `:166-168`, which
  reads arrays only)
- Create: `…/DaythreadCore/LineTarget.swift`, `…/DaythreadCore/EventRows.swift`,
  `…/DaythreadCoreTests/LineTargetTests.swift`, `…/DaythreadCoreTests/EventRowsTests.swift`

**Interfaces:**
- Consumes: Task 1 (`events/rows.json`, `events/targets.json`); `TodoIndex.task(_:)` (`TodoIndex.swift:205`);
  `DayWords.longLabel`, `InlineText.plain(_:pageDate: nil)`, `JavaScriptSpace.trimmed`, `Block.isTaskRow`, `flattened`.
- Produces:

```swift
public struct DayEvent: Hashable, Sendable {
  // id, title, date, time, pageId, lineId as before, and:
  /// The to-do of the row holding the chip (`rowTaskId`), as the web's `DayEvent.taskId`; nil for another line.
  public let taskId: String?
  /// Explicit, so `EventTests.expected`'s call (`EventTests.swift:10`) is unchanged.
  init(id: String, title: String, date: LocalDate, time: String?, pageId: String, lineId: String, taskId: String? = nil)
}

/// Where an event's line is, as the index's walk met it: the nearest top-level heading above it (`sectionTitleOf`,
/// its words trimmed as JavaScript's `trim`, a chip read with its year; "" for none, a heading line its own words),
/// and its page's date (set for a day page) and title (the first page of that id, as `liveTitle`). The page is live:
/// the walk reads live pages only.
public struct EventLinePlace: Hashable, Sendable {
  public let section: String
  public let pageDate: LocalDate?
  public let pageTitle: String
}

extension TodoIndex {
  /// The event of this id, by code units; nil when the index has none.
  public func event(_ id: String) -> DayEvent?
  /// Of the event's chosen holder; nil for an id the index has no event of.
  public func linePlace(ofEvent id: String) -> EventLinePlace?
  /// The event's line resolved as `resolveLine` would, from the index alone: it takes no workspace, so it reads and
  /// searches no page. A to-do's chip follows its to-do (`index.task`, `rows(of:)`, `plannedOn`); any other chip is on
  /// its holder's live page (`linePlace`'s date). Nil for an id the index has no event of.
  public func target(ofEvent id: String) -> LineTarget.Resolved?
}

/// A link to one line (`LineTarget`, `page-refs.ts`).
public struct LineTarget: Hashable, Sendable {
  public let pageId: String
  public let lineId: String
  public let taskId: String?
  public init(pageId: String, lineId: String, taskId: String? = nil)

  public struct Resolved: Hashable, Sendable {
    public enum State: Hashable, Sendable { case live, moved, trashed, lineNotFound, pageNotFound }
    public let state: State
    public let pageId: String
    public let blockId: String?
    /// The page's date when it is a day page.
    public let day: LocalDate?
    /// A live day page's line: what the app can open.
    public var opensADay: Bool { (state == .live || state == .moved) && day != nil && blockId != nil }
  }

  /// `resolveLine`, for any target: the to-do path as `target(ofEvent:)` (shared code); any other line is on its page,
  /// read from `workspace` (parsed), or wherever a page holds its id (each page parsed until one does). Used by the
  /// shared cases; the app's rows use `target(ofEvent:)`.
  public func resolve(in workspace: Workspace, index: TodoIndex) -> Resolved
}

/// The events rows of a day page (`EventRows`, `rowsFor`, `eventsAnchor`), from the index alone.
public struct EventRows: Hashable, Sendable {
  /// `eventsAnchor`: after the block `afterId` (nil: before the page's first line); `labelled` with no `Events` heading.
  public struct Anchor: Hashable, Sendable { public let afterId: String?; public let labelled: Bool }
  public struct Row: Hashable, Sendable {
    public enum Ink: Hashable, Sendable { case label, secondary, tertiary }
    public let eventId: String
    /// `rowTime`: `10:30 AM`, `All day`.
    public let time: String
    /// `All day`: drawn in the tertiary colour.
    public let timeIsQuiet: Bool
    /// The title, or `Untitled event`.
    public let title: String
    /// Secondary when the chip is on this page (it outranks untitled), tertiary when untitled, else the label colour.
    public let titleInk: Ink
    /// `backLabel`, from `linePlace(ofEvent:)`.
    public let place: String
    /// `target(ofEvent:)` when it `opensADay`; nil: no tap.
    public let target: LineTarget.Resolved?
    /// `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
    public var spokenLabel: String { get }
  }
  public let rows: [Row]
  public let anchor: Anchor
  /// The day's events (`index.events(on: day)`) less those whose chip is in a line of this page's own `Events` section
  /// (the lines under its top-level heading titled `Events`, nested lines included, to the next heading of that level or
  /// higher: `DraftPlanning`'s section rule), with their words, inks and targets; nil when none is left. `blocks` are the
  /// page's top-level blocks as the list draws them, parsed by the caller. Reads no page.
  public static func of(blocks: [Block], pageId: String, day: LocalDate, index: TodoIndex) -> EventRows?
}

extension EventWords {
  /// `rowTime`.
  public static func rowTime(_ time: String?) -> String
}

extension DraftPlanning {
  /// `broughtInsertIndex`: `end(of:isTask:)` (which is the web's `dayRowInsertIndex` as much as its `planningEndIndex`),
  /// then past the lines whose ids start `brought:` (by code units). The one implementation the events anchor uses.
  static func broughtInsertIndex(in blocks: [Block], isTask: (String) -> Bool) -> Int
}
// `range(of:)` and `end(of:tasks:)` become `range(of:)` (unchanged) and `end(of:isTask:)`; the draft's callers pass
// `{ tasks.contains(CodeUnitKey($0)) }`; the events rows pass `{ index.task($0) != nil }`. The own-section scan of
// `EventRows` is the section loop of `range(of:)` taken out as `static func section(startingAt: Int, in: [Block]) ->
// Range<Int>` and called by both.
```

  **The walk.** `TodoIndex.rows(in:of:at:day:chips:sources:)` passes each top-level block's nearest top-level heading
  (the last top-level `heading` block met on the page, the block itself when it is one) down to its nested blocks;
  `EventCollector.read(_:on:pageDate:taskId:section:)` takes the block's `taskId` (`isTaskRow`'s) and the heading
  **block**, and the section's words are read (`InlineText.plain`, `JavaScriptSpace.trimmed`) only for a holder kept,
  so a page with no chip reads no heading's words. `events(pages:)` fills `eventsById` and the places beside the
  events.

  **The shared cases' spellings, mapped:**

  | File | Web | Swift |
  |---|---|---|
  | `targets.json` `resolved.state` | `live`, `moved`, `trashed`, `line-not-found`, `page-not-found` | `.live`, `.moved`, `.trashed`, `.lineNotFound`, `.pageNotFound` |
  | `targets.json` `resolved.day` | a date or `null` | `Resolved.day` |
  | `rows.json` `tap.date` | a date | `Row.target?.day` |
  | `rows.json` `tap.pageId`, `tap.blockId` | strings | `Row.target?.pageId`, `blockId` |
  | `rows.json` `tap: null` | | `Row.target == nil` |
  | `rows.json` `here`, `untitled` | booleans | `titleInk`: `here` → `.secondary`, else `untitled` → `.tertiary`, else `.label` |

- [ ] **Step 1: Write the failing tests.**
  - `LineTargetTests.targets_are_the_webs`: every case of `Fixtures.cases("events/targets.json")` (14 as the web wrote
    it; no count is pinned, so a case added on the web runs as it comes; the file is asserted not empty), each `LineTarget(...).resolve(in:index: TodoIndex(workspace))` equal to `resolved` through the
    table above.
  - `rows_of_a_to_do_are_taken_in_the_webs_order`: pages stored as a document page `doc-a`, `day:2026-11-20`,
    `day:2026-11-24`, each with a row of open `k1` (`a1`, `b1`, `c1`) planned `2026-11-26` with no row that day; the
    target `LineTarget(pageId: "doc-a", lineId: "a1", taskId: "k1")`: `index.rows(of: "k1")` is `doc-a, 11-20, 11-24`
    (the index's order), and the resolve is `.moved` to `day:2026-11-24`, block `c1`, day `2026-11-24`.
  - `two_rows_on_one_page_keep_document_order`, and `two_day_pages_of_one_date_keep_the_stored_order`.
  - `an_events_target_is_the_general_resolves`: for every row of every `rows.json` case,
    `index.target(ofEvent:)` equals `LineTarget(pageId: event.pageId, lineId: event.lineId, taskId: event.taskId)
    .resolve(in: workspace, index:)`. (That it reads no page is its signature's: it has no workspace to read.)
  - `an_event_is_found_by_its_id`: `index.event("e1")` is the event `events(on:)` gives; `"E1"` and an unknown id: nil.
  - `EventRowsTests.rows_are_the_webs`: every case of `Fixtures.object("events/rows.json")`'s `cases` (16 as the web
    wrote it, `a day with no events` among them; no count is pinned, so the follow-up case of a row whose resolved day
    page is in Trash, `tap: null`, runs when it comes; the list asserted not empty), each `EventRows.of(blocks:
    Document.blocks(page.document), pageId:, day:, index: TodoIndex(workspace))`: nil when `anchor` is null; else the
    anchor, and per row `eventId`, `time`, `timeIsQuiet == (time == "All day")`, `title`, `titleInk`, `place`, `target`
    through the table above (and `opensADay` for every non-nil target). Among them, as the web computed them: `a chip in
    a heading line` placed `Wed, Nov 25 · Standup with Lu @Nov 26, 2026 10:30am` (the section worded by
    `InlineText.plain(_:pageDate: nil)`, which must give the web's `inlineText` words for the chip), and `on a later
    day's page` anchored `{ afterId: "h0", labelled: true }` (after its first heading, by `end(of:isTask:)`, the web's
    `dayRowInsertIndex`).
  - `row_times_are_the_webs`: `rows.json`'s `times`.
  - `the_index_records_each_holders_to_do_and_section`: a chip in a to-do row under `TODO` (`taskId` its to-do,
    section `TODO`); in a bullet nested under a bullet under `Notes` (`Notes`); above every heading (`""`); in a heading
    line `Plans for @…` (its own words, the chip read with its year); on a document page (`pageDate` nil, its title); a
    page titled `""` (`pageTitle` `""`, and the row's place `Untitled`).
  - `spoken_label_reads_time_title_place`: `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
  - The draft's existing tests (`DraftPlanningTests`, `DraftViewTests`) are the proof that `range` and `end` are
    unchanged by the predicate; they are not edited.
- [ ] **Step 2:** `swift test` in Core. Expected: fails to compile (the types do not exist; the accepted red). Commit
  `test(native): an event's line, where a tap on it goes, and a day page's events rows, against the web (red)`.
- [ ] **Step 3:** Implement. The resolve's sort: by (a day page 0, else 1), then a day page's date newest first, then
  the row's place in `index.rows(of:)`.
- [ ] **Step 4:** `swift test` in Core (every earlier test unchanged, `EventTests.events_are_the_webs`' 14 cases
  among them), and the editor's and the app's builds (the app's unit tests in full, run on the tree with Tasks 2 and 3
  merged if they are in). Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the Core reads where each event's line is and resolves it as the web does`.

### Task 6: Editor: the scroll's position, a scroll to a guest, and a tint

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift` (`scroll(toRow:)`, a
  new `scroll(toGuest:)`, `tint(row:)`, `tint(guest:)`, `headerDidChange`, `ListTouches`'
  `scrollViewWillBeginDragging`), `docs/design/native-system.md` (the jump's tint)
- Create: `…/Tests/DaythreadEditorTests/JumpTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: Task 4 (`ListTouches`, the list's delegate, made on either of Task 4's paths).
- Produces:

```swift
extension DocumentViewController {
  /// Where a scroll puts its row.
  public enum ScrollPosition: Hashable, Sendable {
    /// The row's top at the top of what the list shows, under its top inset (1d.1's, the default).
    case top
    /// The row's top a third of the way down the list's frame under its top inset and above its bottom safe area (the
    /// keyboard not counted), as the web's `jumpToBlock`; as far as the content allows.
    case thirdDown
  }
  /// As before, with `position` (default `.top`: every caller and test unchanged). After `.thirdDown`, the row is kept
  /// where it was put through the header's layouts (`headerDidChange`) until a drag begins, another scroll, or another
  /// page.
  @discardableResult public func scroll(toRow rowID: String, animated: Bool, position: ScrollPosition = .top) -> Bool
  /// The same for a guest row, by its id. False, and nothing moves, when the list does not draw it.
  @discardableResult public func scroll(toGuest guestID: String, animated: Bool, position: ScrollPosition = .top) -> Bool
  /// The row's background tinted the accent colour at 0.15 opacity, fading out over 1.5 seconds (ease out); with Reduce
  /// Motion, shown for 1.5 seconds and gone. On a view of the list's own over the row's frame, so a reconfigure or reload
  /// of the cell does not cut it short; a second tint replaces the first. False when the list does not draw it. On both
  /// paths the view is taken away when `tintSleep(tintDuration)` returns (the fade runs beside that wait), so the wait
  /// is the one clock tests hold.
  @discardableResult public func tint(row rowID: String) -> Bool
  @discardableResult public func tint(guest guestID: String) -> Bool
  /// 1.5 seconds (the web's `block-flash`).
  public static let tintDuration: Duration
}
// Internal, for tests: `var reducesMotion: () -> Bool` (default `UIAccessibility.isReduceMotionEnabled`),
// `var tintSleep: @Sendable (Duration) async throws -> Void`, `private(set) var tintView: UIView?`.
```

- [ ] **Step 1: Write the failing tests** (`JumpTests`, on screen, 390 × 844, a page `p1`…`p80`, the header of
  `HeaderTests` 120 points tall, a guest `g1` `.line` after `p50`):
  - `with_no_position_the_row_is_at_the_top`: `scroll(toRow: "p40", animated: false)`: the row's top at the list's top
    inset within 0.5 point (as `HeaderTests` reads it; `HeaderTests` and `GuestPlaceTests` unchanged).
  - `a_third_down_puts_the_rows_top_a_third_of_the_way_down`: `position: .thirdDown`: the row's top at `adjustedContentInset
    .top + (bounds.height − adjustedContentInset.top − safeAreaInsets.bottom) / 3` within 0.5; the same with a line
    holding the keyboard (the keyboard not counted).
  - `near_the_ends_it_goes_as_far_as_the_content_allows`: `p2` (the list at its top), `p80` (at its bottom).
  - `a_guest_is_scrolled_to_by_its_id`: `scroll(toGuest: "g1", …, position: .thirdDown)` true and placed; `"nowhere"`
    false and nothing moved; a guest given but whose line is not listed: false.
  - `a_header_change_after_a_jump_keeps_the_row_where_it_was_put`: after the third-down jump, the header made 200 points
    taller and `headerDidChange()`: the row's place on the screen unchanged within 0.5; after a drag began
    (`scrollViewWillBeginDragging` of the list's delegate) another header change moves it with the header.
  - `a_tint_lies_over_the_row_until_its_time_is_up`: `tintSleep` held by the test (a continuation it resumes);
    `tint(row: "p40")` true; a view in the accent colour (`.tintColor` at 0.15, resolved) covers the row's frame and
    takes no touch; `tintSleep` was asked for 1.5 s; resumed, `Screen.wait { tintView == nil }` is true
    (`ScreenFixtures.swift`'s wait by the run loop's own passes, not a fixed sleep). The fade's own timing is not
    asserted. Every position this suite reads after a change is read through `Screen.wait` too.
  - `with_reduce_motion_the_tint_is_shown_and_then_gone`: `reducesMotion = { true }`: the view as above at full
    strength (its alpha stays 1 until the wait returns); released, gone.
  - `a_reconfigure_does_not_cut_the_tint_short`: during the tint, `actingRow` set and cleared, `setGuestRows` with the
    same guests, `replace(document:` with another line's words changed `)`: `tintView` still there, not restarted.
  - `a_guest_is_tinted_by_its_id`; `a_second_tint_replaces_the_first`; `a_line_not_listed_is_neither_scrolled_to_nor_tinted`
    (a hidden line of `GuestPlaceTests`' kind).
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/JumpTests`. Expected: fails to
  compile (`position:`, `scroll(toGuest:)`, `tint` do not exist; the accepted red). Commit `test(native): a scroll a
  third of the way down, to a line or a guest, and a tint that fades (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: the jump (a third of the way down, not animated) and the tint (the
  accent at low opacity, 1.5 s, fading; with Reduce Motion no fade).
- [ ] **Step 4:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full (`ScrollToRowTests`,
  `DayFactsActionTests.the_events_line_scrolls_to_the_events_heading` unchanged); the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the list scrolls a row or a guest a third of the way down and tints it`.

### Task 7: Editor: an events row's look and the label row

The small text stays the content configuration's `secondaryAttributedText`, as the spike of §14.6 found it can
(Question 1, settled): ONE attributed string, the symbol at its START, never split or put elsewhere, since 1d.3b's
menu button appends to its end. The column is a to-do's words, as Task 1's look measured (Question 2, settled).

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/GuestRow.swift` (`Kind.timed`, `Kind.label`,
  `LeadingText`, `Ink`, `wordsInk`, `detailInk`, `detailSymbol`, the init, `spokenLabel`), `…/Cells/GuestRowCell.swift`
  (a time label of the cell's own beside `wordsLabel`; the layout text at `:303-305` and `wordsLabel` at `:325-329`
  moved past the column; the inks; the symbol; and the exhaustive `switch kind` of `marks(for:traits:)` (`:427`, the
  `switch` at `:430-442`), whose new cases `.timed` and `.label` answer the to-do's slot image unseen and no mark drawn, so their words take
  the to-do's column), `docs/design/native-system.md` (the two looks)
- Create: `…/Tests/DaythreadEditorTests/GuestKindsTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: Task 4 (`GuestRowCell` as it is then); Task 1's look (the column: a to-do's words, 65 px on the web against
  a paragraph's 20; the label there too; the time column 76 px, the title 8 px after it).
- Produces:

```swift
extension GuestRow {
  public enum Kind: Hashable, Sendable {
    case todo, bullet, line          // as before
    /// In a to-do's words column with no mark: a leading text column, then the words; the small text under the words.
    case timed(LeadingText)
    /// A small heading of the guests after it: footnote, in a to-do's words column, no mark, read by VoiceOver as a
    /// header. Never has a tap or actions.
    case label
  }
  public struct LeadingText: Hashable, Sendable {
    public let text: String
    /// Tertiary instead of secondary.
    public let quiet: Bool
    /// The column is as wide as the widest of these at the text size (body, tabular figures), so the rows' words line
    /// up; never narrower than `text`.
    public let widest: [String]
    public init(text: String, quiet: Bool = false, widest: [String])
  }
  public enum Ink: Hashable, Sendable { case primary, secondary, tertiary }
  /// The words' ink (default secondary, a suggestion's); a dimmed guest draws everything tertiary.
  public let wordsInk: Ink
  /// The small text's ink (default secondary).
  public let detailInk: Ink
  /// A system symbol before the small text, in its ink, at its size; nil: none.
  public let detailSymbol: String?
  /// As before, and `wordsInk: Ink = .secondary, detailInk: Ink = .secondary, detailSymbol: String? = nil` last: every
  /// caller unchanged.
  public init(id:place:kind:depth:words:detail:spokenDetail:spokenKind:actions:tap:wordsInk:detailInk:detailSymbol:)
  /// `<spokenKind>, <leading text>, <words>, <small text>`, each left out when empty.
  var spokenLabel: String { get }
}
```

  **The cell.** `.timed`: the time drawn in a label of the cell's own at the to-do's words column (where a `.todo`
  guest's words start), body text with tabular figures (`UIFontDescriptor` feature monospaced numbers), secondary or
  tertiary; the words start after the column (its width the widest of `widest` and `text`, then 8 points, the web's
  `column-gap`): the clear layout text of the content configuration is moved past the column (its leading margin), so
  the system lays the row out with the words there and the small text under them in their column, and `wordsLabel`,
  which draws the words over that layout, follows its text layout guide as now, so they wrap under themselves, never
  under the time. `.label`: footnote words in `wordsInk`, at the to-do's words column, `accessibilityTraits` `.header`,
  no highlight. The small text is `secondaryAttributedText` as now, ONE attributed string led by the symbol as a text
  attachment (`UIImage(systemName:)` at the footnote's style) and a space, both in `detailInk`, the words after them;
  nothing of it is drawn elsewhere or split, and its end is left to 1d.3b's button. A suggestion's look is unchanged.

- [ ] **Step 1: Write the failing tests** (`GuestKindsTests`, the page of `GuestTapTests`; three timed guests after
  `b1`: `e1` `10:30 AM` / `Standup with Lu` / `Thu, Oct 22 · Notes`, `e2` `All day` (quiet) / `Lunch with Kathy` /
  `in Notes`, `e3` `12:00 PM` / a title of sixty characters / `Trip notes`; `widest` `["12:00 PM", "All day"]`,
  `detailSymbol` `arrow.turn.down.right`, `detailInk .tertiary`; `lab` a `.label` `Events` before them; a `.todo` guest `s1`
  after `t1` for the column). Every frame is read in the cell's coordinates from the views the cell draws with: the
  words from `wordsLabel`, the time from the time label (`timeLabel`, internal):
  - `the_time_starts_where_a_to_dos_words_start`: `e1`'s `timeLabel` minX equals `s1`'s `wordsLabel` minX within 0.5,
    at `.large`.
  - `the_titles_line_up_at_every_text_size`: at `.extraSmall`, `.large` and `.accessibilityExtraExtraExtraLarge`, the
    three `wordsLabel` minX equal within 0.5, each at least the widest time's width plus 8 after the `timeLabel` minX;
    no time label truncated (`intrinsicContentSize.width <= bounds.width + 0.5`).
  - `a_long_title_wraps_under_itself`: `e3`'s `wordsLabel` is two lines or more, its minX the same as `e1`'s, and
    greater than `e3`'s `timeLabel` maxX.
  - `the_time_is_tabular_in_its_ink`: `11:11 AM` and `10:00 AM` drawn in `timeLabel`'s font are of one width within
    0.5 (what tabular figures make seen; proportional digits differ there); `e1`'s colour `.secondaryLabel`, `e2`'s
    `.tertiaryLabel`.
  - `the_words_take_their_ink`: `.primary` → `.label`, `.secondary` → `.secondaryLabel`, `.tertiary` →
    `.tertiaryLabel`; dimmed (`actingRow = "e1"`): all three of time, words and small text `.tertiaryLabel`.
  - `the_small_text_starts_with_its_symbol`: `e1`'s secondary text's first run is an attachment whose image is
    `arrow.turn.down.right` and whose tint is `.tertiaryLabel`; then a space and `Thu, Oct 22 · Notes`, its last
    character `s`; the content configuration's `secondaryAttributedText` is that one string (nothing of the small text in
    another view). (Kept, though it reads where the small text is drawn rather than a frame: the symbol is something he
    sees, the attributed text is the one place it can be read, and 1d.3b's button relies on the string's shape.)
  - `the_label_row`: footnote font, `.secondaryLabel`, traits exactly `.header`, `accessibilityLabel` `Events`, its
    words' minX at the to-do's words column; never highlighted (Task 4's rule: it has no tap).
  - `voiceover_reads_the_time_first`: `e1`'s label `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`; with a tap, the
    `.button` trait; without, none.
  - `a_suggestions_look_is_unchanged`: every `GuestRowTests` test passes unchanged; a suggestion's words and small text
    `.secondaryLabel`.
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestKindsTests`. Expected: fails
  to compile (the kinds do not exist; the accepted red). Commit `test(native): a guest row with a time column, a label row, inks and a symbol (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: the events row (time column, title, place with its symbol, inks)
  and the label row.
- [ ] **Step 4:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full; the Mac Catalyst
  build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): guest rows with a time column and a label row, their inks and the small text's
  symbol`.

### Task 8: UI: the events rows on every day page, composed by `DayGuests`

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayGuests.swift` (`place`'s signature and its cache key,
  `Placed.events`, `compose`, `eventsLabelID`, `eventRowID`, `Meaning.openEvent`),
  `…/DaythreadUI/DayViewController.swift` (`suggestionGuests` at `:678-686` becomes `guests(on:of:in:)`: its guard
  `date == today, … page.date == today` at `:679-680` becomes "the page is the day's page drawn", and what stays
  today-only is named below), `native/Tests/TypingFeelTests.swift` (the "no guest" checks at `:515` and `:557` read no
  suggestion and no fold; the events rows of the old fixture are expected), `native/Tests/DayGuestsTests.swift` (its
  calls of `place(on:view:)` become `place(on:view:events: nil)`; `the_same_words_are_placed_once` gains the events'
  source; no other assertion changes), `native/Tests/DayFactsActionTests.swift` (Step 1's fixtures move out; its
  `private` names stay as aliases), `docs/design/native-system.md` (the strings of the table above, but `Couldn't find
  that line`)
- Create: `native/Tests/EventFixtures.swift` (`enum EventFixtures`), `native/Tests/EventRowsScreenTests.swift`

**Interfaces:**
- Consumes: Tasks 3, 5 (`EventRows.of`, `TodoIndex.task(_:)`), 7 (`.timed`, `.label`, inks, symbol).
- Produces (changing Task 3's `place`, which no caller outside `DayGuests` and its tests uses):

```swift
extension DayGuests {
  static let eventsLabelID = "events-label"
  static func eventRowID(_ eventId: String) -> String      // `event:<eventId>`
  /// The column's width samples handed to the editor.
  static let timeColumn = ["12:00 PM", "All day"]

  /// What the events rows are read from: the workspace drawn, its index, and the page and day shown.
  struct EventSource: Equatable {
    let workspace: Workspace
    let index: TodoIndex        // compared through `workspace` only: the index is of it
    let pageId: String
    let day: LocalDate
    static func == (a: EventSource, b: EventSource) -> Bool  // workspace, pageId, day
  }
  // `Placed` gains `let events: [GuestRow]` (the label, when labelled, then the rows).
  /// The suggestions, `N more open`'s place and the events rows on `document`'s words. The words are parsed once
  /// (`Document.blocks`), and those blocks are handed to `EventRows.of`; kept while the words (code units), `view` and
  /// `events` are all the same, so a state with the same words and a new chip places again. `view` nil and `events` nil
  /// place nothing of theirs.
  mutating func place(on document: String, view: DraftView?, events: EventSource?) -> Placed
}
// `compose(_:view:preparing:answer:)` returns `handed` = `composed.adding(placed.events)` in every answer, where
// `composed` is Task 3's (built with `Handed.suggestions(_:)` from the suggestions alone, then `adding` the fold and its
// rows). So `guests` is, in order: the suggestions handed, then `N more open`'s fold and its rows, then the `Events`
// label and the events rows (the web's order at one position, Task 1's look); `suggestionIDs` is the suggestions only,
// which `adding` does not touch. `withheld` never holds events. On another day, or while held, the draft's part is
// empty and `guests` is the events alone (with the fold, while held keeping it).
// Meaning gains `case openEvent(eventId: String)` for `("event:<id>", "open")`.
```

  **The guests.** The label: id `events-label`, kind `.label`, words `Events`, detail `""`, spokenKind `""`, no actions,
  no tap, `wordsInk .secondary`. A row: id `event:<eventId>`, kind `.timed(LeadingText(text: row.time, quiet:
  row.timeIsQuiet, widest: DayGuests.timeColumn))`, words `row.title`, detail `row.place`, spokenKind `""`, no actions,
  `tap: row.target == nil ? nil : Tap(id: "open")`, `wordsInk` from `row.titleInk` (label → `.primary`), `detailInk
  .tertiary`, `detailSymbol "arrow.turn.down.right"`. Places: `.after(lineID: BlockRows.lastRowID(ofBlock: afterId, in:
  blocks))` (none when the words do not hold that block), `.after(lineID: nil)` for no `afterId`.

  **On the screen.** `guests(on:of:in:)` runs for the page `edit` hands the list (a day's live page, any day): it
  builds `EventSource(workspace:, index: todoIndex(of: workspace), pageId:, day: page.date)` and places. What stays
  today-only, as Task 3 left it: `readDraft` and the draft view (`view` is nil on another day), the hold's `draw`, the
  wait, and `N more open` (nil view: no fold). On another day `compose` is called with `answer: .everything`, so
  `handed` is the events alone.

- [ ] **Step 1: The fixtures, moved.** Out of `native/Tests/DayFactsActionTests.swift`, unchanged, into `enum
  EventFixtures` in `native/Tests/EventFixtures.swift`: `heading(_:_:)` (`:20`), `event(_:_:_:)` (`:25`), `trashed(_:)`;
  and out of `native/Tests/DayFactsViewTests.swift`, `document(_:_:_:)` (the document page builder `AllThree` uses);
  each source file keeps its names as `private` aliases. The shared `line`, `row`, `chip`, `page`, `task` stay in
  `DayScreenFixtures.swift`; the harness is built with `Harness(...)` as `DayFactsActionTests.swift:67-70` builds it.
  The app unit test command with `-only-testing:DaythreadTests/DayFactsActionTests` and `DayFactsViewTests`. Expected:
  pass, no assertion changed. Commit `test(native): the events' fixtures shared, unchanged`.
- [ ] **Step 2: Write the failing tests** (`EventRowsScreenTests`, hosted; today `2026-11-26`; today's page `TODO` with
  `r1` a row of `k1`, `Events` heading `h-ev` with `ev-here` (`Standup with Lu`, 09:00), `Notes` heading with `n1`
  (`Pick up the kids`, 16:00) then 40 lines `f1`…`f40`; yesterday's page: `Notes`, `Lunch with Kathy` (no time), then 40
  lines; a document page `Trip notes` with `Flight to Lisbon` (17:30)):
  - `the_rows_follow_the_events_heading`: `orderedItems` after `h-ev`: `event:e-lunch`, `event:e-notes`,
    `event:e-flight`, then `ev-here`; their words `Lunch with Kathy`, `Pick up the kids`, `Flight to Lisbon`; times `All
    day`, `4:00 PM`, `5:30 PM`; places `Wed, Nov 25 · Notes`, `in Notes`, `Trip notes`; taps on the first two only.
  - `with_no_events_heading_the_rows_are_labelled_after_the_carried_rows`: the page `TODO`, `r1`, `r2`, `brought:x1`,
    `Notes`: `events-label` then the rows, right after `brought:x1`.
  - `with_no_events_heading_and_no_carried_or_brought_rows_they_lead_the_page`: a page of plain lines only:
    `events-label` is the first item.
  - `on_a_past_and_a_later_days_page`: yesterday's page shows yesterday's events (a chip dated `2026-11-25` on today's
    page under `Notes`: a row on yesterday's page placed `Thu, Nov 26 · Notes`, with a tap); a later day's page shows its
    own (a chip dated `2026-11-28` on yesterday's page: `Wed, Nov 25 · Notes`); today's page shows neither.
  - `none_on_a_day_without_a_page_on_a_page_in_trash_or_on_todays_page_being_made`.
  - `the_rows_are_drawn_while_suggestions_are_held` (the hold of `DraftHoldTests`: held, the events guests listed, no
    suggestion).
  - `suggestions_then_the_fold_then_the_events_on_one_line`: a page with no `Events` heading whose planning end and
    events anchor are one line: the suggestions, `more-open`, `events-label`, the rows, in that order (the web's, Task
    1's look); `drawnSuggestions` the suggestions only.
  - `the_rows_follow_the_anchor_only_when_a_state_is_drawn`: he types `x` into the `Events` heading's words: the rows
    stay where they were (no list change, `eventRowsReads` unchanged); the next state (his save answered): labelled,
    after the carried rows.
  - `removing_the_heading_draws_the_rows_nowhere_until_the_next_state`: Backspace joins the heading away: no `event:`
    guest listed; the next state places them labelled.
  - `a_new_chip_with_the_same_words_places_again`: a load whose only change is a chip dated today added on yesterday's
    page (today's words, the draft view the same): the new row is listed (the placing's key holds the workspace).
  - `rows_arriving_above_the_typed_line_keep_it_where_it_is`: the caret in a `Notes` line; a load brings a chip dated
    today on yesterday's page: a new row above, the typed line's frame in the window unchanged within 1 point, the
    keyboard up, marked text (when composing) intact.
  - `one_state_parses_the_page_once`: a state drawn: `guests.placings` grew by 1 and `eventRowsReads` by 1.
  - `a_keystroke_composes_nothing`: 20 keys: `eventRowsReads`, `draftReads`, `appliedSnapshots` unchanged.
  - `voiceover_reads_each_row`: `All day, Lunch with Kathy, Wed, Nov 25 · Notes` (a button), `5:30 PM, Flight to
    Lisbon, Trip notes` (not a button), `events-label` a header.
  - `the_line_does_not_count_the_rows`: with a draft, `drawnSuggestions` and the line's count are the suggestions.
  - `DayGuestsTests.events_follow_the_drafts_rows_in_every_answer_and_are_never_withheld` (`.everything`: suggestions,
    fold, events; `.held(keepingMoreOpen: true)`: fold, events; `.held(keepingMoreOpen: false)`: events alone;
    `suggestionIDs` the suggestions in each), and `an_events_rows_report_reads_as_open_event`.
  (`eventRowsReads`: a `private(set)` count on the screen of `EventRows.of` calls, beside `draftReads`; `placings` is
  Task 3's.)
- [ ] **Step 3:** The app unit test command with `-only-testing:DaythreadTests/EventRowsScreenTests` and
  `-only-testing:DaythreadTests/DayGuestsTests`. Expected: fails to compile (the accepted red). Commit `test(native):
  the events rows on every day page (red)`.
- [ ] **Step 4:** Implement. Every hosted test whose page now shows events rows passes as it is, or is listed in
  Corrections with its reason before it is changed (expected: only `TypingFeelTests`' two checks).
- [ ] **Step 5:** The app's unit tests in full (`TypingFeelTests` within its budget unenforced); the Mac Catalyst build.
  Expected: pass.
- [ ] **Step 6: Commit** `feat(native): the day's events as rows of its page, under its Events heading or labelled`.

### Task 9: UI: an events row's tap, the jump to another day, and the events line

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`guestTapped`'s `.openEvent`,
  `openEvent(_:)`, the stored `pendingJump` and `headerLayouts` in the class's body after `handed` (once `:173`),
  `showDay`, `open(_:)`, `layOutHeader`, `factsModel.onEvents`), `…/DaythreadUI/NoticeView.swift` (`Notice.Kind.notFound`,
  4 s), `…/DaythreadUI/DayFactsView.swift` (`DayFactsModel.eventsGo`, stored in the class's body beside `canRetry`
  (`:17-18`); `EventsLineView`'s `isButton` reads it), `native/Tests/DayFactsActionTests.swift`
  (`with_no_events_heading_the_events_line_is_not_a_button` at `:782` becomes
  `with_no_events_heading_the_events_line_goes_to_the_events_label`), `docs/design/native-system.md`
  (`Couldn't find that line`, the events line)
- Create: `native/Tests/EventJumpTests.swift`

**Interfaces:**
- Consumes: Tasks 5 (`TodoIndex.event(_:)`, `target(ofEvent:)`), 6 (`scroll(…position:)`, `scroll(toGuest:)`, `tint`), 8.
- Produces:

```swift
// In `DayViewController`'s body (internal):
/// The jump waiting for its day's draw: that day and the line. Set by `openEvent`; settable so a test can pin the
/// draw's check alone.
var pendingJump: (day: LocalDate, blockId: String)?
/// How many times the header was laid out (`layOutHeader`): what a test waits on for the strip's later layout.
private(set) var headerLayouts = 0
/// An events row's tap (`DayGuests.Meaning.openEvent`), also from tests: the event read again by its id
/// (`index.event(eventId)`, then `index.target(ofEvent:)`) from the index of the workspace drawn last. None, or not
/// `opensADay`: `Couldn't find that line`. This day's page: his composition committed, the keyboard put away, the line
/// scrolled a third of the way down and tinted (`Couldn't find that line` when the list does not draw it). Another day:
/// that day shown in place (`open`), the jump pending for the `showDay` that draws it. Nothing while an action is out;
/// while a merge is handed over, pending for the next draw of this day.
func openEvent(_ eventId: String)

// In `DayFactsModel`'s body:
/// The events line is a button: today's live page is drawn (rows or the heading are there to go to).
var eventsGo = false
```

  **In `showDay`**: after the list was handed the day's page and, for a new day, the offset set back to the top and
  the notice dismissed: when `pendingJump?.day == date`, it is taken; with a live page, `scroll(toRow: blockId,
  animated: false, position: .thirdDown)` and `tint(row:)`, or `Couldn't find that line` when that answers false; with
  none, nothing. `open(_:)` forgets a pending jump of another day than the one it opens. **The events line**: with an
  events guest handed (`events-label`, else the first `event:`), `scroll(toGuest:, animated: false, position:
  .thirdDown)` and `tint(guest:)`; else the heading as in 1d.1; `eventsGo` set in `showDay` (`date == today` and the
  content a page).

- [ ] **Step 1: Write the failing tests** (`EventJumpTests`, hosted; the pages of Task 8 (each with 40 lines after the
  line jumped to, so a third down is reachable on 390 × 844), plus a to-do `k2` `Book the table` open and planned
  today, its row `r-book` on today's page and a row `y-book` on yesterday's page holding a chip dated today at 19:00).
  A wait for "the next turn" is `soon` on what the code makes observable (`headerLayouts`, `notice.shown`,
  `screen.date`, `pendingJump`):
  - `a_row_on_this_page_scrolls_to_its_line_a_third_down_and_tints_it`: the caret in a `TODO` line composing `jin`;
    `event:e-notes` tapped (its cell's `rowWasTapped()`): the composition committed (`onChange` with the words), no
    first responder, `n1`'s top a third of the way down within 1 point, `document.tintView` over `n1`; nothing sent.
  - `a_to_do_rows_chip_goes_to_its_row_on_the_day_it_is_planned`: the row's place `Wed, Nov 25 · TODO`; tapped: still
    today, `r-book` a third down and tinted.
  - `a_row_on_another_day_opens_that_day_and_jumps_after_its_draw`: a notice of today showing (`Added`); `event:e-lunch`
    tapped: `soon { screen.date == 2026-11-25 && pendingJump == nil }`, the notice gone, the `Lunch with Kathy` line a
    third down within 1 point and tinted; the Today tab returns to today at its top.
  - `the_strips_later_layout_does_not_move_the_jumped_line`: after that jump, `soon { headerLayouts > <its count at the
    jump> }` (yesterday's strip differs from today's): the line still a third down within 1 point.
  - `a_line_gone_on_this_page_says_couldnt_find_that_line`: `openEvent("e-gone")`: the notice `Couldn't find that line`
    (kind `.notFound`, no button, 4 s by `noticeSleep`), the offset unchanged.
  - `a_line_gone_on_another_day_says_so_after_its_draw`: `pendingJump = (2026-11-25, "no-such-line")` then
    `open(2026-11-25)`: `soon { notice.shown?.text == "Couldn't find that line" }`, yesterday at its top, nothing
    tinted. (The draw's check alone: a state cannot be landed between a tap and its draw without a fixed wait.)
  - `that_day_with_no_live_page_shows_its_empty_state_and_nothing_more`: `pendingJump` for `2026-11-24`, a day with no
    page, then `open`: `soon { screen.date == 2026-11-24 }`, its empty state, `notice.shown` nil, `pendingJump` nil.
  - `leaving_the_day_first_forgets_the_jump`: Lunch tapped, `open(2026-11-27)` in the same turn, then
    `open(2026-11-25)`: `pendingJump` nil, yesterday at its top, nothing tinted.
  - `a_tap_while_an_action_is_out_does_nothing`: a row action held at the test server; `openEvent("e-notes")`: the
    offset unchanged, `document.tintView` nil, `pendingJump` nil, no notice; released: still nothing.
  - `a_tap_while_a_merge_is_handed_over_is_answered_on_the_page_drawn_after_it`: the merge's save held at the test
    server (as `DraftSuggestionTests` holds one); `openEvent("e-notes")`: the offset unchanged, nothing tinted,
    `pendingJump?.day == 2026-11-26`; released: `soon { pendingJump == nil }`, `n1` a third down and tinted.
  - `a_row_whose_line_is_on_no_day_page_has_no_tap`: `event:e-flight`'s guest has no tap; `openEvent("e-flight")`:
    `Couldn't find that line`.
  - `the_events_line_goes_to_the_first_events_row_a_third_down_and_tints_it` (under the heading: `event:e-lunch`; with
    none: `events-label`).
  - `DayFactsActionTests.the_events_line_scrolls_to_the_events_heading` unchanged (all its events in its own section:
    no rows, the heading at the top).
  - `the_events_line_is_a_button_whenever_todays_page_is_drawn`: `eventsGo` true with rows or the heading; false above
    `No page for …` and above today's page in Trash.
  - `DayFactsActionTests.with_no_events_heading_the_events_line_goes_to_the_events_label`: the events line tapped:
    `events-label` a third down and tinted.
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/EventJumpTests` and
  `-only-testing:DaythreadTests/DayFactsActionTests`. Expected: fails to compile (the accepted red). Commit
  `test(native): an events row's tap, the jump to another day, and the events line landing on the rows (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Couldn't find that line` (4 s, no button); the events line is a
  button whenever today's page is drawn, and lands on the first events row.
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): an events row goes to its line, on this page or another day's`.

### Task 10: The cost, measured

A measurement; no red commit.

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (an events variant), `native/README.md` (the variant),
  `docs/plan/native-phase-1d3a.md` ("Cost, measured")

- [ ] **Step 1: Base and head, the old fixture, one sitting.** Each alone (inside the simulator's lock, no other build
  meanwhile), budgeted
  (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `-only-testing:DaythreadTests/TypingFeelTests`), back to back: main at the
  commit this slice branched from, then this slice's head before any fixture change (its two or three events rows on
  the typed page), each `placed` then `off`, twice. Expected: every run holds its budget (10.56 ms on 300 lines, 4.01 on
  10). If one does not, stop and report: an events row that costs a keystroke breaks §14.1's anti-goal.
- [ ] **Step 2: The fixture change, alone.** `TEST_RUNNER_DAYTHREAD_FEEL_EVENTS` takes `few` (the default: the fixture
  as it was) or `twenty` (twenty chips dated today, ten on past day pages and ten on document pages, so the typed page
  shows twenty events rows, labelled, above the typed line; the screen asserts twenty `event:` guests before typing).
  With it, the README's list of the feel variants gains `TEST_RUNNER_DAYTHREAD_FEEL_EVENTS`. Commit the two alone:
  `test(native): the typing fixture with twenty events rows`. Then, budgeted and alone: `twenty`,
  `few`, `twenty`, `few` (the draft `placed`). Expected: as Step 1.
- [ ] **Step 3:** Write the medians, the machine, the date and the state drawn (what the rows add to a state, against
  `few`) under "Cost, measured". Commit `docs(native): the cost of the events rows, measured` (this plan only).

### Task 11: On the simulator, and the record

**Files:**
- Modify: `native/scripts/ui-test.sh` (the morning server's seed), `native/UITests/MorningUITests.swift`,
  `native/README.md`, `docs/plan/native-parity.md`, `docs/design/native-system.md`, `docs/plan/native-phase-1d3a.md`
  (Status), `PRODUCT.md`
- Create: `tests/evidence/native-phase-1d3a/*.png`

**The seed** (3743, after `morning-lunch`): on today's page, under `Notes` at its end, `morning-kids` `Pick up the kids
` with a chip at `16:00`; a document `Trip notes` (`create-document`) holding `morning-flight` `Flight to Lisbon ` with
a chip at `17:30`; `add-task` `Book the table` on today's page planned today, then its row on today's page saved with a
chip at `19:00` after its words; the day after tomorrow made (`ensure-day`), saved with its `Events` heading removed,
and a chip dated that day on today's `Notes` (`morning-later`, `Call the plumber `, no time). The events line then reads
`Lunch with Kathy · 10:30 AM Standup with Lu`, `+4 more`.

- [ ] **Step 0: The seed**, alone: `native/scripts/ui-test.sh` as above. `"$ROOT/native/scripts/ui-test.sh"
  -only-testing:DaythreadUITests/MorningUITests` before any test changes: expected to fail only where the words
  `+1 more` and the old events-line test are read (the next step's list). Commit `feat(native): the morning server's
  seed gains the events rows' cases`.
- [ ] **Step 1: Write the failing UI tests** (expected words from `Wrapper.today()`; each test ends the app with
  `endTheAppFirstWhenDone`'s pattern):
  - `test_the_events_line_lands_on_the_first_events_row` (rewritten from
    `test_the_events_line_scrolls_to_the_events_heading`): the events line tapped: the cell `All day, Lunch with Kathy,
    <yesterday long> · Notes` on screen, its top within 30 points of a third of the way down the list's area under the
    navigation bar.
  - `test_the_events_rows_show_with_their_time_title_and_place`: the cells after `Events`: `All day, Lunch with Kathy,
    <yesterday long> · Notes`, `4:00 PM, Pick up the kids, in Notes`, `5:30 PM, Flight to Lisbon, Trip notes`, `7:00 PM,
    Book the table, in TODO`, then his `Standup with Lu …` line; the first, second and fourth are buttons, the third is
    not.
  - `test_a_row_on_another_day_opens_it_at_the_line`: Lunch tapped: yesterday's title, `Lunch with Kathy`'s line on
    screen; `Today` returns.
  - `test_a_row_on_this_page_jumps_to_its_line`: `Pick up the kids` tapped with the keyboard up in a `Notes` line: the
    keyboard down, the line on screen.
  - `test_the_label_row_on_a_page_without_an_events_heading`: the day after tomorrow opened through the calendar (the
    day's title, then that date; `Next day` is off on today, `DayContent.swift:33`): a header `Events`, then the cell
    `All day, Call the plumber, <today long> · Notes` (a button: its line is on today's page).
  - The `+1 more` sites: `eventsLine` at `:10` with `+4 more`; `:98`'s check on yesterday reads `+4 more` (so it still
    checks that the line that would show is absent); `:308` and `:309` in
    `test_the_strip_in_dark_mode_and_at_the_largest_text_size` read `+4 more`. Any other `MorningUITests` test that
    measures the page's layout and moves with the rows is taken again, with its reason in Corrections.
- [ ] **Step 2:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/MorningUITests`. Expected: fail.
  Commit `test(native): the events rows on the simulator (red)`.
- [ ] **Step 3:** Make them pass; a defect found in an earlier task's code is fixed with its own failing unit test first,
  in commits of its own (`test(native): … (red)`, `feat(native): …`). Then `ui-test.sh` in full: every earlier UI test
  passes (`DraftUITests` untouched: 3744 gets no event); `TypingFeelTests` within its budget. Commit what made them
  pass (the UI tests' own code) `test(native): the events rows on the simulator`.
- [ ] **Step 4:** Screenshots on the seeded data into `tests/evidence/native-phase-1d3a/`: today's rows under `Events`
  (light, dark, the largest text size), the label row, the events line landing on the rows with the tint, a jump to
  yesterday with the tint, the press of an events row and of `1 more open` on 3744 (or a note that it was seen by eye),
  VoiceOver's labels in the accessibility inspector. Look at each; say in the report anything that cannot be told
  apart, and whether the time column sits where the web's does.
- [ ] **Step 5:** The documents: every string of the table above in `native-system.md` (checked against §14.7 and
  §14.9); `native-parity.md` (the events rows done, with the differences: rows whose anchor his typing removed are drawn
  nowhere until the next state, a row on a page that is not a day page has no tap, the heading fallback of the events
  line as 1d.1, no `RemindersStopped`); the README (the seed's new events, the feel variant); `PRODUCT.md`; this plan's
  Status. Commit `docs(native): what phase 1d.3a holds, with screenshots`.

### Task 12: On his data

Nothing here is code, and Brian does the tapping: the app writes nothing in this slice, but it reads his real workspace.

- [ ] A Debug build against production, signed in by him, his real today beside the web's phone layout: the events rows
  under his `Events` heading (or labelled), the same rows in the same order with the same times, titles and places.
- [ ] A tap on a row of another day's line: that day opens at the line, tinted; a row on this page; a row of a to-do's
  chip; a row on a document page has no tap, as the web's opens a page the app lacks.
- [ ] The events line from today: lands on the first row.
- [ ] A press on an events row and on `N more open`: the system's highlight, nothing left selected; the lines' taps,
  the swipe, the caret and a touch and hold as before.
- [ ] VoiceOver on a row and on the label; the cost line the Debug build logs against "Cost, measured". Record the
  results here and set the Status line.

## Order and independence

- **Task 1 first, alone, as its own pull request** (it touches `src/` and deploys). Task 5 needs its fixture files;
  nothing else does.
- **Tasks 2 and 3 are the day screen, in order** (both edit `DayViewController.swift`); they need nothing else and can
  be built beside Tasks 1, 4, 5 and 6.
- **Task 4 is the editor only** and can start first, beside Task 1. **Tasks 6 and 7 come after Task 4** (Task 6 edits
  `DocumentViewController.swift` and uses Task 4's delegate; Task 7 edits `GuestRowCell.swift`, which Task 4 changed);
  **Tasks 6 and 7 share no source file** (only `native-system.md`, in different entries) and may be built side by side
  after Task 4. (The spike has answered; Task 7 waits for nothing.)
- **Task 5 is the Core only**: beside Tasks 2, 3, 4, 6 and 7, once Task 1's fixtures exist and the lookup fix is on
  the branch; its Step 4's run of the app's unit tests is on a tree with whatever of Tasks 2 and 3 is merged.
- **Task 8** needs 3, 5 and 7 (and so 1 and 2). **Task 9** needs 6 and 8. **Task 10** needs 9. **Task 11** needs all.
  **Task 12** is his.
- **"Beside" means editing.** Every verification step runs `xcodebuild` on the one shared simulator inside the
  simulator's lock (Global Constraints), so the steps of tasks built side by side run one after another; two tasks in
  one checkout also share `native/DerivedData/{app,editor,catalyst}`, so tasks built side by side are in worktrees of
  their own.
- **Two pull requests**: Task 1 alone, then Tasks 2 to 11.

## Cost, measured

Measured 2026-11-29 on an Apple M4 Mac (macOS 27.0.1, Xcode 27.2), the iPhone 17 simulator on iOS 26.5, a Debug build,
as 1d.2b measured (`docs/plan/native-phase-1d2b.md`, "Cost, measured"): the README's budgeted command
(`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1 xcodebuild test ... -only-testing:DaythreadTests/TypingFeelTests`), each run inside
the simulator's lock, the figure of a run its median of five inner runs. Only the runs made through the bounded script
(Step 2's four, and the recheck, including the later repeat of the head's `off`) were bounded to ten minutes (killed and
the lock released after that). Step 1, the warm-ups, the discarded repeat and the failed first `twenty` warm-up were
not; that warm-up hung for fifteen minutes holding the lock until the controller ended it. Main was exported to
a folder of its own (`ac602dbf`, the commit this slice branched from), as was the slice's head before the fixture change
(`f683bae7`, Tasks 1 to 9); the fixture change is `fd1a0094`. One unbudgeted warm-up per tree came first and is not
counted. The sampler beside each run (`ps` every 5 s) saw no other `xcodebuild` in any counted run but one, named below.

**Step 1: main and the head, the old fixture** (ms per keystroke on 300 lines / 10 lines; to the engine's state drawn on
300 / 10; limits 10.56 and 4.01). All eight held their budget:

| tree | draft | first run | second run |
|---|---|---|---|
| main | `placed` | 7.786 / 3.266; 149.4 / 90.5 | 7.828 / 3.282; 151.1 / 90.9 |
| main | `off` | 7.707 / 3.289; 120.6 / 71.6 | 7.724 / 3.452; 123.5 / 71.9 |
| head, 1d.3a | `placed` | 7.721 / 3.413; 151.0 / 92.3 | 7.741 / 3.280; 149.3 / 90.6 |
| head, 1d.3a | `off` | 7.747 / 3.288; 126.0 / 72.1 | 7.759 / 3.769; 127.2 / 76.1 |

The head's typed page already shows the events label and two rows, so the head is main plus those two rows.

- **A keystroke: nothing but noise.** `placed`: the head 7.721 and 7.741 on 300 lines, main 7.786 and 7.828; 3.413 and
  3.280 on 10 lines, main 3.266 and 3.282. `off`: the head 7.747, 7.759 and (the later repeat) 7.740, main 7.707 and
  7.724; 3.288, 3.769 and 3.270 on 10 lines, main 3.289 and 3.452. The 300-line differences are within 0.1 ms either
  way; on 10 lines the head's 3.769 is out of family and its other two runs read as main's.
- **A state drawn, with a draft (`placed`): the same.** Head 151.0 and 149.3 on 300 lines against main 149.4 and 151.1;
  92.3 and 90.6 on 10 against 90.5 and 90.9.
- **A state drawn, with no draft (`off`): the two rows cost about 4 to 5 ms on 300 lines.** Head 126.0, 127.2 and 125.0
  (the later repeat) against main 120.6 and 123.5 (pairs: +5.4 and +3.7 ms); on 10 lines head 72.1, 76.1 (the outlier) and
  71.4 against main 71.6 and 71.9, so under 1 ms apart from the outlier. Four runs a side on one Mac do not fix it
  closer than that, and no run isolated it; what follows is from reading the code.
  Main's `placedGuests` (`DayViewController`, at `ac602dbf`) answered at its first line, with no parse, when the screen
  had no draft view (`guard let view = draftView, ...`). The head's `DayGuests.place(on:view:events:)` returns early only
  when there is neither a drafted view nor an events source (`guard drafted || events != nil`), and today's page always
  has an events source (`composeGuests` hands one to `place` on every day page drawn); so with no draft it now parses
  the shown page's words once per state drawn (`Document.blocks(document)` in `place`, `DayGuests.swift`) to hand
  `EventRows.of` its blocks. With a draft the page was parsed once for the suggestions in main already and `place`
  still parses once, so `placed` does not change. This is the likely cause and is consistent in size with the 300-line
  figure. The cost is **on a page with no draft, one parse of the page per state drawn (about 4 to 5 ms on 300 lines,
  under 1 ms on 10), and none on a keystroke**: `place` is called when a state is drawn or a page merged, never from a
  key, and `off`'s keystroke is main's. A day with no event at all pays nothing: `place` takes an events source whose day has no event in the index as no source, so
  such a page is not parsed (pinned by `a_day_with_no_event_and_no_draft_parses_nothing`). The 4 to 5 ms is for a page
  with no draft on a day that has an event, elsewhere or on the page. The fixture has events, so every figure stands.

**The discarded repeat.** The second `off` run of the head read 3.769 on 10 lines (its twin 3.288), within its budget.
It was repeated at once and that repeat read 10.700 / 4.425 with a state drawn at 166 / 82: it failed its budget on both
pages. It is not counted. The evidence that it was disturbed is those two budget failures and the medians being far from
every other run of the tree; the line `main thread stack while held`, which it also printed, is printed by a standing
test of the feel suite in every run and is no evidence. I read a load average of 13 to 15 on the Mac in the minutes
around it and saw no other `xcodebuild` in its sampler, but the load figure was typed in my shell and is not in any
log. A later repeat read 7.740 / 3.270; 125.0 / 71.4, the head's figures again (`off`, row three of the head above).

**Step 2: the fixture with twenty events rows.** `TEST_RUNNER_DAYTHREAD_FEEL_EVENTS=twenty` has twenty chips dated
today (ten on past day pages, ten on two-a-page document pages): the typed page shows the label and twenty event rows
above the typed line (the screen asserts twenty `event:` guests before the typing and after it). With the head at
`fd1a0094`, `placed`, budgeted, in the order made:

| run | events | keystroke 300 / 10 | state drawn 300 / 10 | held budget |
|---|---|---|---|---|
| 1 | `twenty` | 8.837 / 3.985 | 170.8 / 97.9 | yes (the 10-line figure 0.03 ms under) |
| 2 | `few` | 8.305 / 3.572 | 157.5 / 93.9 | yes |
| 3 | `twenty` | 8.031 / 3.615 | 151.6 / 93.5 | yes |
| 4 | `few` | 8.038 / 3.536 | 154.7 / 93.8 | yes |

The Mac read slower at the time of runs 1 and 2 than in Step 1 (`few` is the head's old fixture, and it read 8.3 and
3.57 against 7.7 and 3.3 an hour before), so the four were put beside the old head once more, back to back, bounded the
same: old head 7.969 / 3.528; 151.7 / 93.7, `few` 7.873 / 3.445; 151.8 / 93.2, old head 7.951 / 3.350; 152.7 / 92.0 (a
second `xcodebuild`, another session's editor tests, appeared in the sampler for 3 s of this run; its figures are in
family with its twin and it is kept, flagged), `twenty` 8.123 / 3.533; 156.4 / 95.9. All held their budget. `few` on
the new fixture reads as the old head does in the same conditions (7.87 against 7.97 and 7.95; 3.45 against 3.53 and
3.35): the fixture change itself (the line is looked up among the list's items; nothing else for `few`) costs
nothing.

**What twenty rows add**, `twenty` against `few` of the same sitting: on a keystroke +0.53, -0.01 and +0.25 ms on 300
lines, +0.41, +0.08 and +0.09 on 10, so at most about 0.5 ms (in three pairs, five of the six signs are positive, the sixth
-0.01), inside the spread between runs of one kind (0.3 to 0.5 ms), and every `twenty` held its budget (limits 10.56 and 4.01; the closest, 10 lines in run 1,
read 3.985, which is the one run of the sitting that read slow throughout). A row is a row of the list, drawn once per
state and not on a key: a keystroke is not asked for them, which is §14.1's anti-goal kept (the sign is positive and small, not proven zero). On a
state drawn they add +13.2, -3.1 and +4.6 ms on 300 lines, +4.0, -0.3 and +2.7 on 10: about 5 ms on 300 lines, 3 on
10, 0.15 to 0.25 ms a row, which the spread between runs (the same fixture reads 151.6 to 170.8) hides in its larger
part. The twenty event rows are read from the index the state already builds (`EventRows.of`), so no per-row search of
the workspace is made.

**Not counted:** the warm-up runs, one per tree (main 7.834 / 3.380; 150.6 / 90.7; the old head 7.944 / 3.491;
153.5 / 94.0, with a second `xcodebuild` of another session in the sampler; the new head, `twenty`, 8.535 / 4.327;
167.9 / 104.3, which also was over the 10-line limit with no budget asked); a first `twenty` warm-up that failed at its
first assertion (the test took the list's item `target - 1` for line 150, and with twenty rows above it that item is
another line) and was ended by the controller after it hung; its lookup is now by the line's id. The discarded
repeat named above.

## Decisions made while building

- **Task 4: the selection path is built** (the check passed, 2026-11-29). On a throwaway branch with the selection path,
  `ui-test.sh` with `RowUITests` (the swipe), `WritingUITests` and
  `DraftUITests/test_n_more_open_then_add_then_undo` passed in one run (20 tests, 1 skipped: RowUITests' landscape
  test, the simulator not turning). A temporary UI test on the draft's server (3744) held real presses while
  `simctl io screenshot` took the screen every ~0.6 s, run on the selection path and again on the base: held on
  `1 more open`, the row draws the list's grey highlight from the finger's touch-down (the base draws nothing), and
  on lifting it opens; slid off, the highlight goes with the scroll and nothing opens; `plus` held dims its own
  symbol and the row stays unhighlighted, and slid off adds nothing; a suggestion's `xmark` held, the same; a touch
  and hold on `Read a chapter`'s words, with and without the keyboard, shows the text's loupe and leaves the caret
  where the finger lifted, the same on both builds (no edit menu after a hold on either). One change seen: on the base
  a held press on the fold (3 s) opened nothing (the tap recognizer gives up on a long press); with the list's
  selection it opens when let go, as a list row of the system's does. This holds for every guest tapped whole, the
  coming events row included: a press held as long as he likes and lifted on the row is its tap.
- **Task 4, after review:** the list's focus (Mac Catalyst, a hardware keyboard, Full Keyboard Access) answers with
  the same `takesPress`: a line's cell is never focusable, a guest tapped whole is. A press reports only the guest it
  came down on: `ListTouches` remembers the item at `shouldHighlightItemAt`, and at `didSelectItemAt` reports nothing
  when a snapshot put another row at that place meanwhile (a selection with no press there, the keyboard's, is the
  row's).
- **Task 4: `UIBackgroundConfiguration.listCell()`**, not `.listPlainCell()`: the latter is deprecated from iOS 18
  (its replacement is `listCell()`), and the minimum here is iOS 26. The tests compare with `listCell()` for the same
  state.
- **Task 8: the placing's key is the words (code units), the draft view and the events' source** (the workspace drawn,
  the page id and the day), as Question 13 settled. `viewChanged()` stays and forgets the placing whatever the key
  says: no placing would be kept wrongly without it, since the view is in the key; it lets the words and rows go with
  the view the screen let go, and Task 3's `the_same_words_are_placed_once` pins it.
- **Task 8: the fold's tap keeps the events last**: `toggleFold` rebuilt the guests as the others then the fold, which
  with events handed would put the fold and its rows after the events. It now hands the suggestions, the fold and its
  rows, then the events (`DayGuestsTests.events_follow_the_drafts_rows_in_every_answer_and_are_never_withheld`).
- **Task 8: the line's state is read before the hold decides**, as before Task 3 (`preparing` reads the model's clock;
  Task 3 had moved it after `hold.draw`). Its own commit, first.
- **Task 8: an events row's tap reads as `openEvent` and does nothing yet**: Task 9 opens its line. The row is a button
  already (its tap is handed), so VoiceOver and the list's highlight are as they will be.
- **Task 8: the counts tests read are the screen's `placings` and `eventRowsReads`**, read from `DayGuests`, where the
  placing and `EventRows.of` run.
- **Task 8: the events line's entry in `native-system.md` is unchanged**: "now a button whenever today's live page is
  drawn" is Task 9's, and so is `Couldn't find that line`.
- **Task 8, after review: on another day the placing's key decides**: the screen's `showDraft(of: nil, …)` called
  `viewChanged()` at every draw of another day, so the placing was parsed again whatever the key held. It now forgets
  only a view it read and lets go (`draftViewOf != nil`); `a_new_chip_with_the_same_words_places_again` pins the key on
  yesterday's page. The events rows' anchor is never the template's empty slot (its to-do `editor-task:…` is none of
  the workspace's, so `EventRows` stops before it): with a fill in the slot's place, the rows come before it, after
  `TODO` (`a_hidden_fill_slot_after_the_rows_anchor_draws_the_rows_before_it`).
- **Task 9: the jump to another day is taken at the end of the `showDay` that draws that day**: `openEvent` reads the
  event again (`index.event`, then `target(ofEvent:)`) from the index the rows were last composed with, commits his
  composition, puts the keyboard away, sets `pendingJump` and calls `open(day)`. The `showDay` that draws the day hands
  the list its page (`edit`, whose draw ends any earlier keep), sets the offset back to the top and dismisses the
  notice for the new day, then, last, takes the jump: `scroll(toRow:animated: false, position: .thirdDown)` and
  `tint(row:)`, or `Couldn't find that line`. The strip's height reaches the list on a later turn (`layOutHeader`,
  counted by `headerLayouts`), and the keep holds the row there.
- **Task 9: "while an action is out" and "while a merge is handed over", as the code has them**: a guest is held
  while either holds (Task 4: it takes no press), so he sees nothing happen; `openEvent` called meanwhile does nothing
  while an action is out, and while a merge is handed over (`merging`, from the merge's start to the engine taking it)
  it leaves the jump pending for the draw after it. The test holds the hand-over in the store (`holdPut`, as
  `DraftHoldTests` does): a save held at the server does not hold it, since the engine takes the merge before its save
  goes. A tick is no action out (the outbox takes it): the test holds a swipe's `Tomorrow`.
- **Task 9: the test pages put each line jumped to below a third of the screen at the page's top** (a line above it
  cannot be scrolled down to it): today's `TODO` has eight lines under `r1`, yesterday twenty lines before `Notes`,
  and the label's page in `DayFactsActionTests` eight to-do rows before it.
- **Task 9, after review: a deferred jump lives until the first draw at which no merge is being handed over, and no
  longer**: `takePendingJump` returns while `merging`; otherwise it clears the jump whatever its day, and acts only
  when its day is the one drawn, the content is a live page and no line took the keyboard since the tap (he went on
  doing something else; `DocumentViewController.lineHasKeyboard`, the editor's one new read). It is cleared too in
  `showDay`'s draw with no copy shown (a sign-out, another account's copy) and when the screen goes off screen
  (`viewDidDisappear`: no draw comes while it is away). So midnight during the hand-over, a sign-out, a tab switch or
  his typing drops the jump instead of firing it later on another page.
- **Task 9, ruled: `Couldn't find that line` replaces whatever notice shows**, as every notice does, one offering an
  Undo included. From a real tap that needs the line to have left the list after the rows were composed, in the
  instant before the next draw, with a `Skipped` notice's Undo showing. Cost if wrong: that Undo is lost in that
  instant.
- **Task 11: the new UI tests were green at once**, since Tasks 1 to 9 built what they read; the red is Step 0's run (the
  seed alone: every `MorningUITests` test failed at `open()`'s wait for `+1 more`, the only `+1 more` the tests read
  before Step 1). Each new test was then seen to fail once against the rule it pins turned the other way, a change not
  committed (as Tasks 2 and 3): the events line landing at the top (`the first events row a third down (341.0): (0.0,
  116.0, …)`), every row given a tap (`[true, true, true, true]`), no `open(day)` (`yesterday`), no `endEditing`
  (`the keyboard down`), the label without the header trait (`the label is a header`). Accepted by the controller: the behaviour was built red-first in Tasks 5 to 9; here the red
  is the seed alone and five mutations each seen failing.
- **Task 11: a cell's button and header traits are read from the snapshot's own `traits`** (`MorningUITests.traits(of:)`):
  UI automation lists a list cell with the button trait as a cell and has no public reading of its traits. The key's
  absence fails the test rather than skipping it.
- **Task 11: the tests reach the rows by the events line** (it lands on them), and the tap with the keyboard up drags
  the page only within the space above the keyboard (a drag into it puts the keyboard away, `keyboardDismissMode =
  .interactive`).
- **Task 11: no other `MorningUITests` test moved with the rows**: the thirteen other 1d.1 tests pass with the seed's new
  rows unchanged but for `+4 more`.
- **Final wave, item 1: the keep ends with any scroll that is not its own, by callbacks, not by comparing offsets.**
  `scrollViewDidEndScrollingAnimation` ends it unless the animation is the jump's own (a flag set only when an animated
  `.thirdDown` scroll actually started; any move without animation, or another animated move, clears it); a drag, the
  status bar's scroll to the top, every move the editor makes itself (`setContentOffset(clamped:)`, the
  `scrollToItem` that brings a line given the caret on screen) and a snapshot after which its row is not listed end it
  too. The calls found that move the offset outside the editor: the day screen's `scrollToTop()` (animated: now ended
  when its animation ends) and `showDay`'s scroll to the top on another day (not animated, after `edit` of another
  page, which already ends the jump). No jump is animated today (both callers of `.thirdDown` pass `animated: false`).
  Comparing "where the keep left him" with the offset found in `headerDidChange` was not used: between the strip's
  height change and the deferred `headerDidChange`, a layout pass can already move the rows (the list keeps the rows
  it shows when a header above scrolls off, and moves them when the header is on screen), so a keep that should hold
  would read as broken. Cost if wrong: a scroll that is neither animated nor a drag nor the editor's own (none in this
  codebase; VoiceOver's and the keyboard's page scrolls are animated, a hand check on a device) leaves the keep set.
- **Final wave, item 2: while a line has the keyboard, `headerDidChange` keeps the typed line and ends the keep.**
  The jump is honoured only with no line holding the keyboard, and once one holds it at a header change it is not
  honoured later either. Cost if wrong: after the events line is tapped with the keyboard up, the strip's later layout
  can move the rows jumped to (his line stays where it is).
- **Final wave, item 3: an account change ends the jump.** `edit(…, afresh: true)` ends the kept jump and the tint
  even for the same page id; the screen's `pendingJump` records the owner of the state it was set under (a `didSet`,
  so the existing tests that set it by hand keep their tuple), and `takePendingJump` drops a jump whose owner is not
  the state's. Cost if wrong: none seen; a jump set while no owner is known (nil) is taken only under nil.
- **Final wave, item 4: a tint posts `.layoutChanged` with the tinted row's cell** (through an injectable poster, as
  `reducesMotion` and `tintSleep` are), so VoiceOver's cursor moves to the row pointed at; nothing is posted for a row
  not listed, or one with no cell drawn. What VoiceOver then reads, on this page and after another day is drawn, is a
  hand check on a device. Cost if wrong: VoiceOver's cursor stays where the activation left it.
- **Final wave, item 6 (found by CI): a hidden cell is not a line on screen.** UIKit keeps a cell it moved off screen,
  hidden, until it reuses it, and `cellForItem` still answers with it; the list's offset set to the top and back to
  his line twice, each laid out at once, leaves the first line's cell so (found by trying, reproduced every run). When
  the caret's row left, the editor took that line for one on screen, gave the keyboard to its text view in the hidden
  cell, which cannot take it, and the keyboard was lost. Every lookup now goes through `shownCell(at:)`, which answers
  nil for a hidden cell: the caret's hand-over (`place(caretIn:)`, the successor line read before a redraw), the
  composing row's look and read, `sourceRect(ofRow:)`, the tint's VoiceOver post and the press's report. `scroll(to:)`,
  `placeTint()` and `revealCaret` read layout attributes or the focused line, never a cell. Cost if wrong: none seen;
  a line whose only cell is hidden is scrolled to first, as one with no cell always was.
