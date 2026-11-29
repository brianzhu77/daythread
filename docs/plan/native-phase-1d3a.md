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

**Needs on main before Task 2 is built:** the lookup fix on `claude/native-lookup-t1` (`TodoIndex.task(_:)`, the index
handed to `BlockRows.rows(for:in:facts:index:)`, the typing fixture's to-dos last). Task 5 consumes `TodoIndex.task(_:)`.

**Status (2026-11-29):** planned; nothing built.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. Exempt here: Task 1 (the web: its files are
  the expectations later tasks fail against), Tasks 2 and 3 (code moved unchanged, then tests of what it already does:
  each new test is seen to fail once against the rule it pins turned the other way, and that change is not committed),
  Task 10 (a measurement), Task 12 (his checks), and within Task 4 the simulator check (a look, recorded).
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
  the new 4-second kind (Task 9); the guest's menu button needs `GuestRow.Action` kept a struct and the small text laid
  out as the spike of §14.6 found (Task 7 is written for the small text staying `secondaryAttributedText`; see
  "Questions the plan raised").
- Never start anything on, or point a test at, port 3000, and never read `.daythread-local/`. Never set a model
  variable (`OPENROUTER_API_KEY`, `OPENROUTER_MODEL`, `OPENROUTER_BASE_URL`) for a server a test starts: `ui-test.sh`
  removes them from every server's environment, and that stays. Simulator: only `name=iPhone 17,OS=26.5`,
  never launched against production. Screenshots are of seeded data only. **Before each `xcodebuild` run, wait until
  `pgrep -x xcodebuild` has been empty twice, 15 seconds apart** (not `-f`, which matches the waiting command itself).
  The one simulator is shared; a typing measurement counts only from a run that was alone. `-project` and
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
- Commit messages: `feat(native): …`, `test(native): …`, `docs(native): …`, English only, each ending with the line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path) and the `pgrep -x xcodebuild` wait before each:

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
| An events row's place, after the `arrow.up.right` symbol | `Thu, Oct 22 · Notes`, `Thu, Oct 22` (another day page, with and without a section); `Trip notes`, `Untitled` (a page that is not a day page); `in Notes`, `on this page` (this page) | `backLabel`, `displayPageTitle` (Task 1) |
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
  `DayEvent` without a to-do; Swift's `DayEvent` gains `taskId` with an initialiser default of nil, which every case's
  chip (none is in a to-do row) also reads. The rows' cases are a new file.
- **The section, the holder's page date and its page's title are kept by the index beside the events**
  (`TodoIndex.linePlace(ofEvent:)`, Task 5), not on `DayEvent`: the web's `DayEvent` has no section, and the Core's
  event tests compare whole values.
- **The web's rows pass `e.line` alone to `LineRefChip`** (no `taskId`), and `resolveLine` finds the to-do by reading
  the line's row; the app takes the to-do from the walk (`DayEvent.taskId`). The same answer; the app reads no page.
- **`EventRows.of` takes the page's blocks, not the page** (§14.8 writes `EventRows.of(page:in:index:)`): the rows are
  placed on the words the guests are placed on, which are his when his typing is ahead of the state
  (`DayViewController.edit`, `mine`). "Parses no page" (§14.7) means no other page: the page shown is parsed once per
  state for the guests' places, as it is today for the suggestions (`placedGuests`).
- **`LineTarget.resolve` reads no page for an events row**, at composing and at the tap: the line is one the index's
  walk met holding the chip, so it is on its live page; a to-do's rows come from the index. It parses pages only for a
  target the index did not meet (the shared cases' plain, moved, trashed and gone lines).
- **At the tap the event is read again by its id from the index of the workspace drawn then**, and its line resolved
  from that (§14.7's "resolved again"): the web draws its rows again from the workspace on every change, so its target
  is always the current holder. An event no longer among the day's events reads `Couldn't find that line`.
- **The index's rows of a to-do are on live pages only** (no Trash, no template, no draft: `TodoIndex.isLive`); the
  web's `rowsOf` also holds rows on a page in Trash and on the day template. The answers differ only where neither leads
  to a tap the app offers (the app taps only a live day page); a to-do whose only row is in Trash resolves alike
  (`events/targets.json` pins it).
- **The resolve sorts the index's rows as the web does with the rows' place in the index's list as the last key**:
  Swift's `sort` is not documented as stable, and the web's comparator answers 0 for two rows of one page in document
  order and for two pages of one kind in stored order.
- **"Where his rows' words start" (§14.7) is read as a to-do row's words column** (the web indents its rows by
  `--event-rows-indent: 45px`, its rows' text column, past the box): the time column and the label row start where a
  to-do's words start. Task 1's look confirms it on the web's phone layout; if the web's time starts at a paragraph's
  words, Task 7 uses the paragraph's column and this line is corrected.
- **The place's ink is the tertiary colour** (§14.7 is silent; the web's `.line-ref-where` is `--ink-3`), its symbol
  too.
- **A title on this page that has no words is in the secondary colour, not the tertiary** (the web's
  `.day-event.is-here .day-event-title` outranks `.day-event-title.is-untitled`).
- **The time column is as wide as the wider of `12:00 PM` and `All day` at the text size** (§14.7 names `12:00 PM`):
  `All day` sits in the same column, and is not to be cut at any size.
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
  are unchanged; `GuestTapTests`' helper `tap(_:at:)` drives the list instead.
- **The events rows are composed for the page the list is handed through `edit`**: a day's live page. None on the
  stand-in page of a day being made, on a day without a page, or on a page in Trash (§14.7).
- **The typing fixture already holds two or three chips dated today** (`TypingFeelTests.swift:317, 363, 1188`): from
  Task 8 they are events rows on the typed page, so the feel test's "no guest" checks (`:515`, `:557`) read "no
  suggestion and no fold" (only `event:` and `events-label` guests). The old fixture on the new code is Task 10's first
  measurement.
- **The 1d.1 hosted test `with_no_events_heading_the_events_line_is_not_a_button`** (`DayFactsActionTests.swift:782`)
  is rewritten in Task 9: its page now has an events row (the chip is on this page, under no heading), so the line goes
  to the label.
- **The morning server's seed (3743)**: `Lunch with Kathy` is the all-day row (§14.10's "an all-day event"); the three
  new chips are timed after 10:30, so the events line keeps its first two and reads `+4 more` where it read `+1 more`
  (`MorningUITests.swift:10, 308`). And the day after tomorrow gains a page with its `Events` heading taken out and a
  chip dated that day, so the label row is seen on the simulator (beyond §14.10's list; it adds no event to today).
- **The typing budget's "skipped suggestion with `Another day`"** (§14.10) is 1d.3b's: 1d.3a measures twenty events
  rows.
- A correction found while building is written here with its reason before the code that follows it.

## Questions the plan raised (decided; the controller may overrule any)

Each names the option taken, the other, and what it costs if wrong.

1. **The small text of a guest stays the content configuration's `secondaryAttributedText`** (no word from the spike of
   §14.6 when Task 7 was written). Otherwise it moves to a label of the cell's own in 1d.3a: Task 7 then starts with that
   move as its own commit (every `GuestRowTests` test unchanged, the small text's place within 0.5 point of where it was
   at three text sizes), its symbol is laid in that label, and `the_small_text_starts_with_its_symbol` reads the label.
   Nothing else in this plan changes. If wrong: one step more in Task 7, before 1d.3b is planned.
2. **The time column starts at a to-do's words column**; the other is a paragraph's. Task 1's look decides. If wrong:
   one constant in Task 7 and its first test.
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
    tap passes through) can be rejected alone, and Task 7 can wait for the spike's word.

## Review Focus

1. **The list's selection against the lines' own touches**: a tap in a line's words (the caret where it lands), the
   tap under the last line, a touch and hold on a line's words, a to-do row's swipe, a guest's button, a held guest, a
   line during a composition. Only a guest with a tap is highlighted, nothing stays selected, and no line's touch
   changes. Task 4 (the simulator check; `a_line_is_never_highlighted_or_selected`,
   `a_guest_with_only_buttons_is_never_highlighted`, `a_held_guest_is_never_highlighted`,
   `a_selection_reports_the_tap_and_is_taken_away`, `the_keyboard_stays_with_his_line_through_a_press`).
2. **Where a tap on a to-do's chip goes**: an open to-do planned on another day, a done one, one with rows on several
   pages and none on its planned or finished day, two rows on one page, two pages of one date, the to-do gone, a
   cut-and-pasted line, a page in Trash. Task 5 (`targets_are_the_webs`, `rows_of_a_to_do_are_taken_in_the_webs_order`,
   `two_rows_on_one_page_keep_document_order`) and Task 9 (`a_to_do_rows_chip_goes_to_its_row_on_the_day_it_is_planned`).
3. **The anchor and the own section as his typing moves the page**: the heading renamed or removed, a line nested in
   the section, no heading (after the carried and brought rows, at the start of the page), the rows beside suggestions
   and `N more open` on one line, a hidden fill slot, rows arriving above the line he types in. Task 5
   (`rows_are_the_webs`), Task 8 (`the_rows_follow_the_anchor_only_when_a_state_is_drawn`,
   `removing_the_heading_draws_the_rows_nowhere_until_the_next_state`, `events_then_suggestions_then_the_fold_on_one_line`,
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

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Modify: `src/components/event-words.ts` (new exports), `src/components/event-rows.tsx` (imports them; `rowsFor`,
  `eventsAnchor`, `rowTime` re-exported, `RowsAnchor` defined from `EventsAnchor`), `src/components/page-title.tsx`
  (re-exports `displayPageTitle`), `tests/event-words.test.ts`, `scripts/export-core-fixtures.ts` (two new areas after
  `events/headings.json` near `:1153`; the README's list near `:2160`)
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
    `brought:`-prefixed line, then a heading of his); `no heading and no rows: at the start of the page`
    (`afterId: null`); `another day page with a section and without` (`Wed, Nov 25 · Notes`, and the chip above every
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
  **record two things in the pull request and in this plan's Corrections**: (a) at one position the events rows come
  before the draft's suggestions (§14.7), (b) whether an events row's time starts where a to-do's words start or where
  a paragraph's do (measured against a to-do row and a paragraph of the same page).
- [ ] **Step 5: Commit** `feat(native): the events rows' words in event-words.ts, with their shared cases`.

### Task 2: UI: `SuggestionHold` out of the day screen, behaviour unchanged

The code moves as it is first, with every test unchanged; then the value's own tests. No red commit (Global
Constraints).

**Files:**
- Create: `native/Packages/DaythreadUI/Sources/DaythreadUI/SuggestionHold.swift`, `native/Tests/SuggestionHoldTests.swift`
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`lastTyped`, `holdVisit`, `revealed`,
  `held`, `holdKeepsMoreOpen`, `releaseDue`, `letThrough`, `holdLeft`, `waitOutTheHold`, `releaseHold`, `endHold`,
  `forgetHold`, `becameActive`, the visit check at the top of `showDay`, `document.onTyped`), the Xcode project's
  `DaythreadTests` target (the new test file)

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
  the `DraftView` and `DraftView.Suggestion` extensions at `:1798-1836`), the Xcode project's test target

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
  /// that changes neither parses no page again.
  mutating func place(on document: String, view: DraftView?) -> Placed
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
- [ ] **Step 2: Its own tests** (`DayGuestsTests`, hosted; the draft of `DraftDecisionTests`: `i1` `Book the flights`
  filling the template's empty to-do slot, `i2` `Call the dentist` after it, `i3`, `i4`; `moreOpen` `["t-fix",
  "t-water"]`, `Fix the bike` made `2026-11-19`; `DraftView.of` over the hosted fixtures' workspace), each seen failing
  once against its rule turned the other way:
  - `a_suggestion_follows_its_anchors_last_row_and_a_fill_takes_its_slots_place`: `i2`'s place `.after(lineID: <the
    slot's last row>)`; `i1`'s `.replacing(lineID: <the slot>)`; a suggestion whose anchor is not in the words: absent.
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
  - `a_reported_action_reads_as_what_it_means`: `("i2", "apply")` → `.apply(itemId: "i2")`, `("i2", "skip")` →
    `.skip`, `("more-open", "toggle")` → `.toggleFold`, `("more-open:t-fix", "add")` → `.add(taskId: "t-fix")`,
    `("i9", "apply")` (not handed) → `.nothing`, `("more-open", "add")` → `.nothing`.
  - `the_visit_ending_folds_it`.
- [ ] **Step 3:** The app unit test command with `-only-testing:DaythreadTests/DayGuestsTests`, then all of
  `DaythreadTests`. Expected: pass. Commit `test(native): DayGuests' own tests`.

### Task 4: Editor: a guest row tapped whole answers a press (checked first)

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift` (`collectionView`'s
  `allowsSelection`, a private delegate object `ListTouches` beside `TapsUnderLines`), `…/Cells/GuestRowCell.swift` (the
  recognizer goes; `backgroundConfiguration`; `rowWasTapped()` kept), `…/Tests/DaythreadEditorTests/GuestTapTests.swift`
  (its `tap(_:at:)` helper, and the three tests that used `rowTap`: `a_tap_on_the_row_reports_its_tap`,
  `a_tap_on_a_button_reports_only_the_button`, `while_actions_are_held_a_tap_reports_nothing`, their assertions kept),
  `docs/design/native-system.md` (the press)
- Create: `…/Tests/DaythreadEditorTests/GuestPressTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: 1d.2b's `GuestRow.Tap`, `GuestRowCell.rowWasTapped()`, `reportGuestAction(_:of:)`.
- Produces: no public API. Internal: `DocumentViewController.highlights(_ item: ListItem) -> Bool` (what the delegate's
  `shouldHighlightItemAt` and `shouldSelectItemAt` answer: a `.guest` whose guest has a `tap`, while the actions are not
  held; never a `.line`).

  **The selection path (built when the check passes):** `allowsSelection = true`; `ListTouches` (a private
  `NSObject, UICollectionViewDelegate`) answers `shouldHighlightItemAt` and `shouldSelectItemAt` with `highlights`, and in
  `didSelectItemAt` deselects the item at once, animated (`deselectItem(at:animated: true)`), then calls the cell's
  `rowWasTapped()` (which reports through `reportGuestAction`, refused while held or for a guest no longer drawn). The
  cell's `backgroundConfiguration = .listPlainCell()`, so the highlight is the system's colour and timing; the
  `UITapGestureRecognizer`, `rowTap` and `takesRowTap(at:)` go. `accessibilityActivate()` stays the cell's.
  **The fallback (built when the check fails):** `allowsSelection` stays false; the cell tracks its own touch (began
  over no button, moved out, ended inside, cancelled) and sets `isHighlighted` while it is pressed and inside, so the
  same `.listPlainCell()` background draws the system's highlight; ended inside calls `rowWasTapped()`. Tests drive it
  through an internal seam `press(_ phase: PressPhase)` the tracking calls (`began`, `moved(inside: Bool)`, `ended`,
  `cancelled`).

- [ ] **Step 1: The check, on the simulator** (a throwaway branch, nothing of it committed): the selection path built
  on the fold of `N more open`. Run `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/RowUITests` (the
  to-do row's swipe), `-only-testing:DaythreadUITests/WritingUITests` (a tap in a line's words, the tap under the last
  line), `-only-testing:DaythreadUITests/DraftUITests/test_n_more_open_then_add_then_undo` (the fold's tap and the
  `plus`); then by hand on the draft's server (3744), the app launched by `ui-test.sh`'s environment: a touch and hold
  on a line's words (the text's loupe and its menu), a press on `1 more open` held (screenshot while held if the tool
  allows, else say it was seen by eye), a press on `plus`. Record in "Decisions made while building" what was seen and
  which path is built. Expected: every listed UI test passes; nothing of the lines' touches changed.
- [ ] **Step 2: Write the failing tests** (`GuestPressTests`, on screen, 390 × 844, the page of `GuestTapTests`: `h1`
  `TODO`, `t1` with `n1` under it, `t2` empty, `b1`, `h2` `Notes`, `p1`…`p40`; `f1` the fold after `b1` with `Tap(id:
  "toggle", disclosure: .folded)`; `g1` a suggestion after `t1` with `apply` and `skip`, no tap). For the selection
  path the helpers ask the list's delegate, as a touch would; for the fallback they drive `press(_:)`:
  - `a_guest_with_a_tap_is_highlighted_while_pressed`: `f1`'s item: highlight allowed; `cell.isHighlighted` true while
    pressed, and its background is `UIBackgroundConfiguration.listPlainCell()` updated for that state (the same
    resolved colour, light and dark).
  - `a_selection_reports_the_tap_and_is_taken_away`: pressed and let go: `onGuestAction` gets `("f1", "toggle")` once;
    `indexPathsForSelectedItems` empty after one turn; `cell.isSelected` false.
  - `a_line_is_never_highlighted_or_selected`: `t1`, `p3`, `h2`: neither allowed.
  - `a_guest_with_only_buttons_is_never_highlighted`: `g1`: not allowed; its `checkmark` button reports `apply` as
    before.
  - `a_held_guest_is_never_highlighted`: `pausesRowActions = true`, and `actingRow = "f1"`: `f1` not allowed; nothing
    reported.
  - `the_keyboard_stays_with_his_line_through_a_press`: the caret in `p3`; `f1` pressed and let go: `p3` still first
    responder, `onChange` never called.
  - `a_guest_no_longer_drawn_reports_nothing`: `setGuestRows([])` between the press and the let-go: nothing reported.
  - `voiceover_activation_is_the_cells`: `accessibilityActivate()` reports `toggle`, as before.
  - The three `GuestTapTests` above, through the new helper, assertions unchanged.
- [ ] **Step 3:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestPressTests` and
  `…/GuestTapTests`. Expected: fail (the cell's background is not set; the list allows no highlight). Commit
  `test(native): a guest row tapped whole answers a press, and only such a row (red)`.
- [ ] **Step 4:** Implement the path Step 1 chose. In `native-system.md`, the guest rows' entry: a row tapped whole
  takes the list's own highlight while pressed (the system's colour and timing), a row with only buttons and a held row
  none, and nothing stays selected.
- [ ] **Step 5:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full (`DraftMoreOpenTests`
  unchanged); the Mac Catalyst build; the three UI test runs of Step 1 again. Expected: pass.
- [ ] **Step 6: Commit** `feat(native): a guest row tapped whole takes the list's highlight while pressed`.

### Task 5: Core: where each event's line is, where a tap on it goes, and a day page's events rows

**Files:**
- Modify: `native/Packages/DaythreadCore/Sources/DaythreadCore/DayEvent.swift` (`DayEvent.taskId`,
  `EventCollector.Holder`, `EventCollector.read`, `events(pages:)`), `…/TodoIndex.swift` (the walk hands each block its
  top-level heading; `linePlace(ofEvent:)`), `…/DraftPlanning.swift` (`level` made internal for `DayRowPlace`),
  `…/Tests/DaythreadCoreTests/Fixtures.swift` (nothing if `Fixtures.cases` reads both files; else a loader for
  `rows.json`'s object)
- Create: `…/DaythreadCore/LineTarget.swift`, `…/DaythreadCore/EventRows.swift` (with `DayRowPlace`),
  `…/DaythreadCoreTests/LineTargetTests.swift`, `…/DaythreadCoreTests/EventRowsTests.swift`

**Interfaces:**
- Consumes: Task 1 (`events/rows.json`, `events/targets.json`); `TodoIndex.task(_:)` (the lookup fix);
  `DayWords.longLabel`, `InlineText.plain(_:pageDate: nil)`, `JavaScriptSpace.trimmed`, `Block.isTaskRow`, `flattened`.
- Produces:

```swift
extension DayEvent {
  /// The to-do of the row holding the chip (`rowTaskId`), as the web's `DayEvent.taskId`; nil for another line.
  public let taskId: String?   // stored; the memberwise init takes `taskId: String? = nil` last
}

/// Where an event's line is, as the index's walk met it: the nearest top-level heading above it (`sectionTitleOf`,
/// its words trimmed as JavaScript's `trim`, a chip read with its year; "" for none, a heading line its own words),
/// and its page's date (a day page) and title (the first page of that id, as `liveTitle`).
public struct EventLinePlace: Hashable, Sendable {
  public let section: String
  public let pageDate: LocalDate?
  public let pageTitle: String
}
extension TodoIndex {
  /// Of the event's chosen holder; nil for an id the index has no event of.
  public func linePlace(ofEvent id: String) -> EventLinePlace?
}

/// A link to one line (`LineTarget`, `page-refs.ts`).
public struct LineTarget: Hashable, Sendable {
  public let pageId: String
  public let lineId: String
  public let taskId: String?
  public init(pageId: String, lineId: String, taskId: String? = nil)
  /// The event's own holder.
  public init(_ event: DayEvent)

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

  /// `resolveLine`: a to-do's line follows its to-do (its rows in the web's order: day pages newest first, then the
  /// other pages in the workspace's order, on one page in document order; an open to-do to its row on its planned day, a
  /// done one to its row on the day it was done, else its planned day, otherwise the first of its rows); any other line
  /// is on its page, or wherever a page holds its id. `index` is of `workspace`. Reads no page for a line the index met
  /// holding a chip (every events row's); parses the target's page, and then the others, only for another.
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
    /// `backLabel`.
    public let place: String
    /// Where a tap goes, resolved now; nil: no tap (its line is on no live day page).
    public let target: LineTarget.Resolved?
    /// `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
    public var spokenLabel: String { get }
  }
  public let rows: [Row]
  public let anchor: Anchor
  /// The day's events (`index.events(on: day)`) less those whose chip is in a line of this page's own `Events` section
  /// (the lines under its top-level heading titled `Events`, nested lines included, to the next heading of that level or
  /// higher), with their words, inks and targets; nil when none is left. `blocks` are the page's top-level blocks as
  /// the list draws them. Parses no page.
  public static func of(blocks: [Block], pageId: String, day: LocalDate, index: TodoIndex) -> EventRows?
}

extension EventWords {
  /// `rowTime`.
  public static func rowTime(_ time: String?) -> String
}

/// Internal: where a new day row goes (`dayRowInsertIndex`) and, past the brought lines (ids starting `brought:`, by
/// code units), `broughtInsertIndex`; `isTask` answers whether a to-do id is the workspace's (`index.task(_:) != nil`).
enum DayRowPlace {
  static func insertIndex(in blocks: [Block], isTask: (String) -> Bool) -> Int
  static func broughtInsertIndex(in blocks: [Block], isTask: (String) -> Bool) -> Int
}
```

  **The walk.** `TodoIndex.rows(in:of:at:day:chips:sources:)` passes each top-level block's nearest top-level heading
  (the last top-level `heading` block met on the page, the block itself when it is one) down to its nested blocks;
  `EventCollector.read(_:on:pageDate:taskId:section:)` takes the block's `taskId` (`isTaskRow`'s) and the heading
  **block**, and the section's words are read (`InlineText.plain`, `JavaScriptSpace.trimmed`) only for a holder kept,
  so a page with no chip reads no heading's words. `events(pages:)` fills the places beside the events.

- [ ] **Step 1: Write the failing tests.**
  - `LineTargetTests.targets_are_the_webs`: `events/targets.json` (`cases.count ==` the file's count, written as a
    number), each `LineTarget(...).resolve(in:index: TodoIndex(workspace))` equal to `resolved` (`state`, `pageId`,
    `blockId`, `day`).
  - `rows_of_a_to_do_are_taken_in_the_webs_order`: pages stored as a document page `doc-a`, `day:2026-11-20`,
    `day:2026-11-24`, each with a row of open `k1` planned `2026-11-26` with no row that day: `index.rows(of: "k1")` is
    `doc-a, 11-20, 11-24` (the index's order), and the resolve lands on `day:2026-11-24`'s row, `.moved`, day
    `2026-11-24`.
  - `two_rows_on_one_page_keep_document_order`, and `two_day_pages_of_one_date_keep_the_stored_order`.
  - `an_events_target_reads_no_page`: `LineTarget.pagesRead` (an internal counter the general path counts) is 0 after
    `EventRows.of` over a 300-page workspace with twenty events, and after resolving each row's event again.
  - `EventRowsTests.rows_are_the_webs`: `events/rows.json`'s cases (count asserted), each `EventRows.of(blocks:
    Document.blocks(page.document), pageId:, day:, index: TodoIndex(workspace))`: nil when `anchor` is null; else the
    anchor, and per row `eventId`, `time`, `timeIsQuiet == (time == "All day")`, `title`, the ink (`here` → secondary;
    else `untitled` → tertiary; else label), `place`, and `target` (`nil` for `tap: null`; else its `pageId`,
    `blockId`, `day`, `opensADay`).
  - `row_times_are_the_webs`: `rows.json`'s `times`.
  - `the_index_records_each_holders_to_do_and_section`: a chip in a to-do row under `TODO` (`taskId` its to-do,
    section `TODO`); in a bullet nested under a bullet under `Notes` (`Notes`); above every heading (`""`); in a heading
    line `Plans for @…` (its own words, the chip read with its year); on a document page (`pageDate` nil, its title); a
    page titled `""` (`pageTitle` `""`, and the row's place `Untitled`).
  - `the_events_cases_are_unchanged`: `EventTests.events_are_the_webs` passes as it is (14 cases), with `taskId` nil.
  - `spoken_label_reads_time_title_place`: `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
- [ ] **Step 2:** `swift test` in Core. Expected: fail (the types do not exist). Commit `test(native): an event's line,
  where a tap on it goes, and a day page's events rows, against the web (red)`.
- [ ] **Step 3:** Implement. The resolve's sort: by (a day page 0, else 1), then a day page's date newest first, then
  the row's place in `index.rows(of:)`.
- [ ] **Step 4:** `swift test` in Core (every earlier test unchanged), and the editor's and the app's builds (the app's
  unit tests in full: nothing there reads `DayEvent`'s init). Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the Core reads where each event's line is and resolves it as the web does`.

### Task 6: Editor: the scroll's position, a scroll to a guest, and a tint

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift` (`scroll(toRow:)`, a
  new `scroll(toGuest:)`, `tint(row:)`, `tint(guest:)`, `headerDidChange`, `ListTouches`'
  `scrollViewWillBeginDragging`), `docs/design/native-system.md` (the jump's tint)
- Create: `…/Tests/DaythreadEditorTests/JumpTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: Task 4 (`ListTouches`, the list's delegate).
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
  /// of the cell does not cut it short; a second tint replaces the first. False when the list does not draw it.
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
  - `a_tint_shows_the_accent_over_the_row_and_fades`: `tint(row: "p40")` true; `tintView` over the row's frame,
    `backgroundColor == .tintColor.withAlphaComponent(0.15)` (resolved), user interaction off; its layer holds an opacity
    animation of 1.5 s; when it ends the view is gone.
  - `with_reduce_motion_the_tint_does_not_fade`: `reducesMotion = { true }`: no animation; after `tintSleep` (held by the
    test) is released, gone.
  - `a_reconfigure_does_not_cut_the_tint_short`: during the tint, `actingRow` set and cleared, `setGuestRows` with the
    same guests, `replace(document:` with another line's words changed `)`: `tintView` still there, not restarted.
  - `a_guest_is_tinted_by_its_id`; `a_second_tint_replaces_the_first`; `a_line_not_listed_is_neither_scrolled_to_nor_tinted`
    (a hidden line of `GuestPlaceTests`' kind).
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/JumpTests`. Expected: fail.
  Commit `test(native): a scroll a third of the way down, to a line or a guest, and a tint that fades (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: the jump (a third of the way down, not animated) and the tint (the
  accent at low opacity, 1.5 s, fading; with Reduce Motion no fade).
- [ ] **Step 4:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full (`ScrollToRowTests`,
  `DayFactsActionTests.the_events_line_scrolls_to_the_events_heading` unchanged); the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the list scrolls a row or a guest a third of the way down and tints it`.

### Task 7: Editor: an events row's look and the label row

Written last, for the small text staying the content configuration's `secondaryAttributedText` (no message from the
spike of §14.6 had come when the rest of this plan was written; "Questions the plan raised" says what would change).

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/GuestRow.swift` (`Kind.timed`, `Kind.label`,
  `LeadingText`, `Ink`, `wordsInk`, `detailInk`, `detailSymbol`, the init, `spokenLabel`), `…/Cells/GuestRowCell.swift`
  (the time column, the label, the inks, the symbol), `docs/design/native-system.md` (the two looks)
- Create: `…/Tests/DaythreadEditorTests/GuestKindsTests.swift` (`OnScreen`)

**Interfaces:**
- Consumes: Task 4 (`GuestRowCell` as it is then).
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
  tertiary; the content configuration's words start after the column (its width the widest of `widest` and `text`, then
  8 points, the web's `column-gap`), so they wrap under themselves, never under the time; the small text under the words,
  in their column. `.label`: footnote words in `wordsInk`, at the to-do's words column, `accessibilityTraits` `.header`,
  no highlight. The small text is `secondaryAttributedText` as now, led by the symbol as a text attachment
  (`UIImage(systemName:)` at the footnote's style) and a space, both in `detailInk`. A suggestion's look is unchanged.

- [ ] **Step 1: Write the failing tests** (`GuestKindsTests`, the page of `GuestTapTests`; three timed guests after
  `b1`: `e1` `10:30 AM` / `Standup with Lu` / `Thu, Oct 22 · Notes`, `e2` `All day` (quiet) / `Lunch with Kathy` /
  `in Notes`, `e3` `12:00 PM` / a title of sixty characters / `Trip notes`; `widest` `["12:00 PM", "All day"]`,
  `detailSymbol` `arrow.up.right`, `detailInk .tertiary`; `lab` a `.label` `Events` before them; a `.todo` guest `s1`
  after `t1` for the column):
  - `the_time_starts_where_a_to_dos_words_start`: `e1`'s time label minX equals `s1`'s words' minX within 0.5, at
    `.large`.
  - `the_titles_line_up_at_every_text_size`: at `.extraSmall`, `.large` and `.accessibilityExtraExtraExtraLarge`, the
    three titles' minX equal within 0.5, each at least the widest time's width plus 8 after the time's minX; no time
    label truncated (`intrinsicContentSize.width <= bounds.width + 0.5`).
  - `a_long_title_wraps_under_itself`: `e3`'s second line starts at the title's minX, not under the time.
  - `the_time_is_tabular_in_its_ink`: the font holds the monospaced-numbers feature; `e1`'s colour `.secondaryLabel`,
    `e2`'s `.tertiaryLabel`.
  - `the_words_take_their_ink`: `.primary` → `.label`, `.secondary` → `.secondaryLabel`, `.tertiary` →
    `.tertiaryLabel`; dimmed (`actingRow = "e1"`): all three of time, words and small text `.tertiaryLabel`.
  - `the_small_text_starts_with_its_symbol`: `e1`'s secondary text's first run is an attachment whose image is
    `arrow.up.right` and whose tint is `.tertiaryLabel`; then a space and `Thu, Oct 22 · Notes`.
  - `the_label_row`: footnote font, `.secondaryLabel`, traits exactly `.header`, `accessibilityLabel` `Events`, its
    words' minX at the to-do's words column; never highlighted (Task 4's rule: it has no tap).
  - `voiceover_reads_the_time_first`: `e1`'s label `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`; with a tap, the
    `.button` trait; without, none.
  - `a_suggestions_look_is_unchanged`: every `GuestRowTests` test passes unchanged; a suggestion's words and small text
    `.secondaryLabel`.
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestKindsTests`. Expected: fail
  (the kinds do not exist). Commit `test(native): a guest row with a time column, a label row, inks and a symbol (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: the events row (time column, title, place with its symbol, inks)
  and the label row.
- [ ] **Step 4:** The editor's `swift test` and whole `xcodebuild test`; the app's unit tests in full; the Mac Catalyst
  build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): guest rows with a time column and a label row, their inks and the small text's
  symbol`.

### Task 8: UI: the events rows on every day page, composed by `DayGuests`

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayGuests.swift` (`place` and `compose` take the events;
  `eventsLabelID`, `eventRowID`), `…/DaythreadUI/DayViewController.swift` (`suggestionGuests` becomes `guests(on:of:in:)`,
  for every day page drawn by `edit`), `native/Tests/TypingFeelTests.swift` (the "no guest" checks at `:515` and `:557`
  read no suggestion and no fold; the events rows of the old fixture are expected), `native/Tests/DayGuestsTests.swift`,
  `docs/design/native-system.md` (the strings of the table above, but `Couldn't find that line`)
- Create: `native/Tests/EventRowsScreenTests.swift`

**Interfaces:**
- Consumes: Tasks 3, 5 (`EventRows.of`), 7 (`.timed`, `.label`, inks, symbol).
- Produces:

```swift
extension DayGuests {
  static let eventsLabelID = "events-label"
  static func eventRowID(_ eventId: String) -> String      // `event:<eventId>`
  /// The column's width samples handed to the editor.
  static let timeColumn = ["12:00 PM", "All day"]
  // Placed gains `events: [GuestRow]`; `place(on:view:events:)` takes the day's `EventRows?` and places them (the
  // label, when labelled, then the rows: `.after(lineID: BlockRows.lastRowID(ofBlock: anchor.afterId, in: blocks))`,
  // `.after(lineID: nil)` for no `afterId`, none when the words do not hold that block). `compose` hands the events
  // first in every answer, then the suggestions, then `N more open`; `withheld` never holds them.
  // Meaning gains `case openEvent(eventId: String)` for `("event:<id>", "open")`.
}
```

  **The guests.** The label: id `events-label`, kind `.label`, words `Events`, detail `""`, spokenKind `""`, no actions,
  no tap, `wordsInk .secondary`. A row: id `event:<eventId>`, kind `.timed(LeadingText(text: row.time, quiet:
  row.timeIsQuiet, widest: DayGuests.timeColumn))`, words `row.title`, detail `row.place`, spokenKind `""`, no actions,
  `tap: row.target?.opensADay == true ? Tap(id: "open") : nil`, `wordsInk` from `row.titleInk` (label → `.primary`),
  `detailInk .tertiary`, `detailSymbol "arrow.up.right"`. `EventRows.of` is read with the page's words the guests are
  placed on and the index of the workspace drawn (`todoIndex(of:)`), once per state drawn (`eventRowsReads`, a counter
  tests read), never on a key; the suggestions and the hold as before, on today only.

- [ ] **Step 1: Write the failing tests** (`EventRowsScreenTests`, hosted; today `2026-11-26`; today's page `TODO` with
  `r1` a row of `k1`, `Events` heading `h-ev` with `ev-here` (`Standup with Lu`, 09:00), `Notes` heading with `n1`
  (`Pick up the kids`, 16:00); yesterday's page with `Lunch with Kathy` (no time) under `Notes`; a document page `Trip
  notes` with `Flight to Lisbon` (17:30)):
  - `the_rows_follow_the_events_heading`: `orderedItems` after `h-ev`: `event:e-lunch`, `event:e-notes`,
    `event:e-flight`, then `ev-here`; their words `Lunch with Kathy`, `Pick up the kids`, `Flight to Lisbon`; times `All
    day`, `4:00 PM`, `5:30 PM`; places `Wed, Nov 25 · Notes`, `in Notes`, `Trip notes`; taps on the first two only.
  - `with_no_events_heading_the_rows_are_labelled_after_the_carried_rows`: the page `TODO`, `r1`, `r2`, `brought:x1`,
    `Notes`: `events-label` then the rows, right after `brought:x1`.
  - `with_no_heading_and_no_rows_they_lead_the_page`: `events-label` is the first item.
  - `on_a_past_and_a_later_days_page`: yesterday's page shows yesterday's events (a chip dated `2026-11-25` on today's
    page under `Notes`: a row on yesterday's page placed `Thu, Nov 26 · Notes`, with a tap); a later day's page shows its
    own (a chip dated `2026-11-28` on yesterday's page: `Wed, Nov 25 · Notes`); today's page shows neither.
  - `none_on_a_day_without_a_page_on_a_page_in_trash_or_on_todays_page_being_made`.
  - `the_rows_are_drawn_while_suggestions_are_held` (the hold of `DraftHoldTests`: held, the events guests listed, no
    suggestion).
  - `events_then_suggestions_then_the_fold_on_one_line`: a page with no `Events` heading whose planning end and events
    anchor are one line: `events-label`, rows, suggestions, `more-open`, in that order.
  - `the_rows_follow_the_anchor_only_when_a_state_is_drawn`: he types `x` into the `Events` heading's words: the rows
    stay where they were (no list change, `eventRowsReads` unchanged); the next state (his save answered): labelled,
    after the carried rows.
  - `removing_the_heading_draws_the_rows_nowhere_until_the_next_state`: Backspace joins the heading away: no `event:`
    guest listed; the next state places them labelled.
  - `rows_arriving_above_the_typed_line_keep_it_where_it_is`: the caret in a `Notes` line; a load brings a chip dated
    today on yesterday's page: a new row above, the typed line's frame in the window unchanged within 1 point, the
    keyboard up, marked text (when composing) intact.
  - `a_keystroke_composes_nothing`: 20 keys: `eventRowsReads`, `draftReads`, `appliedSnapshots` unchanged.
  - `voiceover_reads_each_row`: `All day, Lunch with Kathy, Wed, Nov 25 · Notes` (a button), `5:30 PM, Flight to
    Lisbon, Trip notes` (not a button), `events-label` a header.
  - `the_line_does_not_count_the_rows`: with a draft, `drawnSuggestions` and the line's count are the suggestions.
  - `DayGuestsTests.events_lead_every_answer_and_are_never_withheld`, and `an_events_rows_report_reads_as_open_event`.
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/EventRowsScreenTests` and
  `-only-testing:DaythreadTests/DayGuestsTests`. Expected: fail. Commit `test(native): the events rows on every day page
  (red)`.
- [ ] **Step 3:** Implement. Every hosted test whose page now shows events rows passes as it is, or is listed in
  Corrections with its reason before it is changed (expected: only `TypingFeelTests`' two checks).
- [ ] **Step 4:** The app's unit tests in full (`TypingFeelTests` within its budget unenforced); the Mac Catalyst build.
  Expected: pass.
- [ ] **Step 5: Commit** `feat(native): the day's events as rows of its page, under its Events heading or labelled`.

### Task 9: UI: an events row's tap, the jump to another day, and the events line

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`guestTapped`'s `.openEvent`,
  `openEvent(_:)`, `pendingJump`, `showDay`, `open(_:)`, `factsModel.onEvents`), `…/DaythreadUI/NoticeView.swift`
  (`Notice.Kind.notFound`, 4 s), `…/DaythreadUI/DayFactsView.swift` (`DayFactsModel.eventsGo`; `EventsLineView`'s
  `isButton` reads it), `native/Tests/DayFactsActionTests.swift`
  (`with_no_events_heading_the_events_line_is_not_a_button` becomes
  `with_no_events_heading_the_events_line_goes_to_the_events_label`), `docs/design/native-system.md`
  (`Couldn't find that line`, the events line)
- Create: `native/Tests/EventJumpTests.swift`

**Interfaces:**
- Consumes: Tasks 5 (`LineTarget`), 6 (`scroll(…position:)`, `scroll(toGuest:)`, `tint`), 8.
- Produces:

```swift
extension DayViewController {
  /// An events row's tap (`DayGuests.Meaning.openEvent`), also from tests: the event read again by its id from the
  /// index of the workspace drawn last, its line resolved (`LineTarget(event).resolve`). Not a live day page's line:
  /// `Couldn't find that line`. This day's page: his composition committed, the keyboard put away, the line scrolled a
  /// third of the way down and tinted (`Couldn't find that line` when the list does not draw it). Another day: that day
  /// shown in place (`open`), the jump pending for the `showDay` that draws it. Nothing while an action is out; while a
  /// merge is handed over, pending for the next draw of this day.
  func openEvent(_ eventId: String)
  /// The jump waiting for its day's draw: that day and the line (tests read it).
  private(set) var pendingJump: (day: LocalDate, blockId: String)?
}
extension DayFactsModel {
  /// The events line is a button: today's live page is drawn (rows or the heading are there to go to).
  var eventsGo: Bool
}
```

  **In `showDay`**: after the list was handed the day's page and, for a new day, the offset set back to the top and
  the notice dismissed: when `pendingJump?.day == date`, it is taken; with a live page, `scroll(toRow: blockId,
  animated: false, position: .thirdDown)` and `tint(row:)`, or `Couldn't find that line` when that answers false; with
  none, nothing. `open(_:)` forgets a pending jump of another day than the one it opens. **The events line**: with an
  events guest handed (`events-label`, else the first `event:`), `scroll(toGuest:, animated: false, position:
  .thirdDown)` and `tint(guest:)`; else the heading as in 1d.1; `eventsGo` set in `showDay` (`date == today` and the
  content a page).

- [ ] **Step 1: Write the failing tests** (`EventJumpTests`, hosted; the pages of Task 8, plus a to-do `k2` `Book the
  table` open and planned today, its row `r-book` on today's page and a row `y-book` on yesterday's page holding a chip
  dated today at 19:00):
  - `a_row_on_this_page_scrolls_to_its_line_a_third_down_and_tints_it`: the caret in a `TODO` line composing `jin`;
    `event:e-notes` tapped (its cell's `rowWasTapped()`): the composition committed (`onChange` with the words), no
    first responder, `n1`'s top a third of the way down within 1 point, `document.tintView` over `n1`; nothing sent.
  - `a_to_do_rows_chip_goes_to_its_row_on_the_day_it_is_planned`: the row's place `Wed, Nov 25 · TODO`; tapped: still
    today, `r-book` a third down and tinted.
  - `a_row_on_another_day_opens_that_day_and_jumps_after_its_draw`: a notice of today showing (`Added`); `event:e-lunch`
    tapped: `date == 2026-11-25`, the notice gone, `pendingJump` nil after the draw, the `Lunch with Kathy` line a third
    down within 1 point and tinted; the Today tab returns to today at its top.
  - `the_strips_later_layout_does_not_move_the_jumped_line`: after the jump, the strip's height change on the next turn
    (yesterday's `Due soon` differs): the line still a third down within 1 point.
  - `a_line_gone_on_this_page_says_couldnt_find_that_line`: `openEvent("e-gone")`: the notice `Couldn't find that line`
    (kind `.notFound`, no button, 4 s by `noticeSleep`), the offset unchanged.
  - `a_line_gone_on_another_day_says_so_after_its_draw`: Lunch tapped, and before the next turn a load whose yesterday
    no longer holds that line: yesterday drawn at its top, the notice `Couldn't find that line`.
  - `that_day_with_no_live_page_shows_its_empty_state_and_nothing_more`: yesterday's page put in Trash by a load before
    the draw: its empty state, no notice.
  - `leaving_the_day_first_forgets_the_jump`: Lunch tapped, `open(2026-11-27)` before the draw, then `open(2026-11-25)`:
    at the top, nothing tinted.
  - `a_tap_while_an_action_is_out_does_nothing` (a row action held at the test server).
  - `a_tap_while_a_merge_is_handed_over_is_answered_on_the_page_drawn_after_it`.
  - `a_row_whose_line_is_on_no_day_page_has_no_tap`: `event:e-flight`'s guest has no tap; `openEvent("e-flight")`:
    `Couldn't find that line`.
  - `the_events_line_goes_to_the_first_events_row_a_third_down_and_tints_it` (under the heading: `event:e-lunch`; with
    none: `events-label`).
  - `DayFactsActionTests.the_events_line_scrolls_to_the_events_heading` unchanged (all its events in its own section:
    no rows, the heading at the top).
  - `the_events_line_is_a_button_whenever_todays_page_is_drawn`: `eventsGo` true with rows or the heading; false above
    `No page for …` and above today's page in Trash.
  - `DayFactsActionTests.with_no_events_heading_the_events_line_goes_to_the_events_label`.
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/EventJumpTests` and
  `-only-testing:DaythreadTests/DayFactsActionTests`. Expected: fail. Commit `test(native): an events row's tap, the jump
  to another day, and the events line landing on the rows (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Couldn't find that line` (4 s, no button); the events line is a
  button whenever today's page is drawn, and lands on the first events row.
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): an events row goes to its line, on this page or another day's`.

### Task 10: The cost, measured

A measurement; no red commit.

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (an events variant), `native/README.md` (the variant),
  `docs/plan/native-phase-1d3a.md` ("Cost, measured")

- [ ] **Step 1: Base and head, the old fixture, one sitting.** Each alone (the `pgrep` wait), budgeted
  (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`, `-only-testing:DaythreadTests/TypingFeelTests`), back to back: main at the
  commit this slice branched from, then this slice's head before any fixture change (its two or three events rows on
  the typed page), each `placed` then `off`, twice. Expected: every run holds its budget (10.56 ms on 300 lines, 4.01 on
  10). If one does not, stop and report: an events row that costs a keystroke breaks §14.1's anti-goal.
- [ ] **Step 2: The fixture change, alone.** `TEST_RUNNER_DAYTHREAD_FEEL_EVENTS` takes `few` (the default: the fixture
  as it was) or `twenty` (twenty chips dated today, ten on past day pages and ten on document pages, so the typed page
  shows twenty events rows, labelled, above the typed line; the screen asserts twenty `event:` guests before typing).
  Commit it alone: `test(native): the typing fixture with twenty events rows`. Then, budgeted and alone: `twenty`,
  `few`, `twenty`, `few` (the draft `placed`). Expected: as Step 1.
- [ ] **Step 3:** Write the medians, the machine, the date and the state drawn (what the rows add to a state, against
  `few`) under "Cost, measured". Commit `test(native): the cost of the events rows, measured`.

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
  - `test_the_label_row_on_a_page_without_an_events_heading`: the next day twice: a header `Events`, then the cell
    `All day, Call the plumber, <today long> · Notes` (a button: its line is on today's page).
  - The constants: `eventsLine` with `+4 more`; `test_the_strip_in_dark_mode_and_at_the_largest_text_size` reads `+4
    more`. Any other `MorningUITests` test that measures the page's layout and moves with the rows is taken again, with
    its reason in Corrections.
- [ ] **Step 2:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/MorningUITests`. Expected: fail.
  Commit `test(native): the events rows on the simulator (red)`.
- [ ] **Step 3:** Make them pass; a defect found in an earlier task's code is fixed with its own failing unit test first.
  Then `ui-test.sh` in full: every earlier UI test passes (`DraftUITests` untouched: 3744 gets no event); `TypingFeelTests`
  within its budget.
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
- **Task 4 is the editor only** and can start first, beside Task 1 (its simulator check takes the shared simulator:
  not beside another `xcodebuild` run). **Tasks 4, 6 and 7 are the editor, in order** (each edits
  `DocumentViewController.swift` or `GuestRowCell.swift`; Task 6 uses Task 4's delegate; Task 7 waits for the spike's
  word, if it comes).
- **Task 5 is the Core only**: beside Tasks 2, 3, 4, 6 and 7, once Task 1's fixtures exist and the lookup fix is on
  main.
- **Task 8** needs 3, 5 and 7. **Task 9** needs 6 and 8. **Task 10** needs 9. **Task 11** needs all. **Task 12** is his.
- **Two pull requests**: Task 1 alone, then Tasks 2 to 11.

## Cost, measured

Task 10 writes it.

## Decisions made while building

None yet.
