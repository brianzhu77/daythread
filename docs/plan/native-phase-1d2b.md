# Native app, phase 1d.2b (The draft among his typing): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On today's page, a suggestion that would fill an empty row is drawn in that row's place (the row he is in is
never taken away); suggestions that become ready while he types wait behind `Suggestions ready · Show` until he taps
`Show` or stops typing for 3 seconds; the to-dos the draft lists but does not place sit under `N more open` at the end
of the planning part, each with a `plus` that adds it to today. Underneath: a command goes only to the account it was
built for, the line's count is the rows drawn, and `Retry` offline is disabled rather than silent.

**Architecture:** The web moves the last inline words of the draft (`N more open`, `Add <title> to today`, `Added`) into
`draft-words.ts`, and the fixture script writes their cases (Task 1, its own pull request). `DaythreadSync`'s
`perform` takes the owner the command was built under and sends nothing for another (Task 2). The editor gains
`GuestRow.Place.replacing(lineID:)` with the caret's rules, and guest rows that are tapped as a whole with a disclosure
chevron, and it tells its host when he types (Tasks 3, 4); it still knows nothing of drafts. The day screen places a
fill in its slot's place, counts the suggestions it handed the list (one source for the line and the rows), holds new
suggestions while he types (the clock and its wait on the screen, the wait injected as the notice's is), and draws
`N more open` as guest rows whose `plus` is `AppModel.plan` (Tasks 5 to 8). The UI tests' proxy is made certain, the
cost is measured again, and the slice is seen on the simulator (Tasks 9 to 11).

**Tech Stack:** As 1d.2a: Swift 6 language mode, UIKit, Observation, Swift Testing, XCTest; SwiftUI for `DayFactsView`
only. TypeScript only in Task 1's files; plain JavaScript (Node's own modules) in Task 9's proxy.

**Spec:** `docs/design/native-phase-1.md` §13 (slice 1d.2), the parts 1d.2a left out: §13.4 (the `held` row of the
table, `N more open` "for a failed draft too"), §13.5 (a suggestion "drawn in the row's place", `N more open`), §13.6
(the hold), §13.8 (`plus` in `N more open`, `Show`). Behind them §11.4 and §11.5 (how an action is sent; the notice and
Undo) and §12.4 (one action at a time). The plan of 1d.2a (`docs/plan/native-phase-1d2a.md`) records what exists: its
Global Constraints, Corrections, "Cost, measured" and "Decisions made while building" bind here too. The spike's report
on guest rows (`.superpowers/sdd/native-phase-1d2a/spike-report.md`, Q5) and its never-merged branch
`spike/native-1d2-guest-rows` (`git show spike/native-1d2-guest-rows:native/Packages/DaythreadEditor/Sources/DaythreadEditor/DocumentViewController.swift`,
`revealedLine`, `relistGuestsNow`, `ListItem.items(lines:guests:keeping:)`) are what Task 3 is written from. Where any
of these disagrees with the code, the code wins.

**Status (2026-11-29):** Tasks 1 to 11 built. The slice was seen on the simulator against the seeded local servers
(Task 11): the draft's server, 3744, lists `Fix the bike` under `1 more open`. `DraftUITests` shows:
- the fill in its slot's place, and the empty slot kept while the caret is in it;
- `Suggestions ready · Show` with real typing, released by `Show` and by three quiet seconds;
- the fold and its `plus` tapped by real touches, with `Added` and `Undo`.

`MorningUITests` shows `Retry` drawn disabled offline, and the fold shown for the morning server's failed draft.
Screenshots are in `tests/evidence/native-phase-1d2b/`.

The full `native/scripts/ui-test.sh` run passed: the app's unit tests (403 Swift Testing tests in 33 suites and 18
XCTest, 1 skipped) and 60 UI tests, of which 3 were skipped because this simulator does not turn the app to
landscape. Its typing medians were 9.760 ms on 300 lines and 3.712 ms on 10, within the limits of 10.56 and 4.01.
The Mac Catalyst build succeeds.

Left: Task 12 (his checks on his own data, against production, by him) and for 1d.3 `Move to` in the `Skipped`
notice, `Another day` on a suggestion, and the events rows under `Events`.

## Global Constraints

- **Behaviour tests first (Brian, 2026-11-25).** Each task commits its failing behaviour tests on their own, as
  `test(native): … (red)`, after seeing them fail for the expected reason, and only then the commit that makes them
  pass. The tests state what a person or a client of the code observes. Exempt here: Task 1 (the web: its files are
  the expectations later tasks fail against), Task 10 (a measurement), Task 12 (his checks), and within Task 9 the
  parity document's one word (a document has no test; the proxy's tests do fail first).
- **Merging, not overwriting (Brian, 2026-11-26)** binds every task that touches a draft, a save or a load.
- The app holds no TypeScript, no JavaScript engine and no web view. Apple frameworks only; no third-party packages.
- Minimum iOS 26 and macOS 26; Swift 6 language mode with complete concurrency checking; no `@unchecked Sendable` or
  `nonisolated(unsafe)`. Mac Catalyst must keep building.
- `DaythreadCore` imports Foundation only, and words no date with `DateFormatter` or `Date.FormatStyle`: the names
  are the web's `en-US` ones, written out, whatever the device's language, region or zone. `DaythreadSync` never
  imports UIKit. **`DayFacts` holds strings and ids only: nothing of UIKit or SwiftUI.** Nor do `DraftView`,
  `DraftLine` and `DraftTicket`.
- **The editor knows nothing of drafts.** `DaythreadEditor` gains no word, type or rule about a draft, a suggestion or
  `N more open`: it draws guest rows the host describes, and the words VoiceOver reads come from the host.
- The server stays the authority. **The only change under `src/` is Task 1's**, and it changes nothing the web shows.
- Nothing predicted is stored as the server's, and **a row action or a strip action is never drawn ahead**: it is
  sent and waited for. Nor is a draft's decision, nor `N more open`'s `plus`.
- **An action never sends while the page it writes has a draft** (§11.4 step 3). `plus` in `N more open` writes
  today's page: it does not overtake it.
- **An Undo is never shown that the app already knows the server would refuse** (§11.5).
- **A command goes only to the account it was built for**: every `SyncEngine.perform` names the owner its command was
  built under (Task 2), and is not sent under another.
- **The strip's facts are read when a state is drawn, never on a keystroke** (§12.1's anti-goal). So is `DraftView`,
  so are the guests, and so is the hold's decision. **Nothing new on the keystroke path**: a keystroke compares the
  lines' ids, never the list's items or the guests; the one thing this slice adds to a keystroke is the host noting
  the time (`DocumentViewController.onTyped`, Task 4), with no timer, redraw or read.
- A keystroke awaits nothing. While a text view holds marked text, its row is not reconfigured, reloaded or changed
  from outside (the input-method rule of §10.4), and is never taken out of the list.
- Never rely on the order in which an actor's published state and the return of the call that published it arrive:
  count or version it (`SyncState.published`).
- Anything that waits and may be cancelled uses `SyncEngine.sleep` (`Task.sleep(nanoseconds:)`), in code and tests.
  The hold's wait is injected as the notice's is (`holdSleep`, Task 6), so tests drive it.
- "Today" is the app's today (`AppModel.today`, the workspace's time zone), never the device's clock. "Now" is the
  model's clock (`AppModel.now()`), which tests set.
- Every on-screen string is one of §11's, §12's or §13's, verbatim (the table below). Each is added to
  `docs/design/native-system.md` in the task that first shows it, with where it shows.
- Use the system component with its default appearance; configure, never restyle (`native-app.md` §9). SwiftUI is
  used for `DayFactsView` only; the page's list stays UIKit and is not touched by it.
- `SchemaV2` of the local store does not change. Nothing of the hold, the fold or a hidden line is stored.
- **What 1d.3 needs stays possible** (one line each): `Move to` in the `Skipped` notice needs `Acted`'s `.reopen`
  ticket kept as it is and a second notice button, which `NoticeView` can take; `Another day` on a suggestion needs a
  menu among a guest's actions, so `GuestRow.Action` stays a struct a `menu` case can join without touching
  `.replacing`; the events rows need a guest tapped as a whole, which Task 4's `GuestRow.Tap` is (with no disclosure).
- Never start anything on, or point a test at, port 3000, and never read `.daythread-local/`. Never set a model
  variable (`OPENROUTER_API_KEY`, `OPENROUTER_MODEL`, `OPENROUTER_BASE_URL`) for a server a test starts: `ui-test.sh`
  removes them from every server's environment, and that stays. Simulator: only `name=iPhone 17,OS=26.5`,
  never launched against production. Screenshots are of seeded data only. **Before each `xcodebuild` run, wait until
  `pgrep -x xcodebuild` has been empty twice, 15 seconds apart** (not `-f`, which matches the waiting command itself).
  `-project` and `-derivedDataPath` are absolute paths. **A UI test puts no wait, scroll or screenshot before a step
  that must happen while a notice shows.**
- Commit messages: `feat(native): …`, `test(native): …`, `docs(native): …`, English only, each ending with the line
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

### The commands every task's verification names

With `ROOT="$(git rev-parse --show-toplevel)"` (an absolute path) and the `pgrep -x xcodebuild` wait before each:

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
with no `failed`. The app's unit tests take `asksForDayDrafts: true` only where a test opts in (1d.2a's Question 3).

### The strings this slice shows

| Where | Words | Source |
|---|---|---|
| The line, held | `Suggestions ready` and the button `Show` (accent colour); VoiceOver `Suggestions ready`, then the button `Show` | the web (`draftWords.ready`, `draftWords.show`), §13.4 |
| `N more open`'s fold | `1 more open`, `3 more open`, with the system's `chevron.right` (turned down when open); VoiceOver one element `3 more open`, a button, read collapsed or expanded | the web (`moreOpenWords`, Task 1); the VoiceOver reading is this plan's (Corrections) |
| A row under the fold | its title; under it the age `Thu 11/19` (or nothing); the button `plus` labelled `Add <title> to today`; VoiceOver `<title>, <age>` with the custom action `Add to today` | the web (`addOpenLabel`, the button's `title="Add to today"`), Task 1 |
| Its notice | `Added` with `Undo` (8 s); a refused undo `Can't undo · edited since` (ASCII apostrophe) | the web (`draftWords.added`), §13.8; the refusal's words this plan's (Corrections) |
| `Retry` offline | `Couldn’t draft`, `Retry` drawn disabled (the system's disabled look; VoiceOver reads it dimmed) | the app's own rule: a control that cannot act now keeps the system's disabled look (`native-system.md`, `Not today`'s row) |
| Kept from 1d.2a | every string of 1d.2a's table, unchanged | 1d.2a |

The middle dot is U+00B7 everywhere. `Added` stays 8 seconds, as `Applied`.

## Corrections to the spec made by this plan

- **A line that holds words is never taken out of the list** (§13.5 names only the caret). The host's guests lag his
  typing by one save, so it can say "in the place of `t2`" after he typed in `t2`: the editor draws a
  `.replacing(lineID:)` guest in the line's place only while that line has no words, no inline item and no row nested
  under it, and otherwise after it (after the rows nested under it). The editor checks the page it holds, so no word of
  his is ever hidden.
- **The caret's successor when its row leaves passes a hidden line** (§13.5 is silent; the brief's "the row that
  follows a leaving row"): as Up and Down pass it, the caret goes to the nearest listed line above. A hidden line is
  listed again only when the caret is put in it on purpose: a tap under the last line, a key whose result puts the
  caret there.
- **A hidden line is taken out again on the run loop's next turn after the caret leaves it** (the spike's Q5), through
  the path that keeps the typed line where it is, never inside the resign.
- **"A key was pressed" (§13.6) is "he typed in a line"**: a text change in a line (a character, a deletion, a paste,
  a dictation, marked text changing or committed) or a key the page takes (Return, Tab, Shift-Tab, a Backspace that
  joins lines, an arrow that leaves a line). iOS tells an app nothing of a software keyboard's keys, so an arrow
  within a line and a modifier key do not count (the web counts every `keydown` in the editor).
- **The hold is decided when a state is drawn, not on a key**: suggestions are held when the screen draws today's page
  with suggestions after a draw with none, on the same visit to today, and he typed less than 3 seconds before. They
  show once 3 seconds have passed since his last typing (3.0 exactly releases, as the web's `>= HOLD_MS`).
- **The hold lives on the day screen and is forgotten when he leaves today**, when the account changes and at
  midnight, and a rebuilt screen starts without one (the web keeps its `revealed` map for the tab). A page shown when
  he comes to today shows its suggestions at once ("a page opened with its draft already stored shows them at once").
- **The held line has no `Apply all` or `Dismiss`** (the web's `draftLineWords` gives `held` alone), so nothing can be
  decided while suggestions are held: `Apply all`, `Dismiss` and a suggestion's buttons do nothing then, should a
  stale tap arrive.
- **`Show` is disabled while an action is out**, as every button of the line is (§13.8); the 3-second release still
  happens while one is out.
- **Back from the background, a hold whose 3 seconds ran out is released at once** (the wait does not run while the
  app is suspended).
- **A draft replaced while held stays held** and shows as it is when released; a draft replaced while shown is not
  held again (the web's `revealed` stays true while suggestions stand).
- **The line counts the suggestions handed to the list, and `Apply all` and `Dismiss` name those** (the brief's E).
  The cause in `DayViewController.edit(_:in:)`: when his draft is behind, the list keeps the guests it was handed
  (`handedGuests`, so an applied suggestion does not leave before its row) while `showDraft` counts the new state's
  `draftView`. One source now: the suggestions handed with the page or alone.
- **`N more open`'s place with neither `moreOpenAfterId` nor `planningEndId`** is the start of the page (the web's
  `''`), after any suggestion placed there; with one, after the last row of that block, after the suggestions on it.
- **`N more open` reads for VoiceOver** (§13.5 is silent): the fold is one element `3 more open`, a button whose
  expanded status is read (`collapsed`, `expanded`); a row under it is `<title>, <age>` with no word before it (the
  web gives it none) and the custom action `Add to today`.
- **A refused undo of `Added` reads `Can't undo · edited since`** (§13.8 lists the add beside the apply; the web's
  `write` path has no words of its own for it).
- **The fold does not open or close while an action is out** (corrected while building: the editor holds every guest
  control then, a row's tap with its buttons, and the hold lasts about a second); `plus` is held with it.
- **`Retry` offline is disabled** (the brief's F): with a stored failed draft and no network the line keeps `Couldn’t
  draft · Retry` with `Retry` in the system's disabled look; `retryDraft` asks nothing then, as it already does. The web
  has no offline state for it.
- **`perform` answers `.signedOut` for a command built under another account**, the case that already means "the
  account changed before it was answered": no new case, so no caller changes what it shows.
- **The 60-second test of 1d.2a cannot fail** (`URLRequest`'s default timeout is also 60): the transport takes the
  timeout at its init, so the test hands it 61 and sees 61.
- **A second web pull request** (Task 1): §13.2's one was 1d.2a's; `N more open`'s words and `Added` are still inline
  in `day-draft.tsx` and `use-day-draft.ts`.
- **The draft's seeded server gains one to-do in `moreOpen`** (`Fix the bike`) so `N more open` is seen; its five
  suggestions and every 1d.2a test's expectation of `5 suggestions` stay.
- **Backspace keeps the page's own rule under a hidden line** (found in Task 3's review): at the start of a paragraph
  directly under a hidden empty paragraph it removes that hidden line, as it removes any empty paragraph above. The
  editor adds no key rule of its own, and the suggestion that filled the line is drawn nowhere until the next state is
  drawn, when the draft's own placing puts it at the end of the planning part. Nothing is worked out on the key, so
  between the key and that state the line counts one more than is drawn, and `Apply all` then applies that suggestion
  too (the line said so; a single tap cannot reach it).
- **An empty to-do is taken out of the list whatever its facts** (a deadline, an attention date, done): the host names
  only a row the draft's own rule calls an empty slot; the editor's check is the guard for his words.
- **When the caret leaves a kept empty row at the top of the list, the line he moved to goes up by that row's height,
  not animated** (the offset cannot be corrected there). Pinned by a test as it is; whether to animate it is judged on
  the real screen in Task 11.
- **A system undo or redo of his text counts as typing** for the hold ("a text change in a line"); a composition
  committed from outside (a tap elsewhere, the keyboard going down, the page changing, a row action's commit) does not.
- **Once a row is nested under a slot (Tab), its suggestion is drawn after the nested rows until the next state**, when
  the draft no longer calls the slot empty and places the suggestion after that row: an odd order for one state, nothing
  hidden and no action misnamed.
- **A draft with to-dos under `N more open` and no open suggestion is never held**: its fold is drawn when the state
  is drawn, and the line shows nothing for it. When suggestions arrive later while he types, they are held and a fold
  already drawn stays drawn.
- **While his draft is behind and the list keeps what it was handed, the line keeps its words too** (`Offline` and a
  Retry's `Preparing…` included), and a release of the hold, by the 3 seconds or by `Show`, takes effect when the merge
  is drawn: `Show` then stays `Suggestions ready · Show` until the composition ends.
- **A suggestion that comes back by Undo is held like any that arrives while he types** (the last one skipped, or
  `Apply all` of all of them, then Undo within 3 seconds of a key), as the web holds it: the web forgets `revealed`
  when nothing is ready.
- **On the simulator the app learns of a draft reopened elsewhere while he types through the save it makes** (found in
  Task 11): a save's answer carries the changes of that save only, counted from the server's revision; with another
  device's write between, they do not start from the app's copy, so the app loads the workspace whole and the reopened
  draft comes with it. The UI tests of the hold drive the arrival so, with real typing; no other way was needed.
- **When the caret leaves the kept empty row while the page is scrolled by a row or more, the line he moved to stays
  where it is and what is above it comes down by the row** (seen in Task 11, not a decision): the list keeps the
  tapped line in place and the empty row's room is taken from the top. Not animated either way; the screenshots are in
  `tests/evidence/native-phase-1d2b/`.
- A correction found while building is written here with its reason before the code that follows it.

## Review Focus

1. **The caret and a hidden line**: the empty slot he is in when the draft arrives, the caret leaving it (by a tap, an
   arrow, Return on the line above, the keyboard going down), Up and Down across it, a tap under a hidden last line,
   Backspace at the start of the line below, a composition in the kept slot, the row he is in leaving while a line
   above it is hidden. His line stays where it is on screen, the keyboard stays up, the caret never lands in a guest
   or in a line not listed. Tests in Task 3 (`the_line_he_is_in_is_never_taken_out`,
   `when_the_caret_leaves_the_line_it_is_taken_out_on_the_next_turn`, `up_and_down_pass_a_hidden_line`,
   `a_tap_under_a_hidden_last_line_lists_it_and_puts_the_caret_in_it`,
   `a_leaving_rows_successor_passes_a_hidden_line`, `a_composition_in_the_kept_line_is_never_disturbed`).
2. **His words in a slot the host still calls empty**: he types in the slot, or a merge writes words into it, before
   the next state; the slot is never hidden, and the suggestion is drawn after it. Tests in Task 3
   (`a_line_with_words_or_nested_rows_is_never_taken_out`, `typing_in_the_kept_line_keeps_it_listed_after_the_caret_leaves`,
   `a_merge_that_writes_words_into_the_hidden_line_lists_it_again`) and Task 5
   (`a_slot_he_typed_in_is_not_taken_out`).
3. **The hold's edges**: typed 2.9 and 3.0 seconds before; a key during the hold; `Show` while an action is out;
   the background; midnight; leaving today; an account change; a draft replaced while held; everything decided while
   held; `Apply all` reaching a held screen. Tests in Task 6 (`a_key_during_the_hold_waits_longer`,
   `three_seconds_exactly_shows_them`, `back_from_the_background_releases_a_hold_whose_time_ran_out`,
   `midnight_forgets_the_hold`, `while_held_no_decision_goes`, `show_is_disabled_while_an_action_is_out`).
4. **The account changing between a command's building and its send**: the engine's copy moving to another owner by
   itself while a command is queued, or before it is queued. Nothing is sent under the other owner, and each caller
   says what it says for a failure. Tests in Task 2 (`a_command_built_under_another_account_is_not_sent`,
   `a_command_queued_before_the_copy_changed_owner_is_not_sent`) and Task 5's
   (`an_account_change_while_a_decision_waits_sends_nothing`).
5. **The line against the rows, and the fill swapping for its row**: his draft behind with a suggestion more or less
   in the new state; an apply of a fill whose row comes back under the slot's id; a skip of a fill bringing the slot
   back. One update each, and the count is always the rows drawn. Tests in Task 5
   (`the_line_counts_the_rows_drawn_while_his_draft_is_behind`, `applying_a_fill_brings_its_row_where_the_suggestion_was_in_one_update`,
   `skipping_a_fill_brings_its_empty_slot_back_in_its_place`, `the_line_and_the_rows_agree_through_every_state`).

---

### Task 1: The web: `N more open`'s words, `Added`, and the held line, as shared cases

Its own pull request: it touches `src/` and deploys. The web behaves exactly as before. No red commit (Global
Constraints).

**Files:**
- Modify: `src/components/draft-words.ts` (new exports), `src/components/day-draft.tsx` (`MoreOpen` at `:631-644` draws
  them), `src/components/use-day-draft.ts` (`addOpen` at `:232` takes `draftWords.added`), `tests/draft-words.test.ts`,
  `scripts/export-core-fixtures.ts` (the `draft/line.json` cases near `:1957-1975`, a new area `draft/more-open.json`,
  the README's list near `:2159`)
- Create (generated): `fixtures/core/draft/more-open.json`; regenerated: `fixtures/core/draft/line.json`,
  `fixtures/core/README.md`

**Interfaces:**
- Produces (in `draft-words.ts`):

```ts
/** "3 more open": the fold of the to-dos the draft lists but does not place (`MoreOpen`'s toggle). */
export const moreOpenWords = (n: number): string => `${n} more open`
/** The `+` button's accessible name on a row under the fold. */
export const addOpenLabel = (title: string): string => `Add ${title} to today`
// draftWords gains: added: 'Added', addToday: 'Add to today'
```

- Produces (fixtures): `draft/more-open.json`:
  `{ words: [[1, '1 more open'], [3, '3 more open'], [12, '12 more open']], add: [['Fix the bike', 'Add Fix the bike to today'], ['Call “Mom”', 'Add Call “Mom” to today']], added: 'Added', addToday: 'Add to today' }`,
  each value computed by the functions, never written by hand (the script asserts each against the literal above, as
  1d.2a's areas do). `draft/line.json` gains, after its `held` case: `held while failed: a stored failed draft's
  suggestions arrived while he typed` (`{ status: 'failed', items: 2 }`, `done`, offline false, held true →
  `['failed', { kind: 'held' }]`); `held while offline with a stored draft` (`{ status: 'ready', items: 2 }`, `done`,
  offline true, held true → `['ready', { kind: 'held' }]`); `held does not hide preparing` (null view, `in-flight`,
  held true → `['preparing', { kind: 'preparing' }]`).

- [ ] **Step 1:** `tests/draft-words.test.ts` gains: `moreOpenWords(1)` is `1 more open`, `moreOpenWords(3)` is `3 more
  open`; `addOpenLabel('Fix the bike')` is `Add Fix the bike to today`; `draftWords.added` is `Added`;
  `draftLineWords('failed', 2, true)` is `{ kind: 'held' }`; `draftLineWords('preparing', 0, true)` is `{ kind:
  'preparing' }`.
- [ ] **Step 2:** Move the words: `MoreOpen` draws `moreOpenWords(tasks.length)` and `aria-label={addOpenLabel(t.title)}`
  with `title={draftWords.addToday}`; `addOpen` notices `draftWords.added`. `npm test`, `npm run typecheck`. Expected:
  all pass, every existing test unchanged.
- [ ] **Step 3:** The fixture areas above. `npm run fixtures`, `node scripts/export-core-fixtures.ts --check`, `npm
  test`, `npm run typecheck`. Expected: all pass; `git diff --stat fixtures/` shows `more-open.json` new and `line.json`
  with three cases more.
- [ ] **Step 4: Look**: the web's phone layout (a dev server from this checkout on a port that is not 3000, sign-in
  off, a scratch SQLite file, no model variable) with a hand-written `set-draft` holding `moreOpen`: `1 more open ▸`,
  opened, its row with `+` (its accessible name `Add … to today`), a tap: `Added · Undo`. As before.
- [ ] **Step 5: Commit** `feat(native): the words of N more open and Added in draft-words.ts, with their shared cases`.

### Task 2: Sync: a command goes only to the account it was built for

**Files:**
- Modify: `native/Packages/DaythreadSync/Sources/DaythreadSync/SyncEngine+Outbox.swift` (`perform`,
  `performQueued`), `…/DaythreadSync/URLSessionTransport.swift` (`init`, `dayDraftTimeout`),
  `native/Packages/DaythreadUI/Sources/DaythreadUI/AppModel.swift` (`perform(_:)`, `performWaited`, `takeBack`),
  `…/DaythreadUI/AppModel+DayDraft.swift` (`outcome(of:)`, `decide`), `…/DaythreadUI/DayViewController.swift` (the empty
  state's `act(_:on:)`), every `perform(action:` call in `native/Packages/DaythreadSync/Tests/` (mechanical: the owner
  the test's copy shows)
- Test: `…/DaythreadSyncTests/SyncEngineTests.swift`, `…/DaythreadSyncTests/URLSessionTransportTests.swift`,
  `native/Tests/DayNavigationTests.swift` (the empty state's actions)

**Interfaces:**
- Produces:

```swift
extension SyncEngine {
  /// As before, and `expectedOwner`: the account whose state the command was built from. When the copy shown is not
  /// that account's (as `perform` is asked, or when it leaves the queue to be sent), nothing is sent and it answers
  /// `.signedOut`. A required parameter: every caller names its owner.
  public func perform(action: JSONValue, expectedOwner: String, notOvertaking pageId: String? = nil) async -> Performed
}

public struct URLSessionTransport: ServerTransport {
  /// `dayDraftTimeout`: how long a day draft's request waits for its answer; the app passes the default.
  public init(baseURL: URL, session: URLSession = URLSessionTransport.makeSession(),
    dayDraftTimeout: TimeInterval = URLSessionTransport.dayDraftTimeout)
  /// 60 s, `DraftAsk.lostAfter` (unchanged; now public so the test reads it).
  public static let dayDraftTimeout: TimeInterval
}

extension AppModel {
  /// As before, with `owner`: the account the screen showed when he tapped; nil sends nothing (`.signedOut`).
  public func perform(_ action: JSONValue, owner: String?) async -> Performed
}
```

  **Inside the engine.** At `perform`: after the `copyShown` guard, `guard isShown(expectedOwner) else { release();
  return .signedOut }`, and the `Performance` holds `owner: expectedOwner`. In `performQueued`, beside the epoch check,
  `guard isShown(performance.owner) else { performance.answer.resume(returning: .signedOut); continue }`, read in the
  section the performance leaves the queue in. The second send keeps its `copy?.owner == performance.owner` check.
  `send` already passes `performance.owner` as the request's `expectedOwner`.

  **Every caller, and what it shows when refused** (none changes its words):

  | Caller | Owner it names | Refused, it shows |
  |---|---|---|
  | `AppModel.performWaited` (`act`: a row's swipe, menu or `Plan for today`; `plan`: `Bring back`, `Another day`, and Task 7's `plus`) | the `owner` it is given (the row's or the strip's) | `Not done · your text is kept` |
  | `AppModel.takeBack` (an Undo: the server's `undo`, a skip's `reopen-draft`) | the notice's `Acted.owner` | `Couldn't undo · your text is kept` |
  | `AppModel.decide` (`apply-draft`, `skip-draft`) | the screen's owner at the tap | `Not done · your text is kept` |
  | `AppModel.outcome(of:)` (`set-draft`) | the reply's `owner` | nothing (no notice ever); the loop's next turn sees `state.owner` changed and ends the ask as done, or, the owner still shown as the reply's in the model's state, its second send is refused too and the ask is failed (`Couldn’t draft`, until the account change forgets the ask) |
  | `DayViewController.act(_:on:)` (`Add page`, `Create page`, `Restore` of a day without a page) through `AppModel.perform(_:owner:)` | `model.state.owner` at the tap | the empty state's own failure line (`Couldn't add a page · try again`, `Couldn't create a page · try again`, `Couldn't restore · try again`), its button working again |

- [ ] **Step 1: Write the failing tests.**
  - `SyncEngineTests.a_command_built_under_another_account_is_not_sent`: the copy shows `one`; `perform(action:
    planTask, expectedOwner: "two")` answers `.signedOut`; the fake transport's calls hold no `send`; the next state's
    `undoSlot` is as before.
  - `SyncEngineTests.a_command_queued_before_the_copy_changed_owner_is_not_sent`: a refresh's load held at the fake
    transport; `perform(action:, expectedOwner: "one")` asked meanwhile (queued); the load released answering a full
    workspace whose owner is `two`: the perform answers `.signedOut`, and no `send` carries the action.
  - `SyncEngineTests.a_command_for_the_shown_owner_is_sent_naming_it`: `expectedOwner: "one"` with the copy `one`: one
    `send` whose `expectedOwner` is `one`; `.applied`.
  - `URLSessionTransportTests.a_day_draft_waits_as_long_as_the_transport_is_told` (replaces
    `a_day_draft_waits_sixty_seconds_for_its_answer`): a transport made with `dayDraftTimeout: 61` sends a request whose
    timeout is 61 (fails while the request does not set its own timeout); and
    `the_day_drafts_timeout_is_the_lost_asks_time`: `URLSessionTransport.dayDraftTimeout == DraftAsk.lostAfter`.
  - `DayNavigationTests.a_days_action_under_another_account_sends_nothing` (hosted: `Add page` tapped while the model's
    state is `one`'s, the engine's copy moved to `two` before the send: no `ensure-day` reaches the test server; the
    empty state says `Couldn't add a page · try again`).
- [ ] **Step 2:** `swift test` in Sync (the new tests do not compile: red is that, and the old 60-second test removed in
  the same commit); the app unit test command with `-only-testing:DaythreadTests/DayNavigationTests`. Expected: fail.
  Commit `test(native): a command goes only to the account it was built for (red)`.
- [ ] **Step 3:** Implement; pass each caller's owner as the table says. `AppModel.perform(_:owner:)` with nil answers
  `.signedOut` without calling the engine.
- [ ] **Step 4:** `swift test` in Core, Sync and Editor; the app's unit tests in full; the Mac Catalyst build. Expected:
  pass, every earlier test unchanged in what it asserts.
- [ ] **Step 5: Commit** `feat(native): perform names the account its command was built under, and sends nothing for
  another`.

### Task 3: Editor: a guest in the place of an empty line, and the caret's rules

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/GuestRow.swift` (`Place.replacing`,
  `ListItem.items`), `…/DaythreadEditor/DocumentViewController.swift` (`draw`, `redraw`, `place(caretIn:selection:)`,
  `row(after:going:)`, `lineDidEndEditing`, `finishEditing`, `caret(afterLeaving:…)`'s caller, `scroll(toRow:)`)
- Create: `native/Packages/DaythreadEditor/Tests/DaythreadEditorTests/GuestPlaceTests.swift` (in the `OnScreen` suite)

**Interfaces:**
- Consumes: 1d.2a's guest rows (`GuestRow`, `ListItem`, `orderedItems`, `keep(line:at:)`, `guestPlaces`).
- Produces:

```swift
extension GuestRow.Place {
  /// In the place of the line (a row of the list) of that id, while that line has no words, no inline item and no row
  /// nested under it, and is not the line he is in (the line whose text view has the keyboard, the line being composed
  /// in, or the line the caret is being put in): the line is then not in the list, though it stays a line of the page,
  /// in its document and saved as it is. Otherwise drawn after that line and the rows nested under it.
  case replacing(lineID: String)
}

/// Internal.
extension ListItem {
  /// The list's items as before, and the lines left out: those a guest is in the place of, where `hideable` agrees.
  static func items(lines: [String], guests: [GuestRow], depths: [String: Int], hideable: (String) -> Bool)
    -> (items: [ListItem], hidden: Set<String>)
}

extension DocumentViewController {
  /// The lines of the page not in the list now because a guest is in their place (tests read it).
  private(set) var hiddenLines: Set<String>
}
```

  **The rules, each a test below.**
  - `hideable(id)`: the new row of `id` is `.text` or `.todo`, its content has no characters and no inline item, the row
    after it is not deeper, and `id` is none of: the focused line's row, the composing (pinned) row, `revealedLine`.
  - `draw` reads the focus before it builds the items (the keep needs it); `guestsMoved` is also true when `hidden`
    differs from the last draw's; only items listed both before and now are reconfigured or reloaded (a line put back is
    an insert, one taken out a delete: a reconfigure of either would throw).
  - **The caret leaving a line a guest names** (`lineDidEndEditing`): the list is drawn again on the run loop's next
    turn (`perform(_:with:afterDelay: 0, inModes: [.common])`, as `drawStaleFacts` defers), not inside the resign; then
    the line is hidden through the keep path, the line now holding the keyboard staying where it is. Skipped while he
    composes, while a resign's draw is pending (`redrawAfterResign`), or once the page is left (`finishEditing` cancels
    it).
  - **Up and Down** (`row(after:going:)`, and so `canMoveCaret`) pass a line not listed, as they pass a divider.
  - **Putting the caret in a hidden line** (`place(caretIn:selection:)`): it is listed again first (`revealedLine = id`,
    `redraw`, `revealedLine = nil`), then given the caret; from then on the focus rule keeps it. This serves a tap under
    a hidden last line and a key whose caret lands in it.
  - **The caret's successor when its row leaves** (`caret(afterLeaving:from:to:editable:)`) is chosen among the lines
    the new items list (`editable` minus `hidden`): the nearest listed line above, as the arrows go.
  - `scroll(toRow:)` of a hidden line answers false; `show(page:)` (a page only shown) hides as `edit` does.

- [ ] **Step 1: Write the failing tests** (`GuestPlaceTests`, on screen, 390 × 844, the page of 1d.2a's
  `GuestRowTests`: `h1` heading `TODO`, `t1` a to-do `Call Mom` with `n1` nested under it, `t2` an empty to-do, `b1` a
  bullet, `h2` heading `Notes`, `p1` … `p40` lines; and for the last-line test the same page with `e1`, an empty
  paragraph, last; `g1` a to-do guest `Book the flights` with actions `apply` and `skip`):
  - `a_guest_in_the_place_of_an_empty_line_is_drawn_there`: no caret; `setGuestRows([g1 replacing t2])`: `orderedItems`
    is `h1, t1, n1, g1, b1, h2, p1 …`; `hiddenLines == ["t2"]`; `document` unchanged (it still holds `t2`); `onChange`
    never called.
  - `a_line_with_words_or_nested_rows_is_never_taken_out`: `g1 replacing t1` (words, `n1` under it): `… t1, n1, g1, t2
    …`, `hiddenLines` empty; `g1 replacing p3` (words): after `p3`.
  - `the_line_he_is_in_is_never_taken_out`: the caret in `t2`; `g1 replacing t2` set: `… n1, t2, g1, b1 …`; `t2`'s text
    view still first responder, the same cell, the keyboard never dropped (the `KeyboardWatch` of 1d.2a).
  - `when_the_caret_leaves_the_line_it_is_taken_out_on_the_next_turn`: as above, then the caret put in `p5` by a tap
    on its words: in the same turn `t2` is still listed; after one turn of the run loop `hiddenLines == ["t2"]`; `p5`
    first responder, its drawn place sampled every 1/120 s for 0.6 s within 0.5 point; the keyboard never dropped. The
    same when the caret leaves by Down from `t2`, and by the keyboard going down (then animated, no keep).
  - `up_and_down_pass_a_hidden_line`: the caret in `n1`, Down: `b1`; Up from `b1`: `n1`; `canMoveCaret` true both ways.
  - `a_tap_under_a_hidden_last_line_lists_it_and_puts_the_caret_in_it`: `g1 replacing e1`, a tap under the last item:
    `e1` listed again and first responder, `g1` after it, no paragraph appended (`document` unchanged).
  - `backspace_at_the_start_of_the_line_below_a_hidden_line_lands_on_a_listed_line`: the caret at `b1`'s start,
    Backspace: `document` is what `EditablePage.press(.backspace, …)` makes of the same page; the first responder's row
    is in `orderedItems`; no crash.
  - `a_merge_that_writes_words_into_the_hidden_line_lists_it_again`: `replace(document:` with `t2` holding `Buy milk`
    `, guests: [g1 replacing t2])`: `t2` listed, `g1` after it, one snapshot applied.
  - `a_merge_that_removes_the_hidden_line_draws_the_guest_nowhere`: `replace` without `t2`, guests unchanged: no `g1`
    in `orderedItems`, no crash.
  - `the_guest_and_its_line_swap_in_one_update`: `replace(document:` with `t2` holding `Book the flights` (same id)
    `, guests: [])`: one snapshot; `t2` where `g1` was; `redrawnRows` does not hold `t2` (inserted, not reconfigured).
  - `a_guest_leaving_lists_its_line_again_where_it_was`: `setGuestRows([])` after `g1 replacing t2`: `… n1, t2, b1 …`.
  - `a_leaving_rows_successor_passes_a_hidden_line`: `g1 replacing t2`, the caret in `b1`; `replace` without `b1`: the
    caret at the end of `n1`; `hiddenLines == ["t2"]`; the keyboard never dropped.
  - `a_composition_in_the_kept_line_is_never_disturbed`: composing `jin` in `t2` (kept); guests set, changed, removed:
    `t2`'s cell never reconfigured, the marked text intact; committed then the caret moved to `p5`: `t2` (now with
    words) stays listed with `g1` after it.
  - `typing_in_the_kept_line_keeps_it_listed_after_the_caret_leaves`: the caret in `t2` kept, `x` typed (no snapshot
    applied), the caret to `p5`, a turn: `t2` listed, `g1` after it.
  - `typing_with_a_hidden_line_takes_the_fast_path`: 50 keystrokes in `p20` of a 300-line page with `g1 replacing t2`
    above it: no snapshot applied, no row or guest reconfigured, as without guests.
  - `voiceover_passes_a_hidden_line`: the elements in order: `g1`'s right after `n1`'s; none for `t2`.
  - `scrolling_to_a_hidden_line_answers_false`.
  - `leaving_the_page_cancels_the_relist`: the caret in kept `t2`, then `edit(page:` another page `)`: after a turn
    nothing more is applied for the old page (`appliedSnapshots` unchanged).
  - `a_page_only_shown_hides_the_line_too` (`show(page:in:guests:)`).
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestPlaceTests`. Expected: fail
  (`replacing` does not exist). Commit `test(native): a guest row in the place of an empty line, and where the caret
  goes around it (red)`.
- [ ] **Step 3:** Implement, from the spike's shapes (not its code: no `keepingTheLine`, no spike knobs).
- [ ] **Step 4:** The editor's `swift test` and its whole `xcodebuild test` (every 1d.2a guest test unchanged), the app's
  unit tests, the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): a guest row in the place of an empty line, never of the line he is in`.

### Task 4: Editor: a guest tapped as a whole, its disclosure, and the list saying he typed

**Files:**
- Modify: `native/Packages/DaythreadEditor/Sources/DaythreadEditor/GuestRow.swift` (`Tap`, `Disclosure`, `tap`, the
  init, `spokenLabel`), `…/DaythreadEditor/Cells/GuestRowCell.swift` (the tap, the chevron, the accessibility),
  `…/DaythreadEditor/DocumentViewController.swift` (`onTyped`; `reportGuestAction` takes a tap's id)
- Create: `native/Packages/DaythreadEditor/Tests/DaythreadEditorTests/GuestTapTests.swift` (`OnScreen`)

**Interfaces:**
- Produces:

```swift
extension GuestRow {
  /// What a tap on the row itself does (its buttons excepted), and VoiceOver's activation: reported through
  /// `onGuestAction(guestID, tap.id)`. 1d.2b's fold; 1d.3's events rows.
  public struct Tap: Hashable, Sendable {
    public let id: String
    /// A fold's state, drawn as the system's disclosure chevron at the row's trailing end; nil: no chevron.
    public let disclosure: Disclosure?
    public init(id: String, disclosure: Disclosure? = nil)
  }
  public enum Disclosure: Hashable, Sendable { case folded, open }
  public let tap: Tap?
  /// As before, and `tap` (default nil: every 1d.2a caller unchanged).
  public init(id: String, place: Place, kind: Kind, depth: Int = 0, words: String, detail: String,
    spokenDetail: String? = nil, spokenKind: String, actions: [Action], tap: Tap? = nil)
  /// `<spokenKind>, <words>, <small text>`; an empty `spokenKind` or small text is left out (`Fix the bike, Thu 11/19`).
  var spokenLabel: String { get }
}

extension DocumentViewController {
  /// Called on the main actor each time he types in a line: a character, a deletion, a paste, a dictation, marked text
  /// changing or committed (every `lineTextDidChange`), and a key the page takes (Return, Tab, Shift-Tab, a Backspace
  /// that joins lines: `line(_:didPress:)` when it is taken) or an arrow that leaves the line (`moveCaret`). Never for
  /// `show`, `edit`, `replace`, a tap or a selection made by touch. On the keystroke path: the host notes the time and
  /// does nothing more.
  public var onTyped: (() -> Void)?
}
```

  **The cell with a tap**: a `UITapGestureRecognizer` on the cell that does not begin over a button; the row is at
  least 44 points tall; `accessibilityTraits` `.button`; `accessibilityActivate()` reports the tap and answers true;
  with a disclosure, `accessibilityExpandedStatus` is `.collapsed` (folded) or `.expanded` (open), and a `chevron.right`
  image view (the system symbol, footnote text style, secondary colour) sits at the trailing end, level with the words'
  first line, turned a quarter (`CGAffineTransform(rotationAngle: .pi / 2)`) when open. While the actions are held the
  tap reports nothing (as a button). A guest with a tap and no actions has no buttons; one with both has both.

- [ ] **Step 1: Write the failing tests** (`GuestTapTests`, the page of Task 3):
  - `a_tap_on_the_row_reports_its_tap`: `f1`, `kind .line`, words `2 more open`, no actions, `tap: Tap(id: "toggle",
    disclosure: .folded)`, after `b1`: a tap on its words reports `("f1", "toggle")`, makes no first responder, and
    calls `onChange` never.
  - `a_tap_on_a_button_reports_only_the_button`: a guest with an action `add` and a tap: the button reports `add`, not
    `toggle`.
  - `voiceover_activates_the_row_and_reads_its_state`: the cell's traits contain `.button`, `accessibilityLabel` is `2
    more open`, `accessibilityExpandedStatus == .collapsed`; `accessibilityActivate()` is true and reports `toggle`;
    `setGuestRows` with `.open`: `.expanded`.
  - `the_chevron_is_drawn_and_turns_when_open`: folded, the chevron's transform is identity, its centre within 1 point
    of the words' first line's; open, rotated by `.pi / 2`; none without a disclosure.
  - `while_actions_are_held_a_tap_reports_nothing` (`pausesRowActions = true`).
  - `an_empty_kind_word_is_left_out`: `spokenKind: ""`, words `Fix the bike`, detail `Thu 11/19`: label `Fix the bike,
    Thu 11/19`.
  - `on_typed_is_called_for_each_way_he_types`: in `p3`: `insertText("a")`, `deleteBackward()`,
    `setMarkedText("j", …)`, `unmarkText()`, Return, Tab, Shift-Tab, Down leaving the line: `onTyped` called once each;
    `replace(document:…)`, `setGuestRows`, a tap on `p5`'s words, a selection by touch: never.
  - `on_typed_adds_nothing_to_a_keystroke`: 50 keystrokes in `p20` of 300 lines with `onTyped` set: no snapshot
    applied, no row reconfigured, `onTyped` called 50 times.
- [ ] **Step 2:** The editor command with `-only-testing:DaythreadEditorTests/OnScreen/GuestTapTests`. Expected: fail.
  Commit `test(native): a guest row tapped as a whole, its disclosure, and the list saying he typed (red)`.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** The editor's `swift test` and whole `xcodebuild test`, the app's unit tests, the Mac Catalyst build.
  Expected: pass.
- [ ] **Step 5: Commit** `feat(native): guest rows tapped as a whole with a disclosure; the list says when he types`.

### Task 5: UI: a fill drawn in its slot's place, and the line counting the rows drawn

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`DraftView.Suggestion.guest(on:)`,
  `handedGuests` → `handed`, `handGuests`, `replaceList`, `edit(_:in:)`, `showDay`, `showDraft`, `suggestionTapped`,
  `decideAll`), `docs/design/native-system.md` (the suggestion row: a fill in its slot's place)
- Test: `native/Tests/DraftSuggestionTests.swift` (the 1d.2a test `a_fill_suggestion_is_drawn_after_its_empty_row`
  becomes `a_fill_suggestion_is_drawn_in_its_slots_place`), `native/Tests/DraftLineViewTests.swift`,
  `native/Tests/DraftDecisionTests.swift`

**Interfaces:**
- Consumes: Task 3 (`.replacing(lineID:)`, `hiddenLines`), Task 2.
- Produces:

```swift
extension DraftView.Suggestion {
  /// As before, and a `fill` is `.replacing(lineID: BlockRows.lastRowID(ofBlock: anchorId, in: blocks))` (an empty
  /// slot has no rows under it, so that is its own row); the editor draws it after the slot while he is in it or it
  /// holds words.
  func guest(on blocks: [Block]) -> GuestRow?
}

// DayViewController, internal:
/// The guest rows the list was handed last, and of them the suggestions' item ids in order: what the line counts and
/// what `Apply all` and `Dismiss` name. Set only where guests are handed (`handGuests`, `replaceList`, `edit`, the
/// empty day's `show`).
private struct Handed: Equatable { var guests: [GuestRow]; var suggestionIDs: [String] }
private(set) var drawnSuggestions: [String] { get }   // `handed.suggestionIDs`, tests read it
```

  `showDraft` passes `shown: drawnSuggestions.count` to `DraftLine.of`; `decideAll` names `drawnSuggestions`;
  `suggestionTapped` acts only on an id among them (`stillShown` still checks against the workspace once his words are
  handed over). `draftView` stays what `stillShown`, the line's state and the re-dimming read.

- [ ] **Step 1: Write the failing tests** (hosted; 1d.2a's draft of `DraftDecisionTests`: `i1` `Book the flights`
  filling the template's empty to-do slot, `i2` `Call the dentist` after it, `i3` `Renew the passport`, `i4` `Pack the
  charger`):
  - `DraftSuggestionTests.a_fill_suggestion_is_drawn_in_its_slots_place`: `i1`'s guest is `.replacing(lineID: <the
    slot's id>)`; the slot is in `document.hiddenLines`, not in `orderedItems`; the page's document still holds it.
  - `the_slot_he_is_in_stays_and_the_suggestion_follows_it`: the caret in the slot, then the draft's state: the slot
    listed, `i1` after it, the keyboard up; the caret put in a line under `Notes`, a turn: the slot hidden, the typed
    line's frame in the window unchanged within 1 point.
  - `a_slot_he_typed_in_is_not_taken_out`: `x` typed in the slot, then a state that still calls `i1` a fill (the save
    held): the slot listed with its `x`, `i1` after it.
  - `applying_a_fill_brings_its_row_where_the_suggestion_was_in_one_update`: `i1` applied: one list update; the slot's
    id is a row `Book the flights` where the guest was; nothing hidden.
  - `skipping_a_fill_brings_its_empty_slot_back_in_its_place`: `i1` skipped: the empty slot listed after `TODO`'s
    rows, where `i1` was.
  - `the_line_counts_the_rows_drawn_while_his_draft_is_behind` (Review Focus 5): two suggestions shown; he types; a load
    brings a third suggestion and leaves his draft behind (the server's page changed on another device), the merge's
    save held: the line reads `2 suggestions` and the list holds two suggestion guests; released, the merged page:
    `3 suggestions` and three.
  - `DraftDecisionTests.apply_all_names_the_rows_drawn`: in that held moment, `Apply all`: `apply-draft`'s `itemIds`
    are the two drawn (less any `stillShown` drops), never the third.
  - `the_line_and_the_rows_agree_through_every_state`: a scripted run (the draft arrives, he types, a merge, an apply, a
    skip, `Retry` with a stale draft, an account change): after every state drawn, the count in `factsModel.line` equals
    the suggestion guests in `orderedItems` (a helper the run calls).
  - `a_tap_on_a_suggestion_not_drawn_sends_nothing`.
  - `DraftDecisionTests.an_account_change_while_a_decision_waits_sends_nothing` (Review Focus 4): `i2` tapped, the save
    held, a load under another owner; released: no `apply-draft` reaches either account; nothing said.
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/DraftSuggestionTests`,
  `-only-testing:DaythreadTests/DraftLineViewTests` and `-only-testing:DaythreadTests/DraftDecisionTests`. Expected:
  fail. Commit `test(native): a fill in its slot's place, and the line counting the rows drawn (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`, the suggestion row's entry: a suggestion that fills an empty row is
  drawn in that row's place, the row he is in staying (the suggestion after it) until the caret leaves; a row holding
  words is never taken out; the line counts the suggestions drawn.
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): a fill drawn in its slot's place; the line counts the suggestions drawn`.

### Task 6: UI: suggestions arriving while he types are held

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/DayViewController.swift` (`init`'s `holdSleep`, the hold's
  state, `showDraft`, `showDay`, `becameActive`, `decideAll`, `suggestionTapped`, `document.onTyped`),
  `…/DaythreadUI/DayFactsView.swift` (`onShow`, `showTapped()`, the `.show` button's action), `docs/design/native-system.md`
- Create: `native/Tests/DraftHoldTests.swift`

**Interfaces:**
- Consumes: Task 4 (`onTyped`), Task 5 (`drawnSuggestions`, `handed`); `DraftLine.of(_:shown:held:)` (1d.2a).
- Produces:

```swift
extension DayViewController {
  /// `holdSleep`: how the hold waits out its 3 seconds (tests hold it, as `noticeSleep`).
  init(model: AppModel, noticeSleep: … = SyncEngine.sleep, voiceOverRunning: … = { … },
    holdSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep)
  /// §13.6, the web's `HOLD_MS`.
  static let holdAfterTyping: TimeInterval = 3
  /// Today's suggestions are held: the line says `Suggestions ready · Show`, no suggestion and no `N more open` is
  /// drawn (tests read it).
  private(set) var suggestionsHeld: Bool { get }
}

extension DayFactsModel {
  @ObservationIgnored var onShow: (() -> Void)?
  /// `Show`; reports only while `enabled`.
  func showTapped()
}
```

  **The state**, on the screen: `lastTyped: Date?` (set by `onTyped` to `model.now()`, and nothing else on a keystroke);
  `revealed: Bool` and `held: Bool` for today's page of this visit; `holdWait: Task<Void, Never>?`.
  **The rule**, in `showDraft` for today's live page, with `wouldDraw` the suggestions it would hand the list:
  - none to draw: `revealed` and `held` false, `holdWait` cancelled (the web forgets its `revealed` when nothing is
    ready);
  - `revealed`: drawn;
  - `held`: not drawn; the line `DraftLine.of(state, shown: wouldDraw.count, held: true)`;
  - neither: on the first draw of today in this visit (the page opened), revealed; else held when `lastTyped` is less
    than `holdAfterTyping` before `model.now()`, revealed otherwise.
  **Release**: `Show`, or `holdWait`: sleeps `holdAfterTyping − (now − lastTyped)` through `holdSleep`, then sleeps
  again for what is left while a key came meanwhile, and releases when 3 seconds have passed (`>=`). Released:
  `revealed` true, `held` false, `showDay()` (the guests handed alone, kept where the typed line is by the editor).
  `becameActive` releases a hold whose 3 seconds have passed. **Forgotten** (`revealed`, `held` false, the wait
  cancelled): when the drawn date leaves today, when no workspace is shown (signed out, another account), when today
  changes. While held, `decideAll` and `suggestionTapped` do nothing; `Show` is disabled while an action is out (the
  line's buttons follow `factsModel.enabled`), and the 3-second release still comes.

- [ ] **Step 1: Write the failing tests** (`DraftHoldTests`, hosted, `asksForDayDrafts: true`, the clock at
  `2026-11-26T12:00:00Z`, `holdSleep` a `Waits` the test releases; today's page shown first with no draft, the draft's
  state then brought by a load; the draft of Task 5 with `moreOpen` `[t-fix]`):
  - `suggestions_arriving_while_he_types_are_held`: a key 1 s before the state: `suggestionsHeld`; the line `.held`;
    `orderedItems` holds no guest (no `N more open` either); the slot not hidden; VoiceOver reads `Suggestions ready`
    and a button `Show`.
  - `show_releases_them`: `showTapped()`: four suggestion guests, the line `4 suggestions`; the typed line's frame
    unchanged within 1 point, the keyboard up.
  - `three_seconds_without_a_key_shows_them`: `holdSleep` asked for 2 s; the clock +2 s, released: shown.
  - `a_key_during_the_hold_waits_longer`: key at 0, state at 1 (asks 2 s), key at 2.5, the clock at 3, released: still
    held, asks 2.5 s; the clock at 5.5, released: shown.
  - `three_seconds_exactly_shows_them`: the last key exactly 3 s before the state: shown at once; 2.9 s: held.
  - `a_page_opened_with_its_draft_shows_it_at_once`: a key on yesterday's page 1 s before, then today shown with its
    draft stored: shown.
  - `suggestions_shown_are_not_held_again`: shown; he types; a load replaces the draft (another device's, two other
    suggestions): shown at once.
  - `a_draft_replaced_while_held_stays_held_and_shows_as_it_is`: held; a load replaces it; released: the new
    suggestions.
  - `a_hold_ends_when_nothing_is_left_to_show`: held; a load in which all four were decided elsewhere: not held; no
    line (`ready`, nothing open).
  - `preparing_then_ready_while_typing_is_held`: the ask's reply held: `Preparing…`; a key; the answer's state: held.
  - `a_composition_counts_as_typing`: marked text set 1 s before the state: held.
  - `while_held_no_decision_goes`: held; `applyAllTapped()`, `dismissTapped()`, `suggestionTapped("i2", .apply)`:
    nothing sent.
  - `show_is_disabled_while_an_action_is_out`: held; a row action out: `factsModel.enabled` false, `showTapped()` does
    nothing; the wait released at 3 s: shown, the buttons held.
  - `back_from_the_background_releases_a_hold_whose_time_ran_out`: held; the wait never returns; the clock +5 s;
    `becameActive()`: shown.
  - `midnight_forgets_the_hold`: held; the clock past midnight and `checkToday`; the new today's page with a draft
    stored: shown at once; the old wait cancelled.
  - `leaving_today_forgets_the_hold`: held; yesterday shown, then today: shown at once.
  - `an_account_change_forgets_the_hold`.
  - `a_keystroke_only_notes_the_time`: held; 20 keys: `draftReads`, `appliedSnapshots` and the number of waits asked
    for unchanged.
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/DraftHoldTests`. Expected: fail. Commit
  `test(native): suggestions that arrive while he types wait for Show or three quiet seconds (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: `Suggestions ready` and `Show` (accent), when they show, what
  releases them, what typing is, and that the hold is forgotten when he leaves today.
- [ ] **Step 4:** The app's unit tests in full (`TypingFeelTests` within its budget); the Mac Catalyst build. Expected:
  pass.
- [ ] **Step 5: Commit** `feat(native): hold suggestions that arrive while he types: Suggestions ready · Show`.

### Task 7: UI: `N more open`

**Files:**
- Create: `native/Packages/DaythreadCore/Sources/DaythreadCore/DraftMoreOpen.swift`,
  `native/Packages/DaythreadCore/Tests/DaythreadCoreTests/DraftMoreOpenTests.swift`, `native/Tests/DraftMoreOpenTests.swift`
- Modify: `…/DaythreadCoreTests/Fixtures.swift` (`draft/more-open.json`), `…/DaythreadUI/DayViewController.swift` (the
  fold's guests, `ActionOrigin.moreOpen`, `onGuestAction`, the fold's state, `undo`'s refusal words),
  `docs/design/native-system.md`

**Interfaces:**
- Consumes: Task 1 (`draft/more-open.json`), Task 4 (`GuestRow.Tap`, `Disclosure`), Tasks 5 and 6; `AppModel.plan`
  (1d.2a), `DraftView.moreOpen`, `moreOpenAfterId`, `planningEndId`.
- Produces:

```swift
/// `N more open`'s words (`draft-words.ts`).
public enum DraftMoreOpen {
  public static func words(_ count: Int) -> String          // `3 more open`
  public static func addLabel(_ title: String) -> String    // `Add Fix the bike to today`
  public static let addToday = "Add to today"               // the row's custom action
  public static let added = "Added"
}

extension DayViewController {
  enum ActionOrigin: Equatable {
    // as before, and:
    /// `plus` on a row under `N more open`: its to-do's id.
    case moreOpen(taskId: String)
  }
  /// The fold of `N more open`: folded when today is first drawn, forgotten when he leaves today or its list empties.
  private(set) var moreOpenIsOpen: Bool
}
```

  **The guests**, handed with the suggestions after them, on today's live page while the line's state is `ready`,
  `failed` or `offline` (not `preparing`), not held, and `draftView.moreOpen` is not empty: the fold, id `more-open`,
  `kind .line`, words `DraftMoreOpen.words(n)`, detail `""`, `spokenKind ""`, no actions, `tap: Tap(id: "toggle",
  disclosure: moreOpenIsOpen ? .open : .folded)`; open, one row per to-do after it, id `more-open:<taskId>`, `kind
  .todo`, words its title, detail `DayWords.shortLabel(since)` or `""`, `spokenKind ""`, one action `add` (`plus`,
  `addLabel(title)`, `addToday`). Place: `after(lineID: BlockRows.lastRowID(ofBlock: moreOpenAfterId ?? planningEndId,
  in: blocks))`, or `after(lineID: nil)` with neither. They are not suggestions: `drawnSuggestions` does not hold them.
  **A tap**: `toggle` flips `moreOpenIsOpen` and hands the guests alone (also while an action is out); `add` runs
  `model.plan(taskId, on: today, notOvertaking: page.id, owner:, notice: DraftMoreOpen.added, still: { the drawn view
  still lists the to-do in moreOpen })` as the strip's `Bring back` runs, `actionOut = .moreOpen(taskId)` dimming
  `more-open:<taskId>`; its notice `Added` with `Undo` while `model.offersUndo`, whose refusal is
  `DraftNotice.cantUndo`.

- [ ] **Step 1: Write the failing tests.**
  - Core `DraftMoreOpenTests.the_words_are_the_webs` over `draft/more-open.json`.
  - App `DraftMoreOpenTests` (hosted; the draft of Task 5 with `moreOpen` `["t-fix", "t-water"]`, `Fix the bike` made
    `2026-11-19`, `Water the ferns` made `2026-11-12`; the template's page, so `moreOpenAfterId` is the empty slot):
    - `n_more_open_is_drawn_folded_after_the_planning_part`: the guest `more-open` words `2 more open`, disclosure
      folded, after the last row of `moreOpenAfterId`'s block and after the suggestions placed there; no row under it.
    - `a_tap_opens_it_with_a_row_for_each_to_do`: `toggle`: rows `Fix the bike` (detail `Thu 11/19`), `Water the ferns`
      (`Thu 11/12`), each `kind .todo` with `plus` labelled `Add Fix the bike to today`, custom action `Add to today`,
      VoiceOver `Fix the bike, Thu 11/19`; the fold now `.open`; another tap folds it.
    - `the_fold_is_forgotten_when_he_leaves_today` and `when_its_list_empties`.
    - `plus_plans_the_to_do_for_today_and_says_added`: `add` on `Fix the bike`: exactly
      `{"type":"plan-task","taskId":"t-fix","date":"2026-11-26","today":"2026-11-26"}`, after the save of his words;
      the notice `Added` with `Undo`; after the state, a row of `Fix the bike` on the page and the fold reads `1 more
      open`.
    - `undo_of_an_add_sends_undo_and_says_undone`; `a_refused_undo_of_an_add_says_cant_undo_edited_since`.
    - `n_more_open_shows_for_a_failed_draft_and_not_while_preparing_or_held`.
    - `with_no_planning_end_it_is_at_the_start_of_the_page` (a page with no heading and no to-do row).
    - `one_action_at_a_time_holds_plus_but_not_the_fold`: an apply out: `add` sends nothing; `toggle` opens it.
    - `a_to_do_typed_onto_the_page_leaves_the_list`.
    - `the_fold_is_not_worked_out_on_a_keystroke` (`draftReads` unchanged by typing).
    - `the_line_does_not_count_the_fold` (`drawnSuggestions` and the line's count are the four suggestions).
- [ ] **Step 2:** `swift test` in Core; the app unit test command with `-only-testing:DaythreadTests/DraftMoreOpenTests`.
  Expected: fail. Commit `test(native): N more open at the end of the planning part, and its plus (red)`.
- [ ] **Step 3:** Implement. In `native-system.md`: the fold (`N more open`, the chevron, folded when the page opens,
  forgotten when he leaves today or it empties), its rows (dashed circle, title, age, `plus`), `Add <title> to today`,
  `Added` with `Undo`, their VoiceOver reading; and the 1d.2b line of 1d.2a's table replaced.
- [ ] **Step 4:** `swift test` in Core; the app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): N more open, folded, each to-do with its plus`.

### Task 8: UI: `Retry` offline is disabled

**Files:**
- Modify: `native/Packages/DaythreadUI/Sources/DaythreadUI/AppModel+DayDraft.swift` (`canRetryDraft`, `retryDraft`
  reads it), `…/DaythreadUI/DayFactsView.swift` (`canRetry`, the `Retry` button), `…/DaythreadUI/DayViewController.swift`
  (`showDraft` sets it), `docs/design/native-system.md` (`Retry`'s entry)
- Test: `native/Tests/DraftLineViewTests.swift`

**Interfaces:**
- Produces:

```swift
extension AppModel {
  /// Whether `Retry` can ask now: ready, signed in, online (what `retryDraft` already required). Observable.
  public var canRetryDraft: Bool { get }
}
extension DayFactsModel {
  /// Set with the line; false draws `Retry` disabled, and `retryTapped()` reports nothing.
  var canRetry: Bool
}
```

- [ ] **Step 1: Write the failing tests** (`DraftLineViewTests`):
  - `retry_is_disabled_offline_with_a_stored_failed_draft`: a stored failed draft with two suggestions, offline: the line
    is `.segments(count: "2 suggestions", failed: true, offline: false)`; the `Retry` button's `isEnabled` false (its
    accessibility traits hold `.notEnabled`); `retryTapped()`: `draftDates` unchanged.
  - `retry_is_enabled_again_online`: online again: enabled; a tap asks.
  - `retry_with_nothing_stored_offline_is_not_shown`: offline with no draft: the line `Offline` alone (as before).
- [ ] **Step 2:** The app unit test command with `-only-testing:DaythreadTests/DraftLineViewTests`. Expected: fail.
  Commit `test(native): Retry offline is drawn disabled (red)`.
- [ ] **Step 3:** Implement; `native-system.md`'s `Retry`: disabled while the app is offline or signed out.
- [ ] **Step 4:** The app's unit tests in full; the Mac Catalyst build. Expected: pass.
- [ ] **Step 5: Commit** `feat(native): Retry is disabled while offline`.

### Task 9: The UI tests' proxy made certain, and the parity word

**Files:**
- Create: `native/scripts/ui-proxy.mjs` (the proxy, out of the heredoc in `ui-test.sh`),
  `native/scripts/ui-proxy.test.mjs`
- Modify: `native/scripts/ui-test.sh` (`proxy()` runs `node native/scripts/ui-proxy.mjs <listen> <target> <held path>
  <ms>`), `native/UITests/DraftUITests.swift` (`putTheDraftBackWhenDone`), `native/UITests/Launch.swift` (a
  `SeededServer.waitUntilIdle()` helper), `.github/workflows/native.yml` (a step `node --test
  native/scripts/ui-proxy.test.mjs`), `docs/plan/native-parity.md` (the day draft's row)

**Interfaces:**
- Produces (the proxy's HTTP face, beside `GET /proxy/count?path=`): `GET /proxy/idle` answers `200` `idle` once no
  request on the held path is open (received and neither answered nor closed by its client) and none was received in
  the last 1,000 ms; it waits for that, up to 60 s, then answers `503`. A request whose URL does not read (`new URL`
  throws) is answered `400` and the proxy goes on serving; a request line Node's parser refuses is answered `400` by a
  `clientError` handler. Nothing else changes.

- [ ] **Step 1: Write the failing tests** (`node --test`, each with a target `http.createServer` on a free port and the
  proxy spawned on another, `127.0.0.1` only, never 3000):
  - `a held POST is answered late and counted` (500 ms held: answered after 500 ms or more; `count` 1).
  - `idle answers at once when nothing is held`.
  - `idle waits for a held POST to be answered and a quiet second after it`.
  - `a client that goes away while held is not held any more` (its socket destroyed: idle answers).
  - `a request line that does not read gets 400, and the proxy keeps serving` (a raw socket writes `GET http://[
    HTTP/1.1\r\nHost: x\r\n\r\n`: `400`; then `GET /proxy/count?path=/x` answers `200`).
- [ ] **Step 2:** `node --test native/scripts/ui-proxy.test.mjs`. Expected: fail (the file does not exist). Commit
  `test(native): the UI tests' proxy answers when it holds nothing, and survives a bad request (red)`.
- [ ] **Step 3:** The proxy; `ui-test.sh` runs it; `putTheDraftBackWhenDone(throughTheSlowProxy:)` calls
  `SeededServer(base: DAYTHREAD_SLOW_DRAFT_SERVER_URL).waitUntilIdle()` (`GET /proxy/idle`, `XCTFail` unless `200`)
  where it slept 3.5 s. `native-parity.md`: "every other suggestion's buttons, the line's buttons, the strip's controls
  and the rows' swipes are held" becomes "every other suggestion's buttons, the line's buttons and the strip's controls
  are disabled and the rows' swipes held" (a word change: no test, as it has none).
- [ ] **Step 4:** `node --test native/scripts/ui-proxy.test.mjs`; `"$ROOT/native/scripts/ui-test.sh"
  -only-testing:DaythreadUITests/DraftUITests/test_while_one_applies_the_others_are_held` three times. Expected: pass
  each time.
- [ ] **Step 5: Commit** `feat(native): the UI tests' proxy says when it is idle; the held test's teardown waits for it`.

### Task 10: The cost, measured again

A measurement; no red commit.

**Files:**
- Modify: `native/Tests/TypingFeelTests.swift` (the fixture's draft variants), `native/README.md` (the variants),
  `docs/plan/native-phase-1d2b.md` ("Cost, measured", new at the end)

- [ ] **Step 1:** `TEST_RUNNER_DAYTHREAD_FEEL_DRAFT` takes `placed` (the default), `held` or `off`. `placed`: 1d.2a's
  fixture (a year of drafts of 20 decided items, four suggestions above the typed line) with one of the four a fill on
  an empty to-do slot above the typed line, drawn in its place (the screen asserts the slot is in `hiddenLines`), and
  `moreOpen` of three to-dos, folded. `held`: the same draft brought by a state after the first keystroke, so the
  typing runs with the hold pending (the screen asserts `suggestionsHeld`; `holdSleep` never returns). `off`: no draft.
  What the tests type and assert is otherwise unchanged.
- [ ] **Step 2:** Run `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1` with the app test command and
  `-only-testing:DaythreadTests/TypingFeelTests`, alone (the `pgrep` wait), back to back: `placed`, `off`, `held`,
  `placed`, `off`, `held`. Expected: every budgeted run passes (limits 10.56 ms on 300 lines, 4.01 ms on 10 lines).
  If one does not, stop and report: a guest or a hold that costs a keystroke breaks §13.1's anti-goal.
- [ ] **Step 3:** Write the medians, the machine, the date, and the state drawn with each variant under "Cost,
  measured", against 1d.2a's. Commit `test(native): the cost of a fill in place and a hold pending, measured`.

### Task 11: On the simulator, and the record

**Files:**
- Modify: `native/scripts/ui-test.sh` (the draft server's seed), `native/UITests/DraftUITests.swift`,
  `native/UITests/MorningUITests.swift`, `native/README.md`, `docs/plan/native-parity.md`,
  `docs/design/native-system.md`, `docs/plan/native-phase-1d2b.md` (Status), `PRODUCT.md`
- Create: `tests/evidence/native-phase-1d2b/*.png`

**The seed** (3744): on today minus 8, `add-task` `Fix the bike` too (not planned); today's hand-written `set-draft`
gains `moreOpen: [<Fix the bike's id>]` and that id in `allowedTaskIds`. Its five suggestions are as before.

- [ ] **Step 1: Write the failing UI tests** (expected words from `Wrapper.today()`; each test that acts ends with its
  `Undo` or the server putting the draft back):
  - `test_the_line_and_the_suggestions_show` (updated): the cells after `TODO`: `Suggestion, Water the ferns, skipped
    <full>`, `Suggestion, Book the flights, <age>` (no empty-row cell before it: it is in the slot's place),
    `Suggestion, Call the dentist, <age>`, …; then `1 more open`.
  - `test_voiceover_order_puts_each_suggestion_after_its_line` (updated for the fill in place).
  - `test_n_more_open_then_add_then_undo`: `1 more open` (a button), tapped: `Fix the bike` with `Add Fix the bike to
    today`; tapped: `Added` with `Undo`; a row `Fix the bike` on the page; `Undo`: `Undone`, back under the fold.
  - `test_suggestions_arriving_while_he_types_are_held_until_show`: the five skipped on the server before launch (no
    suggestion shown, `1 more open` shown); the caret in a line under `Notes`, a character typed every 0.5 s; the
    server reopens the draft meanwhile: within 20 s `Suggestions ready` and `Show`, and no `Suggestion, …` cell;
    `Show`: `5 suggestions`, the typed line's frame unchanged within 1 point.
  - `test_held_suggestions_show_after_three_quiet_seconds`: as above, then no typing: `5 suggestions` within 10 s.
  - `test_retry_offline_is_disabled`: the morning server's failed draft stored (one launch), then a launch on the
    discard port with the same store: `Couldn’t draft` and `Retry` with `isEnabled` false.
  - `MorningUITests.test_a_failed_draft_says_couldnt_draft_with_retry` (extended): when the server's stored failed draft
    lists `moreOpen` to-dos still offered, the fold `N more open` shows (matched `^\d+ more open$`); none otherwise.
- [ ] **Step 2:** `"$ROOT/native/scripts/ui-test.sh" -only-testing:DaythreadUITests/DraftUITests` and
  `-only-testing:DaythreadUITests/MorningUITests`. Expected: fail. Commit `test(native): the draft among his typing on
  the simulator (red)`.
- [ ] **Step 3:** Make them pass; a defect found in an earlier task's code is fixed with its own failing unit test
  first. If the app does not learn of the server's reopen while he types (the save's answer does not bring it), record
  it in Corrections and drive the arrival another way the builder states there. Then `ui-test.sh` in full: every
  earlier UI test passes; `TypingFeelTests` within its budget.
- [ ] **Step 4:** Screenshots on the seeded data into `tests/evidence/native-phase-1d2b/`: the fill in its slot's
  place (light, dark, the largest text size), `Suggestions ready · Show` with the keyboard up, `1 more open` folded and
  open, `Added` with `Undo`, `Couldn’t draft · Retry` with `Retry` disabled. Look at each; say in the report anything
  that cannot be told apart.
- [ ] **Step 5:** The documents: every string of the table above in `native-system.md` (checked against §13.4, §13.5,
  §13.8); `native-parity.md`'s day draft row (the three 1d.2b items done; the differences: arrows within a line and
  modifier keys do not count as typing, the hold forgotten when he leaves today, `Retry` disabled offline, a line with
  words never hidden, `N more open`'s rows read with no word before them); the README (the seed's `Fix the bike`, the
  proxy file and its idle answer, the feel variants); `PRODUCT.md`; this plan's Status. Commit `docs(native): what
  phase 1d.2b holds, with screenshots`.

### Task 12: On his data

Nothing here is code, and Brian does the tapping: the app writes to his real workspace.

- [ ] A Debug build against production, signed in by him, on his real today in the morning, beside the web's phone
  layout: a suggestion filling his template's empty row drawn in its place on both; `N more open` with the same count,
  opened, the same to-dos.
- [ ] Typing in a line while the draft arrives (open the app, start typing before `Preparing…` ends): `Suggestions
  ready · Show`, his line not moving; `Show`; and once more letting 3 seconds pass.
- [ ] The caret in the empty row the draft fills when it arrives: the row stays; the caret moved away: the suggestion
  takes its place without his line moving.
- [ ] One `plus` and its `Undo`, seen on the web after a reload.
- [ ] Airplane mode with a failed draft stored: `Retry` disabled.
- [ ] VoiceOver on the fold (`1 more open`, collapsed, expanded) and its rows; the cost line the Debug build logs
  against "Cost, measured". Record the results here and set the Status line.

## Order and independence

- **Task 1 first, alone, as its own pull request** (it touches `src/` and deploys). Task 7 needs its fixture file;
  nothing else does.
- **Task 2** (Sync, and the callers in `AppModel`, `AppModel+DayDraft` and the empty state of `DayViewController`)
  needs nothing else and can be built beside Tasks 1, 3, 4 and 9.
- **Tasks 3 and 4** are the editor only (`DaythreadEditor`): built beside Tasks 1, 2 and 9, in order (both edit
  `GuestRow.swift`, `GuestRowCell.swift` and `DocumentViewController.swift`).
- **Task 9** (the proxy, `ui-test.sh`, `DraftUITests`' teardown, the workflow, one word of the parity document) touches
  no package and can be built beside everything before Task 11.
- **Tasks 5 to 8 are the day screen, in order** (each edits `DayViewController.swift`): 5 needs 2 and 3; 6 needs 4 and
  5; 7 needs 1, 4 and 6; 8 needs 2 and 7 (it follows them only because they share the file).
- **Task 10** needs 7 (and 8). **Task 11** needs all. **Task 12** is his.
- **Two pull requests**: Task 1 alone, then Tasks 2 to 11.

## Cost, measured

Measured 2026-11-28 on an Apple M4 Mac (macOS 27.0.1, Xcode 27.2), the iPhone 17 simulator on iOS 26.5, a Debug
build, at the head of Task 10's branch (Tasks 1 to 9 of this plan in it), as 1d.2a measured
(`docs/plan/native-phase-1d2a.md`, "Cost, measured"). Each figure is the median of a run's five inner runs. The six
budgeted runs were `TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1 xcodebuild test ... -only-testing:DaythreadTests/TypingFeelTests`
(the README's command), back to back in one sitting: `placed`, `off`, `held`, `placed`, `off`, `held`
(`TEST_RUNNER_DAYTHREAD_FEEL_DRAFT`). Before each, `pgrep -x xcodebuild` was empty three times, 20 seconds apart; no
other build ran while any of them did, and none was disturbed (no restart of the app, no signal kill), so none was
discarded. All six held their budget (limits 10.56 ms on 300 lines, 4.01 ms on 10). One unbudgeted run of `held`
before them checked the fixture.

**The fixtures.** All three have 1d.2a's workspace (3,000 to-dos, the strip, a year of stored drafts of 20 decided
items) and the same page: the line two above the typed one is the empty to-do slot the day's template leaves (a task
row with an `editor-task:` id and no words), in all three so that the page is the same. They differ in the draft of
today:

| variant | today's draft | what the screen asserts before the typing |
|---|---|---|
| `placed` | four open suggestions: one a fill of the slot (`place: fill`), one to-do after the line above the typed one, two lines four lines above it; and `3 more open` | the slot is the editor's `hiddenLines`; `suggestionsHeld` is false; four suggestions in the draft view, and `more-open` among the guests (folded) |
| `held` | the same draft, brought by an engine state after the first keystroke (the test hands the model its states, with the draft's page added to each from then on) | `suggestionsHeld` is true; four suggestions ready but `hiddenLines` empty and no guest drawn (the fold is held with them); the hold's wait never returns, and the same is asserted again after the 250 keystrokes |
| `off` | none | no draft view; `hiddenLines` empty; not held; no guest |

1d.2a's fixture had no empty slot (its four suggestions were all placed after a line, and `N more open` was empty),
so every figure of this section is of a page that differs from 1d.2a's by one row (an empty to-do) and, for `placed`
and `held`, by the fill and the fold.

**A keystroke** (milliseconds to the list laid out), medians per invocation, first and second:

| | `placed` | `held` | `off` | 1d.2a, with a draft | 1d.2a, without |
|---|---|---|---|---|---|
| 300 lines, line 150 (limit 10.56) | 9.916, 9.731 | 9.827, 9.770 | 9.789, 9.685 | 9.614, 9.615 | 9.845, 10.548 |
| 10 lines, line 5 (limit 4.01) | 3.876, 3.722 | 3.952, 3.854 | 3.814, 3.798 | 3.430, 3.406 | 3.558, 3.417 |

A fill in place of the empty slot, a hold pending and the fold cost a keystroke nothing that can be told from the
run's own noise. On 300 lines `placed` reads 0.05 to 0.13 ms above `off` and `held` 0.04 to 0.08 above it, against
runs of one invocation that spread over 0.5 ms (9.30 to 10.20 for `off`); on 10 lines `placed` reads between 0.08
below and 0.06 above `off` and `held` 0.06 to 0.14 above, with a spread of 0.5 ms (3.38 to 3.96). The order of the
variants across the two invocations is not the same, and the second invocation of each is lower than its first. This
is §13.1's anti-goal kept: a guest is a row of the list, a hidden line is a row left out of it, and a hold is decided
when a state is drawn, never on a key. Against 1d.2a the 10-line figures are 0.2 to 0.5 ms higher in all three
variants including `off`, which has no draft, so it is not the draft; whether it is the day's machine or this
fixture (the slot row on the page, the model's states passing through the test's relay) the six runs cannot say:
the comparison with 1d.2a is not like for like, and only 1d.2a's own test run on the same day could tell. The
300-line figures are within 0.3 of 1d.2a's "with" figures. (The unbudgeted run of `held` that checked the fixture, the first after a
build, read 10.436 and 4.215: the 10-line figure was over its limit, as a run that is not alone or not warm can be, and
it is not one of the six.) The margins left: on 300 lines 0.64 to 0.87 ms (6 to 8 percent), on 10
lines 0.06 to 0.29 ms (1.5 to 7 percent; `held`'s first invocation read 3.952, the closest). They are thinner than
1d.2a's, which says the 10-line limit has little room on this Mac today whether a draft is there or not; the limits
were not changed.

**Against 1d.2a, settled (2026-11-29).** The question the six runs left open was measured in one sitting, budgeted,
each run alone: main (1d.2a, at 17bd1213), the head before this section's fixture (6c9c2685, Tasks 1 to 9 with
1d.2a's fixture) and the slice's head, two invocations each.

| ms per keystroke, 300 lines / 10 lines | with a draft | without |
|---|---|---|
| main (1d.2a) | 9.517 / 3.193, 9.338 / 3.249 | 9.289 / 3.204, 9.262 / 3.238 |
| Tasks 1 to 9, 1d.2a's fixture | 9.616 / 3.302, 9.252 / 3.242 | 9.223 / 3.211, 9.230 / 3.258 |
| the head, this section's fixture | 10.211 / 3.763, 9.725 / 3.740 (`placed`) | 9.847 / 3.858, 9.907 / 3.769 (`off`) |

The slice's shipped code costs a keystroke nothing: with 1d.2a's fixture it reads as main does. The 0.5 ms the head
reads above main, on both pages and in every variant, is the empty to-do slot this section put on the page. With one
part of the fixture switched off per run (10 lines, `off`): as it is 3.772 (an earlier run, 4.210, ran beside
another build and is not counted); without the slot row 3.589 and 3.173; with the default hold wait 3.738 and 3.737; without the relay 3.748 and 4.058. And main with the same empty
row put on its page reads 3.789 and 3.680, against 3.260 and 3.086 without it.

The cause is older than this slice. On every keystroke the editor makes the page's rows again
(`DocumentViewController.typed(in:caret:)` calls `BlockRows.rows(for:in:)`), and each to-do row finds its to-do with
`Workspace.task(_:)`, which reads the workspace's to-dos from the first until it finds it. A row whose to-do is not in
the workspace (the empty slot the day's template leaves, or a to-do typed and not yet saved) reads all 3,000. The
fixture's other to-do rows are found within the first hundred, because the fixture puts the page's to-dos first; a
real workspace gives no such order, so on his data every to-do row of the page may cost what the slot costs here.
This is not fixed in this slice; it is the next piece of work (a lookup by id made once per workspace drawn), and
until it lands the 10-line limit is not safe: of the seven budgeted 10-line runs of this sitting that ran alone, one
read over it (4.058 of 4.01).

**Fixed the same day (pull request #251).** The feel test's fixture now puts the typed page's to-dos last in the
workspace's list, as a real workspace may; with that order the code as it was read 57.4 ms a keystroke on the 300-line
page and 5.97 on the 10-line page (limits 10.56 and 4.01), and a state drawn cost 585 ms. A to-do row now finds its
to-do through the index the editor already holds (`TodoIndex.task(_:)`), and drawing a draft asks once per call which
to-dos exist (`Workspace.drawing(draft:of:)`), not once per row. Budgeted, alone, on the merged head: 7.710 and 7.822 ms
on 300 lines, 3.197 and 3.207 on 10; a state drawn 148 to 151 ms and 90 to 91 ms, the same whichever order the to-dos
are in. The empty slot's 0.5 ms is gone with it, and the 10-line limit has room again (3.2 of 4.01). What it costs: the
index is built about 3 ms slower (54 to 57 ms for 3,000 to-dos), once per state drawn.

**A state drawn** (milliseconds per keystroke to the engine's state drawn, not budgeted):

| | `placed` | `held` | `off` | the draft adds, `placed` | the draft adds, `held` |
|---|---|---|---|---|---|
| 300 lines | 160.008, 157.248 | 157.739, 157.442 | 130.788, 130.392 | about 27 to 29 | about 27 |
| 10 lines | 87.752, 87.457 | 88.586, 88.054 | 67.967, 67.721 | about 20 | about 20 to 21 |

1d.2a measured the draft's addition at about 24 to 38 ms (300 lines) and 19 ms (10 lines); a fill, a fold and a hold
add nothing to that. The test's relay passes every state in all three variants; in `held` it also appends the
draft's page to every state the model is handed (a rebuild of the workspace's page list, 670 pages), so `held`'s
figure is, if anything, an upper bound.

**The first state of a run** (the index built whole, the screen's first layout; one sample a run, milliseconds):

| | `placed` | `held` | `off` |
|---|---|---|---|
| 300 lines | 548.6, 506.0 | 469.2, 458.9 | 308.2, 401.2 |
| 10 lines | 326.9, 326.8 | 305.9, 304.0 | 164.1, 164.5 |

In `held` the first state has no draft for today, only the year of stored ones, so it reads as 1d.2a's "with" less
today's draft view; in `placed` it is 1d.2a's figures again (692 and 512 ms on 300 lines, 329 and 321 on 10).

**What the three cost on a keystroke: nothing that can be told from noise.** A suggestion drawn in the place of the empty row it fills (the
slot is out of the list, the guest is in), a hold pending on a draft that arrived while he types (the guests and the
fold are not drawn, the strip says `Suggestions ready · Show`), and the fold `N more open` on the page cost no
keystroke: every budgeted run held its limit, and the differences between the variants are smaller than the spread
inside one invocation (`held` is the variant that sits closest to the 10-line limit in both). They cost what a draft costs a state drawn (about 20 ms on the 10-line page and 27 to 29 on
the 300-line one, as in 1d.2a) and nothing more, and a draft shown at the first state costs the launch's first state
what 1d.2a's did.

## Decisions made while building (2026-11-28 to 2026-11-29)

The calls I made on Brian's behalf while the plan ran, each with what it costs if it is wrong. The Corrections above
hold the reasons in full; this is the list to read and overrule from.

| Decision | Why | If it is wrong |
|---|---|---|
| A line that holds words, an inline item or nested rows is never taken out of the list, whatever the host says | The host's guests lag his typing by one save; the editor checks the page it holds | A suggestion is drawn after a slot instead of in it for one state |
| "Typing" for the hold is a text change in a line or a key the page takes; an arrow inside a line does not count | iOS tells an app nothing of a software keyboard's keys (the web counts every `keydown`) | Suggestions appear during a pause in which he only moved the caret |
| A system undo or redo of his text counts as typing; a composition committed from outside does not | The hold exists so that rows do not move under his hands, and an undo is his hands | Suggestions wait 3 seconds after an undo |
| The hold lives on the day screen and is forgotten on leaving today, on an account change and at midnight | The web keeps it for the tab; the app's screen is rebuilt | A rebuilt screen shows suggestions at once |
| The held line has only `Show`; nothing can be decided while suggestions are held | The web's held line | None found |
| A draft with to-dos under `N more open` and no open suggestion is never held, and a fold already drawn stays drawn when suggestions are held later | The hold is about rows appearing under his hands; one folded row is the least of that | One row appears while he types |
| A suggestion that comes back by Undo within 3 seconds of a key is held | The web's rule: it is a draw with suggestions after a draw with none | An un-skipped suggestion waits up to 3 seconds behind `Show` |
| While his draft is behind and the list keeps the rows it was handed, the line keeps its words, and a release of the hold takes effect when the merge is drawn | One moment for the rows and their count | The line lags by one merge during a composition |
| Backspace keeps the page's own rule under a hidden line: it can remove the hidden empty paragraph, and the suggestion is placed again when the next state is drawn | The editor knows nothing of drafts and adds no key rule; nothing new on the keystroke path | For about a second the line counts one more than is drawn, and `Apply all` then applies that one too (he can undo it) |
| An empty to-do is taken out of the list whatever its facts (a deadline, an attention date, done) | The host names only a row the draft's own rule calls an empty slot | An empty to-do with a deadline is hidden behind a suggestion |
| Once a row is nested under a slot with Tab, its suggestion is drawn after the nested rows until the next state | The editor's own guard; the next state places it by the draft's rule | An odd order for one state |
| When the caret leaves a kept empty row at the top of the list, the line he moved to goes up by that row's height | The offset cannot be corrected at the top of the list; pinned by a test and judged on the real screen (Task 11): scrolled by a row or more, the line he tapped stays and what is above it comes down one row, unanimated | A visible 52-point step; for his eye on a device |
| The fold does not open or close while an action is out | The editor holds every guest control then, and the hold lasts about a second | A tap on the fold during an action does nothing |
| `perform` answers `.signedOut` for a command built under another account; no new case | It is the case that already means "the account changed before it was answered" | One wasted second try of `set-draft` |
| `Retry` offline is disabled, its words unchanged | It failed at once and used up one of the app's own asks | Less of a reason on screen than a word would give |
| `N more open` for VoiceOver: the fold is one button read collapsed or expanded; a row is `<title>, <age>` with the custom action `Add to today`; a refused undo of `Added` reads `Can't undo · edited since` | The design is silent | Words |
| The UI tests' proxy drops a held request whose client has gone, and answers `idle` only after a quiet second | A command must not land after a test's teardown restored the draft | One more test |
| The SwiftUI `Retry` button's disabled look is proven only on the simulator | A hosted SwiftUI view gives a unit test no accessibility tree | A broken wiring shows only in the UI tests |
| The typing budget's limits stay (10.56 / 4.01 ms) | No variant of this slice costs a keystroke anything that can be told from noise | The 10-line margin is thin (up to 3.95 of 4.01); re-basing is Brian's call |
| The app tests' waits (`soon`, `eventually`) count a turn the main thread was held for as one turn, with a two-minute ceiling by the clock | CI's simulator holds the main thread 5 to 15 seconds after a sheet is presented; a ten-second wait by the clock ran out in one such turn and failed a check on 2026-11-29 | A real hang in a test takes up to two minutes to fail instead of ten seconds |
| A guest row shows nothing while it is pressed (the fold, a row under it); left for 1d.3 | The fold answers by its chevron turning; 1d.3 takes the guest composer out and adds more tappable guests | The fold feels inert for the instant before the chevron turns |
| The tests' waits (`soon`, `eventually`) count the main actor's time, a turn longer than 50 ms as 50 ms, with a ceiling of 120 s by the clock; changed by the controller with no task review | CI's simulator holds the main thread 5 to 15 s in the turn after a sheet is presented | A real hang in a test takes up to two minutes to fail |
| A draft UI test's teardown ends the app first, in a block of its own, and talks to the server off the main actor | A failed async test still held the main actor, its teardown waited on it, and the run hung (for hours once) instead of failing | After a failed async UI test the runner exits and is started again for the tests that remain |
| The linear search for a row's to-do on every keystroke, found while measuring, is not fixed in this slice | It is 1c's code and wants its own red test and review; "Cost, measured" has the figures | Until it lands, typing on a page with to-dos costs more on his data than the feel test shows, and the 10-line budget can fail (it landed the same day: pull request #251) |
| `DayViewController.swift` (about 1,840 lines) is not split in this slice | Its private members would have to widen; the whole-branch review advised against | 1d.3 starts by taking a pure hold value and a guest composer out of it |
